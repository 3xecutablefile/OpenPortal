import Foundation
import Network
import OpenPortalCore
import Photos
import UIKit

@MainActor
final class CompanionModel: ObservableObject {
    @Published var macs: [DiscoveredMac] = []
    @Published var selectedMacID: String?
    @Published var status: String = "Looking for a Mac…"
    @Published var pin: String = ""
    @Published var needsPIN = false
    @Published var isSending = false
    @Published var assets: [PHAsset] = []

    private let browser = PortalBrowser()
    private var client: PortalClient?
    private let deviceID: String
    private var trustByMac: [String: String]

    init() {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: "deviceID") {
            deviceID = existing
        } else {
            let fresh = UUID().uuidString
            defaults.set(fresh, forKey: "deviceID")
            deviceID = fresh
        }
        trustByMac = defaults.dictionary(forKey: "trustByMac") as? [String: String] ?? [:]
    }

    func start() {
        requestPhotos()
        browser.onUpdate = { [weak self] macs, _ in
            Task { @MainActor in
                self?.macs = macs
                if self?.selectedMacID == nil {
                    self?.selectedMacID = macs.first?.id
                }
                self?.status = macs.isEmpty ? "No Mac found. Open OpenPortal on your Mac." : "Found \(macs.count) Mac\(macs.count == 1 ? "" : "s")"
            }
        }
        browser.start()
    }

    func stop() {
        browser.stop()
        client?.disconnect()
    }

    func sendAsset(_ asset: PHAsset) {
        Task { await sendAssetAsync(asset) }
    }

    func sendFile(url: URL) {
        Task { await sendFileAsync(url) }
    }

    func submitPIN() {
        Task {
            do {
                try await client?.submitPIN(pin)
                persistTrust()
                needsPIN = false
                status = "Paired with \(client?.currentRemoteName ?? "Mac")"
            } catch {
                status = error.localizedDescription
            }
        }
    }

    func approveWait() {
        Task {
            do {
                try await client?.waitForRemoteApproval()
                persistTrust()
                needsPIN = false
                status = "Paired"
            } catch {
                status = error.localizedDescription
            }
        }
    }

    private func sendAssetAsync(_ asset: PHAsset) async {
        do {
            let url = try await export(asset)
            await sendFileAsync(url)
        } catch {
            status = error.localizedDescription
        }
    }

    private func sendFileAsync(_ url: URL) async {
        guard let macID = selectedMacID, let endpoint = browser.endpoint(id: macID) else {
            status = "Choose a Mac first."
            return
        }
        isSending = true
        defer { isSending = false }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        do {
            let token = trustByMac[macID]
            let client = PortalClient(
                hello: HelloMessage(deviceID: deviceID, deviceName: UIDevice.current.name, platform: "iOS"),
                trustToken: token
            )
            client.onProgress = { [weak self] progress in
                Task { @MainActor in
                    self?.status = "\(progress.phase.rawValue) \(Int(progress.fraction * 100))%"
                }
            }
            self.client = client
            try await client.connect(endpoint: endpoint)
            if client.needsPairing {
                needsPIN = true
                status = "Enter the 4-digit PIN shown on your Mac, or approve on the Mac."
                return
            }
            persistTrust()
            try await client.sendFile(at: url)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            status = "Sent \(url.lastPathComponent)"
        } catch {
            status = error.localizedDescription
        }
    }

    private func persistTrust() {
        guard let macID = selectedMacID, let token = client?.currentTrustToken else { return }
        trustByMac[macID] = token
        UserDefaults.standard.set(trustByMac, forKey: "trustByMac")
    }

    private func requestPhotos() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            guard status == .authorized || status == .limited else { return }
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.fetchLimit = 120
            let result = PHAsset.fetchAssets(with: .image, options: options)
            var items: [PHAsset] = []
            result.enumerateObjects { asset, _, _ in
                items.append(asset)
            }
            Task { @MainActor in
                self?.assets = items
            }
        }
    }

    private func export(_ asset: PHAsset) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            options.version = .current
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, uti, _, _ in
                guard let data else {
                    continuation.resume(throwing: OpenPortalError.ioFailure("Could not read photo."))
                    return
                }
                let ext = (uti as String?)?.contains("png") == true ? "png" : "jpg"
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortal-\(UUID().uuidString).\(ext)")
                do {
                    try data.write(to: url)
                    continuation.resume(returning: url)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
