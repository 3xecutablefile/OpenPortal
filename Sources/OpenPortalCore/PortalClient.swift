import Foundation
import Network

public final class PortalClient: @unchecked Sendable {
    public var onProgress: ((TransferProgress) -> Void)?
    public var onPairingRequired: ((String) -> Void)?

    private let queue = DispatchQueue(label: "app.openportal.client")
    private var connection: NWConnection?
    private let parser = FrameParser()
    private var hello: HelloMessage
    private var trustToken: String?
    private var machine = TransferStateMachine()
    private var continuation: CheckedContinuation<Void, Error>?
    private var ackContinuation: CheckedContinuation<FileAckMessage, Error>?
    private var pairResultContinuation: CheckedContinuation<PairResultMessage, Error>?
    private var pairOfferContinuation: CheckedContinuation<PairOfferMessage, Error>?
    private var remoteName = "Mac"
    public private(set) var needsPairing = false

    public init(hello: HelloMessage, trustToken: String? = nil) {
        self.hello = hello
        self.trustToken = trustToken
    }

    public func connect(host: String, port: UInt16) async throws {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw OpenPortalError.protocolViolation("Invalid port")
        }
        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(host), port: nwPort)
        try await connect(endpoint: endpoint)
    }

    public func connect(endpoint: NWEndpoint) async throws {
        machine.connect()
        publish()
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let connection = NWConnection(to: endpoint, using: parameters)
        self.connection = connection
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            connection.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.continuation?.resume()
                    self.continuation = nil
                    self.receive()
                case .failed(let error):
                    self.continuation?.resume(throwing: error)
                    self.continuation = nil
                    self.fail(error)
                case .cancelled:
                    if self.continuation != nil {
                        self.continuation?.resume(throwing: OpenPortalError.cancelled)
                        self.continuation = nil
                    }
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
        try await handshake()
    }

    public func submitPIN(_ pin: String) async throws {
        try await send(MessageCodec.encode(PairSubmitMessage(pin: pin), type: .pairSubmit))
        let result = try await waitForPairResult()
        try accept(result)
    }

    public func waitForRemoteApproval() async throws {
        let result = try await waitForPairResult()
        try accept(result)
    }

    public func sendFile(at url: URL) async throws {
        let values = try url.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values.fileSize ?? 0)
        let start = FileStartMessage(fileName: url.lastPathComponent, mimeType: MIMEType.guess(for: url), byteCount: size)
        machine.beginTransfer(fileName: start.fileName, totalBytes: size)
        publish()
        try await send(MessageCodec.encode(start, type: .fileStart))
        let streamed = try ChunkedFileIO.stream(file: url) { chunk in
            let frame = Frame(type: .fileChunk, payload: chunk)
            let data = try FrameCodec.encode(frame)
            let semaphore = DispatchSemaphore(value: 0)
            var sendError: Error?
            self.connection?.send(content: data, completion: .contentProcessed { error in
                sendError = error
                semaphore.signal()
            })
            semaphore.wait()
            if let sendError { throw sendError }
            self.machine.advance(bytes: Int64(chunk.count))
            self.publish()
        }
        machine.beginVerification()
        publish()
        try await send(MessageCodec.encode(FileEndMessage(transferID: start.transferID, sha256: streamed.sha256), type: .fileEnd))
        let ack = try await waitForAck()
        if ack.ok {
            machine.complete()
            publish()
        } else {
            let message = ack.reason ?? "Transfer rejected"
            machine.fail(message)
            publish()
            throw OpenPortalError.protocolViolation(message)
        }
    }

    public func disconnect() {
        connection?.cancel()
        connection = nil
    }

    public var currentTrustToken: String? { trustToken }
    public var currentRemoteName: String { remoteName }

    private func handshake() async throws {
        try await send(MessageCodec.encode(hello, type: .hello))
        let offer = try await waitForPairOffer()
        remoteName = offer.deviceName
        if let trustToken, !offer.requiresPIN {
            try await send(MessageCodec.encode(TrustHelloMessage(deviceID: hello.deviceID, trustToken: trustToken), type: .trustHello))
            try accept(try await waitForPairResult())
            return
        }
        needsPairing = true
        machine.beginPairing()
        publish()
        onPairingRequired?(remoteName)
    }

    private func accept(_ result: PairResultMessage) throws {
        guard result.accepted, let token = result.trustToken else {
            throw OpenPortalError.pairingRejected
        }
        trustToken = token
        needsPairing = false
        machine.connect()
        publish()
    }

    private func waitForPairOffer() async throws -> PairOfferMessage {
        try await withCheckedThrowingContinuation { continuation in
            self.pairOfferContinuation = continuation
        }
    }

    private func waitForPairResult() async throws -> PairResultMessage {
        try await withCheckedThrowingContinuation { continuation in
            self.pairResultContinuation = continuation
        }
    }

    private func waitForAck() async throws -> FileAckMessage {
        try await withCheckedThrowingContinuation { continuation in
            self.ackContinuation = continuation
        }
    }

    private func send(_ frame: Frame) async throws {
        let data = try FrameCodec.encode(frame)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection?.send(content: data, completion: .contentProcessed { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            })
        }
    }

    private func receive() {
        connection?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                do {
                    let frames = try self.parser.append(data)
                    for frame in frames {
                        try self.handle(frame)
                    }
                } catch {
                    self.fail(error)
                    return
                }
            }
            if isComplete || error != nil {
                return
            }
            self.receive()
        }
    }

    private func handle(_ frame: Frame) throws {
        switch frame.type {
        case .pairOffer:
            let offer = try MessageCodec.decode(PairOfferMessage.self, from: frame)
            remoteName = offer.deviceName
            pairOfferContinuation?.resume(returning: offer)
            pairOfferContinuation = nil
        case .pairResult:
            let result = try MessageCodec.decode(PairResultMessage.self, from: frame)
            pairResultContinuation?.resume(returning: result)
            pairResultContinuation = nil
        case .fileAck:
            let ack = try MessageCodec.decode(FileAckMessage.self, from: frame)
            ackContinuation?.resume(returning: ack)
            ackContinuation = nil
        case .error:
            let message = try MessageCodec.decode(ErrorMessage.self, from: frame)
            fail(OpenPortalError.protocolViolation(message.message))
        case .pong:
            break
        default:
            break
        }
    }

    private func publish() {
        onProgress?(machine.progress)
    }

    private func fail(_ error: Error) {
        machine.fail(error.localizedDescription)
        publish()
        pairOfferContinuation?.resume(throwing: error)
        pairOfferContinuation = nil
        pairResultContinuation?.resume(throwing: error)
        pairResultContinuation = nil
        ackContinuation?.resume(throwing: error)
        ackContinuation = nil
        continuation?.resume(throwing: error)
        continuation = nil
    }
}
