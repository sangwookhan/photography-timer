// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import PTimerKit
import PTimerCore
import UIKit

struct ExposureCalculatorScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var systemTextSize
    @State private var pendingRepeatReveal: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The screen owns `WorkspaceCoordinator` for workspace-lifetime
    /// state. The coordinator itself is wiring-only; redraws are driven
    /// by observed child models and the view-model facade.
    @StateObject private var coordinator: WorkspaceCoordinator
    @StateObject private var viewModel: ExposureCalculatorViewModel
    @StateObject private var bottomSheetStateStore: BottomSheetWorkspaceStateStore
    @StateObject private var bottomSheetSnapshotStore: BottomSheetWorkspaceSnapshotStore
    /// Shared audible-alarm player; observed so the timer strip / window show a
    /// stop-alarm state while a completion alarm is sounding (PTIMER-73).
    @ObservedObject private var alarmPlayer = AVAudioTimerAlarmPlayer.shared
    /// Shared passive silent-mode advisory; observed so the small non-blocking
    /// banner can appear when a foreground entry is muted-likely (PTIMER-73).
    @ObservedObject private var silentModeAdvisory = SilentModeAdvisoryController.shared

    /// Film selector visibility lives at the screen level so the
    /// overlay can render above both the camera workspace and the
    /// timer card strip. Toggling does not touch the Timers
    /// presentation detent or any timer state.
    @State private var isFilmSelectorPresented = false
    @State private var classificationBadgeRevealEvent = 0
    @State private var presentedFilmDetails: FilmModeDetailsDisplayState?
    /// Slot id currently being renamed via the title-tap sheet.
    /// `.sheet(item:)` keys off this so dismissal clears it back to
    /// `nil` automatically. Only the active slot can request a
    /// rename — the title affordance on inactive pages is hidden.
    @State private var slotIDPendingRename: CameraSlotID?
    /// Visibility of camera management (CAMERA-PAGER-002): reachable
    /// from the Settings menu and the empty-pager state, including
    /// while timers are running.
    @State private var isCameraManagementPresented = false
    /// The pager's trailing utility page is showing (transient; relaunch
    /// returns to the active camera, CAMERA-PAGER-007).
    @State private var isUtilityPageShowing = false
    /// The window's reserved regions, for the side rail's placement.
    @State private var reservedRegions = ReservedRegionSnapshot()
    /// Where camera management was opened from, to choose where closing
    /// it returns to.
    @State private var cameraManagementOrigin: CameraManagementOrigin = .settings
    /// Visibility of the custom-film editor sheet. Toggled by the
    /// header "+" button inside the film selector; the selector
    /// collapses first so the sheet presents over a stable
    /// background.
    @State private var isCustomFilmEditorPresented = false
    /// When non-nil, the editor opens in Edit mode prefilled from
    /// this existing custom film. `.sheet(item:)` keys off this so
    /// dismissal clears it back to nil.
    @State private var customFilmBeingEdited: EditingCustomFilmIdentity?
    /// PTIMER-180: drives the Create-Formula-from-table sheet — a
    /// create-mode formula editor seeded from a saved custom table.
    @State private var customFormulaSeed: CustomFormulaSeedContext?
    /// PTIMER-180: id of a table the photographer asked to turn into a
    /// formula from inside the table editor. The seeded formula editor
    /// is presented only after the table editor sheet dismisses (a new
    /// sheet cannot be presented while another is dismissing), via the
    /// sheet's `onDismiss`.
    @State private var pendingFormulaSeedFilmID: String?
    @State private var isAboutPresented = false
    /// Global Filter management from the Settings menu (FILTER-FLOW-006).
    @State private var isFilterManagementPresented = false
    /// Visibility of Shooting Filters (FILTER-FLOW-002): the Select
    /// Filters button, the Plus Shooting filters action, and the
    /// mounted summary all open the same sheet.
    @State private var isShootingFilterSelectionPresented = false
    /// The note opened from the header (SESSION-NOTE-014); its session is
    /// chosen when it opens and stays fixed until it closes.
    @State private var shootingNote: ShootingSessionNoteModel?

    /// Everything this screen presents over or beside the camera pages.
    private var presentedSurfaces: [Bool] {
        [
            isFilmSelectorPresented, presentedFilmDetails != nil, slotIDPendingRename != nil,
            isCameraManagementPresented, isUtilityPageShowing, isCustomFilmEditorPresented,
            customFilmBeingEdited != nil, customFormulaSeed != nil, isAboutPresented,
            isFilterManagementPresented, isShootingFilterSelectionPresented, shootingNote != nil,
            bottomSheetStateStore.isExpanded,
        ]
    }

    private let bottomSheetAdapter: BottomSheetWorkspacePresentationAdapter

    /// Persists the (possibly just-edited) table, then queues the
    /// seeded Custom Formula editor to open once the table editor
    /// sheet finishes dismissing. `dismiss` closes the current table
    /// editor sheet.
    private func saveTableThenSeedFormula(_ tableFilm: FilmIdentity, dismiss: () -> Void) {
        viewModel.addCustomFilm(tableFilm)
        pendingFormulaSeedFilmID = tableFilm.id
        dismiss()
    }

    /// Edit-flow editor for a saved custom film. PTIMER-180: re-hydrate
    /// the linked reference table from the formula's persisted
    /// `referenceTableFilmID` so the graph markers and the Calculation
    /// Basis Reference / Error columns reappear (the creation flow holds
    /// the anchors in memory; the edit flow opens from persistence).
    /// Tables and unlinked formulas resolve to no anchors and edit as
    /// before. Anchors come from the table's *current* state, so a
    /// table edited after the formula was saved is reflected here
    /// without changing the saved formula parameters.
    @ViewBuilder
    private func customFilmEditorSheet(
        for editing: EditingCustomFilmIdentity
    ) -> some View {
        let resolution = CustomFilmReferenceTableResolver.resolve(for: editing.film) {
            viewModel.customFilmLibrary.film(withID: $0)
        }
        CustomFilmEditorView(
            editing: editing.film,
            linkedReferenceTableAnchors: resolution.anchors,
            linkedReferenceTableMissing: resolution.isLinkedButMissing,
            onSave: { updated in
                // Upsert by id replaces the existing entry in place, so
                // any running timer's identity snapshot stays frozen at
                // its start-time values while live calculations switch
                // to the edited formula on the next read.
                viewModel.addCustomFilm(updated)
                customFilmBeingEdited = nil
            },
            onCreateFormula: { tableFilm in
                saveTableThenSeedFormula(tableFilm) {
                    customFilmBeingEdited = nil
                }
            },
            onCancel: {
                customFilmBeingEdited = nil
            }
        )
    }

    /// `onDismiss` hook for the table editor sheets: if a Create
    /// Custom Formula action is pending, resolve the saved table and
    /// present the seeded formula editor. Re-resolves the seed from the
    /// persisted table so an unfittable edit safely opens nothing.
    private func presentPendingFormulaSeed() {
        guard let filmID = pendingFormulaSeedFilmID else { return }
        pendingFormulaSeedFilmID = nil
        guard let film = viewModel.customFilmLibrary.film(withID: filmID),
              let seed = CustomFilmEditorFormState.creatingFormula(fromTable: film) else {
            return
        }
        customFormulaSeed = CustomFormulaSeedContext(
            sourceFilmID: film.id,
            seedFormState: seed,
            linkedTableAnchors: customTableAnchors(of: film)
        )
    }

    @MainActor
    init() {
        // The coordinator owns the four child models and the
        // view-model facade used by current views.
        self.init(
            coordinator: WorkspaceCoordinator(
                dependencies: ViewModelDependencyFactory.production(),
                isFilterStackOrderingSuspended: UIAccessibility.isVoiceOverRunning
            ),
            bottomSheetStateStore: BottomSheetWorkspaceStateStore()
        )
    }

    @MainActor
    init(
        coordinator: WorkspaceCoordinator,
        bottomSheetStateStore: BottomSheetWorkspaceStateStore
    ) {
        let viewModel = coordinator.viewModel
        let adapter = BottomSheetWorkspacePresentationAdapter(
            timeContext: viewModel.timerTimeContext,
            compactCompletedSupplementaryText: viewModel.compactCompletedSupplementaryText
        )

        _coordinator = StateObject(wrappedValue: coordinator)
        _viewModel = StateObject(wrappedValue: viewModel)
        _bottomSheetStateStore = StateObject(wrappedValue: bottomSheetStateStore)
        self.bottomSheetAdapter = adapter
        _bottomSheetSnapshotStore = StateObject(
            wrappedValue: BottomSheetWorkspaceSnapshotStore(
                initialTimers: viewModel.timers,
                initialNDNotationMode: viewModel.ndNotationMode,
                timersPublisher: viewModel.$timers.eraseToAnyPublisher(),
                ndNotationModePublisher: viewModel.$ndNotationMode.eraseToAnyPublisher(),
                adapter: adapter
            )
        )

        assertNoKoreanUIStrings([
            "View All"
        ])
    }

    var body: some View {
        GeometryReader { geometry in
            let snapshot = bottomSheetSnapshotStore.snapshot
            let hasTimers = Self.hasTimerPresentation(in: snapshot)
            let showsHistoryCard = !hasTimers && viewModel.shootingSessionWorkspace.showsHistoryCard
            // `geometry.size` is already safe-area-trimmed, so pass
            // it as the workspace area without re-subtracting safe
            // insets. The ZStack below lives in the same trimmed
            // region; bottom paddings measure from its bottom edge.
            // The system side area holds the compact timers when it is
            // wide and long enough (WORKSPACE-032/034); the page then
            // keeps the strip's height.
            let contentFrame = geometry.frame(in: .global)
            // An active fold, in this content area's coordinates.
            let fold = reservedRegions.fold?.offsetBy(dx: -contentFrame.minX, dy: -contentFrame.minY)
            let sideRail = reservedRegions.window.isEmpty ? nil : CompactTimerRailPlacement.placement(
                content: contentFrame,
                window: reservedRegions.window,
                reserved: reservedRegions.occlusions + [reservedRegions.fold].compactMap { $0 },
                cardHeight: BottomSheetCompactDockMetrics.timerCardHeight
            )
            let workspaceHeight = ExposureWorkspaceLayoutMetrics.availableMainContentHeight(
                workspaceArea: geometry.size.height,
                withSideRail: sideRail != nil
            )
            // Around an active fold when the content fits beside it
            // (SHELL-061/062); otherwise by the room alone.
            let layout = fold.flatMap {
                ExposureWorkspaceLayoutMetrics.foldLayout(
                    width: geometry.size.width,
                    height: workspaceHeight,
                    fold: $0
                )
            } ?? ExposureWorkspaceLayoutMetrics.layout(
                forAvailableWidth: geometry.size.width,
                height: workspaceHeight
            )
            // Beside a vertical fold the page marker stays with the
            // camera context and the strip takes the larger side.
            let foldSides = fold.flatMap { FoldSides(fold: $0, width: geometry.size.width) }
            let style = layout.style
            let maximumTextSize = ExposureWorkspaceLayoutMetrics.maximumTextSize(
                for: layout,
                height: workspaceHeight,
                fold: fold
            )

            ZStack(alignment: .bottom) {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                ReservedRegionReader { reservedRegions = $0 }
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                ExposureWorkspaceMainContent(
                    style: style,
                    inputsStyle: layout.inputsStyle,
                    arrangement: layout.arrangement,
                    maximumTextSize: maximumTextSize,
                    viewModel: viewModel,
                    availableHeight: workspaceHeight,
                    classificationBadgeRevealEvent: classificationBadgeRevealEvent,
                    onToggleFilmSelector: {
                        isFilmSelectorPresented.toggle()
                    },
                    onShowFilmDetails: { details in
                        presentedFilmDetails = details
                    },
                    onRequestRename: { slotID in
                        slotIDPendingRename = slotID
                    },
                    onOpenShootingFilters: {
                        isShootingFilterSelectionPresented = true
                    },
                    onWriteNote: {
                        shootingNote = viewModel.shootingSessionWorkspace.makeShootingNoteModel()
                    },
                    onShowAbout: {
                        isAboutPresented = true
                    },
                    onShowFilterManagement: {
                        isFilterManagementPresented = true
                    },
                    isUtilityPageShowing: $isUtilityPageShowing,
                    onShowCameraManagement: { origin in
                        cameraManagementOrigin = origin
                        isCameraManagementPresented = true
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                // Page marker — anchored above the rail's reserved
                // band. y-position is independent of timer presence.
                if let indicator = CameraPagerNavigation.indicator(
                    displayedCameraCount: viewModel.availableCameraSlots.count,
                    activeCameraIndex: viewModel.activeCameraSlotIndex,
                    isUtilityPageShowing: isUtilityPageShowing
                ) {
                    CameraSlotPagerIndicator(
                        indicator: indicator,
                        cancellationNoticeModel: viewModel.timerCancellationNoticeModel
                    )
                    .dynamicTypeSize(...maximumTextSize)
                    .padding(
                        .bottom,
                        ExposureWorkspaceLayoutMetrics.pageMarkerBottomOffset(withSideRail: sideRail != nil)
                    )
                    .within(foldSides?.leading)
                }

                if let sideRail {
                    if hasTimers {
                        sideRailView(sideRail, snapshot: snapshot, contentFrame: contentFrame)
                    } else if showsHistoryCard {
                        placeInSideRail(
                            CompactHistoryCard(onTap: openHistory, cardWidth: sideRail.cardWidth),
                            sideRail,
                            contentFrame: contentFrame
                        )
                    }
                } else {
                    // Running timer preview rail boundary. Always
                    // rendered so the area reads as a preview surface
                    // even when no cards are present.
                    TimerPreviewRailBackground()
                        .padding(
                            .bottom,
                            ExposureWorkspaceLayoutMetrics.timerStripBottomOffset()
                        )
                        .within(foldSides?.larger)

                    // Compact timer cards — rendered inside the rail
                    // band when timers exist.
                    if hasTimers {
                        CompactTimerCardStripView(
                            snapshot: snapshot,
                            onItemTap: { id in
                                Self.handleCompactCardTap(
                                    id: id,
                                    in: snapshot,
                                    store: bottomSheetStateStore
                                )
                            },
                            onOverflowTap: {
                                Self.handleOverflowTap(
                                    in: snapshot,
                                    store: bottomSheetStateStore
                                )
                            },
                            soundingAlarmTimerID: alarmPlayer.soundingTimerID,
                            onStopAlarm: { alarmPlayer.stop() }
                        )
                        .padding(
                            .bottom,
                            ExposureWorkspaceLayoutMetrics.timerStripBottomOffset()
                        )
                        .within(foldSides?.larger)
                        .allowsHitTesting(!isFilmSelectorPresented)
                        .accessibilityIdentifier("main-screen-timer-strip-container")
                    } else if showsHistoryCard {
                        CompactHistoryCard(onTap: openHistory)
                            .padding(.leading, BottomSheetCompactDockMetrics.contentInsets.leading)
                            .padding(.vertical, BottomSheetCompactDockMetrics.contentInsets.top)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(height: BottomSheetCompactDockMetrics.viewportHeight, alignment: .top)
                            .padding(
                                .bottom,
                                ExposureWorkspaceLayoutMetrics.timerStripBottomOffset()
                            )
                            .within(foldSides?.larger)
                            .allowsHitTesting(!isFilmSelectorPresented)
                    }
                }

                if isFilmSelectorPresented {
                    Button {
                        isFilmSelectorPresented = false
                    } label: {
                        Color.black.opacity(0.06)
                            .ignoresSafeArea()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("film-selector-overlay-dismiss")

                    FilmSelectorOverlay(
                        sections: viewModel.filmSelectorSections,
                        selectedFilmID: viewModel.selectedSelectorEntryID,
                        onSelectEntry: { entry in
                            viewModel.selectEntry(entry)
                            isFilmSelectorPresented = false
                        },
                        onCreateCustomFilm: {
                            // Dismiss the selector first so the
                            // editor sheet presents over a stable
                            // background — leaving the selector up
                            // would double-stack a material overlay
                            // behind the form sheet.
                            isFilmSelectorPresented = false
                            isCustomFilmEditorPresented = true
                        },
                        onDeleteCustomFilm: { filmID in
                            // Drop the row immediately so the picker
                            // reflects the deletion; if the deleted
                            // row was active, the ViewModel clears
                            // the selection internally.
                            viewModel.deleteCustomFilm(id: filmID)
                        },
                        onEditCustomFilm: { filmID in
                            // Edit collapses the selector and opens
                            // the editor prefilled from the existing
                            // film.
                            guard let film = viewModel.customFilmLibrary
                                .film(withID: filmID) else {
                                return
                            }
                            isFilmSelectorPresented = false
                            customFilmBeingEdited = EditingCustomFilmIdentity(film: film)
                        },
                        onCreateFormulaFromTable: { filmID in
                            // PTIMER-180: seed a NEW formula from the
                            // saved table's fitted formula and open the
                            // existing formula editor, pre-linked to the
                            // table for reference / error display.
                            guard let film = viewModel.customFilmLibrary.film(withID: filmID),
                                  let seed = CustomFilmEditorFormState.creatingFormula(fromTable: film) else {
                                return
                            }
                            isFilmSelectorPresented = false
                            customFormulaSeed = CustomFormulaSeedContext(
                                sourceFilmID: film.id,
                                seedFormState: seed,
                                linkedTableAnchors: customTableAnchors(of: film)
                            )
                        },
                        style: style
                    )
                    .padding(.top, screenLevelSelectorOverlayTopPadding(
                        style: style,
                        textSize: min(systemTextSize, maximumTextSize)
                    ))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                }
            }
            .animation(.easeInOut(duration: 0.16), value: isFilmSelectorPresented)
            .modifier(TimerStartFailureModifier(
                workspace: bottomSheetStateStore.isExpanded ? nil : viewModel.shootingSessionWorkspace
            ))
            .fullScreenCover(isPresented: timersWindowBinding, onDismiss: { pendingRepeatReveal = nil }) {
                FullScreenTimersWindow(
                    snapshot: bottomSheetSnapshotStore.snapshot,
                    openFocus: bottomSheetStateStore.openFocus,
                    onPauseTimer: viewModel.pauseTimer,
                    onResumeTimer: viewModel.resumeTimer,
                    onCancelTimer: viewModel.cancelTimer,
                    onRemoveTimer: viewModel.removeTimer,
                    onCloneTimer: { id in
                        // Look the source timer up on the facade rather
                        // than threading the row's full RunningTimerItem
                        // through the snapshot — the snapshot carries
                        // presentation values, not the metadata-bearing
                        // runtime item the clone path needs.
                        guard let source = viewModel.timers.first(where: { $0.id == id }) else {
                            return
                        }
                        if source.status == .paused {
                            pendingRepeatReveal = viewModel.cloneTimer(from: source)
                        } else if let newID = viewModel.cloneTimer(from: source) {
                            bottomSheetStateStore.focusTimer(newID)
                        }
                    },
                    onClearCompletedTimers: viewModel.clearCompletedTimers,
                    onClose: bottomSheetStateStore.collapse,
                    soundingAlarmTimerID: alarmPlayer.soundingTimerID,
                    onStopAlarm: { alarmPlayer.stop() },
                    cancellationNoticeModel: viewModel.timerCancellationNoticeModel,
                    sessionWorkspace: viewModel.shootingSessionWorkspace,
                    pendingRepeatReveal: pendingRepeatReveal,
                    onRepeatMoveCompleted: { id in
                        guard pendingRepeatReveal == id else { return }
                        bottomSheetStateStore.focusTimer(id)
                    },
                    onRepeatReveal: { id in
                        if pendingRepeatReveal == id { pendingRepeatReveal = nil }
                    }
                )
            }
            // Presented via `isPresented` (not `item`) so switching the
            // profile/model inside Details refreshes the snapshot in
            // place. An `item` binding would re-present the sheet when
            // the snapshot identity changes, resetting the detent
            // (PTIMER-159).
            .sheet(
                isPresented: Binding(
                    get: { presentedFilmDetails != nil },
                    set: { if !$0 { presentedFilmDetails = nil } }
                )
            ) {
                Group {
                    if let details = presentedFilmDetails {
                        FilmModeDetailsSheet(
                            details: details,
                            onSelectProfile: { profileID in
                                viewModel.selectProfileVariant(profileID: profileID)
                                // Re-read the recomputed snapshot so the open
                                // sheet reflects the newly active profile/model.
                                presentedFilmDetails = viewModel.filmModeDetailsDisplayState
                            }
                        )
                    }
                }
                .boundedTaskPresentation()
            }
            .sheet(isPresented: $isShootingFilterSelectionPresented) {
                ShootingFilterSelectionView(viewModel: viewModel) {
                    isShootingFilterSelectionPresented = false
                }
                .boundedTaskPresentation()
            }
            .sheet(item: $slotIDPendingRename) { slotID in
                CameraSlotRenameSheet(
                    slotID: slotID,
                    initialName: viewModel.cameraSlotIdentity(for: slotID)?.displayName ?? "",
                    onSave: { newName in
                        viewModel.renameCamera(slotID, to: newName)
                    }
                )
                .boundedTaskPresentation()
            }
            .sheet(isPresented: $isCameraManagementPresented, onDismiss: handleCameraManagementDismissed) {
                CameraManagementView(viewModel: viewModel) {
                    isCameraManagementPresented = false
                }
                .boundedTaskPresentation()
            }
            .sheet(isPresented: $isCustomFilmEditorPresented, onDismiss: presentPendingFormulaSeed) {
                CustomFilmEditorView(
                    onSave: { film in
                        viewModel.addCustomFilm(film)
                        // New-custom flow: auto-select the freshly
                        // saved film into the current slot so the
                        // photographer is not dropped back into "No
                        // film" after creating one.
                        viewModel.selectPresetFilm(film)
                        isCustomFilmEditorPresented = false
                    },
                    onCreateFormula: { tableFilm in
                        saveTableThenSeedFormula(tableFilm) {
                            isCustomFilmEditorPresented = false
                        }
                    },
                    onCancel: {
                        isCustomFilmEditorPresented = false
                    }
                )
                .boundedTaskPresentation()
            }
            .sheet(item: $customFilmBeingEdited, onDismiss: presentPendingFormulaSeed) { editing in
                customFilmEditorSheet(for: editing)
                .boundedTaskPresentation()
            }
            .sheet(item: $customFormulaSeed) { seed in
                CustomFilmEditorView(
                    seededFormState: seed.seedFormState,
                    linkedReferenceTableAnchors: seed.linkedTableAnchors,
                    isSeededFormulaCreate: true,
                    onSave: { film in
                        // A new, independent custom formula profile.
                        // Auto-select it like the New-custom flow.
                        viewModel.addCustomFilm(film)
                        viewModel.selectPresetFilm(film)
                        customFormulaSeed = nil
                    },
                    onCancel: {
                        // Cancel discards the formula; the saved table
                        // is untouched.
                        customFormulaSeed = nil
                    }
                )
                .boundedTaskPresentation()
            }
            .sheet(item: $shootingNote) { note in
                ShootingNoteSheet(
                    noteModel: note,
                    sessions: viewModel.shootingSessionWorkspace.sessions,
                    snapshot: bottomSheetSnapshotStore.snapshot
                ) {
                    shootingNote = nil
                }
                .boundedTaskPresentation()
            }
            .sheet(isPresented: $isAboutPresented) {
                PTimerAboutView()
                .boundedTaskPresentation()
            }
            .sheet(isPresented: $isFilterManagementPresented) {
                FilterManagementView(viewModel: viewModel) {
                    isFilterManagementPresented = false
                }
                .boundedTaskPresentation()
            }
        }
        .onDisappear { viewModel.invalidateRequiredNDGuidance() }
        // Opening or closing any sheet, cover or overlay of this screen
        // is a screen operation: it turns ND on (FILTER-ND-OFF-004).
        .onChange(of: presentedSurfaces) { _, _ in viewModel.prepareForInput() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                viewModel.invalidateRequiredNDGuidance()
                viewModel.prepareForInput()
            }
            guard newPhase == .active else {
                return
            }

            // Foreground reactivation reconciles process-alive timers.
            // Relaunch restore is initialization-driven in TimerManager
            // and is not re-triggered from lifecycle observers.
            viewModel.reconcileTimersAfterAppBecomesActive()

            // Passive silent-mode advisory (PTIMER-73): off the Start path,
            // suppressed while a completion alarm is sounding.
            silentModeAdvisory.handleAppBecameActive(
                isAlarmSounding: alarmPlayer.soundingTimerID != nil
            )
        }
        .onChange(of: isMainSurfaceCovered) { wasCovered, isCovered in
            if isCovered { viewModel.invalidateRequiredNDGuidance() }
            if FilmClassificationBadgeVisibility.isMainReturn(
                wasCovered: wasCovered,
                isCovered: isCovered
            ) {
                classificationBadgeRevealEvent &+= 1
            }
        }
        .onAppear {
            viewModel.setFilterStackOrderingSuspended(UIAccessibility.isVoiceOverRunning)
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIAccessibility.voiceOverStatusDidChangeNotification
            )
        ) { _ in
            viewModel.setFilterStackOrderingSuspended(UIAccessibility.isVoiceOverRunning)
        }
        // An ACTUAL automatic empty-wheel removal is announced exactly
        // once while VoiceOver runs (FILTER-STACK-006); scheduling,
        // deferral, and no-op cleanups publish nothing to announce.
        .onChange(of: viewModel.emptyFilterWheelRemoval) { _, removal in
            guard let removal, UIAccessibility.isVoiceOverRunning else { return }
            UIAccessibility.post(
                notification: .announcement,
                argument: FilterWheelPresenter.emptyWheelRemovalText(count: removal.removedCount)
            )
        }
        .overlay(alignment: .bottom) {
            silentModeAdvisoryBanner
        }
        .overlay(alignment: .top) {
            TimerCancellationNoticeView(model: viewModel.timerCancellationNoticeModel)
                .padding(.top, 12)
        }
    }

    /// Small, non-blocking advisory banner (PTIMER-73). It overlays only the
    /// bottom strip, so the rest of the screen stays interactive; it never
    /// gates Start. Tapping it, or a short timeout, dismisses it.
    @ViewBuilder private var silentModeAdvisoryBanner: some View {
        if silentModeAdvisory.isAdvisoryVisible {
            Text(SilentModeAdvisoryController.advisoryText)
                .font(.footnote)
                .multilineTextAlignment(.center)
                // Fixed warning amber on dark text, the same in light and dark
                // mode, so the advisory stands out against the bottom UI rather
                // than blending in (PTIMER-73).
                .foregroundStyle(Color(red: 0.16, green: 0.10, blue: 0.02))
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(red: 1.0, green: 0.84, blue: 0.36), in: Capsule())
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
                .shadow(radius: 6, y: 2)
                .onTapGesture { silentModeAdvisory.dismissAdvisory() }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    silentModeAdvisory.dismissAdvisory()
                }
        }
    }

    /// Binds `BottomSheetWorkspaceStateStore`'s detent to a Boolean
    /// the `.fullScreenCover` modifier consumes. The store predates
    /// PTIMER-126 and uses `.compact`/`.large` terminology;
    /// `.large` now means "the full-screen Timers window is
    /// presented".
    private var timersWindowBinding: Binding<Bool> {
        Binding(
            get: { bottomSheetStateStore.isExpanded },
            set: { newValue in
                if newValue {
                    bottomSheetStateStore.expand()
                } else {
                    bottomSheetStateStore.collapse()
                }
            }
        )
    }

    /// A return to the calculator from any modal, picker, timer surface, or
    /// pager utility page is a qualifying badge event. This derived signal
    /// covers surfaces dismissed without changing the selected film.
    private var isMainSurfaceCovered: Bool {
        isFilmSelectorPresented
            || presentedFilmDetails != nil
            || slotIDPendingRename != nil
            || isCameraManagementPresented
            || isUtilityPageShowing
            || isCustomFilmEditorPresented
            || customFilmBeingEdited != nil
            || customFormulaSeed != nil
            || isAboutPresented
            || shootingNote != nil
            || isFilterManagementPresented
            || isShootingFilterSelectionPresented
            || bottomSheetStateStore.isExpanded
    }

    /// True when the snapshot should surface a closed-state timer
    /// strip. False when no timers exist — in which case the strip,
    /// the open affordance, and any Timers chrome are all hidden.
    static func hasTimerPresentation(in snapshot: BottomSheetWorkspaceSnapshot) -> Bool {
        !snapshot.compactItems.isEmpty
    }

    /// Routes a compact-card tap to the appropriate full-screen
    /// focus. Active/paused cards focus the row by id so the row
    /// scrolls into view; completed cards focus the
    /// `Recently Completed` section header so the section title
    /// and `Clear` button stay visible (PTIMER-126).
    static func handleCompactCardTap(
        id: UUID,
        in snapshot: BottomSheetWorkspaceSnapshot,
        store: BottomSheetWorkspaceStateStore
    ) {
        let item = snapshot.compactItems.first(where: { $0.id == id })

        switch item?.status {
        case .completed, .canceled:
            store.expandFocusingCompletedSection()
        case .running, .paused:
            store.expandAndFocusActiveTimer(id)
        case nil:
            store.expand()
        }
    }

    /// Overflow tap routes to a sensible section header depending
    /// on what's in the snapshot:
    ///
    /// - any active or paused timer present → Active section header
    /// - only completed timers present → Recently Completed section header
    /// - empty snapshot → no focus
    ///
    /// Active here is the same as "not completed" so paused timers
    /// also count.
    static func handleOverflowTap(
        in snapshot: BottomSheetWorkspaceSnapshot,
        store: BottomSheetWorkspaceStateStore
    ) {
        let hasActive = snapshot.compactItems.contains { $0.status != .completed }
        let hasAnyCompleted = snapshot.compactItems.contains { $0.status == .completed }

        if hasActive {
            store.expandFocusingActiveSection()
        } else if hasAnyCompleted {
            store.expandFocusingCompletedSection()
        } else {
            store.expand()
        }
    }

    /// Top padding for the film selector overlay so it drops below
    /// the camera title row. Measured from the top of the trimmed
    /// ZStack; the top safe area sits above and is owned by SwiftUI.
    private func screenLevelSelectorOverlayTopPadding(
        style: ExposureWorkspaceMainLayoutStyle,
        textSize: DynamicTypeSize
    ) -> CGFloat {
        style.topPadding + style.selectorOverlayTopPadding(at: textSize)
    }

    /// Closing camera management returns by entry route (CAMERA-PAGER-007).
    private func handleCameraManagementDismissed() {
        let target = CameraPagerNavigation.returnTarget(
            from: cameraManagementOrigin,
            displayedCameraCount: viewModel.availableCameraSlots.count
        )
        isUtilityPageShowing = target == .utilityPage
    }
}

