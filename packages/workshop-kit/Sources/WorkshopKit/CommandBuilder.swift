import WorkshopContracts
import Foundation

public enum CommandBuilder {
    public static let descriptor = ProviderDescriptor(id:"helms.ade-kit",contract:"ade/command-builder@0.1",version:Panel.descriptor.version,features:["compose"])
    private static let aliases: [String:ProjectCommand.Step] = [
        "split the editor":.split,"splits the editor":.split,"terminal":.shell,"open terminal":.shell,
        "open the terminal":.shell,"opens the terminal":.shell,"show terminal":.shell,"debugger":.debug,
        "open plugins":.plugins,"harnesses":.tools,"open the debugger":.debug,"opens the debugger":.debug
    ]
    public static func compose(_ request: Request<String>) throws -> ProjectCommand {
        guard request.spi == descriptor.spiVersion, request.contract == descriptor.contract,
              request.op == "compose", !request.id.isEmpty, request.params.utf8.count <= 512 else { throw BindingIssue.incompatible }
        let expression = request.params.replacingOccurrences(of:" that ",with:"=",options:.caseInsensitive)
        let halves = expression.split(separator:"=",omittingEmptySubsequences:false)
        guard halves.count == 2 else { throw ProjectCommand.Issue.invalidSteps }
        let pieces = halves[1].lowercased().replacingOccurrences(of:" and ",with:"+")
            .split(separator:"+",omittingEmptySubsequences:false)
        let steps = try pieces.map { piece -> ProjectCommand.Step in
            let name = piece.trimmingCharacters(in:.whitespacesAndNewlines)
            guard let step = Self.aliases[name] ?? ProjectCommand.Step(rawValue:name) else { throw ProjectCommand.Issue.invalidSteps }
            return step
        }
        return try ProjectCommand(title:String(halves[0]),steps:steps)
    }
}
