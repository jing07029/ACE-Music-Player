# T013 — Hi-Fi WASAPI 独占直通与信号路径（参考 folia-major）+ 10 段 ISO 均衡器 + 全屏操控与最小化悬浮窗修复

- **阶段**：阶段 4（Hi-Fi 音频控制重构与桌面操控完善）
- **前置条件**：`T012` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
精准解决用户实机体验反馈的 4 项问题，并直接吸收参考项目 `chthollyphile/folia-major`（`electron/hifi/mpvArgs.cjs`、`mpvSession.cjs`、`HifiSignalPathPanel.tsx`、`src/utils/audioEqualizer.ts`、`src/utils/audioPresets.ts`）经过验证的音频控制与信号路径设计：
1. **修复最小化看不到悬浮窗**：支持**最小化 (`_`) 与关闭 (`×`)** 两种入口切换桌面悬浮窗（含原生 Win32 `WM_SYSCOMMAND/SC_MINIMIZE` 拦截），在 `enterDesktopMiniMode` 中显式 `ShowWindow(hwnd, SW_SHOWNA)` + `ForceRedraw()` 修复画面不可见风险，并提供悬浮层级切换（「仅贴桌面底层，不遮挡其他软件」vs「置顶悬浮，随时可见」）及顶部栏/底栏一键切迷你窗按钮。
2. **全屏模式恢复切歌/暂停操控**：全屏时仍严格隐藏系统标题栏与最小化/最大化/关闭按键，但保留/恢复纯净舞台底部自动隐藏操控胶囊（`stage-bottom-hud`，鼠标移入显现切歌/暂停/进度条，静止 3.5s 自动淡出）与主界面底部播放条，确保全屏听歌操控顺手。
3. **参考 `folia-major` 重构真正的 Hi-Fi WASAPI 独占无损直通 + 实时信号路径裁决**：明确区分「WASAPI 独占逐位直通（Bit-Perfect 无损）」与「系统共享混音器（非无损）」；开启独占直通时严格旁路全部 DSP/EQ/ReplayGain/软件音量（默认锁定 `volume=100` 硬件直通，可选开启独占软件音量），支持实时选择 Windows WASAPI 输出设备（`audio-device-list`），并展示实时信号路径裁决面板（源格式 → 输出驱动/采样率/格式 → 诚实裁决结果）。
4. **参考 `folia-major` 升级 10 段 ISO 倍频程参量均衡器与专业调音预设**：移除原有效果微弱且虚假的声场滑块，升级为 `31Hz ~ 16kHz` 标准 10 段 1-Octave（`t=o:w=1.0`）64 位 `doublep` 均衡器与 8 套差异鲜明、听感立竿见影的调音预设（兼容旧 5 段 JSON 配置迁移），并优化防削波余量算法兼顾零破音与饱满响度。

---

## 2. 具体要求

### 2.1 修复最小化/关闭悬浮窗与可见性

#### A. Domain 层（纯 Dart）
1. 扩展 `lib/domain/models/window_preferences.dart`：
   - 新增字段（全部向后兼容旧 JSON）：
     - `minimizeToDesktopWidgetOnMinimize: bool`（默认 `false`）
     - `miniWidgetAlwaysOnTop: bool`（默认 `false`，`false` = 仅贴桌面底层 `HWND_BOTTOM` 不遮挡其他软件，`true` = `HWND_TOPMOST` 置顶悬浮）
   - 同步更新 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。

#### B. Windows 原生 Runner（`windows/runner/flutter_window.h` & `windows/runner/flutter_window.cpp`）
1. 新增成员变量：
   - `bool intercept_minimize_ = false;`
   - `bool mini_always_on_top_ = false;`
