import Foundation
import Darwin

/// APFS supports an exclusive atomic rename. Filesystems such as exFAT do not;
/// use exclusive creation there and remove only the output reserved by this job
/// on any normal error/cancellation. The fallback is deliberately not advertised
/// as crash-atomic: users may see a partial result during the final save.
enum OutputCommitter {
    static func commit(_ source: URL,to destination: URL,cancellation: CancellationToken,progress: ProgressHandler) throws {
        try cancellation.check()
        if renamex_np(source.path,destination.path,UInt32(RENAME_EXCL))==0 { return }
        let code=errno
        if code==EEXIST { throw ArchiveFailure.outputExists }
        guard [ENOTSUP,EINVAL,ENOSYS].contains(code) else { throw ArchiveFailure.io(String(cString:strerror(code))) }
        var sourceInfo=stat()
        guard lstat(source.path,&sourceInfo)==0 else { throw failure() }
        if sourceInfo.st_mode&S_IFMT == S_IFDIR {
            guard mkdir(destination.path,0o700)==0 else { if errno==EEXIST {throw ArchiveFailure.outputExists};throw failure() }
            var identity=stat();guard lstat(destination.path,&identity)==0 else { throw failure() }
            do {
                progress(.init(0.995,"Saving / 正在保存"));try cancellation.check()
                try copyDirectory(source,to:destination,cancellation:cancellation)
                try cancellation.check()
            } catch {
                if isSame(destination,identity) { try? FileManager.default.removeItem(at:destination) };throw error
            }
        } else {
            try copyFile(source,to:destination,cancellation:cancellation,progress:progress)
        }
    }
    private static func copyDirectory(_ source: URL,to destination: URL,cancellation: CancellationToken) throws {
        for child in try FileManager.default.contentsOfDirectory(at:source,includingPropertiesForKeys:nil) {
            try cancellation.check();let target=destination.appendingPathComponent(child.lastPathComponent)
            var info=stat();guard lstat(child.path,&info)==0 else {throw failure()}
            switch info.st_mode&S_IFMT {
            case S_IFDIR:
                guard mkdir(target.path,0o700)==0 else {throw failure()}
                try copyDirectory(child,to:target,cancellation:cancellation)
            case S_IFREG:try copyFile(child,to:target,cancellation:cancellation,progress:{_ in})
            default:throw ArchiveFailure.unsupported("Output contains a special file")
            }
            if let a=try? FileManager.default.attributesOfItem(atPath:child.path),let date=a[.modificationDate] { try? FileManager.default.setAttributes([.modificationDate:date],ofItemAtPath:target.path) }
        }
    }
    private static func copyFile(_ source: URL,to destination: URL,cancellation: CancellationToken,progress: ProgressHandler) throws {
        let input=open(source.path,O_RDONLY|O_NOFOLLOW)
        guard input>=0 else {throw failure()};defer {close(input)}
        let output=open(destination.path,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0o600)
        guard output>=0 else {if errno==EEXIST {throw ArchiveFailure.outputExists};throw failure()};defer {close(output)}
        var identity=stat();guard fstat(output,&identity)==0 else {throw failure()}
        do {
            progress(.init(0.995,"Saving / 正在保存"));try cancellation.check()
            var buffer=[UInt8](repeating:0,count:256*1024)
            while true {
                try cancellation.check();let n=Darwin.read(input,&buffer,buffer.count)
                if n<0 && errno==EINTR {continue};guard n>=0 else {throw failure()};if n==0 {break}
                try writeAll(output,Data(buffer.prefix(n)))
            }
            guard fsync(output)==0 else {throw failure()}
            try cancellation.check()
        } catch {
            if isSame(destination,identity) { _=unlink(destination.path) };throw error
        }
    }
    private static func isSame(_ url: URL,_ identity: stat)->Bool {
        var current=stat();return lstat(url.path,&current)==0 && current.st_dev==identity.st_dev && current.st_ino==identity.st_ino
    }
    private static func failure()->ArchiveFailure {.io(String(cString:strerror(errno)))}
}
