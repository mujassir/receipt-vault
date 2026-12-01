import SwiftUI

/// A label/value row that hides itself when the value is empty.
struct LabeledRow: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        if !value.isEmpty {
            LabeledContent(label, value: value)
                .textSelection(.enabled)
        }
    }
}

enum ImageData {
    /// Picks a file extension from the image's leading bytes; keeps the original encoding.
    static func fileExtension(for data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8]) { return "jpg" }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if bytes.count >= 12, String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            return brand.hasPrefix("avi") ? "avif" : "heic"
        }
        if bytes.starts(with: [0x47, 0x49, 0x46]) { return "gif" }
        return "jpg"
    }
}
