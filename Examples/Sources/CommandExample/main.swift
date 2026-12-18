import Foundation
import WorkshopContracts
import WorkshopKit

let request = Request(id: "compose-1", contract: CommandBuilder.descriptor.contract,
                      op: "compose", params: "Review changes=source+diff")
let proposal = try CommandBuilder.compose(request)
guard proposal.steps == [.source, .diff] else { throw BindingIssue.incompatible }
if let fixture = CommandLine.arguments.dropFirst().first {
    let expected = try JSONDecoder().decode(ProjectCommand.self, from: Data(fixture.utf8))
    guard proposal == expected else { throw BindingIssue.incompatible }
}
print(proposal.title)
