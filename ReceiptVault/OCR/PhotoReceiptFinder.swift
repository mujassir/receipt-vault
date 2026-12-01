import Observation
import Photos
import SwiftData
import UIKit
import UniformTypeIdentifiers
import Vision

/// A photo in the library that looks like a receipt.
struct ReceiptCandidate: Identifiable {
    var id: String { asset.localIdentifier }
    let asset: PHAsset
    let thumbnail: UIImage
    let parsed: ParsedReceipt
    let text: String
}

/// Checks photos one by one, entirely on device: a quick text-box count first, then full OCR on text-heavy images.
enum PhotoReceiptDetector {
    private static let manager = PHImageManager.default()

    static func check(_ asset: PHAsset) -> ReceiptCandidate? {
        guard let image = requestImage(asset, maxDimension: 1600),
              let cg = ReceiptReader.upright(image, maxDimension: 1600) else { return nil }

        // Stage 1: skip photos with little text (people, places, food…).
        let boxes = VNDetectTextRectanglesRequest()
        guard (try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([boxes])) != nil,
              (boxes.results?.count ?? 0) >= 6 else { return nil }

        // Stage 2: read the text and look for receipt vocabulary plus an amount.
        let lines = ReceiptReader.recognize(cg)
        guard ReceiptParser.looksLikeReceipt(lines) else { return nil }

        let dayFirst = Locale.current.region?.identifier != "US"
        let thumbnail = thumbnailImage(from: cg) ?? image
        return ReceiptCandidate(asset: asset, thumbnail: thumbnail,
                                parsed: ReceiptParser.parse(lines: lines, dayFirst: dayFirst),
                                text: lines.joined(separator: "\n"))
    }

    private static func requestImage(_ asset: PHAsset, maxDimension: CGFloat) -> UIImage? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        var result: UIImage?
        manager.requestImage(for: asset, targetSize: CGSize(width: maxDimension, height: maxDimension),
                             contentMode: .aspectFit, options: options) { image, _ in result = image }
        return result
    }

    private static func thumbnailImage(from cg: CGImage) -> UIImage? {
        let scale = 360 / CGFloat(max(cg.width, cg.height))
        let size = CGSize(width: CGFloat(cg.width) * scale, height: CGFloat(cg.height) * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in UIImage(cgImage: cg).draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// Original file bytes for saving (keeps HEIC/JPEG/PNG as-is).
    static func originalData(_ asset: PHAsset) async -> (Data, String)? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.version = .current
            options.deliveryMode = .highQualityFormat
            manager.requestImageDataAndOrientation(for: asset, options: options) { data, uti, _, _ in
                guard let data else { return continuation.resume(returning: nil) }
                let ext = uti.flatMap { UTType($0)?.preferredFilenameExtension } ?? ImageData.fileExtension(for: data)
                continuation.resume(returning: (data, ext))
            }
        }
    }
}

@MainActor
@Observable
final class PhotoReceiptFinder {
    enum Phase: Equatable {
        case intro, denied, scanning, done, adding
    }

    enum Period: String, CaseIterable, Identifiable {
        case month, threeMonths, year, all
        var id: String { rawValue }
        var title: String {
            switch self {
            case .month: "1 Month"
            case .threeMonths: "3 Months"
            case .year: "1 Year"
            case .all: "All"
            }
        }
        var startDate: Date? {
            let calendar = Calendar.current
            switch self {
            case .month: return calendar.date(byAdding: .month, value: -1, to: .now)
            case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: .now)
            case .year: return calendar.date(byAdding: .year, value: -1, to: .now)
            case .all: return nil
            }
        }
    }

    var phase: Phase = .intro
    var period: Period = .threeMonths
    var isLimitedAccess = false
    var total = 0
    var checked = 0
    var candidates: [ReceiptCandidate] = []
    var selected: Set<String> = []
    var added = 0
    private var scanTask: Task<Void, Never>?

    var progress: Double { total == 0 ? 0 : Double(checked) / Double(total) }

    func start(skipping alreadyImported: Set<String>) async {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else {
            phase = .denied
            return
        }
        isLimitedAccess = status == .limited

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        if let start = period.startDate {
            options.predicate = NSPredicate(format: "creationDate >= %@", start as NSDate)
        }
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, _ in
            if !alreadyImported.contains(asset.localIdentifier) { assets.append(asset) }
        }

        total = assets.count
        checked = 0
        candidates = []
        selected = []
        phase = .scanning

        scanTask = Task.detached(priority: .userInitiated) { [weak self] in
            for asset in assets {
                if Task.isCancelled { break }
                let found = autoreleasepool { PhotoReceiptDetector.check(asset) }
                await MainActor.run {
                    guard let self else { return }
                    self.checked += 1
                    if let found {
                        self.candidates.append(found)
                        self.selected.insert(found.id)
                    }
                }
            }
            await MainActor.run { self?.phase = .done }
        }
    }

    func stop() {
        scanTask?.cancel()
        phase = .done
    }

    func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    func selectAll(_ on: Bool) {
        selected = on ? Set(candidates.map(\.id)) : []
    }

    /// Saves each selected photo as a receipt, pre-filled from OCR. Returns how many were added.
    func addSelected(to context: ModelContext) async -> Int {
        phase = .adding
        added = 0
        for candidate in candidates where selected.contains(candidate.id) {
            guard let (data, ext) = await PhotoReceiptDetector.originalData(candidate.asset),
                  let path = try? FileStore.shared.save(data, in: .receipts, fileExtension: ext) else { continue }
            let parsed = candidate.parsed
            let receipt = Receipt(documentPath: path, documentKind: .image,
                                  currency: parsed.currency ?? Currencies.defaultCode)
            receipt.type = parsed.type
            receipt.beneficiary = parsed.beneficiary ?? ""
            receipt.merchant = (parsed.type == .transfer ? parsed.beneficiary : parsed.merchant) ?? ""
            receipt.bank = parsed.bank ?? ""
            receipt.accountHint = parsed.accountHint ?? ""
            receipt.purpose = parsed.type == .transfer ? (parsed.purpose ?? .other) : nil
            receipt.plate = parsed.plate ?? ""
            receipt.purchaseDate = parsed.date ?? candidate.asset.creationDate
            receipt.amount = parsed.total
            receipt.tax = parsed.tax
            receipt.reference = parsed.reference ?? ""
            receipt.ocrText = candidate.text
            receipt.sourceAssetID = candidate.id
            context.insert(receipt)
            added += 1
        }
        try? context.save()
        return added
    }
}
