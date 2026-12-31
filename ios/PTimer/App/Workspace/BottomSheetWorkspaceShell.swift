// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import Combine
import PTimerKit
import PTimerCore
import SwiftUI

/// PTIMER-126 redesign: the closed-state Timers UI is no longer a
/// custom bottom-sheet dock. Timers surface in two screen-level
/// places:
///
/// - When timers exist: `CompactTimerCardStripView` is rendered as a
///   screen-level strip above the bottom safe area. Tapping the
///   strip opens `FullScreenTimersWindow`.
/// - When no timers exist: nothing is rendered for the timer surface
///   at all (no dock, no handle, no title), except `CompactHistoryCard`
///   while History still holds sessions with notes.
///
/// `FullScreenTimersWindow` replaces the former 70%-height bottom
/// sheet for the opened state. It owns the full management surface
/// and is presented via `.fullScreenCover`.
///
/// Types kept from the old shell, used by the new layout:
///
/// - `CompactTimerCardStripView` — screen-level closed-state strip.
/// - `BottomSheetLargeWorkspaceView` — list-rendering body of the
///   opened Timers window. Internal so `FullScreenTimersWindow` can
///   embed it.

/// Screen-level row of compact timer mini-cards. It is rendered
/// outside any dock or sheet container so cards are not clipped.
/// When no timers exist, this strip is not rendered.
struct CompactTimerCardStripView: View {
    let snapshot: BottomSheetWorkspaceSnapshot
    let onItemTap: (UUID) -> Void
    let onOverflowTap: () -> Void
    var soundingAlarmTimerID: UUID?
    var onStopAlarm: () -> Void = {}

    var body: some View {
        Group {
            if snapshot.compactItems.isEmpty {
                EmptyView()
                    .accessibilityIdentifier("main-screen-timer-strip-empty")
            } else {
                ScrollView(
                    BottomSheetCompactDockMetrics.scrollsHorizontally ? .horizontal : .vertical,
                    showsIndicators: false
                ) {
                    LazyHStack(spacing: BottomSheetCompactDockMetrics.cardSpacing) {
                        Color.clear
                            .frame(width: BottomSheetCompactDockMetrics.contentInsets.leading, height: 1)
                            .accessibilityHidden(true)

                        ForEach(snapshot.compactItems) { item in
                            let alarmSounding = item.id == soundingAlarmTimerID
                            CompactTimerMiniCardView(
                                item: item,
                                onTap: {
                                    if alarmSounding {
                                        onStopAlarm()
                                    } else {
                                        onItemTap(item.id)
                                    }
                                },
                                isAlarmSounding: alarmSounding
                            )
                        }

                        if let overflowText = snapshot.compactOverflowText {
                            CompactOverflowMiniCard(
                                text: overflowText,
                                onTap: onOverflowTap
                            )
                        }

                        Color.clear
                            .frame(width: BottomSheetCompactDockMetrics.contentInsets.trailing, height: 1)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, BottomSheetCompactDockMetrics.contentInsets.top)
                }
                .frame(height: BottomSheetCompactDockMetrics.viewportHeight, alignment: .top)
                .accessibilityIdentifier("main-screen-timer-strip")
            }
        }
    }
}

/// The compact summary as a side rail (WORKSPACE-033): the same cards in
/// the same order as the strip, at most three, then the overflow entry.
/// When the rail's length holds fewer complete cards, fewer are shown and
/// the overflow counts the rest; cards are never clipped or compressed,
/// and the rail never scrolls.
struct CompactTimerCardRailView: View {
    let snapshot: BottomSheetWorkspaceSnapshot
    let availableHeight: CGFloat
    let cardWidth: CGFloat
    let onItemTap: (UUID) -> Void
    let onOverflowTap: () -> Void
    var soundingAlarmTimerID: UUID?
    var onStopAlarm: () -> Void = {}

    var body: some View {
        let shownCount = Self.visibleCardCount(
            itemCount: snapshot.compactItems.count,
            hiddenCount: snapshot.hiddenCompactItemCount,
            availableHeight: availableHeight
        )
        let overflow = snapshot.compactItems.count - shownCount + snapshot.hiddenCompactItemCount
        VStack(spacing: BottomSheetCompactDockMetrics.cardSpacing) {
            ForEach(snapshot.compactItems.prefix(shownCount)) { item in
                let alarmSounding = item.id == soundingAlarmTimerID
                CompactTimerMiniCardView(
                    item: item,
                    onTap: {
                        if alarmSounding {
                            onStopAlarm()
                        } else {
                            onItemTap(item.id)
                        }
                    },
                    isAlarmSounding: alarmSounding,
                    cardWidth: cardWidth
                )
            }
            if overflow > 0 {
                CompactOverflowMiniCard(text: "+\(overflow)", onTap: onOverflowTap, cardWidth: cardWidth)
            }
        }
        .accessibilityIdentifier("main-screen-timer-rail")
    }

    /// Complete cards the rail shows for its length: every item when they
    /// and any overflow entry fit, otherwise one slot fewer than fits so
    /// the overflow entry takes the last one.
    static func visibleCardCount(itemCount: Int, hiddenCount: Int, availableHeight: CGFloat) -> Int {
        let spacing = BottomSheetCompactDockMetrics.cardSpacing
        let slots = max(0, Int((availableHeight + spacing) / (BottomSheetCompactDockMetrics.timerCardHeight + spacing)))
        if itemCount + (hiddenCount > 0 ? 1 : 0) <= slots {
            return itemCount
        }
        return max(0, slots - 1)
    }
}

/// Room for the values on a compact card. A side-rail card is narrower than
/// a strip card, so its time left, `Canceled` and total time use more of the
/// width and shrink further to stay whole (WORKSPACE-MINI-008).
struct CompactCardFit {
    static let cardInset: CGFloat = 10
    static let statusIconWidth: CGFloat = 22

