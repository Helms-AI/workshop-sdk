import WorkshopContracts
import Foundation
import Testing

struct SettingsContractsTests {
    private func roundTrip<T: Codable & Equatable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value))
    }

    @Test func scopesAreTheSixExpectedValues() {
        #expect(SettingsScopeID.allCases.map(\.rawValue) == ["personal", "mac", "project", "remote", "team", "github"])
    }

    @Test func sectionsHaveUniqueRawValues() {
        let raw = SettingsSectionID.allCases.map(\.rawValue)
        #expect(raw == [
            "accounts", "pool", "installers", "projects", "assistant", "voice", "companion", "typography",
            "notifications", "general", "developer", "automation", "routing", "collaboration", "repositories", "plugins"
        ])
        #expect(Set(raw).count == raw.count)
        #expect(SettingsSectionID(rawValue: "installers") == .installers)
        #expect(SettingsSectionID(rawValue: "assistant") == .assistant)
    }

    @Test func valuesRoundTripEveryShape() throws {
        let value: SettingValue = .object(["a": .array([.bool(true), .int(2), .double(1.5), .string("x"), .null])])
        #expect(try roundTrip(value) == value)
    }

    @Test func booleanAndIntegerStayDistinct() throws {
        #expect(try JSONDecoder().decode(SettingValue.self, from: Data("true".utf8)) == .bool(true))
        #expect(try JSONDecoder().decode(SettingValue.self, from: Data("1".utf8)) == .int(1))
    }

    @Test func specResolvedAndEnvelopeRoundTrip() throws {
        let spec = SettingSpecDescriptor(id: "general.theme", section: .general, title: "Theme", summary: "Pick a theme.",
            control: .init(kind: .choice, options: [.init(value: .string("dark"), label: "Dark")]),
            defaultValue: .string("dark"), scopes: [.personal, .mac])
        #expect(try roundTrip(spec) == spec)
        let resolved = ResolvedSettingValue(settingID: spec.id, value: .string("dark"), source: nil, revision: 3)
        #expect(try roundTrip(resolved) == resolved)
        let write = PreferenceWriteEnvelope(requestID: "r1", idempotencyID: "i1", settingID: spec.id,
                                            scope: .project, target: "p1", value: nil, expectedRevision: 3)
        #expect(try roundTrip(write) == write)
    }
}
