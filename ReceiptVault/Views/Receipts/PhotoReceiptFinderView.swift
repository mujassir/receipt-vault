import SwiftData
import SwiftUI

/// Scans the photo library for receipts and transfer screenshots, then lets the user pick which to add.
struct PhotoReceiptFinderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var receipts: [Receipt]
    @State private var finder = PhotoReceiptFinder()
    @State private var previewing: ReceiptCandidate?

    private let columns = [GridItem(.adaptive(minimum: 104), spacing: 8)]

    var body: some View {
        NavigationStack {
            Group {
                switch finder.phase {
                case .intro: intro
                case .denied: denied
                case .scanning, .done, .adding: results
                }
            }
            .navigationTitle("Find Receipts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(finder.phase == .done ? "Close" : "Cancel") {
                        finder.stop()
                        dismiss()
                    }
                    .disabled(finder.phase == .adding)
                }
                if finder.phase == .done, !finder.candidates.isEmpty {
                    ToolbarItem(placement: .primaryAction) {
                        let all = finder.selected.count == finder.candidates.count
                        Button(all ? "Select None" : "Select All") { finder.selectAll(!all) }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .sheet(item: $previewing) { candidate in
                CandidatePreview(candidate: candidate)
            }
        }
        .interactiveDismissDisabled(finder.phase == .scanning || finder.phase == .adding)
    }

    // MARK: - Phases

    private var intro: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .padding(.top, 32)
                Text("Find receipts in your photos")
                    .font(.title2.bold())
                Text("Receipt Vault reads your photos on this iPhone to find bank transfer screenshots, grocery receipts and parking tickets. Nothing leaves your device.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Look back").font(.subheadline.weight(.semibold))
                    Picker("Look back", selection: $finder.period) {
                        ForEach(PhotoReceiptFinder.Period.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text("Longer periods take more time. Photos already added are skipped.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.top, 8)
                Button {
                    Task { await finder.start(skipping: importedIDs) }
                } label: {
                    Text("Start Scan").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            .padding(24)
        }
    }

    private var denied: some View {
        ContentUnavailableView {
            Label("No Access to Photos", systemImage: "photo.badge.exclamationmark")
        } description: {
            Text("Allow Receipt Vault to access your photos in Settings to find receipts.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var results: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                statusHeader
                if finder.candidates.isEmpty, finder.phase == .done {
                    ContentUnavailableView("No Receipts Found", systemImage: "doc.text.magnifyingglass",
                                           description: Text("Try a longer period, or add receipts one at a time."))
                        .padding(.top, 40)
                } else {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(finder.candidates) { candidate in
                            CandidateTile(candidate: candidate, isSelected: finder.selected.contains(candidate.id))
                                .onTapGesture { finder.toggle(candidate.id) }
                                .contextMenu {
                                    Button("Preview", systemImage: "eye") { previewing = candidate }
                                } preview: {
                                    Image(uiImage: candidate.thumbnail).resizable().scaledToFit()
                                }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private var statusHeader: some View {
        switch finder.phase {
        case .scanning:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: finder.progress)
                HStack {
                    Text("Checked \(finder.checked) of \(finder.total) photos")
                    Spacer()
                    Text("Found \(finder.candidates.count)").fontWeight(.semibold)
                }
                .font(.subheadline).monospacedDigit()
                if finder.isLimitedAccess {
                    Text("Only the photos you've allowed are checked.").font(.footnote).foregroundStyle(.secondary)
                }
            }
        case .done:
            if !finder.candidates.isEmpty {
                Text("Found \(finder.candidates.count) possible receipt\(finder.candidates.count == 1 ? "" : "s") in \(finder.checked) photos. Tap to deselect any you don't want; touch and hold to preview.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        case .adding:
            HStack(spacing: 10) {
                ProgressView()
                Text("Adding \(finder.added + 1) of \(finder.selected.count)…").monospacedDigit()
            }
            .font(.subheadline)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var bottomBar: some View {
        switch finder.phase {
        case .scanning:
            Button("Stop Scan") { finder.stop() }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
        case .done where !finder.candidates.isEmpty:
            Button {
                Task {
                    _ = await finder.addSelected(to: context)
                    dismiss()
                }
            } label: {
                Text(finder.selected.isEmpty ? "Select Receipts to Add"
                     : "Add \(finder.selected.count) Receipt\(finder.selected.count == 1 ? "" : "s")")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(finder.selected.isEmpty)
            .padding()
            .background(.bar)
        default:
            EmptyView()
        }
    }

    private var importedIDs: Set<String> {
        Set(receipts.map(\.sourceAssetID).filter { !$0.isEmpty })
    }
}

private struct CandidateTile: View {
    let candidate: ReceiptCandidate
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(0.75, contentMode: .fit)
                .overlay {
                    Image(uiImage: candidate.thumbnail).resizable().scaledToFill()
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3)
                }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.black.opacity(0.35)))
                        .padding(6)
                }
                .opacity(isSelected ? 1 : 0.6)
            HStack(spacing: 4) {
                Image(systemName: candidate.parsed.type.symbolName)
                Text(Money.format(candidate.parsed.total, candidate.parsed.currency ?? Currencies.defaultCode)
                     ?? candidate.parsed.type.shortTitle)
                    .lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CandidatePreview: View {
    let candidate: ReceiptCandidate
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Image(uiImage: candidate.thumbnail).resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                }
                Section("Detected") {
                    LabeledRow("Type", candidate.parsed.type.title)
                    LabeledRow("Name", candidate.parsed.merchant ?? "")
                    LabeledRow("Amount", Money.format(candidate.parsed.total, candidate.parsed.currency ?? Currencies.defaultCode) ?? "")
                    LabeledRow("Date", candidate.parsed.date?.formatted(date: .abbreviated, time: .omitted) ?? "")
                    LabeledRow("Bank", candidate.parsed.bank ?? "")
                    LabeledRow("Reference", candidate.parsed.reference ?? "")
                }
            }
            .navigationTitle("Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
    }
}
