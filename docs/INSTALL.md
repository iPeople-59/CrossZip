# CrossZip 安装与使用

CrossZip 适用于 **Apple Silicon M 系列 Mac（arm64）**，最低支持 **macOS Sonoma 14.0**。在苹果菜单 →「关于本机」可查看芯片和系统版本。应用和 Finder 菜单提供简体中文和英文，跟随系统设置。

## 交给 Agent 安装

复制下面这一句，把括号中的内容换成你打开的 CrossZip GitHub Release 页面地址，然后发给能够操作你这台 Mac 的 Agent。

> 到 GitHub：〈CrossZip 的 GitHub Release 链接〉，把 CrossZip 安装到本机。

如果 Agent 只能在云端工作或无法操作本机，请按下面的步骤安装。首次启动遇到 macOS 安全提示时，由你确认是否继续。

## 手动安装

1. 在项目的 GitHub Releases 页面打开 `v0.1.1`，从 **Assets** 下载 `CrossZip-0.1.1-arm64.dmg`。如果手头已有这个 DMG，直接打开它。
2. 双击 DMG。将 **CrossZip.app** 拖到同一窗口里的「应用程序」文件夹快捷方式，然后推出磁盘映像。升级时先退出旧版，再将新版拖入「应用程序」并确认替换。 [Apple 安装指南](https://support.apple.com/en-jo/guide/mac-help/-mh35835/mac)
3. 从「应用程序」打开 CrossZip 一次，让 macOS 注册 Finder 服务。
4. 这个预发行包已做临时签名，尚未公证。如果系统提示无法验证开发者，请先核对下载来源和 Release 提供的 SHA-256。确认可信后，在尝试打开应用之后进入「系统设置 → 隐私与安全性」，为 CrossZip 选择「仍要打开」。 [Apple 的首次启动说明](https://support.apple.com/en-us/102445)

可选校验。在「下载」文件夹打开终端，执行 `shasum -a 256 CrossZip-0.1.1-arm64.dmg`，将结果与 Release 的 `SHA256SUMS.txt` 核对。

## 在 App 里使用

打开 CrossZip，选择下列操作，再拖入或选择文件。可更改输出位置，确认后点「开始处理」。

| 操作 | 用法 |
| --- | --- |
| 创建兼容 ZIP | 可多选文件和文件夹，生成一个在 Windows 上分享的 ZIP。 |
| 转换 ZIP | 选一个已有 ZIP，生成兼容副本。如果文件名编码不明确，选择编码并核对预览后再开始。 |
| 解压 RAR | 选一个 RAR。有密码就输入密码。分卷包应放在同一目录，并选择第一卷。 |

完成后可点「在 Finder 中显示」。ZIP 兼容处理针对文件名和文件夹名，文件内容保持原样。

## 用 Finder 右键快捷操作

选中文件或文件夹，右键 → **服务**，再选择对应操作。显示的项目取决于选中的文件类型。

| 英文菜单 | 简体中文菜单 | 输入 |
| --- | --- | --- |
| Compress for Win | 压缩为 Windows 兼容 ZIP | 一个或多个文件或文件夹 |
| Convert Zip for Win | 转换为 Windows 兼容 ZIP | 一个 ZIP |
| Extract RAR | 解压 RAR | 一个 RAR 或分卷包首卷 |

快捷操作使用默认输出位置，通常是源文件旁边。转换保留原 ZIP。遇到需要密码的 RAR，或文件名编码不明确的 ZIP，在 CrossZip 窗口补充密码或确认编码，再点「开始处理」。

如果右键里看不到入口，请先从「应用程序」打开新版 CrossZip，再前往「系统设置 → 键盘 → 键盘快捷键 → 服务」启用对应项目。
