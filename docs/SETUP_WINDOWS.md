# Windows 开发环境搭建指南（Flutter + Visual Studio C++）

本指南帮助你在 Windows 机器上快速配齐 **ACE Music Player** 的本地编译环境（完成后即可运行 `T001` 及后续所有 Windows 端开发与打包）。

## 第 1 步：安装 Flutter SDK
推荐用以下两种方式任选其一：

### 方式 A（最省心：VS Code / 手动解压）
1. 前往 Flutter 官网下载最新稳定版 Windows SDK 压缩包（`flutter_windows_*-stable.zip`）：
   - 官方地址：https://docs.flutter.dev/get-started/install/windows/desktop
   - 若下载较慢，可使用国内镜像（需配置环境变量 `PUB_HOSTED_URL=https://pub.flutter-io.cn` 与 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`）。
2. 解压到不含空格和中文的目录，例如：`D:\Tools\flutter`。
3. 将 `D:\Tools\flutter\bin` 添加到 Windows **用户环境变量 `PATH`** 中。

### 方式 B（命令行 `winget` 一键安装）
在新的 PowerShell 窗口中运行：
```powershell
winget install --id=Google.Flutter -e
```

> 安装完成后，**重新打开终端**，执行 `flutter --version` 确认能正常输出版本号。

## 第 2 步：确认 Visual Studio 的 C++ 桌面开发组件
Flutter 编译 Windows 桌面应用需要 MSVC 编译器与 CMake（我们检测到你本机已有 Visual Studio 目录）。
1. 打开 **Visual Studio Installer**。
2. 点击你已安装版本的 **修改（Modify）**（若未安装 IDE，可安装免费的 **Visual Studio Build Tools**）。
3. 勾选工作负载：**使用 C++ 的桌面开发（Desktop development with C++）**，保持右侧默认勾选的：
   - MSVC C++ 生成工具
   - Windows 10/11 SDK
   - 用于 Windows 的 C++ CMake 工具
4. 点击右下角 **修改/安装** 等待完成。

## 第 3 步：验证环境就绪
在新的 PowerShell 窗口中执行：
```powershell
flutter doctor -v
```
只要以下几项打绿勾 `[✓]`，就可以立刻开始 Windows 端开发（**Android toolchain** 和 **Chrome** 现阶段可以先不管，等我们进入三端扩展阶段再装）：
- `[✓] Flutter`
- `[✓] Windows Version`
- `[✓] Visual Studio - develop Windows apps`

## 第 4 步（可选）：把 `codex` 加入系统 PATH
目前项目脚本 `scripts/run-codex-task.ps1` 已经会自动找到 VS Code 插件内置的 `codex.exe`，不需要额外配置。
如果你希望以后在任意终端里都能直接输入 `codex` 命令，可以把下面这个目录加进用户环境变量 `PATH`：
```text
C:\Users\Sun Jing\.vscode\extensions\openai.chatgpt-26.1201.41126-win32-x64\bin\windows-x86_64
```
