import Darwin
import Foundation
import OpenPortalCore

final class LocalIPCServer {
    var onRequest: ((LocalIPCRequest) -> LocalIPCResponse)?

    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?
    private let queue = DispatchQueue(label: "app.openportal.ipc")
    private var socketPath: String = ""

    func start() throws {
        let url = try AppPaths.ipcSocketURL()
        socketPath = url.path
        unlink(socketPath)
        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { throw OpenPortalError.ioFailure("IPC socket() failed") }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLength = MemoryLayout.size(ofValue: addr.sun_path)
        socketPath.withCString { cString in
            withUnsafeMutablePointer(to: &addr.sun_path) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: maxLength) { dest in
                    _ = strncpy(dest, cString, maxLength - 1)
                }
            }
        }
        let bindResult = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(listenFD, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0, listen(listenFD, 4) == 0 else {
            throw OpenPortalError.ioFailure("IPC bind/listen failed")
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: listenFD, queue: queue)
        source.setEventHandler { [weak self] in
            self?.acceptClient()
        }
        source.setCancelHandler { [weak self] in
            if let fd = self?.listenFD, fd >= 0 {
                close(fd)
            }
        }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
        listenFD = -1
        if !socketPath.isEmpty {
            unlink(socketPath)
        }
    }

    private func acceptClient() {
        let client = accept(listenFD, nil, nil)
        guard client >= 0 else { return }
        queue.async { [weak self] in
            self?.serve(client)
        }
    }

    private func serve(_ client: Int32) {
        defer { close(client) }
        var data = Data()
        var byte: UInt8 = 0
        while true {
            let n = read(client, &byte, 1)
            if n <= 0 { break }
            if byte == 0x0A { break }
            data.append(byte)
            if data.count > 16_384 { break }
        }
        let response: LocalIPCResponse
        if let request = try? LocalIPC.decodeRequest(data) {
            response = onRequest?(request) ?? LocalIPCResponse(ok: false, message: "No handler")
        } else {
            response = LocalIPCResponse(ok: false, message: "Bad IPC request")
        }
        if let payload = try? LocalIPC.encode(response) {
            payload.withUnsafeBytes { buffer in
                if let base = buffer.baseAddress {
                    _ = write(client, base, buffer.count)
                }
            }
        }
    }
}
