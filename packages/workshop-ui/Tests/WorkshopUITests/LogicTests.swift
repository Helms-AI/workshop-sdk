import CoreGraphics
import SwiftUI
import Testing
import UIBase
import WorkshopTheme
@testable import WorkshopUI

struct ToneTests {
    @Test(arguments: ThemeTokens.all)
    func everyToneResolvesToItsRoles(theme: ThemeTokens) {
        let c = theme.colors
        #expect(theme.style(for: .neutral) == ToneStyle(foreground: c.text200, ground: c.bg300, rule: c.line200,
                                                       isDashed: false))
        #expect(theme.style(for: .accent).ground == c.accentSoft)
        #expect(theme.style(for: .success).foreground == c.success)
        #expect(theme.style(for: .warning).ground == c.warningSoft)
        #expect(theme.style(for: .danger).foreground == c.rose)
        #expect(theme.style(for: .danger).ground == c.roseSoft)
        #expect(theme.style(for: .info).ground == c.infoSoft)
        #expect(theme.style(for: .signal).foreground == c.signal)
        #expect(theme.style(for: .proposed).isDashed)
        #expect(Tone.allCases.filter { theme.style(for: $0).isDashed } == [.proposed])
    }

    @Test func statusLightStatesMapToToneAndMotion() {
        let tones = StatusLightState.allCases.map(\.tone)
        #expect(tones == [.success, .warning, .danger, .accent, .signal, .neutral, .info])
        #expect(StatusLightState.busy.motion == .pulse)
        #expect(StatusLightState.live.motion == .diamond)
        #expect(StatusLightState.allCases.filter { $0.motion == .steady } == [.ok, .warn, .fail, .neutral, .info])
    }

    @Test(arguments: ThemeTokens.all)
    func statusLightColoursFollowTheDesignSystem(theme: ThemeTokens) {
        let c = theme.colors
        #expect(StatusLightState.ok.color(in: theme) == c.success)
        #expect(StatusLightState.warn.color(in: theme) == c.warning)
        #expect(StatusLightState.fail.color(in: theme) == c.rose)
        #expect(StatusLightState.busy.color(in: theme) == c.accentText)
        #expect(StatusLightState.live.color(in: theme) == c.signal)
        #expect(StatusLightState.neutral.color(in: theme) == c.text300)
        #expect(StatusLightState.info.color(in: theme) == c.info)
    }

    @Test func tagNoticeAndFillMappings() {
        #expect(TagTone.allCases.map(\.tone) == [.neutral, .accent, .success, .warning, .danger, .info, .signal, .proposed])
        #expect(NoticeTone.allCases.map(\.tone) == [.info, .success, .warning, .danger])
        #expect(Set(NoticeTone.allCases.map(\.symbol)).count == NoticeTone.allCases.count)
        #expect(NoticeTone.allCases.map(\.spokenName) == ["Note", "Done", "Warning", "Error"])
        let theme = ThemeTokens.helms
        #expect(AvatarFill.allCases.map { $0.color(in: theme) } == [
            theme.colors.bg400, theme.colors.agentClaude, theme.colors.agentCodex, theme.colors.agentGemini,
            theme.colors.agentGrok, theme.colors.agentPi,
        ])
        #expect(AvatarSize.small.points(in: theme) == theme.size.avatarSm)
        #expect(AvatarSize.regular.points(in: theme) == theme.size.avatar)
        #expect(IdentityKind.operator.word == "operator")
        #expect(IdentityKind.agent.word == "agent")
    }

    @Test @MainActor func buttonAppearanceFollowsRoleAndInteraction() {
        let theme = ThemeTokens.helms
        let c = theme.colors
        func look(_ variant: ButtonVariant, hover: Bool = false, press: Bool = false, enabled: Bool = true)
            -> ButtonAppearance {
            .resolve(variant, theme: theme, isHovered: hover, isPressed: press, isEnabled: enabled)
        }
        #expect(look(.primary).fill == c.accent)
        #expect(look(.primary).text == c.onAccent)
        #expect(look(.primary, hover: true).fill == c.accentHover)
        #expect(look(.default).fill == nil)
        #expect(look(.default).border == c.line300)
        #expect(look(.default, hover: true).border == c.accentText)
        #expect(look(.quiet).border == nil)
        #expect(look(.quiet).text == c.text200)
        #expect(look(.quiet, hover: true).fill == c.bg300)
        #expect(look(.destructive).text == c.danger)
        #expect(look(.destructive, hover: true).border == c.danger)
        #expect(look(.default, press: true).offset == Metrics.pressDepth)
        #expect(look(.default, hover: true, press: true, enabled: false).offset == 0)
        #expect(look(.primary, hover: true, enabled: false).fill == c.accent)
        #expect(look(.primary, enabled: false).opacity == Metrics.disabledOpacity)
        #expect(WorkshopButtonStyle(.quiet).size == .regular)
        #expect(WorkshopButtonStyle.workshop(.primary, size: .small).variant == .primary)
        #expect(WorkshopButtonStyle.helms(.primary, size: .small).variant == .primary)
    }

    @Test func selectableRowStatesAndColours() {
        #expect(SelectableRowState.resolve(isSelected: false, isHovered: false) == .rest)
        #expect(SelectableRowState.resolve(isSelected: false, isHovered: true) == .hover)
        #expect(SelectableRowState.resolve(isSelected: true, isHovered: true) == .selected)
        let theme = ThemeTokens.ink
        #expect(SelectableRowAppearance.resolve(.rest, theme: theme).fill == nil)
        #expect(SelectableRowAppearance.resolve(.hover, theme: theme).fill == theme.colors.bg300)
        let selected = SelectableRowAppearance.resolve(.selected, theme: theme)
        #expect(selected.bar == theme.colors.accent)
        #expect(selected.text == theme.colors.accentText)
    }

    @Test func motionReadsThemeDurationsAndHonoursReduceMotion() {
        let theme = ThemeTokens.helms
        #expect(Motion.animation(\.fast, in: theme, reduceMotion: false) == .easeOut(duration: 0.12))
        #expect(Motion.animation(\.fast, in: theme, reduceMotion: true) == nil)
        #expect(Motion.reveal(index: 2, in: theme, reduceMotion: true) == nil)
        #expect(Motion.reveal(index: 2, in: theme, reduceMotion: false)
                == Animation.easeOut(duration: theme.duration.reveal).delay(2 * theme.duration.stagger))
        #expect(Motion.revealDelay(index: -3, in: theme) == 0)
        #expect(Motion.revealDelay(index: 50, in: theme)
                == Double(Motion.maximumStagger) * theme.duration.stagger)
    }
}

