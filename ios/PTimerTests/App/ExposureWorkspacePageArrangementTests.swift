// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit
import Vision
import PTimerCore
import PTimerKit
import XCTest
@testable import PTimer

/// A window change that switches the page arrangement keeps the inputs'
/// and results' views, so state they own — an open Target Shutter entry
/// and its uncommitted value — survives the switch (SHELL-053).
@MainActor
final class ExposureWorkspacePageArrangementTests: XCTestCase {
    func testArrangementRoundTripKeepsInputAndResultState() {
        let model = ArrangementModel()
        let recorder = StateRecorder()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        window.rootViewController = UIHostingController(rootView: Host(model: model, recorder: recorder))
        window.makeKeyAndVisible()
        settle(window)

        // The user starts editing: the inputs probe's state now holds a draft.
        recorder.inputs.last?.setDraft("1/4")
        settle(window)

        let arrangements: [ExposureWorkspaceArrangement] = [
            .sideBySide, .book(leadingEnd: 380, trailingStart: 420), .tabletop(lowerStart: 320), .singleColumn,
        ]
        for arrangement in arrangements {
            model.arrangement = arrangement
            settle(window)
        }

        XCTAssertEqual(Set(recorder.filmSetup.map(\.id)).count, 1, "The film part, which owns Reset's confirmation, keeps its state.")
        XCTAssertEqual(Set(recorder.inputs.map(\.id)).count, 1, "The inputs keep their state across the round trip.")
        XCTAssertEqual(Set(recorder.results.map(\.id)).count, 1, "The results keep their state across the round trip.")
        XCTAssertEqual(recorder.inputs.last?.draft, "1/4", "The uncommitted draft survives.")
        XCTAssertGreaterThanOrEqual(recorder.inputs.count, 5, "The inputs rendered in each arrangement.")
    }

    private func settle(_ window: UIWindow) {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        window.layoutIfNeeded()
    }
}

private final class ArrangementModel: ObservableObject {
    @Published var arrangement: ExposureWorkspaceArrangement = .singleColumn
}

private final class StateRecorder {
    struct Entry {
        let id: UUID
        let draft: String
        let setDraft: (String) -> Void
    }

    var filmSetup: [Entry] = []
    var inputs: [Entry] = []
    var results: [Entry] = []
}

private struct Host: View {
    @ObservedObject var model: ArrangementModel
    let recorder: StateRecorder

    var body: some View {
        ExposureWorkspacePageArrangement(arrangement: model.arrangement, resultSpacerMinLength: 8) {
            Text(verbatim: "Header")
        } filmSetup: {
            StateProbe(arrangement: model.arrangement) { recorder.filmSetup.append($0) }
        } inputs: {
            StateProbe(arrangement: model.arrangement) { recorder.inputs.append($0) }
        } results: {
            StateProbe(arrangement: model.arrangement) { recorder.results.append($0) }
        }
    }
}

/// Owns state the way TargetShutterSectionView owns its entry sheet, and
/// reports it on every render.
private struct StateProbe: View {
    let arrangement: ExposureWorkspaceArrangement
    let report: (StateRecorder.Entry) -> Void
    @State private var id = UUID()
    @State private var draft = ""

    var body: some View {
        let draftBinding = $draft
        report(StateRecorder.Entry(id: id, draft: draft, setDraft: { draftBinding.wrappedValue = $0 }))
        return Text(verbatim: "\(arrangement) \(draft)")
    }
}

/// The Shooting setup group rendered inside the real shooting screen
/// (RESET-005...009, SHELL-063). A hosted test has no accessibility tree
/// until accessibility is turned on, so the suite turns it on for its own
/// run, and every lookup fails when the element is missing.
@MainActor
final class ShootingSetupGroupTests: XCTestCase {
    /// The safe areas of an iPhone SE (3rd generation) and an iPhone 17.
    private let smallestPhone = CGSize(width: 375, height: 667 - 20)
    private let iPhone17 = CGSize(width: 402, height: 874 - 62 - 34)

    override func setUp() async throws {
        try AccessibilityAutomation.turnOn()
    }

    override func tearDown() async throws {
        AccessibilityAutomation.restore()
    }

    // MARK: - Fit

    func testRenderedPageFitsSmallestSupportedPhone() throws {
        try assertWorstCaseFits(smallestPhone, style: .limitedHeight)
    }

    func testRenderedPageFitsIPhone17InCompact() throws {
        try assertWorstCaseFits(iPhone17, style: .compact)
    }

    /// Renders the worst case and checks that everything is inside the
    /// workspace, works, and takes the height the budget predicts.
    private func assertWorstCaseFits(_ size: CGSize, style: ExposureWorkspaceMainLayoutStyle) throws {
        let workspace = ExposureWorkspaceLayoutMetrics.availableMainContentHeight(workspaceArea: size.height)
        XCTAssertEqual(ExposureWorkspaceLayoutMetrics.style(forAvailableHeight: workspace), style)
        let screen = try RenderedShootingPage.screen(size: size)
        try screen.applyWorstCase()

        let required = [
            "Rename camera", "Write session note", "Settings", "Shooting setup", "Reset", "Film row",
            "Official table", "Start target shutter timer", "Base Shutter", "Select Filters", "Stops", "OD", "ND",
            "Reciprocity", "Start timer from adjusted shutter", "Start timer from corrected exposure",
        ]
        let page = CGRect(x: 0, y: 0, width: size.width, height: workspace - style.bottomPadding)
        for label in required {
            let frame = try screen.frame(label)
            // The 44-point targets of the name row reach above the row.
            let visible = frame.intersection(page)
            XCTAssertGreaterThanOrEqual(visible.height, min(frame.height, 36), "\(label) \(frame) is inside \(page)")
            XCTAssertLessThanOrEqual(frame.maxY, page.maxY, "\(label) ends inside the page.")
        }

        let budget = style.worstCaseContentBudget
        let resultsBottom = try screen.frame("Start timer from corrected exposure").maxY
            + style.resultBlockVerticalPadding + style.resultCardPadding
        XCTAssertLessThanOrEqual(resultsBottom, page.maxY, "The results card ends inside the page.")
        let contentHeight = resultsBottom + style.resultFlowSpacerMinLength + style.bottomPadding
        XCTAssertLessThanOrEqual(contentHeight, workspace)
        XCTAssertEqual(contentHeight, budget.total, accuracy: 2, "The budget is the rendered height, give or take pixel rounding.")
        print("RENDERED_HEIGHT \(style) content=\(contentHeight) workspace=\(workspace) wheel=\(style.pickerHeight)")
        XCTAssertEqual(try screen.frame("Base Shutter", identifier: "base-shutter-picker").height, style.pickerHeight, accuracy: 0.5)

        for scrollView in screen.scrollViews() where scrollView.frame.width > size.width / 2 {
            XCTAssertLessThanOrEqual(scrollView.contentSize.height, scrollView.bounds.height + 0.5, "The page does not scroll vertically.")
        }

        for label in ["Start target shutter timer", "Start timer from corrected exposure"] {
            let count = screen.viewModel.timers.count
            XCTAssertTrue(try screen.node(label).accessibilityActivate())
            screen.settle()
            XCTAssertEqual(screen.viewModel.timers.count, count + 1, "\(label) works.")
        }
    }

    func testAuxiliarySummaryFitsLimitedHeightWheel() throws {
        let screen = try RenderedShootingPage.screen(size: smallestPhone)
        try screen.mountFourAuxiliaryFilters()
        let summary = try XCTUnwrap(screen.nodes().first { $0.identifier == "auxiliary-filter-summary" }.map(screen.frame))
        let wheel = try screen.frame("Base Shutter", identifier: "base-shutter-picker")
        XCTAssertEqual(wheel.height, 84, accuracy: 0.5)
        XCTAssertEqual(summary.minY, wheel.minY, accuracy: 0.5, "The summary's top matches the wheels.")
        XCTAssertEqual(summary.maxY, wheel.maxY, accuracy: 0.5, "The summary's bottom matches the wheels.")

        // Title, three rows and "+ N more" are whole: each line of ink is as
        // tall as in a roomy box, and blank space separates every line.
        let state = try XCTUnwrap(screen.viewModel.auxiliaryFilterSummary(forPage: screen.viewModel.cameraSlotPageState(for: .camera1)))
        XCTAssertNotNil(state.moreText)
        let fitted = try inkLines(of: state, height: ExposureWorkspaceMainLayoutStyle.limitedHeight.pickerHeight)
        let roomy = try inkLines(of: state, height: 200)
        XCTAssertEqual(roomy.count, 5)
        XCTAssertEqual(fitted, roomy, "No line is cut, shrunk or joined to the next one.")
    }

