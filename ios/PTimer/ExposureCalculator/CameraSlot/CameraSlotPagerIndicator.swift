// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import PTimerKit

/// Minimal page indicator for the camera-slot pager. Renders a row of
/// dots (active dot is wider + darker) followed by a small "N of M"
/// counter so the photographer can read the current slot position
/// without occupying meaningful vertical space.
///
/// The indicator is presentation-only — slot transitions go through
/// the ViewModel's `selectCameraSlot(_:)` / `selectNextCameraSlot()` /
/// `selectPreviousCameraSlot()` paths. Tapping a dot is intentionally
/// not wired: with four slots the swipe-and-text combo carries enough
/// affordance, and adding a tap target encourages users to fight the
/// indicator's small footprint. VoiceOver users navigate slots
/// through the workspace's named "Next/Previous camera slot"
/// accessibility actions, not through this view.
///
/// While a timer is paused, the warning that starting another cancels it
/// takes the counter's place, once for every Start button on the page
/// (WORKSPACE-024). The row keeps its height, so nothing above or below it
/// moves; the dots move aside so the sentence keeps a readable size.
struct CameraSlotPagerIndicator: View {
    /// Dots include the trailing utility page; the position text counts
    /// cameras only and is absent on the utility page.
    let indicator: CameraPagerNavigation.Indicator
    @ObservedObject var cancellationNoticeModel: TimerCancellationNoticeModel

    /// The utility page has no Start button.
    private var showsPausedTimerWarning: Bool {
        cancellationNoticeModel.hasPausedTimers && indicator.positionText != nil
    }

    var body: some View {
        HStack(spacing: 8) {
            marker

            if showsPausedTimerWarning {
                Text("Starting a new timer cancels paused timers.")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityIdentifier("timer-start-paused-warning")
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 4)
    }

    private var marker: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<indicator.dotCount, id: \.self) { index in
                    Capsule(style: .continuous)
                        .fill(
                            index == indicator.activeDot
                                ? Color.primary.opacity(0.7)
                                : Color.primary.opacity(0.18)
                        )
                        .frame(
                            width: index == indicator.activeDot ? 12 : 5,
                            height: 5
                        )
                        .animation(.easeInOut(duration: 0.18), value: indicator.activeDot)
                }
            }

            if let positionText = indicator.positionText, !showsPausedTimerWarning {
                Text(positionText)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("camera-slot-page-counter")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Camera")
        .accessibilityValue(indicator.accessibilityValue)
        .accessibilityIdentifier("camera-slot-page-indicator")
    }
}