/// Internal so tests can render the pager in each arrangement.
struct ExposureWorkspaceMainContent: View {
    let style: ExposureWorkspaceMainLayoutStyle
    let inputsStyle: ExposureWorkspaceMainLayoutStyle
    let arrangement: ExposureWorkspaceArrangement
    /// The largest text size the camera pages follow (SHELL-020).
    let maximumTextSize: DynamicTypeSize
    @ObservedObject var viewModel: ExposureCalculatorViewModel
    let availableHeight: CGFloat
    let classificationBadgeRevealEvent: Int
    let onToggleFilmSelector: () -> Void
    let onShowFilmDetails: (FilmModeDetailsDisplayState) -> Void
    let onRequestRename: (CameraSlotID) -> Void
    let onOpenShootingFilters: () -> Void
    let onWriteNote: () -> Void
    let onShowAbout: () -> Void
    let onShowFilterManagement: () -> Void
    @Binding var isUtilityPageShowing: Bool
    let onShowCameraManagement: (CameraManagementOrigin) -> Void

    private static let pagerSpace = "camera-pager"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !viewModel.isCameraListEditable {
                CameraDataUnavailableView()
                    .padding(.top, style.topPadding)
            } else if viewModel.availableCameraSlots.isEmpty {
                EmptyCameraPagerView(
                    onManageCameras: { onShowCameraManagement(.emptyState) },
                    onAddCamera: { viewModel.addCamera() }
                )
                .padding(.top, style.topPadding)
            } else {
            TabView(selection: pageSelectionBinding) {
                ForEach(viewModel.availableCameraSlots, id: \.self) { slotID in
                    CameraSlotCalculatorPage(
                        pageState: viewModel.cameraSlotPageState(for: slotID),
                        viewModel: viewModel,
                        style: style,
                        inputsStyle: inputsStyle,
                        arrangement: arrangement,
                        classificationBadgeRevealEvent: classificationBadgeRevealEvent,
                        onToggleFilmSelector: onToggleFilmSelector,
                        onShowFilmDetails: onShowFilmDetails,
                        onRequestRename: {
                            onRequestRename(slotID)
                        },
                        onOpenShootingFilters: onOpenShootingFilters,
                        onWriteNote: onWriteNote,
                        onShowAbout: onShowAbout,
                        onShowFilterManagement: onShowFilterManagement,
                        onShowCameraManagement: { onShowCameraManagement(.settings) }
                    )
                    .dynamicTypeSize(...maximumTextSize)
                    // Inside the pager, so the page does not cut off the
                    // name row's targets above the row.
                    .padding(.top, style.topPadding)
                    // A sideways swipe turns ND on as soon as the page
                    // moves, even when it settles back (FILTER-ND-OFF-004).
                    .onGeometryChange(for: Bool.self) { page in
                        abs(page.frame(in: .named(Self.pagerSpace)).minX) > 1
                    } action: { hasMoved in
                        if hasMoved, slotID == viewModel.activeCameraSlotID { viewModel.prepareForInput() }
                    }
                    .tag(CameraPagerPage.camera(slotID))
                }
                CameraManagementUtilityPage(
                    isShowing: isUtilityPageShowing,
                    onManageCameras: { onShowCameraManagement(.utilityPage) },
                    onAddCamera: {
                        // Adding settles on the new, now-active camera.
                        if viewModel.addCamera() != nil {
                            isUtilityPageShowing = false
                        }
                    }
                )
                .padding(.top, style.topPadding)
                .tag(CameraPagerPage.utilityPage)
            }
            // Page style with an always-hidden index strip — the
            // screen-level `CameraSlotPagerIndicator` is the only
            // pager surface. Hosting it here would re-introduce the
            // content-driven marker movement we are deliberately
            // moving away from.
            .tabViewStyle(.page(indexDisplayMode: .never))
            .indexViewStyle(.page(backgroundDisplayMode: .never))
            // Re-seeded after every camera-list edit (see
            // `cameraListRevision`).
            .id(viewModel.cameraListRevision)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .coordinateSpace(.named(Self.pagerSpace))
            }
        }
        // VoiceOver users get explicit slot-step actions on the
        // workspace container in addition to TabView's
        // gesture-driven paging — the dot indicator stays
        // non-interactive so the slot transition source is
        // single-rooted on the workspace itself.
        .accessibilityAction(named: Text("Next camera")) {
            if isUtilityPageShowing { return }
            if CameraPagerNavigation.revealsUtilityPage(
                activeCameraIndex: viewModel.activeCameraSlotIndex,
                displayedCameraCount: viewModel.availableCameraSlots.count
            ) {
                isUtilityPageShowing = true
            } else {
                viewModel.selectNextCameraSlot()
            }
        }
        .accessibilityAction(named: Text("Previous camera")) {
            if isUtilityPageShowing {
                isUtilityPageShowing = false
            } else {
                viewModel.selectPreviousCameraSlot()
            }
        }
        .padding(.horizontal, style.horizontalPadding)
        .padding(.bottom, style.bottomPadding)
        .frame(
            maxWidth: .infinity,
            minHeight: availableHeight,
            maxHeight: availableHeight,
            alignment: .top
        )
        .accessibilityIdentifier("exposure-main-content")
    }

    /// Binding that bridges `TabView`'s selection to the ViewModel's
    /// single state-transition entry point. `selectCameraSlot(_:)`
    /// remains the source of truth for cameras — TabView's gesture paging
    /// fires the setter once after the snap completes. The utility page is
    /// not a camera: settling on it changes no camera, calculator, or timer
    /// state.
    private var pageSelectionBinding: Binding<CameraPagerPage> {
        Binding(
            get: {
                CameraPagerNavigation.page(
                    activeCamera: viewModel.activeCameraSlotID,
                    firstDisplayedCamera: viewModel.availableCameraSlots.first,
                    isUtilityPageShowing: isUtilityPageShowing
                )
            },
            set: { newSelection in
                switch newSelection {
                case .utilityPage:
                    isUtilityPageShowing = true
                case let .camera(slotID):
                    isUtilityPageShowing = false
                    viewModel.selectCameraSlot(slotID)
                }
            }
        )
    }
}

