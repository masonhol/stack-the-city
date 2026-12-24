import AVFoundation
import RealityKit
import SwiftUI

/// Guided LiDAR + camera capture of one object.
struct CaptureView: View {
    let scan: Scan
    let onComplete: () -> Void
    let onCancel: () -> Void
    /// Capture stopped by itself. Any photos already taken should survive.
    let onFailure: () -> Void

    /// Fewer photos than this rarely produce a usable model.
    private let minimumShots = 20

    @State private var session: ObjectCaptureSession?
    @State private var pass = 1
    @State private var showPassSheet = false
    @State private var confirmCancel = false
    @State private var detectionFailed = false
    @State private var failure: String?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let failure {
                failureView(failure)
            } else if let session {
                ObjectCaptureView(session: session).ignoresSafeArea()
                overlay(session)
            } else {
                ProgressView().tint(.white)
            }
        }
        .environment(\.colorScheme, .dark)
        .task { await run() }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("Discard this scan?", isPresented: $confirmCancel, titleVisibility: .visible) {
            Button("Discard photos", role: .destructive) {
                session?.cancel()
                onCancel()
            }
            Button("Keep scanning", role: .cancel) {}
        }
        .sheet(isPresented: $showPassSheet) {
            if let session { passSheet(session) }
        }
    }

    // MARK: Session

    private func run() async {
        guard session == nil else { return }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            failure = "Camera access is off. Turn it on in Settings > Privacy & Security > Camera."
            return
        }
        let session = ObjectCaptureSession()
        var configuration = ObjectCaptureSession.Configuration()
        configuration.checkpointDirectory = scan.checkpoints
        // Keep more photos than the phone itself can use, for a full-quality rebuild on a Mac.
        configuration.isOverCaptureEnabled = true
        session.start(imagesDirectory: scan.images, configuration: configuration)
        self.session = session

        await withTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor in
                for await state in session.stateUpdates {
                    switch state {
                    case .completed:
                        onComplete()
                        return
                    case .failed(let error):
                        showPassSheet = false
                        failure = error.localizedDescription
                        return
                    default:
                        break
                    }
                }
            }
            group.addTask { @MainActor in
                for await completed in session.userCompletedScanPassUpdates where completed {
                    session.pause()
                    showPassSheet = true
                }
            }
        }
    }

    // MARK: Overlay

    private func overlay(_ session: ObjectCaptureSession) -> some View {
        VStack(spacing: 16) {
            HStack {
                Button("Cancel") { confirmCancel = true }
                Spacer()
                if case .capturing = session.state {
                    Text("Pass \(pass) · \(session.numberOfShotsTaken) photos").monospacedDigit()
                    Spacer()
                    Button("Finish") { session.finish() }
                        .disabled(session.numberOfShotsTaken < minimumShots)
                }
            }
            .fontWeight(.semibold)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: Capsule())

            Spacer()

            if let hint = hint(session) {
                Text(hint)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
            controls(session)
        }
        .foregroundStyle(.white)
        .padding()
    }

    @ViewBuilder
    private func controls(_ session: ObjectCaptureSession) -> some View {
        switch session.state {
        case .ready:
            bigButton("Find object") { detectionFailed = !session.startDetecting() }
        case .detecting:
            HStack {
                Button("Reset box") { session.resetDetection() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                bigButton("Start capture") { session.startCapturing() }
            }
        case .capturing:
            Button { session.requestImageCapture() } label: {
                Label("Extra photo", systemImage: "camera")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(!session.canRequestImageCapture)
        default:
            ProgressView().tint(.white)
        }
    }

    private func bigButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
    }

    private func hint(_ session: ObjectCaptureSession) -> String? {
        let feedback = session.feedback
        if feedback.contains(.environmentTooDark) { return "Too dark to scan. Add more light." }
        if feedback.contains(.movingTooFast) { return "Slow down" }
        if feedback.contains(.objectTooClose) { return "Move farther away" }
        if feedback.contains(.objectTooFar) { return "Move closer" }
        if feedback.contains(.outOfFieldOfView) { return "Point the camera at the object" }
        if feedback.contains(.environmentLowLight) { return "More light will give a sharper model" }

        switch session.state {
        case .ready:
            return detectionFailed
                ? "No object found. Move closer and centre it on the dot."
                : "Centre the dot on the object"
        case .detecting:
            return "Drag the box edges until the whole object fits inside"
        case .capturing:
            return "Walk slowly around the object until the ring is full"
        case .finishing:
            return "Saving photos"
        default:
            return nil
        }
    }

    // MARK: Between passes

    private func passSheet(_ session: ObjectCaptureSession) -> some View {
        let canFlip = !session.feedback.contains(.objectNotFlippable)
        return ScrollView {
            VStack(spacing: 16) {
                Text("Pass \(pass) done").font(.title2.bold())
                ObjectCapturePointCloudView(session: session)
                    .frame(height: 220)
                Text(pass < 3
                     ? "Three passes at different heights give the best detail."
                     : "You have good coverage. Finish, or add another pass.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                bigButton("Scan from another height") {
                    resume(session) { session.beginNewScanPass() }
                }
                Button("Flip object to scan the underside") {
                    resume(session) { session.beginNewScanPassAfterFlip() }
                }
                .disabled(!canFlip)
                if !canFlip {
                    Text("This object has too little surface detail to flip. Keep it upright.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Finish and build model") {
                    showPassSheet = false
                    session.resume()
                    session.finish()
                }
            }
            .padding(24)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled()
    }

    private func resume(_ session: ObjectCaptureSession, then begin: () -> Void) {
        showPassSheet = false
        detectionFailed = false
        session.resume()
        begin()
        pass += 1
    }

    private func failureView(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Scan stopped", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Close", action: onFailure).buttonStyle(.borderedProminent)
        }
    }
}
