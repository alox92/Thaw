//
//  ThawBarContentView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import MenuBarModel
import SwiftUI
import ThawCapture
import ThawUI

/// What the keyboard highlight has to follow: the item count and layout.
private struct KeyboardLayoutKey: Equatable {
    let count: Int
    let layout: ThawBarLayout
    let columns: Int
}

struct ThawBarContentView: View {
    let appState: AppState
    let colorManager: ThawBarColorManager
    let keyboardFocus: ThawBarKeyboardFocus
    let source: any ThawBarSource
    let menuBarManager: MenuBarManager
    @State private var frame = CGRect.zero
    @State private var scrollIndicatorsFlashTrigger = 0
    @State private var cacheGracePeriodActive = true
    @State private var loadingTimedOut = false

    let screen: NSScreen
    let section: MenuBarSection.Name

    init(
        appState: AppState,
        colorManager: ThawBarColorManager,
        keyboardFocus: ThawBarKeyboardFocus,
        source: any ThawBarSource,
        menuBarManager: MenuBarManager,
        screen: NSScreen,
        section: MenuBarSection.Name
    ) {
        self.appState = appState
        self.colorManager = colorManager
        self.keyboardFocus = keyboardFocus
        self.source = source
        self.menuBarManager = menuBarManager
        self.screen = screen
        self.section = section
    }

    private func metrics(appearance: MenuBarAppearanceConfigurationV2) -> ThawBarMetrics {
        let display = appState.settings.displaySettings.configuration(for: screen.displayID)
        let menuBarHeight = screen.getMenuBarHeightEstimate()
        let sizing = ThawBarItemSize(
            fittingHeight: menuBarHeight > 0 ? menuBarHeight : nil,
            scale: display.thawBarItemScale,
            displayScale: screen.backingScaleFactor,
            trimsCapturePadding: display.thawBarTrimsItemMargins
        )
        let inset = appearance.shapeKind != .noShape && appearance.isInset && screen.hasNotch
            ? appState.appearanceManager.menuBarInsetAmount : 0
        return ThawBarMetrics(
            layout: display.thawBarLayout,
            gridColumns: display.gridColumns,
            itemSizing: sizing,
            itemSpacing: sizing.itemSpacing(points: display.thawBarItemSpacing),
            contentHeight: menuBarHeight - inset * 2,
            menuBarHeight: menuBarHeight
        )
    }

    /// Cap vertical and grid content to keep the panel within the visible screen.
    private func maxContentHeight(metrics: ThawBarMetrics, verticalPadding: CGFloat) -> CGFloat {
        let available = (screen.frame.maxY - metrics.menuBarHeight) - screen.visibleFrame.minY
        let totalPadding: CGFloat = 10 + verticalPadding * 2
        return max(available - totalPadding, metrics.contentHeight)
    }

    private func itemView(for entry: ThawBarEntry, image: MenuBarItemDisplayImage?, at index: Int, sizing: ThawBarItemSize) -> ThawBarItemView {
        ThawBarItemView(
            source: source,
            menuBarManager: menuBarManager,
            entry: entry,
            section: section,
            displayID: screen.displayID,
            sizing: sizing,
            tooltipDelay: appState.settings.visibility.tooltipDelay,
            displayImage: image,
            isKeyboardFocused: keyboardFocus.index == index,
            activationRequest: keyboardFocus.activationRequest,
            onPointerEntered: { keyboardFocus.pointerEntered(index) }
        )
    }

