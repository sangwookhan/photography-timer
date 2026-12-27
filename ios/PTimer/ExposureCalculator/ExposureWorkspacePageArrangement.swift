// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI

/// Places one camera page's name row, Shooting setup group (its film part
/// and its inputs part) and results in the chosen arrangement
/// (SHELL-057/059): stacked in one column, or the name row across the top
/// with the group and results side by side below it.
/// The page is width-bounded and centered so it never stretches
/// without limit on a wide window.
///
/// Both arrangements lay out the same views; only the layout changes.
/// The views therefore keep their identity and state (an open Target
/// Shutter entry, for example) when the window changes the arrangement
/// (SHELL-053). The single column is the plain stack the page always
/// used, so its sizing is unchanged.
struct ExposureWorkspacePageArrangement<Header: View, FilmSetup: View, Inputs: View, Results: View>: View {
    let arrangement: ExposureWorkspaceArrangement
    /// Minimum space kept below the results.
    let resultSpacerMinLength: CGFloat
    @ViewBuilder let header: () -> Header
    @ViewBuilder let filmSetup: () -> FilmSetup
    @ViewBuilder let inputs: () -> Inputs
    @ViewBuilder let results: () -> Results

    var body: some View {
        let layout: AnyLayout = switch arrangement {
        case .singleColumn:
            AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        case .sideBySide:
            AnyLayout(SideBySidePageLayout(columnGap: ExposureWorkspaceLayoutMetrics.columnGap))
        case let .book(leadingEnd, trailingStart):
            AnyLayout(FoldPageLayout(fold: .book(leadingEnd: leadingEnd, trailingStart: trailingStart)))
        case let .tabletop(lowerStart):
            AnyLayout(FoldPageLayout(fold: .tabletop(lowerStart: lowerStart)))
        }
        layout {
            Group { header() }
                .layoutValue(key: PageBlockRole.self, value: .header)
            Group { filmSetup() }
                .layoutValue(key: PageBlockRole.self, value: .filmSetup)
            Group { inputs() }
                .layoutValue(key: PageBlockRole.self, value: .inputs)
            Group { results() }
                .layoutValue(key: PageBlockRole.self, value: .results)
            Spacer(minLength: resultSpacerMinLength)
                .layoutValue(key: PageBlockRole.self, value: .spacer)
        }
        .frame(maxWidth: arrangement.maximumWidth)
    }
}

/// Which part of the page a view belongs to.
private enum PageBlockRole: LayoutValueKey {
    case header
    case filmSetup
    case inputs
    case results
    case spacer

    static let defaultValue = PageBlockRole.spacer
}

/// The name row across the top; below it the Shooting setup group in the
/// leading column and the results in the trailing column, each at its
/// natural height. The page fills the proposed size.
private struct SideBySidePageLayout: Layout {
    let columnGap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columnWidth = (bounds.width - columnGap) / 2
        var y = bounds.minY
        for subview in subviews where subview[PageBlockRole.self] == .header {
            let size = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: size.height))
            y += size.height
        }
        let columns: [([PageBlockRole], CGFloat)] = [
            ([.filmSetup, .inputs], bounds.minX),
            ([.results], bounds.minX + columnWidth + columnGap),
        ]
        for (roles, x) in columns {
            var columnY = y
            for role in roles {
                for subview in subviews where subview[PageBlockRole.self] == role {
                    let size = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil))
                    subview.place(at: CGPoint(x: x, y: columnY), proposal: ProposedViewSize(width: columnWidth, height: size.height))
                    columnY += size.height
                }
            }
        }
        for subview in subviews where subview[PageBlockRole.self] == .spacer {
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), proposal: .zero)
        }
    }
}

