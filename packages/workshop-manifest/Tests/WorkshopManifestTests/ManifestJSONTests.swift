import Foundation
import Testing
@testable import WorkshopManifest

private struct Choice: Codable, Equatable {
    let id: String
    let counts: [Int]
}

@Test func strictManifestInput() throws {
    let choice = Choice(id: "a/b", counts: [1, 2])
    let expected = Data(#"{"counts":[1,2],"id":"a/b"}"#.utf8)
    #expect(try ManifestJSON.encode(choice) == expected)
    #expect(try ManifestJSON.decode(Choice.self, from: Data(#"{ "id":"a/b", "counts":[1,2] }"#.utf8)) == choice)
    #expect(try ManifestJSON.decode([Choice].self, from: ManifestJSON.encode([choice, choice])).count == 2)
}

@Test(arguments: [
    #"{"id":"n","counts":[],"mandatory":true}"#,
    #"{"id":"n","counts":[],"id":"n"}"#,
    #"{"id":"n","counts":[],"\u0069d":"n"}"#,
    #"{"id":"n","counts":[1.0]}"#,
    #"{"id":"n","counts":[1],}"#,
    #"{"id":"n","counts":[true]}"#,
    #"{"id":"unterminated}"#,
    String(repeating: "[", count: 65),
    String(repeating: " ", count: 2_097_153)
])
func malformedManifestInput(_ input: String) {
    #expect(throws: (any Error).self) { try ManifestJSON.decode(Choice.self, from: Data(input.utf8)) }
}
