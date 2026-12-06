import SwiftUI
import AppKit

struct ImportOperationView: View {
    @Bindable var model: DiscoveryModel
    let archiveRoot: URL

    var body: some View {
        if model.isImporting {
            VStack(alignment: .leading, spacing: 10) {
                ProgressView(value: model.importProgress?.fraction ?? 0)
                if let progress = model.importProgress {
                    Text("\(progress.phase): \(progress.path)").font(.callout)
                    Text(L10n.text("%@ of %@ files complete", String(describing: progress.completedFiles), String(describing: progress.totalFiles)))
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(L10n.text("Revalidating the source, archive and local record…"))
                }
            }
            Spacer()
        }
        if let error = model.importError {
            Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        }
        if let report = model.importReport {
            ImportCompletionBanner(report: report, archiveRoot: archiveRoot)
            if let error = report.error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
            Table(report.files) {
                TableColumn(L10n.text("Source"), value: \.sourceRelativePath)
                TableColumn(L10n.text("Destination"), value: \.destinationRelativePath)
                TableColumn(L10n.text("Result")) { file in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(file.status.label)
                        if let error = file.error { Text(error).font(.caption).foregroundStyle(.red).lineLimit(2) }
                    }.help(file.error ?? file.sha256.map { "SHA-256: " + $0 } ?? file.status.label)
                }
            }
            Text(L10n.text("Local record: %@. Files that were not started remain identified in the summary.", String(describing: report.id.uuidString)))
                .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}

struct ImportCompletionBanner: View {
    let report: ImportRecord
    let archiveRoot: URL
    @State private var isOpening = false
    @State private var finderError: String?

    private var color: Color {
        report.isCompleteAndVerified ? .green : (report.state == .failed ? .red : .orange)
    }
    private var symbol: String {
        report.isCompleteAndVerified ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol).font(.system(size: 28)).foregroundStyle(color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(report.state == .completed && !report.isCompleteAndVerified ? L10n.text("Import needs attention") : report.title)
                        .font(.title3.bold())
                    if report.isCompleteAndVerified {
                        Text(L10n.text("All selected files were verified. Originals on your card are unchanged."))
                            .font(.callout)
                    }
                    Text(L10n.text("%@ copied · %@ already present and verified · %@ failed", String(describing: report.copiedCount), String(describing: report.existingCount), String(describing: report.failedCount)))
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if report.successCount > 0 {
                    Button(action: openInFinder) {
                        Label(L10n.text("Open in Finder"), systemImage: "folder")
                    }
                    .disabled(isOpening)
                    .help(L10n.text("Open the folder containing the imported files."))
                }
            }
            if let finderError {
                Text(finderError).font(.callout).foregroundStyle(.red).textSelection(.enabled)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.35)))
        .accessibilityElement(children: .contain)
    }

    private func openInFinder() {
        isOpening = true
        finderError = nil
        Task { @MainActor in
            defer { isOpening = false }
            let scoped = archiveRoot.startAccessingSecurityScopedResource()
            defer { if scoped { archiveRoot.stopAccessingSecurityScopedResource() } }
            do {
                let record = report
                let archive = archiveRoot
                let destination = try await Task.detached {
                    try record.destinationFolder(in: archive)
                }.value
                guard NSWorkspace.shared.open(destination) else {
                    throw PlanningError.message(L10n.text("Finder could not open the import destination."))
                }
            } catch { finderError = error.localizedDescription }
        }
    }
}
