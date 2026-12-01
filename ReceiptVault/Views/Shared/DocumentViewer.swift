import PDFKit
import SwiftUI
import UIKit

/// Zoomable viewer for receipt images and PDFs. Images are shown as a single-page PDF so both get pinch-zoom.
struct DocumentView: UIViewRepresentable {
    let url: URL
    let kind: DocumentKind

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .secondarySystemBackground
        view.document = Self.makeDocument(url: url, kind: kind)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}

    static func makeDocument(url: URL, kind: DocumentKind) -> PDFDocument? {
        switch kind {
        case .pdf:
            return PDFDocument(url: url)
        case .image:
            guard let image = UIImage(contentsOfFile: url.path) else { return nil }
            let upright = UIGraphicsImageRenderer(size: image.size).image { _ in
                image.draw(in: CGRect(origin: .zero, size: image.size))
            }
            let document = PDFDocument()
            if let page = PDFPage(image: upright) { document.insert(page, at: 0) }
            return document
        }
    }
}

struct FullScreenDocumentView: View {
    let url: URL
    let kind: DocumentKind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            DocumentView(url: url, kind: kind)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("Receipt")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: url)
                    }
                }
        }
    }
}
