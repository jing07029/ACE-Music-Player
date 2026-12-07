# T014 — 修复悬浮窗黑框、托盘与彻底退出防后台残音、智能「唯一发声自动独占无损」

- **阶段**：阶段 4（桌面稳定体验与智能无损音频）
- **前置条件**：`T013` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
彻底解决用户实机反馈的 3 项关键问题：
1. **修复桌面悬浮窗显示为黑框的问题**：根除 `ShowWindow(SW_HIDE)` + `WS_POPUP` 切换导致 Flutter Windows ANGLE/DirectComposition 子视图未重排/停止提交帧而呈现纯黑矩形的 Win32 缺陷；改用 Windows 原生 `ITaskbarList::DeleteTab` / `AddTab`（切换任务栏显隐时**绝不隐藏窗口**）+ 显式同步调整 `FlutterView` 子 HWND 尺寸与 `UpdateWindow` / `RedrawWindow` / `ForceRedraw` + 禁用 `cnativeapi` 残余标题栏干扰，确保 `350×88` 迷你悬浮窗 100% 清晰可见。
2. **杜绝「无任务栏图标但仍在后台放歌」的僵尸问题**：
   - 在 Windows Runner 新增原生系统托盘图标（`Shell_NotifyIconW` + `IDI_APP_ICON`），支持双击恢复主窗口、右键原生菜单（`显示主窗口 / 播放暂停 / 下一首 / 切换悬浮窗 / 彻底退出`），任何情况下用户都不会失去软件入口；
   - 彻底退出（`forceClose`）及窗口正常关闭时先立即停止音频播放，并在 `wWinMain` 消息循环退出后显式释放资源并确保无 `libmpv` 后台线程残音，销毁窗口时自动清理托盘图标。
3. **新增「智能自动独占无损（仅本软件发声时不走系统混音）」模式**：
   - 通过 Windows Core Audio API（`IAudioSessionManager2` + `IAudioMeterInformation`）轻量监测系统其他软件的发声会话；
   - 当 ACE 正在播放且是当前**唯一有声音（未静音）的软件**（防抖 ~1.8s）时，自动切换为 **WASAPI 独占直通（不走 Windows 混音器）**；
   - 当检测到其他软件发声、或新发声会话启动、或 ACE 自身暂停/停止时，自动退回 **WASAPI 共享模式**，实现「独自听歌自动真无损、其他软件有声自动共存不互斥」！

---

## 2. 具体要求

### 2.1 修复桌面悬浮窗黑框 + Windows 原生系统托盘 + 彻底退出防残音

#### A. Windows 原生 Runner（`windows/runner/flutter_window.h`、`flutter_window.cpp`、`main.cpp`、`CMakeLists.txt`）
1. **彻底根治悬浮窗黑框（核心红线）**：
   - 引入 `<shobjidl.h>` 与 `<shellapi.h>`（Windows SDK 自带，`ole32.lib` / `shell32.lib` 已链接，按需在 `CMakeLists.txt` 显式链接 `ole32.lib` / `shell32.lib`）。
   - 封装轻量辅助函数 `SetTaskbarButtonVisible(HWND hwnd, bool visible)`：通过 `CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&taskbar))` 调用 `taskbar->HrInit()` + `taskbar->DeleteTab(hwnd)` / `taskbar->AddTab(hwnd)` 来隐藏/恢复任务栏按钮，**绝对不要调用 `ShowWindow(hwnd, SW_HIDE)`**（避免挂起 Flutter ANGLE DirectComposition 渲染管线导致黑框！）。
   - 在 `enterDesktopMiniMode` 中：
     - **严禁 `ShowWindow(hwnd, SW_HIDE)`**！保留 `WS_VISIBLE`；
     - 设置无边框样式 `(saved_style_ & ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX | WS_SYSMENU)) | WS_POPUP | WS_VISIBLE`；
     - 扩展样式设置 `WS_EX_TOOLWINDOW`（可选 `WS_EX_TOPMOST`）并移除 `WS_EX_APPWINDOW`，随后调用 `SetTaskbarButtonVisible(hwnd, false)`；
     - 调用 `SetWindowPos(hwnd, z_after, x, y, width, height, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW)`；
     - **显式重排并唤醒 Flutter 子视图**（最关键！）：
       ```cpp
       RECT client = GetClientArea();
       const int cw = client.right - client.left;
       const int ch = client.bottom - client.top;
       if (flutter_controller_ && flutter_controller_->view()) {
         HWND view_hwnd = flutter_controller_->view()->GetNativeWindow();
         MoveWindow(view_hwnd, 0, 0, cw, ch, TRUE);
         ShowWindow(view_hwnd, SW_SHOW);
         UpdateWindow(view_hwnd);
       }
       PostMessage(hwnd, WM_SIZE, SIZE_RESTORED, MAKELPARAM(cw, ch));
       RedrawWindow(hwnd, nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
       if (flutter_controller_) flutter_controller_->ForceRedraw();
       ```
   - 在 `exitDesktopMiniMode` 中：
     - 同样**严禁 `ShowWindow(hwnd, SW_HIDE)`**！恢复 `saved_style_` / `saved_ex_style_`、`SetTaskbarButtonVisible(hwnd, true)`、恢复 `saved_placement_` / `saved_rect_`、显式 `MoveWindow` 更新 `view_hwnd` 并 `SetForegroundWindow(hwnd)` + `ForceRedraw()`！
   - 同时检查 `WM_NCCALCSIZE`：当 `desktop_mini_mode_ == true` 时，直接 `return 0;` 确保客户区 100% 铺满 `350×88` 无边框区域，不被 `cnativeapi` 的 `TitleBarStyle.hidden` 残留非客户区计算破坏！
