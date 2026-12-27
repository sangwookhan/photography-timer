// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import PTimerKit

enum ExposureWorkspaceLayoutDensity {
    case regular
    case compact
    case dense
    case limitedHeight
}

/// Screen-level layout metrics for the exposure-calculator screen.
///
/// The bottom of the trimmed workspace area is partitioned, top to
/// bottom, into: camera workspace → marker gap → page marker →
/// marker-to-rail gap → timer preview rail → rail bottom margin.
/// The rail footprint is reserved unconditionally so timer presence
/// never reflows the camera workspace; only the rail's *contents*
/// (`CompactTimerCardStripView`) are conditional. When the system side
/// area holds the compact timers as a side rail instead, no strip band
/// is reserved (WORKSPACE-032).
///
/// The screen-level `GeometryReader` is hosted inside the default
/// safe area, so `geometry.size.height` is already safe-area-trimmed
/// and the metrics below partition that trimmed area only.
struct ExposureWorkspaceLayoutMetrics {

    /// Height of the timer preview rail band.
    static let timerStripHeight: CGFloat = BottomSheetCompactDockMetrics.viewportHeight

    /// Distance from the trimmed-area bottom edge to the rail's
    /// bottom edge.
    static let timerStripBottomMargin: CGFloat = 2

    /// Visual gap between the rail's top edge and the page marker's
    /// bottom edge.
    static let pageMarkerToStripGap: CGFloat = 4

    /// Effective vertical footprint of the page marker view.
    static let pageMarkerHeight: CGFloat = 12

    /// Visual gap between the page marker's top edge and the camera
    /// workspace's bottom edge.
    static let workspaceMarkerGap: CGFloat = 4

    /// Total reservation below the camera workspace: marker gap +
    /// marker + marker-to-rail gap + rail + rail bottom margin.
    static let bottomReservation: CGFloat =
        timerStripBottomMargin
        + timerStripHeight
        + pageMarkerToStripGap
        + pageMarkerHeight
        + workspaceMarkerGap

    // MARK: - Page marker

    /// Bottom-anchored y-offset of the page marker. The marker
    /// always sits above the rail's reserved band; its position is
    /// independent of timer presence.
    static func pageMarkerBottomOffset(withSideRail: Bool = false) -> CGFloat {
        if withSideRail {
            return timerStripBottomMargin
        }
        return timerStripBottomMargin
            + timerStripHeight
            + pageMarkerToStripGap
    }

    // MARK: - Timer rail offset

    /// Bottom-anchored y-offset of the rail (boundary background
    /// and, when present, the compact strip cards).
    static func timerStripBottomOffset() -> CGFloat {
        timerStripBottomMargin
    }

    // MARK: - Camera workspace budget

    /// Available height for the camera workspace, derived from the
    /// trimmed `workspaceArea` minus the unconditional bottom
    /// reservation. Safe-area insets are already excluded from
    /// `workspaceArea` and must not be subtracted again here.
    static func availableMainContentHeight(workspaceArea: CGFloat, withSideRail: Bool = false) -> CGFloat {
        workspaceArea - (withSideRail ? bottomReservationWithSideRail : bottomReservation)
    }

    /// Reservation below the camera workspace when the compact timers sit
    /// in a side rail: only the marker gap, the marker and the bottom
    /// margin, so the rail's placement gives the page that height
    /// (WORKSPACE-032).
    static let bottomReservationWithSideRail: CGFloat =
        timerStripBottomMargin
        + pageMarkerHeight
        + workspaceMarkerGap

    /// Minimum workspace budget at which the given density tier is
    /// allowed to render the page without overflowing required
    /// visible content: the tier's complete worst-case content
    /// budget derived from the same style values the page renders
    /// (SHELL-012). Never a hand-tuned constant.
    static func estimatedMainContentHeight(for density: ExposureWorkspaceLayoutDensity) -> CGFloat {
        ExposureWorkspaceMainLayoutStyle(density: density).worstCaseContentBudget.total
    }

    /// Density tier for an available workspace height: the roomiest
    /// tier whose derived worst-case budget the height satisfies,
    /// falling back to the limited-height tier, the only one with shorter
    /// wheels (SHELL-012/063). Exactly the requirement selects its tier;
    /// one point less falls back.
    static func style(forAvailableHeight availableHeight: CGFloat) -> ExposureWorkspaceMainLayoutStyle {
        for style in [ExposureWorkspaceMainLayoutStyle.regular, .compact, .dense] where availableHeight >= style.worstCaseContentBudget.total {
            return style
        }
        return .limitedHeight
    }

    // MARK: - Arrangement

    /// The narrowest readable input column: the smallest supported
    /// iPhone width (375pt) less the page padding, where the filter
    /// row, wheels and notation header were designed to fit. Side by
    /// side needs two of these.
    static let minimumColumnWidth: CGFloat = 343

    /// Space between the inputs and results columns when side by side.
    static let columnGap: CGFloat = 16