    /// Heights in pixels of the text lines the summary draws.
    private func inkLines(of summary: AuxiliaryFilterSummaryDisplayState, height: CGFloat) throws -> [Int] {
        let renderer = ImageRenderer(content: AuxiliaryFilterSummaryView(
            summary: summary, height: height, isInteractive: true, style: .limitedHeight, onOpen: {}
        ).frame(width: 74))
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.cgImage)
        let width = image.width
        var pixels = [UInt8](repeating: 0, count: width * image.height * 4)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: width, height: image.height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
        // Between the rounded corners, only text differs from the fill.
        let corner = 56
        func offset(_ x: Int, _ y: Int) -> Int { (y * width + x) * 4 }
        let fill = Array(pixels[offset(width / 2, 2)..<offset(width / 2, 2) + 3])
        var lines: [Int] = []
        var run = 0
        for y in 0..<image.height {
            let hasInk = (corner..<(width - corner)).contains { x in
                (0..<3).contains { abs(Int(pixels[offset(x, y) + $0]) - Int(fill[$0])) > 60 }
            }
            if hasInk {
                run += 1
            } else if run > 0 {
                lines.append(run)
                run = 0
            }
        }
        if run > 0 { lines.append(run) }
        return lines
    }

    // MARK: - Contents

    func testSetupGroupContainsInputsAndExcludesNameRowAndResults() throws {
        for size in [smallestPhone, iPhone17] {
            let screen = try RenderedShootingPage.screen(size: size)
            try assertContents(screen, results: ["Start timer from calculated result"])
            try screen.applyWorstCase()
            try assertContents(screen, results: ["Start timer from adjusted shutter", "Reciprocity", "Start timer from corrected exposure"])
        }
    }

    private func assertContents(_ screen: RenderedShootingPage, results: [String]) throws {
        let film = try screen.filmControls()
        let inputs = screen.frame(try screen.inputsPart())
        let group = film.union(inputs)
        XCTAssertEqual(film.maxY, inputs.minY, accuracy: 1.1, "The film controls run into the other inputs.")
        XCTAssertGreaterThan(film.minX, inputs.minX, "The film controls are inside the group's sides.")
        XCTAssertLessThan(film.maxX, inputs.maxX, "The film controls are inside the group's sides.")
        for label in ["Base Shutter", "Select Filters", "Stops"] {
            XCTAssertTrue(inputs.contains(try screen.frame(label)), "\(label) is inside the group.")
        }
        let target = try XCTUnwrap(screen.nodes().first { $0.identifier == "target-shutter-section" }.map(screen.frame))
        XCTAssertTrue(inputs.contains(target), "Target Shutter is inside the group.")
        let name = try screen.frame("Rename camera")
        XCTAssertLessThanOrEqual(name.maxY, group.minY)
        for label in ["Write session note", "Settings"] {
            let frame = try screen.frame(label)
            XCTAssertEqual(frame.midY, name.midY, accuracy: 1.5, "\(label) shares the name's row.")
            XCTAssertFalse(group.contains(frame))
        }
        for label in results {
            XCTAssertGreaterThanOrEqual(try screen.frame(label).minY, group.maxY, "\(label) is below the group.")
        }
    }

    func testShowingResetDoesNotMoveOtherControls() throws {
        for size in [smallestPhone, iPhone17] {
            let screen = try RenderedShootingPage.screen(size: size)
            XCTAssertNil(screen.nodes(labeled: "Reset").first, "Nothing to reset yet.")
            let before = try controlFrames(screen)
            screen.viewModel.baseShutter = 1
            screen.settle()
            XCTAssertNotNil(screen.nodes(labeled: "Reset").first)
            XCTAssertEqual(try controlFrames(screen), before)
        }
    }

    func testLongCameraNameDoesNotMoveNoteOrSettings() throws {
        for size in [smallestPhone, iPhone17] {
            let screen = try RenderedShootingPage.screen(size: size)
            let before = try controlFrames(screen)
            XCTAssertTrue(screen.viewModel.renameCamera(.camera1, to: "Linhof Master Technika Classic"))
            screen.settle()
            XCTAssertEqual(try controlFrames(screen), before)
            XCTAssertLessThanOrEqual(
                try screen.frame("Rename camera").maxX,
                try screen.frame("Write session note").minX,
                "The name gives way."
            )
        }
    }

    /// Without shooting sessions the note action is gone, the name takes its
    /// width, and Timer records carry no session name or cue (SESSION-AVAIL-003).
    func testSessionsOffHideEverySessionSurface() throws {
        let on = try RenderedShootingPage.screen(size: iPhone17)
        let off = try RenderedShootingPage.screen(size: iPhone17, sessionsEnabled: false)
        for screen in [on, off] {
            XCTAssertTrue(screen.viewModel.renameCamera(.camera1, to: "Linhof Master Technika Classic"))
            screen.settle()
        }
        XCTAssertFalse(on.nodes(labeled: "Write session note").isEmpty)
        XCTAssertTrue(off.nodes(labeled: "Write session note").isEmpty)
        XCTAssertEqual(try off.frame("Settings"), try on.frame("Settings"))
        XCTAssertLessThanOrEqual(try off.frame("Rename camera").maxX, try off.frame("Settings").minX)
        XCTAssertGreaterThan(
            try off.frame("Rename camera").width, try on.frame("Rename camera").width + 20,
            "The name takes the note action's width."
        )

        for (screen, shown, hidden) in [(on, ["Session 1"], []), (off, [], ["Session 1", "Unassigned"])] {
            let workspace = screen.viewModel.shootingSessionWorkspace
            XCTAssertNotNil(workspace.startTimer(duration: 600, name: "Exposure", basisSummary: "Base 1s"))
            let snapshot = BottomSheetWorkspaceSnapshot.make(
                from: workspace.timers, ndNotationMode: .stops,
                timeContext: { _ in nil }, compactCompletedSupplementaryText: { _ in nil }
            )
            let timers = UIHostingController(rootView: FullScreenTimersWindow(
                snapshot: snapshot, openFocus: .none, onPauseTimer: { _ in }, onResumeTimer: { _ in },
                onCancelTimer: { _ in }, onRemoveTimer: { _ in }, onCloneTimer: { _ in },
                onClearCompletedTimers: {}, onClose: {}, sessionWorkspace: workspace
            ))
            let texts = shown + hidden + ["Exposure"]
            let missing = try screen.textsMissing(from: texts, showing: timers)
            XCTAssertEqual(missing, hidden)
        }
    }

    private func controlFrames(_ screen: RenderedShootingPage) throws -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for label in ["Write session note", "Settings", "Shooting setup", "Film row", "Select Filters", "Stops", "Start timer from calculated result"] {
            frames[label] = try screen.frame(label)
        }
        frames["wheel"] = try screen.frame("Base Shutter", identifier: "base-shutter-picker")
        return frames
    }

    func testNameRowResetAndFilmTargetsDoNotOverlap() throws {
        for size in [smallestPhone, iPhone17] {
            let screen = try RenderedShootingPage.screen(size: size)
            try screen.applyWorstCase()
            let labels = ["Rename camera", "Write session note", "Settings", "Reset", "Film row"]
            let frames = try labels.map { try screen.frame($0) }
            for first in labels.indices {
                for second in labels.indices where second > first {
                    let shared = frames[first].intersection(frames[second])
                    XCTAssertTrue(
                        shared.isNull || shared.width < 0.01 || shared.height < 0.01,
                        "\(labels[first]) \(frames[first]) overlaps \(labels[second]) \(frames[second])"
                    )
                }
            }
        }
    }

    // MARK: - Arrangements

    /// Page size with room for every arrangement, and where each folds.
    private let largePage = CGSize(width: 860, height: 760)
    private let tabletop = ExposureWorkspaceArrangement.tabletop(lowerStart: 440)
    private let book = ExposureWorkspaceArrangement.book(leadingEnd: 390, trailingStart: 440)

    func testTabletopDividesSetupGroupWithOneReset() throws {
        XCTAssertTrue(tabletop.dividesSetupGroup, "Each part has its own closed border.")
        let page = try RenderedShootingPage.page(size: largePage, style: .dense, arrangement: tabletop)
        try page.applyWorstCase()
        let film = try page.filmControls()
        let inputs = page.frame(try page.inputsPart())
        let lowerStart = 440 + ExposureWorkspaceMainLayoutStyle.dense.topPadding
        XCTAssertEqual(inputs.minY, lowerStart, accuracy: 0.5, "The inputs start below the fold.")
        for label in ["Film row", "Reset", "Shooting setup"] {
            XCTAssertEqual(page.nodes(labeled: label).filter(\.isAccessibilityElement).count, 1, "One \(label).")
            XCTAssertLessThan(try page.frame(label).maxY, 440, "\(label) is above the fold.")
        }
        for label in ["Start timer from adjusted shutter", "Reciprocity", "Start timer from corrected exposure"] {
            let frame = try page.frame(label)
            XCTAssertGreaterThanOrEqual(frame.minY, film.maxY)
            XCTAssertLessThan(frame.maxY, inputs.minY, "\(label) is above the fold.")
        }
        for label in ["Start target shutter timer", "Base Shutter", "Select Filters"] {
            XCTAssertTrue(inputs.contains(try page.frame(label)), "\(label) is in the lower part.")
        }

        // The one Reset clears the inputs of both parts.
        page.viewModel.resetFilmModeWorkingContext()
        page.settle()
        XCTAssertNil(page.nodes(labeled: "Reset").first)
        XCTAssertNil(page.nodes(labeled: "Start target shutter timer").first)
    }

    /// iPhone Duo held half-folded across a horizontal fold, as measured:
    /// the 669x695pt workspace with the fold and its system margins at
    /// y = 353.5...433.5pt. Only the part above the fold is short of
    /// height, so the wheels below it keep the Dense height (SHELL-063).
    func testDuoTabletopKeepsDenseWheelsBelowTheFold() throws {
        let size = CGSize(width: 669, height: 695)
        let fold = CGRect(x: 0, y: 353.5, width: 669, height: 80)
        let layout = try XCTUnwrap(ExposureWorkspaceLayoutMetrics.foldLayout(width: size.width, height: size.height, fold: fold))
        XCTAssertTrue(layout.arrangement.dividesSetupGroup, "\(layout)")
        let page = try RenderedShootingPage.page(
            size: size, style: layout.style, inputsStyle: layout.inputsStyle, arrangement: layout.arrangement
        )
        try page.applyWorstCase()

        XCTAssertEqual(try page.frame("Base Shutter", identifier: "base-shutter-picker").height, 92, accuracy: 0.5)
        let upper = [
            "Rename camera", "Write session note", "Settings", "Reset", "Film row", "Official table",
            "Start timer from adjusted shutter", "Reciprocity", "Start timer from corrected exposure",
        ]
        for label in upper {
            let frame = try page.frame(label)
            XCTAssertGreaterThanOrEqual(frame.minY, -5, "\(label) stays below the 82pt top inset.")
            XCTAssertLessThanOrEqual(frame.maxY, fold.minY, "\(label) is above the fold.")
        }
        let resultsBottom = try page.frame("Start timer from corrected exposure").maxY
            + layout.style.resultBlockVerticalPadding + layout.style.resultCardPadding
        XCTAssertLessThanOrEqual(resultsBottom, fold.minY, "The results card ends above the fold.")
        let inputs = page.frame(try page.inputsPart())
        XCTAssertGreaterThanOrEqual(inputs.minY, fold.maxY - 0.5, "The inputs start below the fold.")
        XCTAssertLessThanOrEqual(
            fold.maxY + layout.inputsStyle.worstCaseContentBudget.inputsPart, size.height - layout.style.bottomPadding, "The inputs fit below the fold."
        )
        XCTAssertLessThanOrEqual(inputs.maxY, size.height - layout.style.bottomPadding)
    }

    /// iPhone Duo unfolded: the workspace starts at the top edge of the
    /// screen, so the name row's targets must not reach above it.
    func testNameRowTargetsStayOnScreenWithoutATopInset() throws {
        let size = CGSize(width: 867, height: 617)
        let layout = ExposureWorkspaceLayoutMetrics.layout(forAvailableWidth: size.width, height: size.height)
        XCTAssertEqual(layout, ExposureWorkspaceLayout(style: .dense, arrangement: .singleColumn))
        let page = try RenderedShootingPage.page(size: size, style: layout.style, arrangement: layout.arrangement)
        for label in ["Write session note", "Settings"] {
            let frame = try page.frame(label)
            XCTAssertGreaterThanOrEqual(frame.minY, 0, "\(label)")
            XCTAssertGreaterThanOrEqual(frame.height, 43.9)
        }
    }

    /// SHELL-063: in the page as drawn on the smallest phone, more than half
    /// of the value above and below the selected one shows, measured
    /// against the selected value, which shows whole.
    func testLimitedHeightWheelShowsMoreThanHalfOfAdjacentValues() throws {
        let screen = try RenderedShootingPage.screen(size: smallestPhone)
        XCTAssertEqual(try screen.frame("Base Shutter", identifier: "base-shutter-picker").height, 84, accuracy: 0.5)
        let ink = try screen.wheelValueInk()
        print("WHEEL_INK \(ink)")
        XCTAssertGreaterThan(ink.selected, 12, "The selected value shows whole.")
        XCTAssertGreaterThan(ink.above, ink.selected / 2)
        XCTAssertGreaterThan(ink.below, ink.selected / 2)

        // The cropped ends of the wheel take no touches.
        let wheel = try screen.frame("Base Shutter", identifier: "base-shutter-picker")
        XCTAssertTrue(screen.touchReachesWheel(at: CGPoint(x: wheel.midX, y: wheel.minY + 4)))
        XCTAssertFalse(screen.touchReachesWheel(at: CGPoint(x: wheel.midX, y: wheel.minY - 4)))
        XCTAssertFalse(screen.touchReachesWheel(at: CGPoint(x: wheel.midX, y: wheel.maxY + 4)))
    }

    func testSetupGroupStaysWholeOutsideTabletop() throws {
        for arrangement in [ExposureWorkspaceArrangement.singleColumn, .sideBySide, book] {
            let page = try RenderedShootingPage.page(size: largePage, style: .dense, arrangement: arrangement)
            try page.applyWorstCase()
            let film = try page.filmControls()
            let inputs = page.frame(try page.inputsPart())
            XCTAssertEqual(film.maxY, inputs.minY, accuracy: 1.1, "\(arrangement): the parts touch.")
            XCTAssertEqual(film.minX - inputs.minX, ExposureWorkspaceMainLayoutStyle.dense.sectionCardPadding, accuracy: 0.5, "\(arrangement): one column.")
            XCTAssertFalse(arrangement.dividesSetupGroup)
            for label in ["Start timer from adjusted shutter", "Start timer from corrected exposure"] {
                XCTAssertFalse(film.union(inputs).intersects(try page.frame(label)), "\(arrangement): \(label) is outside.")
            }
        }
    }

    func testLowerSetupPartIsIdentifiedAsShootingSetup() throws {
        let page = try RenderedShootingPage.page(size: largePage, style: .dense, arrangement: tabletop)
        XCTAssertEqual(try page.inputsPart().accessibilityLabel, page.localized("Shooting setup"))
        page.arrangement = .singleColumn
        page.settle()
        XCTAssertNotEqual(try page.inputsPart().accessibilityLabel, page.localized("Shooting setup"), "One piece names itself once.")
    }

    func testOpenResetConfirmationSurvivesArrangementChange() throws {
        let page = try RenderedShootingPage.page(size: largePage, style: .dense, arrangement: .singleColumn)
        try page.applyWorstCase()
        XCTAssertNil(page.presented)
        XCTAssertTrue(try page.node("Reset").accessibilityActivate())
        page.settle(0.8)
        let confirmation = try XCTUnwrap(page.presented, "Reset asks first.")
        for arrangement in [tabletop, book, .sideBySide, .singleColumn] {
            page.arrangement = arrangement
            page.settle(0.6)
            XCTAssertIdentical(page.presented, confirmation, "\(arrangement): the same confirmation stays open.")
            XCTAssertFalse(confirmation.isBeingDismissed)
            XCTAssertTrue(page.viewModel.canResetFilmModeWorkingContext, "\(arrangement): nothing was reset.")
        }
        confirmation.dismiss(animated: false)
        page.settle()
    }
}

