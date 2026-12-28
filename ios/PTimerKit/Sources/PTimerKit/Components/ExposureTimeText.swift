// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import PTimerCore
import SwiftUI

/// Color of an exposure time's primary value. The seconds in parentheses
/// are always more subdued (EXPOSURE-067).
public enum ExposureTimeTone: Equatable {
    case primary
    /// For a line that is already subdued as a whole.
    case secondary
    case color(Color)

    var primaryStyle: AnyShapeStyle {
        switch self {
        case .primary: AnyShapeStyle(.primary)
        case .secondary: AnyShapeStyle(.secondary)
        case .color(let color): AnyShapeStyle(color)
        }
    }

    /// Beside secondary text, `.tertiary` is too faint to read at these
    /// sizes. `LockScreenTimerNameLine` draws the same color.
    var secondsStyle: AnyShapeStyle {
        self == .secondary ? AnyShapeStyle(.secondary.opacity(0.8)) : AnyShapeStyle(.secondary)
    }
}

/// Draws one exposure time: the primary value followed by the smaller,
/// subdued seconds. When both do not fit on one line, the whole
/// parenthesized part moves below; it is never shrunk, split or cut
/// (EXPOSURE-067).
public struct ExposureTimeText: View {
    /// The smallest scale the primary value may shrink to once it has a
    /// line of its own.
    public static let primaryMinimumScaleFactor: CGFloat = 0.75

    private let notation: ExposureTimeNotation
    private let primaryFont: Font
    private let secondsFont: Font
    private let tone: ExposureTimeTone
    private let alignment: HorizontalAlignment
    private let reservedSecondsWidth: CGFloat?

    /// `reservedSecondsWidth` keeps at least that much room for the seconds
    /// even when there are none, so the primary value stays in place while
    /// its value changes.
    public init(
        _ notation: ExposureTimeNotation,
        primaryFont: Font,
        secondsFont: Font,
        tone: ExposureTimeTone = .primary,
        alignment: HorizontalAlignment = .leading,
        reservedSecondsWidth: CGFloat? = nil
    ) {
        self.notation = notation
        self.primaryFont = primaryFont
        self.secondsFont = secondsFont
        self.tone = tone
        self.alignment = alignment
        self.reservedSecondsWidth = reservedSecondsWidth
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                primary.fixedSize()
                if notation.secondsText != nil || reservedSecondsWidth != nil {
                    seconds.frame(minWidth: reservedSecondsWidth, alignment: .trailing)
                }
            }
            VStack(alignment: alignment, spacing: 0) {
                primary.minimumScaleFactor(Self.primaryMinimumScaleFactor)
                if notation.secondsText != nil {
                    seconds
                }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: notation.fullText))
    }

    private var primary: some View {
        Text(verbatim: notation.primaryText)
            .font(primaryFont)
            .foregroundStyle(tone.primaryStyle)
            .lineLimit(1)
    }

    private var seconds: some View {
        Text(verbatim: notation.secondsText ?? "")
            .font(secondsFont)
            .foregroundStyle(tone.secondsStyle)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Draws a sentence or a table cell that may hold exposure times. Only the
/// marked seconds are restyled, and they hold no space, so word wrapping
/// moves them whole.
public struct ExposureTimeSentence: View {
    private let text: AttributedString
    private let secondsFont: Font
    private let tone: ExposureTimeTone

    public init(_ text: AttributedString, secondsFont: Font, tone: ExposureTimeTone = .primary) {
        self.text = text
        self.secondsFont = secondsFont
        self.tone = tone
    }

    public var body: some View {
        text.runs[ExposureTimeSecondsAttribute.self]
            .reduce(Text(verbatim: "")) { sentence, run in
                let part = Text(AttributedString(text[run.1]))
                return sentence + (run.0 == true
                    ? part.font(secondsFont).foregroundStyle(tone.secondsStyle)
                    : part.foregroundStyle(tone.primaryStyle))
            }
            .monospacedDigit()
    }
}

/// Marks the seconds in parentheses inside a longer text.
public enum ExposureTimeSecondsAttribute: AttributedStringKey {
    public typealias Value = Bool
    public static let name = "PTimer.exposureTimeSeconds"
}

extension ExposureTimeNotation {
    /// `fullText` with its seconds marked for `ExposureTimeSentence`.
    public var attributedText: AttributedString {
        guard let secondsText else { return AttributedString(primaryText) }
        var seconds = AttributedString(secondsText)
        seconds[ExposureTimeSecondsAttribute.self] = true
        return AttributedString(primaryText + " ") + seconds
    }
}

extension AttributedString {
    public var plainText: String { String(characters) }
}
