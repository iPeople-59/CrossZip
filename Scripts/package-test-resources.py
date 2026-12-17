#!/usr/bin/env python3
"""Assemble public test samples and corresponding third-party sources locally."""
from pathlib import Path
import shutil, tarfile, json, hashlib
root=Path(__file__).resolve().parents[1]
dist=root/'Dist';samples=dist/'Samples'
for name in ['ZIP-encoding','RAR','Original/资料/空目录']:(samples/name).mkdir(parents=True,exist_ok=True)
for name in ['unicode.zip','utf-8.zip','gb18030.zip','big5.zip','cp437.zip','metadata.zip']:
    shutil.copyfile(root/'.build-local/fixtures'/name,samples/'ZIP-encoding'/name)
rarroot=root/'.build-local/rarfile-tests/test/files'
for name in ['rar3-solid.rar','rar5-crc.rar','rar5-psw.rar','rar5-hpsw.rar','rar3-vols.part1.rar','rar3-vols.part2.rar','rar3-vols.part3.rar','rar5-vols.part1.rar','rar5-vols.part2.rar','rar5-vols.part3.rar']:
    shutil.copyfile(rarroot/name,samples/'RAR'/name)
shutil.copyfile(root/'.build-local/rarfile-tests/LICENSE',samples/'RAR'/'TEST_FIXTURES_LICENSE.txt')
originals={'资料/你好😀.txt':'CrossZip 文件内容保持不变。\n'.encode(),'资料/日本語.txt':'日本語のファイル名\n'.encode(),'empty.bin':b'','binary.bin':bytes(range(256))}
manifest={}
for name,data in originals.items():
    p=samples/'Original'/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
    manifest[name]={'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest()}
(samples/'Original-SHA256.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
(samples/'README.md').write_text('''# 本地测试样本

- Original：用于拖入应用创建 ZIP，含中文、日文、emoji、空文件、二进制和空目录。Original-SHA256.json 为原始文件校验值。
- ZIP-encoding：转换 unicode.zip 应直接显示名称；其余未声明编码的 ZIP 请选择文件名对应的 UTF-8、GB18030、Big5 或 CP437。metadata.zip 用于检查仅已识别的附属记录可被省略。
- RAR：rar3-solid 为 RAR4 实心包；rar5-crc 为普通 RAR5；rar5-psw 与 rar5-hpsw 密码都是 `password`（公开测试密码）。两个 vols 系列请从 part1 开始，全部三卷放在一起。
- Windows 互通请记录系统与解压软件版本，并对照原文件 SHA-256。实际 Windows 结果未由此包预先代测。

RAR 样本来自 https://github.com/markokr/rarfile ，固定提交 d2f7df6fc843dae356fd6b0a85971dc36fd6e757，许可证随样本保留。不要把个人数据或真实密码写入测试反馈。
''')
versions={'XADMaster':'7cb9ee0abbb163f261e4cb74501e15067032319c','UniversalDetector':'4eb832d999628edcd3d134e46bd35357c8c99a85','libzip':'6f8a0cdd24a0dc6cce9dac4a7679da784ab124ea'}
for name,revision in versions.items():(root/'Vendor'/name/'.crosszip-revision').write_text(revision+'\n')
def keep(info):
    parts=Path(info.name).parts
    if any(p=='.git' or p=='.DS_Store' or p.startswith('._') for p in parts):return None
    return info
with tarfile.open(dist/'ThirdParty-Sources.tar.gz','w:gz') as archive:
    for name in versions:archive.add(root/'Vendor'/name,arcname='Vendor/'+name,filter=keep)
shutil.copyfile(root/'docs/ENGINE_STATUS.md',dist/'引擎与测试状态.md')
print('Prepared Samples and ThirdParty-Sources.tar.gz')
