//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif
import Motley
import Testing

// The time limit cancels a test, which ends the stream it's reading.
@Suite("Labrador Transfers", .timeLimit(.minutes(1)))
struct LabradorTransferTests {

    /// How a transfer ended. A stream should have exactly one of these.
    private enum Ending {
        case completed(Data)
        case failed(any Error)
        case cancelled

        var data: Data? {
            if case let .completed(data) = self { data } else { nil }
        }

        var error: LabradorError? {
            if case let .failed(error) = self { error as? LabradorError } else { nil }
        }
    }

    private func url(_ status: Int) -> URL {
        URL(string: "https://test.myapi.internal/\(status)")!
    }

    // MARK: - Reading Streams

    private func upload(_ status: Int) async -> [Ending] {
        var endings: [Ending] = []
        for await event in await StatusURLProtocol.makeClient().upload(url(status), data: Data("scan".utf8)) {
            switch event {
            case .progress: break
            case let .completed(data): endings.append(.completed(data))
            case let .failed(error): endings.append(.failed(error))
            }
        }
        return endings
    }

    private func downloadInMemory(_ status: Int) async -> [Ending] {
        var endings: [Ending] = []
        for await event in await StatusURLProtocol.makeClient().downloadInMemory(url(status)) {
            switch event {
            case .progress: break
            case let .completed(data): endings.append(.completed(data))
            case let .failed(error): endings.append(.failed(error))
            }
        }
        return endings
    }

    private func endings(of transfer: Labrador.FileDownloadTransfer) async throws -> [Ending] {
        var endings: [Ending] = []
        for await event in transfer.events {
            switch event {
            case .progress: break
            case let .completed(tempFileURL):
                endings.append(.completed(try Data(contentsOf: tempFileURL)))
                try FileManager.default.removeItem(at: tempFileURL)
            case .cancelled: endings.append(.cancelled)
            case let .failed(error): endings.append(.failed(error))
            }
        }
        return endings
    }

    #if canImport(Network)
        private func downloadToFile(_ path: String) async throws -> [Ending] {
            let server = try LocalServer()
            defer { server.stop() }
            let request = URLRequest(url: try await server.start().appending(path: path))
            return try await endings(of: Labrador().downloadToFile(request))
        }
    #endif

    /// The error a normal request throws for this status.
    private func requestError(_ status: Int) async throws -> LabradorError {
        try await #require(throws: LabradorError.self) {
            try await StatusURLProtocol.makeClient().data(from: URLRequest(url: url(status)))
        }
    }

    /// Checks for one failure that matches what a normal request throws.
    private func expectFailure(_ endings: [Ending], _ status: Int) async throws {
        try #require(endings.count == 1)
        let error = try #require(endings[0].error, "ended with \(endings[0])")
        let expected = try await requestError(status)

        #expect(error.httpURLResponse?.statusCode == status)
        #expect(error.statusCode == expected.statusCode)
        #expect(error.summary == expected.summary)
        #expect(error.details == expected.details)
        #expect(error.responseData == expected.responseData)
        #expect(error.responseBody == expected.responseBody)
        #expect(error.errorKind == expected.errorKind)
        #expect(error.urlRequest != nil)
    }

    // MARK: - Tests

    @Test("A 2xx upload completes with the body", arguments: [200, 206])
    func uploadCompletes(status: Int) async throws {
        let endings = await upload(status)
        #expect(endings.count == 1)
        #expect(endings.first?.data == Data("Body for \(status)".utf8))
    }

    // 520 is Cloudflare's, and StatusCode has no case for it
    @Test("An upload fails on a bad status", arguments: [404, 500, 520])
    func uploadFails(status: Int) async throws {
        try await expectFailure(await upload(status), status)
    }

    @Test("A 2xx in-memory download completes with the body", arguments: [200, 206])
    func downloadInMemoryCompletes(status: Int) async throws {
        let endings = await downloadInMemory(status)
        #expect(endings.count == 1)
        #expect(endings.first?.data == Data("Body for \(status)".utf8))
    }

    @Test("An in-memory download fails on a bad status", arguments: [404, 500, 520])
    func downloadInMemoryFails(status: Int) async throws {
        try await expectFailure(await downloadInMemory(status), status)
    }

    #if canImport(Network)
        @Test("A 2xx file download completes with the body", arguments: [200, 206])
        func downloadToFileCompletes(status: Int) async throws {
            let endings = try await downloadToFile("status/\(status)")
            #expect(endings.count == 1)
            #expect(endings.first?.data == Data("Body for \(status)".utf8))
        }

        @Test("A file download fails on a bad status", arguments: [404, 500, 520])
        func downloadToFileFails(status: Int) async throws {
            try await expectFailure(try await downloadToFile("status/\(status)"), status)
        }

        @Test("A failed file download keeps only the start of a large body")
        func downloadToFileLargeError() async throws {
            let endings = try await downloadToFile("large/500")
            #expect(endings.count == 1)
            let error = try #require(endings.first?.error)
            let data = try #require(error.responseData)

            #expect(error.statusCode == .internalServerError)
            #expect(data.count <= 65_536)
            #expect(LocalServer.largeBody.starts(with: data))
            #expect(error.responseBody?.count == 2000)
        }

        @Test("A resumed file download completes on a 206")
        func downloadToFileResumes() async throws {
            let server = try LocalServer()
            defer { server.stop() }
            let request = URLRequest(url: try await server.start().appending(path: "resume"))
            let client = Labrador()

            // Cancel once some of the first half is on disk
            let first = await client.downloadToFile(request, progressThrottleInterval: 0)
            for await event in first.events {
                if case .progress = event { break }
            }
            let resumeData = try #require(await first.cancelProducingResumeData())

            let endings = try await endings(of: client.downloadToFile(request, resumeData: resumeData))
            #expect(endings.count == 1)
            #expect(endings.first?.data == LocalServer.resumeBody)
        }
    #endif
}