2. **原生 Windows 系统托盘图标（`Shell_NotifyIconW`）**：
   - 在 `FlutterWindow::OnCreate()` 中创建系统托盘图标（`NOTIFYICONDATAW`，使用 `IDI_APP_ICON`、自定义消息 `WM_APP + 101`、提示文字 `L"ACE Music Player"`）；
   - 在 `FlutterWindow::MessageHandler` 中处理 `WM_APP + 101`：
     - `WM_LBUTTONDBLCLK` 或 `WM_LBUTTONUP`：回调 Dart `'onTrayRestoreRequested'`（若主窗口隐藏或处于迷你窗，立即还原并置前）；
     - `WM_RBUTTONUP` / `WM_CONTEXTMENU`：弹出原生 Win32 菜单（`TrackPopupMenu` + `SetForegroundWindow(hwnd)`）：
       - ID `1001`: `显示主窗口` → 回调 `'onTrayRestoreRequested'`
       - ID `1002`: `播放 / 暂停` → 回调 `'onTrayTogglePlayPause'`
       - ID `1003`: `下一首` → 回调 `'onTrayNextTrack'`
       - ID `1004`: `切换桌面悬浮窗` → 回调 `'onTrayToggleMini'`
       - 分隔线
       - ID `1005`: `彻底退出` → 回调 `'onTrayQuitRequested'`
   - 在 `FlutterWindow::OnDestroy()` 中务必执行 `Shell_NotifyIconW(NIM_DELETE, &tray_icon_)` 移除托盘图标！
3. **彻底杜绝关闭后后台残音**：
   - 当 `WM_CLOSE` 到达且 `(!intercept_close_ || desktop_mini_mode_ || force_closing_)`：
     - 若 `!force_closing_` 且 `mini_channel_` 有效，可先向 Dart 发送 `'onForceQuitRequested'`（让 Dart 立即停歌并调用 `forceClose`），同时开启一个短保底机制（或在 `forceClose` / `WM_DESTROY` 彻底退出）；
     - 最稳妥的做法：在 `WindowNotifier.forceClose()` 中**先调用 `audio.stop()`（限时 300ms 超时容错）**，再调用 `_controller.forceClose()`；在 `windows/runner/main.cpp` 中，消息循环退出并 `CoUninitialize()` 后调用 `::ExitProcess(EXIT_SUCCESS)`，彻底保证不会有任何 `libmpv` 后台线程在窗口关闭后继续发声！
   - 同步在 `lib/core/platform/platform_service.dart` 和 `lib/presentation/providers/window_provider.dart` 对接托盘回调事件流（`trayActionStream`，枚举 `TrayAction { restore, togglePlayPause, nextTrack, toggleMini, quit }`），并在 `AppShell` 或 `WindowNotifier` 中完成联动（恢复主窗口、播放/暂停、切下一首、切换悬浮窗、彻底退出）！
   - **重要**：在 `NativeDesktopWindowController.enterDesktopMiniMode()` 中，在调用原生 `enterDesktopMiniMode` 之前，若当前 `_borderless` 为 `true`，先临时调用 `_window.titleBarStyle = TitleBarStyle.normal`? 注意：避免闪烁——只要在 `flutter_window.cpp` 中正确处理 `WM_NCCALCSIZE`（`desktop_mini_mode_` 时 `return 0;`）并显式 `MoveWindow(view_hwnd, ...)` 即可避免闪烁并完全覆盖客户区；不要改坏 `borderless` 恢复逻辑。