    let inset: CGFloat
    let minimumScale: CGFloat
    let totalMinimumScale: CGFloat
    /// Space on each side of the spacer between the status icon and the total.
    let headerSpacing: CGFloat

    /// How far a value reaches past the card's own inset, on each side.
    var outset: CGFloat { Self.cardInset - inset }

    init(cardWidth: CGFloat) {
        let isNarrow = cardWidth < BottomSheetCompactDockMetrics.timerCardWidth
        inset = isNarrow ? 4 : Self.cardInset
        minimumScale = isNarrow ? 0.55 : 0.75
        totalMinimumScale = isNarrow ? 0.55 : 0.7
        headerSpacing = isNarrow ? 0 : 5
    }
}

private struct CompactTimerMiniCardView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isRunningPulseActive = false

    let item: BottomSheetCompactItem
    let onTap: () -> Void
    var isAlarmSounding: Bool = false
    var cardWidth: CGFloat = BottomSheetCompactDockMetrics.timerCardWidth

    private var compactPrimaryTextFont: Font {
        item.status == .completed ? .headline.weight(.bold) : .title3.weight(.bold)
    }

    private var compactPrimaryTextScaleFactor: CGFloat {
        switch item.status {
        case .running, .paused, .canceled: fit.minimumScale
        case .completed: 0.9
        }
    }

    private var fit: CompactCardFit {
        CompactCardFit(cardWidth: cardWidth)
    }

    private var compactPrimaryTextColor: Color {
        item.status == .completed ? .primary.opacity(0.92) : .primary
    }

    private var compactSecondaryTextColor: Color {
        item.status == .completed ? .secondary.opacity(0.52) : .secondary.opacity(0.86)
    }

    private var compactTertiaryTextColor: Color {
        .secondary.opacity(0.72)
    }

    private var compactStatusSymbolFont: Font {
        item.status == .completed ? .caption2.weight(.medium) : .caption.weight(.semibold)
    }

    private var compactStatusSymbolOpacity: Double {
        item.status == .completed ? 0.46 : 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: fit.headerSpacing) {
                ZStack {
                    if shouldAnimateRunningCue {
                        Circle()
                            .fill(statusColor(for: item.status).opacity(isRunningPulseActive ? 0.10 : 0.24))
                            .frame(
                                width: isRunningPulseActive ? 22 : 13,
                                height: isRunningPulseActive ? 22 : 13
                            )

                        Circle()
                            .stroke(statusColor(for: item.status).opacity(isRunningPulseActive ? 0.06 : 0.18), lineWidth: 1)
                            .frame(
                                width: isRunningPulseActive ? 18 : 12,
                                height: isRunningPulseActive ? 18 : 12
                            )
                    }

                    Image(systemName: compactStatusSymbol(for: item.status))
                        .font(compactStatusSymbolFont)
                        .foregroundStyle(statusColor(for: item.status))
                        .scaleEffect(shouldAnimateRunningCue ? (isRunningPulseActive ? 1.08 : 0.92) : 1)
                        .opacity(
                            shouldAnimateRunningCue
                                ? (isRunningPulseActive ? 1 : 0.72)
                                : compactStatusSymbolOpacity
                        )
                }
                .frame(width: CompactCardFit.statusIconWidth, height: 22)
                .animation(
                    shouldAnimateRunningCue
                        ? .easeInOut(duration: 1.1).repeatForever(autoreverses: true)
                        : .default,
                    value: isRunningPulseActive
                )

                Spacer(minLength: 0)

                if let totalText = item.secondaryTotalText {
                    Text(totalText)
                        .font(.caption2)
                        .foregroundStyle(compactSecondaryTextColor)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(fit.totalMinimumScale)
                        .layoutPriority(1)
                }
            }
            .frame(height: 22, alignment: .top)
            .padding(.horizontal, -fit.outset)

            VStack(spacing: 0) {
                Text(item.primaryRemainingText)
                    .font(compactPrimaryTextFont)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .center)
                    .lineLimit(1)
                    .minimumScaleFactor(compactPrimaryTextScaleFactor)
                    .foregroundStyle(compactPrimaryTextColor)
                    .padding(.top, 5)
                    .padding(.horizontal, -fit.outset)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .top)

            if let tertiaryText = item.tertiaryStatusText {
                Text(tertiaryText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(compactTertiaryTextColor)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
            } else if let filmText = item.identityFilmText {
                // Surface the film/digital descriptor inline so the
                // photographer can read identity from the compact
                // card without expanding. Uses the same styling slot
                // the relative-time text occupies for completed
                // timers — only one of the two appears per card.
                Text(filmText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(compactTertiaryTextColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)
                    .padding(.horizontal, 2)
                    .accessibilityIdentifier("bottom-sheet-compact-mini-card-film-\(item.id.uuidString)")
            } else {
                Spacer(minLength: 6)
            }

            if item.showsDecorativeTimeline {
                VStack(spacing: 3) {
                    if let originalScaleLayer = item.originalScaleLayer {
                        CompactProgressBar(
                            progress: originalScaleLayer.fraction,
                            fillColor: originalScaleFillColor,
                            trackColor: originalScaleTrackColor,
                            height: 1
                        )
                    }

                    if let sixtyMinuteLayer = item.sixtyMinuteLayer {
                        CompactProgressBar(
                            progress: sixtyMinuteLayer.fraction,
                            fillColor: sixtyMinuteFillColor,
                            trackColor: sixtyMinuteTrackColor,
                            height: 1
                        )
                    }

                    CompactProgressBar(
                        progress: item.sixtySecondLayer.fraction,
                        fillColor: sixtySecondFillColor,
                        trackColor: sixtySecondTrackColor,
                        height: 1
                    )
                }
                .frame(maxWidth: .infinity, minHeight: 9, alignment: .bottom)
            } else {
                Spacer(minLength: 0)
                    .frame(maxWidth: .infinity, minHeight: 9, alignment: .bottom)
            }

            HStack {
                Spacer(minLength: 0)

                IdentityMarkerBadge(
                    cue: item.identityCue,
                    size: .compact
                )
                .opacity(item.status == .completed ? 0.64 : 1)
            }
            .padding(.top, 3)
            .padding(.trailing, 1)
            .frame(maxWidth: .infinity, minHeight: 10, alignment: .bottomTrailing)
        }
        .padding(.top, 9)
        .padding(.horizontal, CompactCardFit.cardInset)
        .padding(.bottom, 12)
        .frame(
            width: cardWidth,
            height: BottomSheetCompactDockMetrics.timerCardHeight,
            alignment: .topLeading
        )
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isAlarmSounding ? Color.red : statusColor(for: item.status).opacity(0.16),
                    lineWidth: isAlarmSounding ? 2 : 1
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        // The card renders loose text fragments; expose it as one
        // button whose label/value are composed from the snapshot
        // item so VoiceOver announces status + identity + remaining
        // time and the tap action stays reachable (PTIMER-182).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabelText)
        .accessibilityValue(accessibilityValueText)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bottom-sheet-compact-mini-card-\(item.id.uuidString)")
        // While this timer's alarm is sounding, a tap stops it (the strip routes
        // the tap); otherwise it opens/focuses the timer as before.
        .accessibilityHint(
            isAlarmSounding
                ? Text("Alarm sounding. Tap to stop.")
                : Text("Opens the timers window")
        )
        .onTapGesture(perform: onTap)
        .onAppear {
            updateRunningPulse()
        }
        .onChange(of: item.status) { _, _ in
            updateRunningPulse()
        }
        .onChange(of: reduceMotion) { _, _ in
            updateRunningPulse()
        }
    }

    /// Status + identity, mirroring what the card shows visually
    /// (status symbol, slot marker badge, film descriptor).
    private var accessibilityLabelText: String {
        var parts = [statusAccessibilityText(for: item.status), item.identityCue.markerText]
        if let filmText = item.identityFilmText {
            parts.append(filmText)
        }
        return parts.joined(separator: ", ")
    }

    /// Remaining time, plus the relative completion time terminal
    /// cards show in the same slot.
    private var accessibilityValueText: String {
        if let tertiaryText = item.tertiaryStatusText {
            return "\(item.primaryRemainingText), \(tertiaryText)"
        }
        return item.primaryRemainingText
    }

    private var shouldAnimateRunningCue: Bool {
        item.status == .running && !reduceMotion
    }

    private func updateRunningPulse() {
        guard shouldAnimateRunningCue else {
            isRunningPulseActive = false
            return
        }

        isRunningPulseActive = true
    }

    private func compactStatusSymbol(for status: TimerStatus) -> String {
        switch status {
        case .running:
            return "hourglass.bottomhalf.filled"
        case .paused:
            return "pause.fill"
        case .completed:
            return "checkmark"
        case .canceled:
            return "xmark"
        }
    }

    private var sixtySecondFillColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.72)
        case .paused:
            return Color.orange.opacity(0.88)
        case .running:
            return Color.red.opacity(0.92)
        }
    }

    private var sixtySecondTrackColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.16)
        case .paused:
            return Color.orange.opacity(0.16)
        case .running:
            return Color.red.opacity(0.18)
        }
    }

    private var sixtyMinuteFillColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.56)
        case .paused:
            return Color.yellow.opacity(0.72)
        case .running:
            return Color.orange.opacity(0.74)
        }
    }

    private var sixtyMinuteTrackColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.12)
        case .paused:
            return Color.yellow.opacity(0.11)
        case .running:
            return Color.orange.opacity(0.12)
        }
    }

    private var originalScaleFillColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.38)
        case .paused:
            return Color.mint.opacity(0.48)
        case .running:
            return Color.teal.opacity(0.46)
        }
    }

    private var originalScaleTrackColor: Color {
        switch item.status {
        case .completed, .canceled:
            return statusColor(for: item.status).opacity(0.08)
        case .paused:
            return Color.mint.opacity(0.08)
        case .running:
            return Color.teal.opacity(0.08)
        }
    }
}

