import Foundation
import Observation

/// One scan on disk: Documents/Scans/<id>/{Images, Checkpoints, model.usdz, name.txt}
struct Scan: Identifiable, Hashable {
    let folder: URL
    var name: String
    let created: Date

    var id: String { folder.lastPathComponent }
    var images: URL { folder.appendingPathComponent("Images", isDirectory: true) }
    var checkpoints: URL { folder.appendingPathComponent("Checkpoints", isDirectory: true) }
    var model: URL { folder.appendingPathComponent("model.usdz") }
    var nameFile: URL { folder.appendingPathComponent("name.txt") }
    var hasModel: Bool { FileManager.default.fileExists(atPath: model.path) }
    var hasPhotos: Bool {
        !((try? FileManager.default.contentsOfDirectory(atPath: images.path)) ?? []).isEmpty
    }

    /// Safe to use as a file name when sharing.
    var fileName: String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:")).joined(separator: "-")
        return cleaned.isEmpty ? "Scan" : cleaned
    }
}

@MainActor @Observable
final class ScanStore {
    private(set) var scans: [Scan] = []

    private let root = URL.documentsDirectory.appendingPathComponent("Scans", isDirectory: true)
    private let files = FileManager.default

    init() { reload() }

    func reload() {
        let folders = (try? files.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles)) ?? []
        scans = folders.filter(\.hasDirectoryPath).map { folder in
            let created = (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
            let name = try? String(contentsOf: folder.appendingPathComponent("name.txt"), encoding: .utf8)
            return Scan(folder: folder, name: name ?? "Scan", created: created)
        }
        .sorted { $0.created > $1.created }
    }

    /// Creates the folders for a scan. It joins the library on the next reload().
    func makeScan() throws -> Scan {
        let now = Date()
        let scan = Scan(
            folder: root.appendingPathComponent(UUID().uuidString, isDirectory: true),
            name: "Scan " + now.formatted(date: .abbreviated, time: .shortened),
            created: now)
        try files.createDirectory(at: scan.images, withIntermediateDirectories: true)
        try files.createDirectory(at: scan.checkpoints, withIntermediateDirectories: true)
        try scan.name.write(to: scan.nameFile, atomically: true, encoding: .utf8)
        return scan
    }

    func rename(_ scan: Scan, to name: String) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        try trimmed.write(to: scan.nameFile, atomically: true, encoding: .utf8)
        reload()
    }

    func delete(_ scan: Scan) throws {
        defer { reload() }
        try files.removeItem(at: scan.folder)
    }
}
