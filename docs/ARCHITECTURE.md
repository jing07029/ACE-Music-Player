# ACE Music Player — 总体技术架构设计

## 1. 设计目标
构建一款**颜值出众、无损解码稳定、歌词与壁纸体验极佳**的本地音乐播放器。
- **近期目标**：在 **Windows** 上完成高完成度、可直接日常使用的桌面端播放器，并以本地真实无损曲库（约 380+ 首 FLAC/MP3 及酷狗格式 LRC 歌词）作为验收基准。
- **中期目标**：基于同一套 Flutter 代码库，启用 **macOS** 与 **Android** 构建，仅在平台抽象层补充移动端存储权限与后台通知栏媒体控制。

## 2. 总体分层架构

```mermaid
flowchart TD
    UI["Presentation Layer (Flutter UI + Riverpod)<br/>Desktop Shell / Immersive Player / Wallpaper Studio / Lyric View"]
    SVC["Service Layer<br/>AudioPlayerService (media_kit) | WallpaperService | PlatformService"]
    DOM["Domain Layer (Pure Dart)<br/>Track | LyricDocument | WallpaperConfig | PlaybackQueue | Repository Interfaces"]
    DATA["Data Layer<br/>MusicLibraryScanner | MetadataReader | LrcParser & SmartMatcher | LocalJsonStore"]
    OS["OS / Hardware<br/>Windows / macOS / Android File System & Audio Output"]

    UI --> SVC
    UI --> DOM
    SVC --> DOM
    DATA --> DOM
    SVC --> OS
    DATA --> OS
```

## 3. 核心数据模型（Domain）

### 3.1 `Track`（音频曲目）
| 字段 | 类型 | 说明 |
| :--- | :--- | :--- |
| `id` | `String` | 基于规范化文件路径生成的稳定哈希 ID |
| `filePath` | `String` | 音频文件完整路径 |
| `fileName` | `String` | 不含路径的文件名 |
| `folderName` | `String` | 所属直接子文件夹名（用于分类浏览，如 `English`、`Game`、`波动的心弦`） |
| `title` | `String` | 歌曲标题（优先读取内嵌 Tag，缺失时从文件名解析） |
| `artist` | `String` | 歌手（优先读取内嵌 Tag，缺失时解析 `Artist - Title`） |
| `album` | `String` | 专辑名（缺失时为 `未知专辑`） |
| `durationMs` | `int` | 时长（毫秒） |
| `format` | `String` | 格式扩展名（`flac` / `mp3` / `wav` 等） |
| `bitrate` | `int?` | 比特率（可选） |
| `coverCachePath` | `String?` | 提取到本地缓存目录的封面图片路径 |
| `customLyricPath` | `String?` | 用户手动绑定的 `.lrc` 歌词文件路径 |
| `lastModifiedMs` | `int` | 文件最后修改时间戳，用于增量扫描 |

### 3.2 `LyricDocument` 与 `LyricLine`
- `LyricLine`: `timestampMs: int`, `text: String`, `translation: String?`（支持同时间戳双语歌词合并）。
- `LyricDocument`: `lines: List<LyricLine>`（按时间升序排列）, `offsetMs: int`, `sourcePath: String?`, `isSynced: bool`。

### 3.3 `WallpaperConfig`
| 字段 | 类型 | 说明 |
| :--- | :--- | :--- |
| `mode` | `enum` | `defaultGradient` / `customImage` / `currentCoverBlur` |
| `imagePath` | `String?` | 用户导入并复制到应用配置目录的壁纸路径 |
| `blurSigma` | `double` | 背景高斯模糊强度（`0.0` ~ `32.0`，默认 `14.0`） |
| `scrimOpacity` | `double` | 暗色半透明遮罩强度（`0.15` ~ `0.80`，默认 `0.48`） |
| `accentColorValue` | `int?` | 主题强调色（支持从壁纸/封面自动提取或手动微调） |
| `enableDynamicCoverTint` | `bool` | 是否在切歌时融合专辑封面色调 |

## 4. 关键子系统设计

### 4.1 音乐库扫描与增量缓存
1. 用户可添加一个或多个本地音乐根目录（如 `D:\KuGou\Processed`）。
2. 递归遍历目录，过滤音频扩展名：`.flac`、`.mp3`、`.wav`、`.m4a`、`.aac`、`.ogg`、`.opus`。
3. 元数据解析采用后台 `Isolate` 批量处理，避免扫描数百首无损 FLAC 时阻塞 UI 渲染帧：
   - 优先使用 `audio_metadata_reader` 读取标题、歌手、专辑、时长与内嵌封面。
   - 若 Tag 缺失，自动从文件名 `歌手 - 歌名` 提取（兼容全角顿号 `、` 及括号信息）。
   - 内嵌封面按内容哈希去重写入应用缓存目录（避免 JSON 膨胀及重复内存解码）。
4. 增量更新：对比 `filePath + lastModifiedMs`，未变化文件直接复用缓存。

### 4.2 歌词解析与智能匹配策略
歌词查找按以下优先级执行：
1. **用户手动绑定**：`Track.customLyricPath`（优先级最高，支持在播放页/歌曲菜单随时导入或替换 `.lrc`）。
2. **音频内嵌歌词**：如果音频 Tag 内含同步/非同步歌词，作为备选来源。
3. **同目录同名精确匹配**：与音频文件同目录、同主文件名的 `.lrc`。
4. **歌词目录智能匹配**（重点针对用户真实曲库习惯，如 `Lyric/` 独立目录及酷狗命名）：
   - 支持在设置中指定一个或多个“歌词搜索文件夹”（扫描曲库根目录时自动识别名为 `Lyric` / `Lyrics` 的子文件夹）。
   - **归一化匹配算法**：剥离酷狗尾部哈希特征（如 `-<32位hex>-<数字>-<数字>`），统一小写、去除多余空格与常见标点后，匹配 `artist + title` 或 `title`（优先同时命中歌手与歌名，避免像多首 `Daylight` 发生误匹配！）。
