import RealityKit
import SwiftUI

struct LibraryView: View {
    @Environment(ScanStore.self) private var store
    @State private var newScan: Scan?
    @State private var toDelete: Scan?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if store.scans.isEmpty {
                    ContentUnavailableView {
                        Label("No scans yet", systemImage: "cube.transparent")
                    } description: {
                        Text(ObjectCaptureSession.isSupported
                             ? "Put an object on a table in even light, then walk around it."
                             : "Scanning needs an iPhone or iPad Pro with LiDAR.")
                    }
                } else {
                    List(store.scans) { scan in
                        NavigationLink(value: scan) { ScanRow(scan: scan) }
                            .swipeActions {
                                Button("Delete", role: .destructive) { toDelete = scan }.tint(.red)
                            }
                    }
                }
            }
            .navigationTitle("Scans")
            .navigationDestination(for: Scan.self) { ScanDetailView(scan: $0) }
            .safeAreaInset(edge: .bottom) {
                Button(action: startScan) {
                    Label("New scan", systemImage: "viewfinder").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!ObjectCaptureSession.isSupported)
                .padding()
            }
        }
        .fullScreenCover(item: $newScan, onDismiss: store.reload) { ScanFlowView(scan: $0) }
        .confirmationDialog("Delete this scan?", isPresented: .isPresent($toDelete), titleVisibility: .visible) {
            Button("Delete photos and model", role: .destructive) {
                guard let scan = toDelete else { return }
                do { try store.delete(scan) } catch { self.error = error.localizedDescription }
            }
        }
        .errorAlert($error)
    }

    private func startScan() {
        do { newScan = try store.makeScan() } catch { self.error = error.localizedDescription }
    }
}

private struct ScanRow: View {
    let scan: Scan

    var body: some View {
        HStack(spacing: 14) {
            ModelThumbnail(scan: scan, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(scan.name).font(.headline)
                Text(scan.hasModel ? "Model ready" : "Photos only, model not built")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Capture, then reconstruction. The capture view, and with it the capture session,
/// must be gone before reconstruction starts: the phone lacks the memory for both.
struct ScanFlowView: View {
    let scan: Scan
    @Environment(ScanStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var isBuilding = false

    var body: some View {
        if isBuilding {
            BuildView(scan: scan) { dismiss() }
        } else {
            CaptureView(
                scan: scan,
                onComplete: { isBuilding = true },
                onCancel: {
                    try? store.delete(scan)
                    dismiss()
                },
                onFailure: {
                    if !scan.hasPhotos { try? store.delete(scan) }
                    dismiss()
                })
        }
    }
}

extension Binding where Value == Bool {
    static func isPresent<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }
}

extension View {
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("Something went wrong", isPresented: .isPresent(message)) {
            Button("OK") {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
