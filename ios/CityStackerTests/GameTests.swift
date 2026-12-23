import WebKit
import XCTest
@testable import CityStacker

/// Runs the real game inside the app's web view on a simulator.
@MainActor
final class GameTests: XCTestCase {
    private let file = FileManager.default.temporaryDirectory.appendingPathComponent("saves-\(UUID().uuidString).json")
    private var window: UIWindow?

    private func open() async throws -> GameViewController {
        let game = GameViewController(saves: SaveStore(url: file))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window?.rootViewController = game
        window?.makeKeyAndVisible()
        try await ready(game)
        return game
    }

    private func ready(_ game: GameViewController) async throws {
        for _ in 0..<150 {
            try await Task.sleep(nanoseconds: 200_000_000)
            // The game shows the city as its last step.
            let started = "return typeof goCity==='function' && document.getElementById('city').classList.contains('on')"
            if try await run(game, started) as? Bool == true { return }
        }
        XCTFail("The game did not start")
    }

    @discardableResult
    private func run(_ game: GameViewController, _ js: String) async throws -> Any? {
        try await game.webView.callAsyncJavaScript(js, arguments: [:], in: nil, contentWorld: .page)
    }

    func testGameStartsOfflineAsAnApp() async throws {
        let game = try await open()
        let title = try await run(game, "return document.title") as? String
        XCTAssertEqual(title, "City Stacker")
        let app = try await run(game, "return document.documentElement.classList.contains('inapp') && navigator.standalone && navigator.vibrate(20)") as? Bool
        XCTAssertEqual(app, true)
        let font = try await run(game, "await document.fonts.ready; return document.fonts.check('20px Fredoka')") as? Bool
        XCTAssertEqual(font, true)
        let outside = try await run(game, "return performance.getEntriesByType('resource').filter(r=>/^http/.test(r.name)).length") as? Int
        XCTAssertEqual(outside, 0)
    }

    /// The game's variables are private to its script, so tests start from a save and read back what it writes.
    private func seed(coins: Int) {
        let store = SaveStore(url: file)
        store.set("stc.next.v1", "{\"towers\":[],\"coins\":\(coins)}")
        store.flush()
    }

    private func coins(_ json: String?) throws -> Int {
        let save = try JSONSerialization.jsonObject(with: Data(try XCTUnwrap(json).utf8)) as? [String: Any]
        return Int(try XCTUnwrap(save?["coins"] as? Double))
    }

    func testSaveSurvivesClearedBrowserStorage() async throws {
        seed(coins: 4321)
        let first = try await open()
        try await run(first, "save(); localStorage.setItem('odd', 'é\"\\u2028')")
        // iOS may clear the web view's own storage.
        await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        first.saves.flush()
        let onDisk = SaveStore(url: file).values["stc.next.v1"]
        XCTAssertTrue(try XCTUnwrap(onDisk).contains("skins"), "The game's own save should be on disk")
        XCTAssertEqual(try coins(onDisk), 4321)

        let second = try await open()
        let restored = try await run(second, "save(); return localStorage.getItem('stc.next.v1')") as? String
        XCTAssertEqual(try coins(restored), 4321)
        let odd = try await run(second, "return localStorage.getItem('odd')") as? String
        XCTAssertEqual(odd, "é\"\u{2028}")
    }

    func testResetIsNotUndoneByTheSavedCopy() async throws {
        seed(coins: 999)
        let game = try await open()
        let before = try await run(game, "save(); return localStorage.getItem('stc.next.v1')") as? String
        XCTAssertEqual(try coins(before), 999)
        try await run(game, "window.old = 1; setTimeout(() => document.getElementById('resetY').click(), 50)")
        for _ in 0..<50 {
            try await Task.sleep(nanoseconds: 200_000_000)
            if try await run(game, "return !window.old") as? Bool == true { break }
        }
        try await ready(game)
        let after = try await run(game, "save(); return localStorage.getItem('stc.next.v1')") as? String
        XCTAssertEqual(try coins(after), 0)
    }

    func testDamagedSaveFallsBackToTheLastLaunch() throws {
        let store = SaveStore(url: file)
        store.set("stc.next.v1", "good")
        store.keepPrevious()
        store.flush()
        try Data("{".utf8).write(to: file)
        XCTAssertEqual(SaveStore(url: file).values["stc.next.v1"], "good")
    }
}
