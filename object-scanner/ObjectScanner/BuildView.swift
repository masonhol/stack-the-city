import RealityKit
import SwiftUI

/// Turns a scan's photos and depth data into model.usdz, on the phone.
@MainActor @Observable
final class ModelBuilder {
    enum Status: Equatable {
        case working, done, failed(String)
    }

    private(set) var status = Status.working
    private(set) var progress = 0.0
    private(set) var remaining: TimeInterval?
    /// Some photos could not be aligned, so part of the object may be missing.
    private(set) var isIncomplete = false

    func build(_ scan: Scan) async {
        status = .working
        progress = 0
        remaining = nil
        isIncomplete = false

        // Build beside the final path, so an interrupted build never looks like a finished model.
        let partial = scan.folder.appendingPathComponent("building.usdz")
        let files = FileManager.default
        try? files.removeItem(at: partial)
        do {
            var configuration = PhotogrammetrySession.Configuration()
            configuration.checkpointDirectory = scan.checkpoints
            configuration.isObjectMaskingEnabled = true
            let session = try PhotogrammetrySession(input: scan.images, configuration: configuration)
            // .reduced is the only detail level iOS offers. mac/reconstruct.swift does the rest.
            try session.process(requests: [.modelFile(url: partial, detail: .reduced)])

            try await withTaskCancellationHandler {
                try await follow(session)
            } onCancel: {
                session.cancel()
            }
            try Task.checkCancellation()

            if files.fileExists(atPath: scan.model.path) { try files.removeItem(at: scan.model) }
            try files.moveItem(at: partial, to: scan.model)
            try? files.removeItem(at: scan.checkpoints)
            status = .done
        } catch {
            try? files.removeItem(at: partial)
            status = .failed(error.localizedDescription)
        }
    }

    private func follow(_ session: PhotogrammetrySession) async throws {
        for try await output in session.outputs {
            switch output {
            case .requestProgress(_, let fraction):
                progress = fraction
            case .requestProgressInfo(_, let info):
                remaining = info.estimatedRemainingTime
            case .stitchingIncomplete:
                isIncomplete = true
            case .requestError(_, let error):
                throw error
            case .processingCancelled:
                throw CancellationError()
            case .processingComplete:
                return
            default:
                break
            }
        }
    }
}

struct BuildView: View {
    let scan: Scan
    let onClose: () -> Void

    @State private var builder = ModelBuilder()
    @State private var attempt = 0

    var body: some View {
        VStack(spacing: 20) {
            switch builder.status {
            case .working:
                Text("Building your model").font(.title2.bold())
                ProgressView(value: builder.progress)
                Text(detail).foregroundStyle(.secondary).monospacedDigit()
                Text("Keep the app open. You can stop and build it later from your photos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Stop", action: onClose).buttonStyle(.bordered)
            case .done:
                ModelThumbnail(scan: scan, size: 220)
                Text("Model ready").font(.title2.bold())
                if builder.isIncomplete {
                    Text("Some photos didn't line up, so parts may be missing. Slower passes with more overlap help.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                Button("Done", action: onClose).buttonStyle(.borderedProminent).controlSize(.large)
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn't build the model", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message + "\n\nYour photos are saved.")
                } actions: {
                    Button("Try again") { attempt += 1 }.buttonStyle(.borderedProminent)
                    Button("Close", action: onClose)
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: attempt) { await builder.build(scan) }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private var detail: String {
        let percent = builder.progress.formatted(.percent.precision(.fractionLength(0)))
        guard let remaining = builder.remaining, remaining > 0 else { return percent }
        let time = Duration.seconds(remaining).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
        return "\(percent), about \(time) left"
    }
}