private struct CompactProgressBar: View {
    let progress: Double
    let fillColor: Color
    let trackColor: Color
    let height: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let clampedProgress = min(max(progress, 0), 1)
            let width = max(geometry.size.width * clampedProgress, clampedProgress > 0 ? height : 0)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor)

                Capsule(style: .continuous)
                    .fill(fillColor)
                    .frame(width: width)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

private struct IdentityMarkerBadge: View {
    let cue: BottomSheetIdentityCue
    let size: IdentityMarkerBadgeSize

    var body: some View {
        Text(cue.markerText)
            .font(size.font)
            .foregroundStyle(identityTintColor(for: cue).opacity(size.foregroundOpacity))
            .lineLimit(1)
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, size.verticalPadding)
            .background(identityTintColor(for: cue).opacity(size.backgroundOpacity))
            .clipShape(Capsule())
            .fixedSize(horizontal: true, vertical: true)
    }
}

private enum IdentityMarkerBadgeSize {
    case compact
    case regular

    var font: Font {
        switch self {
        case .compact:
            return .caption2.weight(.medium)
        case .regular:
            return .caption2.weight(.medium)
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .compact:
            return 3
        case .regular:
            return 5
        }
    }

    var verticalPadding: CGFloat {
        switch self {
        case .compact:
            return 1
        case .regular:
            return 2
        }
    }

    var backgroundOpacity: Double {
        switch self {
        case .compact:
            return 0.06
        case .regular:
            return 0.06
        }
    }

    var foregroundOpacity: Double {
        switch self {
        case .compact:
            return 0.68
        case .regular:
            return 0.68
        }
    }
}

