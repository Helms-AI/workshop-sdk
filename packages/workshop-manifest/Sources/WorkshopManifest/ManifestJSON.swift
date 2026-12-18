import Foundation

/// The public wire boundary. Decode the whole typed document, including nested records.
/// v2 uses UTF-8, integers and booleans. Omit absent optional members.
public enum ManifestJSON {
    public enum Failure: Error { case malformed, ambiguous, limit, unsupported }

    public static func encode<Value: Encodable>(_ value: Value) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    public static func decode<Value: Codable>(_ type: Value.Type, from data: Data) throws -> Value {
        try inspect(data)
        let decoded = try JSONDecoder().decode(type, from: data)
        // Codable ignores extra keys. Compare the complete wire object with its typed projection.
        let original = try JSONSerialization.jsonObject(with: data)
        let normalized = try JSONSerialization.data(withJSONObject: original, options: [.sortedKeys, .withoutEscapingSlashes])
        let projected = try JSONSerialization.jsonObject(with: encode(decoded))
        let expected = try JSONSerialization.data(withJSONObject: projected, options: [.sortedKeys, .withoutEscapingSlashes])
        guard normalized == expected else { throw Failure.unsupported }
        return decoded
    }

    /// Foundation may coalesce duplicate keys or accept trailing commas. Reject both
    /// before decoding. Delegate all remaining structural checks to the JSON parser.
    static func inspect(_ data: Data) throws {
        guard data.count <= 2_097_152 else { throw Failure.limit }
        let bytes = Array(data)
        var frames: [Set<String>] = []
        var index = 0
        var last: UInt8 = 0
        let whitespace: Set<UInt8> = [9, 10, 13, 32]
        while index < bytes.count {
            let token = bytes[index]
            index += 1
            if whitespace.contains(token) { continue }
            switch token {
            case 123, 91:
                guard frames.count < 64 else { throw Failure.limit }
                frames.append([])
            case 125, 93:
                guard last != 44, frames.popLast() != nil else { throw Failure.malformed }
            case 34:
                let start = index - 1
                while index < bytes.count, bytes[index] != 34 {
                    index += bytes[index] == 92 ? 2 : 1
                }
                guard index < bytes.count else { throw Failure.malformed }
                index += 1
                while index < bytes.count, whitespace.contains(bytes[index]) { index += 1 }
                if index < bytes.count, bytes[index] == 58 {
                    let key = try JSONDecoder().decode(String.self, from: Data(bytes[start..<index]))
                    guard !frames.isEmpty, frames[frames.count - 1].insert(key).inserted else {
                        throw Failure.ambiguous
                    }
                }
            case 46, 69, 0:
                throw Failure.malformed
            case 101 where (48...57).contains(last):
                throw Failure.malformed
            default: break
            }
            last = token
        }
    }
}
