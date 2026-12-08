# T019 — Windows 音频输出终极重构（Rhine 高精系统 MixFormat 共享无损 + Folia 干净手动独占与彻底释放）

- **所属阶段**：阶段 4 音频内核收官（Windows 端稳定性与音质最终打磨）
- **指派对象**：Codex（默认模型 `gpt-6.2-sol`）
- **前置提交**：`ea0ce78`
- **架构来源与决策**：
  - 经逐行研读 `MikeQu223/Rhine-Music-Database`（`WindowsAudioOutput.cpp` / `AudioOutputFormat.cpp` / `AudioPcmOutput.cpp`）与 `chthollyphile/folia-major`（`mpvArgs.cjs` / `mpvSession.cjs`）并经用户确认，**正式下线会因 Windows 内核 `AUDCLNT_E_DEVICE_INVALIDATED` 误伤其他软件的「智能自动独占」**，收敛为两档发烧级清晰模式：
    1. **高精共享无损（默认推荐）**（借鉴 Rhine）：原生读取当前声卡 `IAudioClient::GetMixFormat()` 真实采样率，在应用内通过 `libmpv` 128-tap 64-bit Kaiser 重采样 1:1 匹配系统混音格式（绕开 Windows 劣质系统 SRC），并默认施加 `-0.6 dB` 共享余量彻底避开 Windows `CAudioLimiter` 限幅失真；100% 与所有浏览器/游戏/语音软件和平共存。
    2. **WASAPI 独占直通（纯听歌可选）**（借鉴 Folia + Rhine）：显式手动开关；关闭 `audio-stream-silence`，且在「独占 ↔ 共享」切换时**先彻底 `stop()` 销毁独占 `IAudioClient` 句柄并等待 180ms 让 Windows 音频服务恢复共享引擎，再在原毫秒位置无缝续播**，彻底消除切回共享时的句柄竞态与残留锁死。

---

## 1. 必须实现的改造清单

### 1.1 下线「智能自动独占」并清理轮询与 SMTC 冗余代码
1. **`lib/domain/models/audio_effect_config.dart`**：
   - `AudioExclusiveMode` 收敛为两项（保持枚举名与 JSON 键兼容）：
     - `off('高精共享无损（推荐）')`
     - `always('WASAPI 独占直通（纯听歌）')`
   - **旧配置无缝迁移**：`AudioEffectConfig.fromJson` 遇到历史保存的 `'autoWhenSolo'`（或任何未知值）一律安全回落至 **`AudioExclusiveMode.off`**；保留 `exclusiveVolumeSchema >= 2` 迁移逻辑与 `exclusiveSoftwareVolume = true` 默认值。
2. **清理不再需要的智能独占仲裁与 SMTC 轮询**：
   - 删除 `lib/core/utils/smart_exclusive_arbiter.dart` 与 `test/unit/smart_exclusive_arbiter_test.dart`。
   - 精简 `windows/runner/audio_session_monitor.h` / `.cpp`、`windows/runner/flutter_window.h` / `.cpp`、`windows/runner/CMakeLists.txt`：
     - 移除 `SmtcWorker`、`RequestSmtcSnapshot`、`ReadSmtcSnapshot`、`QueryOtherActiveSessions`、`kSmtcTimer`、`kSmtcReadyMessage`、`FinishAudioSessionsQuery` 及 `CMakeLists.txt` 中不再需要的 `windowsapp`（若无其他 WinRT 引用则移除；请先 `git grep winrt` 确认无其他使用）。
     - 保留并增强 `ace_music_player/audio_sessions` MethodChannel 的 `queryEndpointVolume` 方法（见 1.2）。
   - 精简 `lib/core/platform/audio_session_monitor.dart`：保留 `AudioSessionMonitor`（含 `queryEndpointVolume({String? audioDeviceId})`）及 `NativeAudioSessionMonitor`，移除 `queryOtherActiveSessions` 与 `OtherAudioSessionsSnapshot`。
   - 精简 `lib/presentation/providers/audio_effect_provider.dart`：移除 900ms `Timer.periodic`、`SmartExclusiveArbiter`、`_tick`、`smartExclusiveHint` 轮询逻辑；`effectiveExclusiveActive` 清晰等价于 `Platform.isWindows && config.exclusiveMode == AudioExclusiveMode.always`（或通过可测能力标志 / `config.exclusiveMode == AudioExclusiveMode.always`，注意保留现有非 Windows 平台安全行为与单测可注入性！）。