5. **LRC 解析增强**：
   - 支持 `[mm:ss.xx]`、`[mm:ss.xxx]`、`[mm:ss]` 及一行多时间戳 `[00:12.34][01:23.45]歌词`。
   - 支持 `[offset:±ms]` 偏移标签。
   - 相同时间戳的连续行自动识别为「原文 + 翻译」双语歌词。
   - 容错处理 UTF-8 / UTF-8 BOM / 无法按 UTF-8 解码时的优雅降级。

### 4.3 自定义壁纸与高颜值视觉系统（Frosted Studio）
为确保播放器在任意壁纸下都显得高级、通透且不花眼，采用 **四层背景合成管线**：
1. **Layer 1（底图）**：自定义壁纸 / 当前歌曲封面 / 默认深邃渐变底图（切换时使用 `AnimatedSwitcher` 500ms 交叉淡入）。
2. **Layer 2（光学模糊）**：可调强度的 `ImageFilter.blur(sigmaX, sigmaY)`。
3. **Layer 3（可读性暗角遮罩 Scrim）**：上下轻微渐变的暗色透明蒙层（`scrimOpacity` 可调），保证白色/浅灰文字与高亮歌词在亮色壁纸下依然清晰。
4. **Layer 4（毛玻璃功能层）**：侧边栏、顶部搜索条、底部悬浮播放控制栏采用半透明玻璃卡片 + 1px 微弱高光描边（`Colors.white.withValues(alpha: 0.12)`）。

### 4.4 播放引擎、声音润色（DSP）与歌单队列
- `AudioPlayerService` 封装 `media_kit` 的 `Player`，对外暴露只读流（`positionStream`、`durationStream`、`playingStream`、`completedStream`、`volumeStream`、`errorStream`）。
- **Hi-Fi WASAPI 独占直通、智能自动独占与实时信号路径（参考 `folia-major`）**：通过 `AudioSignalPath` / `AudioOutputDevice` 实时观测 `audio-params`、`audio-out-params`、`current-ao` 与 `audio-device-list`，支持三态模式（`共享混音` / `智能自动独占` / `始终强制独占`）：在「智能自动独占」下，Windows Runner 通过 **Windows SMTC（独立 MTA 线程查询 `GlobalSystemMediaTransportControlsSessionManager`）+ Core Audio（`IAudioSessionManager2` + `IAudioMeterInformation`）** 双引擎周期监测其他软件的播放与音频会话，仅当本软件为当前唯一发声软件时自动切换至 WASAPI 独占直通并旁路全部滤镜与 ReplayGain；一旦检测到其他软件发声/请求音频或本软件暂停，立即退回共享模式并保留约 5.4 秒缓冲窗口确保其他软件正常发声；实时诚实裁决 `Bit-Perfect 原生逐位无损` / `WASAPI 独占（设备采样率适配）` / `经过系统共享混音器（非独占无损）` / `10 段均衡器调音处理中`。
- **10 段 ISO 倍频程参量均衡器（`AudioEffectConfig`）**：参考 `folia-major` 采用 `31Hz ~ 16kHz` 标准 10 段 1-Octave（`t=o:w=1.0`）64 位双精度浮点 `format=format=doublep,lavfi=[equalizer=...]` 与 8 套专业预设，配合 `computeDspHeadroomDb` 温和动态余量保护与 `replaygain-clip=no`，同时保持 `cache=no`、`audio-buffer=0.5`、`audio-pitch-correction=no`、`gapless-audio=yes`、`audio-stream-silence=yes`、`audio-swresample-o=filter_size=128,...` 与 `vid=no` / `audio-display=no`。
- **本地歌单与播放队列**：通过 `Playlist` / `PlaylistRepository` 原子持久化本地自定义歌单，支持手动拖拽/上下移重排、6 维度字段升降序排序与一键固化顺序；播放队列支持**顺序播放、列表循环、单曲循环、随机播放（Fisher-Yates 洗牌，支持上一首回溯）**及整歌单顺序/随机直播。
- 记住上次播放曲目、音量、播放模式、曲库目录、歌单列表、音效配置、窗口模式与壁纸配置。

### 4.5 纯净听歌舞台与动效设计（Folia × Rhine-Lab 本地美学）
- **独立全画幅纯净听歌页**：点击底栏沉浸入口进入，完整隐藏侧边栏与厚重页头，释放用户壁纸完整视觉空间；支持 **极简壁纸（Zen）/ 流光歌词（Stream）/ 黑胶心象（Card）** 三种视觉风格，鼠标静止后自动柔滑隐藏 HUD 控件。
- **克制且精致的本地美学**：融合等宽遥测读数（格式/码率/DSP 状态）、1px 精细描边与平滑律动频谱波形，**坚持纯本地播放器定位，不接入登录、联网、在线搜索或推荐流**。

## 5. 跨平台隔离策略（为 macOS / Android 铺路）
- 所有平台差异集中在 `lib/core/platform/platform_service.dart`：
  - `isDesktop` / `isMobile` 布局断点切换（宽屏 >= 900px 用侧边栏 + 主内容区 + 底栏；窄屏切换为底部导航 + 迷你播放条）。
  - 桌面端初始化 `window_manager`（设置最小窗口 `920x620`、支持设置切换无边框自绘标题栏、`F11` 全屏、窗口置顶及自定义窗口控制按钮）；Android 端直接跳过。
  - 后续 Android 阶段仅需接入 `audio_service`（通知栏媒体控制）和运行时存储权限申请，业务逻辑与 UI 组件无需重写。
