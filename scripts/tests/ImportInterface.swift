import AppKit
import SwiftUI

// Real modal-sheet regression; requires a logged-in macOS desktop.
// RW2/JPG bytes are synthetic grouping/copy fixtures, not decoder fixtures.
@main struct ImportInterfaceCheck {
    @MainActor static func main() async throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("RollImportInterfaceCheck-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: base) }
        let source = base.appendingPathComponent("source")
        let archive = base.appendingPathComponent("archive")
        for url in [source, archive] { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        for i in 0..<40 {
            try Data(repeating: 0xAB, count: 4 * 1024 * 1024).write(to: source.appendingPathComponent("P\(i).RW2"))
            try Data(repeating: 0xCD, count: 64 * 1024).write(to: source.appendingPathComponent("P\(i).JPG"))
        }
        let domain = "RollImportInterfaceCheck." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let importer = ImportService(journalRoot: base.appendingPathComponent("journal"))
        let model = DiscoveryModel(importer: importer, preferences: AppPreferences(defaults: defaults), libraryAccess: LibraryAccess(defaults: defaults))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 880), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        window.contentView = NSHostingView(rootView: DiscoveryView(model: model))
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        model.discover(source)
        try await wait { !model.isScanning }
        model.setLibrary(archive)
        model.setDateRangeEnabled(true)
        model.selectVisible()
        try await Task.sleep(for: .milliseconds(300))
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let dates = descendants(window.contentView!).compactMap { $0 as? NSDatePicker }
        guard dates.count == 2, window.makeFirstResponder(dates[0]) else {
            throw CocoaError(.coderInvalidValue)
        }
        model.generatePlan()
        try await wait { !model.isPlanning }
        try await Task.sleep(for: .seconds(1))
        try await wait { window.attachedSheet != nil }
        // A worker watchdog must still terminate the regression if the main run loop hangs.
        DispatchQueue.global().asyncAfter(deadline: .now() + 25) {
            FileHandle.standardError.write(Data("FAIL: modal import transition timed out\n".utf8))
            exit(2)
        }
        model.startImport()
        try await wait { !model.isImporting }
        guard let report = model.importReport, report.copiedCount == 80, report.state == .completed,
              window.attachedSheet != nil, dates.allSatisfy({ $0.isEnabled }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for file in report.files {
            let original = try Data(contentsOf: source.appendingPathComponent(file.sourceRelativePath))
            let copied = try Data(contentsOf: archive.appendingPathComponent(file.destinationRelativePath))
            guard original == copied else { throw CocoaError(.fileReadCorruptFile) }
        }
        let saved = try importer.journal.load(report.id)
        guard saved.state == .completed else { throw CocoaError(.fileReadCorruptFile) }
        model.isShowingPlan = false
        try await wait { window.attachedSheet == nil }
        guard window.makeFirstResponder(dates[0]) else { throw CocoaError(.coderInvalidValue) }
        window.orderOut(nil)
        print("PASS: focused date filter → modal review → 40 RAW + JPEG pairs copied and verified; sheet dismissed, focus restored, source bytes preserved")
    }
    @MainActor static func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<1000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw CocoaError(.coderInvalidValue)
    }
}
