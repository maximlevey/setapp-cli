import Foundation

// MARK: - Setapp's Catalog

extension SidecarAgent {
    /// Where Setapp's catalog is kept while the 3.52.3 agent runs.
    static var savedCatalog: URL {
        directory.appendingPathComponent("catalog")
    }

    /// A catalog database and its journal files.
    static func catalogFiles(of database: URL) -> [URL] {
        ["", "-wal", "-shm"].map { URL(fileURLWithPath: database.path + $0) }
    }

    /// Copy Setapp's catalog aside before the 3.52.3 agent opens it.
    ///
    /// The 3.52.3 agent moves the catalog to its older data model, which drops
    /// fields that later versions of Setapp show, such as each app's privacy
    /// policy. Only call this while no agent is running.
    static func saveCatalog(database: URL = .setappDatabase, to saved: URL = savedCatalog) throws {
        let fileManager: FileManager = .default
        guard fileManager.fileExists(atPath: database.path) else {
            return
        }

        // Copy into a staging folder first, so a saved catalog is always complete.
        let staging: URL = saved.appendingPathExtension("partial")
        try? fileManager.removeItem(at: staging)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        for file in catalogFiles(of: database) where fileManager.fileExists(atPath: file.path) {
            try fileManager.copyItem(at: file, to: staging.appendingPathComponent(file.lastPathComponent))
        }

        try? fileManager.removeItem(at: saved)
        try fileManager.moveItem(at: staging, to: saved)
    }

    /// Put the saved catalog back, replacing what the 3.52.3 agent left. Only call this while no agent is running.
    static func restoreCatalog(database: URL = .setappDatabase, from saved: URL = savedCatalog) throws {
        let fileManager: FileManager = .default
        guard fileManager.fileExists(atPath: saved.path) else {
            return
        }

        // Remove every journal file too: one left beside the restored database would corrupt it.
        for file in catalogFiles(of: database) where fileManager.fileExists(atPath: file.path) {
            try fileManager.removeItem(at: file)
        }
        for file in catalogFiles(of: database) {
            let copy: URL = saved.appendingPathComponent(file.lastPathComponent)
            if fileManager.fileExists(atPath: copy.path) {
                try fileManager.moveItem(at: copy, to: file)
            }
        }
        try fileManager.removeItem(at: saved)
    }

    /// Drop the saved catalog, because Setapp's agent is running and owns the catalog again.
    static func discardSavedCatalog(at saved: URL = savedCatalog) {
        try? FileManager.default.removeItem(at: saved)
    }
}
