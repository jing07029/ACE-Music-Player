# T004 — 高颜值毛玻璃主界面与自定义壁纸引擎

- **阶段**：阶段 2（视觉升级与壁纸系统 · 里程碑 M2 闭环）
- **前置条件**：`T003` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
实现 `WallpaperConfig` 模型与持久化、本地壁纸安全导入与自适应主色提取服务、四层背景合成管线（底图交叉淡入 → 光学模糊 → 可读性暗角遮罩 → 毛玻璃功能层）、可交互「壁纸设置」调优面板，并对主界面与曲库列表完成 Frosted Studio 视觉打磨与虚拟化性能优化，达成 **里程碑 M2（高颜值 + 可自由换壁纸且任意壁纸下文字清晰可读）**。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI）
1. `lib/domain/models/wallpaper_config.dart`：
   - 定义 `enum WallpaperMode { defaultGradient, customImage, currentCoverBlur }`，提供 `storageKey`、`fromStorageKey` 与中文名（`默认渐变`、`自定义壁纸`、`封面氛围`）。
   - 定义不可变 `WallpaperConfig`，字段严格对齐 `docs/ARCHITECTURE.md` 第 3.3 节：
     - `mode: WallpaperMode`（默认 `WallpaperMode.defaultGradient`）
     - `imagePath: String?`
     - `blurSigma: double`（范围 `0.0 ~ 32.0`，默认 `14.0`，构造/反序列化自动 clamp）
     - `scrimOpacity: double`（范围 `0.15 ~ 0.80`，默认 `0.48`，构造/反序列化自动 clamp）
     - `accentColorValue: int?`（ARGB32 整数，`null` 表示自动取色或默认主题色）
     - `enableDynamicCoverTint: bool`（默认 `true`）
     - 提供使用哨兵 `_unset` 的 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode` 及 `WallpaperConfig.defaults` 常量/工厂。
2. 扩展 `lib/domain/repositories/settings_repository.dart`：
   - 新增：
     - `Future<WallpaperConfig> loadWallpaperConfig()`
     - `Future<void> saveWallpaperConfig(WallpaperConfig config)`
   - 同步更新 `lib/data/storage/settings_repository_impl.dart`（以 JSON 或键值持久化至 `shared_preferences`，损坏时安全回退默认配置）与现有测试 Fake（如 `test/support/playback_fakes.dart`）。

### 2.2 Service 层（壁纸导入与主色提取）
1. `lib/services/wallpaper/wallpaper_service.dart`：
   - 定义抽象接口 `WallpaperService`（便于单测与 Widget 测试注入 Fake）：
     - `Future<String> importWallpaper(String sourceFilePath)`
     - `Future<int?> extractDominantColor(String imagePath)`
     - `Future<void> deleteWallpaperFile(String filePath)`
   - 提供默认实现 `DefaultWallpaperService`（支持构造函数注入 `Directory? storageDirectory` 以便单元测试）：
     - `importWallpaper`：校验文件存在且扩展名在 `supportedWallpaperExtensions` 中（大小写不敏感）；读取字节并按 SHA-256 前缀命名复制到 `<storageDir>/wallpapers/wallpaper_<hash>.<ext>`（已存在则直接复用路径，避免用户移动/删除原图导致壁纸失效）。
     - `extractDominantColor`：使用 Flutter 内置 `dart:ui` `instantiateImageCodec(bytes, targetWidth: 32, targetHeight: 32)` 轻量降采样解码图片，计算适合暗色毛玻璃界面的主强调色（过滤极黑/极白/低饱和噪点像素，在 HSL 空间适度校正明度与饱和度保证文字和控件清晰高级）；文件缺失或解码失败时优雅返回 `null` 而不抛异常（无需额外引入重型三方依赖）。
     - `deleteWallpaperFile`：仅安全删除位于 `<storageDir>/wallpapers/` 内的导入副本，禁止误删用户原始目录文件。

### 2.3 Core Theme 层（自适应暗色主题）
1. `lib/core/theme/app_theme.dart`：
   - 定义默认强调色（`0xFFA8C7FA`）与 6~8 个精选桌面暗色主题预设强调色（用于壁纸面板手动微调）。
   - 提供 `buildAppTheme(Color accentColor)` 生成 Material 3 暗色 `ThemeData`（`scaffoldBackgroundColor: Colors.transparent`、中文字体回退链、精致的 Slider / Chip / Button / ListTile 样式）。

### 2.4 Presentation 层（四层背景合成管线、壁纸面板与视觉/性能优化）
1. `lib/presentation/providers/wallpaper_provider.dart`：
   - `wallpaperServiceProvider`：`Provider<WallpaperService>`（默认 `DefaultWallpaperService()`）。
   - `wallpaperProvider`：`NotifierProvider<WallpaperNotifier, WallpaperState>`：
     - `WallpaperState` 包含：`config: WallpaperConfig`、`effectiveAccentColorValue: int`、`isImporting: bool`、`noticeMessage: String?`、`errorMessage: String?`。
     - 启动时加载已保存的 `WallpaperConfig`；若 `mode == customImage` 但 `imagePath` 对应文件已不存在，优雅降级为 `defaultGradient` 而不崩溃。
     - 监听 `playbackProvider` 当前曲目的 `coverCachePath`：
       - 当 `config.enableDynamicCoverTint == true` 且当前曲目有封面时，异步提取封面主色（内存按路径缓存结果，避免切歌重复解码），实时融合更新 `effectiveAccentColorValue`。
       - 若用户手动指定了 `accentColorValue`（非 `null`）且未启用动态封面融色（或当前无封面），使用用户指定色；若 `mode == customImage` 且为自动取色，可自动从壁纸提取主色。
     - 提供方法：`setMode(WallpaperMode)`、`importCustomWallpaper(String sourcePath)`、`clearCustomWallpaper()`、`setBlurSigma(double)`、`setScrimOpacity(double)`、`setAccentColor(int?)`、`setEnableDynamicCoverTint(bool)`、`resetDefaults()`、`reportError(Object error)`。
2. `lib/presentation/widgets/wallpaper_backdrop.dart` — 严格落地 `docs/ARCHITECTURE.md` 第 4.3 节 **四层背景合成管线**：
   - **Layer 1（底图）**：
     - `customImage` 且文件有效 → `Image.file(..., fit: BoxFit.cover, gaplessPlayback: true)`
     - `currentCoverBlur` 且当前播放曲目有有效 `coverCachePath` → 当前专辑封面 `Image.file`（无封面时自动降级为融合当前强调色的深邃氛围渐变）
     - `defaultGradient` → 融合 `effectiveAccentColor` 的多段深邃渐变背景
     - 使用 `AnimatedSwitcher(duration: const Duration(milliseconds: 500))` 实现切壁纸 / 切歌平滑交叉淡入。
   - **Layer 2（光学模糊）**：
     - 当 `blurSigma > 0.1` 时使用 `ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma, tileMode: TileMode.clamp))` 对底图层做高斯模糊（无黑边溢色且比全屏 `BackdropFilter` 性能更高）。
   - **Layer 3（可读性暗角遮罩 Scrim）**：
     - 上下略浓、中间略通透的渐变暗色蒙层，透明度严格由 `scrimOpacity` 控制，确保任何亮色壁纸下文字、图标和按钮均具备高对比度。
   - **Layer 4（毛玻璃功能层）**：
     - 升级 `lib/presentation/widgets/glass_panel.dart`，支持可选 `borderRadius`、`blurSigma`、`tintOpacity`、`highlightBorder` 参数，保留标志性 1px 微弱高光描边（`Colors.white.withValues(alpha: 0.12)`）。
3. `lib/presentation/pages/wallpaper_studio_page.dart`（接入主壳「壁纸设置」Tab）：
   - 现代化毛玻璃设置卡片布局，所有调节均**实时作用于当前背景**：
     - **壁纸模式选择**：`默认渐变` / `自定义壁纸` / `封面氛围` 三选一卡片或分段按钮。
     - **自定义图片导入区**：使用 `file_selector` 的 `openFile`（按 `supportedWallpaperExtensions` 过滤）导入本地壁纸，展示当前壁纸缩略图与文件名，提供「更换壁纸」「清除壁纸」「恢复默认」按钮。
     - **视觉参数实时微调**：
       - 「背景模糊度（Blur）」滑块（`0.0 ~ 32.0`，显示当前数值）；
       - 「暗色遮罩强度（Scrim）」滑块（`15% ~ 80%`，显示当前百分比）；
     - **主题强调色与动态氛围**：
       - 开关：「切歌时融合专辑封面色调」；
       - 强调色圆点选择器：「自动取色」+ 预设精选色调，选中态有高亮外环。
   - 严格适配宽屏（`1180x740`、`920x620`）与窄屏（`390x844`），可滚动且零溢出。
4. **主界面 Frosted Studio 质感与长列表性能优化**：
   - 更新 `lib/app.dart` 为 `ConsumerWidget`，订阅 `wallpaperProvider` 的 `effectiveAccentColorValue` 驱动 `buildAppTheme`。
   - 更新 `lib/presentation/shell/app_shell.dart`：外层接入 `WallpaperBackdrop` 替换旧静态渐变；「壁纸设置」Tab 渲染 `WallpaperStudioPage`；强化侧边栏选中态的主题强调色光晕与层次感。
   - 优化 `lib/presentation/pages/library_page.dart`：
     - 将长列表改为 **`CustomScrollView` + `SliverList.builder`** 惰性虚拟化渲染，避免 378+ 首曲库一次性构建全部列表项；
     - 单个列表项改用轻量半透明玻璃行卡片（半透明底色 + 1px 细描边 + 正在播放曲目的强调色高亮），避免每行独立 `BackdropFilter` 导致 GPU 掉帧（保留主侧边栏、底栏与设置卡片的毛玻璃模糊）。
   - 精致化 `lib/presentation/widgets/playback_bar.dart` 的视觉细节（强调色进度条、格式胶囊徽章、封面圆角与阴影）。

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/wallpaper_config_test.dart`：覆盖默认值、范围 clamp（`blurSigma` / `scrimOpacity`）、JSON 往返序列化、可清空字段 `copyWith` 以及 `SettingsRepositoryImpl` 持久化往返与损坏恢复。
   - `test/unit/wallpaper_service_test.dart`：使用临时目录验证合法图片导入复制、内容哈希复用、不支持扩展名/不存在文件报错以及安全删除（不删除目录外文件）。
   - `test/unit/wallpaper_notifier_test.dart`：基于 `FakeWallpaperService` 与 `FakeSettingsRepository`，覆盖启动加载、失效壁纸路径自动降级、导入壁纸并自动切到 `customImage`、调整模糊/遮罩持久化、切歌动态取色与缓存、重置默认。
2. Widget 测试（`test/widget/`）：
   - 更新 `test/widget/app_smoke_test.dart`（并在 `test/support/playback_fakes.dart` 补齐 `FakeWallpaperService` 与 `WallpaperConfig` 方法），新增覆盖「壁纸设置」页三尺寸无溢出渲染、模式切换、滑块拖动、预设配色切换及自定义壁纸导入回调测试。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务聚焦高颜值毛玻璃界面与自定义壁纸引擎，**不要提前实现 LRC 歌词解析、酷狗匹配或沉浸式歌词页**（留待 `T005 ~ T006`）。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 严禁依赖 Flutter UI；禁止硬编码本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