    var body: some View {
        let configuration = appState.appearanceManager.configuration
        let appearance = configuration.resolvedThawBarAppearance
        let metrics = metrics(appearance: configuration)
        let verticalPadding: CGFloat = screen.hasNotch && appearance.hasRoundedShape ? 2 : 0
        let entries = source.entries(on: screen.displayID)
        let height = metrics.layout == .horizontal ? metrics.contentHeight
            : min(metrics.height(forItemCount: entries.count), maxContentHeight(metrics: metrics, verticalPadding: verticalPadding))
        ZStack {
            ThawBarChrome(
                colorManager: colorManager,
                menuBarManager: menuBarManager,
                screen: screen,
                appearance: appearance,
                overridesMenuBar: configuration.thawBarAppearance.overridesMenuBar,
                shape: .thawBarClip(height: metrics.contentHeight, roundness: appearance.cornerRoundness)
            ) {
                content(entries: entries, metrics: metrics)
                    .frame(height: height)
                    .padding(.horizontal, ThawSpacing.base)
                    .padding(.vertical, verticalPadding)
            }

            if appearance.hasBorder {
                // Trace the clip; omit the square-corner top edge to avoid the display's rounded-corner clipping.
                ThawBarBorderShape.thawBarBorder(
                    height: metrics.contentHeight,
                    roundness: appearance.cornerRoundness,
                    borderWidth: CGFloat(appearance.borderWidth)
                )
                .stroke(lineWidth: CGFloat(appearance.borderWidth))
                .foregroundStyle(Color(cgColor: appearance.borderColor))
            }
        }
        // The 5pt inset is what makes this read as a floating bar.
        .padding(5)
        // The panel supplies the shadow; another here enters its alpha mask and adds a second contour.
        .frame(maxWidth: screen.frame.width)
        .fixedSize(horizontal: true, vertical: metrics.layout == .horizontal)
        // Keep keyboard focus in range and map arrows to the current layout.
        .onChange(of: KeyboardLayoutKey(count: entries.count, layout: metrics.layout, columns: metrics.gridColumns), initial: true) { _, key in
            let arrangement: ThawBarKeyboardFocus.Arrangement = switch key.layout {
            case .horizontal: .row
            case .vertical: .column
            case .grid: .grid(columns: key.columns)
            }
            keyboardFocus.update(itemCount: key.count, arrangement: arrangement)
        }
        .onChange(of: appearance, initial: true) { _, appearance in
            menuBarManager.thawBarPanelIfCreated?.hasShadow = appearance.hasShadow || appearance.backgroundHasShadow
            menuBarManager.thawBarPanelIfCreated?.invalidateShadow()
        }
        .onAppear {
            Self.diagLog.notice("""
            ThawBarContentView appeared: \
            displayID=\(screen.displayID) \
            backingScaleFactor=\(Double(screen.backingScaleFactor)) \
            hasNotch=\(screen.hasNotch) \
            contentHeight=\(Double(metrics.contentHeight)) \
            itemMaxHeight=\(Double(metrics.itemSizing.fittingHeight ?? 0)) itemScale=\(Double(metrics.itemSizing.scale)) \
            menuBarHeight=\(Double(metrics.menuBarHeight)) \
            layout=\(String(describing: metrics.layout)) \
            items=\(entries.count) \
            section=\(section.logString)
            """)
        }
        .onFrameChange(update: $frame)
        .task(id: section) {
            cacheGracePeriodActive = true
            loadingTimedOut = false
            try? await Task.sleep(for: .milliseconds(600))
            cacheGracePeriodActive = false
            try? await Task.sleep(for: .seconds(2))
            loadingTimedOut = true
        }
    }

    private static let diagLog = DiagLog(category: "ThawBar.Content")

    /// Opens the permissions settings pane, hiding the current section first.
    private func openPermissionsSettings() {
        menuBarManager.section(withName: section)?.hide()
        appState.navigationState.settingsNavigationIdentifier = .privacy
        appState.activate(withPolicy: appState.userWindowActivationPolicy)
        appState.openWindow(.settings)
    }

    private func openLayoutEditor() {
        menuBarManager.section(withName: section)?.hide()
        HotkeyAction.toggleLayoutEditor.perform(appState: appState)
    }

    private var loadingRow: some View {
        Text("Loading menu bar items…")
            .transition(.opacity)
    }

    /// Offer permissions settings on load failure, since missing permission is a common cause.
    @ViewBuilder
    private func failureRow(_ message: Text) -> some View {
        message
            .transition(.opacity)
        Button {
            openPermissionsSettings()
        } label: {
            // Link blue may miss 4.5:1 on sampled wallpaper; use an underline for the affordance.
            Text("Check Permissions")
                .underline()
                .padding(.horizontal, ThawSpacing.tight)
                .padding(.vertical, ThawSpacing.hairline)
        }
        .buttonStyle(.plain)
        .thawRowHover()
    }

    private var emptySection: some View {
        HStack {
            if cacheGracePeriodActive {
                loadingRow
            } else {
                Text(section == .alwaysHidden
                    ? "Nothing in Always Hidden yet."
                    : "Nothing in Hidden yet.")
                    .transition(.opacity)
                Button {
                    openLayoutEditor()
                } label: {
                    // Use an underline for wallpaper contrast, as in failureRow.
                    Text("Open Layout")
                        .underline()
                        .padding(.horizontal, ThawSpacing.tight)
                        .padding(.vertical, ThawSpacing.hairline)
                }
                .buttonStyle(.plain)
                .thawRowHover()
            }
        }
        .thawAnimation(ThawMotion.quick, value: cacheGracePeriodActive)
        .padding(.horizontal, ThawSpacing.row)
        .onChange(of: cacheGracePeriodActive) {
            Self.diagLog.debug("ThawBar content: grace period changed to \(self.cacheGracePeriodActive) for empty section \(self.section.logString)")
        }
        .onChange(of: loadingTimedOut) {
            Self.diagLog.debug("ThawBar content: loading timeout changed to \(self.loadingTimedOut) for empty section \(self.section.logString)")
        }
        .onAppear {
            Self.diagLog.debug("ThawBar content: showing '\(self.cacheGracePeriodActive ? "Loading…" : "No items")' for section \(self.section.logString) (grace period active: \(self.cacheGracePeriodActive))")
        }
    }

