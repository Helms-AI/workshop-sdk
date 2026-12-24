// Generated design tokens distributed with WorkshopTheme.
import Foundation

/// One colour as sRGB channels from 0 to 1.
public struct ThemeColor: Sendable, Codable, Equatable, Hashable {
    public let red, green, blue, alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
}

/// Whether a theme is drawn on a light or a dark background.
public enum ThemeScheme: String, Sendable, Codable, Equatable {
    case light, dark
}

/// The ade/theme-tokens@0.1 contract: one resolved Helms theme as plain data.
/// The host injects the active theme into every plugin view. Plugins read it and never compile in their own values.
/// Source: @helms-ai/tokens 0.15.3.
public struct ThemeTokens: Sendable, Codable, Equatable {
    public static let contractVersion = "ade/theme-tokens@0.1"

    /// Every colour role, named after its token (bg-000 → bg000).
    public struct Colors: Sendable, Codable, Equatable {
        public let bg000: ThemeColor
        public let bg100: ThemeColor
        public let bg200: ThemeColor
        public let bg300: ThemeColor
        public let bg400: ThemeColor
        public let line100: ThemeColor
        public let line200: ThemeColor
        public let line300: ThemeColor
        public let text100: ThemeColor
        public let text200: ThemeColor
        public let text300: ThemeColor
        public let accent: ThemeColor
        public let accentHover: ThemeColor
        public let accentText: ThemeColor
        public let accentSoft: ThemeColor
        public let onAccent: ThemeColor
        public let signal: ThemeColor
        public let signalSoft: ThemeColor
        public let success: ThemeColor
        public let successSoft: ThemeColor
        public let warning: ThemeColor
        public let warningSoft: ThemeColor
        public let info: ThemeColor
        public let focusRing: ThemeColor
        public let rose: ThemeColor
        public let roseSoft: ThemeColor
        public let danger: ThemeColor
        public let dangerSoft: ThemeColor
        public let prMerged: ThemeColor
        public let prClosed: ThemeColor
        public let macClose: ThemeColor
        public let macMinimize: ThemeColor
        public let macZoom: ThemeColor
        public let macControlEdge: ThemeColor
        public let infoSoft: ThemeColor
        public let signalNode: ThemeColor
        public let nodeRing: ThemeColor
        public let bgGlass: ThemeColor
        public let scrim: ThemeColor
        public let sheen: ThemeColor
        public let agentClaude: ThemeColor
        public let agentCodex: ThemeColor
        public let agentGrok: ThemeColor
        public let agentGemini: ThemeColor
        public let agentPi: ThemeColor
        public let logoJavascript: ThemeColor
        public let logoTypescript: ThemeColor
        public let logoGo: ThemeColor
        public let logoSwift: ThemeColor
        public let logoHtml5: ThemeColor
        public let logoWhite: ThemeColor
        public let logoBlack: ThemeColor
        public let onAgent: ThemeColor
        public let onSignal: ThemeColor
        public let signalFill: ThemeColor
        public let request: ThemeColor
        public let requestFill: ThemeColor
        public let onRequest: ThemeColor
        public let select: ThemeColor
        public let selectFill: ThemeColor
        public let selectSoft: ThemeColor
        public let bgInset: ThemeColor
        public let textDisabled: ThemeColor
        public let successLine: ThemeColor
        public let warningLine: ThemeColor
        public let dangerLine: ThemeColor
        public let infoLine: ThemeColor
        public let panelGlass: ThemeColor
        public let panelSolid: ThemeColor
        public let panelLine: ThemeColor
        public let panelWell: ThemeColor
        public let signWorking: ThemeColor
        public let signSetup: ThemeColor
        public let signQuiet: ThemeColor
        public let signUnreachable: ThemeColor
        public let agentPilot: ThemeColor
        public let sceneSky: ThemeColor
        public let sceneGround: ThemeColor
        public let sceneRoad: ThemeColor
        public let scenePark: ThemeColor
        public let sceneBuilding: ThemeColor
        public let sceneTrim: ThemeColor
        public let sceneWindowDark: ThemeColor
        public let sceneWindowLit: ThemeColor
        public let sceneWood: ThemeColor
        public let sceneFloor: ThemeColor
    }

    /// Padding, gap and stack spacing in points.
    public struct Space: Sendable, Codable, Equatable {
        public let s0_5: Double
        public let s1: Double
        public let s1_5: Double
        public let s2: Double
        public let s2_5: Double
        public let s3: Double
        public let s4: Double
        public let s5: Double
        public let s6: Double
        public let s8: Double
        public let s10: Double
    }

    /// Corner radii in points.
    public struct Radius: Sendable, Codable, Equatable {
        public let xs: Double
        public let sm: Double
        public let md: Double
        public let mac: Double
        public let lg: Double
        public let xl: Double
        public let square: Double
        public let control: Double
        public let panel: Double
        public let window: Double
    }

    /// Control, row, icon and avatar sizes in points.
    public struct Size: Sendable, Codable, Equatable {
        public let kind: Double
        public let tag: Double
        public let controlXs: Double
        public let controlSm: Double
        public let control: Double
        public let row: Double
        public let touch: Double
        public let controlLg: Double
        public let bar: Double
        public let status: Double
        public let mark: Double
        public let led: Double
        public let node: Double
        public let logoSm: Double
        public let logo: Double
        public let icon: Double
        public let avatarSm: Double
        public let avatar: Double
        public let blurPanel: Double
    }

    /// Type sizes in points.
    public struct FontSize: Sendable, Codable, Equatable {
        public let axis: Double
        public let label: Double
        public let caption: Double
        public let small: Double
        public let ui: Double
        public let body: Double
        public let input: Double
        public let lede: Double
        public let titleSm: Double
        public let title: Double
        public let titleLg: Double
    }

    /// Motion durations in seconds.
    public struct Duration: Sendable, Codable, Equatable {
        public let micro: Double
        public let fast: Double
        public let base: Double
        public let reveal: Double
        public let slow: Double
        public let signal: Double
        public let blink: Double
        public let pulse: Double
        public let wave: Double
        public let route: Double
        public let stagger: Double
        public let char: Double
        public let panel: Double
        public let camera: Double
        public let enter: Double
    }

    public let contract: String
    public let id: String
    public let name: String
    public let theme: String
    public let scheme: ThemeScheme
    public let colors: Colors
    public let space: Space
    public let radius: Radius
    public let size: Size
    public let fontSize: FontSize
    public let duration: Duration

    /// Every shipped theme, the base first.
    public static let all: [ThemeTokens] = [helms, helmsDark, helmsLight, ink, workshopDay, workshopNight]

    /// The shipped theme with this id, or nil.
    public static func named(_ id: String) -> ThemeTokens? { all.first { $0.id == id } }