/// Single calculator workspace page consumed by the slot `TabView`.
/// Active and inactive pages render the same visual layout — the
/// only difference is binding source: the active page binds its
/// pickers to live `CalculatorModel` state so wheel drags propagate
/// immediately, while inactive pages bind to constants drawn from
/// `pageState`. `.allowsHitTesting(false)` on inactive pages keeps
/// the photographer's swipe-paging gesture clean even on a brief
/// peek where the wheel is partially exposed.
private struct CameraSlotCalculatorPage: View {
    let pageState: CameraSlotPageState
    @ObservedObject var viewModel: ExposureCalculatorViewModel
    let style: ExposureWorkspaceMainLayoutStyle
    let inputsStyle: ExposureWorkspaceMainLayoutStyle
    let arrangement: ExposureWorkspaceArrangement
    let classificationBadgeRevealEvent: Int
    let onToggleFilmSelector: () -> Void
    let onShowFilmDetails: (FilmModeDetailsDisplayState) -> Void
    /// Tap handler for the slot title rename affordance. Wired
    /// through only on the active page; inactive pages pass `nil`
    /// so the title renders as plain text.
    let onRequestRename: () -> Void
    let onOpenShootingFilters: () -> Void
    let onWriteNote: () -> Void
    let onShowAbout: () -> Void
    let onShowFilterManagement: () -> Void
    let onShowCameraManagement: () -> Void

