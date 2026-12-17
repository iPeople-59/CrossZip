import Foundation

public enum ArchiveOperation: String, CaseIterable, Sendable { case extractRAR, createZIP, convertZIP }
public enum FilenameEncoding: String, CaseIterable, Sendable {
    case utf8 = "UTF-8", gb18030 = "GB18030", big5 = "Big5", cp437 = "CP437"
    public func decode(_ data: Data) -> String? {
        let cf: CFStringEncoding
        switch self {
        case .utf8: return String(data: data, encoding: .utf8)
        case .gb18030: cf = CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        case .big5: cf = CFStringEncoding(CFStringEncodings.big5.rawValue)
        case .cp437: cf = CFStringEncoding(CFStringEncodings.dosLatinUS.rawValue)
        }
        let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
        guard let value = String(data: data, encoding: encoding), value.data(using: encoding) == data else { return nil }
        return value
    }
}
import CoreFoundation

public enum ArchiveFailure: Error, LocalizedError, Equatable {
    case unsafePath(String), nameConflict(String), unsupported(String), encodingRequired, invalidEncoding(String)
    case corrupt(String), password, missingVolume, cancelled, outputExists, io(String), sourceChanged
    public var errorDescription: String? {
        switch self {
        case .unsafePath(let n): return "Unsafe or incompatible name / 不安全或不兼容的名称：\(n)"
        case .nameConflict(let n): return "Name conflict / 名称冲突：\(n)"
        case .unsupported(let n): return "Unsupported / 暂不支持：\(n)"
        case .encodingRequired: return "Choose a filename encoding after preview / 请预览并选择文件名编码"
        case .invalidEncoding(let n): return "Cannot decode filename / 无法按所选编码解码：\(n)"
        case .corrupt(let n): return "Archive damaged or checksum failed / 压缩包损坏或校验失败：\(n)"
        case .password: return "Password required or incorrect / 需要密码或密码错误"
        case .missingVolume: return "Missing RAR volume / RAR 分卷缺失或不完整，请从首卷开始并检查同目录的全部分卷"
        case .cancelled: return "Cancelled; temporary output removed / 已取消，临时结果已清理"
        case .outputExists: return "Output already exists / 输出已存在，请选择新名称"
        case .io(let n): return "File operation failed / 文件操作失败：\(n)"
        case .sourceChanged: return "Source changed; preview again / 源文件已变化，请重新预览"
        }
    }
}
public struct ArchiveEntry: Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let directory: Bool
    public let size: UInt64
    public let modified: Date?
    public var source: URL? = nil
    public var metadataCandidate: Bool = false
    public var needsEncoding: Bool = false
    public var crc: UInt32 = 0
}
public struct ZipPreview: Sendable {
    public let entries: [ArchiveEntry]
    public let signature: String
    public var needsEncoding: Bool { entries.contains(where: \.needsEncoding) }
    public var metadataCandidates: [ArchiveEntry] { entries.filter(\.metadataCandidate) }
}
public struct ArchiveRequest: Sendable {
    public let operation: ArchiveOperation
    public let inputs: [URL]
    public let destination: URL
    public var password: String = ""
    public var encoding: FilenameEncoding? = nil
    public var omittedIDs: Set<Int> = []
    public var previewSignature: String? = nil
    public init(operation: ArchiveOperation, inputs: [URL], destination: URL, password: String = "", encoding: FilenameEncoding? = nil, omittedIDs: Set<Int> = [], previewSignature: String? = nil) {
        self.operation = operation; self.inputs = inputs; self.destination = destination
        self.password = password; self.encoding = encoding; self.omittedIDs = omittedIDs; self.previewSignature = previewSignature
    }
}
public final class CancellationToken: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    public init() { }
    public func cancel() { lock.lock(); value = true; lock.unlock() }
    public var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return value }
    public func check() throws { if isCancelled { throw ArchiveFailure.cancelled } }
}
public struct ArchiveProgress: Sendable {
    public let fraction: Double
    public let file: String
    public init(_ fraction: Double, _ file: String) { self.fraction = min(1, max(0, fraction)); self.file = file }
}
public typealias ProgressHandler = @Sendable (ArchiveProgress) -> Void
