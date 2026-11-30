import Foundation

enum Decoders {
    enum Format: String, CaseIterable {
        case json, jwt, timestamp, base64
    }

    static func formats(of raw: String) -> Set<Format> {
        var result: Set<Format> = []
        if isJSON(raw) { result.insert(.json) }
        if let text = token(raw) {
            if isJWT(text) { result.insert(.jwt) }
            if isTimestamp(text) { result.insert(.timestamp) }
        }
        if raw.utf8.count <= 100_000, isBase64(raw.filter { !$0.isWhitespace }) { result.insert(.base64) }
        return result
    }

    static func isJSON(_ text: String) -> Bool {
        guard let first = text.first(where: { !$0.isWhitespace }), let last = text.last(where: { !$0.isWhitespace }),
              (first == "{" && last == "}") || (first == "[" && last == "]") else { return false }
        guard text.utf8.count <= 1_000_000 else { return true }
        return (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil
    }

    private static func token(_ raw: String) -> String? {
        guard raw.utf8.count <= 100_000 else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 20_000, !text.contains(where: \.isWhitespace) else { return nil }
        return text
    }

    private static func isJWT(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return text.hasPrefix("eyJ") && parts.count == 3 && isObject(base64URL(parts[0])) && isObject(base64URL(parts[1]))
    }

    private static func isTimestamp(_ text: String) -> Bool {
        guard text.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Double(text),
              [9, 10, 12, 13].contains(text.count) else { return false }
        return (978_307_200...4_102_444_800).contains(text.count > 10 ? value / 1000 : value)
    }

    private static func isBase64(_ text: String) -> Bool {
        guard text.count >= 12, text.count % 4 == 0,
              text.range(of: "^[A-Za-z0-9+/]+={0,2}$", options: .regularExpression) != nil,
              text.contains(where: { $0.isNumber || "+/=".contains($0) }),
              let data = Data(base64Encoded: text), let decoded = String(data: data, encoding: .utf8), !decoded.isEmpty
        else { return false }
        return decoded.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) || "\n\r\t".unicodeScalars.contains($0) }
    }

    private static func base64URL(_ part: Substring) -> Data? {
        var text = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while text.count % 4 != 0 { text += "=" }
        return Data(base64Encoded: text)
    }

    private static func isObject(_ data: Data?) -> Bool {
        data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } != nil
    }
}

enum LineDiff {
    enum Kind: Equatable {
        case same, removed, added
    }

    struct Line: Equatable {
        let kind: Kind
        let text: String
    }

    static func lines(from old: String, to new: String) -> [Line] {
        let a = old.components(separatedBy: "\n")
        let b = new.components(separatedBy: "\n")
        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in b.difference(from: a) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        var result: [Line] = []
        var i = 0
        var j = 0
        while i < a.count || j < b.count {
            if i < a.count, removed.contains(i) {
                result.append(Line(kind: .removed, text: a[i]))
                i += 1
            } else if j < b.count, inserted.contains(j) {
                result.append(Line(kind: .added, text: b[j]))
                j += 1
            } else {
                result.append(Line(kind: .same, text: a[i]))
                i += 1
                j += 1
            }
        }
        return result
    }
}
