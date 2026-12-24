// Rebuilds a scan at higher detail than an iPhone can.
//   swift reconstruct.swift <photos folder> <output.usdz> [reduced|medium|full|raw]
import Foundation
import RealityKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let levels: [String: PhotogrammetrySession.Request.Detail] = [
    "reduced": .reduced, "medium": .medium, "full": .full, "raw": .raw,
]
let arguments = CommandLine.arguments
guard arguments.count == 3 || arguments.count == 4, arguments[2].hasSuffix(".usdz"),
      let detail = levels[arguments.count == 4 ? arguments[3] : "full"] else {
    fail("Usage: swift reconstruct.swift <photos folder> <output.usdz> [reduced|medium|full|raw]")
}
guard PhotogrammetrySession.isSupported else { fail("This Mac can't run Object Capture.") }

do {
    var configuration = PhotogrammetrySession.Configuration()
    configuration.featureSensitivity = .high
    let output = URL(fileURLWithPath: arguments[2])
    let session = try PhotogrammetrySession(
        input: URL(fileURLWithPath: arguments[1], isDirectory: true), configuration: configuration)
    try session.process(requests: [.modelFile(url: output, detail: detail)])
    loop: for try await event in session.outputs {
        switch event {
        case .requestProgress(_, let fraction):
            print("\r\(Int(fraction * 100))%", terminator: "")
            fflush(stdout)
        case .invalidSample(let id, let reason):
            print("\nSkipped photo \(id): \(reason)")
        case .requestError(_, let error):
            throw error
        case .processingCancelled:
            fail("\nCancelled")
        case .processingComplete:
            print("\nSaved \(output.path)")
            break loop
        default:
            break
        }
    }
} catch {
    fail("\nFailed: \(error.localizedDescription)")
}