2. 在 `'ace_music_player/desktop_mini'` 通道扩展方法：
   - `setInterceptMinimize`（参数 `bool`）：更新 `intercept_minimize_`；
   - `enterDesktopMiniMode`（参数可选 `bool alwaysOnTop`，缺失时默认为 `false`）：
     - 更新 `mini_always_on_top_ = alwaysOnTop;`；
     - 在 `ShowWindow(hwnd, SW_HIDE)` + 样式切换之后：
       - 若 `mini_always_on_top_` 为 `true`，`GWL_EXSTYLE` 含 `WS_EX_TOOLWINDOW | WS_EX_TOPMOST`（移出 `WS_EX_APPWINDOW`），`SetWindowPos(hwnd, HWND_TOPMOST, x, y, width, height, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW)`；
       - 若 `mini_always_on_top_` 为 `false`，`GWL_EXSTYLE` 含 `WS_EX_TOOLWINDOW`（移出 `WS_EX_TOPMOST | WS_EX_APPWINDOW`），先 `SetWindowPos(hwnd, HWND_NOTOPMOST, ...)`，再 `SetWindowPos(hwnd, HWND_BOTTOM, x, y, width, height, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW)`；
     - 紧接着显式调用 `ShowWindow(hwnd, SW_SHOWNA);` 与 `if (flutter_controller_) flutter_controller_->ForceRedraw();`，确保 Flutter 视图立即重绘可见！
   - `setMiniAlwaysOnTop`（参数 `bool`）：更新 `mini_always_on_top_`，若当前已在 `desktop_mini_mode_`，立即调用 `SetWindowPos` 切换 `HWND_TOPMOST` / `HWND_BOTTOM` 并 `ForceRedraw()`。
3. 在 `FlutterWindow::MessageHandler` 中：
   - 拦截最小化：`if (message == WM_SYSCOMMAND && (wparam & 0xFFF0) == SC_MINIMIZE && intercept_minimize_ && !desktop_mini_mode_)` -> 若 `mini_channel_` 有效则回调 `'onMinimizeRequested'` 并 `return 0;`；
   - 更新 `WM_WINDOWPOSCHANGING`：当 `desktop_mini_mode_ == true` 时，若 `mini_always_on_top_` 为 `true` 则锁定 `pos->hwndInsertAfter = HWND_TOPMOST`，否则锁定 `pos->hwndInsertAfter = HWND_BOTTOM`，均清除 `SWP_NOZORDER`！

#### C. Platform、Provider 与 UI
1. 更新 `lib/core/platform/platform_service.dart` 与 `test/support/playback_fakes.dart`：
   - `DesktopWindowController` 新增：
     - `Stream<void> get minimizeRequestedStream;`
     - `Future<void> setInterceptMinimize(bool enabled);`
     - `Future<void> setMiniAlwaysOnTop(bool alwaysOnTop);`
   - `enterDesktopMiniMode({bool alwaysOnTop = false})` 传入 `alwaysOnTop` 标志。
2. 更新 `lib/presentation/providers/window_provider.dart`：
   - 在 `build()` 中同步订阅 `_controller.minimizeRequestedStream`（并在 `ref.onDispose` 取消），触发 `minimize()`；
   - 启动及更新配置时同步下发 `setInterceptMinimize(prefs.minimizeToDesktopWidgetOnMinimize)` 与 `setMiniAlwaysOnTop(prefs.miniWidgetAlwaysOnTop)`；
   - 新增 `setMinimizeToDesktopWidgetOnMinimize(bool enabled)`、`setMiniAlwaysOnTop(bool enabled)`；
   - 更新 `minimize()`：当 `state.preferences.minimizeToDesktopWidgetOnMinimize && !state.isDesktopMiniMode` 时直接调用 `enterDesktopMiniMode()`，否则执行 `_controller.minimize()`！
   - `enterDesktopMiniMode()` 传递 `alwaysOnTop: state.preferences.miniWidgetAlwaysOnTop`。
3. 更新 `lib/presentation/pages/settings_page.dart`（「窗口与显示设置」卡片）：
   - 新增开关：`最小化主窗口时切换桌面悬浮窗`（key: `const ValueKey('desktop-mini-on-minimize')`）；
   - 保留开关：`关闭主窗口时保留桌面悬浮窗`（key: `const ValueKey('desktop-mini-on-close')`）；
   - 新增开关：`桌面悬浮窗置顶显示（否则仅贴桌面底层）`（key: `const ValueKey('desktop-mini-always-on-top')`，副标题说明：`关闭时仅贴于桌面底层（切回桌面可见、绝不遮挡其他软件）；开启后置顶显示在所有窗口上方`）。