/// The camera page with the system text at its largest (RESET-009,
/// SHELL-020): it follows the setting up to a size its height allows and
/// looks the same above it.
@MainActor
final class ShootingTextSizeTests: XCTestCase {
    private static let largest = UIContentSizeCategory.accessibilityExtraExtraExtraLarge
    /// The safe areas of an iPhone SE (3rd generation) and an iPhone 17.
    private let smallestPhone = CGSize(width: 375, height: 667 - 20)
    private let iPhone17 = CGSize(width: 402, height: 874 - 62 - 34)

    /// An iPhone Duo workspace and its fold, as measured in each posture.
    private struct DuoPosture {
        let name: String
        let size: CGSize
        let fold: CGRect?
    }

    private let duoPostures = [
        DuoPosture(name: "tabletop", size: CGSize(width: 669, height: 695), fold: CGRect(x: 0, y: 353.5, width: 669, height: 80)),
        DuoPosture(name: "book", size: CGSize(width: 867, height: 617), fold: CGRect(x: 435.5, y: 0, width: 80, height: 669)),
        DuoPosture(name: "unfolded landscape", size: CGSize(width: 867, height: 617), fold: nil),
        DuoPosture(name: "unfolded portrait", size: CGSize(width: 669, height: 695), fold: nil),
    ]

    override func setUp() async throws {
        try AccessibilityAutomation.turnOn()
    }

    override func tearDown() async throws {
        AccessibilityAutomation.restore()
    }

    // MARK: - Fit at the largest text

    func testLargestTextKeepsRequiredControlsInsideSmallestPhone() throws {
        try assertLargestTextFits(smallestPhone, style: .limitedHeight, maximum: .large)
    }

    func testLargestTextKeepsRequiredControlsInsideIPhone17() throws {
        try assertLargestTextFits(iPhone17, style: .compact, maximum: .xLarge)
    }

