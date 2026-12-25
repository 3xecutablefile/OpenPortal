import Darwin
import Foundation
import OpenPortalCore

@main
enum OpenPortalCLI {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            exit(1)
        }

        do {
            switch command {
            case "demo":
                try send(LocalIPCRequest(command: "demo"))
            case "send":
                guard args.count >= 2 else {
                    fputs("send requires a file path\n", stderr)
                    exit(1)
                }
                let path = URL(fileURLWithPath: args[1]).standardizedFileURL.path
                try send(LocalIPCRequest(command: "send", path: path))
            case "clear":
                try send(LocalIPCRequest(command: "clear"))
            case "help", "--help", "-h":
                printUsage()
            default:
                fputs("Unknown command: \(command)\n", stderr)
                printUsage()
                exit(1)
            }
        } catch {
            fputs("OpenPortalCLI error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func send(_ request: LocalIPCRequest) throws {
        let socketURL = try AppPaths.ipcSocketURL()
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw OpenPortalError.ioFailure("Could not create IPC socket.") }
        defer { close(fd) }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let path = socketURL.path
        let maxLength = MemoryLayout.size(ofValue: addr.sun_path)
        guard path.utf8.count < maxLength else {
            throw OpenPortalError.ioFailure("IPC socket path is too long.")
        }
        path.withCString { cString in
            withUnsafeMutablePointer(to: &addr.sun_path) { pointer in
                pointer.withMemoryRebound(to: CChar.self, capacity: maxLength) { dest in
                    _ = strncpy(dest, cString, maxLength - 1)
                }
            }
        }

        let connectResult = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard connectResult == 0 else {
            throw OpenPortalError.ioFailure("OpenPortal is not running. Launch the Mac app first.")
        }

        let payload = try LocalIPC.encode(request)
        try payload.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return }
            let written = Darwin.write(fd, base, buffer.count)
            if written < 0 {
                throw OpenPortalError.ioFailure("Failed to write IPC request.")
            }
        }

        var response = Data()
        var byte: UInt8 = 0
        while true {
            let n = Darwin.read(fd, &byte, 1)
            if n <= 0 { break }
            if byte == 0x0A { break }
            response.append(byte)
        }
        if let decoded = try? JSONDecoder().decode(LocalIPCResponse.self, from: response) {
            print(decoded.message)
            if !decoded.ok { exit(1) }
        } else {
            print("Sent \(request.command)")
        }
    }

    private static func printUsage() {
        print("""
        OpenPortalCLI — local trigger for the OpenPortal Mac app

        Usage:
          OpenPortalCLI demo
          OpenPortalCLI send /path/to/file
          OpenPortalCLI clear
        """)
    }
}
