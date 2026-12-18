import Foundation
import WorkshopContracts
import WorkshopKit
import WorkshopPanels
import WorkshopTheme
import WorkshopUI
import UIBase

let panel = try Panel.build(revision: 1, root: Panel.section("reviews", "Reviews", [
    Panel.label("summary", "Two changes need review"),
    Panel.slot("details")
]))
let snapshot = try JSONEncoder().encode(panel)
let restored = try JSONDecoder().decode(PluginPanel.self, from: snapshot)
guard restored == panel, restored.valid, restored.offers(slot: "details") else {
    throw BindingIssue.incompatible
}
print("Panel revision \(restored.revision) is ready")
