# T016 — 消除共享↔独占音量暴冲、恢复独占可调音量与全场景丝滑音量控制

- **所属阶段**：阶段 4（Windows 完美收官，紧接进入阶段 5 Android 开发）
- **指派对象**：Codex（默认模型 `gpt-6.2-sol`）
- **前置任务**：`T015`（已完成，提交 `a4e0020`）
- **对应用户反馈**：
  1. 突然从共享混音切换到 WASAPI 独占时，声音会突然变得非常大（爆音/惊吓）。
  2. 独占模式下拖动音量条/按键/静音疑似完全无法调节音量。
  3. 整体声音调整手感不够好用（拖拽延迟、缺少百分比、无滚轮调节、全屏纯净舞台和窄窗缺少音量条）。

---

## 1. 根因分析（必须全部根治）

1. **强制锁定 100% 满音量且在智能独占中无开关**：
   - 现状 `lib/presentation/providers/audio_effect_provider.dart` 中：
     `final softwareVolume = config.exclusiveMode == AudioExclusiveMode.always && config.exclusiveSoftwareVolume;`
   - 且 `AudioEffectConfig.exclusiveSoftwareVolume` 默认为 `false`。
   - 导致进入「智能自动独占」后 `_effectiveMpvVolume()` 无视 `_userVolume`（甚至无视静音 `0`！）强行下发 `100.0`，引起瞬间 +18 dB ~ +40 dB 巨幅跳变，且拖动音量条、按 `↑`/`↓`、点击静音全部失效。
2. **无硬件音量控制设备（部分 USB DAC / 蓝牙 / HDMI）在独占时绕过 Windows 系统主音量**：
   - 当音频端点的 `IAudioEndpointVolume::QueryHardwareSupport` 不包含 `ENDPOINT_HARDWARE_SUPPORT_VOLUME` 时，Windows 系统主音量原本是在共享混音器里软件衰减的；切入 WASAPI 独占后系统混音器被绕过，若不补偿系统主音量 dB，响度仍会暴冲。
   - 反之，若端点支持 `ENDPOINT_HARDWARE_SUPPORT_VOLUME`（如主板声卡/带 UAC2 硬件音量的 DAC），硬件音量在共享与独占下都生效，因此不需要重复叠加系统 dB，只需保持软件音量一致即可实现 **0.0 dB 无缝切换**。
3. **音量拖拽排队卡顿 & UI 交互不足**：
   - `PlaybackNotifier.setVolume` 每次 `onChanged` 都串行挂入 `_pending` 并立刻写盘 `SharedPreferences`，高速拖动会积压几十次磁盘写入导致严重迟滞。
   - 底栏 `PlaybackBar` 无数字百分比、无滚轮调节、无锁定态视觉提示、窄窗隐藏音量条；纯净听歌/全屏页 `PureListeningPage` 仅有静音按钮无音量条；悬浮窗 `DesktopMiniWidget` 无法滚轮调音量。

---

## 2. 必须实现的改造清单

### 2.1 配置默认值与平滑迁移（`lib/domain/models/audio_effect_config.dart`）
1. `AudioEffectConfig` 默认值 `exclusiveSoftwareVolume` 改为 **`true`**（开箱即用：安全无暴冲、独占下随时可调音量；将应用音量调至 `100%` 时自动零衰减直出仍可达成 Bit-Perfect）。
2. **旧配置平滑迁移（关键！）**：
   - `toJson()` 新增字段 `'exclusiveVolumeSchema': 2`（同时保留 `'exclusiveSoftwareVolume': exclusiveSoftwareVolume`）。
   - `fromJson()` 若缺失 `'exclusiveVolumeSchema'`（即 `T013`–`T015` 遗留配置，当时 `false` 是旧默认值且智能独占无法改），一律自动迁移为 **`exclusiveSoftwareVolume = true`**；仅当 `json['exclusiveVolumeSchema'] is num && (json['exclusiveVolumeSchema'] as num) >= 2` 时，严格按 `json['exclusiveSoftwareVolume'] == true` 反序列化。
3. **纯净约束**：`lib/domain/` 仍不得引入任何 Flutter/UI/`media_kit`/`window_manager` 依赖。