    /// Through the real screen, which picks the tier and the text size.
    private func assertLargestTextFits(_ size: CGSize, style: ExposureWorkspaceMainLayoutStyle, maximum: DynamicTypeSize) throws {
        let workspace = ExposureWorkspaceLayoutMetrics.availableMainContentHeight(workspaceArea: size.height)
        let layout = ExposureWorkspaceLayoutMetrics.layout(forAvailableWidth: size.width, height: workspace)
        XCTAssertEqual(layout.style, style, "Large text does not change the tier.")
        XCTAssertEqual(ExposureWorkspaceLayoutMetrics.maximumTextSize(for: layout, height: workspace), maximum)

        let screen = try RenderedShootingPage.screen(size: size, textSize: Self.largest)
        try screen.applyWorstCase()
        let page = CGRect(x: 0, y: 0, width: size.width, height: workspace - style.bottomPadding)
        try assertRequiredControls(screen, inside: page, fold: nil)
        let resultsBottom = try screen.frame("Start timer from corrected exposure").maxY
            + style.resultBlockVerticalPadding + style.resultCardPadding
        let height = resultsBottom + style.resultFlowSpacerMinLength + style.bottomPadding
        print("LARGEST_TEXT_HEIGHT \(style) content=\(height) workspace=\(workspace) maximum=\(maximum)")
        XCTAssertLessThanOrEqual(height, workspace)
        XCTAssertEqual(height, style.contentBudget(at: maximum).total, accuracy: 3, "The budget is the rendered height, give or take pixel rounding.")
        XCTAssertEqual(try screen.frame("Base Shutter", identifier: "base-shutter-picker").height, style.pickerHeight, accuracy: 0.5)
        let indicator = try XCTUnwrap(screen.nodes().first { $0.identifier == "camera-slot-page-indicator" }.map(screen.frame))
        XCTAssertLessThanOrEqual(resultsBottom, indicator.minY + 4, "The page marker, less its padding, clears the results.")
        XCTAssertLessThanOrEqual(
            indicator.maxY, size.height - ExposureWorkspaceLayoutMetrics.timerStripBottomMargin - ExposureWorkspaceLayoutMetrics.timerStripHeight,
            "The page marker clears the timer cards."
        )
    }

    func testLargestTextKeepsRequiredControlsInsideDuoArrangements() throws {
        for posture in duoPostures {
            let (page, layout) = try RenderedShootingPage.page(size: posture.size, fold: posture.fold, textSize: Self.largest)
            switch posture.name {
            case "tabletop": XCTAssertTrue(layout.arrangement.dividesSetupGroup)
            case "book": XCTAssertFalse(layout.arrangement.placesResultsBelowSetup)
            default: XCTAssertEqual(layout.arrangement, .singleColumn)
            }
            try page.applyWorstCase()
            // The unfolded landscape and book pages start at the screen's
            // top edge; the others below a top inset.
            let bounds = CGRect(x: 0, y: 0, width: posture.size.width, height: posture.size.height - layout.style.bottomPadding)
            try assertRequiredControls(page, inside: bounds, fold: posture.fold, posture.name)
            let setupBottom = page.frame(try page.inputsPart()).maxY
            let resultsBottom = try page.frame("Start timer from corrected exposure").maxY
                + layout.style.resultBlockVerticalPadding + layout.style.resultCardPadding
            print("LARGEST_TEXT_HEIGHT Duo \(posture.name) \(layout.style)/\(layout.inputsStyle) setup=\(setupBottom) results=\(resultsBottom) of=\(bounds.maxY)")
            XCTAssertLessThanOrEqual(setupBottom, bounds.maxY, posture.name)
            XCTAssertLessThanOrEqual(resultsBottom, layout.arrangement.dividesSetupGroup ? 353.5 : bounds.maxY, posture.name)
        }
    }

    /// Every button and value is whole inside `bounds`, off the fold and
    /// clear of the others, the page does not scroll, and the actions work.
    private func assertRequiredControls(
        _ page: RenderedShootingPage, inside bounds: CGRect, fold: CGRect?, _ name: String = ""
    ) throws {
        let labels = [
            "Rename camera", "Write session note", "Settings", "Shooting setup", "Reset", "Film row", "Official table",
            "Start target shutter timer", "Base Shutter", "Select Filters", "Stops", "OD", "Reciprocity",
            "Start timer from adjusted shutter", "Start timer from corrected exposure",
        ]
        let frames = try labels.map { try page.frame($0) }
        for (label, frame) in zip(labels, frames) {
            // The 44-point targets of the name row reach above the row.
            XCTAssertGreaterThanOrEqual(frame.minY, bounds.minY - 5.5, "\(name) \(label)")
            XCTAssertLessThanOrEqual(frame.maxY, bounds.maxY, "\(name) \(label)")
            XCTAssertGreaterThanOrEqual(frame.minX, bounds.minX, "\(name) \(label)")
            XCTAssertLessThanOrEqual(frame.maxX, bounds.maxX, "\(name) \(label)")
            if let fold { XCTAssertFalse(frame.intersects(fold), "\(name) \(label) \(frame) is off the fold.") }
        }
        // The Select Filters target reaches past its button on purpose.
        for first in labels.indices where labels[first] != "Select Filters" {
            for second in labels.indices where second > first && labels[second] != "Select Filters" {
                let shared = frames[first].intersection(frames[second])
                XCTAssertTrue(
                    shared.isNull || shared.width < 0.5 || shared.height < 0.5,
                    "\(name) \(labels[first]) \(frames[first]) overlaps \(labels[second]) \(frames[second])"
                )
            }
        }
        for scrollView in page.scrollViews() where scrollView.frame.width > bounds.width / 2 {
            XCTAssertLessThanOrEqual(scrollView.contentSize.height, scrollView.bounds.height + 0.5, "\(name) does not scroll vertically.")
        }
        for label in ["Start target shutter timer", "Start timer from adjusted shutter", "Start timer from corrected exposure"] {
            let count = page.viewModel.timers.count
            XCTAssertTrue(try page.node(label).accessibilityActivate())
            page.settle()
            XCTAssertEqual(page.viewModel.timers.count, count + 1, "\(name) \(label) works.")
        }
        XCTAssertTrue(try page.node("Reset").accessibilityActivate())
        page.settle(0.8)
        try XCTUnwrap(page.presented, "\(name) Reset asks first.").dismiss(animated: false)
        page.settle()
    }

    // MARK: - Values

    /// Reads the drawn page: every value and label is whole, in both
    /// languages, with long values and a long camera name.
    func testLargestTextWithLongNameKeepsValuesInBothLanguages() throws {
        for language in ["en", "ko"] {
            var pages = try [("SE", smallestPhone), ("17", iPhone17)].map { name, size in
                (name, try RenderedShootingPage.screen(size: size, textSize: Self.largest, language: language))
            }
            pages += try duoPostures.map {
                ($0.name, try RenderedShootingPage.page(size: $0.size, fold: $0.fold, textSize: Self.largest, language: language).page)
            }
            for (name, page) in pages {
                page.show()
                XCTAssertTrue(page.viewModel.renameCamera(.camera1, to: "Linhof Master Technika Classic"))
                try page.applyWorstCase()
                page.viewModel.baseShutter = 1
                page.viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
                page.viewModel.setTargetShutter(23 * 3600 + 59 * 60 + 59)
                page.settle(0.8)
                let adjusted = ExposureTimeNotation(seconds: 1024)
                let result = try XCTUnwrap(page.viewModel.filmModeExposureResultState)
                let labels = ["Shooting setup", "Reset", "Target Shutter", "Base Shutter", "Select Filters", "Reciprocity"].map(page.localized)
                let values = ["Tri-X 400", "+1⅓ stops", "23:59:59", "86399s", adjusted.primaryText, "1024s", result.correctedExposure.primaryText]
                    + result.reciprocityState.badgeText.split(separator: " ").map(String.init)
                XCTAssertEqual(try page.textsMissing(from: labels + values), [], "\(language) \(name)")
                XCTAssertLessThanOrEqual(try page.frame("Rename camera").maxX, try page.frame("Write session note").minX, "The name gives way.")
            }
            try assertResultLabelsAreWhole(in: language)
        }
    }