### 1.2 Windows 原生查询声卡真实 `IAudioClient::GetMixFormat()`（借鉴 Rhine `AudioOutputFormat.cpp`）
1. **`windows/runner/audio_session_monitor.h` & `.cpp`**：
   - 包含 `<audioclient.h>` 与 `<ksmedia.h>`。
   - 扩展 `EndpointVolumeInfo` 增加系统共享混音格式字段：
     ```cpp
     struct EndpointVolumeInfo {
       bool available = false;
       bool has_hardware_volume = false;
       bool muted = false;
       double scalar = 1.0;
       double level_db = 0.0;
       int mix_sample_rate = 0;
       int mix_channels = 0;
       int mix_bits_per_sample = 0;
       bool mix_is_float = false;
     };
     ```
   - 在 `ReadEndpointVolume(IMMDevice* device)` 中，除 `IAudioEndpointVolume` 外，再激活 `IAudioClient` 调用 `GetMixFormat(&mix)`：
     - 读取 `mix->nSamplesPerSec`、`mix->nChannels`、`mix->wBitsPerSample`；
     - 判断 `WAVE_FORMAT_IEEE_FLOAT` 或 `WAVE_FORMAT_EXTENSIBLE` + `KSDATAFORMAT_SUBTYPE_IEEE_FLOAT` 设置 `mix_is_float`；
     - 必须 `CoTaskMemFree(mix)` 防内存泄漏；
     - 若 `IAudioEndpointVolume` 或 `IAudioClient::GetMixFormat` 任一失败，另一方的有效数据仍可独立返回（例如只要拿到任意一方即可返回，绝不互相拖垮）。
   - 在 `windows/runner/flutter_window.cpp` 的 `"queryEndpointVolume"` 返回 map 新增：
     `"mixSampleRate"`（int）、`"mixChannels"`（int）、`"mixBitsPerSample"`（int）、`"mixIsFloat"`（bool）。
2. **`lib/core/platform/endpoint_volume_snapshot.dart` & `audio_session_monitor.dart`**：
   - `EndpointVolumeSnapshot` 新增可选字段（全部带安全默认值，不破坏旧构造）：
     - `int mixSampleRate = 0`
     - `int mixChannels = 0`
     - `int mixBitsPerSample = 0`
     - `bool mixIsFloat = false`
   - 新增便捷属性：
     - `bool get hasValidMixSampleRate => mixSampleRate >= 8000 && mixSampleRate <= 384000;`
   - 在 `NativeAudioSessionMonitor._decodeEndpoint` 解析上述 4 个字段。

### 1.3 共享模式 `-0.6 dB` 防 `CAudioLimiter` 余量与精准信号路径判定
1. **`lib/core/utils/audio_volume_math.dart`**：
   - 定义常量 `const double windowsSharedLimiterHeadroomDb = 0.6;`。
   - 扩展 `computeEffectiveMpvVolume(...)` 增加可选参数 `double sharedLimiterHeadroomDb = 0.0`：
     - 共享模式（`!exclusive`）：有效余量 `attenuation = math.max(dspHeadroomDb, sharedLimiterHeadroomDb)`（两者均先做 `isFinite` 与 `clamp(0.0, 60.0)`）；
     - 独占模式（`exclusive`）：**不应用** `sharedLimiterHeadroomDb`（保持 `exclusiveSystemCompensationDb` 原逻辑；当 `userVolume == 1.0` 且 `exclusiveSystemCompensationDb == 0.0` 时严格输出 `100.0` 实现 Bit-Perfect！）。
     - 静音铁律保持：`userVolume == 0` 永远返回 `0.0`。
2. **`lib/domain/models/audio_signal_path.dart`**：
   - 新增枚举值 `AudioSignalVerdict.highPrecisionShared('高精共享无损（匹配系统混音）')`（保留 `idle`、`bitPerfect`、`exclusiveSoftwareVolume`、`exclusiveResampled`、`sharedMixer`、`dspProcessed`、`mobileDirect`）。
   - `AudioSignalPath` 新增只读字段：`int? sharedMixSampleRate`、`double sharedLimiterHeadroomDb`（带默认 `null` / `0`）。
   - `AudioSignalPath.evaluate(...)` 新增可选参数 `int? sharedMixSampleRate`、`double sharedLimiterHeadroomDb = 0`：
     - 当 `!dspActive && !exclusive && driver.toLowerCase() == 'wasapi'` 且 `sharedMixSampleRate != null && sharedMixSampleRate > 0 && output.sampleRate == sharedMixSampleRate`：判定为 **`AudioSignalVerdict.highPrecisionShared`**，并在 `detail` 中清晰体现匹配后的系统采样率与防限幅余量（例如 `· 128-tap 匹配系统 48.0 kHz · -0.6 dB 防限幅`）。
     - 其他 WASAPI 共享未匹配场景仍归为 `AudioSignalVerdict.sharedMixer('系统共享混音模式')`。
   - 同步移除 `smartExclusiveHint` 及 `withSmartExclusiveHint`（若无外部引用），并更新 `SettingsPage` 中 `verdictColor` 的 `switch` 覆盖 `AudioSignalVerdict.highPrecisionShared`（使用明快清澈的青绿色 `Color(0xFF2DD4BF)`）。

