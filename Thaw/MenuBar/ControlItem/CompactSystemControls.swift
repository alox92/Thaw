//
//  CompactSystemControls.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Observation
import PlatformRuntimeKit

/// A single status item for the time and the two system panels. The originals
/// stay in their authored sections, so this also works across layout profiles.
@MainActor
final class CompactSystemControls: NSObject {
    static let shared = CompactSystemControls()

    private static let autosaveName = "Thaw.CompactSystemControls"

    private weak var appState: AppState?
    private var statusItem: NSStatusItem?
    private var minuteTimer: Timer?
    private var activation: Task<Void, Never>?
    private var subscriptions = Set<AnyCancellable>()

    static func owns(_ tag: MenuBarItemTag) -> Bool {
        tag.isThawOwnedNamespace && tag.title == autosaveName
    }

    func start(with appState: AppState) {
        guard self.appState == nil, let controller = appState.menuBarManager.runtimeSectionController else { return }
        self.appState = appState

        // The layout/reveal publishers emit from willSet. Read their combined
        // state on the main queue after the runtime has applied the change.
        Publishers.Merge3(
            appState.menuBarManager.sectionLayoutChanges,
            appState.menuBarManager.revealedSectionChanges.map { _ in () }.eraseToAnyPublisher(),
            controller.$isHidingAvailable.removeDuplicates().map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
        .store(in: &subscriptions)

        Task { @MainActor [weak self, weak appState] in
            for await _ in Observations({ () -> MenuBarItemManager.ItemCache? in
                guard let appState,
                      appState.settings.layout.enableCompactSystemControls,
                      appState.settings.layout.enableExperimentalSystemItemHiding
                else { return nil }
                // Concealment can complete after the layout publisher fires,
                // moving the originals without changing their identities.
                return appState.itemManager.itemCache
            }) {
                self?.refresh()
            }
        }

        NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange))
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, minuteTimer != nil else { return }
                updateClock()
            }
            .store(in: &subscriptions)

        // MenuBarAgent can leave a stale icon when its owning app quits.
        NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in self?.removeStatusItem() }
            .store(in: &subscriptions)
    }

    private func refresh() {
        guard let appState else { return }
        let settings = appState.settings.layout
        let controller = appState.menuBarManager.sectionController
        guard settings.enableCompactSystemControls,
              settings.enableExperimentalSystemItemHiding
        else {
            removeStatusItem()
            return
        }

        // An activation can briefly reveal an original. Keep this item in
        // place while the shared activation path hands concealment back.
        guard activation == nil else { return }
        let originals = CompactSystemControl.originals(in: appState.itemManager.managedItems)
        guard controller.isHidingAvailable,
              controller.isRestrictionApplied,
              CompactSystemControl.allCases.allSatisfy({ control in
                  guard let item = originals[control] else { return false }
                  return controller.authoredSection(for: item.uniqueIdentifier) != .visible
                      && controller.isEffectivelyConcealed(item)
              })
        else {
            collapseStatusItem()
            return
        }

        if let statusItem {
            guard minuteTimer == nil else { return }
            statusItem.length = NSStatusItem.variableLength
            updateClock()
            return
        }
        let title = Self.autosaveName
        let tag = MenuBarItemTag(namespace: .thaw, title: title)
        appState.itemManager.knownItemIdentifiers.insert(tag.tagIdentifier)
        ControlItemDefaults.restoreVisibilityIfNeeded(autosaveName: title)
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = title
        item.button?.setAccessibilityIdentifier(title)
        item.button?.window?.title = title

        let menu = NSMenu()
        for control in CompactSystemControl.allCases {
            let action = menu.addItem(withTitle: control.title, action: #selector(openPanel(_:)), keyEquivalent: "")
            action.target = self
            action.tag = control.rawValue
        }
        item.menu = menu
        item.isVisible = true
        statusItem = item
        updateClock()
    }

    /// Keep the slot while a revealed section shows the originals again.
    private func collapseStatusItem() {
        guard let statusItem, minuteTimer != nil else { return }
        statusItem.length = OwnStatusItemSpacing.collapsedDividerLength
        statusItem.button?.image = nil
        minuteTimer?.invalidate()
        minuteTimer = nil
    }

    private func removeStatusItem() {
        guard let statusItem else { return }
        NSStatusBar.system.removeStatusItem(statusItem)
        self.statusItem = nil
        minuteTimer?.invalidate()
        minuteTimer = nil
    }

    private func updateClock() {
        guard let button = statusItem?.button else { return }
        let now = Date.now
        let time = now.formatted(date: .omitted, time: .shortened)
        let label = String(localized: "\(time), Notification Center and Control Center")
        button.image = OwnStatusItemSpacing.padded(Self.clockImage(time: time))
        button.toolTip = label
        button.setAccessibilityLabel(label)

        minuteTimer?.invalidate()
        let nextMinute = Calendar.current.dateInterval(of: .minute, for: now)?.end ?? now.addingTimeInterval(60)
        let timer = Timer(fire: nextMinute, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateClock() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    private static func clockImage(time: String) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        let text = NSAttributedString(string: time, attributes: [.font: font, .foregroundColor: NSColor.black])
        let icon = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 11, weight: .medium))
        let iconSize = icon?.size ?? .zero
        let textSize = text.size()
        let spacing: CGFloat = icon == nil ? 0 : 4
        let size = NSSize(width: ceil(textSize.width) + spacing + ceil(iconSize.width), height: ceil(max(textSize.height, iconSize.height)))
        let image = NSImage(size: size, flipped: false) { bounds in
            text.draw(at: NSPoint(x: 0, y: (bounds.height - textSize.height) / 2))
            icon?.draw(at: NSPoint(x: ceil(textSize.width) + spacing, y: (bounds.height - iconSize.height) / 2), from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func openPanel(_ sender: NSMenuItem) {
        guard activation == nil,
              let control = CompactSystemControl(rawValue: sender.tag),
              let appState,
              let item = CompactSystemControl.originals(in: appState.itemManager.managedItems)[control]
        else { return }
        let displayID = statusItem?.button?.window?.screen?.displayID
        activation = Task { @MainActor [weak self] in
            let events = appState.hidEventManager
            if control == .notificationCenter,
               NotificationCenterActivation.isBridgeEnabled(),
               let hotkey = events.notificationCenterHotkeys.first
            {
                events.enqueueNotificationCenterActivation(.shortcut(hotkey))
                await events.notificationCenterActivation.waitUntilIdle()
            } else {
                await appState.itemManager.activate(item: item, on: displayID)
            }
            self?.activation = nil
            self?.refresh()
        }
    }
}

nonisolated enum CompactSystemControl: Int, CaseIterable {
    case notificationCenter
    case controlCenter

    var title: String {
        switch self {
        case .notificationCenter: String(localized: "Notification Center")
        case .controlCenter: String(localized: "Control Center")
        }
    }

    init?(tag: MenuBarItemTag) {
        guard tag.isLayoutAnchoredSystemItem else { return nil }
        switch SystemMenuBarModuleCatalog.moduleName(matching: tag.title) {
        case "ControlCenter": self = .controlCenter
        case "Clock": self = .notificationCenter
        default: return nil
        }
    }

    static func originals(in items: [MenuBarItem]) -> [Self: MenuBarItem] {
        var originals: [Self: MenuBarItem] = [:]
        for item in items {
            guard let control = Self(tag: item.tag), originals[control] == nil else { continue }
            originals[control] = item
        }
        return originals
    }
}
