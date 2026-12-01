import UIKit
import UniformTypeIdentifiers

/// Share Sheet entry point. Saves shared images/PDFs to the App Group `Inbox/`;
/// the main app picks them up for OCR and review the next time it opens.
final class ShareViewController: UIViewController {
    private let iconView = UIImageView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let titleLabel = UILabel()
    private let detailLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        buildUI()
        Task { await importAttachments() }
    }

    private func buildUI() {
        view.backgroundColor = .systemBackground
        iconView.image = UIImage(systemName: "checkmark.circle.fill")
        iconView.tintColor = .systemGreen
        iconView.preferredSymbolConfiguration = .init(pointSize: 48)
        iconView.isHidden = true
        spinner.startAnimating()
        titleLabel.text = "Saving to Receipt Vault…"
        titleLabel.font = .preferredFont(forTextStyle: .headline)
        detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0
        detailLabel.textAlignment = .center

        let stack = UIStackView(arrangedSubviews: [spinner, iconView, titleLabel, detailLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
        ])
    }

    private func importAttachments() async {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        var saved = 0
        for provider in providers {
            guard let (data, ext) = await load(provider) else { continue }
            if (try? FileStore.shared.save(data, in: .inbox, fileExtension: ext)) != nil { saved += 1 }
        }
        await MainActor.run { finish(saved: saved) }
    }

    private func load(_ provider: NSItemProvider) async -> (Data, String)? {
        if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier),
           let data = await loadData(provider, type: .pdf) {
            return (data, "pdf")
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            // Keep the original encoding when the source offers a concrete image type.
            let type = provider.registeredContentTypes.first { $0.conforms(to: .image) } ?? .image
            if let data = await loadData(provider, type: type) {
                return (data, type.preferredFilenameExtension ?? "jpg")
            }
            if let image = await loadImage(provider), let data = image.jpegData(compressionQuality: 0.9) {
                return (data, "jpg")
            }
        }
        return nil
    }

    private func loadData(_ provider: NSItemProvider, type: UTType) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(for: type) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private func loadImage(_ provider: NSItemProvider) async -> UIImage? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: UIImage.self) { object, _ in
                continuation.resume(returning: object as? UIImage)
            }
        }
    }

    private func finish(saved: Int) {
        spinner.stopAnimating()
        spinner.isHidden = true
        iconView.isHidden = false
        if saved > 0 {
            titleLabel.text = saved == 1 ? "Receipt saved" : "\(saved) receipts saved"
            detailLabel.text = "Open Receipt Vault to review the details."
        } else {
            iconView.image = UIImage(systemName: "exclamationmark.triangle.fill")
            iconView.tintColor = .systemOrange
            titleLabel.text = "Couldn't save"
            detailLabel.text = "Only images and PDFs can be added."
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (saved > 0 ? 1.3 : 2.0)) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