    /// The result labels follow the app's language, not the view's locale,
    /// so their rows are read on their own at each page's largest text.
    private func assertResultLabelsAreWhole(in language: String) throws {
        let strings = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init))
        let sizes: [(ExposureWorkspaceMainLayoutStyle, DynamicTypeSize)] = [(.limitedHeight, .large), (.compact, .xLarge), (.limitedHeight, .xxLarge), (.compact, .xxLarge), (.dense, .xxLarge)]
        for (style, textSize) in sizes {
            for key in ["Adjusted\nShutter", "Corrected\nExposure"] {
                let title = strings.localizedString(forKey: key, value: nil, table: nil)
                let row = ResultValueRow(
                    title: title, value: .duration(ExposureTimeNotation(seconds: 33_583, isApproximate: true), color: .primary),
                    valueAccessibilityIdentifier: "", canStartTimer: true, onStartTimer: {},
                    timerAccessibilityIdentifier: "", timerAccessibilityLabel: "", timerAccessibilityHint: "",
                    layout: ResultRowLayout(
                        labelColumnWidth: style.resultLabelColumnWidth, primaryFont: style.unifiedResultPrimaryFont,
                        secondsColumnWidth: style.resultSecondsColumnWidth, rowMinHeight: style.filmResultRowMinHeight,
                        timerAction: TimerActionMetrics(diameter: style.timerActionSize, iconPointSize: style.timerActionIconSize)
                    )
                )
                let content = row.frame(width: 321).padding(20).background(Color.white).environment(\.dynamicTypeSize, textSize)
                let missing = try TextReader.missing(from: title.split(whereSeparator: \.isWhitespace).map(String.init)) { scale in
                    let renderer = ImageRenderer(content: content)
                    renderer.scale = scale
                    return try XCTUnwrap(renderer.cgImage)
                }
                XCTAssertEqual(missing, [], "\(language) \(style) \(textSize)")
            }
        }
    }

    // MARK: - Growth and cap

    func testMainTextGrowsUpToCapWhereRoomPermits() throws {
        let sizes: [UIContentSizeCategory] = [.large, .extraLarge, .extraExtraLarge]
        // iPhone 17 has room for one step, an iPhone Duo for two.
        for (posture, steps) in [(DuoPosture(name: "17", size: CGSize(width: 402, height: 638), fold: nil), 1)] + duoPostures.map({ ($0, 2) }) {
            func frames(_ textSize: UIContentSizeCategory) throws -> [String: CGRect] {
                let page = try RenderedShootingPage.page(size: posture.size, fold: posture.fold, textSize: textSize).page
                try page.applyWorstCase()
                return try textFrames(page)
            }
            var previous = try frames(sizes[0])
            for step in 1...steps {
                let next = try frames(sizes[step])
                for label in ["Shooting setup", "Reset", "Select Filters", "OD"] {
                    XCTAssertGreaterThan(try XCTUnwrap(next[label]).width, try XCTUnwrap(previous[label]).width + 1, "\(posture.name) \(label) grows at step \(step).")
                }
                previous = next
            }
            for textSize in [UIContentSizeCategory.extraExtraExtraLarge, .accessibilityMedium, Self.largest] {
                XCTAssertEqual(try frames(textSize), previous, "\(posture.name) looks the same above its cap.")
            }
        }
        // The smallest phone has no room to grow.
        let regular = try RenderedShootingPage.screen(size: smallestPhone)
        let largest = try RenderedShootingPage.screen(size: smallestPhone, textSize: Self.largest)
        XCTAssertEqual(try textFrames(largest), try textFrames(regular))
    }

    /// The frames Slice 01 rendered, at and below the default size.
    func testDefaultTextLayoutIsUnchangedByCap() throws {
        struct Reference {
            let textSize: UIContentSizeCategory
            let size: CGSize
            /// Reset, Film row, wheel, Reciprocity, last start button.
            let frames: [CGRect]
        }
        let expected = [
            Reference(textSize: .extraSmall, size: smallestPhone, frames: [
                CGRect(x: 296.3, y: 39, width: 53.7, height: 24.3), CGRect(x: 25, y: 69, width: 325, height: 42.3),
                CGRect(x: 25, y: 238, width: 158.3, height: 84), CGRect(x: 27, y: 398, width: 321, height: 42.3), CGRect(x: 312, y: 444.7, width: 36, height: 36),
            ]),
            Reference(textSize: .large, size: smallestPhone, frames: [
                CGRect(x: 294, y: 41.7, width: 56, height: 25.7), CGRect(x: 25, y: 72.3, width: 325, height: 46.7),
                CGRect(x: 25, y: 245.7, width: 158.7, height: 84), CGRect(x: 27, y: 407.7, width: 321, height: 43.7), CGRect(x: 312, y: 456.7, width: 36, height: 36),
            ]),
            Reference(textSize: .extraSmall, size: iPhone17, frames: [
                CGRect(x: 321.3, y: 53, width: 53.7, height: 24.3), CGRect(x: 27, y: 83, width: 348, height: 54.3),
                CGRect(x: 27, y: 276, width: 170, height: 108), CGRect(x: 35, y: 498, width: 332, height: 42.3), CGRect(x: 325, y: 552.7, width: 42, height: 42),
            ]),
            Reference(textSize: .large, size: iPhone17, frames: [
                CGRect(x: 319, y: 56, width: 56, height: 25.7), CGRect(x: 27, y: 86.7, width: 348, height: 58.7),
                CGRect(x: 27, y: 284, width: 170, height: 108), CGRect(x: 35, y: 506, width: 332, height: 43.7), CGRect(x: 325, y: 562, width: 42, height: 42),
            ]),
        ]
        for reference in expected {
            let screen = try RenderedShootingPage.screen(size: reference.size, textSize: reference.textSize)
            try screen.applyWorstCase()
            let rendered = [
                try screen.frame("Reset"), try screen.frame("Film row"), try screen.frame("Base Shutter", identifier: "base-shutter-picker"),
                try screen.frame("Reciprocity"), try screen.frame("Start timer from corrected exposure"),
            ]
            for (frame, wanted) in zip(rendered, reference.frames) {
                for side in [\CGRect.minX, \.minY, \.width, \.height] {
                    XCTAssertEqual(
                        frame[keyPath: side], wanted[keyPath: side], accuracy: 0.7,
                        "\(reference.textSize.rawValue) \(reference.size): \(frame) was \(wanted)"
                    )
                }
            }
        }
    }

    private func textFrames(_ page: RenderedShootingPage) throws -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for label in ["Rename camera", "Write session note", "Shooting setup", "Film row", "Select Filters", "OD"] {
            frames[label] = try page.frame(label)
        }
        for label in ["Reset", "Official table", "Reciprocity", "Start timer from corrected exposure"] {
            frames[label] = page.nodes(labeled: label).first.map(page.frame)
        }
        return frames
    }

    // MARK: - Paused timer warning

    /// The warning every Start button needs (WORKSPACE-024) is on the page
    /// once, whole and clear of the controls, and nothing moves when it
    /// comes and goes. The page marker keeps its row beside it.
    func testPausedTimerWarningIsWholeAndMovesNothing() throws {
        let key = "Starting a new timer cancels paused timers."
        for size in [smallestPhone, iPhone17] {
            for textSize in [UIContentSizeCategory.large, Self.largest] {
                for language in ["en", "ko"] {
                    let name = "\(size.width) \(textSize.rawValue) \(language)"
                    let screen = try RenderedShootingPage.screen(size: size, textSize: textSize, language: language)
                    screen.show()
                    try screen.applyWorstCase()
                    screen.viewModel.startTargetShutterTimer()
                    screen.settle(0.6)
                    let id = try XCTUnwrap(screen.viewModel.timers.first?.id)
                    let marker = try screen.pageMarker()
                    let before = try pageFrames(screen)
                    XCTAssertEqual(screen.warnings(key), [], name)

                    screen.viewModel.pauseTimer(id: id)
                    screen.settle(0.6)
                    let warnings = screen.warnings(key)
                    XCTAssertEqual(warnings.count, 1, "\(name): the warning shows once.")
                    XCTAssertEqual(try screen.textsMissing(from: [screen.localized(key)]), [], name)
                    XCTAssertEqual(try pageFrames(screen), before, name)
                    let paused = try screen.pageMarker()
                    XCTAssertEqual(paused.value, marker.value, "\(name): the marker still tells the camera's position.")
                    XCTAssertEqual(paused.frame.midY, marker.frame.midY, accuracy: 0.5, name)
                    if let warning = warnings.first {
                        XCTAssertGreaterThanOrEqual(warning.minX, paused.frame.maxX, name)
                        XCTAssertLessThanOrEqual(warning.maxX, size.width, name)
                        XCTAssertEqual(warning.height, marker.frame.height, accuracy: 0.5, "\(name): one line, as tall as the marker's text.")
                        for (label, frame) in before {
                            XCTAssertFalse(frame.intersects(warning), "\(name) \(label) \(frame) clears \(warning).")
                        }
                    }

                    screen.viewModel.resumeTimer(id: id)
                    screen.settle(0.6)
                    XCTAssertEqual(screen.warnings(key), [], name)
                    XCTAssertEqual(try pageFrames(screen), before, name)
                    XCTAssertEqual(try screen.pageMarker().frame, marker.frame, name)
                }
            }
        }
    }

    private func pageFrames(_ page: RenderedShootingPage) throws -> [String: CGRect] {
        var frames = try textFrames(page)
        for label in ["Settings", "Start target shutter timer", "Start timer from adjusted shutter"] {
            frames[label] = try page.frame(label)
        }
        frames["wheel"] = try page.frame("Base Shutter", identifier: "base-shutter-picker")
        return frames.mapValues(\.integral)
    }

    // MARK: - Sheets

    /// The cap stays on the page: a sheet opened from inside it follows the
    /// system setting.
    func testPresentedSheetKeepsSystemTextSize() throws {
        struct Heights {
            let title: CGFloat
            let confirm: CGFloat
            let page: CGFloat
        }
        func openTargetSheet(_ textSize: UIContentSizeCategory) throws -> Heights {
            let screen = try RenderedShootingPage.screen(size: iPhone17, textSize: textSize)
            let page = try screen.frame("Shooting setup").width
            XCTAssertTrue(try screen.node("Target Shutter is off").accessibilityActivate())
            screen.settle(1)
            let sheet = try XCTUnwrap(screen.presented)
            let quick = try XCTUnwrap(screen.nodes(in: sheet.view).first { $0.accessibilityLabel == screen.localized("Quick") })
            let confirm = try XCTUnwrap(screen.nodes(in: sheet.view).first { $0.accessibilityLabel == screen.localized("Confirm") })
            let heights = Heights(title: quick.accessibilityFrame.height, confirm: confirm.accessibilityFrame.height, page: page)
            sheet.dismiss(animated: false)
            screen.settle()
            return heights
        }
        let capped = try openTargetSheet(.extraLarge)
        let largest = try openTargetSheet(Self.largest)
        XCTAssertEqual(largest.page, capped.page, "The page is at its cap.")
        XCTAssertGreaterThan(largest.title, 2 * capped.title, "The sheet's text is not.")
        XCTAssertGreaterThan(largest.confirm, 1.5 * capped.confirm)
    }
}

