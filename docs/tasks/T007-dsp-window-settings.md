# T007 — 声音修饰润色引擎（DSP）、无边框/全屏窗口设置与桌面快捷键

- **阶段**：阶段 4（音质润色与桌面体验升级）
- **前置条件**：`T006` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
为本地无损播放器新增专业且克制的**声音修饰润色引擎（DSP：立体声扩展、虚拟声场、5 段图示 EQ、动态响度均衡及一键原声直出）**、**无边框自绘标题栏 / 全屏 / 置顶窗口设置**以及**桌面键盘快捷键**，全程保持纯本地运行（无登录/联网/推荐/搜索）。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI / `media_kit` / `window_manager`）
1. `lib/domain/models/audio_effect_config.dart`：
   - 定义 5 段固定频点常量：`const eqBandFrequencies = [60, 230, 910, 3600, 14000];`（展示标签：`60Hz`、`230Hz`、`910Hz`、`3.6kHz`、`14kHz`）。
   - 定义 `enum AudioEffectPreset`：
     - `pureDirect`（`原声直出`）
     - `stereoStudio`（`立体声增强`）
     - `vocalClear`（`人声清澈`）
     - `bassBoost`（`澎湃低音`）
     - `concertHall`（`沉浸声场`）
     - `acgBright`（`ACG 明亮`）
     - `lateNight`（`深夜护耳`）
     - `custom`（`自定义`）
     - 提供 `storageKey` / `fromStorageKey` / `displayName`。
   - 定义不可变 `AudioEffectConfig`：
     - `enabled: bool`（默认 `false`）
     - `preset: AudioEffectPreset`（默认 `AudioEffectPreset.pureDirect`）
     - `stereoWidth: double`（范围 `0.0 ~ 2.5`，默认 `1.0`；`1.0` 为标准立体声，`0.0` 单声道，`>1.0` 立体声扩展）
     - `spatialReverb: double`（范围 `0.0 ~ 1.0`，默认 `0.0`）
     - `loudnessNormalization: bool`（默认 `false`）
     - `eqGains: List<double>`（不可变、固定长度 5，每项 clamp 在 `-12.0 ~ 12.0` dB，默认全 `0.0`）
     - 提供 `AudioEffectConfig.defaults` 与 `AudioEffectConfig.forPreset(AudioEffectPreset preset)`（各预设给出温和不削波的实用参数，其中 `pureDirect` 时 `enabled = false`，其余预设 `enabled = true`；手动修改参数时切换 `preset = AudioEffectPreset.custom`）。
     - 提供 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
