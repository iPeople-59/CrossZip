# Engine qualification — local 0.1.0

实际环境：Apple Silicon，macOS 27 SDK，Swift 6.4（Swift 5 语言模式），最低部署版本 macOS 14。macOS 14 实机尚未验收。发布目标仅为 Apple Silicon。

## RAR

XADMaster commit `7cb9ee0abbb163f261e4cb74501e15067032319c`；UniversalDetector commit `4eb832d999628edcd3d134e46bd35357c8c99a85`。使用 rarfile 公开测试样本，源码版本见 THIRD_PARTY。

以下初步原生解析、完整读取及包内校验均通过：

- RAR4（RAR3 格式签名）：普通、实心、加密文件、加密文件头。
- RAR5：普通 CRC、BLAKE2 样本、实心、加密文件、加密文件头。
- RAR4 新式分卷、旧式 `.rar/.r00/.r01`、RAR5 三分卷。
- 生产适配器通过集成测试：错误密码、缺卷、非首卷输入、符号链接和硬链接拒绝。

固定明文 SHA-256：

| 文件 | 字节数 | SHA-256 |
|---|---:|---|
| stest1.txt / stest2.txt | 2048 | `2eaebb4c18cdef7f20089f8a2fa3475bc59c2a193f66e2f1513609a4bef13e22` |
| vols/bigfile.txt | 205000 | `57613b4a0d18b31472c9abe90780dcaf834f4edf48e79008f027a99710cf3632` |
| 空文件 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |

前两项另以独立 Python RAR5 Store 原始块读取核对，未调用 XADMaster；记录位于 `.build-local/independent-hashes.json`。相同明文用于压缩、实心和加密样本的集成测试期望值。

此结果仅说明列出的样本通过，不保证所有历史/未来 RAR 变体。损坏修复不支持。引擎不能支持的变体应失败，不宣称恢复成功。

## ZIP

libzip 1.11.4（BSD），仅 Store/Deflate，未构建加密及额外压缩算法。源文件先流式快照，或将源 ZIP 条目流式解包至临时文件，生成新 ZIP 后重新读取并核对 SHA-256。

独立 Python zipfile 验证输出名称、文件内容、空目录、零字节文件，以及本地头与中央目录的 UTF-8 标记；覆盖 UTF-8、GB18030、Big5、CP437 及 Unicode Path extra field。原 ZIP 保留。加密 ZIP、特殊文件和危险名称明确拒绝。

项目使用者确认上一版本生成的 ZIP 已在 Windows 上实测解压无问题。Windows 构建号、使用的解压工具和样本未提供。0.1.1 的 Finder 快捷操作复用同一套 ZIP 引擎和输出逻辑。

## 最终本地验证记录

- 31 项 XCTest 自动测试通过；另有 Hans/Hant/English 界面文案 smoke 检查通过。
- 包含补充回归：RAR 末卷缺失（文件边界）、中间卷缺失、RAR5 头部卷号不连续、RAR 名称 NUL、ZIP 非空目录条目、空 ZIP、伪造 AppleDouble 魔数。
- 外置 exFAT 上实际验证 ZIP 保存、RAR 解压和保存阶段取消清理；支持卷仍使用原子提交。exFAT fallback 不保证强制终止或断电时的原子性。
- 独立安装包曾启动并显示 Unicode ZIP 预览。之后 Mac 锁定，用户选择稍后自行验收最终三语言界面与 Finder 冷启动；这些项目未标记为已通过。
