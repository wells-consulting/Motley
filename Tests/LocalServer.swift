//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

#if canImport(Network)

    import Foundation
    import Network
    import Synchronization

    /// A small HTTP server on 127.0.0.1.
///
/// `downloadToFile` only works with the session Labrador creates, so a
/// `URLProtocol` stub can't get in front of it. The paths are:
///
/// - `/status/404`: that status, with a short body
/// - `/large/500`: that status, with a body of more than 64KB
/// - `/resume`: half the body and then nothing, or the rest for a `Range`
///   request
final class LocalServer: Sendable {

    static let resumeBody = Data((0..<400_000).map { UInt8($0 % 251) })

    /// The leading "a" puts every "é" across an even byte boundary, so cutting
    /// the body at a round size splits a character.
    static let largeBody = Data(("a" + String(repeating: "é", count: 100_000)).utf8)

    private let listener: NWListener

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
    }

    /// Starts listening and returns the server's URL.
    func start() async throws -> URL {
        // Network needs a queue, there's no async version on macOS 15
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            Self.read(connection, Data())
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            let isResumed = Mutex(false)

            @Sendable
            func resume(_ result: Result<Void, any Error>) {
                let isFirst = isResumed.withLock { value in
                    defer { value = true }
                    return !value
                }
                if isFirst { continuation.resume(with: result) }
            }

            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: resume(.success(()))
                case let .failed(error): resume(.failure(error))
                default: break
                }
            }
            listener.start(queue: .global())
        }

        return URL(string: "http://127.0.0.1:\(listener.port!.rawValue)")!
    }

    func stop() {
        listener.cancel()
    }

    private static func read(_ connection: NWConnection, _ previous: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
            let received = previous + (data ?? Data())

            guard let end = received.range(of: Data("\r\n\r\n".utf8)) else {
                if isComplete || error != nil {
                    connection.cancel()
                } else {
                    read(connection, received)
                }
                return
            }

            let head = String(decoding: received[..<end.lowerBound], as: UTF8.self)
            respond(to: head, on: connection)
        }
    }

    private static func respond(to head: String, on connection: NWConnection) {
        let path = head.split(separator: " ")[1].split(separator: "/")
        let status = path.last.flatMap { Int($0) } ?? 200

        switch path.first {
        case "large":
            send(status, largeBody, on: connection)
        case "resume":
            sendResumable(head, on: connection)
        default:
            send(status, Data("Body for \(status)".utf8), on: connection)
        }
    }

    private static func sendResumable(_ head: String, on connection: NWConnection) {
        let headers = ["ETag: \"motley\"", "Accept-Ranges: bytes"]
        let total = resumeBody.count

        // A line like "Range: bytes=200000-"
        let range = head.split(separator: "\r\n").first { $0.lowercased().hasPrefix("range:") }
        guard let range, let start = range.split(whereSeparator: { "=-".contains($0) }).last.flatMap({ Int($0) }) else {
            // Leave the connection open, so the download waits for the rest
            let half = Data(resumeBody.prefix(total / 2))
            send(200, half, length: total, headers: headers, closes: false, on: connection)
            return
        }

        let rest = Data(resumeBody.dropFirst(start))
        send(206, rest, headers: headers + ["Content-Range: bytes \(start)-\(total - 1)/\(total)"], on: connection)
    }

    private static func send(
        _ status: Int,
        _ body: Data,
        length: Int? = nil,
        headers: [String] = [],
        closes: Bool = true,
        on connection: NWConnection,
    ) {
        let lines =
            ["HTTP/1.1 \(status) Status", "Content-Length: \(length ?? body.count)", "Connection: close"] + headers
        let head = lines.joined(separator: "\r\n") + "\r\n\r\n"

        connection.send(
            content: Data(head.utf8) + body,
            completion: .contentProcessed { _ in
                if closes { connection.cancel() }
            },
        )
    }
}

#endif