### 2.2 音频信号路径准确判定（`lib/domain/models/audio_signal_path.dart`）
1. 新增枚举值 `AudioSignalVerdict.exclusiveSoftwareVolume('WASAPI 独占无损（软件音量调节中）')`（保留原有枚举值 `idle`、`bitPerfect`、`exclusiveResampled`、`sharedMixer`、`dspProcessed` 不变）。
2. 在 `AudioSignalPath.evaluate(...)` 中：
   - 保持 `perfect`（`bitPerfect`）条件不变：`exclusive && !dspActive && !replayGainActive && !softwareVolumeActive && source.sampleRate != null && output.sampleRate == source.sampleRate`（即用户将音量拉到 100% 且无系统补偿衰减时，依旧判定为 **Bit-Perfect 原生逐位无损**！）。
   - 若 `exclusive && !dspActive && !replayGainActive && source.sampleRate != null && output.sampleRate == source.sampleRate && softwareVolumeActive`，判定为 **`AudioSignalVerdict.exclusiveSoftwareVolume`**，不再误报 `'WASAPI 独占（设备采样率适配）'`！
   - 仅当采样率确实不匹配（或输出采样率变化）时才报 `AudioSignalVerdict.exclusiveResampled`。
3. 同步更新 `SettingsPage` 中 `verdictColor` 的 `switch` 覆盖 `AudioSignalVerdict.exclusiveSoftwareVolume`（建议使用清爽的青绿色/浅蓝色如 `Color(0xFF38BDF8)`），并在 `detail` 或信号路径提示中说明「将音量拉至 100% 即可严格逐位直通」。

### 2.3 Windows 原生端点音量信息查询（`windows/runner/` & `lib/core/platform/audio_session_monitor.dart`）
1. 在 `windows/runner/audio_session_monitor.h` & `.cpp` 中：
   - 定义 `EndpointVolumeInfo`：
     ```cpp
     struct EndpointVolumeInfo {
       bool available = false;
       bool has_hardware_volume = false;
       bool muted = false;
       double scalar = 1.0;
       double level_db = 0.0;
     };
     ```
   - 抽出复用辅助函数 `ResolveRenderDevice(IMMDeviceEnumerator*, const std::string& device_id)`（支持 `wasapi/{GUID}`、`{0.0.0.00000000}.{GUID}` 与默认 `eConsole` 渲染设备兜底）。
   - 实现 `EndpointVolumeInfo QueryEndpointVolume(const std::string& device_id)`：通过 `device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL, ...)` 读取：
     - `QueryHardwareSupport(&hw_mask)` → `has_hardware_volume = (hw_mask & ENDPOINT_HARDWARE_SUPPORT_VOLUME) != 0`
     - `GetMute(&muted)`
     - `GetMasterVolumeLevelScalar(&scalar)`
     - `GetMasterVolumeLevel(&level_db)`
   - 在 `OtherAudioSessionsSnapshot` 中包含 `EndpointVolumeInfo endpoint_volume;` 并在 `QueryOtherActiveSessions` 内一并填充（同一 `IMMDevice`，零额外枚举开销）。
2. 在 `windows/runner/flutter_window.cpp` 的 `ace_music_player/audio_sessions` MethodChannel 中：
   - 新增方法 `"queryEndpointVolume"`：接收可选 `std::string` `device_id`，立即返回 `EncodableMap`：`available`、`hasHardwareVolume`、`muted`、`scalar`、`levelDb`。
   - `"queryOtherActiveSessions"` 返回 map 新增 `"endpointVolume"` 子 map（同样 5 个字段）。
3. 在 `lib/core/platform/audio_session_monitor.dart` 中：
   - 新增不可变纯数据类 `EndpointVolumeSnapshot`（字段：`available`, `hasHardwareVolume`, `muted`, `scalar`, `levelDb`，及辅助计算属性：
     - `double get exclusiveCompensationDb`: 若 `available && !hasHardwareVolume && !muted && levelDb.isFinite && levelDb < 0`，返回 `(-levelDb).clamp(0.0, 60.0)`；否则返回 `0.0`。
     - `bool get exclusiveSystemMuted`: `available && !hasHardwareVolume && muted`。
   - `OtherAudioSessionsSnapshot` 新增可选字段 `EndpointVolumeSnapshot endpointVolume = const EndpointVolumeSnapshot()`（向后兼容旧构造调用！）。
   - `AudioSessionMonitor` 接口新增：
     `Future<EndpointVolumeSnapshot> queryEndpointVolume({String? audioDeviceId});`
     （`NativeAudioSessionMonitor` 在 Windows 调 MethodChannel，非 Windows 返回 `const EndpointVolumeSnapshot()`）。