4. 更新 `lib/presentation/widgets/desktop_title_bar.dart`：
   - 在无边框标题栏的最小化按钮左侧增加一个紧凑的「切换桌面悬浮窗」小按钮（tooltip `'切换桌面悬浮窗'`，调用 `windows.enterDesktopMiniMode()`），方便一键体验。

---

### 2.2 全屏模式保留切歌/暂停操控（隐藏窗口装饰按键）
1. 更新 `lib/presentation/pages/pure_listening_page.dart`：
   - **全屏模式下始终渲染底部自动隐藏操控胶囊 `stage-bottom-hud`**（移除 `if (!isFullScreen)` 限制！）。鼠标移动时平滑浮现上一首 / 播放暂停 / 下一首 / 模式 / 进度条 / 音量，鼠标静止 3.5s 后随 `_hudVisible` 自动淡出，不挡壁纸！
   - 全屏模式下顶部 HUD **继续严格隐藏** 最小化 / 最大化 / 关闭等窗口按键。
   - 相应调整 `bottomReserve` 与极简模式歌词/曲目卡片底部留白，避免与底部操控栏重叠。
2. 更新 `lib/presentation/shell/app_shell.dart`：
   - 全屏模式下**保留底部 `PlaybackBar`**（移除 `if (!isFullScreen)` 对 `PlaybackBar` 的隐藏），同时继续严格隐藏顶部 `DesktopTitleBar`（确保全屏无最小化/最大化/关闭按键）。

---

### 2.3 参考 `folia-major` 重构 Hi-Fi WASAPI 独占无损直通与 10 段 ISO 均衡器

#### A. 纯 Dart 模型（`lib/domain/models/`，严禁引入 UI/平台依赖）
1. 新建 `lib/domain/models/audio_signal_path.dart`：
   - `AudioOutputDevice`（`name: String`, `description: String`），含 `AudioOutputDevice.auto`（`name: 'auto'`, `description: '自动选择系统默认设备'`）；
   - `AudioFormatSnapshot`（`sampleRate: int?`, `channels: String?`, `channelCount: int?`, `format: String?`），提供格式化显示方法如 `44.1 kHz / s16 / stereo`；
   - `AudioSignalVerdict` 枚举：
     - `idle('待机')`
     - `bitPerfect('Bit-Perfect 原生逐位无损')`
     - `exclusiveResampled('WASAPI 独占（设备采样率适配）')`
     - `sharedMixer('经过系统共享混音器（非独占无损）')`
     - `dspProcessed('10 段均衡器调音处理中')`
   - `AudioSignalPath` 不可变模型（`source`, `output`, `driver`, `deviceName`, `exclusiveActive`, `dspActive`, `replayGainActive`, `softwareVolumeActive`, `verdict`, `detail`）及纯 Dart 裁决工厂 `AudioSignalPath.evaluate(...)`：
     - 只有当 `exclusiveActive && !dspActive && !replayGainActive && !softwareVolumeActive && source.sampleRate != null && output.sampleRate == source.sampleRate` 时才裁决为 `AudioSignalVerdict.bitPerfect`！
     - 若 `!exclusiveActive && !dspActive` 诚实裁决为 `AudioSignalVerdict.sharedMixer`（绝不把共享模式宣称为无损！）。
