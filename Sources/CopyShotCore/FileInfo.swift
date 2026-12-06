import Foundation

/// Retrato de um arquivo via `stat`, sem o cache de atributos do `URL`.
public struct FileInfo: Equatable {
    public struct ID: Hashable {
        let device: Int64
        let inode: UInt64
    }

    /// Cópias e renomeações preservam data de modificação (ns) e tamanho.
    public struct Signature: Hashable {
        let seconds: Int
        let nanoseconds: Int
        let size: Int64
    }

    public let id: ID
    public let signature: Signature
    public let size: Int64
    public let created: Date
    public let modified: Date

    public init?(url: URL) {
        var st = stat()
        guard stat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else { return nil }
        id = ID(device: Int64(st.st_dev), inode: UInt64(st.st_ino))
        size = Int64(st.st_size)
        signature = Signature(seconds: st.st_mtimespec.tv_sec, nanoseconds: st.st_mtimespec.tv_nsec, size: size)
        created = Self.date(st.st_birthtimespec)
        modified = Self.date(st.st_mtimespec)
    }

    private static func date(_ t: timespec) -> Date {
        Date(timeIntervalSince1970: TimeInterval(t.tv_sec) + TimeInterval(t.tv_nsec) / 1e9)
    }
}