private struct CompactOverflowMiniCard: View {
    let text: String
    let onTap: () -> Void
    var cardWidth: CGFloat = BottomSheetCompactDockMetrics.overflowCardWidth

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 0)

            Text(text)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)

            Text("View all")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(
            width: cardWidth,
            height: BottomSheetCompactDockMetrics.timerCardHeight,
            alignment: .topLeading
        )
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        // Same treatment as the mini cards: one button element so the
        // tap-to-open action is reachable by assistive tech (PTIMER-182).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("View all timers"))
        .accessibilityValue(text)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bottom-sheet-compact-overflow-card")
        .onTapGesture(perform: onTap)
    }
}

/// Takes the place of the timer cards when only sessions with notes remain,
/// so History stays reachable from the shooting screen (WORKSPACE-036).
struct CompactHistoryCard: View {
    let onTap: () -> Void
    var cardWidth: CGFloat = BottomSheetCompactDockMetrics.timerCardWidth

    var body: some View {
        Button(action: onTap) {
            // Large text keeps the title and drops the second line.
            ViewThatFits(in: .vertical) {
                content(showsDetail: true)
                content(showsDetail: false)
            }
            .padding(10)
            .frame(
                width: cardWidth,
                height: BottomSheetCompactDockMetrics.timerCardHeight,
                alignment: .topLeading
            )
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            // The side rail has the same background color as the card.
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(.separator).opacity(0.5), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(TimerWorkspaceSection.historyTitle))
        .accessibilityValue(Text("Session notes"))
        .accessibilityIdentifier("main-screen-history-card")
    }

