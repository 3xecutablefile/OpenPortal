import Foundation

public struct TransferStateMachine: Equatable, Sendable {
    public private(set) var progress: TransferProgress

    public init(progress: TransferProgress = TransferProgress()) {
        self.progress = progress
    }

    public mutating func startDiscovery() {
        progress = TransferProgress(phase: .discovering)
    }

    public mutating func connect(fileName: String = "", totalBytes: Int64 = 0) {
        progress = TransferProgress(phase: .connecting, totalBytes: totalBytes, fileName: fileName)
    }

    public mutating func beginPairing() {
        progress.phase = .pairing
        progress.errorMessage = nil
    }

    public mutating func beginTransfer(fileName: String, totalBytes: Int64) {
        progress = TransferProgress(phase: .transferring, bytesTransferred: 0, totalBytes: totalBytes, fileName: fileName)
    }

    public mutating func advance(bytes: Int64) {
        guard progress.phase == .transferring else { return }
        progress.bytesTransferred = min(progress.totalBytes, progress.bytesTransferred + max(0, bytes))
    }

    public mutating func beginVerification() {
        progress.phase = .verifying
    }

    public mutating func complete() {
        progress.phase = .completed
        progress.bytesTransferred = progress.totalBytes
        progress.errorMessage = nil
    }

    public mutating func fail(_ message: String) {
        progress.phase = .failed
        progress.errorMessage = message
    }

    public mutating func cancel() {
        progress.phase = .cancelled
        progress.errorMessage = OpenPortalError.cancelled.localizedDescription
    }

    public mutating func reset() {
        progress = TransferProgress()
    }

    public var isTerminal: Bool {
        switch progress.phase {
        case .completed, .failed, .cancelled:
            return true
        default:
            return false
        }
    }
}