2. 升级 `lib/domain/models/audio_effect_config.dart`：
   - 将 `eqBandFrequencies` 升级为 `folia-major` 同款标准 10 段 ISO 倍频程：`const eqBandFrequencies = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000];` 与标签 `const eqBandLabels = ['31Hz', '62Hz', '125Hz', '250Hz', '500Hz', '1kHz', '2kHz', '4kHz', '8kHz', '16kHz'];`；
   - `AudioEffectPreset` 保留已有全部枚举值并新增 `lofi('复古 Lo-Fi')`（共 9 项含 `custom`），8 套内置预设全部升级为参考 `folia-major/src/utils/audioPresets.ts` 的 10 段曲线：
     - `pureDirect`: `[0, 0, 0, 0, 0, 0, 0, 0, 0, 0]`
     - `bassBoost`: `[6, 5, 3, 1, 0, -1, -1, 0, 1, 2]`
     - `vocalClear`: `[-2, -1, 0, 2, 4, 4, 3, 1, 0, -1]`
     - `concertHall`: `[2, 2, 1, 0, -1, -1, 1, 2, 2, 1]`
     - `acgBright`: `[1, 1, 0, -1, 0, 1, 2, 3.5, 4, 3]`
     - `stereoStudio`: `[1, 0, -1, -1, 0, 1, 2, 2.5, 3, 2]`
     - `lofi`: `[-4, -2, 0, 2, 3, 2, 0, -3, -7, -10]`
     - `lateNight`: `[-4, -2, 0, 1, 2, 1, 0, -1, -3, -4]`（`loudnessNormalization: true`）
   - 新增字段（全部兼容旧 JSON）：
     - `audioDeviceId: String`（默认 `'auto'`）
     - `exclusiveSoftwareVolume: bool`（默认 `false`，独占模式默认硬件直通满音量 `100`）
   - 兼容旧 5 段 `eqGains` JSON：若读取到长度为 5 的旧数组 `[g0, g1, g2, g3, g4]`，自动平滑映射到 10 段 `[g0, g0, g1, g1, g2, g2, g3, g3, g4, g4]`，避免老用户配置丢失或越界！
   - 保留 `stereoWidth` / `spatialReverb` 字段在模型中以维持向后序列化兼容（默认 `1.0` / `0.0`），但**不再在滤镜中做虚假 0.2dB 伪声场**、**不再在 UI 中展示无效虚假滑块**。

#### B. 滤镜构图与防削波余量（`lib/core/utils/audio_filter_builder.dart`）
1. `buildMpvAudioFilterGraph(AudioEffectConfig config)`：
   - 若 **`config.exclusiveAudioMode || !config.enabled`**，直接返回 `''`（Hi-Fi 独占直通与原声直出严格零滤波！）；
   - 遍历 10 段 `eqBandFrequencies`，对 `gain.abs() >= 0.1` 的频段生成 1-Octave 倍频程参量滤镜：`'equalizer=f=$freq:t=o:w=1.0:g=${gain.toStringAsFixed(1)}'`；
   - 若滤镜非空，返回 `'format=format=doublep,lavfi=[${filters.join(',')}]'`；全 0 返回 `''`。
2. `computeDspHeadroomDb(AudioEffectConfig config)`：
   - 若 **`config.exclusiveAudioMode || !config.enabled`**，返回 `0.0`；
   - 找出 10 段中最大正增益 `maxPositive`；若 `<= 0` 返回 `0.0`；
   - 返回 `(maxPositive * 0.65 + 0.5).clamp(0.0, 8.0)`（兼顾防削波无杂音与饱满响度，避免过度压低音量导致听感发虚！）。

#### C. 音频服务重构（`lib/services/audio/audio_player_service.dart` & `media_kit_audio_player_service.dart`）
1. 在 `AudioPlayerService` 新增（同步更新 `FakeAudioPlayerService`）：
   - `Stream<AudioSignalPath> get signalPathStream;`
   - `Stream<List<AudioOutputDevice>> get audioDevicesStream;`
   - `Future<void> setAudioDevice(String deviceId);`
   - `Future<void> setExclusiveAudio(bool enabled, {bool allowSoftwareVolume = false});`