    private func content(showsDetail: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text(TimerWorkspaceSection.historyTitle)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if showsDetail {
                Text("Session notes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }
}

/// Body of the opened Timers workspace — active + completed sections,
/// per-row actions, and "clear completed" affordance. Embedded in
/// `FullScreenTimersWindow` for the opened state. Kept internal so
/// the screen layer can compose the navigation chrome around it.
struct BottomSheetLargeWorkspaceView: View {
    /// Stable target for the top of the list, where Active starts.
    /// Focusing a row by its own ID could hide the Active title.
    static let activeSectionScrollID = "timers-section-active"

    /// Stable scroll-target identifier for the Recently Completed
    /// section header. Used so the workspace can scroll the section
    /// header (and the `Clear` button) into view when the
    /// photographer drilled in from a completed compact card —
    /// scrolling the first completed row by id would push the
    /// header above the viewport.
    static let recentlyCompletedSectionScrollID = "timers-section-recently-completed"

    let snapshot: BottomSheetWorkspaceSnapshot
    let openFocus: TimersOpenFocus
    let onPauseTimer: (UUID) -> Void
    let onResumeTimer: (UUID) -> Void
    let onCancelTimer: (UUID) -> Void
    let onRemoveTimer: (UUID) -> Void
    let onCloneTimer: (UUID) -> Void
    let onClearCompletedTimers: () -> Void
    let onCollapse: () -> Void
    var soundingAlarmTimerID: UUID?
    var onStopAlarm: () -> Void = {}
    var sessionWorkspace: TimerWorkspaceModel?
    /// Nil where the build has no shooting sessions, so rows show no session
    /// name, cue or link (SESSION-AVAIL-003).
    private var shownSessionWorkspace: TimerWorkspaceModel? {
        sessionWorkspace?.isShootingSessionEnabled == true ? sessionWorkspace : nil
    }
    var onOpenSession: (UUID) -> Void = { _ in }
    var sessionEntries: [ShootingSessionHistoryEntry] = []
    var pendingRepeatReveal: UUID?
    var onRepeatMoveCompleted: (UUID) -> Void = { _ in }
    var onRepeatReveal: (UUID) -> Void = { _ in }
    @State private var newTimerID: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppliedInitialFocus = false
    /// Pending Clone/Cancel/Remove action awaiting confirmation; nil when
    /// no confirmation dialog is shown.
    @State private var pendingConfirm: PendingTimerConfirm?
    /// Whether the "Clear completed timers?" confirmation is shown.
    @State private var showClearConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The `Clear` affordance used to live in a top-level
            // summary strip. That strip was conditionally rendered,
            // which caused the Active section to shift when the
            // first timer completed (PTIMER-126). The button now
            // lives in the Recently Completed section header so
            // Active section position is independent of `Clear`.
            if snapshot.sections.isEmpty && sessionEntries.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("No timers in workspace")
                        .font(.subheadline.weight(.semibold))

                    Text("Return to the calculator and start a timer to see it here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button("Back to Calculator") {
                        onCollapse()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        let entries = TimerWorkspaceListEntry.make(from: snapshot.sections, sessions: sessionEntries)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(entries) { entry in
                                switch entry {
                                case .header(let title, let isHistory):
                                    sectionHeader(title: title, isHistory: isHistory)
                                        .padding(.top, isHistory && snapshot.sections.count > 1 ? 4 : 0)
                                        .background(pendingRepeatReveal != nil && !reduceMotion
                                                    ? Color(.systemBackground) : .clear)
                                        .transition(pendingRepeatReveal != nil && !reduceMotion ? .identity : .opacity)
                                case .timer(let item):
                                    LargeWorkspaceTimerRowView(
                                        item: item,
                                        isFocused: item.id == openFocus.activeTimerID,
                                        onAction: { action in
                                            handle(action: action, for: item.id)
                                        },
                                        isAlarmSounding: item.id == soundingAlarmTimerID,
                                        onStopAlarm: onStopAlarm,
                                        isRepeatingPausedTimer: pendingRepeatReveal != nil && !reduceMotion,
                                        sessionTitle: shownSessionWorkspace?.sessionLabel(for: item.id),
                                        onOpenSession: shownSessionWorkspace?.sessions.membership(for: item.id)
                                            .map { membership in { onOpenSession(membership.sessionID) } }
                                    )
                                    // Animate the row position in the list, while its
                                    // status and controls update together.
                                    .transaction { $0.animation = nil }
                                    .overlay(alignment: .bottomTrailing) {
                                        if item.id == newTimerID {
                                            Text("New")
                                                .font(.caption.weight(.semibold))
                                                .padding(5)
                                                .background(.regularMaterial, in: Capsule())
                                                .padding(8)
                                                .allowsHitTesting(false)
                                        }
                                    }
                                    .geometryGroup()
                                    .opacity(item.id == pendingRepeatReveal ? 0 : 1)
                                    .allowsHitTesting(item.id != pendingRepeatReveal)
                                    .accessibilityHidden(item.id == pendingRepeatReveal)
                                    .id(item.id)
                                    // Keep canceled cards behind the active cards they pass.
                                    .zIndex(pendingRepeatReveal != nil && item.status == .canceled ? -1 : 0)
                                    .transition(.opacity)
                                case .session(let session):
                                    SessionHistoryRowView(entry: session) { onOpenSession(session.sessionID) }
                                        .geometryGroup()
                                        .transition(.opacity)
                                }
                            }
                        }
                        // Reduced motion crossfades complete arrangements;
                        // the normal path retains every row's move identity.
                        .id(reduceMotion ? entries.map(\.id).joined(separator: "|") : "timer-workspace-rows")
                        .transition(.opacity)
                        .transaction(value: pendingRepeatReveal) { transaction in
                            guard let id = pendingRepeatReveal else { return }
                            transaction.addAnimationCompletion(criteria: .removed) {
                                onRepeatMoveCompleted(id)
                            }
                        }
                        .animation(TimerWorkspaceAnimation.movement(reduceMotion: reduceMotion),
                                   value: entries.map(\.id))
                        .onAppear {
                            applyFocusIfNeeded(using: proxy, animated: false)
                        }
                        .onChange(of: openFocus) { _, _ in
                            applyFocusIfNeeded(using: proxy, animated: true)
                        }
                        // Anchor the scroll to the whole list so a header
                        // moving during a reorder cannot affect the target.
                        .id(Self.activeSectionScrollID)
                    }
                    .padding(.top, 2)
                    .padding(.bottom, 8)
                    .accessibilityIdentifier("bottom-sheet-large-workspace")
                }
            }
        }
        .task(id: newTimerID) {
            guard newTimerID != nil else { return }
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            newTimerID = nil
        }
        .confirmationDialog(
            pendingConfirm.map { confirmTitle(for: $0.action) } ?? "",
            isPresented: Binding(
                get: { pendingConfirm != nil },
                set: { presented in if !presented { pendingConfirm = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingConfirm
        ) { pending in
            Button(confirmButtonTitle(for: pending.action), role: confirmRole(for: pending.action)) {
                execute(pending)
                pendingConfirm = nil
            }
        } message: { pending in
            Text(confirmMessage(for: pending))
        }
        .alert(
            "Clear completed timers?",
            isPresented: $showClearConfirm
        ) {
            Button("Clear", role: .destructive) {
                onClearCompletedTimers()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Completed timer records will be removed. Canceled timers will be kept.")
        }
    }

    @ViewBuilder
    private func sectionHeader(title: String, isHistory: Bool) -> some View {
        let header = HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            if isHistory, snapshot.offersHistoryClear {
                Button("Clear") {
                    showClearConfirm = true
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .accessibilityIdentifier("bottom-sheet-clear-completed-button")
            }
        }

        if isHistory {
            header.id(Self.recentlyCompletedSectionScrollID)
        } else {
            header
        }
    }

    private func applyFocusIfNeeded(using proxy: ScrollViewProxy, animated: Bool) {
        let scroll: (() -> Void)?
        switch openFocus {
        case .none:
            scroll = nil
        case .activeSection:
            // Always scroll to the Active section header — the
            // optional highlighted timer id is *not* used as a
            // scroll anchor (which would push the section title
            // above the viewport).
            scroll = {
                proxy.scrollTo(Self.activeSectionScrollID, anchor: .top)
            }
        case .recentlyCompletedSection:
            // Land on the section header so the `Recently Completed`
            // title and `Clear` button stay visible after opening.
            scroll = {
                proxy.scrollTo(Self.recentlyCompletedSectionScrollID, anchor: .top)
            }
        }

        guard let scroll else {
            return
        }

        if !animated && hasAppliedInitialFocus {
            return
        }

        if animated, let id = pendingRepeatReveal, openFocus.activeTimerID == id {
            if reduceMotion {
                scroll()
                revealRepeat(id)
            } else {
                withAnimation(.easeInOut(duration: 0.22), completionCriteria: .logicallyComplete) {
                    scroll()
                } completion: {
                    guard pendingRepeatReveal == id else { return }
                    revealRepeat(id)
                }
            }
        } else if animated && !reduceMotion {
            withAnimation(.easeInOut(duration: 0.22)) { scroll() }
        } else {
            scroll()
            hasAppliedInitialFocus = true
        }
    }

    private func revealRepeat(_ id: UUID) {
        withAnimation(.easeIn(duration: 0.18)) {
            newTimerID = id
            onRepeatReveal(id)
        }
    }

    private func handle(action: BottomSheetLargeAction, for id: UUID) {
        switch action {
        case .pause:
            onPauseTimer(id)
        case .resume:
            onResumeTimer(id)
        case .clone, .cancel, .remove:
            // Clone, Cancel, and Remove confirm before running (parity with
            // Android). Pause/Resume stay immediate.
            pendingConfirm = PendingTimerConfirm(action: action, timerID: id)
        }
    }

    private func execute(_ pending: PendingTimerConfirm) {
        switch pending.action {
        case .clone:
            onCloneTimer(pending.timerID)
        case .cancel:
            onCancelTimer(pending.timerID)
        case .remove:
            onRemoveTimer(pending.timerID)
        case .pause, .resume:
            break
        }
    }

    private func confirmTitle(for action: BottomSheetLargeAction) -> String {
        switch action {
        case .clone:
            return String(localized: "Repeat shot?")
        case .cancel:
            return String(localized: "Cancel timer?")
        case .remove:
            return String(localized: "Remove timer?")
        case .pause, .resume:
            return ""
        }
    }

    private func confirmButtonTitle(for action: BottomSheetLargeAction) -> String {
        switch action {
        case .clone:
            return String(localized: "Repeat Shot")
        case .cancel:
            return String(localized: "Cancel Timer")
        case .remove:
            return String(localized: "Remove")
        case .pause, .resume:
            return ""
        }
    }

    private func confirmRole(for action: BottomSheetLargeAction) -> ButtonRole? {
        switch action {
        case .cancel, .remove:
            return .destructive
        case .clone, .pause, .resume:
            return nil
        }
    }

    private func confirmMessage(for pending: PendingTimerConfirm) -> String {
        switch pending.action {
        case .clone:
            if snapshot.sections.contains(where: { section in
                section.items.contains { $0.status == .paused }
            }) {
                return String(localized: "A new timer will start with the same settings. All paused timers will be canceled and moved to History.")
            }
            return String(localized: "A new timer will start with the same settings. This record will stay unchanged.")
        case .cancel:
            return String(localized: "This timer will be marked as canceled and moved to history.")
        case .remove:
            return String(localized: "This timer record will be removed.")
        case .pause, .resume:
            return ""
        }
    }
}

/// A pending Clone/Cancel/Remove action awaiting confirmation in the
/// workspace shell.
private struct PendingTimerConfirm: Identifiable {
    let action: BottomSheetLargeAction
    let timerID: UUID
    var id: UUID { timerID }
}

/// A session whose timers were all removed but whose note remains.
struct SessionHistoryRowView: View {
    let entry: ShootingSessionHistoryEntry
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                    if let noteText = entry.noteText {
                        Text(noteText.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.subheadline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    } else {
                        Text("Note could not be read")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Text("Created \(entry.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Open shooting session")
        .accessibilityIdentifier("history-session-\(entry.sessionID.uuidString)")
    }
}

struct LargeWorkspaceTimerRowView: View {
    let item: BottomSheetLargeItem
    let isFocused: Bool
    let onAction: (BottomSheetLargeAction) -> Void
    var isAlarmSounding: Bool = false
    var onStopAlarm: () -> Void = {}
    var isRepeatingPausedTimer = false
    var sessionTitle: String?
    var onOpenSession: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            informationRegion
            actionRegion
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            isAlarmSounding
                ? Color.red.opacity(0.10)
                : (isFocused
                    ? statusColor(for: item.status).opacity(0.04)
                    : Color(.secondarySystemBackground))
        )
        .background(isRepeatingPausedTimer ? Color(.secondarySystemBackground) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isAlarmSounding ? Color.red : statusColor(for: item.status).opacity(isFocused ? 0.22 : 0.12),
                    lineWidth: isAlarmSounding ? 2 : (isFocused ? 1.5 : 1)
                )
                .allowsHitTesting(false)
        )
    }

    private var informationRegion: some View {
        Group {
            if isAlarmSounding {
                Button(action: onStopAlarm) {
                    rowInformation.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                rowInformation
                    .accessibilityElement(children: .combine)
            }
        }
        .accessibilityLabel(item.voiceOverLabel)
        .accessibilityValue(informationAccessibilityValue)
        .accessibilityIdentifier(rowAccessibilityIdentifier)
        .ifLet(onOpenSession) { view, openSession in
            view.accessibilityAction(named: Text("Open shooting session"), openSession)
        }
    }

    private var informationAccessibilityValue: String {
        [
            item.remainingText,
            item.resumeNoticeText,
            item.cancellationReasonText,
            item.timingText,
            isAlarmSounding ? String(localized: "Alarm sounding — tap to stop") : nil
        ]
        .compactMap { $0 }
        .joined(separator: ". ")
    }

    @ViewBuilder
    private var actionRegion: some View {
        if !item.actions.isEmpty {
            HStack(spacing: 8) {
                ForEach(item.actions, id: \.rawValue) { action in
                    LargeActionButton(action: action, tint: tint(for: action), onTap: { onAction(action) })
                }

            }
        }
    }

    private func titleLine(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("bottom-sheet-large-row-title-\(item.id.uuidString)")
            if let sessionTitle {
                Text(sessionTitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(onOpenSession == nil ? Color.secondary : Color.accentColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var rowInformation: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    if let title = item.title {
                        if let onOpenSession, !isAlarmSounding {
                            Button(action: onOpenSession) { titleLine(title) }
                                .buttonStyle(.plain)
                                .contentShape(Rectangle().inset(by: -12))
                                .accessibilityHint("Open shooting session")
                                .accessibilityIdentifier("timer-session-\(item.id.uuidString)")
                        } else {
                            titleLine(title)
                        }
                    }
                    if item.exposureSourceLabel != nil {
                        // One line, so the card keeps its height
                        // (WORKSPACE-CARD-010).
                        TimerExposureLine(
                            item: item,
                            font: .caption,
                            secondsFont: .caption2,
                            timeKeepsOneLine: true
                        )
                        .accessibilityIdentifier("bottom-sheet-large-row-subtitle-\(item.id.uuidString)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                StatusChip(
                    status: item.status,
                    label: item.cancellationReasonText ?? item.statusLabel,
                    size: .regular
                )
            }

            VStack(alignment: .trailing, spacing: 2) {
                if let totalDurationText = item.totalDurationText {
                    Text(totalDurationText)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }

                // Primary timer-state value. The number is the
                // protagonist; the "left" qualifier (running/paused) is
                // smaller and lighter, and terminal "Done"/"Canceled" is
                // toned down so it never reads heavier than a running
                // countdown. Lower scale floor keeps long values like
                // "16:09:49.829 left" on one line (PTIMER-198).
                primaryStateValue
                    .contentTransition(isRepeatingPausedTimer ? .identity : .opacity)
                    .animation(isRepeatingPausedTimer ? nil : .easeOut(duration: 0.16),
                               value: item.status == .canceled)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }

            if item.timingText != nil || item.contextText != nil || item.filterReferenceText != nil {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let timingText = item.timingText {
                            // One existing metadata line in every runtime
                            // state. Overlaid text cannot resize the slot.
                            Text(" ")
                                .font(.footnote)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .overlay(alignment: .leading) {
                                    Text(isAlarmSounding
                                         ? String(localized: "Alarm sounding — tap to stop")
                                         : (item.resumeCountdownText ?? item.remainingAtCancellationText ?? timingText))
                                        .font(.footnote)
                                        .monospacedDigit()
                                        .foregroundStyle(isAlarmSounding ? .red : (item.resumeCountdownText == nil ? .secondary : .orange))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .accessibilityIdentifier("timer-metadata-\(item.id.uuidString)")
                                }
                        }

                        if let contextText = item.contextText {
                            // Basis line: a touch more contrast than
                            // before (.secondary, still smaller than the
                            // timing line) so Base/ND/Adj reads at a
                            // glance without competing with the primary.
                            Text(contextText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        if let filterReferenceText = item.filterReferenceText {
                            // Start-time Filter Set reference (Filter
                            // Set contract): descriptive only, same
                            // caption style as the basis line, two lines
                            // so set and item names stay readable.
                            Text(filterReferenceText)
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .lineLimit(2)
                                .truncationMode(.tail)
                        }
                    }

                    Spacer(minLength: 0)

                    // Stable per-timer sequence number, placed in the
                    // existing trailing space beside the identity badge so
                    // repeated same-camera/film timers stay distinguishable
                    // without adding a row.
                    Text(item.sequenceNumberText)
                        .font(.caption.monospacedDigit())
                        // Neutral gray, one step up from the faded metadata
                        // (.tertiary) so the number is readable at a glance
                        // while staying secondary to the title and badge.
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Timer \(item.sequenceNumberText)")

                    IdentityMarkerBadge(
                        cue: item.identityCue,
                        size: .regular
                    )
                }
            }

            ProgressView(value: item.progress)
                .tint(statusColor(for: item.status))
                .opacity(0.88)
        }
    }

    /// Composed primary timer-state value (PTIMER-198). Running/paused:
    /// the remaining number is dominant and the word around it ("left") is
    /// a smaller, lighter qualifier. Completed/canceled: the terminal word
    /// is rendered lighter than a running countdown so it stays clear
    /// without dominating a stack of history cards.
    private var primaryStateValue: Text {
        switch item.status {
        case .running, .paused:
            return item.remaining.runs[TimeLeftAttribute.self].reduce(Text(verbatim: "")) { text, run in
                let part = Text(AttributedString(item.remaining[run.1]))
                return text + (run.0 == true
                    ? part.font(.title3.weight(.semibold)).monospacedDigit()
                    : part.font(.footnote.weight(.regular)).foregroundColor(.secondary))
            }
        case .completed, .canceled:
            return Text(item.remainingText)
                .font(.title3.weight(.regular))
                .foregroundColor(.secondary)
        }
    }

    private var rowAccessibilityIdentifier: String {
        if isFocused {
            return "bottom-sheet-large-row-focused-\(item.id.uuidString)"
        }

        return "bottom-sheet-large-row-\(item.id.uuidString)"
    }

    private func tint(for action: BottomSheetLargeAction) -> Color {
        switch action {
        case .pause:
            return .orange
        case .resume, .clone:
            return .blue
        case .cancel, .remove:
            return .secondary
        }
    }
}

/// `Reciprocity 03:20 (200s)`: the exposure source and the final exposure
/// value. The source label truncates before the time does.
struct TimerExposureLine: View {
    let item: BottomSheetLargeItem
    let font: Font
    let secondsFont: Font
    var timeKeepsOneLine = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(item.exposureSourceLabel ?? "")
                .font(font)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            if let notation = item.exposureNotation {
                ExposureTimeText(notation, primaryFont: font, secondsFont: secondsFont, tone: .secondary)
                    .fixedSize(horizontal: timeKeepsOneLine, vertical: false)
                    .layoutPriority(1)
            }
        }
    }
}

private extension View {
    @ViewBuilder
    func `if`<Content: View>(
        _ condition: Bool,
        transform: (Self) -> Content
    ) -> some View {
        if condition {
            transform(self)
        } else {
            self
        }
    }

    @ViewBuilder
    func ifLet<Value, Content: View>(
        _ value: Value?,
        transform: (Self, Value) -> Content
    ) -> some View {
        if let value {
            transform(self, value)
        } else {
            self
        }
    }
}

private struct LargeActionButton: View {
    let action: BottomSheetLargeAction
    let tint: Color
    let onTap: () -> Void

    var body: some View {
        Group {
            if action == .remove || action == .cancel {
                Button(action.title) {
                    onTap()
                }
                .buttonStyle(BorderedButtonStyle())
            } else {
                Button(action.title) {
                    onTap()
                }
                .buttonStyle(BorderedProminentButtonStyle())
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: true)
        .tint(tint)
        .controlSize(.small)
    }
}

private struct StatusChip: View {
    let status: TimerStatus
    let label: String
    let size: StatusChipSize

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusColor(for: status))
                .frame(width: size.dotSize, height: size.dotSize)

            Text(label)
                .font(size.font)
                .foregroundStyle(statusColor(for: status))
                .lineLimit(1)
        }
        .padding(.horizontal, size.horizontalPadding)
        .padding(.vertical, size.verticalPadding)
        .background(statusColor(for: status).opacity(0.12))
        .clipShape(Capsule())
        .fixedSize(horizontal: true, vertical: true)
    }
}