    /// Occupied filter spaces of this page: the ND wheels plus one for
    /// a visible auxiliary summary (FILTER-STACK-007).
    private var occupiedSpaceCount: Int {
        if pageState.isActive {
            return viewModel.occupiedFilterSpaceCount
        }
        return viewModel.filterWheels(forPage: pageState).count
            + (viewModel.mountedAuxiliaryFilters(forPage: pageState).isEmpty ? 0 : 1)
    }

    var body: some View {
        ExposureWorkspacePageArrangement(
            arrangement: arrangement,
            resultSpacerMinLength: style.resultFlowSpacerMinLength
        ) {
            CameraNameRow(
                cameraSlotTitle: pageState.cameraDisplayName,
                activeCameraSlotID: pageState.slotID,
                onRequestRename: pageState.isActive ? onRequestRename : nil,
                showsNoteAction: viewModel.shootingSessionWorkspace.isShootingSessionEnabled,
                onWriteNote: pageState.isActive ? onWriteNote : {},
                onShowAbout: pageState.isActive ? onShowAbout : {},
                onShowFilterManagement: pageState.isActive ? onShowFilterManagement : {},
                onShowCameraManagement: pageState.isActive ? onShowCameraManagement : {},
                showRequiredND: viewModel.showRequiredND,
                onSetShowRequiredND: { viewModel.showRequiredND = $0 },
                style: style,
                shortenedSessionIntervals: viewModel.shortenedSessionIntervals,
                onSetShortenedSessionIntervals: { viewModel.shortenedSessionIntervals = $0 },
                onOpenSettings: { viewModel.prepareForInput() }
            )
            .layoutPriority(1)
        } filmSetup: {
            FilmSetupView(
                activeCameraSlotID: pageState.slotID,
                selectorEntries: viewModel.filmSelectorEntries,
                selectedFilmID: pageState.selectedSelectorEntryID,
                filmSelectionDisplayState: pageState.filmSelectionDisplayState,
                isActivePage: pageState.isActive,
                classificationBadgeRevealEvent: classificationBadgeRevealEvent,
                onToggleSelector: pageState.isActive ? onToggleFilmSelector : {},
                // The active-model selector is sourced from the live view
                // model and shown only on the active page (the main screen).
                activeModelSummary: pageState.isActive ? viewModel.activeFilmModelSummary : nil,
                modelSelection: pageState.isActive ? viewModel.filmDetailsModelSelection : nil,
                takesRepeatedModelTap: pageState.isActive && viewModel.isNDOffApplied,
                onSelectModel: { profileID in
                    guard pageState.isActive else { return }
                    viewModel.selectProfileVariant(profileID: profileID)
                },
                showsResetAction: pageState.isActive && viewModel.canResetFilmModeWorkingContext,
                onResetFilmModeContext: pageState.isActive ? viewModel.resetFilmModeWorkingContext : {},
                onOpenReset: { viewModel.prepareForInput() },
                style: style
            )
            .setupGroupPart(joined: arrangement.dividesSetupGroup ? nil : .bottom, style: style)
            // The film selector and Reset are required visible
            // content, so they share the priority of the Target
            // Shutter and result cards.
            .layoutPriority(1)
        } inputs: {
            VStack(alignment: .leading, spacing: 0) {
            if !arrangement.dividesSetupGroup {
                SetupGroupDivider(style: inputsStyle)
            }

            // Target Shutter goal row — sits between the film/profile
            // card and the Base Shutter / ND Filter controls because
            // the target is a shooting input, not a secondary read of
            // the result. Stop-difference is computed against the
            // Adjusted Shutter (non-film) or Corrected Exposure (film);
            // see `TargetShutterPresenter`.
            TargetShutterSectionView(
                displayState: viewModel.targetShutterDisplayState(forPage: pageState),
                canStartTimer: pageState.isActive && viewModel.canStartTargetShutterTimer,
                onSetTarget: pageState.isActive
                    ? { seconds in viewModel.setTargetShutter(seconds) }
                    : { _ in },
                onClearTarget: pageState.isActive ? viewModel.clearTargetShutter : {},
                onStartTargetTimer: pageState.isActive ? viewModel.startTargetShutterTimer : {},
                onOpenEntry: { viewModel.prepareForInput() },
                style: inputsStyle
            )

            SetupGroupDivider(style: inputsStyle)

            VariableSectionView(
                baseShutter: baseShutterBinding,
                ndFilterSteps: viewModel.ndFilterSteps(forPage: pageState),
                filterWheels: viewModel.filterWheels(forPage: pageState),
                filterRows: viewModel.filterRows(forPage: pageState),
                displaySelections: pageState.isActive
                    ? viewModel.displayWheelSelections
                    : viewModel.filterWheels(forPage: pageState).map(\.selection),
                trackedSelections: pageState.isActive
                    ? viewModel.trackedWheelSelections
                    : viewModel.filterWheels(forPage: pageState).map(\.selection),
                ndFilterWheelIDs: viewModel.ndFilterWheelIDs(forPage: pageState),
                shutterSpeeds: viewModel.pickerShutterStepSeconds(forPage: pageState),
                rowOptionsForWheel: { index in
                    // Active page: budget-truncated per-wheel rows
                    // (30-stop structural limit, item exclusivity).
                    // Inactive pages render static snapshot wheels:
                    // each shows just its own committed row.
                    if pageState.isActive {
                        return viewModel.filterWheelRowOptions(forWheel: index)
                    }
                    let rows = viewModel.filterRows(forPage: pageState)
                    guard rows.indices.contains(index) else { return [] }
                    return [FilterWheelRowOption(row: rows[index], unavailability: nil)]
                },
                filterSetColor: { viewModel.filterSetColor(for: $0) },
                filterSourceName: { viewModel.filterSourceName($0) },
                formatShutterStepLabel: viewModel.formatShutterStepLabel,
                ndNotationMode: viewModel.ndNotationMode,
                onSelectNotationMode: {
                    // Choosing the current notation again is still a
                    // screen operation (FILTER-ND-OFF-004).
                    viewModel.prepareForInput()
                    viewModel.ndNotationMode = $0
                },
                onBaseShutterInteractionBegin: {
                    guard pageState.isActive else { return }
                    viewModel.beginBaseShutterInteraction()
                },
                onContinuousBaseShutterChange: { value in
                    guard pageState.isActive else { return }
                    viewModel.updateLiveBaseShutter(value)
                },
                onBaseShutterInteractionRelease: {
                    guard pageState.isActive else { return }
                    viewModel.releaseBaseShutterInteraction()
                },
                onBaseShutterInteractionEnd: {
                    guard pageState.isActive else { return }
                    viewModel.finishBaseShutterInteraction()
                },
                // Owned-picker measurements (PTIMER-199 v2): no gate,
                // no animation scope here — the ViewModel's state
                // machine judges every event (identity + generation)
                // and owns the barrier's withAnimation.
                onNDWheelRowObserved: { wheelID, selection, generation in
                    guard pageState.isActive else { return }
                    viewModel.filterWheelDidObserveRow(selection, wheelID: wheelID, generation: generation)
                },
                onNDWheelSelected: { wheelID, selection, generation in
                    guard pageState.isActive else { return }
                    viewModel.filterWheelDidSelect(selection, wheelID: wheelID, generation: generation)
                },
                onNDWheelTouchBegan: { wheelID, generation in
                    guard pageState.isActive else { return }
                    viewModel.ndWheelTouchBegan(wheelID: wheelID, generation: generation)
                },
                onNDWheelTouchEnded: { wheelID in
                    guard pageState.isActive else { return }
                    viewModel.ndWheelTouchEnded(wheelID: wheelID)
                },
                onNDWheelOverscrollReleased: { wheelID, generation in
                    guard pageState.isActive else { return }
                    viewModel.ndWheelOverscrollReleased(wheelID: wheelID, generation: generation)
                },
                isNDWheelResolved: { wheelID in
                    pageState.isActive ? viewModel.isNDWheelResolved(wheelID) : true
                },
                areNDWheelsInteractive: pageState.isActive
                    ? viewModel.areNDWheelsInteractive
                    : false,
                ndWheelGeneration: pageState.isActive ? viewModel.ndWheelGeneration : 0,
                showsAddFilterWheelControl: pageState.isActive && viewModel.showsAddFilterWheelControl,
                isFilterInteractionQuiet: pageState.isActive && viewModel.isNDWheelInteractionQuiet,
                onAddFilterWheel: { source in
                    guard pageState.isActive else { return }
                    viewModel.addFilterWheel(from: source)
                },
                selectedFilterSource: pageState.isActive
                    ? viewModel.selectedFilterSource
                    : .standard,
                addUnavailabilityText: { source in
                    pageState.isActive ? viewModel.filterAddUnavailabilityText(for: source) : nil
                },
                onOpenShootingFilters: {
                    guard pageState.isActive else { return }
                    onOpenShootingFilters()
                },
                auxiliarySummary: viewModel.auxiliaryFilterSummary(forPage: pageState),
                occupiedSpaceCount: occupiedSpaceCount,
                filterPlusChoices: viewModel.filterPlusChoices,
                movingWheelStatus: pageState.isActive ? viewModel.movingWheelStatus : nil,
                filterRejectionNotice: pageState.isActive ? viewModel.filterRejectionNotice : nil,
                idleSourceSummary: viewModel.filterSourceSummary(forPage: pageState),

                ndStackTotalDisplayState: pageState.isActive
                    ? viewModel.ndStackTotalDisplayState
                    : NDStackTotalDisplayState(
                        effectiveStep: pageState.ndStep,
                        wheelCount: 1
                    ),
                requiredNDGuidance: pageState.isActive ? viewModel.requiredNDGuidanceDisplayState : nil,
                requiredNDPhase: pageState.isActive ? viewModel.requiredNDGuidancePhase : .ordinary,
                requiredNDGeneration: viewModel.requiredNDGuidanceGeneration,
                onRequiredNDTransitionComplete: { phase, token in
                    guard pageState.isActive else { return }
                    viewModel.completeRequiredNDTransition(phase, token: token)
                },
                onFilterStatusInteraction: viewModel.invalidateRequiredNDGuidance,
                ndOff: NDWheelOffDisplay(
                    isShown: pageState.isNDOffShown,
                    isApplied: pageState.isActive && viewModel.isNDOffApplied,
                    onTurnOn: { viewModel.prepareForInput() }
                ),
                style: inputsStyle
            )
            }
            .setupGroupPart(joined: arrangement.dividesSetupGroup ? nil : .top, style: inputsStyle)
            // Below a fold this part has no visible title, so it names the
            // group it belongs to (RESET-008).
            .accessibilityElement(children: .contain)
            .accessibilityLabel(arrangement.dividesSetupGroup ? Text("Shooting setup") : Text(verbatim: ""))
            .layoutPriority(1)
        } results: {
            ResultSectionView(
                isFilmWorkflowActive: pageState.isFilmWorkflowActive,
                calculationResult: viewModel.calculationResult(forPage: pageState),
                filmModeExposureResultState: viewModel.filmModeExposureResultState(forPage: pageState),
                canShowFilmDetails: pageState.isActive && viewModel.canShowFilmDetails,
                adjustedShutterLabel: pageState.adjustedShutterLabel,
                onNDOffPressChanged: { isPressed in
                    if isPressed {
                        viewModel.beginNDOffPreview()
                    } else {
                        viewModel.cancelNDOffPreview()
                    }
                },
                onToggleNDOff: viewModel.toggleNDOff,
                canStartTimer: pageState.isActive && viewModel.canStartTimer,
                onStartTimer: pageState.isActive ? viewModel.startTimer : {},
                onStartFilmAdjustedShutterTimer: pageState.isActive
                    ? viewModel.startFilmAdjustedShutterTimer
                    : {},
                onStartFilmCorrectedExposureTimer: pageState.isActive
                    ? viewModel.startFilmCorrectedExposureTimer
                    : {},
                onShowFilmDetails: {
                    // Details is always opened with ND on
                    // (FILTER-ND-OFF-004/005).
                    viewModel.prepareForInput()
                    guard pageState.isActive,
                          let details = viewModel.filmModeDetailsDisplayState else {
                        return
                    }
                    onShowFilmDetails(details)
                },
                style: style
            )
            // Result card carries the photographer's primary read.
            // The `filmResultCardMinHeight` floor enforced inside
            // `ResultSectionView` keeps the 3-row film hierarchy
            // from being compressed past its inner clipShape.
            .padding(.top, arrangement.placesResultsBelowSetup ? style.setupResultsGap : 0)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(pageState.isActive)
        .accessibilityIdentifier("camera-slot-page-\(pageState.slotID.rawValue)")
    }

    /// Routes the wheel picker's `Binding<Double>` to live state when
    /// the page is active and to a constant otherwise.
    private var baseShutterBinding: Binding<Double> {
        if pageState.isActive {
            return Binding(
                get: { viewModel.baseShutter },
                set: { viewModel.baseShutter = $0 }
            )
        }
        return .constant(pageState.baseShutter)
    }

}

struct FilmClassificationBadgeVisibility {
    static let visibleDuration = Duration.seconds(3)

