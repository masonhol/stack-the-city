import Foundation

/// Keeps a copy of the game's save in the app's own files, where iOS doesn't clear it and phone backups include it.
/// The web view's localStorage is only a working copy: see bridge.js.
final class SaveStore {
    private(set) var values: [String: String]
    private let url: URL
    private let queue = DispatchQueue(label: "saves")

    init(url: URL = SaveStore.defaultURL) {
        self.url = url
        values = SaveStore.read(url) ?? SaveStore.read(SaveStore.previous(url)) ?? [:]
    }

    static var defaultURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("saves.json")
    }

    /// The file as it was at the last launch, in case the current one can't be read.
    private static func previous(_ url: URL) -> URL { url.appendingPathExtension("previous") }

    private static func read(_ url: URL) -> [String: String]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([String: String].self, from: data)
    }

    /// Call once per launch, before the game starts writing.
    func keepPrevious() {
        let (current, previous) = (url, SaveStore.previous(url))
        queue.async {
            guard SaveStore.read(current) != nil, let data = try? Data(contentsOf: current) else { return }
            try? data.write(to: previous, options: .atomic)
        }
    }

    func set(_ key: String, _ value: String?) {
        guard values[key] != value else { return }
        values[key] = value
        let (copy, url) = (values, url)
        queue.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard let data = try? JSONEncoder().encode(copy) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    /// Waits until everything set so far is on disk.
    func flush() { queue.sync {} }
}
