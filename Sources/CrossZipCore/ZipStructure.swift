import Foundation
import CZipBridge

struct ZipRecord {
    let rawName: Data
    let unicodeName: String?
    let flags: UInt16
}
extension Data {
    func u16(_ i: Int) -> UInt16 { UInt16(self[i]) | UInt16(self[i+1]) << 8 }
    func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i+2)) << 16 }
    func u64(_ i: Int) -> UInt64 { UInt64(u32(i)) | UInt64(u32(i+4)) << 32 }
}
/// Read names by their recorded lengths: a C string would silently truncate an embedded NUL.
enum ZipStructure {
    static func records(_ url: URL, cancellation: CancellationToken) throws -> [ZipRecord] {
        let f = try FileHandle(forReadingFrom: url); defer { try? f.close() }
        let size = try f.seekToEnd()
        func read(_ offset: UInt64, _ length: Int) throws -> Data {
            guard length >= 0, offset <= size, UInt64(length) <= size - offset else { throw ArchiveFailure.corrupt("ZIP bounds") }
            try f.seek(toOffset: offset)
            let data = try f.read(upToCount: length) ?? Data()
            guard data.count == length else { throw ArchiveFailure.corrupt("ZIP truncated") }; return data
        }
        guard size >= 22 else { throw ArchiveFailure.corrupt("ZIP header") }
        let tailLength = Int(min(size, 65557)); let tail = try read(size-UInt64(tailLength),tailLength)
        var end: Int?
        for i in stride(from: tail.count-22, through: 0, by: -1) {
            if tail.u32(i) == 0x06054b50 && i+22+Int(tail.u16(i+20)) == tail.count { end=i; break }
        }
        guard let e=end, tail.u16(e+4)==0, tail.u16(e+6)==0, tail.u16(e+8)==tail.u16(e+10) else { throw ArchiveFailure.unsupported("split or invalid ZIP") }
        var count=UInt64(tail.u16(e+10)), offset=UInt64(tail.u32(e+16)), centralSize=UInt64(tail.u32(e+12))
        if count == 65535 || offset == 0xffffffff || centralSize == 0xffffffff {
            let endOffset=size-UInt64(tailLength)+UInt64(e)
            guard endOffset >= 20 else { throw ArchiveFailure.corrupt("ZIP64 locator") }
            let locator=try read(endOffset-20,20)
            guard locator.u32(0)==0x07064b50, locator.u32(4)==0, locator.u32(16)==1 else { throw ArchiveFailure.unsupported("split ZIP64") }
            let z=try read(locator.u64(8),56)
            guard z.u32(0)==0x06064b50, z.u32(16)==0, z.u32(20)==0, z.u64(24)==z.u64(32) else { throw ArchiveFailure.corrupt("ZIP64 directory") }
            count=z.u64(32); offset=z.u64(48); centralSize=z.u64(40)
        }
        guard count <= 1_000_000, offset <= size, centralSize <= size-offset else { throw ArchiveFailure.unsupported("ZIP directory size") }
        let centralEnd=offset+centralSize
        var records: [ZipRecord]=[]
        for _ in 0..<count {
            try cancellation.check()
            let h=try read(offset,46)
            guard h.u32(0)==0x02014b50, h.u16(34)==0 else { throw ArchiveFailure.corrupt("ZIP central header") }
            let flags=h.u16(8), method=h.u16(10)
            guard flags & 1 == 0 else { throw ArchiveFailure.unsupported("encrypted ZIP / 加密 ZIP") }
            guard method == 0 || method == 8 else { throw ArchiveFailure.unsupported("ZIP compression method \(method)") }
            let nameLength=Int(h.u16(28)), extraLength=Int(h.u16(30)), commentLength=Int(h.u16(32))
            let raw=try read(offset+46,nameLength), extra=try read(offset+46+UInt64(nameLength),extraLength)
            guard !raw.isEmpty, !raw.contains(0) else { throw ArchiveFailure.unsafePath("ZIP name contains NUL or is empty") }
            var unicode: String?, localOffset=UInt64(h.u32(42)), x=0
            while x+4 <= extra.count {
                let tag=extra.u16(x), len=Int(extra.u16(x+2)); x+=4
                guard len <= extra.count-x else { throw ArchiveFailure.corrupt("ZIP extra field") }
                if tag==0x7075, len>=5, extra[x]==1 {
                    let crc=raw.withUnsafeBytes { cz_crc32($0.baseAddress,UInt32(raw.count)) }
                    if extra.u32(x+1)==crc { unicode=String(data:extra.subdata(in:(x+5)..<(x+len)),encoding:.utf8) }
                }
                if tag==1 && localOffset==0xffffffff {
                    let skip=(h.u32(24)==0xffffffff ? 8:0)+(h.u32(20)==0xffffffff ? 8:0)
                    guard len >= skip+8 else { throw ArchiveFailure.corrupt("ZIP64 offset") }
                    localOffset=extra.u64(x+skip)
                }
                x+=len
            }
            let local=try read(localOffset,30)
            guard local.u32(0)==0x04034b50, local.u16(8)==method,
                  local.u16(6)&0x801 == flags&0x801, Int(local.u16(26))==nameLength,
                  try read(localOffset+30,nameLength)==raw else { throw ArchiveFailure.corrupt("ZIP local/central names or flags disagree") }
            let length=UInt64(46+nameLength+extraLength+commentLength)
            guard offset <= centralEnd, length <= centralEnd-offset else { throw ArchiveFailure.corrupt("ZIP central bounds") }
            records.append(.init(rawName:raw,unicodeName:unicode,flags:flags)); offset+=length
        }
        return records
    }
}
