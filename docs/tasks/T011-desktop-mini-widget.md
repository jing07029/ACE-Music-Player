# T011 — 退出时可选保留仅贴桌面底层悬浮切歌窗（Windows 原生 Z-Order）

- **阶段**：阶段 4（桌面常驻微控体验）
- **前置条件**：`T010` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
满足用户需求：「在退出软件时，在桌面上最好保留一个悬浮窗口方便切换歌曲（选择开启），但仅限于桌面以防遮挡其它软件」。
通过 Windows 原生 Win32 `HWND_BOTTOM` Z-Order 锁定（兼容 Windows 11 25H2 DirectComposition，绝不使用易崩溃的 `WorkerW` 父子挂载黑客手段）+ `WM_CLOSE` 关闭拦截 + 精致 Rhine × Folia 迷你桌面浮条，实现**可选开启、绝不遮挡任何其他软件窗口、支持切歌/拖动/一键还原主窗口/彻底退出**的桌面悬浮窗体验，同时保持 Android / macOS 跨平台编译零破坏。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI / `window_manager`）
1. 扩展 `lib/domain/models/window_preferences.dart`：
   - 新增字段：`minimizeToDesktopWidgetOnClose: bool`（默认 `false`）。
   - 向后兼容旧 JSON（缺失时默认 `false`），同步更新 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
   - 无需改 `SettingsRepository` 接口签名（沿用 `loadWindowPreferences` / `saveWindowPreferences`）。

### 2.2 Windows Win32 原生通道（`windows/runner/flutter_window.h` & `windows/runner/flutter_window.cpp`）
在 `FlutterWindow::OnCreate()` 注册轻量 `flutter::MethodChannel<flutter::EncodableValue>`，通道名 `'ace_music_player/desktop_mini'`，支持以下方法：
1. `setInterceptClose`（参数 `bool`）：设置 `intercept_close_` 标志。
   - 在 `FlutterWindow::MessageHandler` 拦截 `WM_CLOSE`：若 `intercept_close_ && !force_closing_ && !desktop_mini_mode_`，通过通道回调 Dart 侧 `'onCloseRequested'` 并直接 `return 0`（不退出进程）。
2. `enterDesktopMiniMode`：
   - 若已在 `desktop_mini_mode_` 直接返回成功。
   - 保存当前窗口状态：`saved_style_`（`GWL_STYLE`）、`saved_ex_style_`（`GWL_EXSTYLE`）、`saved_placement_`（`WINDOWPLACEMENT`）与 `saved_rect_`（`GetWindowRect`）。
   - 若窗口处于最大化或全屏，先执行 `ShowWindow(hwnd, SW_RESTORE)`。
   - 计算 DPI 缩放后的迷你尺寸（约 `350 × 88` 逻辑像素 × `GetDpiForWindow(hwnd) / 96.0`），基于工作区 `SystemParametersInfo(SPI_GETWORKAREA, ...)` 定位到桌面右下角留白处（距右/底各约 `24 * scale`）。
   - 设置无边框迷你窗口样式：移除 `WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX`，增加 `WS_POPUP | WS_VISIBLE`；扩展样式添加 `WS_EX_TOOLWINDOW` 且移除 `WS_EX_TOPMOST` / `WS_EX_APPWINDOW`。
   - 开启 `desktop_mini_mode_ = true;`。
   - 调用 `SetWindowPos(hwnd, HWND_BOTTOM, x, y, w, h, SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW)`。
   - **关键防遮挡机制（核心红线）**：
     - 在 `FlutterWindow::MessageHandler` 处理 `WM_WINDOWPOSCHANGING`：当 `desktop_mini_mode_ == true` 时，强制将 `WINDOWPOS* pos` 的 `pos->hwndInsertAfter = HWND_BOTTOM; pos->flags &= ~SWP_NOZORDER;`！这样即使点击切歌或拖动悬浮窗，窗口也始终被 Win32 锁定在 Z-Order 最底层（仅贴桌面），**绝对不会遮挡任何其他软件窗口**！
     - 同时处理 `WM_GETMINMAXINFO`：当 `desktop_mini_mode_ == true` 时，将 `ptMinTrackSize` 放宽为较小值（如 `260 × 72` × scale），避免被主窗口 `920×620` 最小尺寸限制卡死无法缩小！
