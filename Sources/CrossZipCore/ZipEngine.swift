import Foundation
import CryptoKit
import CZipBridge
import Darwin

final class ZipHandle {
    let pointer: OpaquePointer
    init(_ url: URL, flags: Int32 = ZIP_RDONLY) throws {
        var error: Int32=0
        guard let p=zip_open(url.path,flags,&error) else { throw ArchiveFailure.corrupt("ZIP open (\(error))") }
        pointer=p
    }
    deinit { zip_discard(pointer) }
}
public enum ZipEngine {
    public static func inspect(_ url: URL, encoding: FilenameEncoding? = nil, cancellation: CancellationToken = CancellationToken()) throws -> ZipPreview {
        let records=try ZipStructure.records(url,cancellation:cancellation)
        let handle=try ZipHandle(url), z=handle.pointer
        guard zip_get_num_entries(z,0)==records.count else { throw ArchiveFailure.corrupt("ZIP entry count") }
        var entries: [ArchiveEntry]=[]
        var signature=SHA256()
        let attrs=try FileManager.default.attributesOfItem(atPath:url.path)
        signature.update(data:Data("\(attrs[.size] ?? 0)|\(attrs[.modificationDate] ?? "")".utf8))
        for (i,r) in records.enumerated() {
            try cancellation.check()
            var stat=zip_stat_t(); zip_stat_init(&stat)
            guard zip_stat_index(z,UInt64(i),0,&stat)==0 else { throw ArchiveFailure.corrupt("ZIP entry") }
            var os: UInt8=0, attr: UInt32=0
            guard zip_file_get_external_attributes(z,UInt64(i),0,&os,&attr)==0 else { throw ArchiveFailure.corrupt("ZIP attributes") }
            let directory=r.rawName.last==47, mode=(attr>>16)&0xf000
            guard !directory || stat.size==0 else { throw ArchiveFailure.corrupt("ZIP directory contains data / ZIP 目录条目包含数据") }
            if os==3 && mode != 0 && mode != 0x8000 && mode != 0x4000 { throw ArchiveFailure.unsupported("symbolic link or special file / 符号链接或特殊文件") }
            if os==3 && ((mode==0x4000 && !directory) || (mode==0x8000 && directory)) { throw ArchiveFailure.corrupt("ZIP entry type") }
            let name: String, needsChoice: Bool
            if r.flags & 0x800 != 0 {
                guard let s=String(data:r.rawName,encoding:.utf8) else { throw ArchiveFailure.invalidEncoding("UTF-8 flag") }; name=s; needsChoice=false
            } else if let s=r.unicodeName { name=s; needsChoice=false }
            else if r.rawName.allSatisfy({ $0 < 128 }) { name=String(decoding:r.rawName,as:UTF8.self); needsChoice=false }
            else if let encoding {
                guard let s=encoding.decode(r.rawName) else { throw ArchiveFailure.invalidEncoding(encoding.rawValue) }; name=s; needsChoice=false
            } else { name="[choose encoding / 选择编码] " + r.rawName.map { String(format:"%02X",$0) }.joined(separator:" "); needsChoice=true }
            var entry=ArchiveEntry(id:i,name:name,directory:directory,size:stat.size,modified:Date(timeIntervalSince1970:Double(stat.mtime)))
            entry.needsEncoding=needsChoice; entry.crc=stat.crc
            entries.append(entry)
            signature.update(data:r.rawName); signature.update(data:Data("|\(stat.size)|\(stat.crc)|\(r.flags)".utf8))
        }
        let names=Set(entries.filter { !$0.needsEncoding }.map(\.name))
        for i in entries.indices where !entries[i].directory && !entries[i].needsEncoding {
            let e=entries[i], n=e.name
            let u=n as NSString
            if u.lastPathComponent.hasPrefix("._") {
                var partner=(u.deletingLastPathComponent as NSString).appendingPathComponent(String(u.lastPathComponent.dropFirst(2)))
                if partner.hasPrefix("/") { partner.removeFirst() }
                if partner.hasPrefix("__MACOSX/") { partner=String(partner.dropFirst(9)) }
                if names.contains(partner), recognizedAppleDouble(z,index:i,size:e.size) { entries[i].metadataCandidate=true }
            }
        }
        return ZipPreview(entries:entries,signature:signature.finalize().map { String(format:"%02x",$0) }.joined())
    }
    private static func recognizedAppleDouble(_ z: OpaquePointer,index: Int,size: UInt64) -> Bool {
        guard let h=try? prefix(z,index:index,count:26), h.count==26 else { return false }
        func be32(_ data: Data,_ i: Int)->UInt32 { data.subdata(in:i..<(i+4)).reduce(UInt32(0)) { ($0<<8)|UInt32($1) } }
        guard be32(h,0)==0x00051607, [UInt32(0x00010000),0x00020000].contains(be32(h,4)) else { return false }
        let count=Int(h[24])*256+Int(h[25]), headerSize=26+count*12
        guard count<=64, UInt64(headerSize)<=size, let table=try? prefix(z,index:index,count:headerSize), table.count==headerSize else { return false }
        var ranges: [Range<UInt64>]=[], ids=Set<UInt32>()
        for n in 0..<count {
            let i=26+n*12, id=be32(table,i), offset=UInt64(be32(table,i+4)), length=UInt64(be32(table,i+8))
            guard id != 1, id>=2, id<=15, ids.insert(id).inserted, offset>=UInt64(headerSize), offset<=size, length<=size-offset else { return false }
            let range=offset..<(offset+length)
            if ranges.contains(where: { $0.overlaps(range) }) { return false }; ranges.append(range)
        }
        return true
    }
    private static func prefix(_ z: OpaquePointer,index: Int,count: Int) throws -> Data {
        guard let f=zip_fopen_index(z,UInt64(index),0) else { throw ArchiveFailure.corrupt("ZIP metadata") }
        defer { zip_fclose(f) }; var bytes=[UInt8](repeating:0,count:count)
        let n=zip_fread(f,&bytes,UInt64(count)); guard n>=0 else { throw ArchiveFailure.corrupt("ZIP metadata") }
        return Data(bytes.prefix(Int(n)))
    }
    public static func inspectSources(_ urls: [URL], cancellation: CancellationToken = CancellationToken()) throws -> ZipPreview {
        var entries: [ArchiveEntry]=[]
        func append(_ u: URL, name: String) throws {
            try cancellation.check()
            let a=try FileManager.default.attributesOfItem(atPath:u.path)
            guard let type=a[.type] as? FileAttributeType, type == .typeDirectory || type == .typeRegular else { throw ArchiveFailure.unsupported("symbolic link or special file: \(u.lastPathComponent)") }
            let directory=type == .typeDirectory
            var e=ArchiveEntry(id:entries.count,name:name+(directory ? "/":""),directory:directory,size:(a[.size] as? NSNumber)?.uint64Value ?? 0,modified:a[.modificationDate] as? Date)
            e.source=u; entries.append(e)
            if directory {
                for child in try FileManager.default.contentsOfDirectory(at:u,includingPropertiesForKeys:nil).sorted(by:{$0.lastPathComponent < $1.lastPathComponent}) {
                    try append(child,name:name+"/"+child.lastPathComponent)
                }
            }
        }
        for u in urls { try append(u,name:u.lastPathComponent) }
        // Creation preserves all source files. Metadata omission is offered only for archive records.
        return ZipPreview(entries:entries,signature:"")
    }
    static func write(_ entries: [ArchiveEntry], stagedFiles: [Int:URL], to url: URL, cancellation: CancellationToken, progress: @escaping ProgressHandler) throws {
        var error: Int32=0
        guard let z=zip_open(url.path,ZIP_CREATE|ZIP_EXCL,&error) else { throw ArchiveFailure.io("ZIP create (\(error))") }
        var closed=false; defer { if !closed { zip_discard(z) } }
        guard zip_set_archive_flag(z,ZIP_AFL_CREATE_OR_KEEP_FILE_FOR_EMPTY_ARCHIVE,1)==0 else { throw ArchiveFailure.io("ZIP empty archive flag") }
        for e in entries {
            try cancellation.check()
            let index: Int64
            if e.directory { index=zip_dir_add(z,e.name,ZIP_FL_ENC_UTF_8) }
            else {
                guard let source=stagedFiles[e.id], let s=zip_source_file(z,source.path,0,-1) else { throw ArchiveFailure.io("ZIP source") }
                index=zip_file_add(z,e.name,s,ZIP_FL_ENC_UTF_8)
                if index<0 { zip_source_free(s) }
            }
            guard index>=0 else { throw ArchiveFailure.io(String(cString:zip_strerror(z))) }
            if let d=e.modified { guard zip_file_set_mtime(z,UInt64(index),time_t(d.timeIntervalSince1970),0)==0 else { throw ArchiveFailure.io("ZIP timestamp") } }
            let mode: UInt32=e.directory ? 0o40755 : 0o100644
            guard zip_file_set_external_attributes(z,UInt64(index),0,3,(mode<<16)|(e.directory ? 0x10:0))==0 else { throw ArchiveFailure.io("ZIP attributes") }
            if !e.directory { guard zip_set_file_compression(z,UInt64(index),ZIP_CM_DEFLATE,6)==0 else { throw ArchiveFailure.io("ZIP compression") } }
        }
        let context=ZipCallbacks(cancellation,progress)
        let state=Unmanaged.passRetained(context).toOpaque(); defer { Unmanaged<ZipCallbacks>.fromOpaque(state).release() }
        zip_register_cancel_callback_with_state(z,{ _,s in
            guard let s else { return 1 }; return Unmanaged<ZipCallbacks>.fromOpaque(s).takeUnretainedValue().token.isCancelled ? 1:0
        },nil,state)
        zip_register_progress_callback_with_state(z,0.005,{ _,fraction,s in
            if let s { let c=Unmanaged<ZipCallbacks>.fromOpaque(s).takeUnretainedValue(); c.progress(.init(0.55+fraction*0.25,"Compressing / 正在压缩")) }
        },nil,state)
        if zip_close(z) != 0 {
            if cancellation.isCancelled { throw ArchiveFailure.cancelled }
            throw ArchiveFailure.io(String(cString:zip_strerror(z)))
        }
        closed=true
    }
    static func copyEntry(_ z: OpaquePointer, entry: ArchiveEntry, to output: URL, cancellation: CancellationToken, chunk: (UInt64)->Void) throws -> String {
        guard let f=zip_fopen_index(z,UInt64(entry.id),0) else { throw ArchiveFailure.corrupt(entry.name) }
        defer { zip_fclose(f) }
        let fd=open(output.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600)
        guard fd>=0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }; defer { close(fd) }
        var bytes=[UInt8](repeating:0,count:256*1024), total: UInt64=0, hash=SHA256()
        while true {
            try cancellation.check(); let n=zip_fread(f,&bytes,UInt64(bytes.count))
            guard n>=0 else { throw ArchiveFailure.corrupt(entry.name) }; if n==0 { break }
            let data=Data(bytes.prefix(Int(n))); try writeAll(fd,data); hash.update(data:data); total+=UInt64(n); chunk(UInt64(n))
        }
        guard total==entry.size else { throw ArchiveFailure.corrupt(entry.name) }
        return hash.finalize().map { String(format:"%02x",$0) }.joined()
    }
    static func validate(_ url: URL, entries: [ArchiveEntry], hashes: [Int:String], cancellation: CancellationToken, progress: ProgressHandler) throws {
        let preview=try inspect(url,cancellation:cancellation)
        guard preview.entries.count==entries.count else { throw ArchiveFailure.corrupt("output entry count") }
        let handle=try ZipHandle(url)
        for (i,e) in entries.enumerated() {
            try cancellation.check()
            let actual=preview.entries[i]
            guard Data(actual.name.utf8)==Data(e.name.utf8), actual.directory==e.directory else { throw ArchiveFailure.corrupt("output names") }
            if !e.directory {
                guard let f=zip_fopen_index(handle.pointer,UInt64(i),0) else { throw ArchiveFailure.corrupt(e.name) }; defer { zip_fclose(f) }
                var b=[UInt8](repeating:0,count:256*1024), hash=SHA256()
                while true {
                    try cancellation.check(); let n=zip_fread(f,&b,UInt64(b.count)); guard n>=0 else { throw ArchiveFailure.corrupt(e.name) }
                    if n==0 { break }; hash.update(data:Data(b.prefix(Int(n))))
                }
                guard hash.finalize().map({String(format:"%02x",$0)}).joined()==hashes[e.id] else { throw ArchiveFailure.corrupt(e.name) }
            }
            progress(.init(0.8+0.19*Double(i+1)/Double(max(1,entries.count)),"Verifying / 正在校验："+e.name))
        }
    }
}
private final class ZipCallbacks {
    let token: CancellationToken, progress: ProgressHandler
    init(_ token: CancellationToken,_ progress: @escaping ProgressHandler) { self.token=token; self.progress=progress }
}
func writeAll(_ fd: Int32, _ data: Data) throws {
    try data.withUnsafeBytes { p in
        var offset=0
        while offset < p.count {
            let n=Darwin.write(fd,p.baseAddress!.advanced(by:offset),p.count-offset)
            if n<0 && errno==EINTR { continue }
            guard n>0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }; offset+=n
        }
    }
}