    /// Helms Default.
    public static let helms = ThemeTokens(
        contract: contractVersion, id: "helms", name: "Helms Default", theme: "default", scheme: .dark,
        colors: Colors(
            bg000: ThemeColor(red: 0.019608, green: 0.039216, blue: 0.090196, alpha: 1),
            bg100: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            bg200: ThemeColor(red: 0.047059, green: 0.086275, blue: 0.188235, alpha: 1),
            bg300: ThemeColor(red: 0.070588, green: 0.12549, blue: 0.247059, alpha: 1),
            bg400: ThemeColor(red: 0.098039, green: 0.164706, blue: 0.309804, alpha: 1),
            line100: ThemeColor(red: 0.062745, green: 0.12549, blue: 0.258824, alpha: 1),
            line200: ThemeColor(red: 0.113725, green: 0.2, blue: 0.376471, alpha: 1),
            line300: ThemeColor(red: 0.345098, green: 0.447059, blue: 0.639216, alpha: 1),
            text100: ThemeColor(red: 0.952941, green: 0.972549, blue: 1, alpha: 1),
            text200: ThemeColor(red: 0.568627, green: 0.65098, blue: 0.776471, alpha: 1),
            text300: ThemeColor(red: 0.486275, green: 0.572549, blue: 0.713725, alpha: 1),
            accent: ThemeColor(red: 0.203922, green: 0.486275, blue: 1, alpha: 1),
            accentHover: ThemeColor(red: 0.352941, green: 0.580392, blue: 1, alpha: 1),
            accentText: ThemeColor(red: 0.498039, green: 0.682353, blue: 1, alpha: 1),
            accentSoft: ThemeColor(red: 0.054902, green: 0.141176, blue: 0.321569, alpha: 1),
            onAccent: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            signal: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            signalSoft: ThemeColor(red: 0.180392, green: 0.082353, blue: 0.027451, alpha: 1),
            success: ThemeColor(red: 0.239216, green: 0.85098, blue: 0.756863, alpha: 1),
            successSoft: ThemeColor(red: 0.047059, green: 0.164706, blue: 0.156863, alpha: 1),
            warning: ThemeColor(red: 1, green: 0.835294, blue: 0.290196, alpha: 1),
            warningSoft: ThemeColor(red: 0.168627, green: 0.145098, blue: 0.062745, alpha: 1),
            info: ThemeColor(red: 0.415686, green: 0.658824, blue: 1, alpha: 1),
            focusRing: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            rose: ThemeColor(red: 1, green: 0.478431, blue: 0.611765, alpha: 1),
            roseSoft: ThemeColor(red: 0.180392, green: 0.058824, blue: 0.105882, alpha: 1),
            danger: ThemeColor(red: 1, green: 0.478431, blue: 0.611765, alpha: 1),
            dangerSoft: ThemeColor(red: 0.180392, green: 0.058824, blue: 0.105882, alpha: 1),
            prMerged: ThemeColor(red: 0.701961, green: 0.572549, blue: 0.941176, alpha: 1),
            prClosed: ThemeColor(red: 1, green: 0.419608, blue: 0.478431, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.105882, green: 0.176471, blue: 0.317647, alpha: 1),
            signalNode: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            nodeRing: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            bgGlass: ThemeColor(red: 0.019608, green: 0.039216, blue: 0.090196, alpha: 0.88),
            scrim: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.6),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.24),
            agentClaude: ThemeColor(red: 0.85098, green: 0.466667, blue: 0.341176, alpha: 1),
            agentCodex: ThemeColor(red: 0.478431, green: 0.615686, blue: 1, alpha: 1),
            agentGrok: ThemeColor(red: 0.913725, green: 0.92549, blue: 0.952941, alpha: 1),
            agentGemini: ThemeColor(red: 0.309804, green: 0.556863, blue: 0.968627, alpha: 1),
            agentPi: ThemeColor(red: 0.945098, green: 0.745098, blue: 0.345098, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            onSignal: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            signalFill: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            request: ThemeColor(red: 0.498039, green: 0.682353, blue: 1, alpha: 1),
            requestFill: ThemeColor(red: 0.203922, green: 0.486275, blue: 1, alpha: 1),
            onRequest: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            select: ThemeColor(red: 0.498039, green: 0.682353, blue: 1, alpha: 1),
            selectFill: ThemeColor(red: 0.203922, green: 0.486275, blue: 1, alpha: 1),
            selectSoft: ThemeColor(red: 0.054902, green: 0.141176, blue: 0.321569, alpha: 1),
            bgInset: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            textDisabled: ThemeColor(red: 0.345098, green: 0.447059, blue: 0.639216, alpha: 1),
            successLine: ThemeColor(red: 0.239216, green: 0.85098, blue: 0.756863, alpha: 1),
            warningLine: ThemeColor(red: 1, green: 0.835294, blue: 0.290196, alpha: 1),
            dangerLine: ThemeColor(red: 1, green: 0.478431, blue: 0.611765, alpha: 1),
            infoLine: ThemeColor(red: 0.415686, green: 0.658824, blue: 1, alpha: 1),
            panelGlass: ThemeColor(red: 0.019608, green: 0.039216, blue: 0.090196, alpha: 0.88),
            panelSolid: ThemeColor(red: 0.047059, green: 0.086275, blue: 0.188235, alpha: 1),
            panelLine: ThemeColor(red: 0.345098, green: 0.447059, blue: 0.639216, alpha: 1),
            panelWell: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            signWorking: ThemeColor(red: 1, green: 0.835294, blue: 0.290196, alpha: 1),
            signSetup: ThemeColor(red: 0.568627, green: 0.65098, blue: 0.776471, alpha: 1),
            signQuiet: ThemeColor(red: 0.486275, green: 0.572549, blue: 0.713725, alpha: 1),
            signUnreachable: ThemeColor(red: 0.568627, green: 0.65098, blue: 0.776471, alpha: 1),
            agentPilot: ThemeColor(red: 0.498039, green: 0.682353, blue: 1, alpha: 1),
            sceneSky: ThemeColor(red: 0.019608, green: 0.039216, blue: 0.090196, alpha: 1),
            sceneGround: ThemeColor(red: 0.047059, green: 0.086275, blue: 0.188235, alpha: 1),
            sceneRoad: ThemeColor(red: 0.113725, green: 0.2, blue: 0.376471, alpha: 1),
            scenePark: ThemeColor(red: 0.047059, green: 0.164706, blue: 0.156863, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.098039, green: 0.164706, blue: 0.309804, alpha: 1),
            sceneTrim: ThemeColor(red: 0.345098, green: 0.447059, blue: 0.639216, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.345098, green: 0.447059, blue: 0.639216, alpha: 1),
            sceneWindowLit: ThemeColor(red: 1, green: 0.835294, blue: 0.290196, alpha: 1),
            sceneWood: ThemeColor(red: 0.180392, green: 0.082353, blue: 0.027451, alpha: 1),
            sceneFloor: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 4, s1_5: 6, s2: 8, s2_5: 10, s3: 12, s4: 16, s5: 24, s6: 32, s8: 48, s10: 64),
        radius: Radius(xs: 2, sm: 6, md: 8, mac: 10, lg: 12, xl: 14, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 18, tag: 20, controlXs: 24, controlSm: 28, control: 32, row: 36, touch: 44, controlLg: 48, bar: 56, status: 28, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 16, avatarSm: 24, avatar: 32, blurPanel: 0),
        fontSize: FontSize(axis: 10, label: 11, caption: 12, small: 13, ui: 14, body: 15, input: 16, lede: 17, titleSm: 20, title: 24, titleLg: 32),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.2, camera: 0.4, enter: 0.4)
    )

    /// Helms Dark.
    public static let helmsDark = ThemeTokens(
        contract: contractVersion, id: "helms-dark", name: "Helms Dark", theme: "dark", scheme: .dark,
        colors: Colors(
            bg000: ThemeColor(red: 0.058824, green: 0.062745, blue: 0.07451, alpha: 1),
            bg100: ThemeColor(red: 0.086275, green: 0.094118, blue: 0.113725, alpha: 1),
            bg200: ThemeColor(red: 0.121569, green: 0.133333, blue: 0.160784, alpha: 1),
            bg300: ThemeColor(red: 0.160784, green: 0.176471, blue: 0.211765, alpha: 1),
            bg400: ThemeColor(red: 0.203922, green: 0.223529, blue: 0.270588, alpha: 1),
            line100: ThemeColor(red: 0.156863, green: 0.168627, blue: 0.196078, alpha: 1),
            line200: ThemeColor(red: 0.215686, green: 0.231373, blue: 0.27451, alpha: 1),
            line300: ThemeColor(red: 0.45098, green: 0.482353, blue: 0.541176, alpha: 1),
            text100: ThemeColor(red: 0.956863, green: 0.960784, blue: 0.968627, alpha: 1),
            text200: ThemeColor(red: 0.705882, green: 0.733333, blue: 0.780392, alpha: 1),
            text300: ThemeColor(red: 0.596078, green: 0.623529, blue: 0.678431, alpha: 1),
            accent: ThemeColor(red: 0.54902, green: 0.729412, blue: 1, alpha: 1),
            accentHover: ThemeColor(red: 0.694118, green: 0.807843, blue: 1, alpha: 1),
            accentText: ThemeColor(red: 0.623529, green: 0.772549, blue: 1, alpha: 1),
            accentSoft: ThemeColor(red: 0.12549, green: 0.219608, blue: 0.341176, alpha: 1),
            onAccent: ThemeColor(red: 0.054902, green: 0.090196, blue: 0.145098, alpha: 1),
            signal: ThemeColor(red: 1, green: 0.592157, blue: 0.368627, alpha: 1),
            signalSoft: ThemeColor(red: 0.219608, green: 0.137255, blue: 0.105882, alpha: 1),
            success: ThemeColor(red: 0.443137, green: 0.843137, blue: 0.690196, alpha: 1),
            successSoft: ThemeColor(red: 0.086275, green: 0.2, blue: 0.168627, alpha: 1),
            warning: ThemeColor(red: 1, green: 0.831373, blue: 0.466667, alpha: 1),
            warningSoft: ThemeColor(red: 0.192157, green: 0.164706, blue: 0.098039, alpha: 1),
            info: ThemeColor(red: 0.6, green: 0.772549, blue: 1, alpha: 1),
            focusRing: ThemeColor(red: 1, green: 0.592157, blue: 0.368627, alpha: 1),
            rose: ThemeColor(red: 1, green: 0.572549, blue: 0.662745, alpha: 1),
            roseSoft: ThemeColor(red: 0.254902, green: 0.12549, blue: 0.164706, alpha: 1),
            danger: ThemeColor(red: 1, green: 0.572549, blue: 0.662745, alpha: 1),
            dangerSoft: ThemeColor(red: 0.254902, green: 0.12549, blue: 0.164706, alpha: 1),
            prMerged: ThemeColor(red: 0.768627, green: 0.654902, blue: 1, alpha: 1),
            prClosed: ThemeColor(red: 1, green: 0.556863, blue: 0.584314, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.133333, green: 0.215686, blue: 0.313725, alpha: 1),
            signalNode: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            nodeRing: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            bgGlass: ThemeColor(red: 0.058824, green: 0.062745, blue: 0.07451, alpha: 0.9),
            scrim: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.6),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.24),
            agentClaude: ThemeColor(red: 0.85098, green: 0.466667, blue: 0.341176, alpha: 1),
            agentCodex: ThemeColor(red: 0.478431, green: 0.615686, blue: 1, alpha: 1),
            agentGrok: ThemeColor(red: 0.913725, green: 0.92549, blue: 0.952941, alpha: 1),
            agentGemini: ThemeColor(red: 0.309804, green: 0.556863, blue: 0.968627, alpha: 1),
            agentPi: ThemeColor(red: 0.945098, green: 0.745098, blue: 0.345098, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            onSignal: ThemeColor(red: 0.054902, green: 0.090196, blue: 0.145098, alpha: 1),
            signalFill: ThemeColor(red: 1, green: 0.592157, blue: 0.368627, alpha: 1),
            request: ThemeColor(red: 0.623529, green: 0.772549, blue: 1, alpha: 1),
            requestFill: ThemeColor(red: 0.54902, green: 0.729412, blue: 1, alpha: 1),
            onRequest: ThemeColor(red: 0.054902, green: 0.090196, blue: 0.145098, alpha: 1),
            select: ThemeColor(red: 0.623529, green: 0.772549, blue: 1, alpha: 1),
            selectFill: ThemeColor(red: 0.54902, green: 0.729412, blue: 1, alpha: 1),
            selectSoft: ThemeColor(red: 0.12549, green: 0.219608, blue: 0.341176, alpha: 1),
            bgInset: ThemeColor(red: 0.086275, green: 0.094118, blue: 0.113725, alpha: 1),
            textDisabled: ThemeColor(red: 0.45098, green: 0.482353, blue: 0.541176, alpha: 1),
            successLine: ThemeColor(red: 0.443137, green: 0.843137, blue: 0.690196, alpha: 1),
            warningLine: ThemeColor(red: 1, green: 0.831373, blue: 0.466667, alpha: 1),
            dangerLine: ThemeColor(red: 1, green: 0.572549, blue: 0.662745, alpha: 1),
            infoLine: ThemeColor(red: 0.6, green: 0.772549, blue: 1, alpha: 1),
            panelGlass: ThemeColor(red: 0.058824, green: 0.062745, blue: 0.07451, alpha: 0.9),
            panelSolid: ThemeColor(red: 0.121569, green: 0.133333, blue: 0.160784, alpha: 1),
            panelLine: ThemeColor(red: 0.45098, green: 0.482353, blue: 0.541176, alpha: 1),
            panelWell: ThemeColor(red: 0.086275, green: 0.094118, blue: 0.113725, alpha: 1),
            signWorking: ThemeColor(red: 1, green: 0.831373, blue: 0.466667, alpha: 1),
            signSetup: ThemeColor(red: 0.705882, green: 0.733333, blue: 0.780392, alpha: 1),
            signQuiet: ThemeColor(red: 0.596078, green: 0.623529, blue: 0.678431, alpha: 1),
            signUnreachable: ThemeColor(red: 0.705882, green: 0.733333, blue: 0.780392, alpha: 1),
            agentPilot: ThemeColor(red: 0.623529, green: 0.772549, blue: 1, alpha: 1),
            sceneSky: ThemeColor(red: 0.058824, green: 0.062745, blue: 0.07451, alpha: 1),
            sceneGround: ThemeColor(red: 0.121569, green: 0.133333, blue: 0.160784, alpha: 1),
            sceneRoad: ThemeColor(red: 0.215686, green: 0.231373, blue: 0.27451, alpha: 1),
            scenePark: ThemeColor(red: 0.086275, green: 0.2, blue: 0.168627, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.203922, green: 0.223529, blue: 0.270588, alpha: 1),
            sceneTrim: ThemeColor(red: 0.45098, green: 0.482353, blue: 0.541176, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.45098, green: 0.482353, blue: 0.541176, alpha: 1),
            sceneWindowLit: ThemeColor(red: 1, green: 0.831373, blue: 0.466667, alpha: 1),
            sceneWood: ThemeColor(red: 0.219608, green: 0.137255, blue: 0.105882, alpha: 1),
            sceneFloor: ThemeColor(red: 0.086275, green: 0.094118, blue: 0.113725, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 4, s1_5: 6, s2: 8, s2_5: 10, s3: 12, s4: 16, s5: 24, s6: 32, s8: 48, s10: 64),
        radius: Radius(xs: 2, sm: 6, md: 8, mac: 10, lg: 12, xl: 14, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 18, tag: 20, controlXs: 24, controlSm: 28, control: 32, row: 36, touch: 44, controlLg: 48, bar: 56, status: 28, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 16, avatarSm: 24, avatar: 32, blurPanel: 0),
        fontSize: FontSize(axis: 10, label: 11, caption: 12, small: 13, ui: 14, body: 15, input: 16, lede: 17, titleSm: 20, title: 24, titleLg: 32),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.2, camera: 0.4, enter: 0.4)
    )

    /// Helms Light.
    public static let helmsLight = ThemeTokens(
        contract: contractVersion, id: "helms-light", name: "Helms Light", theme: "light", scheme: .light,
        colors: Colors(
            bg000: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 1),
            bg100: ThemeColor(red: 0.952941, green: 0.972549, blue: 1, alpha: 1),
            bg200: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            bg300: ThemeColor(red: 0.901961, green: 0.937255, blue: 0.988235, alpha: 1),
            bg400: ThemeColor(red: 0.839216, green: 0.894118, blue: 0.980392, alpha: 1),
            line100: ThemeColor(red: 0.866667, green: 0.905882, blue: 0.964706, alpha: 1),
            line200: ThemeColor(red: 0.788235, green: 0.847059, blue: 0.937255, alpha: 1),
            line300: ThemeColor(red: 0.431373, green: 0.501961, blue: 0.639216, alpha: 1),
            text100: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            text200: ThemeColor(red: 0.2, green: 0.262745, blue: 0.372549, alpha: 1),
            text300: ThemeColor(red: 0.309804, green: 0.380392, blue: 0.521569, alpha: 1),
            accent: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            accentHover: ThemeColor(red: 0.066667, green: 0.227451, blue: 0.556863, alpha: 1),
            accentText: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            accentSoft: ThemeColor(red: 0.878431, green: 0.917647, blue: 1, alpha: 1),
            onAccent: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            signal: ThemeColor(red: 0.690196, green: 0.243137, blue: 0.031373, alpha: 1),
            signalSoft: ThemeColor(red: 1, green: 0.917647, blue: 0.862745, alpha: 1),
            success: ThemeColor(red: 0, green: 0.431373, blue: 0.368627, alpha: 1),
            successSoft: ThemeColor(red: 0.862745, green: 0.956863, blue: 0.941176, alpha: 1),
            warning: ThemeColor(red: 0.498039, green: 0.368627, blue: 0, alpha: 1),
            warningSoft: ThemeColor(red: 1, green: 0.952941, blue: 0.780392, alpha: 1),
            info: ThemeColor(red: 0.121569, green: 0.372549, blue: 0.8, alpha: 1),
            focusRing: ThemeColor(red: 0.690196, green: 0.243137, blue: 0.031373, alpha: 1),
            rose: ThemeColor(red: 0.705882, green: 0.137255, blue: 0.290196, alpha: 1),
            roseSoft: ThemeColor(red: 0.988235, green: 0.894118, blue: 0.917647, alpha: 1),
            danger: ThemeColor(red: 0.705882, green: 0.137255, blue: 0.290196, alpha: 1),
            dangerSoft: ThemeColor(red: 0.988235, green: 0.894118, blue: 0.917647, alpha: 1),
            prMerged: ThemeColor(red: 0.435294, green: 0.258824, blue: 0.756863, alpha: 1),
            prClosed: ThemeColor(red: 0.752941, green: 0.14902, blue: 0.231373, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.858824, green: 0.898039, blue: 0.968627, alpha: 1),
            signalNode: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            nodeRing: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            bgGlass: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 0.88),
            scrim: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 0.6),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.16),
            agentClaude: ThemeColor(red: 0.85098, green: 0.466667, blue: 0.341176, alpha: 1),
            agentCodex: ThemeColor(red: 0.478431, green: 0.615686, blue: 1, alpha: 1),
            agentGrok: ThemeColor(red: 0.419608, green: 0.454902, blue: 0.529412, alpha: 1),
            agentGemini: ThemeColor(red: 0.309804, green: 0.556863, blue: 0.968627, alpha: 1),
            agentPi: ThemeColor(red: 0.945098, green: 0.745098, blue: 0.345098, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            onSignal: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            signalFill: ThemeColor(red: 0.690196, green: 0.243137, blue: 0.031373, alpha: 1),
            request: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            requestFill: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            onRequest: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            select: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            selectFill: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            selectSoft: ThemeColor(red: 0.878431, green: 0.917647, blue: 1, alpha: 1),
            bgInset: ThemeColor(red: 0.952941, green: 0.972549, blue: 1, alpha: 1),
            textDisabled: ThemeColor(red: 0.431373, green: 0.501961, blue: 0.639216, alpha: 1),
            successLine: ThemeColor(red: 0, green: 0.431373, blue: 0.368627, alpha: 1),
            warningLine: ThemeColor(red: 0.498039, green: 0.368627, blue: 0, alpha: 1),
            dangerLine: ThemeColor(red: 0.705882, green: 0.137255, blue: 0.290196, alpha: 1),
            infoLine: ThemeColor(red: 0.121569, green: 0.372549, blue: 0.8, alpha: 1),
            panelGlass: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 0.88),
            panelSolid: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            panelLine: ThemeColor(red: 0.431373, green: 0.501961, blue: 0.639216, alpha: 1),
            panelWell: ThemeColor(red: 0.952941, green: 0.972549, blue: 1, alpha: 1),
            signWorking: ThemeColor(red: 0.498039, green: 0.368627, blue: 0, alpha: 1),
            signSetup: ThemeColor(red: 0.2, green: 0.262745, blue: 0.372549, alpha: 1),
            signQuiet: ThemeColor(red: 0.309804, green: 0.380392, blue: 0.521569, alpha: 1),
            signUnreachable: ThemeColor(red: 0.2, green: 0.262745, blue: 0.372549, alpha: 1),
            agentPilot: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            sceneSky: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 1),
            sceneGround: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            sceneRoad: ThemeColor(red: 0.788235, green: 0.847059, blue: 0.937255, alpha: 1),
            scenePark: ThemeColor(red: 0.862745, green: 0.956863, blue: 0.941176, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.839216, green: 0.894118, blue: 0.980392, alpha: 1),
            sceneTrim: ThemeColor(red: 0.431373, green: 0.501961, blue: 0.639216, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.431373, green: 0.501961, blue: 0.639216, alpha: 1),
            sceneWindowLit: ThemeColor(red: 0.498039, green: 0.368627, blue: 0, alpha: 1),
            sceneWood: ThemeColor(red: 1, green: 0.917647, blue: 0.862745, alpha: 1),
            sceneFloor: ThemeColor(red: 0.952941, green: 0.972549, blue: 1, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 4, s1_5: 6, s2: 8, s2_5: 10, s3: 12, s4: 16, s5: 24, s6: 32, s8: 48, s10: 64),
        radius: Radius(xs: 2, sm: 6, md: 8, mac: 10, lg: 12, xl: 14, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 18, tag: 20, controlXs: 24, controlSm: 28, control: 32, row: 36, touch: 44, controlLg: 48, bar: 56, status: 28, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 16, avatarSm: 24, avatar: 32, blurPanel: 0),
        fontSize: FontSize(axis: 10, label: 11, caption: 12, small: 13, ui: 14, body: 15, input: 16, lede: 17, titleSm: 20, title: 24, titleLg: 32),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.2, camera: 0.4, enter: 0.4)
    )

    /// Ink Studio.
    public static let ink = ThemeTokens(
        contract: contractVersion, id: "ink", name: "Ink Studio", theme: "ink", scheme: .light,
        colors: Colors(
            bg000: ThemeColor(red: 1, green: 0.992157, blue: 0.964706, alpha: 1),
            bg100: ThemeColor(red: 0.972549, green: 0.956863, blue: 0.913725, alpha: 1),
            bg200: ThemeColor(red: 0.933333, green: 0.913725, blue: 0.854902, alpha: 1),
            bg300: ThemeColor(red: 0.909804, green: 0.878431, blue: 0.803922, alpha: 1),
            bg400: ThemeColor(red: 0.870588, green: 0.827451, blue: 0.729412, alpha: 1),
            line100: ThemeColor(red: 0.901961, green: 0.87451, blue: 0.796078, alpha: 1),
            line200: ThemeColor(red: 0.831373, green: 0.796078, blue: 0.713725, alpha: 1),
            line300: ThemeColor(red: 0.513725, green: 0.47451, blue: 0.407843, alpha: 1),
            text100: ThemeColor(red: 0.141176, green: 0.160784, blue: 0.152941, alpha: 1),
            text200: ThemeColor(red: 0.317647, green: 0.345098, blue: 0.329412, alpha: 1),
            text300: ThemeColor(red: 0.380392, green: 0.34902, blue: 0.301961, alpha: 1),
            accent: ThemeColor(red: 0.145098, green: 0.396078, blue: 0.298039, alpha: 1),
            accentHover: ThemeColor(red: 0.098039, green: 0.266667, blue: 0.184314, alpha: 1),
            accentText: ThemeColor(red: 0.137255, green: 0.352941, blue: 0.258824, alpha: 1),
            accentSoft: ThemeColor(red: 0.87451, green: 0.921569, blue: 0.858824, alpha: 1),
            onAccent: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            signal: ThemeColor(red: 0.662745, green: 0.270588, blue: 0.07451, alpha: 1),
            signalSoft: ThemeColor(red: 1, green: 0.917647, blue: 0.862745, alpha: 1),
            success: ThemeColor(red: 0.066667, green: 0.376471, blue: 0.215686, alpha: 1),
            successSoft: ThemeColor(red: 0.85098, green: 0.929412, blue: 0.870588, alpha: 1),
            warning: ThemeColor(red: 0.478431, green: 0.313725, blue: 0, alpha: 1),
            warningSoft: ThemeColor(red: 1, green: 0.952941, blue: 0.780392, alpha: 1),
            info: ThemeColor(red: 0.121569, green: 0.372549, blue: 0.8, alpha: 1),
            focusRing: ThemeColor(red: 0.662745, green: 0.270588, blue: 0.07451, alpha: 1),
            rose: ThemeColor(red: 0.705882, green: 0.137255, blue: 0.290196, alpha: 1),
            roseSoft: ThemeColor(red: 0.988235, green: 0.894118, blue: 0.917647, alpha: 1),
            danger: ThemeColor(red: 0.67451, green: 0.188235, blue: 0.27451, alpha: 1),
            dangerSoft: ThemeColor(red: 0.996078, green: 0.901961, blue: 0.917647, alpha: 1),
            prMerged: ThemeColor(red: 0.423529, green: 0.254902, blue: 0.588235, alpha: 1),
            prClosed: ThemeColor(red: 0.752941, green: 0.14902, blue: 0.231373, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.858824, green: 0.898039, blue: 0.968627, alpha: 1),
            signalNode: ThemeColor(red: 1, green: 0.419608, blue: 0.086275, alpha: 1),
            nodeRing: ThemeColor(red: 0.086275, green: 0.278431, blue: 0.67451, alpha: 1),
            bgGlass: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 0.88),
            scrim: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 0.6),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.16),
            agentClaude: ThemeColor(red: 0.85098, green: 0.466667, blue: 0.341176, alpha: 1),
            agentCodex: ThemeColor(red: 0.478431, green: 0.615686, blue: 1, alpha: 1),
            agentGrok: ThemeColor(red: 0.419608, green: 0.454902, blue: 0.529412, alpha: 1),
            agentGemini: ThemeColor(red: 0.309804, green: 0.556863, blue: 0.968627, alpha: 1),
            agentPi: ThemeColor(red: 0.945098, green: 0.745098, blue: 0.345098, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 0.031373, green: 0.058824, blue: 0.12549, alpha: 1),
            onSignal: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            signalFill: ThemeColor(red: 0.662745, green: 0.270588, blue: 0.07451, alpha: 1),
            request: ThemeColor(red: 0.137255, green: 0.352941, blue: 0.258824, alpha: 1),
            requestFill: ThemeColor(red: 0.145098, green: 0.396078, blue: 0.298039, alpha: 1),
            onRequest: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            select: ThemeColor(red: 0.137255, green: 0.352941, blue: 0.258824, alpha: 1),
            selectFill: ThemeColor(red: 0.145098, green: 0.396078, blue: 0.298039, alpha: 1),
            selectSoft: ThemeColor(red: 0.87451, green: 0.921569, blue: 0.858824, alpha: 1),
            bgInset: ThemeColor(red: 0.972549, green: 0.956863, blue: 0.913725, alpha: 1),
            textDisabled: ThemeColor(red: 0.513725, green: 0.47451, blue: 0.407843, alpha: 1),
            successLine: ThemeColor(red: 0.066667, green: 0.376471, blue: 0.215686, alpha: 1),
            warningLine: ThemeColor(red: 0.478431, green: 0.313725, blue: 0, alpha: 1),
            dangerLine: ThemeColor(red: 0.67451, green: 0.188235, blue: 0.27451, alpha: 1),
            infoLine: ThemeColor(red: 0.121569, green: 0.372549, blue: 0.8, alpha: 1),
            panelGlass: ThemeColor(red: 0.984314, green: 0.992157, blue: 1, alpha: 0.88),
            panelSolid: ThemeColor(red: 0.933333, green: 0.913725, blue: 0.854902, alpha: 1),
            panelLine: ThemeColor(red: 0.513725, green: 0.47451, blue: 0.407843, alpha: 1),
            panelWell: ThemeColor(red: 0.972549, green: 0.956863, blue: 0.913725, alpha: 1),
            signWorking: ThemeColor(red: 0.478431, green: 0.313725, blue: 0, alpha: 1),
            signSetup: ThemeColor(red: 0.317647, green: 0.345098, blue: 0.329412, alpha: 1),
            signQuiet: ThemeColor(red: 0.380392, green: 0.34902, blue: 0.301961, alpha: 1),
            signUnreachable: ThemeColor(red: 0.317647, green: 0.345098, blue: 0.329412, alpha: 1),
            agentPilot: ThemeColor(red: 0.137255, green: 0.352941, blue: 0.258824, alpha: 1),
            sceneSky: ThemeColor(red: 1, green: 0.992157, blue: 0.964706, alpha: 1),
            sceneGround: ThemeColor(red: 0.933333, green: 0.913725, blue: 0.854902, alpha: 1),
            sceneRoad: ThemeColor(red: 0.831373, green: 0.796078, blue: 0.713725, alpha: 1),
            scenePark: ThemeColor(red: 0.85098, green: 0.929412, blue: 0.870588, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.870588, green: 0.827451, blue: 0.729412, alpha: 1),
            sceneTrim: ThemeColor(red: 0.513725, green: 0.47451, blue: 0.407843, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.513725, green: 0.47451, blue: 0.407843, alpha: 1),
            sceneWindowLit: ThemeColor(red: 0.478431, green: 0.313725, blue: 0, alpha: 1),
            sceneWood: ThemeColor(red: 1, green: 0.917647, blue: 0.862745, alpha: 1),
            sceneFloor: ThemeColor(red: 0.972549, green: 0.956863, blue: 0.913725, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 4, s1_5: 6, s2: 8, s2_5: 10, s3: 12, s4: 16, s5: 24, s6: 32, s8: 48, s10: 64),
        radius: Radius(xs: 2, sm: 6, md: 8, mac: 10, lg: 12, xl: 14, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 18, tag: 20, controlXs: 24, controlSm: 28, control: 32, row: 36, touch: 44, controlLg: 48, bar: 56, status: 28, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 16, avatarSm: 24, avatar: 32, blurPanel: 0),
        fontSize: FontSize(axis: 10, label: 11, caption: 12, small: 13, ui: 14, body: 15, input: 16, lede: 17, titleSm: 20, title: 24, titleLg: 32),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.2, camera: 0.4, enter: 0.4)
    )

    /// Workshop Day.
    public static let workshopDay = ThemeTokens(
        contract: contractVersion, id: "workshop-day", name: "Workshop Day", theme: "workshop-day", scheme: .light,
        colors: Colors(
            bg000: ThemeColor(red: 0.92549, green: 0.929412, blue: 0.937255, alpha: 1),
            bg100: ThemeColor(red: 0.972549, green: 0.976471, blue: 0.984314, alpha: 1),
            bg200: ThemeColor(red: 0.984314, green: 0.988235, blue: 0.996078, alpha: 1),
            bg300: ThemeColor(red: 0.984314, green: 0.988235, blue: 0.996078, alpha: 1),
            bg400: ThemeColor(red: 0.992157, green: 0.992157, blue: 1, alpha: 1),
            line100: ThemeColor(red: 0.878431, green: 0.890196, blue: 0.909804, alpha: 1),
            line200: ThemeColor(red: 0.803922, green: 0.823529, blue: 0.85098, alpha: 1),
            line300: ThemeColor(red: 0.494118, green: 0.521569, blue: 0.560784, alpha: 1),
            text100: ThemeColor(red: 0.133333, green: 0.145098, blue: 0.164706, alpha: 1),
            text200: ThemeColor(red: 0.4, green: 0.423529, blue: 0.458824, alpha: 1),
            text300: ThemeColor(red: 0.4, green: 0.423529, blue: 0.458824, alpha: 1),
            accent: ThemeColor(red: 0.145098, green: 0.364706, blue: 0.647059, alpha: 1),
            accentHover: ThemeColor(red: 0.121569, green: 0.309804, blue: 0.54902, alpha: 1),
            accentText: ThemeColor(red: 0.023529, green: 0.368627, blue: 0.827451, alpha: 1),
            accentSoft: ThemeColor(red: 0.886275, green: 0.92549, blue: 0.980392, alpha: 1),
            onAccent: ThemeColor(red: 0.956863, green: 0.968627, blue: 0.992157, alpha: 1),
            signal: ThemeColor(red: 0.705882, green: 0.305882, blue: 0.043137, alpha: 1),
            signalSoft: ThemeColor(red: 0.984314, green: 0.929412, blue: 0.898039, alpha: 1),
            success: ThemeColor(red: 0.058824, green: 0.482353, blue: 0.101961, alpha: 1),
            successSoft: ThemeColor(red: 0.909804, green: 0.976471, blue: 0.905882, alpha: 1),
            warning: ThemeColor(red: 0.580392, green: 0.372549, blue: 0, alpha: 1),
            warningSoft: ThemeColor(red: 0.992157, green: 0.94902, blue: 0.866667, alpha: 1),
            info: ThemeColor(red: 0, green: 0.454902, blue: 0.537255, alpha: 1),
            focusRing: ThemeColor(red: 0.023529, green: 0.368627, blue: 0.827451, alpha: 1),
            rose: ThemeColor(red: 0.72549, green: 0.247059, blue: 0.211765, alpha: 1),
            roseSoft: ThemeColor(red: 1, green: 0.92549, blue: 0.909804, alpha: 1),
            danger: ThemeColor(red: 0.72549, green: 0.247059, blue: 0.211765, alpha: 1),
            dangerSoft: ThemeColor(red: 1, green: 0.92549, blue: 0.909804, alpha: 1),
            prMerged: ThemeColor(red: 0.435294, green: 0.258824, blue: 0.756863, alpha: 1),
            prClosed: ThemeColor(red: 0.752941, green: 0.14902, blue: 0.231373, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.870588, green: 0.976471, blue: 1, alpha: 1),
            signalNode: ThemeColor(red: 0.905882, green: 0.360784, blue: 0, alpha: 1),
            nodeRing: ThemeColor(red: 0.023529, green: 0.368627, blue: 0.827451, alpha: 1),
            bgGlass: ThemeColor(red: 1, green: 0.980392, blue: 0.945098, alpha: 0.909804),
            scrim: ThemeColor(red: 0.92549, green: 0.929412, blue: 0.937255, alpha: 0.721569),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.8),
            agentClaude: ThemeColor(red: 0.760784, green: 0.290196, blue: 0.141176, alpha: 1),
            agentCodex: ThemeColor(red: 0.294118, green: 0.341176, blue: 0.878431, alpha: 1),
            agentGrok: ThemeColor(red: 0.227451, green: 0.25098, blue: 0.282353, alpha: 1),
            agentGemini: ThemeColor(red: 0.066667, green: 0.321569, blue: 1, alpha: 1),
            agentPi: ThemeColor(red: 0.066667, green: 0.478431, blue: 0.611765, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            onSignal: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            signalFill: ThemeColor(red: 0.905882, green: 0.360784, blue: 0, alpha: 1),
            request: ThemeColor(red: 0.690196, green: 0.298039, blue: 0.043137, alpha: 1),
            requestFill: ThemeColor(red: 0.905882, green: 0.360784, blue: 0, alpha: 1),
            onRequest: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            select: ThemeColor(red: 0.023529, green: 0.368627, blue: 0.827451, alpha: 1),
            selectFill: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            selectSoft: ThemeColor(red: 0.023529, green: 0.368627, blue: 0.827451, alpha: 0.101961),
            bgInset: ThemeColor(red: 0.94902, green: 0.956863, blue: 0.968627, alpha: 1),
            textDisabled: ThemeColor(red: 0.603922, green: 0.631373, blue: 0.670588, alpha: 1),
            successLine: ThemeColor(red: 0.607843, green: 0.803922, blue: 0.6, alpha: 1),
            warningLine: ThemeColor(red: 0.85098, green: 0.72549, blue: 0.47451, alpha: 1),
            dangerLine: ThemeColor(red: 0.94902, green: 0.658824, blue: 0.619608, alpha: 1),
            infoLine: ThemeColor(red: 0.45098, green: 0.807843, blue: 0.870588, alpha: 1),
            panelGlass: ThemeColor(red: 1, green: 0.980392, blue: 0.945098, alpha: 0.909804),
            panelSolid: ThemeColor(red: 1, green: 0.980392, blue: 0.952941, alpha: 0.980392),
            panelLine: ThemeColor(red: 0.090196, green: 0.12549, blue: 0.2, alpha: 0.141176),
            panelWell: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.85098),
            signWorking: ThemeColor(red: 0.603922, green: 0.384314, blue: 0, alpha: 1),
            signSetup: ThemeColor(red: 0.541176, green: 0.380392, blue: 0.192157, alpha: 1),
            signQuiet: ThemeColor(red: 0.494118, green: 0.521569, blue: 0.560784, alpha: 1),
            signUnreachable: ThemeColor(red: 0.435294, green: 0.478431, blue: 0.529412, alpha: 1),
            agentPilot: ThemeColor(red: 0.015686, green: 0.313725, blue: 0.956863, alpha: 1),
            sceneSky: ThemeColor(red: 0.862745, green: 0.913725, blue: 0.960784, alpha: 1),
            sceneGround: ThemeColor(red: 0.854902, green: 0.839216, blue: 0.8, alpha: 1),
            sceneRoad: ThemeColor(red: 0.741176, green: 0.72549, blue: 0.690196, alpha: 1),
            scenePark: ThemeColor(red: 0.560784, green: 0.694118, blue: 0.517647, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.937255, green: 0.921569, blue: 0.886275, alpha: 1),
            sceneTrim: ThemeColor(red: 0.788235, green: 0.760784, blue: 0.705882, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.560784, green: 0.615686, blue: 0.690196, alpha: 1),
            sceneWindowLit: ThemeColor(red: 1, green: 0.768627, blue: 0.419608, alpha: 1),
            sceneWood: ThemeColor(red: 0.72549, green: 0.513725, blue: 0.321569, alpha: 1),
            sceneFloor: ThemeColor(red: 0.796078, green: 0.705882, blue: 0.592157, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 3, s1_5: 4, s2: 6, s2_5: 8, s3: 8, s4: 12, s5: 16, s6: 20, s8: 32, s10: 40),
        radius: Radius(xs: 0, sm: 0, md: 0, mac: 0, lg: 0, xl: 0, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 16, tag: 18, controlXs: 24, controlSm: 24, control: 26, row: 24, touch: 44, controlLg: 32, bar: 40, status: 20, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 14, avatarSm: 20, avatar: 24, blurPanel: 18),
        fontSize: FontSize(axis: 11, label: 11, caption: 11, small: 12, ui: 12, body: 13, input: 13, lede: 14, titleSm: 14, title: 16, titleLg: 20),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.25, camera: 0.6, enter: 1.5)
    )

    /// Workshop Night.
    public static let workshopNight = ThemeTokens(
        contract: contractVersion, id: "workshop-night", name: "Workshop Night", theme: "workshop-night", scheme: .dark,
        colors: Colors(
            bg000: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            bg100: ThemeColor(red: 0.090196, green: 0.101961, blue: 0.113725, alpha: 1),
            bg200: ThemeColor(red: 0.113725, green: 0.129412, blue: 0.145098, alpha: 1),
            bg300: ThemeColor(red: 0.141176, green: 0.156863, blue: 0.176471, alpha: 1),
            bg400: ThemeColor(red: 0.168627, green: 0.188235, blue: 0.211765, alpha: 1),
            line100: ThemeColor(red: 0.152941, green: 0.164706, blue: 0.172549, alpha: 1),
            line200: ThemeColor(red: 0.227451, green: 0.243137, blue: 0.258824, alpha: 1),
            line300: ThemeColor(red: 0.454902, green: 0.490196, blue: 0.533333, alpha: 1),
            text100: ThemeColor(red: 0.901961, green: 0.909804, blue: 0.921569, alpha: 1),
            text200: ThemeColor(red: 0.631373, green: 0.658824, blue: 0.694118, alpha: 1),
            text300: ThemeColor(red: 0.52549, green: 0.560784, blue: 0.6, alpha: 1),
            accent: ThemeColor(red: 0.015686, green: 0.482353, blue: 0.956863, alpha: 1),
            accentHover: ThemeColor(red: 0.164706, green: 0.560784, blue: 0.964706, alpha: 1),
            accentText: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            accentSoft: ThemeColor(red: 0.156863, green: 0.215686, blue: 0.282353, alpha: 1),
            onAccent: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            signal: ThemeColor(red: 1, green: 0.407843, blue: 0, alpha: 1),
            signalSoft: ThemeColor(red: 0.219608, green: 0.164706, blue: 0.129412, alpha: 1),
            success: ThemeColor(red: 0.290196, green: 0.603922, blue: 0.290196, alpha: 1),
            successSoft: ThemeColor(red: 0.047059, green: 0.141176, blue: 0.078431, alpha: 1),
            warning: ThemeColor(red: 0.694118, green: 0.505882, blue: 0, alpha: 1),
            warningSoft: ThemeColor(red: 0.141176, green: 0.117647, blue: 0.047059, alpha: 1),
            info: ThemeColor(red: 0, green: 0.592157, blue: 0.678431, alpha: 1),
            focusRing: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            rose: ThemeColor(red: 0.839216, green: 0.411765, blue: 0.364706, alpha: 1),
            roseSoft: ThemeColor(red: 0.164706, green: 0.070588, blue: 0.070588, alpha: 1),
            danger: ThemeColor(red: 0.839216, green: 0.411765, blue: 0.364706, alpha: 1),
            dangerSoft: ThemeColor(red: 0.164706, green: 0.070588, blue: 0.070588, alpha: 1),
            prMerged: ThemeColor(red: 0.701961, green: 0.572549, blue: 0.941176, alpha: 1),
            prClosed: ThemeColor(red: 1, green: 0.419608, blue: 0.478431, alpha: 1),
            macClose: ThemeColor(red: 1, green: 0.372549, blue: 0.341176, alpha: 1),
            macMinimize: ThemeColor(red: 0.996078, green: 0.737255, blue: 0.180392, alpha: 1),
            macZoom: ThemeColor(red: 0.156863, green: 0.784314, blue: 0.25098, alpha: 1),
            macControlEdge: ThemeColor(red: 0, green: 0, blue: 0, alpha: 0.14),
            infoSoft: ThemeColor(red: 0.047059, green: 0.133333, blue: 0.14902, alpha: 1),
            signalNode: ThemeColor(red: 1, green: 0.407843, blue: 0, alpha: 1),
            nodeRing: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            bgGlass: ThemeColor(red: 0.043137, green: 0.078431, blue: 0.145098, alpha: 0.858824),
            scrim: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 0.721569),
            sheen: ThemeColor(red: 1, green: 1, blue: 1, alpha: 0.039216),
            agentClaude: ThemeColor(red: 0.917647, green: 0.411765, blue: 0.254902, alpha: 1),
            agentCodex: ThemeColor(red: 0.521569, green: 0.564706, blue: 1, alpha: 1),
            agentGrok: ThemeColor(red: 0.968627, green: 0.984314, blue: 1, alpha: 1),
            agentGemini: ThemeColor(red: 0.360784, green: 0.545098, blue: 1, alpha: 1),
            agentPi: ThemeColor(red: 0.2, green: 0.705882, blue: 0.870588, alpha: 1),
            logoJavascript: ThemeColor(red: 0.968627, green: 0.87451, blue: 0.117647, alpha: 1),
            logoTypescript: ThemeColor(red: 0.192157, green: 0.470588, blue: 0.776471, alpha: 1),
            logoGo: ThemeColor(red: 0, green: 0.678431, blue: 0.847059, alpha: 1),
            logoSwift: ThemeColor(red: 0.941176, green: 0.317647, blue: 0.219608, alpha: 1),
            logoHtml5: ThemeColor(red: 0.890196, green: 0.309804, blue: 0.14902, alpha: 1),
            logoWhite: ThemeColor(red: 1, green: 1, blue: 1, alpha: 1),
            logoBlack: ThemeColor(red: 0, green: 0, blue: 0, alpha: 1),
            onAgent: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            onSignal: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            signalFill: ThemeColor(red: 1, green: 0.407843, blue: 0, alpha: 1),
            request: ThemeColor(red: 1, green: 0.407843, blue: 0, alpha: 1),
            requestFill: ThemeColor(red: 1, green: 0.407843, blue: 0, alpha: 1),
            onRequest: ThemeColor(red: 0.062745, green: 0.07451, blue: 0.086275, alpha: 1),
            select: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            selectFill: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 1),
            selectSoft: ThemeColor(red: 0.384314, green: 0.67451, blue: 1, alpha: 0.160784),
            bgInset: ThemeColor(red: 0.078431, green: 0.090196, blue: 0.101961, alpha: 1),
            textDisabled: ThemeColor(red: 0.384314, green: 0.415686, blue: 0.454902, alpha: 1),
            successLine: ThemeColor(red: 0.086275, green: 0.360784, blue: 0.133333, alpha: 1),
            warningLine: ThemeColor(red: 0.419608, green: 0.352941, blue: 0.078431, alpha: 1),
            dangerLine: ThemeColor(red: 0.478431, green: 0.141176, blue: 0.141176, alpha: 1),
            infoLine: ThemeColor(red: 0.101961, green: 0.352941, blue: 0.392157, alpha: 1),
            panelGlass: ThemeColor(red: 0.043137, green: 0.078431, blue: 0.145098, alpha: 0.858824),
            panelSolid: ThemeColor(red: 0.035294, green: 0.054902, blue: 0.105882, alpha: 0.980392),
            panelLine: ThemeColor(red: 0.560784, green: 0.705882, blue: 0.901961, alpha: 0.239216),
            panelWell: ThemeColor(red: 0.007843, green: 0.023529, blue: 0.054902, alpha: 0.721569),
            signWorking: ThemeColor(red: 1, green: 0.768627, blue: 0.419608, alpha: 1),
            signSetup: ThemeColor(red: 0.85098, green: 0.654902, blue: 0.4, alpha: 1),
            signQuiet: ThemeColor(red: 0.494118, green: 0.529412, blue: 0.572549, alpha: 1),
            signUnreachable: ThemeColor(red: 0.788235, green: 0.823529, blue: 0.866667, alpha: 1),
            agentPilot: ThemeColor(red: 0.309804, green: 0.52549, blue: 1, alpha: 1),
            sceneSky: ThemeColor(red: 0.039216, green: 0.062745, blue: 0.12549, alpha: 1),
            sceneGround: ThemeColor(red: 0.101961, green: 0.129412, blue: 0.188235, alpha: 1),
            sceneRoad: ThemeColor(red: 0.070588, green: 0.094118, blue: 0.14902, alpha: 1),
            scenePark: ThemeColor(red: 0.121569, green: 0.231373, blue: 0.168627, alpha: 1),
            sceneBuilding: ThemeColor(red: 0.227451, green: 0.258824, blue: 0.321569, alpha: 1),
            sceneTrim: ThemeColor(red: 0.152941, green: 0.180392, blue: 0.235294, alpha: 1),
            sceneWindowDark: ThemeColor(red: 0.078431, green: 0.105882, blue: 0.164706, alpha: 1),
            sceneWindowLit: ThemeColor(red: 1, green: 0.768627, blue: 0.419608, alpha: 1),
            sceneWood: ThemeColor(red: 0.352941, green: 0.207843, blue: 0.129412, alpha: 1),
            sceneFloor: ThemeColor(red: 0.164706, green: 0.113725, blue: 0.090196, alpha: 1)
        ),
        space: Space(s0_5: 2, s1: 3, s1_5: 4, s2: 6, s2_5: 8, s3: 8, s4: 12, s5: 16, s6: 20, s8: 32, s10: 40),
        radius: Radius(xs: 0, sm: 0, md: 0, mac: 0, lg: 0, xl: 0, square: 0, control: 0, panel: 0, window: 0),
        size: Size(kind: 16, tag: 18, controlXs: 24, controlSm: 24, control: 26, row: 24, touch: 44, controlLg: 32, bar: 40, status: 20, mark: 14, led: 6, node: 10, logoSm: 12, logo: 24, icon: 14, avatarSm: 20, avatar: 24, blurPanel: 18),
        fontSize: FontSize(axis: 11, label: 11, caption: 11, small: 12, ui: 12, body: 13, input: 13, lede: 14, titleSm: 14, title: 16, titleLg: 20),
        duration: Duration(micro: 0.09, fast: 0.12, base: 0.2, reveal: 0.2, slow: 0.4, signal: 0.64, blink: 1, pulse: 1.6, wave: 2.2, route: 2.4, stagger: 0.04, char: 0.02, panel: 0.25, camera: 0.6, enter: 1.5)
    )
}
