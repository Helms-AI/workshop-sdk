import SwiftUI

/// A view that declares a typed `ComponentDescriptor` and automatically propagates slot context and inspection hooks.
public protocol InspectableComponent: View {
    associatedtype ComponentBody: View
    var componentDescriptor: ComponentDescriptor { get }
    @ViewBuilder var componentBody: ComponentBody { get }
}

public extension InspectableComponent {
    var body: some View {
        componentBody.inspectable(componentDescriptor)
    }
}

private struct InspectableComponentModifier: ViewModifier {
    let descriptor: ComponentDescriptor
    @Environment(\.inspectionHook) private var inspectionHook
    @Environment(\.slotContext) private var slotContext

    func body(content: Content) -> some View {
        let propagated = content.environment(\.slotContext, slotContext.child(descriptor.id))
        if let hook = inspectionHook, hook.shouldInspect(descriptor) {
            let overlayContext = InspectionOverlayContext(
                descriptor: descriptor,
                depth: slotContext.depth,
                parentID: slotContext.parentID,
                isSelected: hook.selectedID == descriptor.id,
                isHovered: hook.hoveredID == descriptor.id,
                showLabels: hook.showLabels,
                mode: hook.mode
            )
            let withSnapshot = inspectedContent(propagated, hook: hook)
            withSnapshot.overlay {
                if hook.elementPickerActive {
                    hook.renderOverlay(overlayContext)
                        .contentShape(Rectangle())
                        .onHover { isHovering in
                            hook.onHover(isHovering ? descriptor.id : nil)
                        }
                        .onTapGesture {
                            hook.onSelect(descriptor)
                        }
                } else {
                    hook.renderOverlay(overlayContext)
                        .allowsHitTesting(false)
                }
            }
        } else {
            propagated
        }
    }

    @ViewBuilder
    private func inspectedContent<V: View>(_ view: V, hook: InspectionHook) -> some View {
        if let onReportSnapshot = hook.onReportSnapshot {
            let parentID = slotContext.parentID
            let depth = slotContext.depth
            view.background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear {
                            onReportSnapshot(
                                ComponentGeometrySnapshot(
                                    descriptor: descriptor,
                                    parentID: parentID,
                                    depth: depth,
                                    frame: proxy.frame(in: .global)
                                )
                            )
                        }
                        .onChange(of: proxy.frame(in: .global)) { _, newFrame in
                            onReportSnapshot(
                                ComponentGeometrySnapshot(
                                    descriptor: descriptor,
                                    parentID: parentID,
                                    depth: depth,
                                    frame: newFrame
                                )
                            )
                        }
                }
            }
        } else {
            view
        }
    }
}

public extension View {
    /// Attaches a `ComponentDescriptor` for slot-context propagation and optional host inspection overlays.
    func inspectable(_ descriptor: ComponentDescriptor) -> some View {
        modifier(InspectableComponentModifier(descriptor: descriptor))
    }
}
