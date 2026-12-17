# T021 全项目 Bug 审计报告

审计基线为 `v1.0.0`，提交 `6d286cf`。已完成 A–F 六个模块的只读源码审计。**修改或新增文件为 0**。本报告随最终回复交付，任务脚本使用 `codex exec -o` 时会将其归档。

| 严重级别 | 数量 |
|---|---:|
| P0 崩溃、数据丢失或严重阻断 | 1 |
| P1 功能缺陷、竞态或平台缺陷 | 7 |
| P2 边界异常、资源泄漏或体验缺陷 | 14 |
| P3 健壮性隐患 | 1 |
| **合计** | **23** |

建议优先修复 **P0-01 歌单读取失败后被覆盖**、**P1-01 旧曲播放完成事件导致跳歌**、**P1-04 Android 目录授权未被扫描使用**、**P1-05 文件删除失败被隐藏**、**P1-06 导入歌词时切歌导致绑定错曲**。复现路径均基于当前源码与相关 API 行为，Windows 和 Android 原生交互尚待实机验证。

## P0

### [P0-01] 歌单读取临时失败后，新建歌单会覆盖旧歌单

- **位置** `lib/data/storage/local_json_store.dart:9–17`，`lib/data/storage/playlist_repository_impl.dart:21–29`，`lib/presentation/providers/playlist_provider.dart:55–81,112–130`
- **根因** `read()` 把 `FileSystemException` 转成 `null`。歌单仓库将其视为空列表，Provider 随即结束加载并允许新建。下一次保存写入整个内存列表。
- **复现与影响** 在测试副本中，让已有 `playlists.json` 在启动读取时暂时不可读。恢复读取权限后，在同一进程新建歌单。写入成功后，原有歌单及其曲目顺序从磁盘索引中消失。曲库仓库也把同一读取失败转成空索引，随后添加目录可从空索引开始保存。关联位置为 `lib/data/storage/library_repository_impl.dart:69–84,107–113`。
- **修复** 区分文件不存在、I/O 失败和格式错误。已存在数据加载失败时保留原文件，阻止基于空状态执行覆盖保存，并提供重试入口。

## P1

### [P1-01] 旧曲完成事件排在手动切歌之后会跳过一首

- **位置** `lib/presentation/providers/playback_provider.dart:135–158,302–311,368–392,458–461`，`lib/services/audio/media_kit_audio_player_service.dart:240–242`
- **根因** 完成事件只传递布尔值。接收时检查 `_opened`，排队后却以执行时的 `state.queue` 决定下一首，缺少事件所属曲目的校验。
- **复现与影响** A 即将结束时，先让一个前序命令等待，再点「下一首」。若 A 的完成事件在手动命令后入队，手动命令先打开 B，随后 A 的完成事件又将 B 切到 C。
- **修复** 为每次打开媒体分配播放代次，在完成事件入队和执行时校验代次。

### [P1-02] Windows 独占切换失败后，界面仍按独占模式锁定控件

- **位置** `lib/presentation/providers/audio_effect_provider.dart:37–38,83–89,97–105,150–176`，`lib/services/audio/media_kit_audio_player_service.dart:376–395,422–432`，`lib/presentation/pages/settings_page.dart:319–398`
- **根因** `effectiveExclusiveActive` 由用户配置预先赋值，配置同时进入保存队列。引擎校验失败并尝试回退时，Provider 的错误处理仍保留预先赋值的状态。
- **复现与影响** 令原生端拒绝 `audio-exclusive=yes` 或回读不一致。切换失败后，界面仍显示独占，并禁用 EQ。若软件音量调节关闭，滑条也会锁定。失败的配置会在下次启动时重新尝试。
- **修复** 成功确认后再更新生效状态和 UI 锁定条件。切换失败时恢复上次成功配置，或明确区分用户选择与实际输出。

### [P1-03] Windows 输出端点变化后仍沿用旧采样率和音量补偿

- **位置** `lib/presentation/providers/audio_effect_provider.dart:63–70,113–158`，`lib/services/audio/media_kit_audio_player_service.dart:168–186,353–372,439–468`，`windows/runner/audio_session_monitor.cpp:20–34,37–74`
- **根因** 端点参数仅在应用音效配置时查询。设备列表变化只更新展示数据，没有使已缓存的混音采样率、独占衰减或静音状态失效。
- **复现与影响** 选「自动」，先在 48 kHz 端点播放，再切到实际使用 44.1 kHz 混音的端点，期间不改音效设置。应用仍保留 48 kHz 目标。独占且允许软件音量时，旧端点的软件静音或衰减也会继续参与计算。
- **修复** 在所选端点失效或实际输出端点变化时，重新查询并应用参数。刷新范围可限定在本应用的输出端点。

