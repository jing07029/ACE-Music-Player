# T015 — 关闭即退出 + 最小化悬浮窗（保留任务栏/防黑块/安全还原）+ SMTC 双引擎智能独占修复

- **阶段**：阶段 4（桌面交互收敛与智能无损稳定性）
- **前置条件**：`T014` 已验收完成
- **执行方**：Codex（`gpt-6.2-sol` / `gpt-6.1-sol`）
- **验收与悬浮窗视觉精修方**：架构师（Antigravity）

## 1. 任务目标
彻底解决用户最新实机反馈的 4 项核心体验问题：
1. **明确退出与最小化职责边界**：「关闭 (`×`) = 彻底退出」（绝不再拦截关闭去转悬浮窗），「最小化 (`_`) = 可选切换为桌面悬浮窗」；悬浮窗点击 `×` 也直接停音彻底退出。
2. **修复悬浮窗「大黑块、无任务栏图标、无法回到主界面」**：
   - 彻底移除 Windows 端 `window_manager` (`cnativeapi`) 的 `minimumSize` 冲突注册，改由 `FlutterWindow::MessageHandler` 的 `WM_GETMINMAXINFO` 唯一权威管理最小尺寸（正常 `920×620`、迷你窗 `300×76`），杜绝窗口被 `cnativeapi` 锁死在 `920×620` 造成大黑块；
   - 进入迷你窗时**保留 Windows 任务栏图标**（不加 `WS_EX_TOOLWINDOW`、不删 `WS_EX_APPWINDOW`、不调用 `ITaskbarList::DeleteTab`），同时启用 Windows 11 原生圆角（`DWMWA_WINDOW_CORNER_PREFERENCE = DWMWCP_ROUND`），尺寸定为 `380 × 86`；
   - 在 `exitDesktopMiniMode()` 严格校验 `saved_rect_`（防止最小化坐标 `-32000` 导致还原到屏幕外），支持「点击还原按钮 / 双击悬浮窗歌名封面区 / 点击托盘图标 / 任务栏恢复」4 种方式稳定回到主界面！
3. **修复「智能自动独占下其他软件没有声音」**：
   - 在 `windows/runner/audio_session_monitor.cpp` 增加 **Windows SMTC（`GlobalSystemMediaTransportControlsSessionManager`，在独立 MTA 后台线程安全调用，绝不在 STA 阻塞）** + Core Audio `IAudioSessionManager2` 全会话 PID（含新出现的 `Inactive` 会话）双引擎检测；
   - 升级 `SmartExclusiveArbiter`：支持 `smtcPlayingApps` 与 `allSessionPids` 立即触发让出回共享模式，并将让出后的冷却时间设为 `6` 个周期（~5.4s），给浏览器/视频/游戏充足时间重新拿到共享音频流发声，绝不再把其他软件静音锁死！
4. **升级悬浮窗为类 `PlaybackBar` 高颜值玻璃流光卡片**（380×86 柔光封面背景、1px 高光边、实时律动频谱、清晰时间与控制按钮、双击还原主界面，杜绝单调大黑块）。

---

## 2. 具体要求

### 2.1 关闭即彻底退出，最小化才是悬浮窗
1. 更新 `lib/domain/models/window_preferences.dart`：
   - 保留 `minimizeToDesktopWidgetOnClose` 字段以维持旧 JSON 反序列化向后兼容（不再影响运行时关闭行为，默认 `false`）；
   - 保留 `minimizeToDesktopWidgetOnMinimize: bool`（默认 `false`）与 `miniWidgetAlwaysOnTop: bool`（默认 `false`）。
2. 更新 `lib/presentation/providers/window_provider.dart`：
   - **`close()` 永远直接调用 `forceClose()`**（不再因 `minimizeToDesktopWidgetOnClose` 拦截关闭进入悬浮窗！）；
   - 启动及更新偏好时，永远下发 `_controller.setInterceptClose(false)`；
   - `minimize()` 保持：当 `state.preferences.minimizeToDesktopWidgetOnMinimize && !state.isDesktopMiniMode` 时进入悬浮窗，否则执行 `_controller.minimize()`。