2. `lib/domain/models/window_preferences.dart`：
   - 不可变 `WindowPreferences`：`borderless: bool`（默认 `false`）、`fullScreen: bool`（默认 `false`）、`alwaysOnTop: bool`（默认 `false`），提供 `defaults`、`copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
3. 扩展 `lib/domain/repositories/settings_repository.dart`（并同步更新 `lib/data/storage/settings_repository_impl.dart` 及 `test/support/playback_fakes.dart`）：
   - 新增：
     - `Future<AudioEffectConfig> loadAudioEffectConfig()`
     - `Future<void> saveAudioEffectConfig(AudioEffectConfig config)`
     - `Future<WindowPreferences> loadWindowPreferences()`
     - `Future<void> saveWindowPreferences(WindowPreferences preferences)`

### 2.2 Core Utils 层（纯 Dart 滤镜图生成器）
1. `lib/core/utils/audio_filter_builder.dart`：
   - `String buildMpvAudioFilterGraph(AudioEffectConfig config)`：
     - 仅使用 FFmpeg 内置核心 `libavfilter` 滤镜（确保 Windows / macOS / Android `libmpv` 100% 通用，禁止使用依赖外部库的可选滤镜如 `bs2b`）。
     - 当 `!config.enabled` 时直接返回空字符串 `''`（原声直出 Bypass）。
     - 按以下确定性顺序组装非中性滤镜：
       1. 若 `(config.stereoWidth - 1.0).abs() >= 0.02`：`extrastereo=m=${config.stereoWidth.toStringAsFixed(2)}`
       2. 遍历 5 段 `eqGains`：若 `gain.abs() >= 0.1`，添加 `equalizer=f=${eqBandFrequencies[i]}:t=q:w=1.41:g=${gain.toStringAsFixed(1)}`
       3. 若 `config.spatialReverb >= 0.02`：生成温和不破音的空间反射混响 `aecho=0.88:0.86:${d1}|${d2}:${k1}|${k2}`（例如 `d1 = 22 + round(r * 30)`、`d2 = 44 + round(r * 46)`、`k1 = (0.08 + r * 0.22).toStringAsFixed(2)`、`k2 = (0.04 + r * 0.12).toStringAsFixed(2)`）。
       4. 若 `config.loudnessNormalization`：`dynaudnorm=f=150:g=15:p=0.90`
     - 若收集到的滤镜列表为空，返回 `''`；否则返回 `lavfi=[${filters.join(',')}]`。

### 2.3 Service & Platform 层（音频滤镜与无边框/全屏窗口控制）
1. 扩展 `lib/services/audio/audio_player_service.dart` 与 `lib/services/audio/media_kit_audio_player_service.dart`：
   - 新增 `Future<void> setAudioFilter(String filterGraph)`。
   - 在 `MediaKitAudioPlayerService` 中检测 `if (_player.platform case final NativePlayer native)` 调用 `await native.setProperty('af', filterGraph)`（在 `dispose` 后安全忽略）。
   - 同步更新 `test/support/playback_fakes.dart` 中的 `FakeAudioPlayerService` 记录最新 `appliedFilterGraph` 与历史调用。
2. 扩展 `lib/core/platform/platform_service.dart`：
   - 定义抽象接口 `DesktopWindowController`（方便测试注入 Fake，移动端自动安全空实现）：
     - `bool get isDesktop`
     - `Future<void> applyPreferences(WindowPreferences preferences)`
     - `Future<bool> isMaximized()`
     - `Future<void> minimize()`
     - `Future<void> toggleMaximize()`
     - `Future<void> setBorderless(bool borderless)`
     - `Future<void> setFullScreen(bool fullScreen)`
     - `Future<void> setAlwaysOnTop(bool alwaysOnTop)`
     - `Future<void> close()`
   - 提供默认实现 `NativeDesktopWindowController`，使用当前 `window_manager: ^0.7.2`（`nativeapi`）的真实 API：
     - `setBorderless(bool)`：通过 `window.titleBarStyle = borderless ? TitleBarStyle.hidden : TitleBarStyle.normal` 隐藏/恢复系统原生标题栏（保留 Windows 11 原生缩放边与圆角阴影，比粗暴失去缩放边的 frameless 更稳健）；
     - `setFullScreen(bool)`：`window.isFullScreen = fullScreen`（退出全屏后按当前 `borderless` 状态重新确保 `titleBarStyle` 正确）；
     - `setAlwaysOnTop(bool)`：`window.isAlwaysOnTop = alwaysOnTop`；
     - `minimize()`、`toggleMaximize()`（`window.isMaximized ? window.unmaximize() : window.maximize()`）、`close()`。
   - 所有桌面窗口调用均严格隔离在 `if (!isDesktop) return;` 内，禁止破坏 Android / macOS 编译。

### 2.4 Presentation 层（状态管理、无边框标题栏、音效与设置页、桌面快捷键）
1. `lib/presentation/providers/audio_effect_provider.dart`：
   - `audioEffectProvider`：`NotifierProvider<AudioEffectNotifier, AudioEffectState>`。
   - 启动时从 `SettingsRepository` 加载 `AudioEffectConfig` 并立即通过 `audioPlayerServiceProvider.setAudioFilter(buildMpvAudioFilterGraph(config))` 下发至播放引擎（防竞态 `_revision` 与串行保存 `_pendingSave`）。
   - 提供方法：`setEnabled(bool)`、`applyPreset(AudioEffectPreset)`、`setStereoWidth(double)`、`setSpatialReverb(double)`、`setLoudnessNormalization(bool)`、`setEqBand(int index, double gain)`、`reset()`。
2. `lib/presentation/providers/window_provider.dart`：
   - `desktopWindowControllerProvider`：`Provider<DesktopWindowController>`（默认 `NativeDesktopWindowController()`）。
   - `windowProvider`：`NotifierProvider<WindowNotifier, WindowState>`（持有 `preferences: WindowPreferences`、`isMaximized: bool`、`errorMessage: String?`）。
   - 启动时加载持久化 `WindowPreferences` 并应用 `borderless` 与 `alwaysOnTop`（以及持久化的 `fullScreen` 状态），提供 `setBorderless(bool)`、`setFullScreen(bool)`、`toggleFullScreen()`、`exitFullScreen()`、`setAlwaysOnTop(bool)`、`minimize()`、`toggleMaximize()`、`close()`。
3. 新建 `lib/presentation/widgets/desktop_title_bar.dart`：
   - 当 `isDesktop && (preferences.borderless || preferences.fullScreen)` 时显示在主壳最顶部（高度 `38px`），带轻微毛玻璃底色与底部 1px 细描边：
     - 左侧可拖拽区（桌面端用 `DragToMoveArea` 包裹，便于无边框模式下自由拖动窗口；双击切换最大化），展示极简终端风标识 `ACE // LOSSLESS` 与当前 DSP 状态微标（如 `DSP · 立体声增强`）。
     - 右侧窗口控制按钮：全屏/退出全屏（`F11`）、最小化、最大化/还原、关闭（关闭按钮悬停柔和红晕）。