---

### 2.2 智能「仅本软件发声时自动独占无损」模式（Windows Core Audio Session Monitor）

#### A. Windows Core Audio 会话监测器（`windows/runner/audio_session_monitor.h` & `windows/runner/audio_session_monitor.cpp`）
1. 在 `windows/runner/` 新建 `audio_session_monitor.h` / `audio_session_monitor.cpp`（并加入 `windows/runner/CMakeLists.txt`），封装纯标准 Windows SDK Core Audio 查询（`<mmdeviceapi.h>`、`<audiopolicy.h>`、`<endpointvolume.h>`）：
   - 结构体 `OtherAudioSessionsSnapshot`：
     - `std::vector<int64_t> audible_pids`（其他进程中：`state == AudioSessionStateActive && !muted && volume > 0.001f && peak > 0.0005f`）
     - `std::vector<int64_t> active_unmuted_pids`（其他进程中：`state == AudioSessionStateActive && !muted && volume > 0.001f`）
     - `std::vector<std::string> active_app_names`（对应进程可执行文件基名，如 `chrome.exe`，UTF-8 编码、去重）
   - 遍历 `IMMDeviceEnumerator::GetDefaultAudioEndpoint(eRender, eConsole, &device)`（若调用方传入了 WASAPI 设备 ID，如 `wasapi/{...}`，提取 `{...}` 用 `GetDevice` 精确匹配，失败回退默认渲染端点）→ `IAudioSessionManager2::GetSessionEnumerator()`：
     - 跳过本进程 `pid == GetCurrentProcessId()`；
     - 跳过无声系统提示音会话（`IsSystemSoundsSession() == S_OK && peak <= 0.0005f`）；
     - 安全 COM 释放（使用 `Microsoft::WRL::ComPtr` 或 RAII Release，严禁内存/COM 句柄泄漏，任何失败优雅返回空快照绝不崩溃）。
2. 在 `FlutterWindow::OnCreate()` 注册轻量通道 `'ace_music_player/audio_sessions'`：
   - 方法 `queryOtherActiveSessions`（可选参数 `String? audioDeviceId`）：返回 `EncodableMap`：
     - `'audiblePids'`: `EncodableList` of `int64`
     - `'activeUnmutedPids'`: `EncodableList` of `int64`
     - `'activeAppNames'`: `EncodableList` of `string`

#### B. 纯 Dart 领域模型与仲裁状态机（严禁引入 Flutter UI / `media_kit` / `window_manager`）
1. 更新 `lib/domain/models/audio_effect_config.dart`：
   - 新增枚举 `AudioExclusiveMode`：
     - `off('共享混音模式')`
     - `autoWhenSolo('智能自动独占（仅本软件发声时无损直通）')`
     - `always('始终强制 WASAPI 独占')`
   - 在 `AudioEffectConfig` 新增字段 `exclusiveMode: AudioExclusiveMode`（默认 `AudioExclusiveMode.off`），保留 `bool get exclusiveAudioMode => exclusiveMode != AudioExclusiveMode.off;` 兼容 getter 与旧 JSON 迁移（旧 JSON 中 `exclusiveAudioMode: true` 且无 `exclusiveMode` 时自动映射为 `AudioExclusiveMode.always`；写出 JSON 同时保留 `exclusiveMode` 与 `exclusiveAudioMode` 字段）。
   - 更新 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
2. 更新 `lib/domain/models/audio_signal_path.dart`：
   - 新增可选字段 `smartExclusiveHint: String?`（用于向用户说明智能独占的实时状态，例如：`智能独占已激活：当前仅本软件发声`、`智能独占待命：检测到 chrome.exe 正在发声，已自动切回共享模式`、`智能独占待命：暂停播放中，已释放音频设备`）。