    /// Arrangement and tier for the workspace room (SHELL-057/059).
    /// The single column keeps the height-only tier choice whenever a
    /// tier fits, so existing windows are unchanged. Otherwise, when
    /// two readable columns fit the width, the inputs and results sit
    /// side by side at the roomiest tier whose side-by-side budget fits
    /// the height. When neither fits, the limited-height single column is
    /// used.
    static func layout(forAvailableWidth width: CGFloat, height: CGFloat) -> ExposureWorkspaceLayout {
        let tiers: [ExposureWorkspaceMainLayoutStyle] = [.regular, .compact, .dense]
        for style in tiers where height >= style.worstCaseContentBudget.total {
            return ExposureWorkspaceLayout(style: style, arrangement: .singleColumn)
        }
        for style in tiers
        where width - 2 * style.horizontalPadding >= 2 * minimumColumnWidth + columnGap
            && height >= style.worstCaseContentBudget.sideBySideTotal {
            return ExposureWorkspaceLayout(style: style, arrangement: .sideBySide)
        }
        return ExposureWorkspaceLayout(style: .limitedHeight, arrangement: .singleColumn)
    }

    /// The fold-aligned layout for a workspace of `width` x `height`
    /// with an active `fold` in the same coordinates (SHELL-061/062), or
    /// nil when the fold does not cross the page or the content does not
    /// fit beside it at any tier. The fold rectangle already includes
    /// the margins the system asks content to keep. Book: header and
    /// inputs before a vertical fold, results after it; each side needs
    /// its own group's minimum width. Tabletop: name row,
    /// film and results above a horizontal fold, the other inputs below it.
    /// The limited-height tier there applies only above the fold: shorter
    /// wheels below it would not make room above it (SHELL-063).
    static func foldLayout(width: CGFloat, height: CGFloat, fold: CGRect) -> ExposureWorkspaceLayout? {
        let tiers: [ExposureWorkspaceMainLayoutStyle] = [.regular, .compact, .dense, .limitedHeight]
        for style in tiers {
            let budget = style.worstCaseContentBudget
            let pageWidth = width - 2 * style.horizontalPadding
            let pageHeight = height - style.topPadding - style.bottomPadding
            let local = fold.offsetBy(dx: -style.horizontalPadding, dy: -style.topPadding)
            // The limited-height tier answers a lack of height only.
            let roomyStyle = style == .limitedHeight ? .dense : style
            if local.height >= local.width {
                guard local.minX > 0, local.maxX < pageWidth,
                      local.minX >= minimumColumnWidth,
                      pageWidth - local.maxX >= roomyStyle.minimumResultColumnWidth,
                      budget.header + budget.setupGroup <= pageHeight,
                      budget.resultCard <= pageHeight else { continue }
                return ExposureWorkspaceLayout(
                    style: style,
                    arrangement: .book(leadingEnd: local.minX, trailingStart: local.maxX)
                )
            }
            guard local.minY > 0, local.maxY < pageHeight,
                  pageWidth >= minimumColumnWidth,
                  budget.header + budget.filmSetupPart + budget.resultsGap + budget.resultCard <= local.minY,
                  local.maxY + roomyStyle.worstCaseContentBudget.inputsPart <= pageHeight else { continue }
            return ExposureWorkspaceLayout(style: style, inputsStyle: roomyStyle, arrangement: .tabletop(lowerStart: local.maxY))
        }
        return nil
    }

    // MARK: - Text size

    /// The largest text size the camera page follows; above it the page
    /// looks as it does at this size (SHELL-020). It is the largest size
    /// whose worst-case content fits the height `layout` was chosen for,
    /// and the default size when none does, so the main content never
    /// scrolls and the tier never depends on the text size. Past two steps
    /// above the default the wheel controls' title row no longer fits a
    /// phone's width.
    static func maximumTextSize(for layout: ExposureWorkspaceLayout, height: CGFloat, fold: CGRect? = nil) -> DynamicTypeSize {
        [.xxLarge, .xLarge].first { fits(layout, at: $0, height: height, fold: fold) } ?? .large
    }

    private static func fits(_ layout: ExposureWorkspaceLayout, at textSize: DynamicTypeSize, height: CGFloat, fold: CGRect?) -> Bool {
        let style = layout.style
        let budget = style.contentBudget(at: textSize)
        let pageHeight = height - style.topPadding - style.bottomPadding
        switch layout.arrangement {
        case .singleColumn:
            return budget.total <= height
        case .sideBySide:
            return budget.sideBySideTotal <= height
        case .book:
            return max(budget.header + budget.setupGroup, budget.resultCard) <= pageHeight
        case let .tabletop(lowerStart):
            guard let fold else { return false }
            let upper = budget.header + budget.filmSetupPart + budget.resultsGap + budget.resultCard
            return upper <= fold.minY - style.topPadding
                && lowerStart + layout.inputsStyle.contentBudget(at: textSize).inputsPart <= pageHeight
        }
    }
}

/// How a camera page places its inputs and results (SHELL-057/059/062).
enum ExposureWorkspaceArrangement: Equatable {
    /// Name row, Shooting setup group and results stacked in one bounded
    /// column.
    case singleColumn
    /// Name row across the top; the group and the results side by side
    /// below it.
    case sideBySide
    /// Around a vertical fold: the name row and group end at
    /// `leadingEnd` and the results start at `trailingStart`, in page
    /// coordinates.
    case book(leadingEnd: CGFloat, trailingStart: CGFloat)
    /// Around a horizontal fold: the name row, film and results above
    /// it, the other inputs from `lowerStart` down, in page coordinates.
    case tabletop(lowerStart: CGFloat)

