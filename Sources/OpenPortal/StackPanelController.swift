import AppKit
import OpenPortalCore
import Quartz

final class StackPanelController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    private weak var model: AppModel?
    private var panel: NSPanel?
    private var stackView: StackHostView?
    private var previewItem: StackItem?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    func reload(items: [StackItem], settings: AppSettings) {
        guard let screen = NSScreen.main else { return }
        let layout = PortalLayout(edge: settings.portalEdge, screenFrame: screen.frame, visibleFrame: screen.visibleFrame)
        let frame = layout.stackPanelFrame
        if panel == nil {
            let panel = ClickThroughPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            let host = StackHostView(frame: CGRect(origin: .zero, size: frame.size))
            host.controller = self
            panel.contentView = host
            self.panel = panel
            self.stackView = host
        }
        panel?.setFrame(frame, display: true)
        stackView?.frame = CGRect(origin: .zero, size: frame.size)
        stackView?.layoutItems(items, layout: layout)
        if items.isEmpty {
            panel?.orderOut(nil)
        } else {
            panel?.orderFrontRegardless()
        }
    }

    func animateArrival(of id: UUID) {
        stackView?.pop(id: id)
    }

    func tearDown() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        stackView = nil
        previewItem = nil
    }

    func handleAction(_ action: StackAction, item: StackItem?) {
        if action == .preview, let item {
            previewItem = item
            QLPreviewPanel.shared()?.makeKeyAndOrderFront(nil)
            return
        }
        Task { @MainActor in
            guard let model else { return }
            switch action {
            case .preview:
                break
            case .copy:
                if let item { model.copyItem(item) }
            case .saveDownloads:
                if let item { model.saveItem(item, to: .downloadsDirectory) }
            case .saveDesktop:
                if let item { model.saveItem(item, to: .desktopDirectory) }
            case .remove:
                if let item { model.removeItem(item.id) }
            case .clear:
                model.clearStack()
            }
        }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewItem == nil ? 0 : 1
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        previewItem?.fileURL as NSURL?
    }
}

enum StackAction {
    case preview, copy, saveDownloads, saveDesktop, remove, clear
}

final class ClickThroughPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class StackHostView: NSView {
    weak var controller: StackPanelController?
    private var thumbs: [UUID: ThumbnailView] = [:]

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        if hit === self { return nil }
        return hit
    }

    func layoutItems(_ items: [StackItem], layout: PortalLayout) {
        let ids = Set(items.map(\.id))
        for (id, view) in thumbs where !ids.contains(id) {
            view.removeFromSuperview()
            thumbs[id] = nil
        }
        for (index, item) in items.enumerated() {
            let frame = layout.slotFrame(index: index, panelFrame: bounds)
            let view = thumbs[item.id] ?? ThumbnailView(item: item)
            view.item = item
            view.controller = controller
            view.frame = frame
            if view.superview == nil {
                addSubview(view)
            }
            thumbs[item.id] = view
        }
    }

    func pop(id: UUID) {
        guard let view = thumbs[id] else { return }
        view.wantsLayer = true
        let animation = CABasicAnimation(keyPath: "transform.scale")
        animation.fromValue = 0.4
        animation.toValue = 1
        animation.duration = 0.28
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        view.layer?.add(animation, forKey: "pop")
    }
}

final class ThumbnailView: NSView, NSDraggingSource {
    var item: StackItem
    weak var controller: StackPanelController?
    private let imageView = NSImageView()

    init(item: StackItem) {
        self.item = item
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
        imageView.imageScaling = .scaleAxesIndependently
        imageView.image = NSImage(contentsOf: item.thumbnailURL)
        addSubview(imageView)
        let menu = NSMenu()
        menu.addItem(withTitle: "Quick Look", action: #selector(preview), keyEquivalent: "")
        menu.addItem(withTitle: "Copy", action: #selector(copyItem), keyEquivalent: "")
        menu.addItem(withTitle: "Save to Downloads", action: #selector(saveDownloads), keyEquivalent: "")
        menu.addItem(withTitle: "Save to Desktop", action: #selector(saveDesktop), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "Remove", action: #selector(removeItem), keyEquivalent: "")
        menu.addItem(withTitle: "Clear Stack", action: #selector(clearStack), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        self.menu = menu
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        imageView.frame = bounds
        imageView.image = NSImage(contentsOf: item.thumbnailURL)
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            controller?.handleAction(.preview, item: item)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let pasteboardItem = NSPasteboardItem()
        pasteboardItem.setString(item.fileURL.absoluteString, forType: .fileURL)
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
        draggingItem.setDraggingFrame(bounds, contents: imageView.image)
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }

    @objc private func preview() { controller?.handleAction(.preview, item: item) }
    @objc private func copyItem() { controller?.handleAction(.copy, item: item) }
    @objc private func saveDownloads() { controller?.handleAction(.saveDownloads, item: item) }
    @objc private func saveDesktop() { controller?.handleAction(.saveDesktop, item: item) }
    @objc private func removeItem() { controller?.handleAction(.remove, item: item) }
    @objc private func clearStack() { controller?.handleAction(.clear, item: item) }
}
