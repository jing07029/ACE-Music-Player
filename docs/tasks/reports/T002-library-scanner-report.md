已完成 T002：增量扫描、索引持久化、封面去重及曲库界面已接通。

修改/新增文件：

- `lib/core/utils/`：`track_id.dart`、`filename_parser.dart`、`duration_formatter.dart`
- `lib/domain/models/`：`track.dart`、`library_index.dart`、`library_scan_progress.dart`
- `lib/domain/repositories/library_repository.dart`
- `lib/data/scanner/`：`cover_cache_manager.dart`、`metadata_extractor.dart`、`music_library_scanner.dart`
- `lib/data/storage/`：`local_json_store.dart`、`library_repository_impl.dart`
- `lib/presentation/`：`providers/library_provider.dart`、`pages/library_page.dart`、`shell/app_shell.dart`
- `test/unit/`：`filename_parser_test.dart`、`track_model_test.dart`、`library_scanner_test.dart`
- `test/widget/app_smoke_test.dart`
- `pubspec.yaml`、`pubspec.lock`：显式添加 `crypto`

验证结果：

- `flutter analyze`：0 issues
- `flutter test`：20 项全部通过
- `flutter build windows --debug`：成功
- `dart format --output=none --set-exit-if-changed lib test`：通过
- `git diff --check`：通过

注意：不可访问的目录会报错并保留旧索引。建议架构师使用真实曲库人工验收扫描速度和封面效果。未修改 `AGENTS.md`、`docs/` 或 `scripts/`。