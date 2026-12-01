import ImageIO
import PDFKit
import SwiftUI
import UIKit

/// Generates small previews off the main thread, cached in memory.
enum Thumbnailer {
    private static let cache = NSCache<NSString, UIImage>()

    static func thumbnail(path: String, kind: DocumentKind, maxPixels: CGFloat = 240) async -> UIImage? {
        let key = "\(path)#\(Int(maxPixels))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let url = FileStore.shared.url(for: path)
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            switch kind {
            case .pdf:
                guard let page = PDFDocument(url: url)?.page(at: 0) else { return nil }
                return page.thumbnail(of: CGSize(width: maxPixels, height: maxPixels), for: .mediaBox)
            case .image:
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                ]
                guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
                return UIImage(cgImage: cg)
            }
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}

struct FileThumbnail: View {
    let path: String?
    var kind: DocumentKind = .image
    var placeholderSymbol: String = "doc"
    var size: CGSize = CGSize(width: 44, height: 56)

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(.quaternary)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: placeholderSymbol)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: path) {
            guard let path else { image = nil; return }
            image = await Thumbnailer.thumbnail(path: path, kind: kind, maxPixels: max(size.width, size.height) * 3)
        }
    }
}
