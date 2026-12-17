import Foundation
public struct EntryPath {
    public let name: String
    public let directory: Bool
    public init(_ name: String, directory: Bool = false) { self.name = name; self.directory = directory }
}
public enum PathPolicy {
    public static func validate(_ paths: [EntryPath], windows: Bool) throws {
        struct Node { let spelling: Data; let directory: Bool; var explicit: Bool }
        var nodes: [String: Node] = [:]
        let reserved: Set<String> = Set(["CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$"])
            .union((1...9).flatMap { ["COM\($0)", "LPT\($0)"] })
            .union(["COM¹", "COM²", "COM³", "LPT¹", "LPT²", "LPT³"])
        for path in paths {
            let name = path.directory && path.name.hasSuffix("/") ? String(path.name.dropLast()) : path.name
            guard !name.isEmpty, !name.hasPrefix("/"), !name.contains("\\"), !name.contains(":"), !name.contains("\0") else { throw ArchiveFailure.unsafePath(path.name) }
            let parts = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            var prefix = ""
            for (i, part) in parts.enumerated() {
                guard !part.isEmpty, part != ".", part != "..", part.utf8.count <= 255 else { throw ArchiveFailure.unsafePath(path.name) }
                if windows {
                    let device = part.split(separator: ".", omittingEmptySubsequences: false).first!.uppercased()
                    guard !reserved.contains(device), part.last != ".", part.last != " ", part.utf16.count <= 255,
                          !part.unicodeScalars.contains(where: { $0.value < 32 || "<>\"|?*".unicodeScalars.contains($0) }) else { throw ArchiveFailure.unsafePath(path.name) }
                }
                prefix += (prefix.isEmpty ? "" : "/") + part
                let key = prefix.precomposedStringWithCanonicalMapping.folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                let isLast = i == parts.count - 1
                let isDir = !isLast || path.directory
                if var old = nodes[key] {
                    guard old.spelling == Data(prefix.utf8), old.directory, isDir,
                          !(old.explicit && isLast) else { throw ArchiveFailure.nameConflict(path.name) }
                    if isLast { old.explicit = true; nodes[key] = old }
                } else { nodes[key] = Node(spelling: Data(prefix.utf8), directory: isDir, explicit: isLast) }
            }
        }
    }
}