3. 新建纯 Dart 仲裁器 `lib/core/utils/smart_exclusive_arbiter.dart`：
   - 数据类 `OtherAudioSessionsSnapshot`（`audiblePids: Set<int>`, `activeUnmutedPids: Set<int>`, `activeAppNames: List<String>`）；
   - 决策结果 `SmartExclusiveDecision`（`shouldUseExclusive: bool`, `hint: String`）；
   - 状态机 `SmartExclusiveArbiter({int promoteTicks = 2})`：
     - `reset()`：重置内部状态（退出智能独占模式时调用）；
     - `SmartExclusiveDecision evaluate({required bool isAppPlaying, required OtherAudioSessionsSnapshot snapshot})`：
       1. 若 `!isAppPlaying`：清空计数，退出独占，返回 `shouldUseExclusive: false`, `hint: '智能独占待命：暂停播放中，已释放独占设备'`；
       2. 若当前 **未独占**：
          - 若 `snapshot.audiblePids.isNotEmpty`：重置连续静音计数为 0，返回 `shouldUseExclusive: false`, `hint: '智能独占待命：检测到其他软件正在发声（${apps}），已自动走共享混音共存'`；
          - 若 `snapshot.audiblePids.isEmpty`：递增连续静音计数；达到 `promoteTicks`（默认 2 次 ≈ 1.8s）时，记录当前静默占位的 `_baselineSilentPids = Set.of(snapshot.activeUnmutedPids)`，切换为独占态，返回 `shouldUseExclusive: true`, `hint: '智能独占已激活：当前仅本软件发声，已绕过系统混音器'`；否则返回 `shouldUseExclusive: false`, `hint: '智能独占检测中：等待其他音源静默确认…'`；
       3. 若当前 **已独占**：
          - 先修剪 `_baselineSilentPids.retainAll(snapshot.activeUnmutedPids)`（若之前静默占位的进程已暂停/退出，立即从基线移除，之后它重新发声便会触发让出！）；
          - 检查是否存在新的未静音活跃进程 `newActive = snapshot.activeUnmutedPids.difference(_baselineSilentPids)` 或 `snapshot.audiblePids.isNotEmpty`；
          - 若存在：立即退出独占，重置计数，返回 `shouldUseExclusive: false`, `hint: '智能独占已让出：检测到其他软件请求音频（${apps}），已自动切回共享模式'`；
          - 否则保持独占：`shouldUseExclusive: true`, `hint: '智能独占已激活：当前仅本软件发声，已绕过系统混音器'`。

#### C. 平台监测抽象、Provider 联动与设置页 UI
1. 新建 `lib/core/platform/audio_session_monitor.dart`（含 `AudioSessionMonitor` 接口与 `NativeAudioSessionMonitor`，通过 `MethodChannel('ace_music_player/audio_sessions')` 仅在 `Platform.isWindows` 查询，非 Windows 或 `MissingPluginException` 安全返回空快照），并在 `test/support/playback_fakes.dart` 新增 `FakeAudioSessionMonitor`。
2. 更新 `lib/presentation/providers/audio_effect_provider.dart`：
   - 新增 `audioSessionMonitorProvider`；
   - `AudioEffectState` 新增 `effectiveExclusiveActive: bool` 与 `smartExclusiveHint: String?`；
   - 新增 `Future<void> setExclusiveMode(AudioExclusiveMode mode)`（兼容保留 `setExclusiveAudioMode(bool enabled)`：`true` 切 `always`、`false` 切 `off`）；
   - 当 `config.exclusiveMode == AudioExclusiveMode.autoWhenSolo` 时：
     - 监听 `playbackProvider.select((s) => s.isPlaying)` 并启动轻量 `Timer.periodic(const Duration(milliseconds: 900), ...)`（在 `ref.onDispose` 取消！非 `autoWhenSolo` 时彻底停表零开销）；
     - 每次 tick 查询 `AudioSessionMonitor.queryOtherActiveSessions(audioDeviceId: config.audioDeviceId)` 并交由 `SmartExclusiveArbiter.evaluate(...)` 决策；
     - 仅当 `decision.shouldUseExclusive` 发生状态变化时，才调用 `audio.setExclusiveAudio(...)` + 对应切换 `af`/`replaygain`/`headroom`（避免无意义反复重载音频设备！）；
     - 当 `effectiveExclusiveActive == true` 时严格执行 Hi-Fi 独占旁路（`af=''`、`replaygain=no`、硬件满音量）；当因其他软件发声自动退回共享模式时，立即恢复用户配置的 EQ/音量状态！
