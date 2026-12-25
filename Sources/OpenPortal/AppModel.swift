import AppKit
import Combine
import Foundation
import SwiftUI
import OpenPortalCore
import ServiceManagement
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: AppSettings
    @Published var stackItems: [StackItem] = []
    @Published var pairedDevices: [PairedDevice] = []
    @Published var pairingPIN: String?
    @Published var pairingDeviceName: String?
    @Published var statusLine: String = "Idle"
    @Published var listenerPort: UInt16 = 0
    @Published var connectedPeers: Int = 0
    @Published var nowPlaying = NowPlayingState()
    @Published var battery = BatteryState()
    @Published var bluetoothDeviceName: String?
    @Published var ramReadout: String = MemoryFootprint.formattedResident()

    let settingsStore: SettingsStore
    let pairingStore: PairingStore
    let stackStore: StackStore

    private var server: PortalServer?
    private var portalAnimator: PortalAnimator?
    private var stackController: StackPanelController?
    private var islandController: IslandController?
    private var cornersOverlay: RoundedCornersOverlay?
    var nowPlayingMonitor: NowPlayingMonitor?
    private var batteryMonitor: BatteryMonitor?
    private var bluetoothMonitor: BluetoothMonitor?
    private var ipcServer: LocalIPCServer?
    private var settingsWindow: NSWindow?
    private var pendingPairingID: UUID?
    private var ramTimer: Timer?

    init() {
        let settingsURL = (try? AppPaths.settingsURL()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("openportal-settings.json")
        let pairingURL = (try? AppPaths.pairingURL()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("openportal-paired.json")
        let stackDir = (try? AppPaths.stackDirectory()) ?? FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortalStack", isDirectory: true)
        self.settingsStore = SettingsStore(fileURL: settingsURL)
        self.pairingStore = PairingStore(fileURL: pairingURL)
        self.stackStore = StackStore(directory: stackDir, cap: settingsStore.settings.stackCap)
        self.settings = settingsStore.settings
        self.stackItems = stackStore.items
        self.pairedDevices = pairingStore.all()
    }

    func start() {
        applyLaunchAtLogin()
        startIPC()
        applySettings()
        refreshRAM()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.applySettings()
        }
    }

    func shutdown() {
        server?.stop()
        ipcServer?.stop()
        portalAnimator?.tearDown()
        stackController?.tearDown()
        islandController?.tearDown()
        cornersOverlay?.tearDown()
        nowPlayingMonitor?.stop()
        batteryMonitor?.stop()
        bluetoothMonitor?.stop()
        stackStore.clear()
        try? FileManager.default.removeItem(at: AppPaths.incomingDirectory())
    }

    func openSettings() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsRootView(model: self))
            let window = NSWindow(contentViewController: hosting)
            window.title = "OpenPortal Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 760, height: 520))
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        do {
            try settingsStore.update(mutate)
            settings = settingsStore.settings
            applySettings()
        } catch {
            statusLine = error.localizedDescription
        }
    }

    func runDemoTransfer() {
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortal-Demo-\(UUID().uuidString).jpg")
            try SampleImage.writeDemoJPEG(to: url)
            try ingestLocalFile(url, displayName: "Portal Demo.jpg")
        } catch {
            statusLine = error.localizedDescription
        }
    }

    func ingestLocalFile(_ url: URL, displayName: String? = nil) throws {
        guard settings.portalEnabled else {
            throw OpenPortalError.protocolViolation("Portal is turned off.")
        }
        let item = try stackStore.ingest(
            fileAt: url,
            fileName: displayName ?? url.lastPathComponent,
            mimeType: MIMEType.guess(for: url)
        )
        stackItems = stackStore.items
        presentIncoming(item)
        if settings.hapticsEnabled {
            NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        }
    }

    func handleIncoming(_ transfer: IncomingTransfer) {
        do {
            try ingestLocalFile(transfer.fileURL, displayName: transfer.fileName)
            try? FileManager.default.removeItem(at: transfer.fileURL)
            statusLine = "Received \(transfer.fileName) from \(transfer.peerName)"
        } catch {
            statusLine = error.localizedDescription
        }
    }

    func clearStack() {
        stackStore.clear()
        stackItems = []
        stackController?.tearDown()
        stackController = nil
    }

    func removeItem(_ id: UUID) {
        stackStore.remove(id: id)
        stackItems = stackStore.items
        if stackItems.isEmpty {
            stackController?.tearDown()
            stackController = nil
        } else {
            stackController?.reload(items: stackItems, settings: settings)
        }
    }

    func approvePairing() {
        guard let pendingPairingID else { return }
        server?.approve(connectionID: pendingPairingID)
        pairingPIN = nil
        pairingDeviceName = nil
        self.pendingPairingID = nil
        pairedDevices = pairingStore.all()
        statusLine = "Device paired"
    }

    func rejectPairing() {
        guard let pendingPairingID else { return }
        server?.reject(connectionID: pendingPairingID)
        pairingPIN = nil
        pairingDeviceName = nil
        self.pendingPairingID = nil
        statusLine = "Pairing rejected"
    }

    func revoke(_ device: PairedDevice) {
        try? pairingStore.revoke(id: device.id)
        pairedDevices = pairingStore.all()
    }

    func refreshRAM() {
        ramReadout = MemoryFootprint.formattedResident()
    }

    func nowPlayingMonitorPlayPause() {
        nowPlayingMonitor?.playPause()
    }

    func nowPlayingMonitorNext() {
        nowPlayingMonitor?.next()
    }

    func nowPlayingMonitorPrevious() {
        nowPlayingMonitor?.previous()
    }

    func copyItem(_ item: StackItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([item.fileURL as NSURL])
        if let image = NSImage(contentsOf: item.fileURL) {
            pasteboard.writeObjects([image])
        }
    }

    func saveItem(_ item: StackItem, to directory: FileManager.SearchPathDirectory) {
        guard let folder = FileManager.default.urls(for: directory, in: .userDomainMask).first else { return }
        let destination = uniqueURL(folder.appendingPathComponent(item.fileName))
        try? FileManager.default.copyItem(at: item.fileURL, to: destination)
        statusLine = "Saved \(item.fileName)"
    }

    func previewItem(_ item: StackItem) {
        NSWorkspace.shared.open(item.fileURL)
    }

    private func presentIncoming(_ item: StackItem) {
        ensureStack()
        let animator = PortalAnimator()
        portalAnimator = animator
        animator.play(effect: settings.portalEffect, edge: settings.portalEdge, thumbnailURL: item.thumbnailURL) { [weak self] in
            guard let self else { return }
            self.portalAnimator = nil
            self.stackController?.reload(items: self.stackItems, settings: self.settings)
            self.stackController?.animateArrival(of: item.id)
        }
        stackController?.reload(items: stackItems, settings: settings)
    }

    private func ensureStack() {
        if stackController == nil {
            stackController = StackPanelController(model: self)
        }
        stackController?.reload(items: stackItems, settings: settings)
    }

    private func applySettings() {
        stackStore.setCap(settings.stackCap)
        stackItems = stackStore.items

        if settings.portalEnabled {
            startServerIfNeeded()
            if !stackItems.isEmpty {
                ensureStack()
            }
        } else {
            server?.stop()
            server = nil
            portalAnimator?.tearDown()
            portalAnimator = nil
            stackController?.tearDown()
            stackController = nil
            listenerPort = 0
        }

        if settings.islandEnabled {
            if islandController == nil {
                islandController = IslandController(model: self)
            }
            islandController?.apply(settings: settings, nowPlaying: nowPlaying, battery: battery, bluetoothName: bluetoothDeviceName)
        } else {
            islandController?.tearDown()
            islandController = nil
        }

        if settings.islandEnabled && settings.nowPlayingEnabled {
            if nowPlayingMonitor == nil {
                let monitor = NowPlayingMonitor()
                monitor.onChange = { [weak self] state in
                    Task { @MainActor in
                        self?.nowPlaying = state
                        self?.refreshIsland()
                    }
                }
                monitor.start()
                nowPlayingMonitor = monitor
            }
        } else {
            nowPlayingMonitor?.stop()
            nowPlayingMonitor = nil
            nowPlaying = NowPlayingState()
        }

        if settings.islandEnabled && settings.batteryEnabled {
            if batteryMonitor == nil {
                let monitor = BatteryMonitor()
                monitor.onChange = { [weak self] state in
                    Task { @MainActor in
                        self?.battery = state
                        self?.refreshIsland()
                    }
                }
                monitor.start()
                batteryMonitor = monitor
            }
        } else {
            batteryMonitor?.stop()
            batteryMonitor = nil
        }

        if settings.islandEnabled && settings.bluetoothEnabled {
            if bluetoothMonitor == nil {
                let monitor = BluetoothMonitor()
                monitor.onConnect = { [weak self] name in
                    Task { @MainActor in
                        self?.bluetoothDeviceName = name
                        self?.refreshIsland()
                    }
                }
                monitor.start()
                bluetoothMonitor = monitor
            }
        } else {
            bluetoothMonitor?.stop()
            bluetoothMonitor = nil
            bluetoothDeviceName = nil
        }

        if settings.roundedCornersEnabled {
            if cornersOverlay == nil {
                cornersOverlay = RoundedCornersOverlay()
            }
            cornersOverlay?.show()
        } else {
            cornersOverlay?.tearDown()
            cornersOverlay = nil
        }

        applyLaunchAtLogin()
        refreshIsland()
        refreshRAM()
        statusLine = settings.portalEnabled ? "Portal ready on the \(settings.portalEdge.rawValue) edge" : "Portal off"
    }

    private func refreshIsland() {
        islandController?.apply(settings: settings, nowPlaying: nowPlaying, battery: battery, bluetoothName: bluetoothDeviceName)
    }

    private func startServerIfNeeded() {
        if server != nil { return }
        do {
            let incoming = try AppPaths.incomingDirectory()
            let server = PortalServer(
                pairingStore: pairingStore,
                incomingDirectory: incoming,
                deviceName: settings.deviceName,
                advertiseBonjour: true
            )
            server.onTransfer = { [weak self] transfer in
                Task { @MainActor in
                    self?.handleIncoming(transfer)
                }
            }
            server.onPairingPrompt = { [weak self] prompt in
                Task { @MainActor in
                    self?.pendingPairingID = prompt.connectionID
                    self?.pairingPIN = prompt.pin
                    self?.pairingDeviceName = prompt.deviceName
                    self?.statusLine = "Pairing request from \(prompt.deviceName)"
                    self?.presentPairingAlert(prompt)
                }
            }
            server.onPeerCountChange = { [weak self] count in
                Task { @MainActor in
                    self?.connectedPeers = count
                    self?.pairedDevices = self?.pairingStore.all() ?? []
                }
            }
            server.onStatus = { [weak self] message in
                Task { @MainActor in
                    self?.statusLine = message
                    self?.listenerPort = server.port
                }
            }
            try server.start()
            self.server = server
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.listenerPort = server.port
            }
        } catch {
            statusLine = error.localizedDescription
        }
    }

    private func presentPairingAlert(_ prompt: PairingPrompt) {
        let alert = NSAlert()
        alert.messageText = "Pair \(prompt.deviceName)?"
        alert.informativeText = "Enter PIN \(prompt.pin) on the iPhone, or approve here."
        alert.addButton(withTitle: "Approve")
        alert.addButton(withTitle: "Reject")
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            approvePairing()
        } else {
            rejectPairing()
        }
    }

    private func startIPC() {
        let server = LocalIPCServer()
        server.onRequest = { [weak self] request in
            guard let self else { return LocalIPCResponse(ok: false, message: "App unavailable") }
            return self.handleIPC(request)
        }
        do {
            try server.start()
            ipcServer = server
        } catch {
            statusLine = "IPC unavailable: \(error.localizedDescription)"
        }
    }

    private func handleIPC(_ request: LocalIPCRequest) -> LocalIPCResponse {
        if Thread.isMainThread {
            return handleIPCOnMain(request)
        }
        var response = LocalIPCResponse(ok: false, message: "Timed out")
        DispatchQueue.main.sync {
            response = self.handleIPCOnMain(request)
        }
        return response
    }

    private func handleIPCOnMain(_ request: LocalIPCRequest) -> LocalIPCResponse {
        switch request.command {
        case "demo":
            runDemoTransfer()
            return LocalIPCResponse(ok: true, message: "Demo transfer started")
        case "send":
            guard let path = request.path else {
                return LocalIPCResponse(ok: false, message: "Missing path")
            }
            do {
                try ingestLocalFile(URL(fileURLWithPath: path))
                return LocalIPCResponse(ok: true, message: "Sent \(URL(fileURLWithPath: path).lastPathComponent)")
            } catch {
                return LocalIPCResponse(ok: false, message: error.localizedDescription)
            }
        case "clear":
            clearStack()
            return LocalIPCResponse(ok: true, message: "Stack cleared")
        default:
            return LocalIPCResponse(ok: false, message: "Unknown command")
        }
    }

    private func applyLaunchAtLogin() {
        do {
            if settings.launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Ad-hoc local builds may not be eligible; ignore.
        }
    }

    private func uniqueURL(_ url: URL) -> URL {
        if !FileManager.default.fileExists(atPath: url.path) { return url }
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var index = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            let candidate = url.deletingLastPathComponent().appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            index += 1
        }
    }
}
