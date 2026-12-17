#!/usr/bin/env python3
"""Independent ZIP fixtures: no product writer is used to derive expectations."""
import struct, zlib, zipfile, pathlib
root = pathlib.Path(__file__).resolve().parents[1]
out = root / '.build-local/fixtures'; out.mkdir(parents=True, exist_ok=True)
def rawzip(name, data=b'unchanged\x00\xff', flags=0, extra=b''):
    crc = zlib.crc32(data)
    local = struct.pack('<I5H3I2H', 0x04034b50,20,flags,0,0,0,crc,len(data),len(data),len(name),len(extra))+name+extra+data
    cen = struct.pack('<I6H3I5H2I',0x02014b50,20,20,flags,0,0,0,crc,len(data),len(data),len(name),len(extra),0,0,0,0,0)+name+extra
    return local+cen+struct.pack('<I4H2IH',0x06054b50,0,0,1,1,len(cen),len(local),0)
for enc, text in [('gb18030','中文.txt'),('big5','繁體.txt'),('cp437','café.txt'),('utf-8','中文😀.txt')]:
    (out/(enc+'.zip')).write_bytes(rawzip(text.encode(enc)))
(out/'nul.zip').write_bytes(rawzip(b'good\x00bad.txt'))
(out/'traversal.zip').write_bytes(rawzip(b'../evil.txt'))
(out/'bad-utf8.zip').write_bytes(rawzip(b'\xff.txt',flags=0x800))
with zipfile.ZipFile(out/'unicode.zip','w',zipfile.ZIP_DEFLATED) as z:
    z.writestr('资料/你好😀.txt',b'unchanged\x00\xff'); z.writestr('empty/',b''); z.writestr('zero.txt',b'')
with zipfile.ZipFile(out/'metadata.zip','w') as z:
    z.writestr('file.txt',b'hello'); z.writestr('__MACOSX/._file.txt',b'\x00\x05\x16\x07\x00\x02\x00\x00'+b'\0'*18)
    z.writestr('__MACOSX/user.txt',b'keep me'); z.writestr('._ordinary',b'user data')
with zipfile.ZipFile(out/'symlink.zip','w') as z:
    i=zipfile.ZipInfo('link'); i.create_system=3; i.external_attr=(0o120777<<16); z.writestr(i,'/tmp')
with zipfile.ZipFile(out/'collision.zip','w') as z:
    z.writestr('A.txt','a'); z.writestr('a.txt','b')
# Independently truncate a payload while leaving the directory readable.
p=bytearray((out/'unicode.zip').read_bytes()); p[30+len('资料/你好😀.txt'.encode())] ^= 0xff
(out/'corrupt.zip').write_bytes(p)
print(out)
with zipfile.ZipFile(out/'empty.zip','w'): pass
name=b'legacy.txt'; unicode='中文😀.txt'.encode('utf-8')
extra=struct.pack('<HHBI',0x7075,5+len(unicode),1,zlib.crc32(name))+unicode
(out/'unicode-extra.zip').write_bytes(rawzip(name,extra=extra))
with zipfile.ZipFile(out/'metadata-spoof.zip','w') as z:
    z.writestr('file.txt',b'hello')
    z.writestr('__MACOSX/._file.txt',b'\x00\x05\x16\x07'+b'user-owned content!!xx')
(out/'directory-payload.zip').write_bytes(rawzip(b'directory/',b'user-owned bytes'))
def rar4_block(kind,flags,body=b''):
    header=struct.pack('<BHH',kind,flags,7+len(body))+body
    return struct.pack('<H',zlib.crc32(header)&0xffff)+header
def rar4(name,data,volume=False,next_volume=False):
    main=rar4_block(0x73,0x11 if volume else 0,b'\0'*6)
    body=struct.pack('<IIBIIBBHI',len(data),len(data),3,zlib.crc32(data),0,20,0x30,len(name),0o100644)+name
    return b'Rar!\x1a\x07\0'+main+rar4_block(0x74,0x8000,body)+data+rar4_block(0x7b,int(next_volume))
(out/'nul.rar').write_bytes(rar4(b'good\0evil.txt',b'hello'))
(out/'boundary.part1.rar').write_bytes(rar4(b'file1.txt',b'hello1',True,True))
(out/'boundary.part2.rar').write_bytes(rar4(b'file2.txt',b'hello2',True,True))
gap=out/'gap';gap.mkdir(exist_ok=True)
(gap/'boundary.part1.rar').write_bytes(rar4(b'file1.txt',b'hello1',True,True))
(gap/'boundary.part3.rar').write_bytes(rar4(b'file3.txt',b'hello3',True,False))
def vint(value):
    data=bytearray()
    while value>=128:data.append((value&127)|128);value>>=7
    data.append(value);return bytes(data)
def rar5_block(kind,body=b'',data=b''):
    flags=2 if data else 0
    header=vint(kind)+vint(flags)+(vint(len(data)) if data else b'')+body
    header=vint(len(header))+header
    return struct.pack('<I',zlib.crc32(header))+header+data
def rar5(name,data,number,next_volume):
    main=rar5_block(1,vint(1|(2 if number else 0))+(vint(number) if number else b''))
    body=vint(4)+vint(len(data))+vint(0o100644)+struct.pack('<I',zlib.crc32(data))+vint(0)+vint(1)+vint(len(name))+name
    return b'Rar!\x1a\x07\x01\x00'+main+rar5_block(2,body,data)+rar5_block(5,vint(int(next_volume)))
hgap=out/'header-gap';hgap.mkdir(exist_ok=True)
(hgap/'boundary.part1.rar').write_bytes(rar5(b'file1.txt',b'hello1',0,True))
(hgap/'boundary.part2.rar').write_bytes(rar5(b'file3.txt',b'hello3',2,False))
