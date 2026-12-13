import Foundation

struct AppPaths: Sendable, Equatable {
    // Keep the original app identity and storage location across the XG Focus rename.
    static let bundleIdentifier = "com.snailclimb.EyePomo"

    static var defaultApplicationSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("EyePomo", isDirectory: true)
    }

    var applicationSupportDirectory: URL

    init(applicationSupportDirectory: URL = Self.defaultApplicationSupportDirectory) {
        self.applicationSupportDirectory = applicationSupportDirectory.standardizedFileURL
    }

    var logsDirectory: URL {
        applicationSupportDirectory.appendingPathComponent("Logs", isDirectory: true)
    }

    var journalsDirectory: URL {
        applicationSupportDirectory.appendingPathComponent("Journals", isDirectory: true)
    }

    var summariesDirectory: URL {
        applicationSupportDirectory.appendingPathComponent("Summaries", isDirectory: true)
    }

    var stateURL: URL {
        applicationSupportDirectory.appendingPathComponent("state.json")
    }

    static var logFilePattern: Regex<Substring> {
        #/events-[0-9]{4}-(?:0[1-9]|1[0-2])\.jsonl/#
    }

    func ensureBaseDirectories() throws {
        try FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: journalsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: summariesDirectory, withIntermediateDirectories: true)
    }

    /// A custom data folder can also contain unrelated documents. Only migrate
    /// recognized files one level below the root. The coordinator saves state.json.
    func copyExistingData(to newPaths: AppPaths) throws {
        let folders = [
            (logsDirectory, newPaths.logsDirectory, Self.logFilePattern),
            (journalsDirectory, newPaths.journalsDirectory, #/[0-9]{4}-(?:0[1-9]|1[0-2])\.md/#),
            (summariesDirectory, newPaths.summariesDirectory, #/(?:month-[0-9]{4}-(?:0[1-9]|1[0-2])|year-[0-9]{4})\.json/#)
        ]
        for (_, destination, _) in folders where try Self.itemType(at: destination) == .typeSymbolicLink {
            throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: destination.path])
        }
        try newPaths.ensureBaseDirectories()

        let manager = FileManager.default
        for (source, destination, pattern) in folders {
            guard try Self.itemType(at: source) == .typeDirectory else { continue }
            let files = try manager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
            for file in files where file.lastPathComponent.wholeMatch(of: pattern) != nil {
                let target = destination.appendingPathComponent(file.lastPathComponent)
                guard try Self.itemType(at: file) == .typeRegular,
                      try Self.itemType(at: target) == nil else { continue }
                try manager.copyItem(at: file, to: target)
            }
        }
    }

    /// Unlike fileExists, this distinguishes a dangling symbolic link from a missing file.
    static func itemType(at url: URL) throws -> FileAttributeType? {
        do {
            return try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }
}