    static func isMainReturn(wasCovered: Bool, isCovered: Bool) -> Bool {
        wasCovered && !isCovered
    }

    static func shouldBeginFade(after elapsed: Duration) -> Bool {
        elapsed >= visibleDuration
    }

    private(set) var isVisible = false
    private(set) var generation = 0

    mutating func reveal(isActiveFilm: Bool) -> Int {
        generation += 1
        isVisible = isActiveFilm
        return generation
    }

    mutating func hide(ifGeneration expectedGeneration: Int) {
        guard generation == expectedGeneration else { return }
        isVisible = false
    }
}

/// The camera name with the note and Settings actions (RESET-005). It sits
/// above the Shooting setup group because Reset does not change any of it.
private struct CameraNameRow: View {
    /// Active camera slot's display name. Used as the screen's main
    /// title so the workspace itself reads as "the page for this
    /// camera." Sourced from the slot identity's computed
    /// `displayName` so the rename surface can change the displayed
    /// text without touching this view.
    let cameraSlotTitle: String
    /// Identity of the slot driving the title. Wired to
    /// `.contentTransition` so a slot switch crossfades the title
    /// rather than swapping it instantly.
    let activeCameraSlotID: CameraSlotID
    /// Tap handler that opens the rename sheet. Non-nil only on the
    /// active page — inactive pages render the title as plain text
    /// so the photographer cannot rename a slot they are not on.
    let onRequestRename: (() -> Void)?
    /// False where the build has no shooting sessions; the camera name then
    /// takes the note action's width (SESSION-AVAIL-003).
    let showsNoteAction: Bool
    let onWriteNote: () -> Void
    let onShowAbout: () -> Void
    let onShowFilterManagement: () -> Void
    let onShowCameraManagement: () -> Void
    let showRequiredND: Bool
    let onSetShowRequiredND: (Bool) -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var shortenedSessionIntervals = false
    var onSetShortenedSessionIntervals: (Bool) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            ZStack(alignment: .leading) {
                // Keeps the row's height when a long name shrinks, so
                // nothing below it moves.
                Text(verbatim: " ")
                    .font(style.headerTitleFont)
                    .hidden()

                slotTitleView
                    .font(style.headerTitleFont)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.18), value: activeCameraSlotID)
                    .accessibilityIdentifier("camera-slot-title")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Already the largest text on the page: the height goes to the
            // smaller text, and a long name keeps its room (SHELL-020).
            .dynamicTypeSize(...DynamicTypeSize.large)