2. 在 `MediaKitAudioPlayerService` 中（严格参考 `folia-major/electron/hifi/mpvArgs.cjs` & `mpvSession.cjs`）：
   - 初始化时保留本地无损干净基础参数：`vid=no`、`audio-display=no`、`cache=no`、`cache-on-disk=no`、`audio-pitch-correction=no`、`audio-normalize-downmix=no`、`audio-channels=auto`、`gapless-audio=yes`、`audio-stream-silence=yes`、`audio-buffer=0.5`、`volume-max=100`、`audio-swresample-o=filter_size=128,phase_shift=12,cutoff=0.97,kaiser_beta=12,linear_interp=1,dither_method=triangular_hp`；
   - 监听 `_player.stream.audioDevices` 映射输出到 `audioDevicesStream`（自动带入 `AudioOutputDevice.auto`）；
   - 观察/读取 `audio-params`、`audio-out-params`、`current-ao`、`audio-device`（以及播放状态变化时刷新），实时计算并通过 `signalPathStream` 广播 `AudioSignalPath`；
   - **独占模式严格行为**：
     - 开启 `setExclusiveAudio(true, allowSoftwareVolume: ...)` 时：
       - 下发 `af=''`、`replaygain='no'`、`audio-exclusive='yes'`；
       - 若 `!allowSoftwareVolume`，将 `mpv` `volume` 固定为 `100.0`（软件音量旁路，参考 `folia-major` `volumeFor`）；若 `allowSoftwareVolume` 为 `true`，应用用户音量；
       - 仅在 `Platform.isWindows` 下发 `audio-exclusive`（非 Windows 安全 no-op）。
     - 关闭 `setExclusiveAudio(false)` 时：下发 `audio-exclusive='no'` 并立即恢复用户音量与当前 DSP 配置。
   - `setAudioDevice(String deviceId)`：校验非空后下发 `audio-device`（若失败安全回退 `'auto'`）。

#### D. Provider 与设置页 UI（`lib/presentation/providers/audio_effect_provider.dart` & `lib/presentation/pages/settings_page.dart`）
1. 更新 `AudioEffectState` & `AudioEffectNotifier`：
   - 订阅 `audio.signalPathStream` 与 `audio.audioDevicesStream`（并在 `ref.onDispose` 取消），暴露 `signalPath: AudioSignalPath` 与 `audioDevices: List<AudioOutputDevice>`；
   - `_apply(AudioEffectConfig config)`：
     - 当 `config.exclusiveAudioMode == true`：先下发 `setAudioDevice`、`setAudioFilter('')`、`setReplayGain(false)`、`setDspHeadroom(0)`、`setExclusiveAudio(true, allowSoftwareVolume: config.exclusiveSoftwareVolume)`；
     - 当 `config.exclusiveAudioMode == false`：下发 `setAudioDevice`、`setExclusiveAudio(false)`、`setAudioFilter(buildMpvAudioFilterGraph(config))`、`setDspHeadroom(computeDspHeadroomDb(config))`、`setReplayGain(config.enabled && config.loudnessNormalization)`；
   - 新增方法：`setAudioDevice(String deviceId)`、`setExclusiveSoftwareVolume(bool allow)`；并确保调用 `setEqBand(index, gain)` 支持 `0..9` 共 10 段，且若用户点击切换音效预设时明确按需操作（在独占模式下在 UI 明确提示并允许一键关闭独占进入均衡器调音，或在设置页清晰展示互斥状态）。