### 2.4 音频服务安全音量计算与“先降后升”切换时序（`lib/core/utils/audio_volume_math.dart` + `lib/services/audio/` + `lib/presentation/providers/audio_effect_provider.dart`）
1. 新增纯 Dart 工具文件 `lib/core/utils/audio_volume_math.dart`，抽出可单元测试的纯函数：
   ```dart
   double computeEffectiveMpvVolume({
     required double userVolume,
     required bool exclusive,
     required bool allowSoftwareVolume,
     required double dspHeadroomDb,
     double exclusiveSystemCompensationDb = 0.0,
     bool exclusiveSystemMuted = false,
   })
   ```
   规则（全部严格 clamp 且过滤 `NaN`/`Infinity`）：
   - `final u = userVolume.isFinite ? userVolume.clamp(0.0, 1.0) : 0.8;`
   - **硬规则（静音必须永远生效）**：若 `u <= 0.0`，无论是否独占、无论是否锁定软件音量，一律返回 **`0.0`**！
   - 若 `!exclusive`（共享模式）：
     `u * 100.0 * pow(10.0, -headroom / 60.0)`（结果 clamp `[0.0, 100.0]`）。
   - 若 `exclusive && !allowSoftwareVolume`（用户主动关闭软件音量、严格 100% 直通）：
     返回 **`100.0`**（但上面已保证 `u <= 0` 返回 `0.0`）。
   - 若 `exclusive && allowSoftwareVolume`（默认安全模式）：
     - 若 `exclusiveSystemMuted`：返回 **`0.0`**；
     - 否则：`u * 100.0 * pow(10.0, -comp / 60.0)`（结果 clamp `[0.0, 100.0]`）。
2. 更新 `AudioPlayerService` 与 `MediaKitAudioPlayerService`：
   - `setExclusiveAudio` 签名扩展（保留可选默认参数减少侵入）：
     ```dart
     Future<void> setExclusiveAudio(
       bool enabled, {
       bool allowSoftwareVolume = true,
       double systemCompensationDb = 0.0,
       bool systemMuted = false,
     });
     Future<void> setExclusiveSystemCompensation({
       double compensationDb = 0.0,
       bool muted = false,
     });
     ```
   - **安全切换顺序（"Attenuate first, boost last"，绝不出现瞬间爆音）**：
     - 计算切换前 `prevVol = _effectiveMpvVolume()` 与切换后 `nextVol`。
     - 进入独占 (`enabled == true`)：先关闭 `af`/`replaygain`、设置 `audio-exclusive=yes`；**在 `ao-reload` 之前** 先 `await _player.setVolume(nextVol)`，再 `ao-reload`！
     - 退出独占 (`enabled == false`)：先恢复 `audio-exclusive=no`、`af`、`replaygain`；若 `nextVol <= prevVol` 先 `setVolume(nextVol)` 再 `ao-reload`，若 `nextVol > prevVol` 先 `ao-reload` 切回共享混音后再 `setVolume(nextVol)`！
     - 这样切换瞬间绝不会把未衰减的满幅 PCM 或叠加过高的增益送到输出端。
   - `setExclusiveSystemCompensation` 仅在 `_exclusive && _allowSoftwareVolume` 且补偿值发生显著变化（`> 0.1 dB` 或静音态变更）时平滑调用 `_player.setVolume(_effectiveMpvVolume())`，避免无谓刷属性。
3. 更新 `AudioEffectNotifier`（`lib/presentation/providers/audio_effect_provider.dart`）：
   - **修复智能自动独占硬编码 `false` 的 bug**：
     ```dart
     final softwareVolume = config.exclusiveSoftwareVolume;
     ```
     无论 `autoWhenSolo` 还是 `always`，均尊重 `config.exclusiveSoftwareVolume`！
   - 在 `_apply` 进入独占前（或切换独占配置/设备时），调用 `audioSessionMonitorProvider.queryEndpointVolume(audioDeviceId: config.audioDeviceId)`，将 `exclusiveCompensationDb` 与 `exclusiveSystemMuted` 传入 `audio.setExclusiveAudio(...)`。
   - 在智能自动独占的 `_tick` 期间，如果当前已处于独占且 `config.exclusiveSoftwareVolume == true`，直接利用 `snapshot.endpointVolume` 调用 `audio.setExclusiveSystemCompensation(...)`，确保用户在无硬件音量的 DAC 上调节 Windows 任务栏音量时，独占响度也能在 1 秒内跟进。
   - 在 `AudioEffectState` 中新增便捷只读属性：
     `bool get isVolumeLocked => effectiveExclusiveActive && !config.exclusiveSoftwareVolume;`
     供 UI（底栏/全屏页/悬浮窗）准确展示锁定态。

