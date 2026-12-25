import Foundation
import Network

public struct IncomingTransfer: Sendable {
    public var fileURL: URL
    public var fileName: String
    public var mimeType: String
    public var byteCount: Int64
    public var sha256: String
    public var peerName: String
}

public struct PairingPrompt: Sendable {
    public var connectionID: UUID
    public var deviceID: String
    public var deviceName: String
    public var platform: String
    public var pin: String
}

public final class PortalServer: @unchecked Sendable {
    public var onTransfer: ((IncomingTransfer) -> Void)?
    public var onPairingPrompt: ((PairingPrompt) -> Void)?
    public var onPeerCountChange: ((Int) -> Void)?
    public var onStatus: ((String) -> Void)?

    public private(set) var port: UInt16 = 0
    public private(set) var isRunning = false

    private let queue = DispatchQueue(label: "app.openportal.server")
    private var listener: NWListener?
    private var sessions: [UUID: ServerSession] = [:]
    private let pairingStore: PairingStore
    private let incomingDirectory: URL
    private var deviceName: String
    private var advertiseBonjour: Bool
    private var pendingApprovals: [UUID: ServerSession] = [:]

    public init(
        pairingStore: PairingStore,
        incomingDirectory: URL,
        deviceName: String,
        advertiseBonjour: Bool = true
    ) {
        self.pairingStore = pairingStore
        self.incomingDirectory = incomingDirectory
        self.deviceName = deviceName
        self.advertiseBonjour = advertiseBonjour
    }

    public func start() throws {
        try queue.sync {
            if isRunning { return }
            let parameters = NWParameters.tcp
            parameters.includePeerToPeer = true
            let listener = try NWListener(using: parameters)
            if advertiseBonjour {
                listener.service = NWListener.Service(name: deviceName, type: OpenPortalBonjour.serviceType)
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.port = listener.port?.rawValue ?? 0
                    self.onStatus?("Listening on port \(self.port)")
                case .failed(let error):
                    self.onStatus?("Listener failed: \(error.localizedDescription)")
                    self.stop()
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
            self.listener = listener
            self.isRunning = true
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.listener?.cancel()
            self.listener = nil
            for session in self.sessions.values {
                session.cancel()
            }
            self.sessions.removeAll()
            self.pendingApprovals.removeAll()
            self.isRunning = false
            self.onPeerCountChange?(0)
        }
    }

    public func approve(connectionID: UUID) {
        queue.async { [weak self] in
            self?.pendingApprovals[connectionID]?.approveLocally()
        }
    }

    public func reject(connectionID: UUID) {
        queue.async { [weak self] in
            self?.pendingApprovals[connectionID]?.rejectPairing(reason: "Rejected on Mac")
        }
    }

    public func updateDeviceName(_ name: String) {
        queue.async { [weak self] in
            self?.deviceName = name
        }
    }

    private func accept(_ connection: NWConnection) {
        let session = ServerSession(
            connection: connection,
            pairingStore: pairingStore,
            incomingDirectory: incomingDirectory,
            localName: deviceName,
            queue: queue
        )
        sessions[session.id] = session
        onPeerCountChange?(sessions.count)
        session.onPairingPrompt = { [weak self] prompt in
            self?.pendingApprovals[prompt.connectionID] = session
            self?.onPairingPrompt?(prompt)
        }
        session.onPaired = { [weak self] in
            self?.pendingApprovals[session.id] = nil
        }
        session.onTransfer = { [weak self] transfer in
            self?.onTransfer?(transfer)
        }
        session.onClose = { [weak self] in
            guard let self else { return }
            self.sessions[session.id] = nil
            self.pendingApprovals[session.id] = nil
            self.onPeerCountChange?(self.sessions.count)
        }
        session.start()
    }
}

private final class ServerSession: @unchecked Sendable {
    let id = UUID()
    var onPairingPrompt: ((PairingPrompt) -> Void)?
    var onPaired: (() -> Void)?
    var onTransfer: ((IncomingTransfer) -> Void)?
    var onClose: (() -> Void)?

    private let connection: NWConnection
    private let pairingStore: PairingStore
    private let incomingDirectory: URL
    private let localName: String
    private let queue: DispatchQueue
    private let parser = FrameParser()
    private var hello: HelloMessage?
    private var pin: String?
    private var trusted = false
    private var writer: ChunkedFileWriter?
    private var currentStart: FileStartMessage?
    private var closed = false

    init(
        connection: NWConnection,
        pairingStore: PairingStore,
        incomingDirectory: URL,
        localName: String,
        queue: DispatchQueue
    ) {
        self.connection = connection
        self.pairingStore = pairingStore
        self.incomingDirectory = incomingDirectory
        self.localName = localName
        self.queue = queue
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.close()
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive()
    }

    func cancel() {
        connection.cancel()
        close()
    }

    func approveLocally() {
        guard let hello else { return }
        finishPairing(hello: hello)
    }

