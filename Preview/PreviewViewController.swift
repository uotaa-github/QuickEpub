import AppKit
import QuickEpubCore
import QuickLookUI
import UniformTypeIdentifiers

final class PreviewViewController: NSViewController, QLPreviewingController {
    private let coverView = PreviewImageView()
    private let filenameField = NSTextField(wrappingLabelWithString: "")
    private let authorField = NSTextField(wrappingLabelWithString: "")
    private let sizeField = NSTextField(labelWithString: "")
    private let statusField = NSTextField(wrappingLabelWithString: "")
    private var previewURL: URL?

    override func loadView() {
        preferredContentSize = NSSize(width: 480, height: 620)
        let view = NSView(frame: NSRect(origin: .zero, size: preferredContentSize))
        view.autoresizingMask = [.width, .height]
        self.view = view

        filenameField.font = .preferredFont(forTextStyle: .headline)
        authorField.textColor = .secondaryLabelColor
        sizeField.textColor = .secondaryLabelColor
        statusField.textColor = .secondaryLabelColor
        for field in [filenameField, authorField, sizeField, statusField] {
            field.alignment = .center
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        let button = NSButton(title: "ブックで開く", target: self, action: #selector(openInBooks))
        button.bezelStyle = .rounded
        let details = NSStackView(views: [filenameField, authorField, sizeField, button, statusField])
        details.orientation = .vertical
        details.alignment = .centerX
        details.spacing = 7

        let stack = NSStackView(views: [coverView, details])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -20),
            coverView.widthAnchor.constraint(equalTo: stack.widthAnchor),
            coverView.heightAnchor.constraint(greaterThanOrEqualToConstant: 45),
            details.widthAnchor.constraint(equalTo: stack.widthAnchor),
            filenameField.widthAnchor.constraint(equalTo: details.widthAnchor),
            authorField.widthAnchor.constraint(equalTo: details.widthAnchor),
            statusField.widthAnchor.constraint(equalTo: details.widthAnchor)
        ])
        coverView.setContentHuggingPriority(.defaultLow, for: .vertical)
        coverView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    }

    func preparePreviewOfFile(at url: URL) async throws {
        _ = view
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        let result = await Task.detached(priority: .userInitiated) {
            let metadata = EPUBMetadata(url: url)
            let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            return (metadata.author, metadata.cover, size)
        }.value
        try Task.checkCancellation()

        previewURL = url
        filenameField.stringValue = url.lastPathComponent
        authorField.stringValue = result.0.map { "作者：\($0)" } ?? ""
        authorField.isHidden = result.0 == nil
        sizeField.stringValue = result.2.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
        sizeField.isHidden = result.2 == nil
        statusField.isHidden = true

        if let data = result.1, let image = NSImage(data: data), image.isValid {
            coverView.imageScaling = .scaleProportionallyUpOrDown
            coverView.image = image
            coverView.setAccessibilityLabel("EPUBの表紙")
        } else {
            coverView.imageScaling = .scaleProportionallyDown
            coverView.image = epubDocumentIcon()
            coverView.setAccessibilityLabel("EPUB書類アイコン")
        }
    }

    private var booksURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iBooks")
    }

    private func epubDocumentIcon() -> NSImage {
        let icon = NSWorkspace.shared.icon(for: .epub)
        guard let resized = icon.copy() as? NSImage else { return icon }
        resized.size = NSSize(width: 128, height: 128)
        return resized
    }

    @objc private func openInBooks() {
        guard let url = previewURL else { return }
        guard let app = booksURL else {
            showStatus("ブックアプリが見つかりませんでした。")
            return
        }
        let hasAccess = url.startAccessingSecurityScopedResource()
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            if hasAccess { url.stopAccessingSecurityScopedResource() }
            if error != nil {
                DispatchQueue.main.async { self?.showStatus("ブックで開けませんでした。") }
            }
        }
    }

    private func showStatus(_ message: String) {
        statusField.stringValue = message
        statusField.isHidden = false
    }
}

private final class PreviewImageView: NSImageView {
    // The Quick Look window determines the available space, even for high-resolution covers.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
}