/// Places the blocks around a fold (SHELL-062), each at its natural
/// height: book puts the name row and the whole Shooting setup group
/// before the fold and the results after it; tabletop puts the name row,
/// the group's film part and the results above the fold and the group's
/// inputs part below it, in one column bounded like the stacked page.
private struct FoldPageLayout: Layout {
    let fold: ExposureWorkspaceArrangement

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        func stack(_ roles: [PageBlockRole], x: CGFloat, width: CGFloat, from top: CGFloat) {
            var y = top
            for role in roles {
                for subview in subviews where subview[PageBlockRole.self] == role {
                    let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
                    subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: width, height: size.height))
                    y += size.height
                }
            }
        }
        switch fold {
        case let .book(leadingEnd, trailingStart):
            stack([.header, .filmSetup, .inputs], x: bounds.minX, width: leadingEnd, from: bounds.minY)
            stack([.results], x: bounds.minX + trailingStart, width: bounds.width - trailingStart, from: bounds.minY)
        case let .tabletop(lowerStart):
            let width = min(bounds.width, ExposureWorkspaceArrangement.singleColumn.maximumWidth)
            let x = bounds.minX + (bounds.width - width) / 2
            stack([.header, .filmSetup, .results], x: x, width: width, from: bounds.minY)
            stack([.inputs], x: x, width: width, from: bounds.minY + lowerStart)
        case .singleColumn, .sideBySide:
            break
        }
        for subview in subviews where subview[PageBlockRole.self] == .spacer {
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.maxY), proposal: .zero)
        }
    }
}

/// The outline of one part of the Shooting setup group (RESET-006/008):
/// rounded on every side, or left open on the side where the group's other
/// part continues it, so two joined parts read as one border.
private struct SetupGroupOutline: Shape {
    let joined: VerticalEdge?
    let cornerRadius: CGFloat
    let lineWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let inset = lineWidth / 2
        let left = rect.minX + inset
        let right = rect.maxX - inset
        let top = joined == .top ? rect.minY : rect.minY + inset
        let bottom = joined == .bottom ? rect.maxY : rect.maxY - inset
        let radius = cornerRadius - inset
        var path = Path()
        switch joined {
        case nil:
            path.addRoundedRect(
                in: CGRect(x: left, y: top, width: right - left, height: bottom - top),
                cornerSize: CGSize(width: radius, height: radius),
                style: .circular
            )
        case .bottom:
            path.move(to: CGPoint(x: left, y: bottom))
            path.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: right, y: top), radius: radius)
            path.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: bottom), radius: radius)
            path.addLine(to: CGPoint(x: right, y: bottom))
        case .top:
            path.move(to: CGPoint(x: left, y: top))
            path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: right, y: bottom), radius: radius)
            path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right, y: top), radius: radius)
            path.addLine(to: CGPoint(x: right, y: top))
        }
        return path
    }
}

/// The thin line between two rows of the Shooting setup group.
struct SetupGroupDivider: View {
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        Divider()
            .padding(.vertical, style.setupDividerSpacing)
    }
}

/// A one-line row at the largest text size its full width allows, down to
/// the default size, so its values are not cut or shrunk to make room for
/// larger text (SHELL-020). At or below the default size it changes nothing.
struct TextGrowingWhileWhole<Row: View>: View {
    @ViewBuilder let row: () -> Row

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row().dynamicTypeSize(...DynamicTypeSize.xxLarge)
            row().dynamicTypeSize(...DynamicTypeSize.xLarge)
            row().dynamicTypeSize(...DynamicTypeSize.large)
        }
    }
}

extension View {
    /// Frames one part of the Shooting setup group. `joined` is the side
    /// where the group's other part continues, or nil when this part
    /// stands alone around a fold.
    func setupGroupPart(joined: VerticalEdge?, style: ExposureWorkspaceMainLayoutStyle) -> some View {
        let radius = style.sectionCornerRadius
        return self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, style.sectionCardPadding)
            .padding(.top, joined == .top ? 0 : style.setupGroupVerticalPadding)
            .padding(.bottom, joined == .bottom ? 0 : style.setupGroupVerticalPadding)
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: joined == .top ? 0 : radius,
                    bottomLeadingRadius: joined == .bottom ? 0 : radius,
                    bottomTrailingRadius: joined == .bottom ? 0 : radius,
                    topTrailingRadius: joined == .top ? 0 : radius,
                    style: .circular
                )
                .fill(Color(.systemBackground))
            }
            .overlay {
                SetupGroupOutline(joined: joined, cornerRadius: radius, lineWidth: 1.5)
                    .stroke(Color(.systemGray2), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
    }
}
