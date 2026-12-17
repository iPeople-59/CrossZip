# GitHub 上传与发布指南

CrossZip 0.1.1 适用于 **Apple Silicon M 系列 Mac（arm64）**，最低为 **macOS Sonoma 14.0**。主程序和内嵌框架的部署目标均为 14.0，macOS 14 实机仍待验收。上一版本的 ZIP 已由项目使用者在 Windows 上实测解压成功。

## 上传源码

解压交付包，将 `Repository/` 内的全部内容放入新仓库根目录，包括隐藏的 `.gitignore`。下面的地址换成你在 GitHub 创建的空仓库地址。

```sh
git init -b main
git add .
git commit -m "Initial CrossZip release"
git remote add origin https://github.com/YOUR_NAME/CrossZip.git
git push -u origin main
```

## 发布 DMG

1. 在 GitHub 仓库选择 **Releases → Draft a new release**，创建标签 `v0.1.1`，复制 `CHANGELOG.md` 中的更新内容。
2. 将 `Release-Assets/` 内的文件作为 Release 附件上传。DMG 是用户下载安装的文件，第三方源码包和校验值与它一起发布。
3. 将下面这句话放到 Release 正文，仓库路径换成实际路径。发布后，用户即可原样复制给 Agent。

   > 到 GitHub：https://github.com/YOUR_NAME/CrossZip/releases/tag/v0.1.1，把 CrossZip 安装到本机。

4. 本包使用临时签名，尚未通过 Apple 公证。勾选 **Set as a pre-release**。面向公众发行正式安装包时，可使用维护者的 Developer ID 签名并提交公证。 [GitHub 发布说明](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)

## 校验附件

进入 `Release-Assets/`，执行 `shasum -a 256 -c SHA256SUMS.txt`。

安装 DMG 和使用 App、Finder 右键的步骤见 `Release-Assets/CrossZip 安装与使用.md`。