3. 更新 `lib/presentation/pages/settings_page.dart`（「窗口与显示设置」卡片）：
   - **移除「关闭主窗口时保留桌面悬浮窗」开关**（退出就是彻底退出！）；
   - 保留并突出展示：
     - `最小化主窗口时切换桌面悬浮窗`（key: `const ValueKey('desktop-mini-on-minimize')`，副标题：`开启后点击最小化转为桌面悬浮小窗；点击关闭（×）始终彻底退出软件`）
     - `桌面悬浮窗置顶显示（否则仅贴桌面底层）`（key: `const ValueKey('desktop-mini-always-on-top')`）
     - `立即切换桌面悬浮窗` 按钮。

### 2.2 根治悬浮窗大黑块 + 保留任务栏图标 + 100% 稳定回到主界面
1. 更新 `lib/core/platform/platform_service.dart`：
   - **核心修复（消除 `cnativeapi` 920×620 最小尺寸冲突）**：
     - 在 `PlatformService.initWindow()` 中，**仅在 `!Platform.isWindows` 时设置 `window.minimumSize`**（Windows 端完全交给 `FlutterWindow::MessageHandler` 的 `WM_GETMINMAXINFO` 统一管控！）；
     - 在 `NativeDesktopWindowController.enterDesktopMiniMode()` 与 `exitDesktopMiniMode()` 中不再在 Windows 上读写 `_window.minimumSize`。
2. 更新 `windows/runner/flutter_window.cpp`：
   - **统一 `WM_GETMINMAXINFO`**：在 `FlutterWindow::MessageHandler` 中始终处理 `WM_GETMINMAXINFO`：
     - `desktop_mini_mode_ == true` → `ptMinTrackSize = {static_cast<LONG>(300 * scale), static_cast<LONG>(76 * scale)}`；
     - `desktop_mini_mode_ == false` → `ptMinTrackSize = {static_cast<LONG>(920 * scale), static_cast<LONG>(620 * scale)}`；
     - 返回 `0`。
   - **保留任务栏图标 & 原生圆角 & `380×86` 尺寸**：
     - 在 `enterDesktopMiniMode` 中：
       - **移除 `SetTaskbarButtonVisible(hwnd, false)` 与 `WS_EX_TOOLWINDOW`**！保持扩展样式含 `WS_EX_APPWINDOW`（去掉 `WS_EX_TOOLWINDOW`），仅按 `mini_always_on_top_` 切换 `WS_EX_TOPMOST`！
       - 尺寸改为 `380 * scale` × `86 * scale`，距屏幕工作区右下角 `24 * scale`；
       - 通过 `<dwmapi.h>`（已链接 `dwmapi.lib`）设置 Windows 11 原生圆角：`DWORD corner = 2; /* DWMWCP_ROUND */ DwmSetWindowAttribute(hwnd, 33 /* DWMWA_WINDOW_CORNER_PREFERENCE */, &corner, sizeof(corner));`；
       - 保留安全保存窗口矩形逻辑：仅当 `saved_rect_` 有效（`width >= 900 && height >= 600 && left > -10000 && top > -10000`）时记录，否则从 `saved_placement_.rcNormalPosition` 取值；
       - 设置 `WS_POPUP | WS_VISIBLE` 后执行 `SetWindowPos(...)` + `RefreshFlutterView()`。
   - **100% 稳定还原主界面（`exitDesktopMiniMode`）**：
     - 若 `IsIconic(hwnd)` 先调用 `ShowWindow(hwnd, SW_RESTORE)`；
     - 还原 `saved_style_ | WS_VISIBLE`、`saved_ex_style_`；
     - 若 `saved_rect_` 无效（宽度 `< 900` 或高度 `< 600` 或 `left <= -10000` 或 `top <= -10000`），自动回退到当前显示器工作区居中 `1180 * scale` × `740 * scale` 矩形，绝不让窗口跑出屏幕外！
     - 恢复 `SetWindowPlacement` + `SetWindowPos(hwnd, HWND_TOP, ..., SWP_FRAMECHANGED | SWP_SHOWWINDOW)` + `ShowWindow(hwnd, SW_SHOW)` + `SetForegroundWindow(hwnd)` + `RefreshFlutterView()`！
   - **`WM_CLOSE` 始终执行彻底退出流程**：
     - 即使 `intercept_close_` 传入也不再拦成悬浮窗，收到 `WM_CLOSE` 立即走 `onForceQuitRequested`（600ms 超时保底 `DestroyWindow` -> `ExitProcess`）。

