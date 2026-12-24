import SwiftUI
import WorkshopTheme

// One preview per component, each drawn in every shipped theme.
#if SWIFT_PACKAGE && DEBUG
#Preview("StatusLight") { ThemeGallery { ComponentGallery.statusLight.sample } }
#Preview("StatusPill") { ThemeGallery { ComponentGallery.statusPill.sample } }
#Preview("Tag") { ThemeGallery { ComponentGallery.tag.sample } }
#Preview("Buttons") { ThemeGallery { ComponentGallery.buttons.sample } }
#Preview("Select") { ThemeGallery { ComponentGallery.select.sample } }
#Preview("Card and Hairline") { ThemeGallery { ComponentGallery.hairlineAndCard.sample } }
#Preview("CopyButton") { ThemeGallery { ComponentGallery.copyButton.sample } }
#Preview("InlineNotice") { ThemeGallery { ComponentGallery.inlineNotice.sample } }
#Preview("SectionHeader") { ThemeGallery { ComponentGallery.sectionHeader.sample } }
#Preview("SheetHeader") { ThemeGallery { ComponentGallery.sheetHeader.sample } }
#Preview("EmptyState") { ThemeGallery { ComponentGallery.emptyState.sample } }
#Preview("SelectableRow") { ThemeGallery { ComponentGallery.selectableRow.sample } }
#Preview("DestructiveAction") { ThemeGallery { ComponentGallery.destructiveAction.sample } }
#Preview("DetailsPopover") { ThemeGallery { ComponentGallery.detailsList.sample } }
#Preview("IdentityRow and AvatarStack") { ThemeGallery { ComponentGallery.identity.sample } }
#Preview("TagChips") { ThemeGallery { ComponentGallery.tagChips.sample } }
#Preview("SegmentedControl") { ThemeGallery { ComponentGallery.segmentedControl.sample } }
#Preview("Reveal") { ThemeGallery { ComponentGallery.reveal.sample } }
#Preview("StreamingText") { ThemeGallery { ComponentGallery.streamingText.sample } }
#Preview("ThinkingLabel") { ThemeGallery { ComponentGallery.thinkingLabel.sample } }
#Preview("WorkedSteps") { ThemeGallery { ComponentGallery.workedSteps.sample } }
#Preview("Reply code block") { ThemeGallery { ComponentGallery.streamCode.sample } }
#Preview("Reply code skeleton") { ThemeGallery { ComponentGallery.streamCodeSkeleton.sample } }
#Preview("Reply table") { ThemeGallery { ComponentGallery.streamTable.sample } }
#Preview("Tool run, transcript marker and request card") {
    ThemeGallery { ComponentGallery.toolRun.sample; ComponentGallery.requestCard.sample }
}
#Preview("Text inputs") { ThemeGallery { ComponentGallery.textInputs.sample } }
#Preview("Toggle controls") { ThemeGallery { ComponentGallery.toggles.sample } }
#Preview("Icon buttons") { ThemeGallery { ComponentGallery.iconButtons.sample } }
#Preview("Progress indicators") { ThemeGallery { ComponentGallery.progressIndicators.sample } }
#Preview("Keycap, disclosure, and menu row") { ThemeGallery { ComponentGallery.keycapAndDisclosure.sample } }
#Preview("FormField") { ThemeGallery { ComponentGallery.formField.sample } }
#Preview("TokenInput") { ThemeGallery { ComponentGallery.tokenInput.sample } }
#Preview("SearchBar") { ThemeGallery { ComponentGallery.searchBar.sample } }
#Preview("BreadcrumbBar and StepIndicator") { ThemeGallery { ComponentGallery.breadcrumbAndSteps.sample } }
#Preview("ToastCard") { ThemeGallery { ComponentGallery.toastCard.sample } }
#Preview("DataTable") { ThemeGallery { ComponentGallery.dataTable.sample } }
#Preview("Templates") { ThemeGallery { ComponentGallery.templates.sample } }
#Preview("DockablePanel") { ThemeGallery { ComponentGallery.dockablePanel.sample } }
#Preview("ElementInspector") { ThemeGallery { ComponentGallery.elementInspector.sample } }
#endif