### 1.4 彻底修复 `MediaKitAudioPlayerService` 独占释放与高精共享重采样
1. **`lib/services/audio/audio_player_service.dart`**：
   - 新增方法（或扩展 `setExclusiveAudio` 参数）：
     ```dart
     Future<void> setSharedOutputTarget({
       int? mixSampleRate,
       double limiterHeadroomDb = 0.0,
     });
     ```
     并在 `setExclusiveAudio` 增加可选参数 `int? sharedMixSampleRate`（向后兼容）。
2. **`lib/services/audio/media_kit_audio_player_service.dart`**（核心修复！）：
   - **关闭 `'audio-stream-silence'`**（设为 `'no'`，与 `folia-major` 一致！绝不在暂停/空闲时持续霸占 WASAPI 声卡句柄）。
   - 记录当前已加载的本地文件路径 `_currentFilePath`（`open(filePath)` 时记录，`stop()` 时仅在用户显式调用 `stop()` 清空，内部重开时保留）。
   - **共享模式匹配系统 `MixFormat`**：
     - 在 Windows 共享模式下，当 `_sharedMixSampleRate` 有效（`8000..384000`）时，设置 `native.setProperty('audio-samplerate', '$_sharedMixSampleRate')`；进入独占模式或无有效值时设回 `'0'`（自动跟随源音频原生采样率）。
     - 在 Windows 共享模式下使用 `_sharedLimiterHeadroomDb`（由 `AudioEffectNotifier` 下发 `windowsSharedLimiterHeadroomDb = 0.6`），进入独占时自动不叠加。
   - **独占 ↔ 共享 彻底释放句柄与无缝续播流程（核心解决「切回混合其他软件仍无声」）**：
     - 当 `enabled != _exclusive` 时（特别是 `true → false` 离开独占模式）：
       1. 若当前存在已加载媒体（`_currentFilePath != null` 且非 idle）：
          - 标记 `_reopeningOutput = true`；
          - 在 `completedStream`、`playingStream`、`positionStream`、`durationStream` 上通过 `.where((_) => !_reopeningOutput)` 屏蔽重开瞬间的伪状态抖动（防止误触发切下一首或进度归零闪烁！）；
          - 记录 `wasPlaying = _player.state.playing`、`resumePosition = _player.state.position` 与 `filePath = _currentFilePath!`；
          - **先调用 `await _player.stop()`** 彻底销毁 `libmpv` 内部的 `ao_wasapi` 与 `IAudioClient` 独占句柄；
          - 若是从独占切回共享（`_exclusive && !enabled`），等待 **`Duration(milliseconds: 180)`** 让 Windows `AudioSrv` 彻底完成独占→共享切换！
       2. 在无活跃 AO 的干净状态下写入新属性（**不再叠加多余的 `ao-reload` 造成二次重开竞态**！）：
          - 先按“先降后升”安全策略调整音量（若 `nextVol < prevVol` 提前调低）；
          - 设置 `audio-exclusive` (`'yes'` / `'no'`) 并校验返回值；
          - 设置 `audio-samplerate` (`enabled ? '0' : (有效混音率或 '0')`)；
          - 同步 `af`、`replaygain`、`volume`；
          - 更新内部状态 `_exclusive` / `_allowSoftwareVolume` / `_systemCompensationDb` / `_systemMuted`；
       3. 若第 1 步有已加载文件且文件仍存在：
          - 使用 `await _player.open(Media(filePath, start: resumePosition > Duration.zero ? resumePosition : null), play: wasPlaying)` 无缝从原位置续播；
          - 在 `finally` 中清除 `_reopeningOutput = false` 并调用 `_scheduleRefresh()`。
     - 若仅调整独占内软件音量/系统补偿（`enabled == _exclusive`），无需 `stop()` 重开，直接安全写入 `_writeVolume(nextVol)` 即可（零中断）。
   - **切换音频输出设备 `setAudioDevice(deviceId)`**：
     - 若当前处于独占模式且已加载曲目，同样先 `stop()` 彻底释放旧设备的独占句柄再切换 `audio-device` 并无缝从原位置重开，防止旧声卡被锁死！

