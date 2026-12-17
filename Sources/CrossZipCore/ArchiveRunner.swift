import Foundation
import CryptoKit
import Darwin

public enum ArchiveRunner {
    public static func run(_ request: ArchiveRequest, cancellation: CancellationToken = CancellationToken(), progress: @escaping ProgressHandler = { _ in }) throws -> URL {
        try cancellation.check()
        guard !request.inputs.isEmpty else { throw ArchiveFailure.io("No input / 未选择输入") }
        let fm=FileManager.default
        let destination=request.destination.standardizedFileURL
        guard !fm.fileExists(atPath:destination.path), (try? fm.attributesOfItem(atPath:destination.path)) == nil else { throw ArchiveFailure.outputExists }
        let parent=destination.deletingLastPathComponent().resolvingSymlinksInPath()
        guard (try fm.attributesOfItem(atPath:parent.path)[.type] as? FileAttributeType) == .typeDirectory else { throw ArchiveFailure.io("Output folder / 输出目录") }
        if request.operation == .createZIP {
            for u in request.inputs {
                let src=u.resolvingSymlinksInPath().standardizedFileURL.path
                let dst=parent.appendingPathComponent(destination.lastPathComponent).path
                if dst==src || dst.hasPrefix(src+"/") { throw ArchiveFailure.unsafePath("Output inside input / 输出位于输入目录中") }
            }
        } else {
            guard request.inputs.count==1 else { throw ArchiveFailure.unsupported("Choose one archive / 每次选择一个压缩包") }
            guard (try fm.attributesOfItem(atPath:request.inputs[0].path)[.type] as? FileAttributeType) == .typeRegular else { throw ArchiveFailure.unsupported("Archive must be a regular file / 输入必须为普通文件") }
        }
        let stage=parent.appendingPathComponent(".crosszip-"+UUID().uuidString,isDirectory:true)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:stage) }
        let result=stage.appendingPathComponent("result",isDirectory:request.operation == .extractRAR)
        if request.operation == .extractRAR {
            try RarEngine.extract(request.inputs[0],to:result,password:request.password,cancellation:cancellation,progress:progress)
        } else {
            let entries: [ArchiveEntry]
            var archive: ZipHandle?
            if request.operation == .convertZIP {
                let preview=try ZipEngine.inspect(request.inputs[0],encoding:request.encoding,cancellation:cancellation)
                if let expected=request.previewSignature, expected != preview.signature { throw ArchiveFailure.sourceChanged }
                guard !preview.needsEncoding else { throw ArchiveFailure.encodingRequired }
                let allowed=Set(preview.metadataCandidates.map(\.id))
                guard request.omittedIDs.isSubset(of:allowed) else { throw ArchiveFailure.sourceChanged }
                entries=preview.entries.filter { !request.omittedIDs.contains($0.id) }
                archive=try ZipHandle(request.inputs[0])
            } else { entries=try ZipEngine.inspectSources(request.inputs,cancellation:cancellation).entries }
            try PathPolicy.validate(entries.map { EntryPath($0.name,directory:$0.directory) },windows:true)
            var staged: [Int:URL]=[:], hashes: [Int:String]=[:], completed: UInt64=0
            let total=entries.reduce(0.0) { $0 + ($1.directory ? 0:Double($1.size)) }
            for e in entries {
                try cancellation.check()
                if e.directory { continue }
                let file=stage.appendingPathComponent("payload-\(e.id)")
                let update: (UInt64)->Void = { count in
                    completed+=count
                    progress(.init(0.05+0.5*Double(completed)/max(1,total),e.name))
                }
                if let archive { hashes[e.id]=try ZipEngine.copyEntry(archive.pointer,entry:e,to:file,cancellation:cancellation,chunk:update) }
                else {
                    guard let source=e.source else { throw ArchiveFailure.io("Missing source") }
                    hashes[e.id]=try snapshot(source,to:file,cancellation:cancellation,chunk:update)
                }
                staged[e.id]=file
            }
            try cancellation.check()
            try ZipEngine.write(entries,stagedFiles:staged,to:result,cancellation:cancellation,progress:progress)
            try ZipEngine.validate(result,entries:entries,hashes:hashes,cancellation:cancellation,progress:progress)
        }
        try cancellation.check()
        let final=parent.appendingPathComponent(destination.lastPathComponent)
        try OutputCommitter.commit(result,to:final,cancellation:cancellation,progress:progress)
        progress(.init(1,final.lastPathComponent)); return final
    }
    static func snapshot(_ source: URL, to destination: URL, cancellation: CancellationToken, chunk: (UInt64)->Void) throws -> String {
        let fd=open(source.path,O_RDONLY|O_NOFOLLOW)
        guard fd>=0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }; defer { close(fd) }
        var info=stat(); guard fstat(fd,&info)==0, (info.st_mode & S_IFMT)==S_IFREG else { throw ArchiveFailure.unsupported(source.lastPathComponent) }
        let out=open(destination.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600)
        guard out>=0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }; defer { close(out) }
        var b=[UInt8](repeating:0,count:256*1024), hash=SHA256()
        while true {
            try cancellation.check(); let n=Darwin.read(fd,&b,b.count)
            if n<0 && errno==EINTR { continue }
            guard n>=0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }; if n==0 { break }
            let d=Data(b.prefix(n)); try writeAll(out,d); hash.update(data:d); chunk(UInt64(n))
        }
        var after=stat()
        guard fstat(fd,&after)==0, after.st_size==info.st_size, after.st_mtimespec.tv_sec==info.st_mtimespec.tv_sec, after.st_mtimespec.tv_nsec==info.st_mtimespec.tv_nsec else { throw ArchiveFailure.sourceChanged }
        return hash.finalize().map { String(format:"%02x",$0) }.joined()
    }
}