            HStack(spacing: 0) {
                if showsNoteAction {
                    Button(action: onWriteNote) { headerGlyph("note.text") }
                    .tint(Color.secondary)
                    .padding(.vertical, -Self.controlOverhang)
                    .accessibilityLabel(Text("Write session note"))
                    .accessibilityIdentifier("shooting-note-button")
                }

                // Global Settings (FILTER-FLOW-006): inventory management
                // and About. Camera-specific Shooting Filters stays on the
                // wheel header, Plus, and the summary.
                Menu {
                    Section {
                        Button(
                            "Show required ND",
                            systemImage: showRequiredND ? "checkmark.square" : "square",
                            action: toggleRequiredND
                        )
                        .menuActionDismissBehavior(.disabled)
                        .accessibilityHint("Show total attenuation needed while adjusting Base.")
                        .accessibilityIdentifier("settings-required-nd")
                        // `Menu` reports its opening only through its content.
                        .onAppear(perform: onOpenSettings)
                    } header: {
                        Text("Show total attenuation needed while adjusting Base.")
                    }
                    Button("Cameras", systemImage: "camera", action: onShowCameraManagement)
                        .accessibilityIdentifier("settings-camera-management")
                    Button("Filter management", systemImage: "camera.filters", action: onShowFilterManagement)
                        .accessibilityIdentifier("settings-filter-management")
                    Button("About", systemImage: "info.circle", action: onShowAbout)
                        .accessibilityHint("Opens app version, legal, support, and film data information")
                        .accessibilityIdentifier("about-ptimer-button")
                    #if DEBUG
                    Menu("Debug tools", systemImage: "ladybug") {
                        Button(
                            "Shorten session intervals",
                            systemImage: shortenedSessionIntervals ? "checkmark.square" : "square"
                        ) { onSetShortenedSessionIntervals(!shortenedSessionIntervals) }
                        .menuActionDismissBehavior(.disabled)
                        .accessibilityValue(shortenedSessionIntervals ? Text("On") : Text("Off"))
                        .accessibilityIdentifier("debug-shorten-session-intervals")
                    }
                    #endif
                } label: {
                    headerGlyph("gearshape")
                }
                .padding(.vertical, -Self.controlOverhang)
                .tint(Color.secondary)
                .accessibilityLabel(Text("Settings"))
                .accessibilityValue(Text("Show required ND: \(requiredNDStateText(showRequiredND))"))
                .accessibilityIdentifier("settings-button")
            }
            // Lines the last glyph up with the group's content.
            .padding(.trailing, -Self.glyphInset)
        }
        .padding(.horizontal, style.sectionCardPadding)
        .padding(.bottom, style.nameRowGap)
    }

    /// Side room around a header glyph inside its target. The targets touch
    /// but do not overlap.
    private static let glyphInset: CGFloat = 4
    /// The platform's minimum control width.
    private static let minimumTargetWidth: CGFloat = 28
    /// How far the 44-point targets extend past the row, so they add no
    /// height to the header.
    private static let controlOverhang: CGFloat = 13

    /// The label carries the whole target: a hit shape alone does not widen
    /// a menu's target.
    private func headerGlyph(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.body.weight(.semibold))
            .padding(.horizontal, Self.glyphInset)
            .frame(minWidth: Self.minimumTargetWidth, minHeight: 44)
            .contentShape(Rectangle())
    }

    private func requiredNDStateText(_ enabled: Bool) -> String {
        enabled ? String(localized: "required-nd-setting-on") : String(localized: "required-nd-setting-off")
    }

    private func toggleRequiredND() {
        let enabled = !showRequiredND
        onSetShowRequiredND(enabled)
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(
            notification: .announcement,
            argument: String(localized: "Show required ND: \(requiredNDStateText(enabled))")
        )
    }

    @ViewBuilder
    private var slotTitleView: some View {
        // Inactive pages render the title as plain text — the page
        // itself is `.allowsHitTesting(false)` so even a wrapped
        // Button would not fire, but keeping the view shape distinct
        // matches "rename only on the active page" without relying
        // on a global hit-test guard.
        if let onRequestRename {
            Button(action: onRequestRename) {
                HStack(spacing: 6) {
                    Text(cameraSlotTitle)
                        .foregroundStyle(.primary)
                    // Smaller than the header controls: it belongs to the name.
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Rename camera"))
            .accessibilityValue(Text(cameraSlotTitle))
            .accessibilityHint("Opens a sheet to rename the camera")
            .accessibilityIdentifier("camera-slot-rename-button")
        } else {
            Text(cameraSlotTitle)
        }
    }
}

/// The Shooting setup group's title row with Reset, the film selection and
/// its model (RESET-005/006).
private struct FilmSetupView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var badgeVisibility = FilmClassificationBadgeVisibility()
    @State private var badgeHideTask: Task<Void, Never>?
    let activeCameraSlotID: CameraSlotID
    let selectorEntries: [FilmSelectorEntry]
    let selectedFilmID: String?
    let filmSelectionDisplayState: FilmSelectionDisplayState
    let isActivePage: Bool
    let classificationBadgeRevealEvent: Int
    let onToggleSelector: () -> Void
    /// Compact active-model summary (name + calculation) for the
    /// single-model case; `nil` when no film is selected. PTIMER-159.
    let activeModelSummary: FilmModeActiveModelSummary?
    /// Present only when the selected film exposes more than one model;
    /// drives the inline segmented model selector.
    let modelSelection: FilmModeDetailsModelSelectionState?
    /// Switches the active model inline (main-screen segmented control).
    let takesRepeatedModelTap: Bool
    let onSelectModel: (String) -> Void
    let showsResetAction: Bool
    let onResetFilmModeContext: () -> Void
    var onOpenReset: () -> Void = {}
    let style: ExposureWorkspaceMainLayoutStyle

    /// Gates the destructive reset behind an explicit confirmation so a
    /// single accidental tap cannot wipe the slot's shooting setup.
    /// PTIMER-208.
    @State private var showsResetConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: style.headerContentSpacing) {
            HStack(spacing: 8) {
                Text("Shooting setup")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("shooting-setup-title")

                Spacer(minLength: 0)

                // While Reset is hidden its space stays, so showing it moves
                // nothing (RESET-005) and its confirmation stays anchored.
                ZStack {
                    resetButton.hidden()
                    if showsResetAction {
                        resetButton
                    }
                }
                .confirmationDialog(
                    "Reset shooting setup?",
                    isPresented: $showsResetConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Reset settings", role: .destructive) {
                        onResetFilmModeContext()
                    }
                    Button("Cancel", role: .cancel) {}
                }
            }
            .frame(minHeight: style.setupTitleRowHeight)

            FilmSelectionRow(
                selectorEntries: selectorEntries,
                selectedFilmID: selectedFilmID,
                displayState: filmSelectionDisplayState,
                showsClassificationBadge: badgeVisibility.isVisible,
                onToggleSelector: onToggleSelector,
                style: style
            )

            if let modelSelection {
                // Compact inline segmented selector for quick switching
                // while the main calculation values stay visible.
                ReciprocityModelSegmentedSelector(
                    selection: modelSelection,
                    onSelect: onSelectModel,
                    takesRepeatedTap: takesRepeatedModelTap
                )
            } else if let activeModelSummary {
                // Single-model film: one compact line, no selector.
                ReciprocityModelCompactLabel(summary: activeModelSummary)
            }
        }
        .onAppear { revealClassificationBadge() }
        .onChange(of: selectedFilmID) { _, _ in revealClassificationBadge() }
        .onChange(of: isActivePage) { _, _ in revealClassificationBadge() }
        .onChange(of: classificationBadgeRevealEvent) { _, _ in revealClassificationBadge() }
        .onChange(of: activeCameraSlotID) { _, _ in revealClassificationBadge() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { revealClassificationBadge() }
        }
        .onDisappear { badgeHideTask?.cancel() }
    }

    private var resetButton: some View {
        Button("Reset") {
            onOpenReset()
            showsResetConfirmation = true
        }
        .font(.footnote.weight(.semibold))
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint(.secondary)
        .fixedSize()
        .accessibilityHint("Clears the restored Film mode setup")
        .accessibilityIdentifier("film-mode-reset-button")
    }

    private func revealClassificationBadge() {
        badgeHideTask?.cancel()
        let hasClassification = selectedFilmID != nil
            && filmSelectionDisplayState.colorBadgeText != nil
            && filmSelectionDisplayState.polarityBadgeText != nil
        var generation = 0
        withAnimation(.easeIn(duration: 0.15)) {
            generation = badgeVisibility.reveal(
                isActiveFilm: isActivePage && hasClassification
            )
        }
        guard badgeVisibility.isVisible else {
            return
        }
        badgeHideTask = Task { @MainActor in
            let clock = ContinuousClock()
            let revealedAt = clock.now
            try? await Task.sleep(for: FilmClassificationBadgeVisibility.visibleDuration)
            guard !Task.isCancelled,
                  FilmClassificationBadgeVisibility.shouldBeginFade(
                    after: revealedAt.duration(to: clock.now)
                  ) else { return }
            withAnimation(.easeOut(duration: 0.3)) {
                badgeVisibility.hide(ifGeneration: generation)
            }
        }
    }
}

