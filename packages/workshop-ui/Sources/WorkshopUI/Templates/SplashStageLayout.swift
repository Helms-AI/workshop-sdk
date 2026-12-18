import SwiftUI
import UIBase
import WorkshopTheme

/// Zone-complete Atomic Design Layout Template for the Workshop Launch Splash & Authentication Gate.
///
/// Preserves the exact blueprint canvas, radial accent glow, enlarged glowing outer frame,
/// adaptive split/centered interior, and footer chrome while exposing **every** available spatial region
/// as an explicit, named template zone so plugins and Developer Mode (`⌃⇧D`) can inspect or extend
/// any area without modifying the template.
@available(macOS 14, *)
public struct SplashStageLayout<
    Backdrop: View,
    TopChrome: View,
    HeaderLeading: View,
    HeaderCenter: View,
    HeaderTrailing: View,
    HeroStage: View,
    RosterStrip: View,
    StageFooter: View,
    AuthPanel: View,
    TelemetryPanel: View,
    SidebarFooter: View,
    FooterLeading: View,
    FooterCenter: View,
    FooterTrailing: View,
    BottomChrome: View
>: InspectableComponent {
    @Environment(\.workshopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let showSidebar: Bool
    private let showHeader: Bool
    private let backdrop: Backdrop
    private let topChrome: TopChrome
    private let headerLeading: HeaderLeading
    private let headerCenter: HeaderCenter
    private let headerTrailing: HeaderTrailing
    private let heroStage: HeroStage
    private let rosterStrip: RosterStrip
    private let stageFooter: StageFooter
    private let authPanel: AuthPanel
    private let telemetryPanel: TelemetryPanel
    private let sidebarFooter: SidebarFooter
    private let footerLeading: FooterLeading
    private let footerCenter: FooterCenter
    private let footerTrailing: FooterTrailing
    private let bottomChrome: BottomChrome

    public init(
        showSidebar: Bool,
        showHeader: Bool = true,
        @ViewBuilder backdrop: () -> Backdrop,
        @ViewBuilder topChrome: () -> TopChrome = { EmptyView() },
        @ViewBuilder headerLeading: () -> HeaderLeading,
        @ViewBuilder headerCenter: () -> HeaderCenter = { EmptyView() },
        @ViewBuilder headerTrailing: () -> HeaderTrailing,
        @ViewBuilder heroStage: () -> HeroStage,
        @ViewBuilder rosterStrip: () -> RosterStrip,
        @ViewBuilder stageFooter: () -> StageFooter = { EmptyView() },
        @ViewBuilder authPanel: () -> AuthPanel,
        @ViewBuilder telemetryPanel: () -> TelemetryPanel,
        @ViewBuilder sidebarFooter: () -> SidebarFooter = { EmptyView() },
        @ViewBuilder footerLeading: () -> FooterLeading = { EmptyView() },
        @ViewBuilder footerCenter: () -> FooterCenter,
        @ViewBuilder footerTrailing: () -> FooterTrailing = { EmptyView() },
        @ViewBuilder bottomChrome: () -> BottomChrome = { EmptyView() }
    ) {
        self.showSidebar = showSidebar
        self.showHeader = showHeader
        self.backdrop = backdrop()
        self.topChrome = topChrome()
        self.headerLeading = headerLeading()
        self.headerCenter = headerCenter()
        self.headerTrailing = headerTrailing()
        self.heroStage = heroStage()
        self.rosterStrip = rosterStrip()
        self.stageFooter = stageFooter()
        self.authPanel = authPanel()
        self.telemetryPanel = telemetryPanel()
        self.sidebarFooter = sidebarFooter()
        self.footerLeading = footerLeading()
        self.footerCenter = footerCenter()
        self.footerTrailing = footerTrailing()
        self.bottomChrome = bottomChrome()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "template.splash-stage-layout",
            name: "SplashStageLayout",
            atomicLevel: .template,
            kind: .surface,
            properties: [
                ComponentProperty(name: "showSidebar", value: showSidebar ? "true" : "false", group: "layout"),
                ComponentProperty(name: "showHeader", value: showHeader ? "true" : "false", group: "layout"),
            ]
        )
    }

    public var componentBody: some View {
        // Right 1/3 editorial splash dock with center-to-edge fade down to 0% transparency
        HStack(spacing: 0) {
            Spacer(minLength: 0)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: theme.space.s2_5) {
                    topChrome
                    if showHeader {
                        HStack(alignment: .center, spacing: theme.space.s3) {
                            headerLeading
                            Spacer(minLength: 0)
                            headerCenter
                            Spacer(minLength: 0)
                            headerTrailing
                        }
                        Hairline()
                    }

                    heroStage
                    if showSidebar {
                        authPanel
                    }
                    rosterStrip
                    telemetryPanel
                    stageFooter
                    sidebarFooter

                    HStack(alignment: .center, spacing: theme.space.s2) {
                        footerLeading
                        Spacer(minLength: 0)
                        footerCenter
                        Spacer(minLength: 0)
                        footerTrailing
                    }
                    .padding(.top, theme.space.s1)

                    bottomChrome
                }
                .padding(.horizontal, theme.space.s5)
                .padding(.vertical, theme.space.s4)
                .frame(maxWidth: 460)
                .background {
                    RadialGradient(
                        stops: [
                            .init(color: theme.color(\.bg000).opacity(0.84), location: 0.0),
                            .init(color: theme.color(\.bg000).opacity(0.68), location: 0.50),
                            .init(color: theme.color(\.bg000).opacity(0.24), location: 0.80),
                            .init(color: theme.color(\.bg000).opacity(0.0), location: 1.0),
                        ],
                        center: .center,
                        startRadius: 20,
                        endRadius: 360
                    )
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: 480)
            .padding(.trailing, theme.space.s4)
            .padding(.vertical, theme.space.s3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                theme.color(\.bg000)
                blueprintGrid.opacity(0.20)
                backdrop
            }
            .ignoresSafeArea()
        }
        .animation(Motion.animation(\.slow, in: theme, reduceMotion: reduceMotion), value: showSidebar)
    }

    private var blueprintGrid: some View {
        Canvas { context, size in
            let spacing: CGFloat = 32
            var path = Path()
            var x: CGFloat = 0
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += spacing
            }
            var y: CGFloat = 0
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += spacing
            }
            context.stroke(path, with: .color(theme.color(\.line100)), lineWidth: 0.5)
        }
    }
}

