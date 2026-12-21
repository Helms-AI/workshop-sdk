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

internal struct InspectableComponentModifier: ViewModifier {
    let descriptor: ComponentDescriptor
    @Environment(\.inspectionHook) private var inspectionHook
    @Environment(\.slotContext) private var slotContext

    @MainActor
    static func makeHoverAction(
        descriptor: ComponentDescriptor,
        hook: InspectionHook
    ) -> (Bool) -> Void {
        { isHovering in
            hook.onHover(isHovering ? descriptor.id : nil)
        }
    }

    @MainActor
    static func makeSelectAction(
        descriptor: ComponentDescriptor,
        hook: InspectionHook
    ) -> () -> Void {
        {
            hook.onSelect(descriptor)
        }
    }

    func body(content: Content) -> some View {
        let activeHook: InspectionHook? = {
            guard let hook = inspectionHook, hook.shouldInspect(descriptor) else { return nil }
            return hook
        }()
        let parentID = slotContext.parentID
        let depth = slotContext.depth
        content
            .environment(\.slotContext, slotContext.child(descriptor.id))
            .background {
                if let onReportSnapshot = activeHook?.onReportSnapshot {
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
            }
            .overlay {
                if let hook = activeHook {
                    let overlayContext = InspectionOverlayContext(
                        descriptor: descriptor,
                        depth: depth,
                        parentID: parentID,
                        isSelected: hook.selectedID == descriptor.id,
                        isHovered: hook.hoveredID == descriptor.id,
                        showLabels: hook.showLabels,
                        mode: hook.mode
                    )
                    if hook.elementPickerActive {
                        hook.renderOverlay(overlayContext)
                            .contentShape(Rectangle())
                            .onHover(perform: Self.makeHoverAction(descriptor: descriptor, hook: hook))
                            .onTapGesture(perform: Self.makeSelectAction(descriptor: descriptor, hook: hook))
                    } else {
                        hook.renderOverlay(overlayContext)
                            .allowsHitTesting(false)
                    }
                }
            }
    }
}

public extension View {
    /// Attaches a `ComponentDescriptor` for slot-context propagation and optional host inspection overlays.
    func inspectable(_ descriptor: ComponentDescriptor) -> some View {
        modifier(InspectableComponentModifier(descriptor: descriptor))
    }
}
