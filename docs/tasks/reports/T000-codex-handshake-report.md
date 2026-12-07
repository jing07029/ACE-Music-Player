已完成 T000，仅新增：

- [.gitignore](/D:/Code/ACE-Music-Player/.gitignore)：覆盖 Flutter、Dart、三端构建缓存及 IDE 临时文件。
- [README.md](/D:/Code/ACE-Music-Player/README.md)：包含项目介绍、核心特性、文档导航及 Windows 开发说明。

验证结果：
- PowerShell UTF-8 解码与文档链接检查通过。
- `git check-ignore --no-index`：忽略规则及文档保留检查通过。
- `git diff --check --no-index`：无空白错误；仅有 Git 换行转换提示。
- 按任务单要求，未运行 Flutter 命令。

无遗留问题；未修改已有文件。