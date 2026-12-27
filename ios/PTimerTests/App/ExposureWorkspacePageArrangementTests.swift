// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import UIKit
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

/// Shows the shooting screen, or its pager in a chosen arrangement, on a
/// window and finds its controls in the accessibility tree. Frames are in
/// the coordinates of the shown content.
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
        let height: CGFloat

        var body: some View {
            ExposureWorkspaceMainContent(
                style: style,
                inputsStyle: inputsStyle,
                arrangement: model.arrangement,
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
    private let content: UIViewController
    private let window: UIWindow

    var arrangement: ExposureWorkspaceArrangement {
        get { model.arrangement }
        set { model.arrangement = newValue }
    }

    var presented: UIViewController? { window.rootViewController?.presentedViewController }

    static func screen(size: CGSize) throws -> RenderedShootingPage {
        try RenderedShootingPage(size: size, arrangement: .singleColumn) { coordinator, _ in
            UIHostingController(rootView: ExposureCalculatorScreen(
                coordinator: coordinator,
                bottomSheetStateStore: BottomSheetWorkspaceStateStore()
            ))
        }
    }

    static func page(
        size: CGSize,
        style: ExposureWorkspaceMainLayoutStyle,
        inputsStyle: ExposureWorkspaceMainLayoutStyle? = nil,
        arrangement: ExposureWorkspaceArrangement
    ) throws -> RenderedShootingPage {
        try RenderedShootingPage(size: size, arrangement: arrangement) { coordinator, model in
            UIHostingController(rootView: Pager(
                model: model, viewModel: coordinator.viewModel, style: style,
                inputsStyle: inputsStyle ?? style, height: size.height
            ))
        }
    }

    private init(
        size: CGSize,
        arrangement: ExposureWorkspaceArrangement,
        makeContent: (WorkspaceCoordinator, Model) -> UIViewController
    ) throws {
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
                initialFilterInventory: .samples()
            ),
            isFilterStackOrderingSuspended: false
        )
        viewModel = coordinator.viewModel
        model = Model(arrangement)
        content = makeContent(coordinator, model)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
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
        Bundle.main.localizedString(forKey: label, value: label, table: nil)
    }

    func nodes() -> [NSObject] {
        var found: [NSObject] = []
        var seen = Set<ObjectIdentifier>()
        func walk(_ node: NSObject) {
            guard seen.insert(ObjectIdentifier(node)).inserted else { return }
            found.append(node)
            (node.accessibilityElements as? [NSObject])?.forEach(walk)
            (node as? UIView)?.subviews.forEach(walk)
        }
        walk(content.view)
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
