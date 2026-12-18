import Foundation

// MARK: - Shared plan and wire helpers

internal enum SpiContractPlanHelper {
    static func resolve(
        contract: String,
        cardinality: String,
        range: String,
        requiredFeatures: [String],
        container: SpiContainer,
        injectedProviders: [SpiProviderDescriptor]?,
        explicitProvider: String?
    ) -> SpiSelectionPlan {
        let providers = (injectedProviders ?? container.providers).filter { $0.contract == contract }
        let identifiers = Dictionary(grouping: providers, by: \.id)
        let eligible = providers.filter {
            !$0.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && identifiers[$0.id]?.count == 1 &&
            $0.isEnabled && ($0.spiVersion == nil || $0.spiVersion == spiVersion) &&
            SpiSemver.contractVersionMatchesChannel(contractId: contract, version: $0.contractVersion) &&
            SpiSemver.satisfies($0.contractVersion, range: range) &&
            requiredFeatures.allSatisfy($0.effectiveFeatures.contains)
        }.sorted { a, b in
            if a.effectivePriority != b.effectivePriority { return a.effectivePriority > b.effectivePriority }
            let comparison = SpiSemver.compare(a.contractVersion, b.contractVersion)
            return comparison != 0 ? comparison > 0 : a.id < b.id
        }

        let pin = container.pins[contract]
        if let requested = explicitProvider ?? pin {
            let matches = eligible.filter { $0.id == requested && (pin == nil || $0.id == pin) }
            return SpiSelectionPlan(
                contract: contract, cardinality: cardinality, tier: "explicit",
                directive: requested, selected: matches
            )
        }
        if eligible.isEmpty {
            // Only a missing catalog enables a local draft. An explicit empty list forbids it.
            return SpiSelectionPlan(
                contract: contract, cardinality: cardinality, tier: "fallback",
                directive: injectedProviders == nil && providers.isEmpty ? "builtin" : "none", selected: []
            )
        }
        let singleton = cardinality == "singleton" || cardinality == "single"
        let selected = singleton ? Array(eligible.prefix(1)) : eligible
        return SpiSelectionPlan(
            contract: contract, cardinality: cardinality, tier: "auto-priority",
            directive: selected.map(\.id).joined(separator: ","), selected: selected
        )
    }

    static func encodeParams<T: Encodable>(_ value: T) throws -> [String: SpiJsonValue] {
        let json = try SpiJsonValue.fromEncodable(value)
        guard let object = json.objectValue else {
            throw SpiProviderError(code: "INVALID_PARAMS", message: "Expected JSON object parameters")
        }
        return object
    }

    static func invokeSingleton<Result: Decodable>(
        plan: SpiSelectionPlan,
        container: SpiContainer,
        op: String,
        params: [String: SpiJsonValue]
    ) throws -> Result? {
        guard let provider = plan.selected.first else {
            return nil
        }
        let response = try container.transport.invoke(descriptor: provider, op: op, params: params)
        if let error = response.error {
            throw error
        }
        guard response.ok, let result = response.result else {
            throw SpiProviderError(code: "INVALID_RESPONSE", message: "Missing result for \(op) from \(provider.id)")
        }
        return try result.decode(Result.self)
    }
}
