已完成 T001，三端工程骨架、暗色毛玻璃主界面及响应式导航已就绪。

新增文件：

- 工程配置：`.metadata`、`analysis_options.yaml`、`pubspec.yaml`、`pubspec.lock`
- 平台工程：`android/`、`macos/`、`windows/`
- 应用代码：`lib/main.dart`、`lib/app.dart`、平台服务、格式常量、主界面与毛玻璃组件
- 分层目录 `.gitkeep`、`test/widget/app_smoke_test.dart`

验证结果：

- `flutter analyze`：0 issues
- `flutter test`：3 项全部通过
- `flutter build windows --debug`：成功
- 格式检查通过；Windows 程序启动并成功加载主界面

注意事项：

- 最小窗口按 T001 使用 `920×620`；建议架构师统一架构文档中的 `980×660`。
- 缺少 Android SDK，且当前为 Windows 环境，未验证 Android/macOS 构建。
- `media_kit` 构建存在一条上游 CMake 开发警告，不影响成功编译。
- 原有规范、README、文档及脚本均未改动。