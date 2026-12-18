import Foundation
import WorkshopTheme

/// Pluggable Harness SPI provider contract for `ade/typography@1`.
/// Any system or third-party plugin can supply and persist application/area/chat typography tokens.
public protocol TypographyProvider: Sendable {
    var providerID: String { get }
    var priority: Int { get }
    func currentTokens() async -> ADETypographyTokens
    func updateTokens(_ tokens: ADETypographyTokens) async
    func resetToDefaults() async -> ADETypographyTokens
}

/// A consumer chooses from the providers injected when constructing the port.
/// With no provider the theme defaults remain readable, while writes fail explicitly.
public actor TypographyPort {
    public static let contract = "ade/typography@1"

    private let provider: (any TypographyProvider)?

    public init(providers: [any TypographyProvider] = []) {
        provider = providers.max { $0.priority < $1.priority }
    }

    public var activeProviderID: String? { provider?.providerID }

    public func currentTokens() async -> ADETypographyTokens {
        await provider?.currentTokens() ?? .helmsDefault
    }

    public func updateTokens(_ tokens: ADETypographyTokens) async throws {
        guard let provider else { throw BindingIssue.unavailable }
        await provider.updateTokens(tokens)
    }

    public func resetToDefaults() async throws -> ADETypographyTokens {
        guard let provider else { throw BindingIssue.unavailable }
        return await provider.resetToDefaults()
    }
}