private enum StatusChipSize {
    case compact
    case regular

    var dotSize: CGFloat {
        switch self {
        case .compact:
            return 6
        case .regular:
            return 7
        }
    }

    var horizontalPadding: CGFloat {
        switch self {
        case .compact:
            return 7
        case .regular:
            return 8
        }
    }

    var verticalPadding: CGFloat {
        switch self {
        case .compact:
            return 4
        case .regular:
            return 5
        }
    }

    var font: Font {
        switch self {
        case .compact:
            return .caption2.weight(.semibold)
        case .regular:
            return .caption.weight(.semibold)
        }
    }
}

enum BottomSheetIdentityPalette {

    static func color(for slot: Int) -> Color {
        switch normalized(slot) {
        case 0:
            return Color(red: 0.14, green: 0.43, blue: 0.78)
        case 1:
            return Color(red: 0.00, green: 0.53, blue: 0.60)
        case 2:
            return Color(red: 0.74, green: 0.27, blue: 0.40)
        case 3:
            return Color(red: 0.43, green: 0.34, blue: 0.72)
        case 4:
            return Color(red: 0.55, green: 0.39, blue: 0.25)
        default:
            return Color(red: 0.10, green: 0.56, blue: 0.73)
        }
    }

    private static func normalized(_ slot: Int) -> Int {
        ((slot % BottomSheetIdentityCue.tintSlotCount) + BottomSheetIdentityCue.tintSlotCount) % BottomSheetIdentityCue.tintSlotCount
    }
}

