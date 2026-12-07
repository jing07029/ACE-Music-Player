已完成 T005：多编码解码、增强 LRC 解析、多级匹配、歌词仓库及目录持久化。同名不同歌手隔离测试通过。

新增文件：

- `lib/domain/models/{lyric_line,lyric_document}.dart`
- `lib/domain/repositories/lyric_repository.dart`
- `lib/core/utils/lyric_normalizer.dart`
- `lib/data/lyrics/{lrc_decoder,lrc_parser,lyric_matcher,lyric_repository_impl}.dart`
- `test/unit/{lrc_parser_test,lyric_matcher_test}.dart`

修改文件：

- `lib/domain/repositories/settings_repository.dart`
- `lib/data/storage/settings_repository_impl.dart`
- `test/support/playback_fakes.dart`
- `pubspec.yaml`、`pubspec.lock`

验证结果：

- `flutter pub get`：成功。
- `flutter analyze`：0 issues。
- `flutter test`：63 项全部通过。
- `flutter build windows --debug`：成功。
- `git diff --check`：通过；Domain 层无 Flutter／`media_kit` 导入。

无阻塞问题或需架构师确认事项。未修改 UI、规范文档及已有未跟踪报告。