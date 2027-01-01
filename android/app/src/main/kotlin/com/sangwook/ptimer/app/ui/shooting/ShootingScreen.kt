// Copyright © 2026 Sangwook Han
// SPDX-License-Identifier: Apache-2.0

package com.sangwook.ptimer.app.ui.shooting

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.ScaffoldDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.minimumInteractiveComponentSize
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.Saver
import androidx.compose.runtime.saveable.mapSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import kotlinx.coroutines.delay
import kotlin.time.TimeSource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sangwook.ptimer.R
import com.sangwook.ptimer.app.ui.CappedFontScale
import com.sangwook.ptimer.app.ui.ScaledLabelFontScale
import com.sangwook.ptimer.app.ui.mainLabelSizeSp
import com.sangwook.ptimer.app.ui.localizedCoreText
import com.sangwook.ptimer.app.ui.localizedFilmName
import com.sangwook.ptimer.app.vm.CalculatorUiState
import com.sangwook.ptimer.app.vm.CameraManagementOrigin
import com.sangwook.ptimer.app.vm.CameraPagerNavigation
import com.sangwook.ptimer.app.vm.CameraPagerReturnTarget
import com.sangwook.ptimer.app.vm.CustomFilmEditingPresenter
import com.sangwook.ptimer.app.vm.CustomFilmDraft
import com.sangwook.ptimer.app.vm.FilterWheelAdjustmentDirection
import com.sangwook.ptimer.app.vm.FilterWheelAdjustmentOutcome
import com.sangwook.ptimer.app.vm.FilterWheelUiState
import com.sangwook.ptimer.core.customfilm.CustomFilmCheckpointRow
import com.sangwook.ptimer.core.customfilm.CustomFilmReferencePointRow
import com.sangwook.ptimer.core.customfilm.CustomFormulaFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFilmInput
import com.sangwook.ptimer.core.customfilm.CustomTableFittedFormula
import com.sangwook.ptimer.core.exposure.FilterSource
import com.sangwook.ptimer.core.exposure.NDNotationMode
import com.sangwook.ptimer.core.reciprocity.FilmPolarity
import com.sangwook.ptimer.core.reciprocity.FilmColor
import com.sangwook.ptimer.core.reciprocity.CustomProfileSourceType
import com.sangwook.ptimer.core.reciprocity.ReciprocityGraph
import com.sangwook.ptimer.core.slots.CameraSlotId
import com.sangwook.ptimer.core.target.TargetShutterDisplayState
import com.sangwook.ptimer.ui.component.RowRailWidth
import com.sangwook.ptimer.ui.component.SnapWheel
import com.sangwook.ptimer.ui.component.scaledValue