### [P1-04] Android 选中的目录已获 SAF 授权，扫描仍走裸路径

- **位置** `android/app/src/main/kotlin/com/example/ace_music_player/AndroidStorageBridge.kt:93–129,152–175`，`lib/core/platform/local_file_picker.dart:50–59`，`lib/data/scanner/music_library_scanner.dart:49–79`，`lib/data/lyrics/lyric_matcher.dart:161–183`
- **根因** 原生层保存树 URI 的读权限，却只向 Dart 返回 `/storage/...` 路径。后续 `Directory.list` 和 `File` 不使用这个 URI 授权。目录选择入口还会在缺少媒体读取权限时提前返回。
- **复现与影响** 在 Android 13–16 上仅授予音频读取权限，选择包含音频和 `.lrc` 的共享目录。若系统允许通过 URI 读取歌词，却限制应用通过裸路径访问，歌词仍无法扫描。目录本身不可直接读取时，选完目录会报错。 [Android SAF 文档](https://developer.android.com/training/data-storage/shared/documents-files) · [Android 13 媒体权限](https://developer.android.com/about/versions/13/behavior-changes-13#granular-media-permissions)
- **修复** 目录模型保留树 URI，经 Android 存储桥枚举并读取文档。直接路径继续服务已有目录和可直接访问的文件。

### [P1-05] 永久删除失败后，曲目从曲库消失且无法通过重扫恢复

- **位置** `lib/data/storage/library_repository_impl.dart:23–51`，`lib/presentation/providers/library_provider.dart:115–148,225–235`，`lib/presentation/pages/library_page.dart:100–122`
- **根因** `File.delete()` 抛错时，仓库记录 `deletionErrors`，仍把文件路径加入排除名单并移除曲目。生产调用方未读取失败明细。
- **复现与影响** 对可扫描但无删除权限、或被其他程序锁定的文件执行「永久删除」。文件仍在磁盘，曲库条目消失，重新扫描也会跳过它。用户无法从原操作界面确认哪些文件需要重试。
- **修复** 仅移除已成功删除或已不存在的文件。保留失败项，返回每项结果，并在批量操作完成时展示失败详情。

### [P1-06] 选择歌词文件期间切歌，会把歌词永久绑定到另一首歌

- **位置** `lib/presentation/pages/lyrics_page.dart:28–35,247–256`，`lib/presentation/providers/lyric_provider.dart:133–168`
- **根因** 页面等待文件选择完成才调用绑定方法。Provider 又在操作进入串行队列后读取当前曲目，两个等待点都没有保留发起操作时的曲目 ID。
- **复现与影响** A 播放到末尾时打开歌词选择器，等自动切到 B，再选 A 的 `.lrc`。绑定写入 B 并持久化，可能替换 B 原有的手动歌词。
- **修复** 打开选择器前捕获目标曲目 ID。保存前确认目标仍在曲库，按该 ID 写入或提示目标已失效。

### [P1-07] macOS 的悬浮窗入口只切换界面，原生窗口保持原尺寸

- **位置** `lib/core/platform/platform_service.dart:10–12,118–134`，`lib/presentation/providers/window_provider.dart:139–175`，`lib/presentation/shell/app_shell.dart:79–91`，`lib/presentation/pages/settings_page.dart:441–473`
- **根因** 按钮和状态切换由 `isDesktop` 控制，而原生悬浮窗通道只在 Windows 执行。macOS 的调用直接返回，Provider 已经将主界面替换成悬浮窗 Widget。
- **复现与影响** 在 macOS 构建点击「立即切换桌面悬浮窗」，或启用相关设置后用自绘标题栏最小化。普通窗口显示小窗界面，原生窗口尺寸和最小化状态没有改变。
- **修复** 用独立平台能力控制入口、设置和状态切换。缺少原生实现的平台继续执行常规最小化。

## P2

### [P2-01] 拖动进度条时切歌，松手会跳转新曲

- **位置** `lib/presentation/widgets/playback_bar.dart:65–73,378–400`，`lib/presentation/pages/pure_listening_page.dart:126–132,765–787`，`lib/presentation/widgets/precision_bar.dart:99–125`，`lib/presentation/providers/playback_provider.dart:466–475`
- **根因、复现与影响** 曲目变化只清除预览，`PrecisionBar` 仍保留旧手势值。拖动 A 的进度条时通过托盘切到 B，再松手，提交的旧位置按 B 的时长截断后应用到 B。
- **修复** 在手势开始时绑定曲目 ID，切曲取消手势。排队执行 seek 前再校验目标。

### [P2-02] 随机播放跨轮后，「上一首」会回到新轮末尾

- **位置** `lib/domain/models/playback_queue.dart:87–124`
- **根因、复现与影响** 开始下一轮时整份洗牌顺序被替换，`previous()` 只在新顺序中回绕。旧轮为 `[A,B,C]`、新轮为 `[B,C,A]` 时，从 C 播到 B 后点「上一首」，会播 A。
- **修复** 保存实际播放历史，并在曲库变更时移除失效 ID。

### [P2-03] Windows 调整音量后立即关闭，最后一次音量可能丢失

- **位置** `lib/presentation/providers/playback_provider.dart:93–97,321–342,481–487`，`lib/presentation/providers/window_provider.dart:220–231`，`windows/runner/flutter_window.cpp:217–222,255–262,309–319`
- **根因、复现与影响** 音量保存延迟 300 ms，关闭流程只等待停播，然后销毁引擎。拖动音量后在防抖到期前关闭并且停播迅速完成，重启会读回旧音量。退出流程没有显式等待防抖写入。 [Flutter 销毁生命周期](https://api.flutter.dev/flutter/widgets/State/dispose.html)
- **修复** 在显式关闭路径取消定时器并等待最新音量写入，沿用原生退出超时作为兜底。

### [P2-04] 显示器布局变化后退出悬浮窗，主窗标题栏可留在屏外

- **位置** `windows/runner/flutter_window.cpp:26–35,132–145,181–209`
- **根因、复现与影响** 保存矩形只要与任一屏幕相交就被接受。正常态还原时，`SetWindowPos` 再次使用原始坐标。例如何时副屏断开后仅剩主屏，旧矩形 `(500,-700)–(1680,40)` 仍通过检查，标题栏却在可视范围外。 [Microsoft 多显示器窗口定位](https://learn.microsoft.com/en-us/windows/win32/gdi/positioning-objects-on-multiple-display-monitors) · [SetWindowPlacement](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowplacement)
- **修复** 将恢复矩形约束到目标显示器工作区，确保标题栏可操作，并按当前 DPI 重新校验尺寸。

### [P2-05] 多实例写入竞争同一个 JSON 临时文件

- **位置** `lib/data/storage/local_json_store.dart:20–30`，`lib/data/storage/library_repository_impl.dart:56–65`，`lib/data/storage/playlist_repository_impl.dart:13,32–39`，`windows/runner/main.cpp:21–38`
- **根因、复现与影响** 写入串行化只在各自仓库实例内生效。两个 Windows 进程同时保存同一索引时共用 `.tmp`。若 B 在 A 重命名前写完，A 会发布 B 的内容，B 再重命名时可能找不到文件。
- **修复** 每次写入使用独立临时文件。若允许多实例编辑，对读改写再加跨进程锁或版本冲突检测。

### [P2-06] macOS 合法路径可能被 Windows 归一化合并

- **位置** `lib/core/utils/track_id.dart:6–22`，`lib/data/scanner/music_library_scanner.dart:46–70,81–105`
- **根因、复现与影响** 路径中任一反斜杠都会触发 Windows 分隔符转换及整体小写。macOS 上同一曲库里的 `A\B.flac` 和子目录中的 `a/b.flac` 是两个不同文件，归一化后却可得到同一个键，导致漏收一首。
- **修复** 扫描及 ID 生成按实际文件系统语义归一化。修改已有路径规则时保留歌单、歌词绑定和排除项的 ID 兼容。

### [P2-07] 未写完的封面缓存会被后续扫描当成有效文件

- **位置** `lib/data/scanner/cover_cache_manager.dart:29–33`，`lib/data/scanner/metadata_extractor.dart:28–35`，`lib/data/scanner/music_library_scanner.dart:100–109`
- **根因、复现与影响** 封面直接写到最终哈希路径，已有文件只检查存在性。若磁盘写满导致文件写入中途失败并留下截断文件，释放空间后重扫仍复用该文件，界面持续显示占位图。
- **修复** 写到独立临时文件，完成后原子替换。复用旧文件前检查大小或内容哈希。

### [P2-08] 空歌词或超范围时间戳阻断正常歌词回退

- **位置** `lib/data/lyrics/lrc_parser.dart:6,39–55,76–82`，`lib/data/lyrics/lyric_matcher.dart:41–68,88–96`
- **根因、复现与影响** 匹配器把任何非空引用的 `LyricDocument` 判为成功，即使 `lines` 为空。时间正则还接受任意长度的分钟值，后续 `int.parse` 超范围会抛错，文件加载只捕获 `FileSystemException`。保留有效的歌词目录匹配，再放置空的同名 `.lrc` 或含 `[999999999999999999999:00]` 的同名 `.lrc`，有效候选将被遮蔽。
- **修复** 单行解析应拒绝超范围时间并保留其余有效行。匹配器遇到空文档或解析失败时继续尝试下一候选。

### [P2-09] 歌词手动滚动后，暂停状态下超时可能不回到当前行

- **位置** `lib/presentation/widgets/synced_lyrics_view.dart:69–90,192–205`
- **根因、复现与影响** 3.5 秒定时器只恢复 `_following` 并注册帧尾回调。播放暂停、滚动和动画都结束后没有新帧，回调会一直等待其他渲染事件。手动滚离当前行后保持界面静止即可触发。 [Flutter 帧尾回调](https://api.flutter.dev/flutter/scheduler/SchedulerBinding/addPostFrameCallback.html)
- **修复** 让定时器显式安排一帧，或在视图仍挂载时直接执行滚动恢复。

### [P2-10] 中文输入法组合期间清除搜索，输入框与结果列表不同步

- **位置** `lib/presentation/pages/library_page.dart:539–542,802–815,827–831,862–870`
- **根因、复现与影响** 无结果区的「清除搜索」只清空 Provider。输入框在组合态拒绝同步外部值。Android 上外部触摸默认可保留输入焦点，组合态仍活跃时点该按钮，列表恢复全部曲目，输入框却保留旧文字。输入框自己的叉号走另一条清理路径。 [Flutter TextField 外部触摸行为](https://api.flutter.dev/flutter/material/TextField/onTapOutside.html)
- **修复** 两处按钮共用显式清除操作，同时清理控制器的文本、组合态和 Provider 查询。

### [P2-11] 损坏图片会被保存为壁纸并提示导入成功

- **位置** `lib/services/wallpaper/wallpaper_service.dart:26–46,50–59,90–95`，`lib/presentation/providers/wallpaper_provider.dart:125–142`，`lib/presentation/widgets/wallpaper_backdrop.dart:65–72`
- **根因、复现与影响** 导入只检查扩展名和文件存在性。图像解码失败被取色流程转换为空结果，配置已经切换到自定义图片。选一个截断的 `.png`，会收到成功提示，背景却回退到渐变。
- **修复** 提交配置前验证图片可解码。失败时保留上一个壁纸并展示错误。

### [P2-12] 反复更换壁纸会积累无法从界面清理的旧副本

- **位置** `lib/services/wallpaper/wallpaper_service.dart:36–46`，`lib/presentation/providers/wallpaper_provider.dart:125–139,155–195`
- **根因、复现与影响** 每张内容不同的图片都生成新文件，替换配置时丢弃旧文件路径。导入 A、B、C 后点击「清除壁纸」，只清理 C，A 和 B 继续占用空间。
- **修复** 新配置保存成功后，清理已无引用的旧托管文件，保留现有的目录和符号链接校验。

### [P2-13] Android 横屏或分屏唤起键盘时，主界面可能纵向溢出

- **位置** `android/app/src/main/AndroidManifest.xml:25`，`lib/presentation/shell/app_shell.dart:95–164,390–445`
- **根因、复现与影响** 键盘缩小可用高度后，布局仍保留播放器、底部导航、内边距和固定页头。主面板分到的高度小于页头所需时，其 `Column` 溢出。可用低高度的横屏或分屏窗口打开曲库搜索复现。
- **修复** 同时按可用高度或键盘 inset 选择布局。空间不足时收起底部栏，把页头与曲库内容放入同一滚动区域。

### [P2-14] 底层读取不可用的 libmpv 属性会泄漏原生字符串

- **位置** `lib/services/audio/media_kit_audio_player_service.dart:89–117,185–211`，`pubspec.lock:400`，本机 `media_kit 1.2.6` 源码 `lib/src/player/native/player/real.dart:1255–1278`
- **根因、复现与影响** `NativePlayer.getProperty()` 为属性名分配原生字符串，只在返回值非空时释放。停止或切歌期间，信号刷新读取尚不可用的 `audio-params` 或 `audio-out-params`，空返回路径留下小额 FFI 分配。反复刷新会累积。
- **修复** 采用已修复该分支的依赖，或在上游将属性名释放移至两条路径共享的清理位置。应用侧可减少对空闲播放器的属性读取。

## P3

### [P3-01] 壁纸导入的内存占用随原文件大小增长

- **位置** `lib/services/wallpaper/wallpaper_service.dart:27–46,50–59`，`lib/presentation/widgets/wallpaper_backdrop.dart:51–71`
- **根因、复现与影响** 导入把整份文件读入内存后再计算哈希和写盘，取色又会整份读取一次。选择字节体积很大的受支持图片，每次读取至少占用一个原文件大小的缓冲。显示缩略尺寸只约束后续图像显示。
- **修复** 对哈希和复制使用流式处理。导入前按文件大小和图像尺寸执行有明确提示的限制。

## 覆盖清单

| 模块 | 完成情况与未发现严重问题的关键路径 |
|---|---|
| A 音频与队列 | 已核对 Provider、引擎、EQ、音量公式、设备查询和 Windows COM。空队列、顺序末曲停止、单轮洗牌唯一性，以及 COM 对象和 `GetMixFormat` 缓冲释放路径均已检查。 |
| B Windows 窗口与托盘 | 已核对消息循环、关闭与最小化、托盘、悬浮窗、工作区和 DPI。托盘菜单销毁、图标移除、关闭超时兜底和 `WM_DPICHANGED` 推荐矩形处理均已检查。 |
| C Android | 已核对 Manifest、Activity、服务、存储桥和移动端 UI。本机 Flutter 配置的 `targetSdk` 为 36。前台服务类型及权限声明、后台启动异常捕获、媒体会话及广播注销路径已核对。媒体会话通知适用权限豁免。短暂失焦当前会暂停且不会自动续播，建议架构师明确恢复规则后再验收。 [Android 前台服务类型](https://developer.android.com/develop/background-work/services/fgs/service-types#media) · [通知权限豁免](https://developer.android.com/develop/ui/compose/notifications/notification-permission#exemptions) · [音频焦点](https://developer.android.com/media/optimize/audio-focus) |
| D 曲库与持久化 | 已核对扫描、元数据、封面、曲库和歌单写入。扫描不跟随子目录链接、同实例串行化、损坏音频元数据降级、失效歌单 ID 保留及手动排序边界均已检查。 |
| E 歌词 | 已核对解码、解析、匹配、绑定、滚动及歌词页。旧曲异步加载的代次校验、UTF‑8/BOM/GBK 回退路径、同时间戳保序合并、偏移量与点击跳转的逆向计算，以及滚动控制器释放均已检查。 |
| F 搜索、壁纸与 UI | 已核对搜索和高亮、壁纸服务与状态、全部页面、组件及应用入口。搜索不把输入作为正则，UTF‑16 高亮保留原始代理对边界；壁纸和封面有加载失败占位，图像取色释放 `Codec` 和 `Image`。 |

## 验证记录

- `git diff --check` 与 `git diff --cached --check` 均通过。`git status --porcelain=v1 --untracked-files=all` 与审计前一致，仅列出原有未跟踪的任务单和报告文件。
- `dart --suppress-analytics format --output=none lib test` 通过，检查 **108** 个 Dart 文件，**0** 个格式变化。
- `python -B -` 执行只读源码断言和六个边界模型，全部通过。覆盖旧完成事件、洗牌跨轮回溯、路径归一化碰撞、时间戳范围、窗口矩形和歌单覆盖路径。这些是内存推演。
- `dart analyze` 启动分析服务子进程时被沙箱拒绝；直接尝试分析服务也未收到诊断结果。`flutter analyze`、`flutter test` 和原生构建未运行，本次任务要求仓库全程只读。

建议架构师先为 **P0-01** 增加「文件存在、首次读取失败、随后写入恢复」的回归用例，再将 **Windows 双端点切换与副屏断开**、**Android 13–16 目录授权与分屏键盘** 纳入实机验收。