### 2.5 `PlaybackNotifier` 零卡顿音量调节（`lib/presentation/providers/playback_provider.dart`）
1. 重构 `setVolume(double volume)`：
   - **立即同步更新** `state = state.copyWith(volume: value, isMuted: false)`（UI 120fps 跟手，绝不卡顿）。
   - 新增独立 latest-value 合并下发协程（`_flushVolume()`）：多次高频拖拽只向 `_audio.setVolume(...)` 发送最新值，不再排队挂入 `_pending` 与 `open`/`stop` 互相阻塞，且连续拖拽期间不会积压几十次过期调用。
   - `SharedPreferences` 持久化改用 **300ms 防抖 `Timer`**（`_scheduleVolumeSave()`），`toggleMute()`、`dispose` 或其他 `_save()` 时自动取消旧防抖并写入最新状态。
   - 保持 `setVolume` 返回 `Future<void>` 且 `await setVolume(...)` 仍能等待本次音频下发完成（便于现有单元测试无需魔改即可稳定通过！防抖保存可以在单元测试里或通过 `flush` 妥善处理，注意检查 `test/unit/playback_notifier_test.dart` 对持久化断言的预期，若某单测紧接着 `await setVolume` 就检查 `settings.saved`，可以确保保存时机或提供清晰语义——请务必先读完 `test/unit/playback_notifier_test.dart` 再定精确防抖策略，做到**既拖拽零卡顿又零破坏单测**！）。
2. 新增便捷步进方法 `adjustVolume(double delta)`（基于当前有效音量，静音状态下向上调音时从 `0` 起步并自动取消静音，供滚轮与快捷键复用）。

### 2.6 全场景音量 UI 升级
1. **主底栏 `PlaybackBar`**（`lib/presentation/widgets/playback_bar.dart`）：
   - 监听 `audioEffectProvider.select((s) => s.isVolumeLocked)`：
     - 正常态：顶部小标签左侧 `OUTPUT`，右侧实时等宽百分比（如 `65%` / `MUTE`）；`PrecisionBar` 设为 `height: 20, trackHeight: 3.0, hoverTrackHeight: 5.0, showNeedle: true`；整块音量区包裹 `Listener(onPointerSignal: ...)` 支持鼠标滚轮 `±4%` 微调（向下滚减、向上滚加，同时消费滚动事件防止页面误滚）。
     - 锁定态（`isVolumeLocked == true`，仅在用户手动关闭「独占软件音量」时触发）：显示 `LOCK 100%` 琥珀/绿色微标，滑条禁用（`onChanged: null`）并附带 `Tooltip('独占 100% 满音量直通已锁定；可在「音效与设置」开启软件音量调节')`，静音按钮仍可随时静音。
   - 窄窗口模式（`< 800px`）：在 `transport` 下方或右侧保留紧凑静音按钮 + 迷你音量滑条（保证在 `390×844` 手机尺寸和 `920×620` 桌面尺寸都零溢出）。
2. **纯净听歌页（含全屏）`PureListeningPage`**（`lib/presentation/pages/pure_listening_page.dart`）：
   - 在 `_controls` 底部控制栏静音按钮右侧新增紧凑音量滑条（`key: ValueKey('stage-volume')`，桌面宽屏 `width: 92`，窄屏可略紧凑或按宽度自适应，确保 `390×844` 零溢出）+ 等宽百分比 + 鼠标滚轮支持（滚动同时调用 `_wake()` 保持 HUD 唤醒）。锁定态同样清晰展示 `100%` 锁定提示。
3. **桌面悬浮窗 `DesktopMiniWidget`**（`lib/presentation/widgets/desktop_mini_widget.dart`）：
   - 转为轻量 `ConsumerStatefulWidget`（或局部状态），支持在悬浮窗任意区域滚动鼠标滚轮以 `±4%` 调节音量，并短暂显示清爽的音量提示胶囊（约 `1.2s` 自动淡出，例如 `音量 68%` / `静音` / `独占锁定 100%`），确保 `380×86` 与 `300×76` 均零溢出。