/**
 * Tier-2 shooting screen: film selection + alternate model, the shared
 * SnapWheel for base shutter and ND, the adjusted/corrected result with its
 * confidence label, and Start. Resembles iOS, adapted to Material.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ShootingScreen(
    state: CalculatorUiState,
    onShutterIndex: (Int) -> Unit,
    onBaseInteractionBegin: () -> Unit = {},
    onBaseSettled: (Int) -> Unit = {},
    onRequiredNDComplete: (Int) -> Unit = {},
    onInvalidateRequiredND: () -> Unit = {},
    onShowRequiredND: (Boolean) -> Unit = {},
    /** The press on the Adjusted Shutter label (FILTER-ND-OFF-003). */
    ndOffLabel: NdOffLabelActions = NdOffLabelActions.None,
    /** Turns ND on before an operation the controller does not see: opening
     *  a surface or a menu, browsing Plus, dragging the page
     *  (FILTER-ND-OFF-004). */
    onPrepareForInput: () -> Unit = {},
    // Mixed Filter Stack (PTIMER-199 / PTIMER-221): per-wheel activity and
    // selection, the Plus addition for a chosen source, the assistive row
    // scan, and the overscroll removal — all keyed by wheel identity.
    onNdWheelActive: (Int, Boolean) -> Unit,
    onNdWheelValue: (Int, Int) -> Unit,
    onAddFilterWheel: (FilterSource) -> Unit,
    onAdjustFilterWheel: (Int, FilterWheelAdjustmentDirection) -> FilterWheelAdjustmentOutcome,
    onRemoveNdWheelOverscroll: (Int) -> Unit,
    /** Opens Shooting Filters — from the Select Filters button, the Plus
     *  Shooting filters action, or the mounted summary (FILTER-FLOW-002). */
    onOpenShootingFilters: () -> Unit,
    onSelectNotation: (NDNotationMode) -> Unit,
    onSelectFilm: (String?) -> Unit,
    onSelectProfile: (String) -> Unit,
    onSelectSlot: (CameraSlotId) -> Unit,
    /** Renames the active camera; the name is trimmed and a blank one is rejected upstream. */
    onRenameSlot: (String) -> Unit,
    onSetTarget: (Double?) -> Unit,
    onStartTarget: () -> Unit,
    onStartAdjusted: () -> Unit,
    onStartCorrected: () -> Unit,
    onOpenDetails: () -> Unit,
    onResetSettings: () -> Unit,
    onCreateCustomFilm: (CustomFormulaFilmInput, editFilmId: String?) -> Boolean,
    onCreateCustomTableFilm: (CustomTableFilmInput, editFilmId: String?) -> Boolean,
    onEditCustomFilm: (String) -> CustomFilmDraft?,
    onDeleteCustomFilm: (String) -> Unit,
    onPreviewCustomFilm: (CustomFormulaFilmInput) -> ReciprocityGraph?,
    onPreviewCustomTableFilm: (CustomTableFilmInput) -> ReciprocityGraph?,
    onFormulaCheckpoints: (CustomFormulaFilmInput) -> List<CustomFilmCheckpointRow>,
    onTableCheckpoints: (CustomTableFilmInput) -> List<CustomFilmCheckpointRow>,
    onCalculationBasis: (CustomFormulaFilmInput) -> String,
    onPreviewTableFit: (CustomTableFilmInput) -> CustomTableFittedFormula.Outcome?,
    onCreateFormulaFromTable: (CustomTableFilmInput, editFilmId: String?) -> Boolean,
    onReferencePoints: (CustomFormulaFilmInput, List<Pair<Double, Double>>) -> List<CustomFilmReferencePointRow>,
    onOpenAbout: () -> Unit,
    onOpenFilterManagement: () -> Unit,
    showExactAlarmSettingsAction: Boolean,
    onOpenExactAlarmSettings: () -> Unit,
    // False while the bottom timer strip is showing: the strip already sits
    // over the navigation bar, so reserving its inset here left a dead band
    // between the page dots and the strip and cost the result card that height.
    reserveNavigationBarInset: Boolean = true,
    /** Camera management and utility-page actions (CAMERA-PAGER-002/007). */
    cameraActions: CameraManagementActions = CameraManagementActions.None,
    onPageRoom: (ShootingPageRoom) -> Unit = {},
    /** The fold dividing the window, if any (SHELL-061/062). */
    fold: WindowFold? = null,
    /** Root-level modal return event for Details and management surfaces. */
    mainReturnBadgeToken: Int = 0,
    modifier: Modifier = Modifier,
) {
    // rememberSaveable (PTIMER-218): these gate which dialog/sheet is on
    // screen, so a configuration change or process recreation must reopen
    // whichever one was showing rather than silently dropping it.
    var showFilmPicker by rememberSaveable { mutableStateOf(false) }
    var showRename by rememberSaveable { mutableStateOf(false) }
    // Non-null when editing an existing custom film (prefilled dialog, save
    // in place). CustomFilmDraft isn't a Bundle-primitive type, so it needs
    // the explicit CustomFilmDraftSaver rather than the default Saver.
    var editDraft by rememberSaveable(stateSaver = CustomFilmDraftSaver) { mutableStateOf<CustomFilmDraft?>(null) }
    var showTarget by rememberSaveable { mutableStateOf(false) }
    var showEditor by rememberSaveable { mutableStateOf(false) }
    // Gates the destructive reset behind an explicit confirmation so a
    // single accidental tap (Reset sits next to the About icon) cannot
    // wipe the slot's shooting setup. PTIMER-208.
    var showResetConfirm by rememberSaveable { mutableStateOf(false) }

    var resumeBadgeToken by remember { mutableStateOf(0) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { resumeBadgeToken++ }

    val activeIndex = state.slots.indexOfFirst { it.isActive }.coerceAtLeast(0)
    val displayedCount = state.slots.size
    // The pager holds the displayed cameras plus one trailing utility page
    // (CAMERA-PAGER-007); with no displayed camera it holds nothing.
    val pagerState = rememberPagerState(initialPage = activeIndex) { CameraPagerNavigation.pageCount(displayedCount) }
    val isUtilityPageShowing = CameraPagerNavigation.isUtilityPage(pagerState.settledPage, displayedCount)
    // Where camera management was opened from (null: closed), and where the
    // pager returns to once it closes. Saved so a recreation reopens it.
    var managementOrigin by rememberSaveable { mutableStateOf<String?>(null) }
    var pendingReturn by remember { mutableStateOf<CameraPagerReturnTarget?>(null) }
    val isShootingSurfaceCovered = showFilmPicker || showRename || editDraft != null
        || showTarget || showEditor || showResetConfirm || managementOrigin != null || isUtilityPageShowing
    var wasShootingSurfaceCovered by remember { mutableStateOf(false) }
    var shootingSurfaceReturnToken by remember { mutableStateOf(0) }
    // A sideways drag of the page is an operation even when it settles back
    // (FILTER-ND-OFF-004).
    val currentOnPrepareForInput by rememberUpdatedState(onPrepareForInput)
    LaunchedEffect(pagerState) {
        pagerState.interactionSource.interactions.collect {
            if (it is DragInteraction.Start) currentOnPrepareForInput()
        }
    }
    DisposableEffect(Unit) { onDispose { onInvalidateRequiredND() } }
    LifecycleEventEffect(Lifecycle.Event.ON_STOP) { onInvalidateRequiredND() }
    LaunchedEffect(isShootingSurfaceCovered) {
        if (isShootingSurfaceCovered) { onPrepareForInput(); onInvalidateRequiredND() }
        if (FilmClassificationBadgeVisibility.isMainReturn(wasShootingSurfaceCovered, isShootingSurfaceCovered)) {
            shootingSurfaceReturnToken++
        }
        wasShootingSurfaceCovered = isShootingSurfaceCovered
    }
    fun openManagement(origin: CameraManagementOrigin) { managementOrigin = origin.name }
    // Add from the utility page or the empty state: the same action as Add in
    // camera management, so the resulting camera is announced the same way.
    val addCamera = rememberAddCameraAction(cameraActions)

    // Swiping settles on a page → that camera becomes the active slot
    // (capture-on-switch); settling on the utility page changes no camera,
    // calculator, or timer (CAMERA-PAGER-007). A restored session is covered
    // by rememberPagerState(initialPage).
    LaunchedEffect(pagerState.settledPage) {
        val idx = pagerState.settledPage
        if (idx in state.slots.indices) onSelectSlot(state.slots[idx].id)
    }

    // A change of the active camera or of the displayed list that did not
    // come from a swipe (add, hide, delete, show, reorder in camera
    // management) re-seats the pager on the active camera; a swipe has
    // already settled there, so nothing moves. Adding settles on the new
    // camera. Under management the move is immediate.
    val displayedIds = state.slots.map { it.id }
    LaunchedEffect(displayedIds, state.slots.getOrNull(activeIndex)?.id) {
        if (displayedIds.isEmpty()) return@LaunchedEffect
        if (pagerState.settledPage == activeIndex && !pagerState.isScrollInProgress) return@LaunchedEffect
        if (managementOrigin != null) pagerState.scrollToPage(activeIndex) else pagerState.animateScrollToPage(activeIndex)
    }

    // Closing camera management returns by entry route (CAMERA-PAGER-007).
    LaunchedEffect(pendingReturn) {
        when (pendingReturn) {
            CameraPagerReturnTarget.UtilityPage -> pagerState.scrollToPage(CameraPagerNavigation.utilityPageIndex(displayedCount))
            CameraPagerReturnTarget.ActiveCamera -> pagerState.scrollToPage(activeIndex)
            CameraPagerReturnTarget.EmptyState, null -> Unit
        }
        pendingReturn = null
    }

    // The shooting surface is laid out at 1x whatever the system font
    // setting says: a larger setting must not add rows, push parts apart
    // or grow the card, wheels or Total (owner direction on #67). The
    // dialogs opened from here derive their own density and keep their
    // own caps.
    CappedFontScale(maxFontScale = 1f) {
    Scaffold(
        // The parent already insets the status bar, and while the strip covers
        // the navigation bar nothing is left to reserve. That is expressed by
        // consuming the navigation bar, not by passing other insets: Scaffold
        // rebuilds its insets when they change and would then reserve the
        // already consumed status bar again.
        modifier = if (reserveNavigationBarInset) {
            modifier
        } else {
            modifier.consumeWindowInsets(WindowInsets.navigationBars)
        },
        contentWindowInsets = ScaffoldDefaults.contentWindowInsets,
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (displayedCount == 0) {
                // No camera is displayed: no calculator and no pager. Settings
                // stays reachable, and so do the existing timers below.
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                    horizontalArrangement = Arrangement.End,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (showExactAlarmSettingsAction) {
                        IconButton(onClick = onOpenExactAlarmSettings) {
                            Icon(
                                Icons.Outlined.Warning,
                                contentDescription = stringResource(R.string.alarm_warning_title),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                    SettingsMenuButton(
                        canManageCameras = cameraActions.isEditable,
                        showRequiredND = state.showRequiredND,
                        onShowRequiredND = onShowRequiredND,
                        onOpening = { onPrepareForInput(); onInvalidateRequiredND() },
                        onManageCameras = { openManagement(CameraManagementOrigin.Settings) },
                        onOpenFilterManagement = onOpenFilterManagement,
                        onOpenAbout = onOpenAbout,
                    )
                }
                EmptyCameraPager(
                    isEditable = cameraActions.isEditable,
                    onManageCameras = { openManagement(CameraManagementOrigin.EmptyState) },
                    onAddCamera = addCamera,
                    modifier = Modifier.weight(1f),
                )
            } else HorizontalPager(
                state = pagerState,
                modifier = Modifier.fillMaxWidth().weight(1f),
                // The default page connection lets CHILD scrolls steer the
                // pager (re-settling it while unsettled, consuming leftover
                // child flings). A wheel fling overlapping a page swipe can
                // thereby drag the pager back to the origin page (observed
                // on device: the pager returned mid-session with no slot
                // switch involved). Pages hold no scrollables that should
                // ever steer the pager, so child nested scroll is ignored
                // entirely — page swipes are the pager's own drags and are
                // unaffected.
                pageNestedScrollConnection = remember { object : NestedScrollConnection {} },
            ) { page ->
                if (page >= state.slots.size) {
                    CameraManagementUtilityPage(
                        isEditable = cameraActions.isEditable,
                        onManageCameras = { openManagement(CameraManagementOrigin.UtilityPage) },
                        onAddCamera = addCamera,
                    )
                    return@HorizontalPager
                }
                // Each page renders its OWN slot's state so a swipe reveals the
                // destination camera immediately (no clone-until-settle). Editing
                // controls still target the active slot, which the settle handler
                // keeps aligned with the on-screen page (capture-on-switch).
                // No vertical scroll: the whole calculator must fit at a glance.
                val pageState = state.slotStates.getOrNull(page) ?: state
                // The shared wheel callbacks write to the ACTIVE slot. The pager
                // keeps adjacent pages composed, and SnapWheel auto-emits its
                // centered value on (re)layout — so during a swipe an incoming
                // page's wheel would write its value into the still-active
                // outgoing slot, resetting it. Gate the writes so only the page
                // that IS the active slot edits it; off-active pages are
                // display-only.
                val writesActiveSlot = page == activeIndex
                val selectedFilm = pageState.filmOptions.firstOrNull { it.id == pageState.selectedFilmId }
                var badgeVisibility by remember(page) { mutableStateOf(FilmClassificationBadgeVisibility()) }
                LaunchedEffect(
                    pageState.selectedFilmId,
                    writesActiveSlot,
                    resumeBadgeToken,
                    mainReturnBadgeToken,
                    shootingSurfaceReturnToken,
                ) {
                    badgeVisibility = badgeVisibility.reveal(
                        isActiveFilm = writesActiveSlot && pageState.selectedFilmId != null && selectedFilm != null,
                    )
                    val generation = badgeVisibility.generation
                    if (badgeVisibility.isVisible) {
                        val revealedAt = TimeSource.Monotonic.markNow()
                        delay(FilmClassificationBadgeVisibility.DISPLAY_DURATION_MILLIS)
                        if (badgeVisibility.shouldBeginFade(revealedAt.elapsedNow().inWholeMilliseconds)) {
                            badgeVisibility = badgeVisibility.hide(ifGeneration = generation)
                        }
                    }
                }
                val badgeAlpha by animateFloatAsState(
                    targetValue = if (badgeVisibility.isVisible) 1f else 0f,
                    animationSpec = tween(durationMillis = 300),
                    label = "film-classification-badges",
                )
                // While Base Shutter moves the label does not respond, so the
                // value it settles on is kept (FILTER-ND-OFF-002).
                var isBaseShutterMoving by remember(page) { mutableStateOf(false) }
                val ndOffLabelForPage = NdOffLabelActions(
                    press = {
                        if (!isBaseShutterMoving) ndOffLabel.press()
                    },
                    release = ndOffLabel.release,
                    cancel = ndOffLabel.cancel,
                    toggle = { if (!isBaseShutterMoving) ndOffLabel.toggle() },
                )
                val onShutterForPage: (Int) -> Unit = if (writesActiveSlot) onShutterIndex else { _ -> }
                // The page places its header, inputs and results in the
                // arrangement that fits the room above the compact timers
                // (SHELL-057/059). It scrolls only when no arrangement fits,
                // as before; otherwise nothing moves.
                BoxWithConstraints(Modifier.fillMaxSize()) {
                val pageHeight = maxHeight
                val pageWidth = maxWidth
                val phonePresentation = usesPhoneShootingPresentation(
                    pageWidth, pageHeight, LocalConfiguration.current.smallestScreenWidthDp, fold != null,
                )
                var phoneExtra by remember(page, pageHeight, phonePresentation, pageState.hasFilm) { mutableStateOf(0) }
                Column(Modifier.fillMaxSize().testTag("shooting-page-scroll-$page").verticalScroll(rememberScrollState())) {
                PhoneShootingPresentation(phonePresentation, extra = phoneExtra.dp) {
                ShootingPageArrangement(
                    availableHeight = pageHeight,
                    fold = fold,
                    // Only the page being edited decides where the compact
                    // timers go; neighbouring pages are display-only.
                    onRoom = { room ->
                        if (writesActiveSlot) onPageRoom(room)
                        if (phonePresentation) {
                            // Three wheel rows and the visible result rows grow within the measured room.
                            val resultRows = if (pageState.hasFilm) 3 else 1
                            val factor = 3f + resultRows / 2f
                            val applied = 3f * phoneExtra + resultRows * maxOf(0, phoneExtra) / 2f
                            val baseHeight = room.needed.singleColumn.value - applied
                            // Removing the model's old spacer should not enlarge
                            // the wheel or results merely to consume that space.
                            val removedModelSpacing = if (pageState.modelOptions.isNotEmpty()) 8f else 0f
                            val spare = room.height.value - baseHeight - removedModelSpacing - 4f
                            val next = if (spare < 0f) kotlin.math.floor(spare / 3f).toInt() else (spare / factor).toInt()
                            val boundedNext = next.coerceIn(-6, 18)
                            if (boundedNext != phoneExtra) phoneExtra = boundedNext
                        }
                    },
                    // The header carries the camera and film context, which
                    // stays together above a tabletop fold (SHELL-062).
                    header = { Column {
                    // Header: camera name (tap to rename) + Reset.
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 4.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            // weight(fill = false) keeps a long renamed camera
                            // name from squeezing the action icons (PTIMER-219).
                            modifier = Modifier.clickable { showRename = true }.weight(1f, fill = false),
                        ) {
                            Text(
                                pageState.activeSlotName,
                                style = MaterialTheme.typography.headlineSmall,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Icon(
                                Icons.Filled.Edit,
                                contentDescription = stringResource(R.string.rename_camera_title),
                                modifier = Modifier.size(20.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            // Show Reset only on the active page and only when
                            // something is resettable (matches iOS). The reset
                            // callbacks target the active slot, so gating on the
                            // active page also avoids resetting from a peeked page.
                            if (writesActiveSlot && pageState.canReset) {
                                // A visible button surface beside the Settings
                                // menu, with an ordinary gap (RESET-005).
                                OutlinedButton(
                                    onClick = { showResetConfirm = true },
                                    contentPadding = PaddingValues(horizontal = 12.dp),
                                    modifier = Modifier.testTag("shooting-reset"),
                                ) { Text(stringResource(R.string.action_reset)) }
                            }
                            // Exact alarms are off (PTIMER-219): keep a
                            // persistent status icon next to the existing
                            // info icon instead of a separate row or banner
                            // that only shows post-dismissal.
                            if (showExactAlarmSettingsAction) {
                                IconButton(onClick = onOpenExactAlarmSettings) {
                                    Icon(
                                        Icons.Outlined.Warning,
                                        contentDescription = stringResource(R.string.alarm_warning_title),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                            SettingsMenuButton(
                                canManageCameras = cameraActions.isEditable,
                        showRequiredND = state.showRequiredND,
                        onShowRequiredND = onShowRequiredND,
                        onOpening = { onPrepareForInput(); onInvalidateRequiredND() },
                                onManageCameras = { openManagement(CameraManagementOrigin.Settings) },
                                onOpenFilterManagement = onOpenFilterManagement,
                                onOpenAbout = onOpenAbout,
                            )
                        }
                    }

                    val modelPicker: @Composable () -> Unit = {
                    if (pageState.modelOptions.isNotEmpty()) {
                        if (!LocalPhoneShooting.current) Spacer(Modifier.height(8.dp))
                        // Equal width per option (PTIMER-219): without weight(),
                        // the first chip's wrap-content width claims whatever it
                        // needs and squeezes a longer-labeled sibling into a
                        // narrow, character-wrapped column at large font scale.
                        // Both labels are fitted to one line inside the chip's
                        // own height, so the two chips are the same size and
                        // neither grows to hold a wrapped label.
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            pageState.modelOptions.forEach { option ->
                                FilterChip(
                                    selected = option.id == pageState.selectedProfileId,
                                    onClick = { onSelectProfile(option.id) },
                                    label = { ModelChipLabel(option.label) },
                                    modifier = Modifier.weight(1f),
                                )
                            }
                        }
                    }
                    }

                    // Film selector. No standalone "Film" label: the "No
                    // film" placeholder value already names it for a
                    // first-time user, and once a film is picked the row's
                    // position + chevron carry the same context (PTIMER-219).
                    Card(
                        modifier = Modifier
                            .fillMaxWidth()
                            .testTag("film-selection-row-$page")
                            .clickable { showFilmPicker = true },
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(CardRowPadding),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                localizedFilmName(pageState.selectedFilmName),
                                style = if (LocalPhoneShooting.current) {
                                    MaterialTheme.typography.titleMedium.copy(fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
                                } else MaterialTheme.typography.titleMedium,
                                modifier = Modifier.weight(1f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Box(
                                modifier = Modifier
                                    .widthIn(min = 132.dp)
                                    .heightIn(min = 24.dp),
                                contentAlignment = Alignment.CenterEnd,
                            ) {
                                if (selectedFilm != null) {
                                    Row(
                                        modifier = Modifier
                                            .alpha(badgeAlpha)
                                            .then(
                                                if (badgeVisibility.isVisible) Modifier
                                                else Modifier.clearAndSetSemantics {},
                                            ),
                                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                                    ) {
                                        FilmClassificationBadge(
                                            stringResource(if (selectedFilm.color == FilmColor.color) R.string.film_color else R.string.film_black_and_white),
                                            testTag = "film-classification-color-$page",
                                        )
                                        FilmClassificationBadge(
                                            stringResource(if (selectedFilm.polarity == FilmPolarity.positive) R.string.film_positive else R.string.film_negative),
                                            testTag = "film-classification-polarity-$page",
                                        )
                                    }
                                }
                            }
                            Spacer(Modifier.width(8.dp))
                            Icon(
                                Icons.Filled.KeyboardArrowDown,
                                contentDescription = stringResource(R.string.shooting_choose_film_cd),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        if (LocalPhoneShooting.current) modelPicker()
                    }

                    if (!LocalPhoneShooting.current) modelPicker()
                    } },
                    inputs = { Column {
                    Spacer(Modifier.height(if (LocalPhoneShooting.current) 1.dp else 8.dp))

                    // Target Shutter row (value + stop-diff + ▶), tap to edit.
                    TargetShutterRow(
                        display = pageState.targetDisplay,
                        onEdit = { showTarget = true },
                        onStartTarget = onStartTarget,
                    )

                    Spacer(Modifier.height(if (LocalPhoneShooting.current) 1.dp else 8.dp))

                    // Base shutter + ND wheels (compact: 3 visible rows).
                    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)) {
                        // The stack owns the card's whole content column so
                        // its one-row status region spans the full content
                        // width (FILTER-STACK-008) instead of starting at
                        // the filter sub-column; the wheels come back
                        // through the slot to sit beside Base Shutter.
                        //
                        // The split is resolved out here because its numeric
                        // scale reaches the status region's Total as well.
                        val baseShutterCaption = stringResource(R.string.shooting_base_shutter)
                        BoxWithConstraints(modifier = Modifier.fillMaxWidth()) {
                            // Whole pixels, as the padding below is laid out.
                            val sides = with(LocalDensity.current) { (NdCardHorizontalPadding.roundToPx() * 2).toDp() }
                            val split = ndCardColumnSplit(
                                available = maxWidth - sides - NdColumnGutter,
                                baseShutterCaption = baseShutterCaption,
                                shutterLabels = pageState.shutterLabels,
                                wheels = pageState.filterWheels,
                                wheelCount = pageState.occupiedFilterSpaces,
                                plusVisible = pageState.plus.isVisible,
                            )
                            FilterStackGroup(
                                onRequiredNDComplete = onRequiredNDComplete,
                                onInvalidateRequiredND = onInvalidateRequiredND,
                                onPrepareForInput = {
                                    if (writesActiveSlot) onPrepareForInput()
                                },
                                state = pageState,
                                onWheelActive = if (writesActiveSlot) onNdWheelActive else { _, _ -> },
                                onWheelValue = if (writesActiveSlot) onNdWheelValue else { _, _ -> },
                                onAddFilterWheel = if (writesActiveSlot) onAddFilterWheel else { _ -> },
                                onAdjustFilterWheel = if (writesActiveSlot) {
                                    onAdjustFilterWheel
                                } else {
                                    { _, _ -> FilterWheelAdjustmentOutcome.Boundary }
                                },
                                onOverscrollRemove = if (writesActiveSlot) onRemoveNdWheelOverscroll else { _ -> },
                                onOpenShootingFilters = if (writesActiveSlot) onOpenShootingFilters else fun() {},
                                // Narrower sides than the other cards so the
                                // one-row header gives each notation option
                                // a full 48dp at 360dp (owner decision on #67).
                                modifier = Modifier.padding(
                                    horizontal = NdCardHorizontalPadding,
                                    vertical = CardRowPadding,
                                ),
                                valueScale = split.valueScale,
                            ) { wheels ->
                                // Two bands: the one header row, then the
                                // pickers. Whatever height the header takes
                                // is the height BOTH columns reserve, so the
                                // pickers start on one line without anyone
                                // measuring anyone (FILTER-STACK-007).
                                Column(modifier = Modifier.fillMaxWidth()) {
                                    NdFilterHeaderRow(
                                        baseShutterCaption = baseShutterCaption,
                                        mode = pageState.ndNotationMode,
                                        enabled = writesActiveSlot,
                                        onSelectNotation = onSelectNotation,
                                        onOpenShootingFilters = onOpenShootingFilters,
                                    )
                                    Row(modifier = Modifier.fillMaxWidth()) {
                                        Column(
                                            modifier = Modifier.width(split.shutterWidth),
                                            horizontalAlignment = Alignment.CenterHorizontally,
                                        ) {
                                            // Reserve the filter columns' persistent
                                            // type/mode label height (FILTER-STACK-007) so
                                            // both pickers' viewports, selection bands, and
                                            // touch centers share one vertical axis.
                                            Spacer(Modifier.height(FilterWheelLabelRowHeight))
                                            SnapWheel(
                                                pageState.shutterLabels,
                                                pageState.shutterIndex,
                                                onShutterForPage,
                                                onActiveChange = { isBaseShutterMoving = it },
                                                onTouchBegan = { if (writesActiveSlot) onBaseInteractionBegin() },
                                                onSettledSelection = { if (writesActiveSlot) onBaseSettled(it) },
                                                onAccessibilityAdjust = { forward ->
                                                    val next = pageState.shutterIndex + if (forward) 1 else -1
                                                    if (writesActiveSlot && next in pageState.shutterLabels.indices) {
                                                        onBaseInteractionBegin()
                                                        onShutterForPage(next)
                                                        onBaseSettled(next)
                                                        true
                                                    } else false
                                                },
                                                visibleCount = 3,
                                                // The filter wheels' own minimum, not a
                                                // second literal that has to agree with it
                                                // (FILTER-STACK-007).
                                                itemHeight = mainWheelItemHeight,
                                                highlightSelection = LocalPhoneShooting.current,
                                                accessibilityLabel = baseShutterCaption,
                                                // FILTER-STACK-007: the
                                                // whole row steps down
                                                // together as wheels are
                                                // added, Base Shutter
                                                // included. It used to
                                                // keep its own larger
                                                // size while the filter
                                                // wheels went dense,
                                                // which is the one thing
                                                // "the same numeric
                                                // size" rules out.
                                                dense = isDenseFilterWheelRow(
                                                    pageState.occupiedFilterSpaces,
                                                ),
                                                valueScale = split.valueScale,
                                            )
                                        }
                                        Spacer(Modifier.width(NdColumnGutter))
                                        Box(modifier = Modifier.width(split.ndWidth)) {
                                            wheels()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    } },
                    results = {
                    ResultCard(
                        state = pageState,
                        onStartAdjusted = onStartAdjusted,
                        onStartCorrected = onStartCorrected,
                        onOpenDetails = onOpenDetails,
                        ndOffLabel = ndOffLabelForPage,
                    )
                    },
                )
                }
                }
                }
            }

            // Page dots at the bottom; swipe to change camera. The dots include
            // the utility page; the "N of M" text counts cameras only and is
            // absent on the utility page (CAMERA-PAGER-007).
            val indicator = CameraPagerNavigation.indicator(
                displayedCameraCount = displayedCount,
                activeCameraIndex = activeIndex,
                isUtilityPageShowing = isUtilityPageShowing,
            )
            if (indicator != null) {
                // Beside a fold the dots stay with the camera context.
                Box(Modifier.fillMaxWidth().besideFold(fold, FoldSide.Leading)) {
                    PagerDots(
                        count = indicator.dotCount,
                        current = pagerState.currentPage.coerceIn(0, indicator.dotCount - 1),
                        position = indicator.position,
                    )
                }
            }
            // The strip sits right below; the gap is only otherwise.
            if (reserveNavigationBarInset) Spacer(Modifier.height(8.dp))
        }
    }
    }

    if (showFilmPicker) {
        FilmPickerSheet(
            filmOptions = state.filmOptions,
            selectedFilmId = state.selectedFilmId,
            onSelect = { id -> onSelectFilm(id); showFilmPicker = false },
            onCreateNew = { showFilmPicker = false; editDraft = null; showEditor = true },
            onEditFilm = { id ->
                onEditCustomFilm(id)?.let { draft ->
                    showFilmPicker = false
                    editDraft = draft
                    showEditor = true
                }
            },
            onDeleteFilm = { id -> onDeleteCustomFilm(id) },
            onDismiss = { showFilmPicker = false },
        )
    }

    if (showEditor) {
        androidx.compose.runtime.key(editDraft?.filmId) {
            CustomFilmEditorDialog(
                initial = editDraft,
                onCreateFormula = { input, editId ->
                    onCreateCustomFilm(input, editId).also { if (it) { showEditor = false; editDraft = null } }
                },
                onCreateTable = { input, editId ->
                    onCreateCustomTableFilm(input, editId).also { if (it) { showEditor = false; editDraft = null } }
                },
                onPreviewFormula = onPreviewCustomFilm,
                onPreviewTable = onPreviewCustomTableFilm,
                onFormulaCheckpoints = onFormulaCheckpoints,
                onTableCheckpoints = onTableCheckpoints,
                onCalculationBasis = onCalculationBasis,
                onPreviewTableFit = onPreviewTableFit,
                onCreateFormulaFromTable = { input, editId ->
                    val tableId = editId ?: "custom-film-${java.util.UUID.randomUUID()}"
                    val seeded = CustomFilmEditingPresenter.creatingFormulaDraft(
                        input, tableId, "draft-formula-${java.util.UUID.randomUUID()}",
                    )
                    if (seeded != null && onCreateFormulaFromTable(input, tableId)) {
                        editDraft = seeded
                        true
                    } else false
                },
                onReferencePoints = onReferencePoints,
                onDismiss = { showEditor = false; editDraft = null },
            )
        }
    }

    if (showRename) {
        RenameCameraDialog(
            initial = state.activeSlotName,
            onConfirm = { name -> onRenameSlot(name); showRename = false },
            onDismiss = { showRename = false },
        )
    }

    if (showTarget) {
        val current = (state.targetDisplay as? TargetShutterDisplayState.Available)?.state?.targetSeconds
        TargetShutterSheet(
            initialSeconds = current,
            onConfirm = { seconds -> onSetTarget(seconds); showTarget = false },
            onDismiss = { showTarget = false },
        )
    }

    managementOrigin?.let { originName ->
        val origin = CameraManagementOrigin.valueOf(originName)
        CameraManagementScreen(
            cameras = state.cameras,
            activeId = state.slots.firstOrNull { it.isActive }?.id,
            actions = cameraActions,
            onDismiss = {
                managementOrigin = null
                pendingReturn = CameraPagerNavigation.returnTarget(origin, displayedCount)
            },
        )
    }

    if (showResetConfirm) {
        // AlertDialog composes each slot inside its own dialog window, which
        // re-derives LocalDensity from the system Configuration rather than
        // inheriting ShootingApp's font-scale cap (PTIMER-219) — every slot
        // needs its own CappedFontScale wrap, not just the AlertDialog call site.
        AlertDialog(
            onDismissRequest = { showResetConfirm = false },
            title = { CappedFontScale { Text(stringResource(R.string.reset_shooting_title)) } },
            // One destructive choice, "Reset settings"; the camera's name
            // is never changed by a reset (RESET-010, RESET-012 retired).
            confirmButton = {
                CappedFontScale {
                    Column(horizontalAlignment = Alignment.End) {
                        TextButton(onClick = { onResetSettings(); showResetConfirm = false }) {
                            Text(stringResource(R.string.reset_settings), color = MaterialTheme.colorScheme.error)
                        }
                        TextButton(onClick = { showResetConfirm = false }) { Text(stringResource(R.string.action_cancel)) }
                    }
                }
            },
        )
    }
}

@Composable
private fun FilmClassificationBadge(label: String, testTag: String) {
    Surface(
        modifier = Modifier.testTag(testTag),
        shape = RoundedCornerShape(5.dp),
        color = MaterialTheme.colorScheme.secondaryContainer,
    ) {
        Text(
            label,
            modifier = Modifier.padding(horizontal = 5.dp, vertical = 3.dp),
            style = MaterialTheme.typography.labelSmall,
            maxLines = 1,
        )
    }
}


/** Shared content padding for the film/wheel/result cards (PTIMER-219): one
 *  consistent value instead of each card picking its own (was 16/8/12dp). */
private val CardRowPadding: Dp
    @Composable get() = if (LocalPhoneShooting.current) 4.dp else 8.dp

/** The ND card's left and right content padding. */
private val NdCardHorizontalPadding = 2.dp

/**
 * One typography and one left origin for the five Main labels (Target Shutter,
 * Base Shutter, Adjusted Shutter, Reciprocity, Corrected Exposure): the same
 * size (see [mainLabelSizeSp]) and the same inset from the card edge, so they
 * never differ from each other.
 */
internal val MainLabelInset: Dp
    @Composable get() = CardRowPadding

@Composable
internal fun mainLabelStyle(): androidx.compose.ui.text.TextStyle =
    MaterialTheme.typography.titleSmall.copy(
        fontSize = (mainLabelSizeSp(LocalConfiguration.current.fontScale) *
            if (LocalPhoneShooting.current) 16f / 14f else 1f).sp,
    )

/**
 * The global Settings menu beside Reset: camera management (the Settings
 * route, CAMERA-PAGER-002), Filter management for the shared Filter Set
 * inventory, and About.
 */
@Composable
private fun SettingsMenuButton(
    canManageCameras: Boolean,
    showRequiredND: Boolean,
    onShowRequiredND: (Boolean) -> Unit,
    onOpening: () -> Unit,
    onManageCameras: () -> Unit,
    onOpenFilterManagement: () -> Unit,
    onOpenAbout: () -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { onOpening(); expanded = true }, modifier = Modifier.testTag("shooting-settings-menu")) {
            Icon(
                Icons.Outlined.Settings,
                contentDescription = stringResource(R.string.shooting_settings_cd),
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            DropdownMenuItem(
                text = {
                    Column {
                        Text(stringResource(R.string.required_nd_setting))
                        Text(
                            stringResource(R.string.required_nd_setting_body),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                },
                trailingIcon = {
                    Icon(
                        Icons.Filled.Check,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp).alpha(if (showRequiredND) 1f else 0f),
                    )
                },
                onClick = { onShowRequiredND(!showRequiredND) },
                modifier = Modifier.heightIn(min = 72.dp).testTag("show-required-nd-setting").semantics {
                    role = Role.Checkbox
                    toggleableState = ToggleableState(showRequiredND)
                },
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.action_manage_cameras)) },
                onClick = {
                    expanded = false
                    onManageCameras()
                },
                enabled = canManageCameras,
                modifier = Modifier.testTag("shooting-settings-manage-cameras"),
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.filter_management_title)) },
                onClick = {
                    expanded = false
                    onOpenFilterManagement()
                },
                modifier = Modifier.testTag("shooting-settings-filter-management"),
            )
            DropdownMenuItem(
                text = { Text(stringResource(R.string.about_title)) },
                onClick = {
                    expanded = false
                    onOpenAbout()
                },
                modifier = Modifier.testTag("shooting-settings-about"),
            )
        }
    }
}

/** Least visible gap between `Base Shutter` and the header's trailing
 *  group; the caption's unused width adds to it. */
private val NdHeaderCaptionGroupGap = 12.dp

/** Gap between the Select Filters button and the notation control. */
private val NdHeaderButtonNotationGap = 8.dp

/**
 * Gutter between the Base Shutter column and the ND column. Without
 * one, a case where the shutter column gets exactly the width its
 * caption needs — a narrow screen at a raised font scale — runs the two
 * captions together: `Base ShutterND Filter`, observed at 360dp.
 */
private val NdColumnGutter = 8.dp

/** Height of the notation toggle's rounded track. */
private val NotationTrackHeight = 26.dp

/** Inset between the notation toggle's track and its segments. */
private val NotationTrackPadding = 2.dp

/** The notation modes the toggle offers, in display order. */
private val NotationOptionModes = listOf(
    NDNotationMode.STOPS,
    NDNotationMode.OPTICAL_DENSITY,
    NDNotationMode.FILTER_FACTOR,
)

/** Labels for [NotationOptionModes], in the same order. */
@Composable
private fun notationOptionLabels(): List<String> = listOf(
    stringResource(R.string.notation_stops),
    "OD",
    "ND",
)

/** Minimum accessible touch/semantics target size (PTIMER-218). */
private val MinTouchTargetSize = 48.dp

/**
 * Saves/restores [CustomFilmDraft] across configuration change and process
 * recreation (PTIMER-218). Not a Bundle-primitive type (it carries an enum
 * and Pair lists), so the default rememberSaveable Saver can't handle it —
 * every field is flattened into Bundle-safe values instead. A blank
 * [CustomFilmDraft.filmId] map key is used as the "no draft" sentinel so the
 * saved value type can stay non-null.
 */
private val CustomFilmDraftSaver: Saver<CustomFilmDraft?, Any> = mapSaver(
    save = { draft ->
        if (draft == null) {
            mapOf("filmId" to "")
        } else {
            mapOf(
                "filmId" to draft.filmId,
                "isTable" to draft.isTable,
                "label" to draft.label,
                "manufacturer" to draft.manufacturer,
                "iso" to draft.iso,
                "polarity" to draft.polarity.name,
                "color" to draft.color.name,
                "isSeededFormulaCreate" to draft.isSeededFormulaCreate,
                "tc0" to draft.tc0,
                "tm0" to draft.tm0,
                "exponent" to draft.exponent,
                "offset" to draft.offset,
                "noCorrection" to draft.noCorrection,
                "sourceThrough" to draft.sourceThrough,
                "anchorsMetered" to ArrayList(draft.anchors.map { it.first }),
                "anchorsCorrected" to ArrayList(draft.anchors.map { it.second }),
                "notes" to draft.notes,
                "sourceType" to draft.sourceType.name,
                "referenceUrl" to draft.referenceUrl,
                "referenceTableFilmId" to (draft.referenceTableFilmId ?: ""),
                "linkedAnchorsMetered" to ArrayList(draft.linkedTableAnchors.map { it.first }),
                "linkedAnchorsCorrected" to ArrayList(draft.linkedTableAnchors.map { it.second }),
            )
        }
    },
    restore = { map ->
        val filmId = map["filmId"] as? String
        if (filmId.isNullOrEmpty()) return@mapSaver null
        @Suppress("UNCHECKED_CAST")
        val anchorsMetered = map["anchorsMetered"] as? ArrayList<String> ?: arrayListOf()
        @Suppress("UNCHECKED_CAST")
        val anchorsCorrected = map["anchorsCorrected"] as? ArrayList<String> ?: arrayListOf()
        @Suppress("UNCHECKED_CAST")
        val linkedMetered = map["linkedAnchorsMetered"] as? ArrayList<Double> ?: arrayListOf()
        @Suppress("UNCHECKED_CAST")
        val linkedCorrected = map["linkedAnchorsCorrected"] as? ArrayList<Double> ?: arrayListOf()
        CustomFilmDraft(
            filmId = filmId,
            isTable = map["isTable"] as? Boolean ?: false,
            isSeededFormulaCreate = map["isSeededFormulaCreate"] as? Boolean ?: false,
            label = map["label"] as? String ?: "",
            manufacturer = map["manufacturer"] as? String ?: "",
            iso = map["iso"] as? String ?: "",
            polarity = (map["polarity"] as? String)?.let(FilmPolarity::valueOf) ?: FilmPolarity.negative,
            color = (map["color"] as? String)?.let(FilmColor::valueOf) ?: FilmColor.blackAndWhite,
            tc0 = map["tc0"] as? String ?: "",
            tm0 = map["tm0"] as? String ?: "",
            exponent = map["exponent"] as? String ?: "",
            offset = map["offset"] as? String ?: "",
            noCorrection = map["noCorrection"] as? String ?: "",
            sourceThrough = map["sourceThrough"] as? String ?: "",
            anchors = anchorsMetered.zip(anchorsCorrected),
            notes = map["notes"] as? String ?: "",
            sourceType = (map["sourceType"] as? String)?.let { CustomProfileSourceType.valueOf(it) }
                ?: CustomProfileSourceType.userDefined,
            referenceUrl = map["referenceUrl"] as? String ?: "",
            referenceTableFilmId = (map["referenceTableFilmId"] as? String)?.ifEmpty { null },
            linkedTableAnchors = linkedMetered.zip(linkedCorrected),
        )
    },
)

/**
 * How the mixed-stack card divides its content row between the Base
 * Shutter column and the ND column, and the scale both columns draw
 * their values at: 1 unless the row's longest values need less.
 */
private data class NdCardColumnSplit(
    val shutterWidth: Dp,
    val ndWidth: Dp,
    val valueScale: Float = 1f,
)

/** Floor of [NdCardColumnSplit.valueScale], in percent. */
private const val WheelValueMinPercent = 70

/**
 * The width one filter wheel wants: what
 * `FilterWheelLabelLegibilityTest` holds the narrowest supported column
 * to, so `GND FULL` and its source cue stay whole at every supported
 * text size (FILTER-STACK-007). It is a want, not a floor — the label
 * shrinks to fit below it — but the split spends the row's surplus on
 * reaching it before it spends anything on the base-shutter column.
 */
private val FilterWheelWantedWidth = 48.dp

/**
 * Divides the card row by what each side actually needs at the current
 * width, locale and font scale (SHELL-020, FILTER-A11Y-002).
 *
 * The split used to be a pair of fixed weights — a RATIO of whatever
 * width the device happened to have. The ND header's need is not a
 * ratio: the title scales with the font setting and the two controls
 * are held at 1x, so the header needs a width in dp that a 360dp phone
 * simply does not hand it at any ratio tuned on a 411dp one. Measuring
 * both sides makes the decision exact instead.
 *
 * The notation toggle and the management entry are no longer part of
 * this arithmetic: they sit on their own full-card-width row
 * ([NdFilterHeaderRow]), which is what lets every notation option own
 * a 48dp target (SHELL-030) without the ND column having to reserve
 * 150dp of chrome it then cannot give to the wheels. What the ND column
 * now has to hold is the wheels.
 *
 * Precedence, in order:
 *
 *  1. The base-shutter VALUE never clips. Its rows are
 *     `maxLines = 1, softWrap = false` with no overflow, so a column a
 *     pixel too narrow cuts a digit off in silence.
 *  2. The ND column keeps every wheel at
 *     [FilterWheelWantedWidth] — FILTER-STACK-007's persistent label,
 *     numeric value, source cue and type rail all live in that width.
 *  3. The base-shutter CAPTION gets its own line's width. It is a
 *     required persistent label, but it is the one thing here that can
 *     yield without being cut: it has no `maxLines`, so a narrower
 *     column wraps it instead of clipping it, which is why it sits
 *     below them in this ordering rather than above.
 *  4. Anything left over is split evenly.
 *
 * On a phone that even split can leave a wheel narrower than the longest
 * value it holds (`14 2/3`). Only then does Base Shutter hand over the
 * width its own longest value does not use, and only if that is still not
 * enough do all the wheels step down together (SHELL-027). Both come from
 * every row the wheels hold, not the centered one, so nothing moves while
 * a wheel turns (SHELL-026).
 */
@Composable
private fun ndCardColumnSplit(
    available: Dp,
    baseShutterCaption: String,
    shutterLabels: List<String>,
    wheels: List<FilterWheelUiState>,
    wheelCount: Int,
    plusVisible: Boolean,
): NdCardColumnSplit {
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val layoutDirection = LocalLayoutDirection.current
    val labelStyle = MaterialTheme.typography.labelLarge
    // The centered row of a non-dense SnapWheel: what the base-shutter
    // values are drawn with.
    val valueStyle = if (LocalPhoneShooting.current &&
        isDenseFilterWheelRow(wheelCount)) {
        MaterialTheme.typography.bodyMedium
    } else MaterialTheme.typography.titleMedium

    fun textWidth(text: String, style: TextStyle) = with(density) {
        measurer.measure(
            text,
            style,
            softWrap = false,
            maxLines = 1,
            density = density,
            layoutDirection = layoutDirection,
        ).size.width.toDp()
    }

    val valueNeed = remember(shutterLabels, valueStyle, density, layoutDirection) {
        shutterLabels.maxOfOrNull { textWidth(it, valueStyle) } ?: 0.dp
    }
    val captionNeed = textWidth(baseShutterCaption, labelStyle)

    val shutterNeed = maxOf(valueNeed, captionNeed)
    // What the wheel row is laid out from, mirrored from FilterStackGroup
    // so the column the card hands over is the column the wheels divide.
    val wheelsSpacing = FilterWheelRowSpacing * (wheelCount - 1) +
        (if (plusVisible) FilterPlusControlWidth + FilterWheelRowSpacing else 0.dp)
    val wheelsNeed = (if (LocalPhoneShooting.current) 61.dp else FilterWheelWantedWidth) * wheelCount + wheelsSpacing
    val ndNeed = wheelsNeed

    val shutterWidth = if (shutterNeed + ndNeed <= available) {
        shutterNeed + (available - shutterNeed - ndNeed) / 2
    } else {
        shutterNeed.coerceAtMost((available - ndNeed).coerceAtLeast(valueNeed))
    }.coerceIn(0.dp, available)

    val split = NdCardColumnSplit(shutterWidth, ndWidth = available - shutterWidth)
    if (!LocalPhoneShooting.current) return split

    val wheelLabels = wheels.flatMap { wheel -> wheel.rows.map { it.compactValueText } }.distinct()
    return remember(split, available, wheelLabels, shutterLabels, wheelCount, plusVisible, valueStyle, density, layoutDirection) {
        val longestValue = wheelLabels.maxByOrNull { textWidth(it, valueStyle) }.orEmpty()
        val longestShutter = shutterLabels.maxByOrNull { textWidth(it, valueStyle) }.orEmpty()
        val wheelWidth = filterWheelWidth(split.ndWidth, wheelCount, plusVisible)
        val fits = with(density) {
            wheelWidth.roundToPx() - RowRailWidth.roundToPx() >= textWidth(longestValue, valueStyle).roundToPx()
        }
        if (fits) return@remember split

        // A column is laid out in whole pixels, so each wheel asks for one more.
        val pixel = with(density) { 1.toDp() }
        fun shutterAt(scale: Float) = textWidth(longestShutter, valueStyle.scaledValue(scale))
        fun ndAt(scale: Float) =
            (textWidth(longestValue, valueStyle.scaledValue(scale)) + RowRailWidth + pixel) * wheelCount + wheelsSpacing

        val scale = (100 downTo WheelValueMinPercent).map { it / 100f }
            .firstOrNull { shutterAt(it) + ndAt(it) <= available }
            ?: (WheelValueMinPercent / 100f)
        val yielded = (available - ndAt(scale)).coerceAtLeast(shutterAt(scale)).coerceAtMost(shutterWidth)
        NdCardColumnSplit(yielded, ndWidth = available - yielded, valueScale = scale)
    }
}

/**
 * The wheel card's one header row (FILTER-FLOW-002): the passive Base
 * Shutter caption at the leading edge, a flexible gap of at least 12 dp,
 * then one trailing group at the trailing edge: the Select Filters
 * button, which opens the current camera's Shooting Filters, and the
 * Stops / OD / ND control last. Base Shutter keeps its full size; the
 * notation control gets three 48 dp targets when the row has room for
 * them and otherwise what is left, and whatever width the group leaves
 * unused widens the gap before it.
 */
@Composable
private fun NdFilterHeaderRow(
    baseShutterCaption: String,
    mode: NDNotationMode,
    enabled: Boolean,
    onSelectNotation: (NDNotationMode) -> Unit,
    onOpenShootingFilters: () -> Unit,
) {
    val captionStyle = mainLabelStyle()
    val measurer = rememberTextMeasurer()
    val captionNatural = remember(baseShutterCaption, captionStyle) {
        measurer.measure(baseShutterCaption, captionStyle, maxLines = 1, softWrap = false).size.width
    }
    val captionInsetDp = MainLabelInset - NdCardHorizontalPadding
    Layout(
        content = {
            Text(
                baseShutterCaption,
                style = captionStyle,
                maxLines = 1,
                softWrap = false,
                autoSize = TextAutoSize.StepBased(
                    minFontSize = captionStyle.fontSize * NdHeaderCaptionMinScale,
                    maxFontSize = captionStyle.fontSize,
                ),
            )
            ShootingFiltersHeaderButton(enabled = enabled, onClick = onOpenShootingFilters)
            NotationToggle(mode = mode, enabled = enabled, onSelect = onSelectNotation)
        },
        modifier = Modifier.fillMaxWidth().height(MinTouchTargetSize),
    ) { measurables, constraints ->
        val width = constraints.maxWidth
        val height = constraints.maxHeight
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val button = measurables[1].measure(loose)
        val captionInset = captionInsetDp.roundToPx()
        // The caption is placed inside this inset; reserve it before sharing
        // remaining width so the visible caption-to-button gap stays 12dp.
        val fixed = button.width + NdHeaderButtonNotationGap.roundToPx() +
            NdHeaderCaptionGroupGap.roundToPx() + captionInset
        val notationWidth = (width - fixed - captionNatural)
            .coerceAtMost(MinTouchTargetSize.roundToPx() * NotationOptionModes.size)
            .coerceAtLeast(0)
        val notation = measurables[2].measure(Constraints.fixed(notationWidth, height))
        val caption = measurables[0].measure(
            loose.copy(maxWidth = (width - fixed - notationWidth).coerceIn(0, captionNatural)),
        )
        layout(width, height) {
            val notationX = width - notationWidth
            val buttonX = notationX - NdHeaderButtonNotationGap.roundToPx() - button.width
            caption.placeRelative(captionInset, (height - caption.height) / 2)
            button.placeRelative(buttonX, (height - button.height) / 2)
            notation.placeRelative(notationX, 0)
        }
    }
}

/** The smallest the Base Shutter caption is drawn, as a share of its size,
 *  only when the row cannot hold it whole at all. */
private const val NdHeaderCaptionMinScale = 0.75f

/**
 * The Select Filters header button (FILTER-FLOW-002): a tinted,
 * outlined button whose title and downward chevron are one target,
 * 48 dp tall; it stays available when the wheel limit hides Plus. Its
 * description says the camera's Filter Set selection, auxiliary filter
 * selection, and filter editing open there while ND values are chosen on
 * Main.
 */
@Composable
private fun ShootingFiltersHeaderButton(enabled: Boolean, onClick: () -> Unit) {
    val shape = RoundedCornerShape(8.dp)
    Box(
        modifier = Modifier
            .height(MinTouchTargetSize)
            .clickable(
                enabled = enabled,
                onClickLabel = stringResource(R.string.filter_shooting_entry_hint),
                role = Role.Button,
                onClick = onClick,
            )
            .testTag("shooting-filters-header-button"),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            modifier = Modifier
                .clip(shape)
                .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.14f))
                .border(1.dp, MaterialTheme.colorScheme.primary.copy(alpha = 0.45f), shape)
                .padding(start = 6.dp, end = 2.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                stringResource(R.string.filter_aux_header_title),
                style = MaterialTheme.typography.labelMedium,
                fontWeight = FontWeight.SemiBold,
                color = MaterialTheme.colorScheme.primary,
                maxLines = 1,
                softWrap = false,
            )
            Icon(
                Icons.Filled.ArrowDropDown,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/**
 * 3-state ND notation toggle (Stops / OD / ND). Reads as one cohesive
 * segmented control: a single low-emphasis rounded track with the current
 * mode rendered as a filled segment. Current mode is always highlighted;
 * a tap selects a mode.
 *
 * The three options divide the track evenly rather than taking their
 * label widths, so the widest and the narrowest option get the same
 * target. SHELL-030 preserves the approved compact Main selector's
 * sub-48dp widths; this does not claim a 48dp-wide segment. Each option is
 * laid out 48dp tall independently of the track it is drawn in — the
 * spec asks for interactive area, not for paint.
 */
@Composable
internal fun NotationToggle(
    mode: NDNotationMode,
    enabled: Boolean,
    onSelect: (NDNotationMode) -> Unit,
    modifier: Modifier = Modifier,
) {
    val options = NotationOptionModes.zip(notationOptionLabels())
    // The labels are chrome beside the values and the captions the same
    // row has to fit, and two of the three are 2-character strings with
    // nothing to ellipsize; hold them at 1x rather than letting the
    // track grow with the system font scale (SHELL-020's cap for
    // non-primary chrome).
    CappedFontScale(maxFontScale = 1f) {
        // The track is DRAWN behind the options, not wrapped around
        // them. It used to be the options' parent, and its
        // `clip(CircleShape)` clipped their bounds — and a clipping
        // layer clips pointer input too, so however tall a segment was
        // laid out, only the track's own 26dp of it could ever be
        // touched. Behind them it cannot take anything away.
        Box(modifier = modifier.height(MinTouchTargetSize), contentAlignment = Alignment.Center) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(NotationTrackHeight)
                    .clip(CircleShape)
                    // Track is a distinct, outlined surface (lighter than the
                    // card's surfaceVariant) so the control reads as a segmented
                    // control and the option labels never blend into the card.
                    .background(MaterialTheme.colorScheme.surfaceContainerHighest)
                    .border(1.dp, MaterialTheme.colorScheme.outlineVariant, CircleShape),
            )
            // The three options are contiguous: no side inset and no gap
            // between them, preserving the compact width handed down by
            // the Main header while keeping the full interactive height.
            Row(
                modifier = Modifier.fillMaxSize(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                options.forEach { (optionMode, label) ->
                    val selected = optionMode == mode
                    Box(
                        modifier = Modifier
                            // The interactive node itself: the row's full
                            // 48dp of height, and a third of the track's
                            // width rather than its label's (SHELL-030).
                            .weight(1f)
                            .fillMaxHeight()
                            .sizeIn(minHeight = MinTouchTargetSize)
                            // selectable (not clickable) so TalkBack announces the
                            // segment as a button with its selected state (PTIMER-182).
                            .selectable(selected = selected, enabled = enabled, role = Role.Button) {
                                onSelect(optionMode)
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(NotationTrackHeight - NotationTrackPadding * 2)
                                .clip(CircleShape)
                                .then(
                                    if (selected) {
                                        Modifier.background(MaterialTheme.colorScheme.secondaryContainer)
                                    } else {
                                        Modifier
                                    }
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            // Compact selector labels, a step smaller than the "Select Filters"
                            // title so the control stays subordinate. Both selected and
                            // unselected labels use full-contrast on-container/on-surface
                            // colors so every option stays clearly legible; the selected
                            // one adds weight + container fill for a calm highlight.
                            Text(
                                label,
                                style = MaterialTheme.typography.labelSmall,
                                maxLines = 1,
                                softWrap = false,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                color = if (selected) {
                                    MaterialTheme.colorScheme.onSecondaryContainer
                                } else {
                                    MaterialTheme.colorScheme.onSurface
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

/** Small circular start button used next to each computed exposure value.
 *  Callers pass a context-specific description (adjusted/corrected/target)
 *  so the three visually identical buttons stay distinguishable to
 *  TalkBack (PTIMER-182). */
@Composable
internal fun StartButton(onClick: () -> Unit, enabled: Boolean, contentDescription: String) {
    // Shrunk from Material3's default 40dp container (PTIMER-219; iOS uses a
    // 40-44pt circle) down to 36dp, while still guaranteeing the 48dp
    // accessibility touch target. minimumInteractiveComponentSize() must wrap
    // the sized Surface from the OUTSIDE via a separate Box: passing
    // Modifier.size() straight into FilledIconButton's own modifier collapses
    // its internal touch-target padding down to that fixed size instead of
    // reserving extra space around it (the old size(32) attempt hit exactly
    // this).
    val colors = IconButtonDefaults.filledIconButtonColors()
    Box(
        modifier = Modifier.minimumInteractiveComponentSize(),
        contentAlignment = Alignment.Center,
    ) {
        Surface(
            onClick = onClick,
            enabled = enabled,
            shape = CircleShape,
            color = if (enabled) colors.containerColor else colors.disabledContainerColor,
            contentColor = if (enabled) colors.contentColor else colors.disabledContentColor,
            modifier = Modifier.size(36.dp),
        ) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Icon(
                    Icons.Filled.PlayArrow,
                    contentDescription = contentDescription,
                    modifier = Modifier.size(16.dp),
                )
            }
        }
    }
}

/** What pressing the Adjusted Shutter label does (FILTER-ND-OFF-003). */
class NdOffLabelActions(
    val press: () -> Unit,
    val release: () -> Unit,
    val cancel: () -> Unit,
    val toggle: () -> Unit,
) {
    companion object {
        val None = NdOffLabelActions({}, {}, {}, {})
    }
}

@Composable
internal fun ResultCard(
    state: CalculatorUiState,
    onStartAdjusted: () -> Unit,
    onStartCorrected: () -> Unit,
    onOpenDetails: () -> Unit,
    ndOffLabel: NdOffLabelActions = NdOffLabelActions.None,
) {
    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)) {
        Column(Modifier.fillMaxWidth().padding(CardRowPadding)) {
            val label = adjustedShutterLabelState(state)
            PhoneExposureResultRow(
                label = stringResource(label.label),
                notation = state.adjustedNotation,
                onStart = onStartAdjusted,
                startEnabled = state.adjustedStartEnabled,
                startContentDescription = stringResource(label.startDescription),
                labelToggle = ResultLabelToggle(
                    isPressable = label.isPressable,
                    isEmphasized = state.isNdOffShown,
                    otherLabel = stringResource(label.otherLabel),
                    otherNotation = state.otherNdAdjustedNotation,
                    stateDescription = stringResource(label.stateDescription),
                    actionLabel = stringResource(R.string.nd_switch_action),
                    onPress = ndOffLabel.press,
                    onRelease = ndOffLabel.release,
                    onCancel = ndOffLabel.cancel,
                    onToggle = ndOffLabel.toggle,
                ),
            )

            if (state.hasFilm) {
                HorizontalDivider(color = if (LocalPhoneShooting.current) MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.3f) else MaterialTheme.colorScheme.outlineVariant)
                // Reciprocity status + details entry (ⓘ) between the two values.
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    BoundedScaledLabel(Modifier.weight(1f, fill = false), slotHeight = mainResultRowHeight, scale = false) {
                        Text(
                            stringResource(R.string.shooting_reciprocity),
                            style = mainLabelStyle(),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    // The value and its (i) are one details target
                    // (DETAILS-014), apart from the timer start buttons.
                    val detailsLabel = stringResource(R.string.shooting_reciprocity_details_cd)
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(8.dp))
                            .clickable(onClickLabel = detailsLabel, role = Role.Button, onClick = onOpenDetails)
                            .heightIn(min = mainResultRowHeight)
                            .padding(start = 8.dp, end = 12.dp)
                            .semantics(mergeDescendants = true) {}
                            .testTag("reciprocity-details-entry"),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        state.confidenceLabel?.let { Pill(localizedCoreText(it)) }
                        Icon(
                            Icons.Outlined.Info,
                            contentDescription = detailsLabel,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                HorizontalDivider(color = if (LocalPhoneShooting.current) MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.3f) else MaterialTheme.colorScheme.outlineVariant)
                PhoneExposureResultRow(
                    label = stringResource(R.string.shooting_corrected_exposure),
                    notation = state.correctedNotation,
                    onStart = onStartCorrected,
                    startEnabled = state.correctedStartEnabled,
                    startContentDescription = stringResource(R.string.start_timer_corrected_cd),
                )
            }
        }
    }
}

@Composable
internal fun Pill(text: String) {
    Surface(
        color = MaterialTheme.colorScheme.secondaryContainer,
        contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
        shape = MaterialTheme.shapes.small,
    ) {
        Text(text, style = MaterialTheme.typography.labelMedium, modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp))
    }
}

@Composable
internal fun PagerDots(count: Int, current: Int, position: Pair<Int, Int>? = (current + 1) to count) {
    // The camera pager reports its own position (the utility page has none);
    // the dots stay one element for assistive technology.
    val spoken = position?.let { stringResource(R.string.pager_position_format, it.first, it.second) }
        ?: stringResource(R.string.camera_management_page_title)
    Row(
        modifier = Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken },
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        repeat(count) { index ->
            val color = if (index == current) {
                MaterialTheme.colorScheme.primary
            } else {
                MaterialTheme.colorScheme.surfaceVariant
            }
            Box(
                modifier = Modifier
                    .padding(horizontal = 4.dp)
                    .size(8.dp)
                    .clip(CircleShape)
                    .background(color),
            )
        }
        if (position != null) {
            Spacer(Modifier.width(12.dp))
            Text(
                stringResource(R.string.pager_position_format, position.first, position.second),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/**
 * A Main label whose text follows the system font scale inside a slot of a
 * fixed height. The slot is what its parent measures, so a larger label can
 * neither resize the row nor move its siblings (SHELL-022), and the text,
 * centred in the slot, stays inside it. [slotHeight] is the height the
 * parent row already has (a touch-target row) or, when the row has no spare
 * height, the label's own 1x line height.
 */
@Composable
private fun BoundedScaledLabel(
    modifier: Modifier = Modifier,
    slotHeight: androidx.compose.ui.unit.Dp? = null,
    style: androidx.compose.ui.text.TextStyle = MaterialTheme.typography.labelMedium,
    scale: Boolean = true,
    content: @Composable () -> Unit,
) {
    // Measured here, at the surface's pinned 1x density.
    val height = slotHeight ?: with(LocalDensity.current) { style.lineHeight.toDp() }
    Box(modifier.height(height), contentAlignment = Alignment.CenterStart) {
        if (scale) ScaledLabelFontScale { content() } else content()
    }
}

/**
 * Label of a model-selection chip, fitted to one line by shrinking the text,
 * never by growing the chip: the chip keeps its own height and a longer label
 * simply gets a smaller size.
 */
@Composable
internal fun ModelChipLabel(text: String) {
    Text(
        localizedCoreText(text),
        maxLines = 1,
        softWrap = false,
        overflow = TextOverflow.Ellipsis,
        autoSize = androidx.compose.foundation.text.TextAutoSize.StepBased(
            minFontSize = 9.sp,
            maxFontSize = MaterialTheme.typography.labelLarge.fontSize,
            stepSize = 0.5.sp,
        ),
    )
}