struct MoleculeLogicTests {
    @Test func destructiveActionAsksBeforeActingAndOnlyOnce() {
        var state = DestructiveActionState()
        #expect(state.phase == .idle)
        #expect(state.confirm() == .ignored)
        state.request()
        #expect(state.phase == .confirming)
        state.cancel()
        #expect(state.phase == .idle)
        #expect(state.confirm() == .ignored)
        state.request()
        #expect(state.confirm() == .perform)
        #expect(state.phase == .idle)
        #expect(state.confirm() == .ignored)
        let text = DestructiveActionText(trigger: "Disconnect…", question: "Disconnect GitHub?", confirm: "Disconnect")
        #expect(text.cancel == "Cancel")
    }

    @Test func tagDraftAddsTrimmedTextAndRejectsBlanksAndDuplicates() {
        let chips = [TagChip(id: "work/mobile", label: "work > mobile", nestedCount: 2), TagChip(id: "sdk", label: "sdk")]
        #expect(TagDraftCommit.evaluate(draft: "  design \n", existing: chips) == .add("design"))
        #expect(TagDraftCommit.evaluate(draft: "   ", existing: chips) == .empty)
        #expect(TagDraftCommit.evaluate(draft: "sdk", existing: chips) == .duplicate("sdk"))
        #expect(TagDraftCommit.evaluate(draft: "work > mobile", existing: chips) == .duplicate("work > mobile"))
        #expect(TagDraftCommit.add("x").clearsDraft)
        #expect(!TagDraftCommit.empty.clearsDraft)
        #expect(!TagDraftCommit.duplicate("sdk").clearsDraft)
        #expect(chips[0].nestedLabel == "+2 nested")
        #expect(chips[1].nestedLabel == nil)
    }

