// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerCore
import SwiftUI

/// Layout metrics for a result row, injected by the host instead of the app's
/// full layout-style type. Only the values the row needs — the kit never sees
/// the app layout system.
public struct ResultRowLayout: Sendable {
    /// Fixed width of the leading label column.
    public var labelColumnWidth: CGFloat
    /// Font for the dominant primary duration.
    public var primaryFont: Font
    /// Room kept for the subdued seconds, shown or not.
    public var secondsColumnWidth: CGFloat
    /// Minimum row height.
    public var rowMinHeight: CGFloat
    /// Metrics for the trailing start-timer control.
    public var timerAction: TimerActionMetrics

    public init(
        labelColumnWidth: CGFloat,
        primaryFont: Font,
        secondsColumnWidth: CGFloat,
        rowMinHeight: CGFloat,
        timerAction: TimerActionMetrics
    ) {
        self.labelColumnWidth = labelColumnWidth
        self.primaryFont = primaryFont
        self.secondsColumnWidth = secondsColumnWidth
        self.rowMinHeight = rowMinHeight
        self.timerAction = timerAction
    }
}

/// Makes a result row's label a button (FILTER-ND-OFF-003): the host
/// learns when the press starts and ends, and when it is released
/// inside. A press the system cancels — a sideways drag that turns the
/// page, a call — ends without `onActivate`.
public struct ResultRowLabelAction {
    /// Draws the label in the emphasis color: the row is showing its
    /// temporary value.
    public var isEmphasized: Bool
    public var accessibilityLabel: String
    public var accessibilityValue: String
    public var accessibilityHint: String
    public var accessibilityIdentifier: String
    public var onPressChanged: (Bool) -> Void
    public var onActivate: () -> Void

    public init(
        isEmphasized: Bool,
        accessibilityLabel: String,
        accessibilityValue: String,
        accessibilityHint: String,
        accessibilityIdentifier: String,
        onPressChanged: @escaping (Bool) -> Void,
        onActivate: @escaping () -> Void
    ) {
        self.isEmphasized = isEmphasized
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityValue = accessibilityValue
        self.accessibilityHint = accessibilityHint
        self.accessibilityIdentifier = accessibilityIdentifier
        self.onPressChanged = onPressChanged
        self.onActivate = onActivate
    }
}

/// The orange that says ND is off (FILTER-ND-OFF-005), dark enough to
/// read as text: light `#A84A00` (5.8:1 on white, 5.2:1 on `#F2F2F7`),
/// dark `#FF9F0A` (8.3:1 on `#1C1C1E`, 6.8:1 on `#2C2C2E`). System
/// orange is 2.2:1 on white.
public enum NDOffColor {
    public static func text(for colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(red: 1, green: 159 / 255, blue: 10 / 255)
            : Color(red: 168 / 255, green: 74 / 255, blue: 0)
    }
}

private struct ResultRowLabelPressStyle: ButtonStyle {
    let onPressChanged: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Still text while pressed: the off orange stays above
            // 3.9:1 on white and 5.6:1 on the dark card.
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onChange(of: configuration.isPressed) { _, isPressed in
                onPressChanged(isPressed)
            }
    }
}

private struct ResultRowLabel: View {
    /// The smallest comfortable interactive height (SHELL-030).
    static let minimumTargetHeight: CGFloat = 44

    let title: String
    let labelColumnWidth: CGFloat
    let rowMinHeight: CGFloat
    let action: ResultRowLabelAction?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let action {
            // The target reaches above and below a row lower than 44
            // points; the row keeps its height.
            let reach = max(0, (Self.minimumTargetHeight - rowMinHeight) / 2)
            Button(action: action.onActivate) {
                text(color: action.isEmphasized ? NDOffColor.text(for: colorScheme) : Color.accentColor)
                    .frame(minHeight: rowMinHeight)
                    .padding(.vertical, reach)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ResultRowLabelPressStyle(onPressChanged: action.onPressChanged))
            .padding(.vertical, -reach)
            .accessibilityLabel(action.accessibilityLabel)
            .accessibilityValue(action.accessibilityValue)
            .accessibilityHint(action.accessibilityHint)
            .accessibilityIdentifier(action.accessibilityIdentifier)
        } else {
            text(color: .secondary)
        }
    }

    private func text(color: Color) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            // PTIMER-183: English labels keep their intentional two-line
            // layout (an explicit newline in the source string). Localized
            // labels drop that newline in translation and prefer one line,
            // tightening slightly to fit the fixed label column.
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .allowsTightening(true)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: labelColumnWidth, alignment: .leading)
    }
}