    func rejectPairing(reason: String) {
        send(pairResult: PairResultMessage(accepted: false, reason: reason))
        connection.cancel()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                do {
                    let frames = try self.parser.append(data)
                    for frame in frames {
                        try self.handle(frame)
                    }
                } catch {
                    self.send(error: error.localizedDescription)
                    self.connection.cancel()
                    return
                }
            }
            if isComplete || error != nil {
                self.close()
                return
            }
            self.receive()
        }
    }

    private func handle(_ frame: Frame) throws {
        switch frame.type {
        case .hello:
            let hello = try MessageCodec.decode(HelloMessage.self, from: frame)
            self.hello = hello
            if pairingStore.device(id: hello.deviceID) != nil {
                send(frame: try MessageCodec.encode(PairOfferMessage(requiresPIN: false, deviceName: localName), type: .pairOffer))
            } else {
                let pin = PairingPIN.generate()
                self.pin = pin
                send(frame: try MessageCodec.encode(PairOfferMessage(requiresPIN: true, deviceName: localName), type: .pairOffer))
                onPairingPrompt?(
                    PairingPrompt(
                        connectionID: id,
                        deviceID: hello.deviceID,
                        deviceName: hello.deviceName,
                        platform: hello.platform,
                        pin: pin
                    )
                )
            }
        case .trustHello:
            let trust = try MessageCodec.decode(TrustHelloMessage.self, from: frame)
            if pairingStore.isTrusted(deviceID: trust.deviceID, token: trust.trustToken) {
                trusted = true
                send(pairResult: PairResultMessage(accepted: true, trustToken: trust.trustToken))
                onPaired?()
            } else {
                send(pairResult: PairResultMessage(accepted: false, reason: "Unknown trust token"))
            }
        case .pairSubmit:
            let submit = try MessageCodec.decode(PairSubmitMessage.self, from: frame)
            guard let hello, let pin else {
                throw OpenPortalError.protocolViolation("Pairing PIN was not issued.")
            }
            if PairingPIN.matches(submit.pin, expected: pin) {
                finishPairing(hello: hello)
            } else {
                send(pairResult: PairResultMessage(accepted: false, reason: "Invalid PIN"))
            }
        case .fileStart:
            try ensureTrusted()
            let start = try MessageCodec.decode(FileStartMessage.self, from: frame)
            currentStart = start
            let safeName = sanitize(start.fileName)
            let url = incomingDirectory.appendingPathComponent("\(start.transferID)-\(safeName)")
            writer = try ChunkedFileWriter(url: url, expectedSize: start.byteCount)
        case .fileChunk:
            try ensureTrusted()
            guard let writer else { throw OpenPortalError.protocolViolation("Chunk received before file start.") }
            try writer.append(frame.payload)
        case .fileEnd:
            try ensureTrusted()
            let end = try MessageCodec.decode(FileEndMessage.self, from: frame)
            guard let writer, let start = currentStart else {
                throw OpenPortalError.protocolViolation("File end received without an open transfer.")
            }
            do {
                let digest = try writer.finish(expectedSHA256: end.sha256)
                let transfer = IncomingTransfer(
                    fileURL: writer.url,
                    fileName: start.fileName,
                    mimeType: start.mimeType,
                    byteCount: writer.bytesWritten,
                    sha256: digest,
                    peerName: hello?.deviceName ?? "Peer"
                )
                send(frame: try MessageCodec.encode(FileAckMessage(transferID: start.transferID, ok: true), type: .fileAck))
                onTransfer?(transfer)
            } catch {
                writer.abort()
                send(frame: try MessageCodec.encode(FileAckMessage(transferID: start.transferID, ok: false, reason: error.localizedDescription), type: .fileAck))
            }
            self.writer = nil
            currentStart = nil
        case .ping:
            send(frame: Frame(type: .pong))
        case .pong, .pairOffer, .pairResult, .fileAck, .error:
            break
        }
    }

    private func finishPairing(hello: HelloMessage) {
        do {
            let record = try pairingStore.trust(id: hello.deviceID, name: hello.deviceName, platform: hello.platform)
            trusted = true
            send(pairResult: PairResultMessage(accepted: true, trustToken: record.trustToken))
            onPaired?()
        } catch {
            send(pairResult: PairResultMessage(accepted: false, reason: error.localizedDescription))
        }
    }

    private func ensureTrusted() throws {
        if !trusted {
            throw OpenPortalError.untrustedPeer
        }
    }

    private func send(pairResult: PairResultMessage) {
        if let frame = try? MessageCodec.encode(pairResult, type: .pairResult) {
            send(frame: frame)
        }
    }

    private func send(error: String) {
        if let frame = try? MessageCodec.encode(ErrorMessage(message: error), type: .error) {
            send(frame: frame)
        }
    }

    private func send(frame: Frame) {
        guard let data = try? FrameCodec.encode(frame) else { return }
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    private func close() {
        guard !closed else { return }
        closed = true
        writer?.abort()
        onClose?()
    }

    private func sanitize(_ name: String) -> String {
        let trimmed = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return trimmed.isEmpty ? "file" : trimmed
    }
}