/// Shows the shooting screen, or its pager in a chosen arrangement, on a
/// window and finds its controls in the accessibility tree. Frames are in
/// the coordinates of the shown content.
/// ND off on the shooting screen (FILTER-ND-OFF-003/004/005/008): the
/// label, its target, the wheels' cover and dimming, and the Shooting
/// Filters panel, each drawn in memory.
@MainActor
final class NDOffScreenTests: XCTestCase {
    private let smallestPhone = CGSize(width: 375, height: 667 - 20)
    private let iPhone17 = CGSize(width: 402, height: 874 - 62 - 34)

    override func setUp() async throws {
        try AccessibilityAutomation.turnOn()
    }

    override func tearDown() async throws {
        AccessibilityAutomation.restore()
    }

    // MARK: V2

    func testNDOffLabelFitsAndKeepsCardHeight() throws {
        for language in ["ko", "en"] {
            // The narrowest label column at each style's largest text.
            let strings = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init))
            let title = strings.localizedString(forKey: "Shutter\nwithout ND", value: nil, table: nil)
            let sizes: [(ExposureWorkspaceMainLayoutStyle, DynamicTypeSize)] = [(.limitedHeight, .large), (.compact, .xLarge), (.limitedHeight, .xxLarge), (.compact, .xxLarge), (.dense, .xxLarge)]
            for (style, textSize) in sizes {
                let row = ResultValueRow(
                    title: title,
                    labelAction: ResultRowLabelAction(
                        isEmphasized: true, accessibilityLabel: "", accessibilityValue: "", accessibilityHint: "",
                        accessibilityIdentifier: "", onPressChanged: { _ in }, onActivate: {}
                    ),
                    value: .duration(ExposureTimeNotation(seconds: 33_583, isApproximate: true), color: .primary),
                    valueAccessibilityIdentifier: "", canStartTimer: true, onStartTimer: {},
                    timerAccessibilityIdentifier: "", timerAccessibilityLabel: "", timerAccessibilityHint: "",
                    layout: ResultRowLayout(
                        labelColumnWidth: style.resultLabelColumnWidth, primaryFont: style.unifiedResultPrimaryFont,
                        secondsColumnWidth: style.resultSecondsColumnWidth, rowMinHeight: style.filmResultRowMinHeight,
                        timerAction: TimerActionMetrics(diameter: style.timerActionSize, iconPointSize: style.timerActionIconSize)
                    )
                )
                let content = row.frame(width: 321).padding(20).background(Color.white).environment(\.dynamicTypeSize, textSize)
                let missing = try TextReader.missing(from: title.split(whereSeparator: \.isWhitespace).map(String.init)) { scale in
                    let renderer = ImageRenderer(content: content)
                    renderer.scale = scale
                    return try XCTUnwrap(renderer.cgImage)
                }
                XCTAssertEqual(missing, [], "\(language) \(style) \(textSize)")
            }

            // The film card on the smallest phone: nothing moves.
            let screen = try RenderedShootingPage.screen(size: smallestPhone, language: language)
            try screen.applyWorstCase()
            screen.viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
            screen.settle(0.6)
            let rows = ["Reciprocity", "Start timer from corrected exposure", "Start target shutter timer"]
            // The label speaks the app's language, not the view's locale.
            func label(_ name: String) throws -> CGRect {
                screen.frame(try XCTUnwrap(screen.nodes().first { $0.isAccessibilityElement && $0.accessibilityLabel == name }, name))
            }
            let before = try rows.map { try screen.frame($0) } + [try label("Adjusted Shutter")]
            screen.viewModel.toggleNDOff()
            screen.settle(0.6)
            let after = try rows.map { try screen.frame($0) } + [try label("Shutter without ND")]
            XCTAssertEqual(after, before, "\(language): rows and the label keep their frames.")
            XCTAssertNoThrow(try label("Start timer from shutter without ND"), language)
        }
    }

    // MARK: V3

    func testNDOffLabelHitAreaIsComfortable() throws {
        let screen = try RenderedShootingPage.screen(size: smallestPhone)
        try screen.applyWorstCase()
        screen.viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
        screen.settle(0.6)
        XCTAssertEqual(ExposureWorkspaceMainLayoutStyle.limitedHeight.filmResultRowMinHeight, 36)

        let label = try screen.frame("Adjusted Shutter")
        XCTAssertGreaterThanOrEqual(label.height, 44 - 0.5)
        XCTAssertGreaterThanOrEqual(label.width, ExposureWorkspaceMainLayoutStyle.limitedHeight.resultLabelColumnWidth - 0.5)
        for other in ["Start timer from adjusted shutter", "Reciprocity", "Start timer from corrected exposure", "Start target shutter timer"] {
            let frame = try screen.frame(other)
            XCTAssertFalse(label.intersects(frame), "\(other) \(frame) is clear of the label \(label).")
        }

        // The same switch through assistive technology.
        let node = try screen.node("Adjusted Shutter")
        XCTAssertEqual(node.accessibilityValue, "ND on")
        XCTAssertTrue(node.accessibilityActivate())
        screen.settle()
        XCTAssertTrue(screen.viewModel.isNDOffApplied)
        XCTAssertEqual(try screen.node("Shutter without ND").accessibilityValue, "ND off")
    }

    // MARK: V4

    func testNDWheelCoverAppearsOnlyWhileOff() throws {
        let screen = try RenderedShootingPage.screen(size: iPhone17)
        let viewModel = screen.viewModel
        viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
        viewModel.addFilterWheel(from: .standard)
        viewModel.setNDFilterStep(NDStep(stops: 6), at: 1)
        let sets = viewModel.filterInventory.filterSets
        let mount = try XCTUnwrap(sets.lazy.flatMap { set in
            set.items.compactMap { item in
                MountedAuxiliaryFilter.initialChoice(for: item).map { MountedAuxiliaryFilter(filterSetID: set.id, itemID: item.id, choice: $0) }
            }
        }.first)
        XCTAssertNil(viewModel.applyShootingFilters(selectedFilterSetIDs: sets.map(\.id), mounts: [mount]))
        screen.settle(0.8)
        XCTAssertEqual(viewModel.filterRows.map(\.contributionStops), [10, 6])
        let base = try screen.frame("Base Shutter", identifier: "base-shutter-picker")

        func covers() -> [CGRect] {
            screen.views(NDOffWheelCover.CoverView.self).map { screen.content.view.convert($0.bounds, from: $0) }
        }
        /// The opacity each ND wheel is drawn with.
        func wheelOpacities() -> [CGFloat] {
            screen.views(UIPickerView.self)
                .filter { screen.content.view.convert($0.bounds, from: $0).minX > base.maxX }
                .map { picker in
                    sequence(first: picker as UIView, next: \.superview).reduce(1) { $0 * CGFloat($1.layer.opacity) }
                }
        }

        // On.
        XCTAssertEqual(covers(), [])
        XCTAssertEqual(wheelOpacities(), [1, 1])

        // Previewing while on: dimmed, not covered.
        viewModel.beginNDOffPreview()
        screen.settle(0.6)
        XCTAssertEqual(covers(), [])
        XCTAssertEqual(wheelOpacities().map { ($0 * 100).rounded() / 100 }, [0.55, 0.55])
        viewModel.cancelNDOffPreview()
        screen.settle(0.6)
        XCTAssertEqual(wheelOpacities(), [1, 1])

        // Off: dimmed and covered, over the wheels' viewports alone.
        viewModel.toggleNDOff()
        screen.settle(0.6)
        XCTAssertEqual(wheelOpacities().map { ($0 * 100).rounded() / 100 }, [0.55, 0.55])
        let shown = covers()
        XCTAssertEqual(shown.count, 2)
        let header = try ["Select Filters", "Stops", "OD"].map { try screen.frame($0) }
        let viewports = screen.views(UIPickerView.self)
            .map { screen.content.view.convert($0.bounds, from: $0) }
            .filter { $0.minX > base.maxX }
        XCTAssertEqual(viewports.count, 2)
        for cover in shown {
            XCTAssertEqual(cover.minY, base.minY, accuracy: 0.5, "The cover starts below the wheel's title row.")
            XCTAssertEqual(cover.maxY, base.maxY, accuracy: 0.5)
            XCTAssertTrue(
                viewports.contains { abs($0.minX - cover.minX) < 0.5 && abs($0.maxX - cover.maxX) < 0.5 },
                "The cover \(cover) is as wide as one wheel's viewport \(viewports)."
            )
            for frame in header {
                XCTAssertFalse(cover.intersects(frame))
            }
        }

        // A touch on the cover only turns ND on.
        try XCTUnwrap(screen.views(NDOffWheelCover.CoverView.self).first).touchesBegan([], with: nil)
        screen.settle(0.6)
        XCTAssertFalse(viewModel.isNDOffApplied)
        XCTAssertEqual(viewModel.filterRows.map(\.contributionStops), [10, 6])
        XCTAssertEqual(covers(), [])
        XCTAssertEqual(wheelOpacities(), [1, 1])
    }

    // MARK: V5

    func testSelectedFiltersPanelKeepsHeight() throws {
        func panel(mounted: Bool) throws -> (height: CGFloat, shutter: String?) {
            let screen = try RenderedShootingPage.screen(size: iPhone17)
            try screen.applyWorstCase()
            screen.viewModel.baseShutter = 1.0 / 30.0
            screen.viewModel.setNDFilterStep(NDStep(stops: 10), at: 0)
            if mounted {
                let red = FilterItem(name: "Red", behavior: .color(FilterExposureLoss(stops: 2.5), .red))
                let kit = try XCTUnwrap(screen.viewModel.createFilterSet(name: "Kit", color: .red, holding: red))
                XCTAssertNil(screen.viewModel.applyShootingFilters(
                    selectedFilterSetIDs: [kit.id],
                    mounts: [MountedAuxiliaryFilter(filterSetID: kit.id, itemID: red.id, choice: .registeredLoss)]
                ))
            }
            let sheet = UIHostingController(rootView: ShootingFilterSelectionView(viewModel: screen.viewModel) {})
            sheet.view.frame = CGRect(origin: .zero, size: iPhone17)
            screen.content.view.addSubview(sheet.view)
            screen.settle(0.8)
            let nodes = screen.nodes(in: sheet.view)
            func frame(_ identifier: String) throws -> CGRect {
                screen.frame(try XCTUnwrap(nodes.first { $0.identifier == identifier }, identifier))
            }
            let shutter = nodes.first { $0.identifier == "shooting-filters-shutter-without-nd" }?.accessibilityLabel
            return (try frame("shooting-filters-selected-filters").maxY - frame("shooting-filters-selected-count").minY, shutter)
        }
        let empty = try panel(mounted: false)
        let one = try panel(mounted: true)
        XCTAssertEqual(empty.shutter, "Shutter without ND, 1/30 (0.033s)")
        XCTAssertEqual(one.shutter, "Shutter without ND, 1/5 (0.189s)", "Before reciprocity, with a film selected.")
        XCTAssertEqual(one.height, empty.height, accuracy: 0.5)
    }
}