    @Test func segmentOptionsAcceptTwoToFiveDistinctChoices() throws {
        let two = [SegmentOption(1, label: "One"), SegmentOption(2, label: "Two", count: 4)]
        #expect(try SegmentOptions(two).options.map(\.id) == [1, 2])
        #expect(throws: SegmentOptionsError.count(1)) { try SegmentOptions([SegmentOption(1, label: "One")]) }
        let six = (1...6).map { SegmentOption($0, label: "\($0)") }
        #expect(throws: SegmentOptionsError.count(6)) { try SegmentOptions(six) }
        #expect(throws: SegmentOptionsError.duplicateValue) {
            try SegmentOptions([SegmentOption(1, label: "A"), SegmentOption(1, label: "B")])
        }
        #expect(SegmentOptions<Int>.allowedCount == 2...5)
    }

    @Test func avatarStackShowsUpToTheLimitThenCounts() {
        #expect(AvatarStackLayout(count: 7, limit: 4) == AvatarStackLayout(count: 7, limit: 4))
        #expect(AvatarStackLayout(count: 7, limit: 4).shown == 4)
        #expect(AvatarStackLayout(count: 7, limit: 4).overflowLabel == "+3")
        #expect(AvatarStackLayout(count: 2, limit: 4).overflowLabel == nil)
        #expect(AvatarStackLayout(count: -1, limit: 0).shown == 0)
        #expect(AvatarStackLayout(count: 3, limit: 0).shown == 1)
    }

    @Test func flowLayoutWrapsRows() {
        let sizes = [CGSize(width: 40, height: 20), CGSize(width: 40, height: 24), CGSize(width: 40, height: 20)]
        let wrapped = FlowLayout.arrange(sizes: sizes, width: 90, spacing: 4)
        #expect(wrapped.origins == [CGPoint(x: 0, y: 0), CGPoint(x: 44, y: 0), CGPoint(x: 0, y: 28)])
        #expect(wrapped.size == CGSize(width: 84, height: 48))
        #expect(FlowLayout.arrange(sizes: [], width: 90, spacing: 4).size == .zero)
        let oversized = FlowLayout.arrange(sizes: [CGSize(width: 200, height: 10)], width: 90, spacing: 4)
        #expect(oversized.origins == [.zero])
    }

    @Test func elapsedTimesAndStepTitles() {
        #expect(ElapsedFormat.short(seconds: 0.44) == "0.4s")
        #expect(ElapsedFormat.short(seconds: -2) == "0.0s")
        #expect(ElapsedFormat.short(seconds: 12.9) == "12s")
        #expect(ElapsedFormat.short(seconds: 120) == "2m")
        #expect(ElapsedFormat.short(seconds: 125) == "2m 5s")
        let running = [WorkedStep(id: "a", title: "Ran make check", status: .running)]
        let done = [WorkedStep(id: "a", title: "Ran make check", status: .done(seconds: 3))]
        #expect(WorkedStepsSummary.title(steps: running, elapsedSeconds: 4) == "Working for 4.0s")
        #expect(WorkedStepsSummary.title(steps: done, elapsedSeconds: 12) == "Worked for 12s")
        let statuses: [WorkedStepStatus] = [.running, .done(seconds: 1.5), .failed, .stopped]
        #expect(statuses.map(\.light) == [.busy, .ok, .fail, .neutral])
        #expect(statuses.map(\.word) == ["running", "1.5s", "failed", "stopped"])
    }

    @Test func detailFieldsAndPresenceCarryTheirValues() {
        let field = DetailField(label: "Digest", value: "sha256:abc")
        #expect(field.id == "Digest")
        #expect(Presence(.ok, word: "online") == Presence(.ok, word: "online"))
        let member = AvatarStackMember(id: "rh", kind: .operator)
        #expect(member.fill == .neutral)
        #expect(StreamPhase.allCases.count == 3)
    }

    @Test @MainActor func discardingClipboardAcceptsWrites() {
        DiscardingClipboard().write("ignored")
        #expect(CopyButton.copiedTitle == "Copied")
    }
}

struct SelectTests {
    private let options = [SelectOption("a", title: "Sample workspace"), SelectOption("b", title: "staging")]

    @Test func titleNamesTheSelectedOption() {
        #expect(Select.title(for: "b", in: options, placeholder: "Choose") == "staging")
    }

    @Test func titleFallsBackToThePlaceholderForAMissingValue() {
        #expect(Select.title(for: "gone", in: options, placeholder: "Choose") == "Choose")
        #expect(Select.title(for: nil as String?, in: options, placeholder: "Choose") == "Choose")
    }

    @Test func optionsAreIdentifiedByValue() {
        #expect(options.map(\.id) == ["a", "b"])
    }

    @Test func avatarFillResolvesHelmsCastColours() {
        #expect(AvatarFill.resolve(name: "Claude", role: "assistant") == .claude)
        #expect(AvatarFill.resolve(name: "Kelly", role: "ASSISTANT") == .claude)
        #expect(AvatarFill.resolve(name: "Codex") == .codex)
        #expect(AvatarFill.resolve(name: "Gemini") == .gemini)
        #expect(AvatarFill.resolve(name: "Grok") == .grok)
        #expect(AvatarFill.resolve(name: "Pip", role: "pet") == .pi)
        #expect(AvatarFill.resolve(name: "Robin", role: "PET", address: "example_pet") == .pi)
        #expect(AvatarFill.resolve(name: "CustomPeer", role: "worker") == .neutral)
    }
}

@MainActor
struct ClipboardTests {
    @Test func copyRequiresExplicitWriter() {
        let disconnected = CopyButton(value: "fixture", accessibilityName: "name")
        let connected = CopyButton(value: "fixture", accessibilityName: "name", clipboard: DiscardingClipboard())
        #expect(disconnected.componentDescriptor.properties.contains(
            ComponentProperty(name: "available", value: "false", group: "state")))
        #expect(connected.componentDescriptor.properties.contains(
            ComponentProperty(name: "available", value: "true", group: "state")))
    }
}