3. 更新 `lib/core/utils/audio_filter_builder.dart`：
   - `buildMpvAudioFilterGraph(AudioEffectConfig config, {bool? exclusiveActive})` 与 `computeDspHeadroomDb(AudioEffectConfig config, {bool? exclusiveActive})` 支持传入实际生效的 `exclusiveActive`（不传时沿用 `config.exclusiveAudioMode` 保持全部旧调用兼容！）。
4. 更新 `lib/presentation/pages/settings_page.dart`（「声音控制与 Hi-Fi 无损输出」卡片）：
   - 在实时信号路径卡片中，若 `audio.smartExclusiveHint != null`，显示智能独占实时状态说明；
   - 用清晰的三段式/选项组（`ChoiceChip` 或 `SegmentedButton`）替换单一开关，同时保留 key `const ValueKey('audio-exclusive-mode')`（或为三项分别提供 key：`audio-exclusive-off`、`audio-exclusive-auto`、`audio-exclusive-always`，并保留清晰中文标签与说明）：
     - `共享混音`（默认，可与其他软件同时发声，可使用 10 段均衡器）
     - `智能自动独占`（推荐：仅本软件发声时自动不走系统混音实现真无损；检测到其他软件发声或暂停时自动退回共享共存）
     - `始终强制独占`（播放时始终锁定 WASAPI 独占直通）
   - 仅当 Windows 平台可选独占模式（非 Windows 灰置提示）。
   - 在 `desktop_title_bar.dart` 状态文字区分：`Hi-Fi · 智能独占` / `Hi-Fi · WASAPI 独占` / `EQ10 · ...` / `原声直出`。

---

### 2.3 测试与静态检查
1. 单元测试：
   - 新增 `test/unit/smart_exclusive_arbiter_test.dart`：
     - 完整验证 `SmartExclusiveArbiter`：暂停立即释放独占、其他软件发声保持共享、连续 2 次无他端发声后自动升独占、独占期间新进程激活立即让出回共享、基线静默进程不误触发、基线进程先退出再重启能正确触发让出；
   - 更新 `test/unit/audio_effect_test.dart` 与 `test/unit/audio_effect_notifier_test.dart`：
     - 验证 `AudioExclusiveMode` JSON 往返与旧 `exclusiveAudioMode: true` 向后兼容迁移；
     - 验证 `AudioEffectNotifier` 在 `autoWhenSolo` 模式下随播放状态与 `FakeAudioSessionMonitor` 变化自动升/降独占，并在退出时取消定时器；
   - 更新 `test/unit/window_notifier_test.dart`：
     - 验证 `forceClose()` 先停止音频再关闭窗口，及托盘事件（`restore` / `togglePlayPause` / `nextTrack` / `toggleMini` / `quit`）正确触发。
2. Widget 测试：
   - 更新 `test/widget/settings_page_test.dart` 与 `test/widget/desktop_mini_widget_test.dart`：
     - 验证设置页三模式切换（`共享混音` / `智能自动独占` / `始终强制独占`）与智能独占提示显示；
     - 验证 `DesktopMiniWidget` 在 `350×88` 零溢出且托盘还原/彻底退出链路工作正常。
3. 必跑验证命令：
   - `dart format --output=none --set-exit-if-changed lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（验证 C++ `audio_session_monitor.cpp`、`flutter_window.cpp`、`main.cpp` 编译零错误）

## 3. 范围限制
- **严禁加入任何登录、联网、在线搜索或推荐功能**。
- `lib/domain/` 严禁引入 Flutter UI、`media_kit` 或 `window_manager` 依赖。
- Windows Core Audio / `Shell_NotifyIconW` / `ITaskbarList` 逻辑必须严格隔离在 `windows/runner/` 与 `Platform.isWindows` 分支内，严禁破坏 macOS / Android 编译。
- 禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 纯净无违禁依赖。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 编译零错误。