@MainActor
private final class RenderedShootingPage {
    private final class Model: ObservableObject {
        @Published var arrangement: ExposureWorkspaceArrangement
        init(_ arrangement: ExposureWorkspaceArrangement) { self.arrangement = arrangement }
    }

    private struct Pager: View {
        @ObservedObject var model: Model
        let viewModel: ExposureCalculatorViewModel
        let style: ExposureWorkspaceMainLayoutStyle
        let inputsStyle: ExposureWorkspaceMainLayoutStyle
        let maximumTextSize: DynamicTypeSize
        let height: CGFloat

        var body: some View {
            ExposureWorkspaceMainContent(
                style: style,
                inputsStyle: inputsStyle,
                arrangement: model.arrangement,
                maximumTextSize: maximumTextSize,
                viewModel: viewModel,
                availableHeight: height,
                classificationBadgeRevealEvent: 0,
                onToggleFilmSelector: {},
                onShowFilmDetails: { _ in },
                onRequestRename: { _ in },
                onOpenShootingFilters: {},
                onWriteNote: {},
                onShowAbout: {},
                onShowFilterManagement: {},
                isUtilityPageShowing: .constant(false),
                onShowCameraManagement: { _ in }
            )
        }
    }

    let viewModel: ExposureCalculatorViewModel
    private let model: Model
    let content: UIViewController
    private let window: UIWindow
    private let strings: Bundle

    var arrangement: ExposureWorkspaceArrangement {
        get { model.arrangement }
        set { model.arrangement = newValue }
    }

    var presented: UIViewController? { window.rootViewController?.presentedViewController }

    static func screen(
        size: CGSize,
        textSize: UIContentSizeCategory = .large,
        language: String? = nil,
        sessionsEnabled: Bool = true
    ) throws -> RenderedShootingPage {
        try RenderedShootingPage(
            size: size, arrangement: .singleColumn, textSize: textSize, language: language, sessionsEnabled: sessionsEnabled
        ) { coordinator, _ in
            UIHostingController(rootView: ExposureCalculatorScreen(
                coordinator: coordinator,
                bottomSheetStateStore: BottomSheetWorkspaceStateStore()
            ).environment(\.locale, Locale(identifier: language ?? Locale.current.identifier)))
        }
    }

    /// The pager as the screen lays it out in a workspace of `size` around
    /// `fold`: a hosted test has no fold of its own to report.
    static func page(
        size: CGSize,
        fold: CGRect?,
        textSize: UIContentSizeCategory,
        language: String? = nil
    ) throws -> (page: RenderedShootingPage, layout: ExposureWorkspaceLayout) {
        let layout = fold.flatMap {
            ExposureWorkspaceLayoutMetrics.foldLayout(width: size.width, height: size.height, fold: $0)
        } ?? ExposureWorkspaceLayoutMetrics.layout(forAvailableWidth: size.width, height: size.height)
        let page = try page(
            size: size, style: layout.style, inputsStyle: layout.inputsStyle, arrangement: layout.arrangement,
            maximumTextSize: ExposureWorkspaceLayoutMetrics.maximumTextSize(for: layout, height: size.height, fold: fold),
            textSize: textSize, language: language
        )
        return (page, layout)
    }

    static func page(
        size: CGSize,
        style: ExposureWorkspaceMainLayoutStyle,
        inputsStyle: ExposureWorkspaceMainLayoutStyle? = nil,
        arrangement: ExposureWorkspaceArrangement,
        maximumTextSize: DynamicTypeSize = .large,
        textSize: UIContentSizeCategory = .large,
        language: String? = nil
    ) throws -> RenderedShootingPage {
        try RenderedShootingPage(size: size, arrangement: arrangement, textSize: textSize, language: language) { coordinator, model in
            UIHostingController(rootView: Pager(
                model: model, viewModel: coordinator.viewModel, style: style,
                inputsStyle: inputsStyle ?? style, maximumTextSize: maximumTextSize, height: size.height
            ).environment(\.locale, Locale(identifier: language ?? Locale.current.identifier)))
        }
    }

    private init(
        size: CGSize,
        arrangement: ExposureWorkspaceArrangement,
        textSize: UIContentSizeCategory,
        language: String?,
        sessionsEnabled: Bool = true,
        makeContent: (WorkspaceCoordinator, Model) -> UIViewController
    ) throws {
        strings = try language.map { try XCTUnwrap(Bundle.main.path(forResource: $0, ofType: "lproj").flatMap(Bundle.init)) } ?? .main
        let coordinator = WorkspaceCoordinator(
            dependencies: ViewModelDependencies(
                calculator: ExposureCalculator(),
                timerManager: TimerManager(),
                presetFilms: LaunchPresetFilmCatalogV2.userSelectableFilms,
                contextPersistenceStore: NoOpCalculatorContextStore(),
                cameraSlotSessionPersistenceStore: NoOpCameraSlotSessionPersistenceStore(),
                metadataPersistenceStore: NoOpTimerMetadataPersistenceStore(),
                lockScreenTargetExposer: NoOpLockScreenTimerTargetExposer(),
                customFilmLibrary: CustomFilmLibrary(store: NoOpCustomFilmLibraryStore()),
                initialFilterInventory: .samples(),
                shootingSessionsEnabled: sessionsEnabled
            ),
            isFilterStackOrderingSuspended: false
        )
        viewModel = coordinator.viewModel
        model = Model(arrangement)
        content = makeContent(coordinator, model)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        // The system setting as the screen and its sheets receive it.
        window.traitOverrides.preferredContentSizeCategory = textSize
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        // Inside the window's safe area, so the content gets no insets.
        root.addChild(content)
        content.view.frame = CGRect(origin: CGPoint(x: 0, y: window.safeAreaInsets.top), size: size)
        root.view.addSubview(content.view)
        content.didMove(toParent: root)
        settle(0.6)
    }