    @ViewBuilder
    private func content(entries: [ThawBarEntry], metrics: ThawBarMetrics) -> some View {
        // App-icon fallbacks keep the bar usable with Accessibility alone, without a screen-recording gate.
        if section == .alwaysHidden || section == .hidden, entries.isEmpty {
            emptySection
        } else if !source.hasFoundItems {
            HStack {
                if loadingTimedOut {
                    failureRow(Text("Couldn’t load menu bar items"))
                } else {
                    loadingRow
                }
            }
            .thawAnimation(ThawMotion.quick, value: loadingTimedOut)
            .padding(.horizontal, ThawSpacing.row)
            .onChange(of: loadingTimedOut) {
                Self.diagLog.warning("ThawBar content: loading timeout changed to \(self.loadingTimedOut), itemCache.managedItems is still EMPTY")
            }
            .onAppear {
                Self.diagLog.warning("ThawBar content: showing 'Loading menu bar items…', itemCache.managedItems is EMPTY. This means the item cache has never been populated.")
            }
        } else if !source.canShowPictures {
            HStack {
                if loadingTimedOut, !cacheGracePeriodActive {
                    // Final state: no further automatic retry.
                    failureRow(Text("Couldn’t show menu bar items"))
                } else {
                    loadingRow
                }
            }
            .thawAnimation(ThawMotion.quick, value: cacheGracePeriodActive)
            .thawAnimation(ThawMotion.quick, value: loadingTimedOut)
            .padding(.horizontal, ThawSpacing.row)
            .onChange(of: loadingTimedOut) {
                Self.diagLog.warning("ThawBar content: hasNoRenderableItems timeout changed to \(self.loadingTimedOut) for section \(self.section.logString)")
            }
            .onAppear {
                Self.diagLog.warning("ThawBar content: showing '\(self.cacheGracePeriodActive ? "Loading…" : "Unable to display")' for section \(self.section.logString), the source can't show pictures (grace period active: \(self.cacheGracePeriodActive), loadingTimedOut: \(self.loadingTimedOut), items in section: \(entries.count))")
            }
        } else {
            arrangedEntries(entries, metrics: metrics)
        }
    }

    private func arrangedEntries(_ entries: [ThawBarEntry], metrics: ThawBarMetrics) -> some View {
        let pictures = entries.map { source.picture(for: $0) }
        return Group {
            switch metrics.layout {
            case .horizontal:
                ScrollView(.horizontal) {
                    HStack(spacing: metrics.itemSpacing) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            itemView(for: entry, image: pictures[index], at: index, sizing: metrics.itemSizing)
                        }
                    }
                    .frame(height: metrics.contentHeight)
                }
                .environment(\.isScrollEnabled, frame.width == screen.frame.width)
                .defaultScrollAnchor(.trailing)

            case .vertical:
                ScrollView(.vertical) {
                    VStack(spacing: metrics.itemSpacing) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            itemView(for: entry, image: pictures[index], at: index, sizing: metrics.itemSizing)
                                .frame(height: metrics.rowHeight)
                        }
                    }
                }

            case .grid:
                ScrollView(.vertical) {
                    Grid(horizontalSpacing: metrics.itemSpacing, verticalSpacing: metrics.itemSpacing) {
                        let rows = entries.chunks(ofCount: metrics.gridColumns)
                        ForEach(Array(rows.enumerated()), id: \.element.first?.id) { rowIndex, row in
                            GridRow {
                                ForEach(Array(row.enumerated()), id: \.element.id) { columnIndex, entry in
                                    let index = rowIndex * metrics.gridColumns + columnIndex
                                    itemView(for: entry, image: pictures[index], at: index, sizing: metrics.itemSizing)
                                        .frame(height: metrics.rowHeight)
                                }
                            }
                        }
                    }
                }
            }
        }
        .scrollIndicatorsFlash(trigger: scrollIndicatorsFlashTrigger)
        .task {
            scrollIndicatorsFlashTrigger += 1
        }
    }
}

// MARK: - ThawBarChrome

/// Isolate color-driven foreground, background, and clipping so sample ticks do not rebuild the item grid.
private struct ThawBarChrome<Content: View>: View {
    let colorManager: ThawBarColorManager
    let menuBarManager: MenuBarManager
    let screen: NSScreen
    let appearance: ResolvedThawBarAppearance
    let overridesMenuBar: Bool
    let shape: ThawBarBorderShape
    @ViewBuilder let content: Content

    var body: some View {
        let sample = ThawBarColorManager.backgroundSample(
            for: screen.displayID,
            overridesMenuBar: overridesMenuBar,
            sharedSamples: menuBarManager.averageColors,
            localSample: colorManager.colorDisplayID == screen.displayID ? colorManager.colorInfo : nil
        )
        content
            .foregroundStyle(ThawBarAppearanceForeground.resolve(
                appearance: appearance,
                sampledInfo: sample,
                adaptiveInfo: menuBarManager.averageColors[screen.displayID],
                palette: menuBarManager.wallpaperPalettes[screen.displayID],
                screen: screen
            ))
            .background {
                ThawBarAppearanceBackground(
                    appearance: appearance,
                    sampledColor: sample?.color,
                    adaptiveColor: menuBarManager.averageColors[screen.displayID]?.color,
                    palette: menuBarManager.wallpaperPalettes[screen.displayID],
                    shape: shape
                )
            }
            .clipShape(shape)
    }
}
