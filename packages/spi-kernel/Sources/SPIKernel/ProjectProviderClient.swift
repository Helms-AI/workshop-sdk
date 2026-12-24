import Foundation

/// Sends a request to the one provider a person picked, and never to another one in its place.
struct ProjectProviderClient: Sendable {
    let contract: String
    let container: SpiContainer
    let injectedProviders: [SpiProviderDescriptor]?
    let explicitProvider: String?
    let range: String

    func plan(requiredFeatures: [String] = []) -> SpiSelectionPlan {
        SpiContractPlanHelper.resolve(
            contract: contract, cardinality: "collection", range: range, requiredFeatures: requiredFeatures,
            container: container, injectedProviders: injectedProviders, explicitProvider: explicitProvider
        )
    }

    func invoke<Reply: Decodable>(
        _ operation: String, on providerID: String, _ params: [String: SpiJsonValue] = [:]
    ) throws -> Reply {
        guard let provider = plan().selected.first(where: { $0.id == providerID }) else {
            throw SpiProviderError(code: "UNBOUND", message: "The provider \(providerID) is not available.")
        }
        guard provider.effectiveFeatures.contains(operation) else {
            throw SpiProviderError(code: "UNSUPPORTED_OP", message: "The provider \(providerID) does not support \(operation).")
        }
        let response: SpiWireResponse
        do {
            response = try container.transport.invoke(descriptor: provider, op: operation, params: params)
        } catch let error as SpiProviderError {
            throw error
        } catch {
            throw SpiProviderError(code: "UNAVAILABLE", message: "The provider \(providerID) did not answer \(operation).")
        }
        if let error = response.error { throw error }
        guard response.ok, let reply = try? response.result?.decode(Reply.self) else {
            throw invalidReply("The provider \(providerID) sent an unreadable reply to \(operation).")
        }
        return reply
    }

    func invalidReply(_ message: String) -> SpiProviderError {
        SpiProviderError(code: "INVALID_RESPONSE", message: message)
    }

    static func invalidRequest(_ message: String) -> SpiProviderError {
        SpiProviderError(code: "INVALID_PARAMS", message: message)
    }

    static func isRequestID(_ value: String) -> Bool { (8...128).contains(value.count) }
}

extension String {
    var isBlank: Bool { allSatisfy(\.isWhitespace) }
}