### 2.3 修复智能自动独占导致其他软件没声音（SMTC + Core Audio 双引擎）
1. 升级 `windows/runner/audio_session_monitor.h`、`audio_session_monitor.cpp` 与 `windows/runner/CMakeLists.txt`：
   - 在 `windows/runner/CMakeLists.txt` 链接 `windowsapp.lib`（Windows 11 SDK 自带，零外部依赖）；
   - 在 `OtherAudioSessionsSnapshot` 新增字段：
     - `std::vector<int64_t> all_session_pids`（所有非本进程、未静音、非过期的 `Active || Inactive` 会话 PID，用于捕捉非 SMTC 软件在独占锁期间新建会话）；
     - `std::vector<std::string> smtc_playing_apps`（通过 Windows SMTC 检测到的正在 `Playing` 的其他媒体软件，如 Chrome/Edge/Firefox/VLC/PotPlayer 等）。
   - **安全 MTA 线程查询 Windows SMTC（关键防死锁红线！）**：
     - 在 `audio_session_monitor.cpp` 中使用 `<winrt/Windows.Media.Control.h>` + `<winrt/Windows.Foundation.Collections.h>`；
     - **严禁在 `wWinMain` 的 STA 线程直接调用 `.get()`**！创建一个轻量常驻 MTA 后台线程（`winrt::init_apartment(winrt::apartment_type::multi_threaded)`，在首次查询时启动，按请求同步/缓存刷新 `GlobalSystemMediaTransportControlsSessionManager::RequestAsync().get()` 并遍历 `GetSessions()`）：
       - 对每个 session 读取 `GetPlaybackInfo().PlaybackStatus() == GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing`；
       - 忽略 `SourceAppUserModelId` 为空或包含 `ace_music_player` 的自身会话；
       - 将其他正在播放的 `SourceAppUserModelId`（简化为可读短名，如 `chrome.exe` / `msedge.exe`）存入 `smtc_playing_apps`；
       - 所有 WinRT 调用包裹在 `try { ... } catch (...) {}` 内，确保绝不崩溃且单次查询等待上限不超过 `200ms`。
   - 在 `flutter_window.cpp` 的 `ace_music_player/audio_sessions` 通道返回新增字段：`'allSessionPids'`、`'smtcPlayingApps'`。
2. 升级 `lib/core/utils/smart_exclusive_arbiter.dart` 与 `lib/core/platform/audio_session_monitor.dart`：
   - `OtherAudioSessionsSnapshot` 新增 `allSessionPids: Set<int>` 与 `smtcPlayingApps: List<String>`；
   - `SmartExclusiveArbiter({this.promoteTicks = 3, this.yieldCooldownTicks = 6})`：
     - **任一以下条件满足即视为「其他软件需要音频」**：
       - `snapshot.smtcPlayingApps.isNotEmpty`
       - `snapshot.audiblePids.isNotEmpty`
       - 当前已独占时：`snapshot.activeUnmutedPids.difference(_baselineSilentPids).isNotEmpty` 或 `snapshot.allSessionPids.difference(_baselineKnownPids).isNotEmpty`
     - **让出与冷却机制**：
       - 一旦从独占退回共享，设置 `_cooldownTicks = yieldCooldownTicks`（6 × 900ms ≈ 5.4s）；冷却期内不重新抢占独占，让浏览器/视频/游戏从容获取 WASAPI 共享流正常出声！
       - 进入独占时同时记录 `_baselineSilentPids` 与 `_baselineKnownPids`，并在独占期间持续修剪已退出/失活的基线 PID；
       - 只要本软件暂停（`!isAppPlaying`），立即释放独占并将冷却清零。
