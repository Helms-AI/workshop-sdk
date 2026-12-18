import Foundation

public typealias HarnessReply<Output> = (providerId: String?, value: Output)

/// Strictly typed fail-closed singleton port for `@helms-ai/ade-harness@2`.
/// Encodes typed `Codable` scoped parameters over `SpiContainer` and decodes typed replies without provider coupling.
public struct ADEHarnessContractPort: Sendable {
    public static let contract = "@helms-ai/ade-harness@2"
    public static let defaultRange = "^2.0.0"

    private let container: SpiContainer
    private let injectedProviders: [SpiProviderDescriptor]?
    private let explicitProvider: String?
    private let range: String

    public init(
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]? = nil,
        explicitProvider: String? = nil,
        range: String = ADEHarnessContractPort.defaultRange
    ) {
        self.container = container
        self.injectedProviders = injectedProviders
        self.explicitProvider = explicitProvider
        self.range = range
    }

    public func activePlan() -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: Self.contract, cardinality: "singleton", range: range,
            requiredFeatures: [], container: container,
            injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    public func invoke<Input: Encodable, Output: Decodable>(
        op: String,
        params: Input,
        as outputType: Output.Type = Output.self
    ) throws -> HarnessReply<Output> {
        let jsonValue = try SpiJsonValue.fromEncodable(params)
        guard let object = jsonValue.objectValue else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "Parameters for \(op) must encode to a JSON object")
        }
        guard let provider = activePlan().selected.first else {
            throw SpiProviderError(code: "UNAVAILABLE", message: "No eligible provider for \(Self.contract)")
        }
        let response = try container.transport.invoke(descriptor: provider, op: op, params: object)
        guard response.ok, let result = response.result else {
            throw response.error ?? SpiProviderError(code: "UNAVAILABLE", message: "Harness operation \(op) failed")
        }
        return (response.provider, try result.decode(outputType))
    }
}