@available(macOS 14, *)
public extension SplashStageLayout where Backdrop == EmptyView {
    init(
        showSidebar: Bool,
        @ViewBuilder topChrome: () -> TopChrome = { EmptyView() },
        @ViewBuilder headerLeading: () -> HeaderLeading,
        @ViewBuilder headerCenter: () -> HeaderCenter = { EmptyView() },
        @ViewBuilder headerTrailing: () -> HeaderTrailing,
        @ViewBuilder heroStage: () -> HeroStage,
        @ViewBuilder rosterStrip: () -> RosterStrip,
        @ViewBuilder stageFooter: () -> StageFooter = { EmptyView() },
        @ViewBuilder authPanel: () -> AuthPanel,
        @ViewBuilder telemetryPanel: () -> TelemetryPanel,
        @ViewBuilder sidebarFooter: () -> SidebarFooter = { EmptyView() },
        @ViewBuilder footerLeading: () -> FooterLeading = { EmptyView() },
        @ViewBuilder footerCenter: () -> FooterCenter,
        @ViewBuilder footerTrailing: () -> FooterTrailing = { EmptyView() },
        @ViewBuilder bottomChrome: () -> BottomChrome = { EmptyView() }
    ) {
        self.init(
            showSidebar: showSidebar,
            backdrop: { EmptyView() },
            topChrome: topChrome,
            headerLeading: headerLeading,
            headerCenter: headerCenter,
            headerTrailing: headerTrailing,
            heroStage: heroStage,
            rosterStrip: rosterStrip,
            stageFooter: stageFooter,
            authPanel: authPanel,
            telemetryPanel: telemetryPanel,
            sidebarFooter: sidebarFooter,
            footerLeading: footerLeading,
            footerCenter: footerCenter,
            footerTrailing: footerTrailing,
            bottomChrome: bottomChrome
        )
    }
}
