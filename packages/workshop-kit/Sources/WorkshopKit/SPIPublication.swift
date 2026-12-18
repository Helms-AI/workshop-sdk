import WorkshopContracts

/// A provider owns its handler, but has no access to the host's grant or installation registries.
public struct SPIPublication<Input: Codable & Sendable, Output: Codable & Sendable> {
    public let point: ExtensionPoint<Input,Output>
    private let handle: @MainActor (Input) throws -> Output
    public init(_ point: ExtensionPoint<Input,Output>, handle: @escaping @MainActor (Input) throws -> Output) {
        self.point = point
        self.handle = handle
    }
    @MainActor public func receive(_ message: Request<Input>) throws -> PluginReply<Output> {
        guard point.valid, message.spi == "0.2", !message.id.isEmpty, message.contract == point.contract,
              message.op == point.operation else { throw BindingIssue.incompatible }
        return PluginReply(id:message.id,value:try handle(message.params))
    }
}