    /// A film with a model choice, an active Target Shutter and the three
    /// film result rows.
    func applyWorstCase() throws {
        let film = try XCTUnwrap(LaunchPresetFilmCatalogV2.userSelectableFilms.first { film in
            viewModel.selectPresetFilm(film)
            return viewModel.filmDetailsModelSelection != nil
        })
        XCTAssertEqual(viewModel.selectedPresetFilm?.id, film.id)
        viewModel.setTargetShutter(240)
        settle(0.6)
    }

    func mountFourAuxiliaryFilters() throws {
        let sets = viewModel.filterInventory.filterSets
        let mounts = sets.flatMap { set in
            set.items.compactMap { item in
                MountedAuxiliaryFilter.initialChoice(for: item).map {
                    MountedAuxiliaryFilter(filterSetID: set.id, itemID: item.id, choice: $0)
                }
            }
        }
        XCTAssertNil(viewModel.applyShootingFilters(selectedFilterSetIDs: sets.map(\.id), mounts: Array(mounts.suffix(4))))
        settle(0.6)
    }

    func settle(_ seconds: TimeInterval = 0.3) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
        window.layoutIfNeeded()
    }

    func localized(_ label: String) -> String {
        strings.localizedString(forKey: label, value: label, table: nil)
    }

    func nodes() -> [NSObject] { nodes(in: content.view) }

    func views<V: UIView>(_ type: V.Type) -> [V] {
        func collect(_ view: UIView) -> [V] {
            ((view as? V).map { [$0] } ?? []) + view.subviews.flatMap(collect)
        }
        return collect(content.view)
    }

    func nodes(in root: UIView) -> [NSObject] {
        var found: [NSObject] = []
        var seen = Set<ObjectIdentifier>()
        func walk(_ node: NSObject) {
            guard seen.insert(ObjectIdentifier(node)).inserted else { return }
            found.append(node)
            (node.accessibilityElements as? [NSObject])?.forEach(walk)
            (node as? UIView)?.subviews.forEach(walk)
        }
        walk(root)
        return found
    }

    func nodes(labeled label: String) -> [NSObject] {
        let text = localized(label)
        return nodes().filter { $0.accessibilityLabel == text }
    }

    func node(_ label: String, identifier: String? = nil) throws -> NSObject {
        try XCTUnwrap(
            nodes(labeled: label).first { $0.isAccessibilityElement && (identifier == nil || $0.identifier == identifier) },
            "\(label) is in the accessibility tree."
        )
    }

    func frame(_ label: String, identifier: String? = nil) throws -> CGRect {
        frame(try node(label, identifier: identifier))
    }

    func frame(_ node: NSObject) -> CGRect {
        content.view.convert(node.accessibilityFrame, from: nil)
    }

    /// The frames at which `text` is spoken.
    func warnings(_ text: String) -> [CGRect] {
        nodes(labeled: text).filter(\.isAccessibilityElement).map(frame)
    }

    func pageMarker() throws -> (value: String?, frame: CGRect) {
        let marker = try XCTUnwrap(nodes().first { $0.identifier == "camera-slot-page-indicator" })
        return (marker.accessibilityValue, frame(marker))
    }

    /// The area of the title, Reset, film and model controls. Its bottom is
    /// the bottom of the film part when the group is one piece, give or take
    /// the point by which the model options' targets exceed their layout.
    func filmControls() throws -> CGRect {
        let optional = ["Reset", "Official table"].compactMap { nodes(labeled: $0).first.map(frame) }
        return try optional.reduce(frame("Shooting setup").union(frame("Film row"))) { $0.union($1) }
    }

    /// The group's part that holds the Base Shutter and filter controls.
    func inputsPart() throws -> NSObject { try container(of: node("Select Filters")) }

    private func container(of node: NSObject) throws -> NSObject {
        try XCTUnwrap(nodes().first { candidate in
            (candidate.accessibilityElements as? [NSObject])?.contains { $0 === node } == true
        })
    }

    /// Brings the page's window in front of the other test windows.
    func show() {
        window.isHidden = true
        window.makeKeyAndVisible()
        settle()
    }

    /// The texts that cannot be read in `controller` shown over the page.
    func textsMissing(from texts: [String], showing controller: UIViewController) throws -> [String] {
        let root = try XCTUnwrap(window.rootViewController)
        root.addChild(controller)
        controller.view.frame = content.view.frame
        root.view.addSubview(controller.view)
        controller.didMove(toParent: root)
        defer {
            controller.willMove(toParent: nil)
            controller.view.removeFromSuperview()
            controller.removeFromParent()
        }
        settle(0.6)
        return try TextReader.missing(from: texts) { scale in
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            return try XCTUnwrap(UIGraphicsImageRenderer(size: controller.view.bounds.size, format: format).image { _ in
                controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
            }.cgImage)
        }
    }

    /// The texts that cannot be read whole in the drawn page.
    func textsMissing(from texts: [String]) throws -> [String] {
        try TextReader.missing(from: texts) { scale in
            settle()
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            return try XCTUnwrap(UIGraphicsImageRenderer(size: content.view.bounds.size, format: format).image { _ in
                content.view.drawHierarchy(in: content.view.bounds, afterScreenUpdates: true)
            }.cgImage)
        }
    }

    struct WheelValueInk {
        let above: CGFloat
        let selected: CGFloat
        let below: CGFloat
    }

    /// Heights in points of the digits the Base Shutter wheel draws in its
    /// selection band, above it and below it.
    func wheelValueInk() throws -> WheelValueInk {
        let wheel = try frame("Base Shutter", identifier: "base-shutter-picker")
        let scale: CGFloat = 3
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(size: wheel.size, format: format).image { _ in
            content.view.drawHierarchy(
                in: CGRect(origin: CGPoint(x: -wheel.minX, y: -wheel.minY), size: content.view.bounds.size),
                afterScreenUpdates: true
            )
        }
        let source = try XCTUnwrap(image.cgImage)
        let width = source.width, height = source.height
        var pixels = [UInt8](repeating: 0, count: width * height)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        // Between the rounded corners, only digits differ from the fill
        // around them.
        let bandReach = Int(18 * scale)
        func ink(_ rows: Range<Int>, fillRow: Int) -> CGFloat {
            let fill = Int(pixels[fillRow * width + width / 4])
            let drawn = rows.filter { y in
                (width / 4..<width * 3 / 4).contains { abs(Int(pixels[y * width + $0]) - fill) > 20 }
            }
            guard let first = drawn.first, let last = drawn.last else { return 0 }
            return CGFloat(last - first + 1) / scale
        }
        let middle = height / 2
        return WheelValueInk(
            above: ink(0..<middle - bandReach, fillRow: 2),
            selected: ink(middle - Int(12 * scale)..<middle + Int(12 * scale), fillRow: middle),
            below: ink(middle + bandReach..<height, fillRow: 2)
        )
    }

    func touchReachesWheel(at point: CGPoint) -> Bool {
        var view = content.view.hitTest(point, with: nil)
        while let current = view {
            if current is UIPickerView { return true }
            view = current.superview
        }
        return false
    }

    func scrollViews() -> [UIScrollView] {
        func collect(_ view: UIView) -> [UIScrollView] {
            ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(collect)
        }
        return collect(content.view).filter { !($0 is UITableView) }
    }
}

private extension NSObject {
    var identifier: String? {
        responds(to: NSSelectorFromString("accessibilityIdentifier"))
            ? value(forKey: "accessibilityIdentifier") as? String
            : nil
    }
}

/// Turns on the accessibility runtime, as UI tests do, so SwiftUI builds its
/// accessibility tree in a hosted test.
private enum AccessibilityAutomation {
    private static var previous: Int32?

    private static func symbol<T>(_ name: String, as type: T.Type) throws -> T {
        let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
        return unsafeBitCast(try XCTUnwrap(dlsym(library, name), name), to: type)
    }

    static func turnOn() throws {
        previous = try symbol("_AXSAutomationEnabled", as: (@convention(c) () -> Int32).self)()
        try symbol("_AXSSetAutomationEnabled", as: (@convention(c) (Int32) -> Void).self)(1)
    }

    static func restore() {
        guard let previous else { return }
        try? symbol("_AXSSetAutomationEnabled", as: (@convention(c) (Int32) -> Void).self)(previous)
        self.previous = nil
    }
}

/// Reads text from a drawn image, so a shortened text counts as missing.
private enum TextReader {
    /// Recognition sometimes returns nothing or misreads a letter, so a miss
    /// is read again at other scales.
    static func missing(from texts: [String], image: (CGFloat) throws -> CGImage) throws -> [String] {
        // The approximation sign is read as a tilde or not at all.
        func compact(_ text: String) -> String { text.lowercased().filter { !$0.isWhitespace && $0 != "≈" } }
        var missing = texts
        for scale in [CGFloat(3), 4, 2] where !missing.isEmpty {
            let request = VNRecognizeTextRequest()
            request.recognitionLanguages = ["ko-KR", "en-US"]
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image(scale)).perform([request])
            let read = request.results?.flatMap { $0.topCandidates(3).map { compact($0.string) } } ?? []
            missing = missing.filter { text in !read.contains { $0.contains(compact(text)) } }
        }
        return missing
    }
}
