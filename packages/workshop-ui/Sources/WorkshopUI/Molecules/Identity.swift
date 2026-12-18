import SwiftUI
import UIBase
import WorkshopTheme

/// Who a tile stands for. People are outlined and agents are filled, so they never look alike.
@available(macOS 14, *)
public enum IdentityKind: String, Sendable, CaseIterable, Equatable {
    case `operator`
    case agent

    /// The word shown in the row's tag.
    public var word: String { rawValue }
}

/// The fill of an agent tile. Agent colours identify; they never mean a state.
@available(macOS 14, *)
public enum AvatarFill: String, Sendable, CaseIterable, Equatable {
    case neutral, claude, codex, gemini, grok, pi

    public func color(in theme: ThemeTokens) -> ThemeColor {
        let c = theme.colors
        switch self {
        case .neutral: return c.bg400
        case .claude: return c.agentClaude
        case .codex: return c.agentCodex
        case .gemini: return c.agentGemini
        case .grok: return c.agentGrok
        case .pi: return c.agentPi
        }
    }

    /// Maps an agent's display name, role, or address to its canonical Helms AI cast colour.
    public static func resolve(name: String, role: String? = nil, address: String? = nil) -> AvatarFill {
        let hay = [name, role ?? "", address ?? ""].joined(separator: " ").lowercased()
        if hay.contains("claude") { return .claude }
        if hay.contains("codex") { return .codex }
        if hay.contains("gemini") { return .gemini }
        if hay.contains("grok") { return .grok }
        if hay.contains("pip") || hay.contains("pet") || hay.contains("companion") || hay.range(of: #"\bpi\b"#, options: .regularExpression) != nil {
            return .pi
        }
        if hay.contains("assistant") { return .claude }
        return .neutral
    }
}

/// Tile sizes.
@available(macOS 14, *)
public enum AvatarSize: String, Sendable, CaseIterable, Equatable {
    /// 24pt, for lists, replies and tables.
    case small
    /// 32pt, beside a message.
    case regular

    public func points(in theme: ThemeTokens) -> Double {
        self == .small ? theme.size.avatarSm : theme.size.avatar
    }
}