4. 新建 `lib/presentation/pages/settings_page.dart`（「音效与设置」Tab 页）：
   - 采用清晰的分段毛玻璃卡片布局，三尺寸（`1180x740`、`920x620`、`390x844`）严格零溢出：
     - **声音修饰润色（Audio DSP）卡片**：
       - 总开关：「启用声音润色」（附状态徽章：`原声直出` / 当前预设名）与「重置默认」按钮；
       - 预设胶囊选择器（`原声直出`、`立体声增强`、`人声清澈`、`澎湃低音`、`沉浸声场`、`ACG 明亮`、`深夜护耳`、`自定义`）；
       - 滑块：**立体声声场宽度**（`0% ~ 250%`，`100%` 为原声）、**虚拟空间声场**（`0% ~ 100%`）；
       - 开关：**动态响度均衡**；
       - **5 段均衡器（60Hz / 230Hz / 910Hz / 3.6kHz / 14kHz）**：清晰的频段增益滑块（`-12 dB ~ +12 dB`，实时展示数值，支持精细微调）。
     - **窗口与显示设置卡片**：
       - 开关：**无边框模式**（隐藏系统标题栏，启用自定义精致标题栏）；
       - 开关：**全屏模式**（`F11`）；
       - 开关：**窗口始终置顶**；
       - 非桌面端优雅显示「窗口控制选项仅在桌面端生效」。
     - **桌面快捷键说明卡片**：简洁列出全部已支持的本地快捷键，一目了然。
5. 更新 `lib/presentation/shell/app_shell.dart`：
   - 导航新增第 5 项「音效与设置」（宽屏侧边栏显示 `全部音乐`、`文件夹`、`歌词`、`壁纸设置`、`音效与设置`；窄屏 `NavigationBar` 使用精炼标签 `音乐`、`文件夹`、`歌词`、`壁纸`、`设置` 避免窄屏文字折行溢出）。
   - 在顶部按需嵌入 `DesktopTitleBar`。
   - 集成桌面快捷键（使用 `CallbackShortcuts` + `Focus`，在存在文本输入焦点时不劫持键盘）：
     - `Space`：播放 / 暂停
     - `ArrowRight` / `ArrowLeft`：快进 / 快退 5 秒
     - `Control + ArrowRight` / `Control + ArrowLeft`：下一首 / 上一首
     - `ArrowUp` / `ArrowDown`：音量 +5% / -5%
     - `KeyM`：静音切换
     - `F11`：全屏切换
     - `Escape`：若处于全屏则退出全屏

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/audio_effect_test.dart`：覆盖 `AudioEffectConfig` 默认值、边界 clamp、所有预设参数、JSON 往返序列化、`buildMpvAudioFilterGraph`（原声直出返回 `''`、仅立体声、仅 EQ、混响、响度均衡及组合滤镜精确语法校验）。
   - `test/unit/audio_effect_notifier_test.dart`：基于 `FakeAudioPlayerService` 与 `FakeSettingsRepository`，验证启动加载并下发滤镜、预设切换、单项调节自动切换 `custom` 并实时下发 `setAudioFilter`、关闭开关立即下发 `''`、持久化生效。
   - `test/unit/window_notifier_test.dart`：基于 `FakeDesktopWindowController` 与 `FakeSettingsRepository`，验证启动加载偏好并应用、无边框/全屏/置顶切换与持久化、退出全屏、最小化/最大化/关闭调用及移动端安全空操作。
2. Widget 测试（`test/widget/settings_page_test.dart` 并同步更新 `test/widget/app_smoke_test.dart`）：
   - 覆盖 `1180x740`、`920x620`、`390x844` 三尺寸下「音效与设置」页渲染无溢出；
   - 验证点击「立体声增强」预设触发 `setAudioFilter` 包含 `extrastereo`、切换「无边框模式」后顶部出现 `DesktopTitleBar`、按 `Space` / `M` / `F11` / `Esc` 正确触发播放/静音/全屏快捷键。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务聚焦声音润色 DSP、窗口无边框/全屏设置与快捷键，**不要提前实现全画幅纯净听歌舞台或律动频谱波形**（留待 `T008` 专项打造）。
- **严禁加入任何登录、联网、在线推荐或在线搜索功能**。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 零 Flutter UI / `media_kit` / `window_manager` 导入；禁止硬编码本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` / `window_manager` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