private func identityTintColor(for cue: BottomSheetIdentityCue) -> Color {
    BottomSheetIdentityPalette.color(for: cue.tintSlot)
}

/// Spoken status for the compact mini card. Reuses the same
/// localization keys as the workspace snapshot's visible status
/// label so VoiceOver wording matches the opened Timers window.
private func statusAccessibilityText(for status: TimerStatus) -> String {
    switch status {
    case .running:
        return String(localized: "Running")
    case .paused:
        return String(localized: "Paused")
    case .completed:
        return String(localized: "Done")
    case .canceled:
        return String(localized: "Canceled")
    }
}

private func statusColor(for status: TimerStatus) -> Color {
    switch status {
    case .running:
        return .green
    case .paused:
        return .orange
    case .completed, .canceled:
        return .gray
    }
}

/// Full-screen Timers management window (PTIMER-126). Replaces the
/// former 70%-height bottom sheet for the opened state. Wraps the
/// existing list-rendering body in a `NavigationStack` with a title
/// and an explicit close button — opening Timers no longer takes a
/// fractional slice of the screen.
struct FullScreenTimersWindow: View {
    let snapshot: BottomSheetWorkspaceSnapshot
    let openFocus: TimersOpenFocus
    let onPauseTimer: (UUID) -> Void
    let onResumeTimer: (UUID) -> Void
    let onCancelTimer: (UUID) -> Void
    let onRemoveTimer: (UUID) -> Void
    let onCloneTimer: (UUID) -> Void
    let onClearCompletedTimers: () -> Void
    let onClose: () -> Void
    var soundingAlarmTimerID: UUID?
    var onStopAlarm: () -> Void = {}
    var cancellationNoticeModel: TimerCancellationNoticeModel?