/// Shared result row used across No Film and Film modes (PTIMER-172),
/// laid out as fixed structured columns so the primary duration stays
/// stable and dominant:
///
///   [ label column ] [ primary duration ] [ seconds ] [ play ]
///
/// - The label column has a fixed width; the value fills the flexible
///   middle and is right-aligned.
/// - Room for the seconds is kept even when there are none, so the primary
///   does not jump as wheel values cross the ranges that show them.
/// - Where the row is too narrow for both, the seconds move below the
///   primary (`ExposureTimeText`); neither is cut.
/// - The host supplies the value color (and so the kit stays free of any
///   app-specific status palette) plus a `ResultRowLayout`.
public struct ResultValueRow: View {
    /// The value area of the row. `duration` renders the dominant
    /// right-aligned primary plus the subdued seconds; `status`
    /// (non-quantified corrected exposure) renders a short status that
    /// spans the value area, with no seconds column.
    public enum Value: Equatable {
        case duration(ExposureTimeNotation, color: Color)
        case status(text: String, color: Color)
    }

    private let title: String
    private let labelAction: ResultRowLabelAction?
    private let value: Value
    private let valueAccessibilityIdentifier: String
    private let canStartTimer: Bool
    private let onStartTimer: () -> Void
    private let timerAccessibilityIdentifier: String
    private let timerAccessibilityLabel: String
    private let timerAccessibilityHint: String
    private let layout: ResultRowLayout

    /// Space between the row's columns.
    public static let columnSpacing: CGFloat = 8

    public init(
        title: String,
        labelAction: ResultRowLabelAction? = nil,
        value: Value,
        valueAccessibilityIdentifier: String,
        canStartTimer: Bool,
        onStartTimer: @escaping () -> Void,
        timerAccessibilityIdentifier: String,
        timerAccessibilityLabel: String,
        timerAccessibilityHint: String,
        layout: ResultRowLayout
    ) {
        self.title = title
        self.labelAction = labelAction
        self.value = value
        self.valueAccessibilityIdentifier = valueAccessibilityIdentifier
        self.canStartTimer = canStartTimer
        self.onStartTimer = onStartTimer
        self.timerAccessibilityIdentifier = timerAccessibilityIdentifier
        self.timerAccessibilityLabel = timerAccessibilityLabel
        self.timerAccessibilityHint = timerAccessibilityHint
        self.layout = layout
    }

    public var body: some View {
        HStack(spacing: Self.columnSpacing) {
            ResultRowLabel(
                title: title,
                labelColumnWidth: layout.labelColumnWidth,
                rowMinHeight: layout.rowMinHeight,
                action: labelAction
            )

            switch value {
            case let .duration(notation, color):
                ExposureTimeText(
                    notation,
                    primaryFont: layout.primaryFont,
                    secondsFont: .caption,
                    tone: .color(color),
                    alignment: .trailing,
                    reservedSecondsWidth: layout.secondsColumnWidth
                )
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier(valueAccessibilityIdentifier)

            case let .status(text, color):
                // Short status spans the full value area (no seconds
                // column) so it stays readable. The long explanation
                // lives in Reciprocity Details — never in the main card.
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier(valueAccessibilityIdentifier)
            }

            TimerActionButton(
                isEnabled: canStartTimer,
                metrics: layout.timerAction,
                style: .recessed,
                accessibilityLabel: timerAccessibilityLabel,
                accessibilityHint: timerAccessibilityHint,
                accessibilityIdentifier: timerAccessibilityIdentifier,
                action: onStartTimer
            )
        }
        .frame(minHeight: layout.rowMinHeight, alignment: .center)
    }
}
