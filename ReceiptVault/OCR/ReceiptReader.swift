import Foundation
import PDFKit
import UIKit
import Vision

/// On-device text recognition (Apple Vision). Nothing leaves the device.
enum ReceiptReader {
    struct Output {
        var text: String
        var parsed: ParsedReceipt
    }

    static func read(data: Data, kind: DocumentKind) async -> Output {
        await Task.detached(priority: .userInitiated) {
            let lines = recognizeLines(data: data, kind: kind)
            let dayFirst = Locale.current.region?.identifier != "US"
            return Output(text: lines.joined(separator: "\n"),
                          parsed: ReceiptParser.parse(lines: lines, dayFirst: dayFirst))
        }.value
    }

    static func recognizeLines(data: Data, kind: DocumentKind) -> [String] {
        switch kind {
        case .pdf:
            guard let document = PDFDocument(data: data) else { return [] }
            // Digital PDFs already contain text; scanned PDFs need OCR.
            let embedded = (document.string ?? "").components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if embedded.joined().count > 20 { return embedded }
            return (0..<min(document.pageCount, 3)).flatMap { index -> [String] in
                guard let page = document.page(at: index) else { return [] }
                let bounds = page.bounds(for: .mediaBox)
                let scale = 2000 / max(bounds.width, bounds.height, 1)
                let image = page.thumbnail(of: CGSize(width: bounds.width * scale, height: bounds.height * scale), for: .mediaBox)
                return image.cgImage.map(recognize) ?? []
            }
        case .image:
            guard let image = UIImage(data: data), let cg = upright(image, maxDimension: 2400) else { return [] }
            return recognize(cg)
        }
    }

    /// Redraws with EXIF orientation applied and caps the size for speed.
    private static func upright(_ image: UIImage, maxDimension: CGFloat) -> CGImage? {
        let scale = min(1, maxDimension / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }

    private static func recognize(_ image: CGImage) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let supported = (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
        request.recognitionLanguages = ["en-US", "ar-SA"].filter { supported.contains($0) }
        if request.recognitionLanguages.isEmpty { request.recognitionLanguages = ["en-US"] }

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        guard (try? handler.perform([request])) != nil, let observations = request.results else { return [] }

        let items: [(text: String, box: CGRect)] = observations.compactMap { obs in
            guard let candidate = obs.topCandidates(1).first else { return nil }
            return (candidate.string, obs.boundingBox)
        }
        return groupIntoRows(items)
    }

    /// Vision returns separate boxes for a label and its value; join boxes on the same row, top to bottom.
    static func groupIntoRows(_ items: [(text: String, box: CGRect)]) -> [String] {
        let sorted = items.sorted { $0.box.midY > $1.box.midY }
        var rows: [[(text: String, box: CGRect)]] = []
        for item in sorted {
            if let last = rows.last?.last,
               abs(last.box.midY - item.box.midY) < min(last.box.height, item.box.height) * 0.6 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "  ")
        }
    }
}
