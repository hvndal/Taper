import Foundation

/// One JSON file per source.
public actor CacheStore {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private func file(_ source: SourceID) -> URL {
        directory.appendingPathComponent("\(source.rawValue).json")
    }

    /// Nil when nothing is saved or the file cannot be read.
    public func load(_ source: SourceID) -> Snapshot? {
        guard let data = try? Data(contentsOf: file(source)) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    public func save(_ snapshot: Snapshot) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: file(snapshot.source), options: .atomic)
    }

    public func sizeInBytes() -> Int {
        SourceID.allCases.reduce(0) { total, source in
            let attributes = try? FileManager.default.attributesOfItem(atPath: file(source).path)
            return total + ((attributes?[.size] as? NSNumber)?.intValue ?? 0)
        }
    }

    public func clear() {
        for source in SourceID.allCases {
            try? FileManager.default.removeItem(at: file(source))
        }
    }
}