    var sessionWorkspace: TimerWorkspaceModel?
    @State private var sessionPath: [UUID] = []
    var pendingRepeatReveal: UUID?
    var onRepeatMoveCompleted: (UUID) -> Void = { _ in }
    var onRepeatReveal: (UUID) -> Void = { _ in }

    var body: some View {
        NavigationStack(path: $sessionPath) {
            VStack(spacing: 0) {
                timerList
                if let sessionWorkspace, sessionWorkspace.isShootingSessionEnabled,
                   sessionWorkspace.sessions.hasPendingAssignments {
                    Button("Retry session assignment") { sessionWorkspace.retrySessionAssignments() }
                        .buttonStyle(.bordered)
                        .padding(.bottom, 8)
                }
                // Give the notice its own space so it cannot intercept row actions.
                if let cancellationNoticeModel {
                    TimerCancellationNoticeView(model: cancellationNoticeModel)
                }
            }
            .navigationDestination(for: UUID.self) { sessionID in
                if let sessionWorkspace, sessionWorkspace.isShootingSessionEnabled {
                    ShootingSessionDetailView(
                        title: sessionWorkspace.sessions.title(for: sessionID),
                        sections: sessionWorkspace.sessions.sections(for: sessionID, from: snapshot),
                        noteModel: sessionWorkspace.makeNoteModel(for: sessionID)
                    )
                }
            }
            .navigationTitle(BottomSheetWorkspaceCopy.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onClose()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("Close timers"))
                    .accessibilityIdentifier("full-screen-timers-close-button")
                }
            }
        }
        .modifier(TimerStartFailureModifier(workspace: sessionWorkspace))
        .accessibilityIdentifier("full-screen-timers-window")
    }

    private var timerList: some View {
        BottomSheetLargeWorkspaceView(
            snapshot: snapshot,
            openFocus: openFocus,
            onPauseTimer: onPauseTimer,
            onResumeTimer: onResumeTimer,
            onCancelTimer: onCancelTimer,
            onRemoveTimer: onRemoveTimer,
            onCloneTimer: onCloneTimer,
            onClearCompletedTimers: onClearCompletedTimers,
            onCollapse: onClose,
            soundingAlarmTimerID: soundingAlarmTimerID,
            onStopAlarm: onStopAlarm,
            sessionWorkspace: sessionWorkspace,
            onOpenSession: { sessionPath.append($0) },
            sessionEntries: sessionWorkspace?.sessionEntries ?? [],
            pendingRepeatReveal: pendingRepeatReveal,
            onRepeatMoveCompleted: onRepeatMoveCompleted,
            onRepeatReveal: onRepeatReveal
        )
        .padding(.horizontal, 18)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}
