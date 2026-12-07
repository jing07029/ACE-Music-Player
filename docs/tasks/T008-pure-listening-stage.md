# T008 — 纯净沉浸听歌舞台与 Folia × Rhine-Lab 动效美学升级

- **阶段**：阶段 4（纯净听歌体验与高颜值动效升级）
- **前置条件**：`T007` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
解决用户反馈的核心痛点——「缺乏不遮挡壁纸的纯净听歌界面」——并融合 `folia-major`（全画幅通透流光歌词与多视觉舞台）与 `Rhine-Music-Database`（精密终端遥测、1px 精细结构线、动态音频频谱波形）的设计语言与动效表达，同时**严格坚守纯本地播放器定位（严禁登录、联网、推荐或在线搜索）**。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI）
1. `lib/domain/models/pure_stage_config.dart`：
   - 定义 `enum PureStageStyle { zen, stream, vinylCard }`：
     - `zen`：`极简壁纸`（壁纸优先，90%+ 画面完整呈现壁纸，仅左下角极简曲目微条 + 底部单行流光当前歌词）
     - `stream`：`流光歌词`（Folia Stream 风格：无侧边栏、无卡片框，大号通透居中同步动态歌词浮于清晰壁纸之上）
     - `vinylCard`：`黑胶心象`（Folia Card × Rhine Terminal 风格：悬浮黑胶旋转封面 + 精密音频遥测 + 律动频谱 + 右侧无框通透歌词）
     - 提供 `storageKey`、`fromStorageKey`、`displayName`。
   - 定义不可变 `PureStageConfig`：
     - `style: PureStageStyle`（默认 `PureStageStyle.zen`）
     - `crispWallpaper: bool`（默认 `true`：纯净听歌舞台在自定义壁纸模式下以清晰低虚化、中央 0% 遮罩的通透 vignette 展示壁纸，不遮挡壁纸本体；关闭时沿用全局壁纸模糊与遮罩参数）
     - `autoHideHud: bool`（默认 `true`：鼠标静止 3.5 秒后柔滑隐藏顶部与底部悬浮控制栏）
     - 提供 `defaults`、`copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
2. 扩展 `lib/domain/repositories/settings_repository.dart`（并同步更新 `lib/data/storage/settings_repository_impl.dart` 与 `test/support/playback_fakes.dart`）：
   - 新增：
     - `Future<PureStageConfig> loadPureStageConfig()`
     - `Future<void> savePureStageConfig(PureStageConfig config)`

### 2.2 Presentation Provider 层
1. `lib/presentation/providers/pure_stage_provider.dart`：
   - `pureStageProvider`：`NotifierProvider<PureStageNotifier, PureStageState>`：
     - 启动时从 `SettingsRepository` 加载 `PureStageConfig`（防竞态 `_revision` 与串行保存 `_pendingSave`）。
     - 提供方法：`setStyle(PureStageStyle)`、`setCrispWallpaper(bool)`、`setAutoHideHud(bool)`。

### 2.3 核心视觉与动效组件
1. **升级 `lib/presentation/widgets/wallpaper_backdrop.dart`**：
   - 增加可选参数 `bool pureStageMode = false` 与 `bool crispWallpaper = false`：
     - 当 `pureStageMode && crispWallpaper` 时：
       - 若为 `WallpaperMode.customImage`，取消或极轻微化背景模糊（如 `blurSigma = 0`），让用户精心挑选的自定义壁纸纤毫毕现！
       - 遮罩层（Layer 3）切换为**通透电影暗角渐变（Vignette Scrim）**：顶部约 `0.24` 暗角 → 中央宽广区域 **`0.0` 完全透明不遮挡壁纸** → 底部约 `0.42` 柔和渐变（确保底部悬浮单行歌词与控件高对比清晰可读）。
     - 若为 `WallpaperMode.currentCoverBlur` 或 `!crispWallpaper`，保持柔和的氛围模糊与较轻盈的通透遮罩（如 `scrimOpacity * 0.65`），兼具氛围感与通透感。
2. **新建 `lib/presentation/widgets/audio_spectrum_bars.dart`（Rhine-Lab 风格律动频谱波形）**：
   - 接收 `isPlaying: bool`、`positionMs: int`、`seedKey: String`、`barCount: int`（默认 `16`）、`height: double`（默认 `24`）、`color: Color?`。
   - **重要工程约定（流畅且绝不卡死 Widget 测试 `pumpAndSettle`）**：
     - **禁止使用无限循环 `AnimationController.repeat()`**！
     - 通过确定性多谐波函数（以 `seedKey.hashCode` 与 `positionMs` 计算各频柱目标高度，播放时随 `positionMs` 推进平滑跃动，暂停时平滑回落至极低静止微线）搭配 `AnimatedContainer`（约 `140~180ms` `Curves.easeOut`）或有限时长隐式补间渲染，既在真实 Windows 播放中随 `media_kit` 进度流丝滑跃动，又保证所有 Widget 测试 `pumpAndSettle()` 瞬时收敛零超时！
3. **新建 `lib/presentation/pages/pure_listening_page.dart`（全画幅纯净沉浸听歌舞台）**：
   - 作为独立全画幅路由页面打开，**完全隐藏侧边栏与常规内容容器盒**，把整个窗口画布交还给壁纸与音乐：
   - **鼠标/触控自动隐藏 HUD 机制**：
     - 使用 `MouseRegion(onHover: ...)` + `Listener(onPointerDown: ...)` 唤醒 HUD；当 `config.autoHideHud == true` 且非交互状态静止约 `3.5s` 后，通过 `AnimatedOpacity(duration: Duration(milliseconds: 280))` 柔滑淡出顶部条与底部悬浮控条，并配合 `IgnorePointer` 避免误触；**组件 `dispose()` 必须取消 `Timer`**（零 pending timer）。
     - 底部悬浮控制栏拖拽进度条期间不自动隐藏。
   - **顶部极简悬浮栏**（无边框/全屏时无缝兼容窗口控制按钮）：
     - 左：半透明胶囊按钮「返回 (`Esc`)」；
     - 右：三风格胶囊切换（`极简壁纸` / `流光歌词` / `黑胶心象`）+ 「清晰壁纸」图标切换 + 「导入 `.lrc`」图标按钮 + 「全屏 (`F11`)」图标按钮（桌面端）。
   - **三种纯净舞台呈现**：
     1. **`PureStageStyle.zen`（极简壁纸）**：
        - 中央及主体画面完全留白展现壁纸！
        - 左下角（悬浮于底栏上方安全位置）轻盈展示半透明极简曲目微卡：圆角小封面 + 曲名/歌手 + Rhine 风格等宽遥测读数（如 `FLAC · 960 KBPS · DSP`）+ 紧凑 `AudioSpectrumBars`。
        - 底部居中悬浮**单行流光当前歌词**（含可选双语翻译行），采用 `AnimatedSwitcher`（280ms 淡入 + 轻微上浮），文字自带柔和暗色阴影（`Shadow`），无需厚重底框即可在亮/暗壁纸下清晰可读！
     2. **`PureStageStyle.stream`（流光歌词 — Folia Stream 风格）**：
        - 全画幅通透壁纸之上，居中无框展示 `SyncedLyricsView`（通过可选参数 `transparentMode: true` 增强文字暗阴影可读性与更大字号 `26~28px` 高亮流光，点击任意行依旧精确 Seek！），下方精致悬浮紧凑曲目条与 `AudioSpectrumBars`。
     3. **`PureStageStyle.vinylCard`（黑胶心象 — Folia Card × Rhine Terminal 风格）**：
        - 宽屏（`>= 820px`）左右留白通透构图：左侧为悬浮黑胶/唱片艺术展示（圆润光晕黑胶盘面内嵌专辑封面，利用 `AnimatedRotation(turns: positionMs / 24000, duration: Duration(milliseconds: 240))` 随播放进度丝滑缓转、暂停定格，零无限动画泄漏！下方配 1px 精细分隔线、等宽时间/格式/DSP 遥测读数与 `AudioSpectrumBars`）；右侧为无框通透 `SyncedLyricsView`。
        - 窄屏（`< 820px`）优雅切换为紧凑顶部唱片信息 + 下方通透滚动歌词，三尺寸严格零溢出！
   - **底部极简悬浮播放胶囊**：
     - 轻盈玻璃胶囊，包含：等宽时间进度条（可拖拽预览与松手 Seek）+ 播放模式 / 上一首 / 播放暂停 / 下一首 / 静音。
   - **舞台内快捷键**（复用 `CallbackShortcuts`）：
     - `Escape`：退出纯净听歌舞台返回主界面（若仅处于舞台内直接 `Navigator.pop`）；
     - `Space`：播放/暂停；`←/→`：快退/快进 5 秒；`Ctrl+←/→`：上/下一首；`↑/↓`：音量 ±5%；`M`：静音；`F11`：全屏切换；`Digit1` / `Digit2` / `Digit3`：分别切换 `极简壁纸` / `流光歌词` / `黑胶心象`。

### 2.4 主壳、底部播放条与歌词页联动和动效精修
1. 更新 `lib/presentation/widgets/synced_lyrics_view.dart`：
   - 增加可选 `bool pureStageStyle = false` 参数：开启时略微加大高亮字号（`26px`）并加强双层柔和文字投影，使歌词在无卡片框的纯壁纸上依然锐利可读。
2. 更新 `lib/presentation/widgets/playback_bar.dart`：
   - 时间读数启用等宽数字特性（`fontFeatures: [FontFeature.tabularFigures()]`），播放跳秒零抖动。
   - 曲目信息右侧新增轻巧状态微标：播放中显示迷你 `AudioSpectrumBars`（例如 `barCount: 5, height: 14`），若 DSP 开启显示细巧 `DSP` 胶囊。
   - 点击封面/曲目信息区或新增的专属「纯净听歌」图标按钮（`tooltip: '纯净听歌模式'`），回调 `onOpenPureStage` 直接推入 `PureListeningPage`（丝滑 `PageRouteBuilder` 360ms 淡入 + 微缩放过渡！）。
3. 更新 `lib/presentation/pages/lyrics_page.dart`：
   - 操作区新增「纯净听歌」按钮（点击同样进入 `PureListeningPage`），方便用户在歌词管理页一键切入全画幅欣赏壁纸。
4. 更新 `lib/presentation/shell/app_shell.dart`：
   - 为主内容区 Tab 切换接入轻盈 `AnimatedSwitcher`（220ms 交叉淡入 + 轻微位移），提升整体桌面端操作顺滑度。
   - 提供 `_openPureStage()` 方法并以自定义丝滑转场打开 `PureListeningPage`（同时传给 `PlaybackBar` 与 `LyricsPage`）。

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/pure_stage_test.dart`：覆盖 `PureStageConfig` 默认值、JSON 往返序列化、枚举键值解析、`SettingsRepositoryImpl` 持久化与损坏恢复，以及 `PureStageNotifier` 切换风格/清晰壁纸/自动隐藏 HUD 与持久化。
2. Widget 测试（`test/widget/pure_listening_page_test.dart` 并同步更新 `test/widget/app_smoke_test.dart` / `test/widget/lyrics_page_test.dart`）：
   - 验证从主界面点击 `PlaybackBar` 曲目区或「纯净听歌」按钮以丝滑转场打开 `PureListeningPage`，且按 `Esc` 或点击返回按钮正常返回主界面！
   - 覆盖 `1180x740`、`920x620`、`390x844` 三种尺寸在 `极简壁纸`、`流光歌词`、`黑胶心象` 三种风格下均**零溢出、零 pending timer**！
   - 验证快捷键 `1` / `2` / `3` 实时切换三种舞台风格、`Space` 播放暂停、`F11` 全屏切换。
   - 验证 `autoHideHud` 在 3.5 秒静止后隐藏 HUD、指针移动重新浮现，且退出页面正确清理定时器。
   - 验证「清晰壁纸」切换与在 `流光歌词` 模式下点击歌词精确 Seek。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- **严禁加入任何登录、联网请求、在线曲库搜索或推荐功能**，100% 保持本地无损音乐播放器初心。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 零 Flutter UI / `media_kit` / `window_manager` 导入；禁止硬编码本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` / `window_manager` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过（零溢出、零 pending timer、零 `pumpAndSettle` 超时）。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