3. 更新 `lib/presentation/pages/settings_page.dart` 说明文字：
   - 在三模式说明中补充：`智能自动独占通过系统媒体控制（SMTC）与音频会话监测自动避让其他软件（切回共享后留有 5 秒缓冲窗口）；若部分独立游戏/语音软件仍需同时发声，可切至「共享混音」。`

### 2.4 升级桌面悬浮窗 UI（`lib/presentation/widgets/desktop_mini_widget.dart`）
1. 适配 `380 × 86` 尺寸（零溢出），彻底摆脱单调大黑块，视觉与主界面内 `PlaybackBar` 对齐：
   - 底层使用当前专辑封面的高斯模糊柔光（`ImageFiltered(blur sigma 20)`，无封面时使用暖金/深蓝渐变底色）+ 轻透黑曜石玻璃遮罩 + 圆角 1px 高光描边；
   - 顶部保留 2px 可点击/拖拽 `PrecisionBar` 实时进度条；
   - 左侧可拖拽区（`GestureDetector` 同时支持 `onPanStart: (_) => windows.startMiniDrag()` 与 **`onDoubleTap: windows.exitDesktopMiniMode`** 双击还原主窗口！）：
     - `46×46` 带细边框圆角封面；
     - 歌名（13px 粗体）+ 歌手与实时播放时间（`Artist · 01:24 / 03:52`）+ 轻量 `AudioSpectrumBars`（`barCount: 6, height: 11`）；
   - 右侧紧凑控制区：`上一首` + 暖白方形 `播放/暂停` + `下一首` + 1px 细竖线 + `还原主窗口`（tooltip `'还原主窗口'`）+ `退出`（tooltip `'彻底退出'`，`dangerHover: true`）。

---

### 2.5 测试与静态检查
1. 单元测试：
   - 更新 `test/unit/smart_exclusive_arbiter_test.dart`：覆盖 `smtcPlayingApps` 立即让出、新会话 `allSessionPids` 立即让出、`yieldCooldownTicks` 冷却窗口防抢占、基线修剪与暂停释放；
   - 更新 `test/unit/window_notifier_test.dart`：验证 `close()` 永远直接调用 `forceClose()`（即使旧配置里 `minimizeToDesktopWidgetOnClose == true` 也不再进入悬浮窗！），且 `minimize()` 在开启 `minimizeToDesktopWidgetOnMinimize` 时进入悬浮窗；
2. Widget 测试：
   - 更新 `test/widget/desktop_mini_widget_test.dart`：验证 `DesktopMiniWidget` 在 `Size(380, 86)` 下零溢出、双击封面/标题区还原主窗口、点还原按钮还原主窗口、点关闭直接彻底退出、从设置页开启最小化转悬浮窗生效且设置页不再展示关闭转悬浮窗开关；
   - 同步维护 `test/widget/settings_page_test.dart` 等。
3. 必跑验证命令：
   - `dart format --output=none --set-exit-if-changed lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（验证含 C++/WinRT SMTC 的 Windows Runner 零错误编译）

## 3. 范围限制
- **严禁加入任何登录、联网、在线搜索或推荐功能**。
- `lib/domain/` 严禁引入 Flutter UI、`media_kit` 或 `window_manager` 依赖。
- WinRT SMTC / Core Audio / DWM 圆角逻辑严格隔离在 `windows/runner/` 与 `Platform.isWindows` 分支内，严禁破坏 macOS / Android 编译。
- 禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 纯净无违禁依赖。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 编译零错误。