/// A square tile around a caller-supplied mark. The tile is decoration; the name beside it is the label.
@available(macOS 14, *)
public struct AvatarTile<Mark: View>: InspectableComponent {
    private let kind: IdentityKind
    private let fill: AvatarFill
    private let size: AvatarSize
    private let mark: Mark
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - kind: Operator draws an outline; agent draws a filled tile.
    ///   - fill: The agent's colour. Ignored for operators.
    ///   - size: The tile size.
    ///   - mark: The image or letters, supplied by the caller from its own artwork catalog.
    public init(
        kind: IdentityKind, fill: AvatarFill = .neutral, size: AvatarSize = .small,
        @ViewBuilder mark: () -> Mark
    ) {
        self.kind = kind
        self.fill = fill
        self.size = size
        self.mark = mark()
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "atom.avatar-tile.\(kind.rawValue).\(fill.rawValue)",
            name: "AvatarTile",
            atomicLevel: .atom,
            kind: .control,
            properties: [
                ComponentProperty(name: "kind", value: kind.rawValue, group: "content"),
                ComponentProperty(name: "fill", value: fill.rawValue, group: "style"),
                ComponentProperty(name: "size", value: size.rawValue, group: "style"),
            ]
        )
    }

    public var componentBody: some View {
        let side = size.points(in: theme)
        mark
            .font(theme.monospaced(\.label, weight: .semibold))
            .foregroundStyle(kind == .agent ? theme.color(\.onAgent) : theme.color(\.text100))
            .frame(width: side, height: side)
            .background(kind == .agent ? fill.color(in: theme).color : .clear)
            .surfaceBorder(kind == .agent ? fill.color(in: theme) : theme.colors.line300)
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A presence: a light and the word that says it.
@available(macOS 14, *)
public struct Presence: Sendable, Equatable {
    public let state: StatusLightState
    public let word: String

    public init(_ state: StatusLightState, word: String) {
        self.state = state
        self.word = word
    }
}

/// One person or agent: tile, name, detail line, kind tag and presence.
@available(macOS 14, *)
public struct IdentityRow<Mark: View>: InspectableComponent {
    private let name: String
    private let detail: String?
    private let kind: IdentityKind
    private let fill: AvatarFill
    private let presence: Presence?
    private let mark: Mark
    @Environment(\.workshopTheme) private var theme

    /// - Parameters:
    ///   - name: The display name.
    ///   - detail: A handle, provider or address.
    ///   - kind: Operator or agent.
    ///   - fill: The agent tile's colour.
    ///   - presence: A light and its word, only when the caller knows the state.
    ///   - mark: The tile's content, from the caller's artwork.
    public init(
        name: String, detail: String? = nil, kind: IdentityKind, fill: AvatarFill = .neutral,
        presence: Presence? = nil, @ViewBuilder mark: () -> Mark
    ) {
        self.name = name
        self.detail = detail
        self.kind = kind
        self.fill = fill
        self.presence = presence
        self.mark = mark()
    }

    public var componentDescriptor: ComponentDescriptor {
        var props: [ComponentProperty] = [
            ComponentProperty(name: "kind", value: kind.rawValue, group: "content"),
            ComponentProperty(name: "fill", value: fill.rawValue, group: "style"),
        ]
        if let presence {
            props.append(ComponentProperty(name: "presence", value: presence.state.rawValue, group: "state"))
        }
        return ComponentDescriptor(
            id: "molecule.identity-row.\(TextInput.slug(name))",
            name: "IdentityRow (\(name))",
            atomicLevel: .molecule,
            kind: .control,
            properties: props
        )
    }

    public var componentBody: some View {
        HStack(spacing: theme.space.s2) {
            AvatarTile(kind: kind, fill: fill, size: .small) { mark }
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(theme.font(\.small, weight: .semibold))
                    .foregroundStyle(theme.color(\.text100))
                    .lineLimit(1)
                if let detail {
                    Text(detail)
                        .font(theme.monospaced(\.label))
                        .foregroundStyle(theme.color(\.text300))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let presence {
                StatusLight(state: presence.state, word: presence.word)
            }
            Tag(kind.word)
        }
        .frame(minHeight: theme.size.row)
        .accessibilityElement(children: .combine)
    }
}

/// One member of an avatar stack.
@available(macOS 14, *)
public struct AvatarStackMember: Identifiable, Sendable, Equatable {
    public let id: String
    public let kind: IdentityKind
    public let fill: AvatarFill

    public init(id: String, kind: IdentityKind, fill: AvatarFill = .neutral) {
        self.id = id
        self.kind = kind
        self.fill = fill
    }
}

/// How many tiles a stack shows and how many it counts as "+N".
@available(macOS 14, *)
public struct AvatarStackLayout: Sendable, Equatable {
    public let shown: Int
    public let overflow: Int

    public init(count: Int, limit: Int) {
        let total = max(count, 0)
        let cap = max(limit, 1)
        shown = min(total, cap)
        overflow = total - shown
    }

    /// The overflow label, or nil when every member shows.
    public var overflowLabel: String? { overflow > 0 ? "+\(overflow)" : nil }
}

/// Up to `limit` overlapping tiles and "+N", as one button that opens the participant list.
@available(macOS 14, *)
public struct AvatarStack<Mark: View>: InspectableComponent {
    private let members: [AvatarStackMember]
    private let limit: Int
    private let action: () -> Void
    private let mark: (AvatarStackMember) -> Mark
    @Environment(\.workshopTheme) private var theme

    public init(
        members: [AvatarStackMember], limit: Int = 4, action: @escaping () -> Void,
        @ViewBuilder mark: @escaping (AvatarStackMember) -> Mark
    ) {
        self.members = members
        self.limit = limit
        self.action = action
        self.mark = mark
    }

    public var componentDescriptor: ComponentDescriptor {
        ComponentDescriptor(
            id: "molecule.avatar-stack",
            name: "AvatarStack",
            atomicLevel: .molecule,
            kind: .control,
            properties: [
                ComponentProperty(name: "count", value: "\(members.count)", group: "content"),
                ComponentProperty(name: "limit", value: "\(limit)", group: "layout"),
            ]
        )
    }

    public var componentBody: some View {
        let layout = AvatarStackLayout(count: members.count, limit: limit)
        Button(action: action) {
            HStack(spacing: theme.space.s1_5) {
                HStack(spacing: -theme.space.s1_5) {
                    ForEach(members.prefix(layout.shown)) { member in
                        AvatarTile(kind: member.kind, fill: member.fill, size: .small) { mark(member) }
                            .background(theme.color(\.bg200))
                    }
                }
                if let label = layout.overflowLabel {
                    Text(label)
                        .font(theme.font(\.caption))
                        .foregroundStyle(theme.color(\.text200))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(members.count) participants")
    }
}
