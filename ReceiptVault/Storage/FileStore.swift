import Foundation

/// Reads and writes document files in the App Group container. Records store only the relative path.
final class FileStore {
    static let shared = FileStore()

    let root: URL
    private let fm = FileManager.default

    init(root: URL = AppGroup.rootURL) {
        self.root = root
        for location in StorageLocation.allCases {
            try? fm.createDirectory(at: directory(location), withIntermediateDirectories: true)
        }
    }

    func directory(_ location: StorageLocation) -> URL {
        root.appending(path: location.relativePath, directoryHint: .isDirectory)
    }

    func url(for relativePath: String) -> URL {
        root.appending(path: relativePath, directoryHint: .notDirectory)
    }

    /// Writes data to a new uniquely named file and returns its container-relative path.
    func save(_ data: Data, in location: StorageLocation, fileExtension: String) throws -> String {
        let relativePath = "\(location.relativePath)/\(UUID().uuidString).\(fileExtension.lowercased())"
        try data.write(to: url(for: relativePath),
                       options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return relativePath
    }

    func delete(_ relativePath: String?) {
        guard let relativePath, !relativePath.isEmpty else { return }
        try? fm.removeItem(at: url(for: relativePath))
    }

    func exists(_ relativePath: String) -> Bool {
        fm.fileExists(atPath: url(for: relativePath).path)
    }
}
