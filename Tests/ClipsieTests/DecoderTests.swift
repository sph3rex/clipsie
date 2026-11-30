import Foundation
import Testing
@testable import Clipsie

struct LineDiffTests {
    private func render(_ lines: [LineDiff.Line]) -> [String] {
        lines.map { line in
            switch line.kind {
            case .same: return "  " + line.text
            case .removed: return "- " + line.text
            case .added: return "+ " + line.text
            }
        }
    }

    @Test func changedLineIsShownAsRemovedThenAdded() {
        #expect(render(LineDiff.lines(from: "a\nb\nc", to: "a\nx\nc")) == ["  a", "- b", "+ x", "  c"])
    }

    @Test func insertionsDeletionsAndIdenticalTexts() {
        #expect(render(LineDiff.lines(from: "a\nc", to: "a\nb\nc")) == ["  a", "+ b", "  c"])
        #expect(render(LineDiff.lines(from: "a\nb", to: "b")) == ["- a", "  b"])
        #expect(LineDiff.lines(from: "same\ntext", to: "same\ntext").allSatisfy { $0.kind == .same })
    }
}

struct FormatTests {
    private let jwt = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxIiwiZXhwIjoxMDAwMDAwMDAwfQ.c2lnbmF0dXJl"

    @Test func detectsEachFormat() {
        #expect(Decoders.formats(of: " {\"a\": [1, 2]}\n") == [.json])
        #expect(Decoders.formats(of: "[1, 2]") == [.json])
        #expect(Decoders.formats(of: jwt) == [.jwt])
        #expect(Decoders.formats(of: " 1700000000\n") == [.timestamp])
        #expect(Decoders.formats(of: "1700000000123") == [.timestamp])
        #expect(Decoders.formats(of: "aGVsbG8gd29ybGQ=") == [.base64])
        #expect(Decoders.formats(of: "aGVsbG8g\nd29ybGQ=") == [.base64])
    }

    @Test func ordinaryTextHasNoFormat() {
        for text in ["[WIP] fix login", "{not json}", "hello world", "Meeting at 5", "see you tomorrow", "123456", "0712345678",
                     "hello 1700000000", "abcdefghijkl", "Thisisateststring", ""] {
            #expect(Decoders.formats(of: text).isEmpty, "\(text)")
        }
    }

    private func command(_ json: String) throws -> UserCommand {
        try JSONDecoder().decode(UserCommand.self, from: Data(json.utf8))
    }

    private func subject(_ text: String) -> CommandSubject {
        CommandSubject([Representation(itemIndex: 0, type: "public.utf8-plain-text", data: Data(text.utf8))])
    }

    @Test func commandTypesAcceptFormats() throws {
        let pretty = try command(#"{"name": "P", "types": ["json"], "suggest": true, "script": "text"}"#)
        #expect(pretty.suggest)
        #expect(pretty.applies(to: subject("{\"a\": 1}"), sourceApp: nil))
        #expect(!pretty.applies(to: subject("[WIP] fix login"), sourceApp: nil))
        let either = try command(#"{"name": "E", "types": ["link", "JWT"], "script": "text"}"#)
        #expect(!either.suggest)
        #expect(either.applies(to: subject(jwt), sourceApp: nil))
        #expect(either.applies(to: subject("https://example.com"), sourceApp: nil))
        #expect(!either.applies(to: subject("hello"), sourceApp: nil))
        #expect(try command(#"{"name": "T", "script": "text"}"#).applies(to: subject("hello"), sourceApp: nil))
        #expect(throws: (any Error).self) { try command(#"{"name": "X", "types": ["yaml"], "script": "text"}"#) }
    }

    @Test func previewCommandsRunJavaScriptOnly() throws {
        #expect(throws: (any Error).self) { try command(#"{"name": "X", "type": "preview", "command": "cat"}"#) }
        #expect(try command(#"{"name": "X", "type": "preview", "script": "text"}"#).timeout == 1)
        #expect(try command(#"{"name": "JWT", "type": "preview", "enabled": false}"#).enabled == false)
    }
}
