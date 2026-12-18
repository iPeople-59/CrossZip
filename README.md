# CrossZip

原生 macOS RAR 解压与 Windows 兼容 ZIP 工具。Finder 右键的「服务」提供 Compress for Win、Convert Zip for Win 和 Extract RAR。界面提供简体中文和英文，跟随系统。

**系统要求：Apple Silicon M 系列 Mac（arm64），macOS Sonoma 14.0 或更新版本。**

## 安装与使用

[直接下载 CrossZip 0.1.1 DMG](https://github.com/iPeople-59/CrossZip/releases/download/v0.1.1/CrossZip-0.1.1-arm64.dmg)，打开后将 CrossZip 拖入「应用程序」。完整步骤见 [安装与使用指南](docs/INSTALL.md)，包含 App 和 Finder 两种用法。

想交给 Agent 安装？复制下面一句，发给能操作本机的 Agent。

> 到 GitHub：https://github.com/iPeople-59/CrossZip/releases/tag/v0.1.1 ，把 CrossZip 安装到本机。

上一版本的 ZIP 已由项目使用者在 Windows 上实测解压成功。测试环境和版本记录见 [引擎与测试状态](docs/ENGINE_STATUS.md)。

## 从源码构建

在 Apple Silicon Mac 的原生终端运行。构建需要完整 Xcode 及其命令行工具、Git 和系统 Python 3。Xcode 自身的运行要求请参阅 [Apple 的 Xcode 系统要求](https://developer.apple.com/xcode/system-requirements)。首次 bootstrap 需要联网下载固定版本依赖；产品运行完全离线。

```sh
bash Scripts/bootstrap.sh
bash Scripts/test.sh
bash Scripts/build-local.sh
```

SwiftPM 项目可通过 Xcode 打开 `Package.swift`。安装包在 `Dist/`；依赖及构建日志在 `.build-local/logs/`。构建脚本在 APFS 临时目录完成 app 签名，以兼容源码位于 exFAT 外置磁盘的情况。

当前安装包为临时签名测试构建。macOS 14.0 是编译部署目标，真机覆盖范围见引擎测试记录。

MIT 仅覆盖 CrossZip 自有源码。[第三方通知](docs/THIRD_PARTY.md) 与依赖各自许可证一并保留。
