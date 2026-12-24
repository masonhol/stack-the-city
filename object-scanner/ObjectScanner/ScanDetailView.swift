import QuickLook
import QuickLookThumbnailing
import SwiftUI

struct ScanDetailView: View {
    let scan: Scan

    @Environment(ScanStore.self) private var store
    @State private var preview: URL?
    @State private var share: SharedFile?
    @State private var isBuilding = false
    @State private var isExporting = false
    @State private var isRenaming = false
    @State private var newName = ""
    @State private var error: String?

    /// The store's copy, so a rename shows up while this screen is open.
    private var current: Scan { store.scans.first { $0.id == scan.id } ?? scan }

    var body: some View {
        List {
            if current.hasModel {
                Section {
                    Button { preview = current.model } label: {
                        VStack(spacing: 12) {
                            ModelThumbnail(scan: current, size: 260)
                            Label("View in 3D and AR", systemImage: "arkit")
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Section("Export") {
                    exportButton("3D model with colour (USDZ)", "cube", Export.usdz)
                    exportButton("3D printing (STL)", "printer", Export.stl)
                }
            } else {
                Section {
                    Button("Build model") { isBuilding = true }
                } footer: {
                    Text("The photos are saved, but the model hasn't been built.")
                }
            }
            Section {
                exportButton("Photos for a Mac (ZIP)", "photo.stack", Export.photos)
            } footer: {
                Text("A Mac can rebuild this scan with far more detail than the phone can.")
            }
        }
        .navigationTitle(current.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Rename") {
                newName = current.name
                isRenaming = true
            }
        }
        .disabled(isExporting)
        .overlay {
            if isExporting {
                ProgressView("Preparing file").padding(24).background(.regularMaterial, in: .rect(cornerRadius: 16))
            }
        }
        .quickLookPreview($preview)
        .sheet(item: $share) { ShareSheet(url: $0.url) }
        .fullScreenCover(isPresented: $isBuilding, onDismiss: store.reload) {
            BuildView(scan: current) { isBuilding = false }
        }
        .alert("Rename scan", isPresented: $isRenaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                do { try store.rename(current, to: newName) } catch { self.error = error.localizedDescription }
            }
        }
        .errorAlert($error)
    }

    private func exportButton(
        _ title: String, _ icon: String, _ make: @escaping @Sendable (Scan) throws -> URL
    ) -> some View {
        Button {
            let scan = current
            isExporting = true
            Task {
                do {
                    share = SharedFile(url: try await Task.detached { try make(scan) }.value)
                } catch {
                    self.error = error.localizedDescription
                }
                isExporting = false
            }
        } label: {
            Label(title, systemImage: icon)
        }
    }
}

/// Each export writes a properly named copy to the temporary folder.
enum Export {
    @Sendable static func usdz(_ scan: Scan) throws -> URL {
        let url = try destination(scan, "usdz")
        try FileManager.default.copyItem(at: scan.model, to: url)
        return url
    }

    @Sendable static func stl(_ scan: Scan) throws -> URL {
        let url = try destination(scan, "stl")
        try STLExporter.export(model: scan.model, to: url)
        return url
    }

    @Sendable static func photos(_ scan: Scan) throws -> URL {
        let url = try destination(scan, "zip")
        var coordinationError: NSError?
        var result = Result<Void, Error>.success(())
        // Reading a folder "for uploading" makes the system hand back a zip of it.
        NSFileCoordinator().coordinate(readingItemAt: scan.images, options: .forUploading, error: &coordinationError) { zip in
            result = Result { try FileManager.default.copyItem(at: zip, to: url) }
        }
        if let coordinationError { throw coordinationError }
        try result.get()
        return url
    }

    private static func destination(_ scan: Scan, _ type: String) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Export", isDirectory: true)
        // Photo archives are large, so keep only the latest export.
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(scan.fileName).appendingPathExtension(type)
    }
}

private struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ModelThumbnail: View {
    let scan: Scan
    let size: CGFloat

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: scan.hasModel ? "cube" : "photo.stack")
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .task(id: scan.hasModel) {
            guard scan.hasModel else { return }
            let request = QLThumbnailGenerator.Request(
                fileAt: scan.model, size: CGSize(width: size, height: size),
                scale: scale, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
        }
    }
}