3. `exitDesktopMiniMode`：
   - 设置 `desktop_mini_mode_ = false;`。
   - 还原 `saved_style_` 与 `saved_ex_style_`（含恢复任务栏显示），恢复 `saved_placement_` / `saved_rect_`，并调用 `SetWindowPos(hwnd, HWND_TOP, ...)`、`ShowWindow(hwnd, SW_SHOW)`、`SetForegroundWindow(hwnd)` 优雅还原主界面。
4. `startDrag`：
   - 仅在 `desktop_mini_mode_`（或无边框）时调用 `ReleaseCapture(); SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);`，使悬浮窗在桌面上顺滑自由拖动（拖动后因 `WM_WINDOWPOSCHANGING` 仍保持 `HWND_BOTTOM` 不遮挡其他应用！）。
5. `forceClose`：
   - 设置 `force_closing_ = true; intercept_close_ = false; desktop_mini_mode_ = false;`，调用 `DestroyWindow(hwnd)` 彻底退出进程。

### 2.3 Platform 抽象与 Provider 状态管理
1. 扩展 `lib/core/platform/platform_service.dart` 中的 `DesktopWindowController`（并同步更新 `NativeDesktopWindowController` 与 `test/support/playback_fakes.dart` 中的 `FakeDesktopWindowController`）：
   - 新增：
     - `Stream<void> get closeRequestedStream`
     - `Future<void> setInterceptClose(bool enabled)`
     - `Future<void> enterDesktopMiniMode()`
     - `Future<void> exitDesktopMiniMode()`
     - `Future<void> startMiniDrag()`
     - `Future<void> forceClose()`
   - 在 `NativeDesktopWindowController` 中通过 `MethodChannel('ace_music_player/desktop_mini')` 仅在 `Platform.isWindows` 时与 C++ Runner 通信（非 Windows 平台安全 no-op，确保 Android/macOS 正常编译）；进入 mini 模式前可将 `window_manager` 的最小尺寸放宽，退出 mini 模式后重新确保最小尺寸 `920×620` 与用户的 `borderless` / `alwaysOnTop` 偏好恢复！
   - 处理通道缺失异常（例如在无原生 Runner 的测试环境安全吞掉 `MissingPluginException`）。
2. 更新 `lib/presentation/providers/window_provider.dart`：
   - `WindowState` 新增 `isDesktopMiniMode: bool`（默认 `false`）。
   - 在 `build()` 中订阅 `_controller.closeRequestedStream`（并在 `ref.onDispose` 取消订阅）：当收到关闭请求且 `state.preferences.minimizeToDesktopWidgetOnClose && !state.isDesktopMiniMode` 时调用 `enterDesktopMiniMode()`，否则调用 `forceClose()`。
   - 启动加载 `WindowPreferences` 后同步调用 `_controller.setInterceptClose(prefs.minimizeToDesktopWidgetOnClose)`。
   - 新增方法：
     - `Future<void> setMinimizeToDesktopWidgetOnClose(bool enabled)`（持久化并下发 `setInterceptClose`）；
     - `Future<void> enterDesktopMiniMode()`（若当前处于全屏则先退出全屏再进入迷你窗，更新 `isDesktopMiniMode = true`）；
     - `Future<void> exitDesktopMiniMode()`（退出迷你窗、重新应用 `borderless` / `alwaysOnTop`，更新 `isDesktopMiniMode = false`）；
     - `Future<void> startMiniDrag()`；
     - `Future<void> forceClose()`（彻底退出）；
   - 更新原有 `close()`：若 `state.preferences.minimizeToDesktopWidgetOnClose && !state.isDesktopMiniMode`，同样进入桌面悬浮窗而非直接退出，确保点系统 `X` 和点无边框自绘 `X` 行为完全一致！

