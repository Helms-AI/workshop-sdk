import Foundation
import SPIKernel
import WorkshopContracts
import WorkshopKit

enum QueryError: Error { case invalidFilter }
let point = ExtensionPoint<String, Int>(contract: "example/reviews@1.0", operation: "count")
let provider = SPIPublication(point) { filter in
    switch filter {
    case "open": return 2
    case "closed": return 3
    default: throw QueryError.invalidFilter
    }
}
let request: Request<String>
if let fixture = CommandLine.arguments.dropFirst().first {
    request = try JSONDecoder().decode(Request<String>.self, from: Data(fixture.utf8))
} else {
    request = Request(id: "query-1", contract: point.contract, op: point.operation, params: "open")
}
let reply = try provider.receive(request)
guard reply.id == request.id, reply.value == 2 else { throw BindingIssue.incompatible }
do {
    _ = try provider.receive(Request(id: "rejected", contract: point.contract, op: "delete", params: "open"))
    throw QueryError.invalidFilter
} catch BindingIssue.incompatible { }
print("\(reply.value) open reviews")
