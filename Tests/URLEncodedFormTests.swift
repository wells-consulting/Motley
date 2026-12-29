//
// Motley – Michael's Swift Toolkit
// Copyright 2025-2026 Wells Consulting.
//

import Foundation
import Motley
import Testing

@Suite("URLEncodedForm")
struct URLEncodedFormTests {

    /// Decodes a body the way a server does, where "+" is a space.
    private func decode(_ data: Data) throws -> [String: String] {
        var fields: [String: String] = [:]
        for pair in String(decoding: data, as: UTF8.self).split(separator: "&") {
            let parts = try pair.split(separator: "=", omittingEmptySubsequences: false).map {
                try #require($0.replacing("+", with: " ").removingPercentEncoding)
            }
            try #require(parts.count == 2)
            fields[parts[0]] = parts[1]
        }
        return fields
    }

    @Test("A special character decodes back to the original", arguments: ["+", " ", "&", "=", "%", "é"])
    func roundTrip(character: String) throws {
        let name = "na\(character)me"
        let value = "\(character)va\(character)lue\(character)"
        let form = URLEncodedForm()
            .addingField(name: name, value: value)
            .addingField(name: "station", value: "42")

        #expect(try decode(form.data) == [name: value, "station": "42"])
    }

    @Test("A plus is escaped and a space stays %20")
    func plusAndSpace() {
        let form = URLEncodedForm().addingField(name: "a+b", value: "c+d e")
        #expect(String(decoding: form.data, as: UTF8.self) == "a%2Bb=c%2Bd%20e")
    }

    @Test("An empty form has no body")
    func empty() {
        #expect(URLEncodedForm().data.isEmpty)
    }
}