### 1.5 `AudioEffectNotifier` 与 `SettingsPage` 同步升级
1. **`lib/presentation/providers/audio_effect_provider.dart`**：
   - 初始化与每次配置/设备更新时（Windows 下），调用 `audioSessionMonitorProvider.queryEndpointVolume(audioDeviceId: config.audioDeviceId)`：
     - 共享模式：将 `endpoint.hasValidMixSampleRate ? endpoint.mixSampleRate : null` 与 `windowsSharedLimiterHeadroomDb`（`0.6`）下发给 `audio.setSharedOutputTarget(...)`；
     - 独占模式：将 `allowSoftwareVolume`、`exclusiveCompensationDb`、`exclusiveSystemMuted` 下发给 `audio.setExclusiveAudio(...)`。
2. **`lib/presentation/pages/settings_page.dart`**：
   - Windows 输出模式切换器精简为清晰两档 `ChoiceChip`：
     - `高精共享无损（推荐）`（`key: ValueKey('audio-exclusive-off')`）
     - `WASAPI 独占直通`（`key: ValueKey('audio-exclusive-always')`）
   - 移除 `audio-exclusive-auto` 与 `smart-exclusive-hint`。
   - 说明文案清晰诚实：
     - 说明高精共享模式已自动匹配 Windows 系统混音采样率并避开系统防削波限幅，日常听歌推荐，与浏览器/游戏/语音 100% 兼容；
     - 说明 WASAPI 独占仅建议专心听歌或外接解码耳放时手动开启；若开启期间有其他网页/游戏被系统断开，切回高精共享后如该软件仍无声，刷新网页或重新点一次播放即可恢复（Windows 内核机制限制）。
   - 实时信号路径卡片中更新底部技术摘要：显示当前匹配的系统混音率（若有）与防削波余量。

---

## 2. 测试与验收标准（必须全部通过）

1. **新增 / 更新单元测试**：
   - `test/unit/audio_volume_math_test.dart`：补充 `sharedLimiterHeadroomDb = 0.6` 在共享模式生效、与 EQ headroom 取最大值、在独占模式下绝不叠加（100% 仍为 `100.0` Bit-Perfect）的断言。
   - `test/unit/audio_effect_test.dart`：
     - 验证旧 JSON `'exclusiveMode': 'autoWhenSolo'` 安全迁移为 `AudioExclusiveMode.off`；
     - 验证 `AudioSignalPath.evaluate` 在 WASAPI 共享 + `output.sampleRate == sharedMixSampleRate` 时判定为 `AudioSignalVerdict.highPrecisionShared`，在未匹配时仍为 `AudioSignalVerdict.sharedMixer`。
   - `test/unit/audio_effect_notifier_test.dart`：
     - 重写原智能独占轮询用例，验证：启动与切设备时查询 `queryEndpointVolume` 并将 `mixSampleRate` + `0.6 dB` 限幅余量下发给 `setSharedOutputTarget`；手动开启/关闭独占时正确旁路与恢复 DSP，无任何后台定时器残留。
2. **更新 Widget 测试**：
   - `test/widget/settings_page_test.dart`：验证设置页仅显示两档输出模式（`audio-exclusive-off` 与 `audio-exclusive-always`，不存在 `audio-exclusive-auto`），切换独占正常显示/隐藏软件音量开关与提示。
3. **命令校验（必须全部零报错通过）**：
   - `dart format lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（验证简化后的 Windows C++ `audio_session_monitor.cpp` + `IAudioClient::GetMixFormat` 与 `flutter_window.cpp` 编译链接通过）
   - `lib/domain/` 纯净性检查通过
   - `git diff --check` 无空白问题
4. **文档与报告**：
   - 同步更新 `docs/ARCHITECTURE.md` 第 4.4 节为最新「Rhine 高精系统 MixFormat 共享 + Folia 干净手动独占」架构说明；
   - 在 `docs/tasks/reports/T019-windows-hifi-shared-mixformat-and-clean-exclusive-report.md` 写入简洁验收报告。