### 2.4 精致桌面悬浮窗 UI 与设置项
1. 新建 `lib/presentation/widgets/desktop_mini_widget.dart`（严格沿用 Rhine × Folia 视觉与 `AceIcon` / `PrecisionBar` 风格，适配 `350 × 88` 极简小窗且零溢出！）：
   - 深邃微透黑曜石玻璃卡片 + 1px 精致细边框；
   - 最顶部全宽 2px 极细 `PrecisionBar` 实时播放进度条（无游标针，支持点击快进）；
   - 左侧可拖拽区域（`GestureDetector(onPanStart: (_) => windowNotifier.startMiniDrag())`）：
     - 42×42 圆角专辑小封面（缺失时显示 `AceIconType.disc`）；
     - 歌名（加粗 13px 单行省略）+ 歌手（11px 浅灰单行省略）；
   - 右侧紧凑精密控制区（使用 `AceIconButton`）：
     - `上一首`（`AceIconType.prevTrack`）
     - 暖白方形 `播放 / 暂停`（`primaryFilled: true`，32×32）
     - `下一首`（`AceIconType.nextTrack`）
     - 1px 细竖分割线
     - `还原主窗口`（`AceIconType.restore`，tooltip `'还原主窗口'`，调用 `exitDesktopMiniMode()`）
     - `彻底退出`（`AceIconType.close`，`dangerHover: true`，tooltip `'彻底退出'`，调用 `forceClose()`）
2. 更新 `lib/presentation/shell/app_shell.dart`：
   - 监听 `windowProvider.select((s) => s.isDesktopMiniMode)`：
     - 当进入 `isDesktopMiniMode == true` 时，若存在顶层推入的 `PureListeningPage` 路由则自动 `Navigator.of(context).popUntil((r) => r.isFirst)` 回到根部，并直接渲染 `const DesktopMiniWidget()`（全窗口铺满，零侧边栏/零多余边距！）；
     - 当退出 `isDesktopMiniMode == false` 时，无缝恢复完整 `AppShell`。
3. 更新 `lib/presentation/pages/settings_page.dart`（「窗口与显示设置」卡片）：
   - 新增开关：`关闭主窗口时保留桌面悬浮窗`（key: `const ValueKey('desktop-mini-on-close')`），副标题说明：`仅贴于桌面底层（不遮挡其他软件窗口），可在桌面切歌、还原或彻底退出`；
   - 当 `desktop == true` 时附带一个简洁的 `OutlinedButton`：「立即切换桌面悬浮窗」（点击调用 `windows.enterDesktopMiniMode()`，方便用户随时启用和体验）。

### 2.5 测试与静态检查
1. 单元测试（更新 `test/unit/window_notifier_test.dart` 与 `test/unit/audio_effect_test.dart`）：
   - 验证 `WindowPreferences.minimizeToDesktopWidgetOnClose` 默认 `false`、JSON 往返与旧 JSON 向后兼容；
   - 验证开启开关后：收到 `closeRequestedStream` 或调用 `close()` 会进入 `isDesktopMiniMode == true` 而不触发 `forceClose()`；
   - 验证关闭开关时：`close()` / `closeRequestedStream` 直接触发 `forceClose()`；
   - 验证全屏态进入迷你窗会先退出全屏、调用 `exitDesktopMiniMode()` 还原主窗口并重新应用 `borderless`/`alwaysOnTop`、调用 `forceClose()` 彻底退出。
2. Widget 测试（新增 `test/widget/desktop_mini_widget_test.dart` 并同步维护现有测试）：
   - 验证在设置页开启「关闭主窗口时保留桌面悬浮窗」后，点击关闭（或触发 `closeRequestedStream`）主界面切换为 `DesktopMiniWidget`（在 `Size(350, 88)` 下零溢出！）；
   - 验证在悬浮窗中点击播放/暂停、上一首、下一首、还原主窗口（恢复完整 `AppShell`）及彻底退出（触发 `forceClose`）；
   - 验证当用户在 `PureListeningPage` 中触发关闭转迷你窗时，自动退回并展示 `DesktopMiniWidget`。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：验证 C++ `flutter_window.cpp` 编译零错误并通过。

## 3. 范围限制
- **严禁加入任何登录、联网、在线搜索或推荐功能**。
- Windows Win32 逻辑必须严格收敛在 `windows/runner/` 与 `Platform.isWindows` 分支中，严禁破坏 macOS / Android 编译，`lib/domain/` 严禁引入任何平台或 UI 依赖。
- 禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` / `window_manager` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功编译（C++ Runner 零错误零新增警告）。
