# Third-party components / 第三方组件

CrossZip 自有代码采用 MIT；下面的第三方代码保留其独立许可证，不能统一改标为 MIT。

| Component | Pinned revision | License |
|---|---|---|
| XADMaster | `7cb9ee0abbb163f261e4cb74501e15067032319c` | LGPL-2.1-or-later，保留各源文件内通知 |
| UniversalDetector | `4eb832d999628edcd3d134e46bd35357c8c99a85` | LGPL 路径，部分检测器源文件提供 MPL/GPL/LGPL 多重授权 |
| libzip 1.11.4 | `6f8a0cdd24a0dc6cce9dac4a7679da784ab124ea` | BSD-3-Clause |
| rarfile test fixtures (tests only) | `d2f7df6fc843dae356fd6b0a85971dc36fd6e757` | ISC，保留测试来源声明 |

- XADMaster 使用独立动态 framework；本地构建采用 ad-hoc 签名，不启用阻止替换 LGPL 库的库验证。
- app 的 `Contents/Resources/Licenses/` 中包含许可证全文。测试交付目录的 `ThirdParty-Sources.tar.gz` 包含三项依赖的完整对应源码和原有通知。
- 依赖来源：https://github.com/MacPaw/XADMaster ，https://github.com/MacPaw/universal-detector ，https://github.com/nih-at/libzip 。通过项目 Scripts/bootstrap.sh 重建。
- XADMaster 内包含的 libxad、PPMd、LZMA、Crypto、WavPack 等源代码保留原始授权文本；源码一并交付，不删除其通知。
- 系统 Foundation、AppKit、SwiftUI、Carbon、CoreServices、zlib 和 bzip2 由 macOS 提供，未随包重新分发。
- 产品不链接官方 UnRAR、不调用用户机器上的 unrar/7z/Homebrew。CMake 是构建工具，不随 app 分发。

本地包是供项目所有者验证的测试构建。公开发布前应随最终依赖清单再次核对逐文件通知和已知安全问题，并附可重复构建的源码版本；本说明不宣称覆盖任何未来依赖版本。
