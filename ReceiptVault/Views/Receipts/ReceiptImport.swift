import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisionKit

/// A captured or imported document that has not been saved yet.
struct PendingDocument: Identifiable {
    let id = UUID()
    let data: Data
    let kind: DocumentKind
    let fileExtension: String
    /// Set when the document came from the Share Extension inbox; the file is removed once handled.
    var inboxURL: URL? = nil

    /// One scanned page is stored as a JPEG; several pages become one PDF.
    static func fromScan(_ pages: [UIImage]) -> PendingDocument? {
        guard let first = pages.first else { return nil }
        if pages.count == 1 {
            guard let data = first.jpegData(compressionQuality: 0.85) else { return nil }
            return PendingDocument(data: data, kind: .image, fileExtension: "jpg")
        }
        let bounds = CGRect(origin: .zero, size: first.size)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for page in pages {
                context.beginPage(withBounds: CGRect(origin: .zero, size: page.size), pageInfo: [:])
                page.draw(at: .zero)
            }
        }
        return PendingDocument(data: data, kind: .pdf, fileExtension: "pdf")
    }

    static func fromImageData(_ data: Data) -> PendingDocument? {
        guard UIImage(data: data) != nil else { return nil }
        return PendingDocument(data: data, kind: .image, fileExtension: ImageData.fileExtension(for: data))
    }

    /// Copies a file picked in Files (security-scoped) into memory.
    static func fromFile(_ url: URL) throws -> PendingDocument {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .pdf) == true {
            return PendingDocument(data: data, kind: .pdf, fileExtension: "pdf")
        }
        guard let image = fromImageData(data) else { throw ImportError.unsupported }
        return image
    }

    enum ImportError: LocalizedError {
        case unsupported
        var errorDescription: String? { "This file isn't a supported image or PDF." }
    }
}

/// VisionKit document camera: handles edge detection, perspective correction and enhancement.
struct DocumentScanner: UIViewControllerRepresentable {
    var onFinish: ([UIImage]) -> Void
    var onCancel: () -> Void

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let parent: DocumentScanner
        init(_ parent: DocumentScanner) { self.parent = parent }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            parent.onFinish(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            parent.onCancel()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFailWithError error: Error) {
            parent.onCancel()
        }
    }
}

/// Adds "Scan / Photos / Files" entry points and hands the result to `onDocument`.
struct ReceiptSourceModifier: ViewModifier {
    @Binding var showingScanner: Bool
    @Binding var showingPhotos: Bool
    @Binding var showingFiles: Bool
    var onDocument: (PendingDocument) -> Void

    @State private var photoItem: PhotosPickerItem?
    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $showingScanner) {
                DocumentScanner { pages in
                    showingScanner = false
                    if let document = PendingDocument.fromScan(pages) { deliver(document) }
                } onCancel: {
                    showingScanner = false
                }
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showingPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                photoItem = nil
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let document = PendingDocument.fromImageData(data) else {
                        errorMessage = "That photo couldn't be loaded."
                        return
                    }
                    deliver(document)
                }
            }
            .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.pdf, .image]) { result in
                do {
                    deliver(try PendingDocument.fromFile(result.get()))
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            .alert("Couldn't Import", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
    }

    /// Present the editor after the picker has finished dismissing.
    private func deliver(_ document: PendingDocument) {
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            onDocument(document)
        }
    }
}

struct AddReceiptMenu<Label: View>: View {
    @Binding var showingScanner: Bool
    @Binding var showingPhotos: Bool
    @Binding var showingFiles: Bool
    @ViewBuilder var label: () -> Label

    var body: some View {
        Menu {
            Button { showingScanner = true } label: {
                SwiftUI.Label("Scan Receipt", systemImage: "doc.viewfinder")
            }
            .disabled(!DocumentScanner.isAvailable)
            Button { showingPhotos = true } label: {
                SwiftUI.Label("Choose from Photos", systemImage: "photo")
            }
            Button { showingFiles = true } label: {
                SwiftUI.Label("Import from Files", systemImage: "folder")
            }
        } label: {
            label()
        }
    }
}