private struct FilmSelectionRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let selectorEntries: [FilmSelectorEntry]
    let selectedFilmID: String?
    let displayState: FilmSelectionDisplayState
    let showsClassificationBadge: Bool
    let onToggleSelector: () -> Void
    let style: ExposureWorkspaceMainLayoutStyle

    var body: some View {
        Button(action: onToggleSelector) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(displayState.primaryText)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .accessibilityIdentifier("film-row-selection")

                    if let secondaryText = displayState.secondaryText {
                        Text(secondaryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .accessibilityIdentifier("film-row-profile-qualifier")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                ZStack(alignment: .trailing) {
                    if let colorBadge = displayState.colorBadgeText,
                       let polarityBadge = displayState.polarityBadgeText {
                        HStack(spacing: 4) {
                            classificationBadge(colorBadge)
                            classificationBadge(polarityBadge)
                        }
                        .opacity(showsClassificationBadge ? 1 : 0)
                    }
                }
                // Both badges fill this space at the default size.
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: 140, height: 28, alignment: .trailing)
                .accessibilityHidden(true)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, style.sectionCardPadding)
            .padding(.vertical, style.filmSelectorVerticalPadding(at: textSize))
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Film row")
        .accessibilityValue(selectedFilmAccessibilityValue)
        .accessibilityHint("Opens preset film selection")
        .accessibilityIdentifier("film-row-button")
    }

    private var selectedFilmAccessibilityValue: String {
        selectorEntries.first(where: { $0.id == selectedFilmID })?.primaryText
            ?? displayState.primaryText
    }

    private func classificationBadge(_ title: String) -> some View {
        Text(title)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(Color.accentColor.opacity(0.12), in: Capsule())
    }
}