2. 重构 `lib/presentation/pages/settings_page.dart`「声音控制与 Hi-Fi 无损输出」卡片（参考 `folia-major` `HifiSignalPathPanel` + `AudioEqualizerDialog`）：
   - **区块 1：Hi-Fi 独占无损直通 & 实时信号路径面板**（key: `const ValueKey('hifi-signal-path')`）：
     - 展示实时裁决徽标（`Bit-Perfect 原生逐位无损` / `WASAPI 独占（采样率适配）` / `经过系统共享混音器（非独占无损）` / `10 段均衡器调音中` / `待机`）与链路详情（源格式 → 输出设备/采样率/格式）；
     - 开关：`WASAPI 独占直通输出（Bit-Perfect 无损）`（key: `const ValueKey('audio-exclusive-mode')`）；
     - 独占开启时显示子开关：`独占模式下允许软件音量调节`（key: `const ValueKey('audio-exclusive-softvol')`，默认关闭，关闭时提示「硬件直通 100% 满音量，逐位零损耗」）；
     - 输出设备下拉选择（key: `const ValueKey('audio-output-device')`）：列出当前系统可用的音频设备（默认 `自动选择系统默认设备`）。
   - **区块 2：10 段 ISO 均衡器与调音预设**：
     - 当 `exclusiveAudioMode == true` 时，顶部展示醒目提示条（参考 `folia-major` `HifiBypassNotice`）：`Hi-Fi WASAPI 独占直通中：全部均衡器与音效处理已自动旁路以保证逐位无损（关闭上方独占开关后可启用均衡器）`，并将 EQ 滑块/预设置为禁用态；
     - 当 `exclusiveAudioMode == false` 时：
       - 开关「启用 10 段均衡器」+「重置默认」；
       - 9 个调音预设 Chip（含 `原声直出 / 澎湃低音 / 人声清澈 / 音乐厅 / ACG 华丽高频 / 清晰监听 / 复古 Lo-Fi / 深夜护耳 / 自定义`）；
       - 开关「动态响度均衡（ReplayGain）」；
       - **10 段 ISO 均衡器滑块**（`31Hz ~ 16kHz`，keys `eq-0` .. `eq-9`，移除原有虚假的 `stereo-width` / `spatial-reverb` 滑块！）。

---

### 2.4 测试与静态检查
1. 单元测试：
   - 更新 `test/unit/audio_effect_test.dart` 与 `test/unit/audio_effect_notifier_test.dart`：
     - 验证 10 段 ISO EQ 频率与 `t=o:w=1.0` `doublep` 滤镜链生成、旧 5 段 JSON 自动迁移、温和防削波余量 `computeDspHeadroomDb`；
     - 验证 `AudioSignalPath.evaluate` 严格裁决逻辑（共享模式绝不判定为 `bitPerfect`，仅 WASAPI 独占 + 无滤波 + 无软件音量 + 同采样率才判定为 `bitPerfect`）；
     - 验证开启 `exclusiveAudioMode` 时自动旁路 `af=''`、`replaygain=false`、`headroom=0`、`allowSoftwareVolume=false`，及 `setAudioDevice` 持久化；
   - 更新 `test/unit/window_notifier_test.dart`：
     - 验证 `minimizeToDesktopWidgetOnMinimize` 与 `miniWidgetAlwaysOnTop` 序列化兼容、开启最小化转悬浮窗后调用 `minimize()` 或收到 `minimizeRequestedStream` 进入迷你窗、更新 `miniWidgetAlwaysOnTop` 正确同步控制器。
2. Widget 测试：
   - 更新 `test/widget/pure_listening_page_test.dart`、`test/widget/settings_page_test.dart`、`test/widget/desktop_mini_widget_test.dart`：
     - 验证全屏模式下 `PureListeningPage` **显示 `stage-bottom-hud` 切歌/播放暂停按键** 且依然隐藏最小化/最大化/关闭按键；
     - 验证全屏模式下 `AppShell` 保留底部 `PlaybackBar` 且隐藏 `DesktopTitleBar`；
     - 验证设置页开启「最小化主窗口时切换桌面悬浮窗」后点击最小化或触发 `minimizeRequestedStream` 直接呈现 `DesktopMiniWidget`；
     - 验证设置页 10 段 EQ 滑块（`eq-0`..`eq-9`）、Hi-Fi 独占开关与信号路径裁决显示、开启独占后 EQ 旁路提示可见。
3. 必跑验证命令：
   - `dart format --output=none --set-exit-if-changed lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（C++ Runner 零错误编译）

## 3. 范围限制
- **严禁加入任何登录、联网、在线搜索或推荐功能**。
- `lib/domain/` 严禁引入 Flutter UI、`media_kit` 或 `window_manager` 依赖。
- 禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 纯净无违禁依赖。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功编译。