4. **设置页 `SettingsPage`**（`lib/presentation/pages/settings_page.dart`）：
   - 当 `config.exclusiveMode != AudioExclusiveMode.off`（智能自动独占与始终强制独占均显示！）展示 `SwitchListTile(key: ValueKey('audio-exclusive-softvol'))`：
     - 标题：`独占模式下允许软件音量调节（推荐）`
     - 副标题：开启时提示「避免共享↔独占切换音量突变，应用音量条与滚轮随时可调；调至 100% 仍为 Bit-Perfect 逐位无损」；关闭时醒目提示「已锁定 100% 满音量严格逐位直通！请先调低耳放/系统硬件音量，应用内音量滑条将锁定」。
   - 更新 `verdictColor` 支持 `AudioSignalVerdict.exclusiveSoftwareVolume`。

---

## 3. 测试与验收标准（必须全部通过）

1. **新增 / 更新单元测试**：
   - `test/unit/audio_volume_math_test.dart`（新增）：
     - 验证静音 `userVolume == 0` 在所有模式下（含严格锁定 100% 独占）均输出 `0.0`。
     - 验证默认独占（`allowSoftwareVolume: true`）在有硬件音量设备（`comp = 0`）下与共享模式输出完全一致（0 dB 跳变）。
     - 验证无硬件音量设备（`comp = 18 dB` / `systemMuted = true`）下的 dB 精确换算与静音保护。
     - 验证 `userVolume == 1.0, comp == 0.0` 时输出严格 `100.0`（Bit-Perfect）。
     - 验证 `NaN` / 越界输入安全钳位。
   - `test/unit/audio_effect_config_test.dart`（或现有配置单测）：
     - 验证新默认 `exclusiveSoftwareVolume == true`。
     - 验证旧 JSON（无 `exclusiveVolumeSchema` 且含 `exclusiveSoftwareVolume: false`）自动迁移为 `true`。
     - 验证新 JSON（`exclusiveVolumeSchema: 2` 且 `exclusiveSoftwareVolume: false`）准确保留 `false`。
   - `test/unit/audio_signal_path_test.dart`（或现有信号路径单测）：
     - 验证 WASAPI 独占 + 同采样率 + `softwareVolumeActive: true` 判定为 `AudioSignalVerdict.exclusiveSoftwareVolume`，而 `softwareVolumeActive: false` 判定为 `AudioSignalVerdict.bitPerfect`。
   - `test/unit/audio_effect_notifier_test.dart`：
     - 验证「智能自动独占」切入独占时默认 `allowSoftwareVolume: true`，并把 `queryEndpointVolume` 补偿传给 `setExclusiveAudio`；轮询期间无硬件音量端点系统音量变化时调用 `setExclusiveSystemCompensation`。
     - 验证用户主动关闭 `exclusiveSoftwareVolume` 后，在智能独占和始终独占下均生效且 `state.isVolumeLocked == true`。
   - `test/unit/playback_notifier_test.dart`：
     - 验证高频连续调用 `setVolume` 立即同步更新 UI 状态、合并下发至音频服务，且最终音量正确落盘；验证 `adjustVolume` 静音唤醒与边界钳位。
2. **新增 / 更新 Widget 测试**：
   - `test/widget/settings_page_test.dart`：验证智能自动独占下也显示 `audio-exclusive-softvol` 开关且默认开启。
   - `test/widget/desktop_mini_widget_test.dart`：验证 `380×86` 与 `300×76` 零溢出 + 滚轮调节音量生效。
   - `test/widget/pure_listening_page_test.dart`：验证纯净听歌页含 `stage-volume` 滑条且在桌面与 `390×844` 下零溢出。
   - `test/widget/app_smoke_test.dart`（或新增 `playback_bar_volume_test.dart`）：验证底栏音量百分比展示、滚轮微调、以及 `isVolumeLocked == true` 时锁定禁用与提示。
3. **命令校验（必须全部零报错通过）**：
   - `dart format lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（验证 C++ 新增 `QueryEndpointVolume` 编译链接通过）
   - `lib/domain/` 纯净性检查通过
   - `git diff --check` 无空白错误
4. **交付总结**：完成后在 `docs/tasks/reports/T016-seamless-exclusive-volume-and-controls-report.md` 写入精简验收报告，并在控制台输出修改文件列表、测试结果与风险说明。