/// Compact inline segmented model selector on the main calculation
/// screen (PTIMER-159). Switches the active reciprocity model in place
/// — the photographer keeps seeing the calculation values — without a
/// standalone heading or large card. Shown only when the selected film
/// exposes more than one model.
private struct ReciprocityModelSegmentedSelector: View {
    let selection: FilmModeDetailsModelSelectionState
    let onSelect: (String) -> Void
    /// True while ND is off: a tap on the current segment, which the
    /// control itself never reports, has to turn ND on.
    let takesRepeatedTap: Bool

    var body: some View {
        Picker(
            "Reciprocity model",
            selection: Binding(
                get: { selection.activeOptionID },
                set: { onSelect($0) }
            )
        ) {
            ForEach(selection.options) { option in
                Text(option.selectorLabel).tag(option.id)
            }
        }
        .pickerStyle(.segmented)
        .overlay {
            if takesRepeatedTap {
                HStack(spacing: 0) {
                    ForEach(selection.options) { option in
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { onSelect(option.id) }
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .accessibilityIdentifier("reciprocity-model-segmented-selector")
    }
}

/// One-line active-model label for a single-model film. Keeps the
/// active model visible under the film row without any selection
/// affordance or wasted vertical space.
private struct ReciprocityModelCompactLabel: View {
    let summary: FilmModeActiveModelSummary

    var body: some View {
        HStack(spacing: 6) {
            Text("Model")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("\(summary.name) · \(summary.calculation)")
                .font(.caption)
                .foregroundStyle(.primary.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Reciprocity model")
        .accessibilityValue("\(summary.name), \(summary.calculation)")
        .accessibilityIdentifier("reciprocity-model-compact-label")
    }
}

/// Boundary for the running-timer preview rail. Hairline top edge
/// and a barely-perceptible fill mark the rail as a preview surface
/// without claiming the weight of a card or container.
private struct TimerPreviewRailBackground: View {
    var body: some View {
        Rectangle()
            .fill(Color(.tertiarySystemFill).opacity(0.45))
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color(.separator).opacity(0.65))
                    .frame(height: hairlineThickness)
            }
            .frame(height: ExposureWorkspaceLayoutMetrics.timerStripHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .accessibilityIdentifier("main-screen-timer-rail-background")
    }

    /// Pixel-accurate 1-physical-pixel divider that scales with the
    /// device's screen scale (e.g. 1/3 pt on @3x displays).
    private var hairlineThickness: CGFloat {
        1.0 / max(UIScreen.main.scale, 1)
    }
}

struct DurationDisplayBlock: View {
    let primaryText: String
    let secondaryText: String?
    let primaryColor: Color
    let primaryFont: Font
    let secondaryFont: Font

    var body: some View {
        VStack(spacing: 2) {
            Text(primaryText)
                .font(primaryFont)
                .foregroundStyle(primaryColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            if let secondaryText, !secondaryText.isEmpty {
                Text(secondaryText)
                    .font(secondaryFont)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

extension View {
    /// The exposure results' card. Internal because `ResultSectionView`
    /// lives in another file.
    func sectionCardStyle(style: ExposureWorkspaceMainLayoutStyle = .regular) -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(style.resultCardPadding)
            .background(Color(.systemBackground))
            .clipShape(RoundedRectangle(cornerRadius: style.sectionCornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: style.sectionCornerRadius, style: .continuous)
                    .stroke(Color(.separator), lineWidth: 1)
            )
    }
}

/// `Identifiable` wrapper so the screen can drive the Edit sheet
/// via `.sheet(item:)` (`FilmIdentity` itself is not
/// `Identifiable` because the domain model already uses `id` as a
/// regular field). The wrapper's id mirrors the film id so
/// SwiftUI dismisses correctly when the screen reassigns the
/// state.
private struct EditingCustomFilmIdentity: Identifiable {
    let film: FilmIdentity
    var id: String { film.id }
}

/// PTIMER-180: identifiable context for the Create-Formula-from-table
/// sheet — the seeded create-mode form plus the source table's anchors
/// for the editor's reference / error display.
private struct CustomFormulaSeedContext: Identifiable {
    let sourceFilmID: String
    let seedFormState: CustomFilmEditorFormState
    let linkedTableAnchors: [TableAnchor]
    var id: String { sourceFilmID }
}

/// The table-interpolation anchors of a custom table film's profile,
/// or `[]` when it carries no table rule. Used to feed the linked
/// reference / error display in the Create-Formula editor.
private func customTableAnchors(of film: FilmIdentity) -> [TableAnchor] {
    for rule in film.profiles.first?.rules ?? [] {
        if case let .tableInterpolation(table) = rule {
            return table.anchors
        }
    }
    return []
}

private extension String {
    var containsKoreanCharacters: Bool {
        unicodeScalars.contains { scalar in
            (0xAC00...0xD7A3).contains(scalar.value)
        }
    }
}

private func assertNoKoreanUIStrings(_ strings: [String]) {
#if DEBUG
    assert(strings.allSatisfy { !$0.containsKoreanCharacters })
#endif
}

/// The horizontal extents on each side of a vertical fold, in the
/// content area's coordinates, for elements that must not span it
/// (SHELL-061).
private struct FoldSides {
    let leading: ClosedRange<CGFloat>
    let trailing: ClosedRange<CGFloat>

    var larger: ClosedRange<CGFloat> {
        leading.upperBound - leading.lowerBound >= trailing.upperBound - trailing.lowerBound ? leading : trailing
    }

    /// Nil for a horizontal fold or one outside the content area.
    init?(fold: CGRect, width: CGFloat) {
        guard fold.height >= fold.width, fold.minX > 0, fold.maxX < width else { return nil }
        leading = 0...fold.minX
        trailing = fold.maxX...width
    }
}

private extension View {
    /// Full width, or only `range` of it when given.
    func within(_ range: ClosedRange<CGFloat>?) -> some View {
        frame(width: range.map { $0.upperBound - $0.lowerBound })
            .padding(.leading, range?.lowerBound ?? 0)
            .frame(maxWidth: .infinity, alignment: range == nil ? .center : .leading)
    }
}

private extension ExposureCalculatorScreen {
    /// The compact timers in the system side area, placed beside the
    /// safe area at the rail's run (WORKSPACE-033/034).
    func sideRailView(
        _ rail: CompactTimerRailPlacement,
        snapshot: BottomSheetWorkspaceSnapshot,
        contentFrame: CGRect
    ) -> some View {
        placeInSideRail(
            CompactTimerCardRailView(
                snapshot: snapshot,
                availableHeight: rail.height,
                cardWidth: rail.cardWidth,
                onItemTap: { id in
                    Self.handleCompactCardTap(id: id, in: snapshot, store: bottomSheetStateStore)
                },
                onOverflowTap: {
                    Self.handleOverflowTap(in: snapshot, store: bottomSheetStateStore)
                },
                soundingAlarmTimerID: alarmPlayer.soundingTimerID,
                onStopAlarm: { alarmPlayer.stop() }
            ),
            rail,
            contentFrame: contentFrame
        )
    }

    func openHistory() { bottomSheetStateStore.expandFocusingCompletedSection() }

    func placeInSideRail(
        _ content: some View,
        _ rail: CompactTimerRailPlacement,
        contentFrame: CGRect
    ) -> some View {
        content
            .frame(width: rail.width)
            .padding(.top, rail.top - contentFrame.minY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: rail.side == .trailing ? .topTrailing : .topLeading)
            // Into the side area beside the safe area.
            .offset(x: rail.side == .trailing ? rail.width : -rail.width)
            .allowsHitTesting(!isFilmSelectorPresented)
    }
}