    /// Whether the Shooting setup group appears as two bordered parts
    /// (RESET-008).
    var dividesSetupGroup: Bool {
        if case .tabletop = self { true } else { false }
    }

    /// Whether the results follow the group in the same column.
    var placesResultsBelowSetup: Bool {
        switch self {
        case .singleColumn, .tabletop: true
        case .sideBySide, .book: false
        }
    }

    /// Upper bound for the page width so it never stretches without
    /// limit on a wide window. Around a fold the page keeps the full
    /// width so the fold's position stays where the system reports it.
    var maximumWidth: CGFloat {
        switch self {
        case .singleColumn:
            return 600
        case .sideBySide:
            return 1000
        case .book, .tabletop:
            return .infinity
        }
    }
}

/// The tier and arrangement a camera page renders with.
struct ExposureWorkspaceLayout: Equatable {
    let style: ExposureWorkspaceMainLayoutStyle
    /// The tier of the group's inputs part. It differs from `style` only
    /// below a horizontal fold, where the inputs have their own room.
    let inputsStyle: ExposureWorkspaceMainLayoutStyle
    let arrangement: ExposureWorkspaceArrangement

    init(
        style: ExposureWorkspaceMainLayoutStyle,
        inputsStyle: ExposureWorkspaceMainLayoutStyle? = nil,
        arrangement: ExposureWorkspaceArrangement
    ) {
        self.style = style
        self.inputsStyle = inputsStyle ?? style
        self.arrangement = arrangement
    }
}

/// The complete worst-case visible content of one density tier
/// (SHELL-012): every reserved row and region the tier renders when a
/// film with a model selector is chosen, the Target Shutter is active,
/// the ND card carries its label row and one-row status region, and the film
/// result hierarchy is shown — plus page padding and the required
/// minimum result spacer. Built from the style values the page uses
/// (`ExposureWorkspaceMainLayoutStyle.worstCaseContentBudget`), so a
/// style change moves the tier threshold and the layout tests
/// together. Fields are mutable so a test can vary one contribution
/// and observe the total without a parallel formula.
struct ExposureWorkspaceContentBudget: Equatable {
    // Page
    var topPadding: CGFloat
    var bottomPadding: CGFloat
    var resultSpacer: CGFloat

    // Camera name row above the group.
    var nameRow: CGFloat
    var nameRowGap: CGFloat

    // Shooting setup group: its padding above and below, and one divider
    // with its spacing.
    var groupPadding: CGFloat
    var groupDivider: CGFloat

    // Film part: group title row, selector button, model row.
    var groupTitleRow: CGFloat
    var headerContentSpacing: CGFloat
    var filmSelectorButton: CGFloat
    var modelRow: CGFloat

    // Inputs part: active Target Shutter row, then picker header, label
    // row, picker, one-row status region (FILTER-STACK-008: no
    // second-line capacity).
    var targetRow: CGFloat
    var pickerHeader: CGFloat
    var pickerLabelSpacing: CGFloat
    var wheelLabelRow: CGFloat
    var picker: CGFloat
    var wheelBodySpacing: CGFloat
    var statusRegion: CGFloat

    // Result card: the film result hierarchy floor (includes its own
    // block padding).
    var resultsGap: CGFloat
    var resultCardPadding: CGFloat
    var filmResultBlock: CGFloat

    /// The camera name row with the gap below it.
    var header: CGFloat {
        nameRow + nameRowGap
    }

    private var filmContent: CGFloat {
        groupTitleRow + headerContentSpacing + filmSelectorButton + headerContentSpacing + modelRow
    }

    /// The wheel controls: picker header, label row, picker, status row.
    var wheelControls: CGFloat {
        pickerHeader + pickerLabelSpacing + wheelLabelRow + picker + wheelBodySpacing + statusRegion
    }

    private var inputsContent: CGFloat {
        targetRow + groupDivider + wheelControls
    }

    /// The group in one piece.
    var setupGroup: CGFloat {
        filmContent + groupDivider + inputsContent + 2 * groupPadding
    }

    /// The group's film part on its own, above a horizontal fold.
    var filmSetupPart: CGFloat {
        filmContent + 2 * groupPadding
    }

    /// The group's inputs part on its own, below a horizontal fold.
    var inputsPart: CGFloat {
        inputsContent + 2 * groupPadding
    }

    var resultCard: CGFloat {
        filmResultBlock + 2 * resultCardPadding
    }

    /// The tier's eligibility requirement.
    var total: CGFloat {
        topPadding + header + setupGroup + resultsGap + resultCard + resultSpacer + bottomPadding
    }

    /// The requirement when the Shooting setup group and the result card
    /// sit side by side under the camera name row.
    var sideBySideTotal: CGFloat {
        topPadding + header + max(setupGroup, resultCard) + resultSpacer + bottomPadding
    }
}
