import Foundation
import CRARBridge
import Darwin

public enum RarEngine {
    static func extract(_ source: URL,to output: URL,password: String,cancellation: CancellationToken,progress: @escaping ProgressHandler) throws {
        let lower=source.lastPathComponent.lowercased()
        if let range=lower.range(of:#"\.part(\d+)\.rar$"#,options:.regularExpression) {
            let part=String(lower[range]).dropFirst(5).dropLast(4)
            if Int(part) != 1 { throw ArchiveFailure.missingVolume }
        }
        if lower.range(of:#"\.r\d\d$"#,options:.regularExpression) != nil { throw ArchiveFailure.missingVolume }
        let context=RarCallbacks(cancellation,progress)
        let state=Unmanaged.passRetained(context).toOpaque(); defer { Unmanaged<RarCallbacks>.fromOpaque(state).release() }
        let callback: @convention(c) (UnsafeMutableRawPointer?, UInt64)->Int32 = { s,count in
            guard let s else { return 1 }; let c=Unmanaged<RarCallbacks>.fromOpaque(s).takeUnretainedValue()
            c.completed+=count
            if count>0 { c.progress(.init(min(0.99,0.05+0.94*Double(c.completed)/max(1,c.total)),c.current)) }
            return c.token.isCancelled ? 1:0
        }
        var error: Int32=0
        guard let archive=cz_rar_open(source.path,password,callback,state,&error) else { throw mapped(error,cancel:cancellation) }
        defer { cz_rar_close(archive) }
        var entries: [ArchiveEntry]=[]
        for i in 0..<cz_rar_count(archive) {
            try cancellation.check()
            guard let c=cz_rar_name(archive,i), let name=String(validatingCString:c) else { throw ArchiveFailure.invalidEncoding("RAR filename") }
            let kind=cz_rar_kind(archive,i)
            guard kind==0 || kind==1 else { throw ArchiveFailure.unsupported("RAR symbolic link, hard link or special file / RAR 链接或特殊文件") }
            let dir=kind==1
            entries.append(.init(id:i,name:name+(dir && !name.hasSuffix("/") ? "/":""),directory:dir,size:cz_rar_size(archive,i),modified:Date(timeIntervalSince1970:cz_rar_mtime(archive,i))))
        }
        try PathPolicy.validate(entries.map{EntryPath($0.name,directory:$0.directory)},windows:false)
        context.total=entries.reduce(0) { $0+($1.directory ? 0:Double($1.size)) }
        try FileManager.default.createDirectory(at:output,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        for e in entries {
            try cancellation.check(); context.current=e.name
            let target=output.appendingPathComponent(e.name,isDirectory:e.directory)
            if e.directory { try FileManager.default.createDirectory(at:target,withIntermediateDirectories:true) }
            else {
                try FileManager.default.createDirectory(at:target.deletingLastPathComponent(),withIntermediateDirectories:true)
                let fd=open(target.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600)
                guard fd>=0 else { throw ArchiveFailure.io(String(cString:strerror(errno))) }
                let code=cz_rar_extract(archive,e.id,fd,callback,state); close(fd)
                guard code==0 else { throw mapped(code,cancel:cancellation) }
                try FileManager.default.setAttributes([.posixPermissions:0o644],ofItemAtPath:target.path)
            }
        }
        for e in entries.reversed() {
            if let date=e.modified { try? FileManager.default.setAttributes([.modificationDate:date],ofItemAtPath:output.appendingPathComponent(e.name).path) }
        }
    }
    private static func mapped(_ code: Int32,cancel: CancellationToken) -> ArchiveFailure {
        if cancel.isCancelled || code==13 { return .cancelled }
        switch code {
        case 15: return .password
        case 1001: return .missingVolume
        case 7: return .unsupported("RAR variant / RAR 变体")
        case 25: return .invalidEncoding("RAR filename")
        case 3,11,16: return .io("RAR I/O (\(code))")
        default: return .corrupt("RAR (\(code))")
        }
    }
}
private final class RarCallbacks {
    let token: CancellationToken, progress: ProgressHandler
    var total: Double=1, completed: UInt64=0, current="Reading RAR / 正在读取 RAR"
    init(_ token: CancellationToken,_ progress: @escaping ProgressHandler) { self.token=token;self.progress=progress }
}
