//
//  NotShownOnBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawAXCore

/// Visible items macOS does not actually draw on the bar.
///
/// MenuBarAgent can record an item's position and still lay it out under
/// another item or off the bar. The drawn bar can confirm which neighbour owns a shared seat.
nonisolated enum NotShownOnBar {
    /// Consecutive cache passes an item has to look unshown before it counts.
    /// A reflow puts items briefly on top of each other; a stuck one stays.
    static let notShownStreakThreshold = 3

    /// Whether item, assigned to Visible, sits where nothing can see it:
    /// on a seat another item already occupies, or off the bar.
    static func looksNotShown(
        _ item: MenuBarItem, among peers: [MenuBarItem], screens: [CGRect], drawnEntries: [MenuBarAgentWindow.Entry]? = nil
    ) -> Bool {
        guard !item.isControlItem, !item.isSystemClone else { return false }
        guard item.bounds.width > 0, item.bounds.height > 0 else { return true }
        guard let screen = MenuBarItemGeometry.barScreen(holding: item.bounds, among: screens) else {
            return true
        }
        return item.hasPhantomFrame(among: peers)
            && !hasConfirmedDrawnSeat(item, among: peers, on: screen, entries: drawnEntries ?? [])
    }

    /// Require both the owner and seat to match. Two siblings reporting the same seat are ambiguous.
    private static func hasConfirmedDrawnSeat(
        _ item: MenuBarItem, among peers: [MenuBarItem], on screen: CGRect, entries: [MenuBarAgentWindow.Entry]
    ) -> Bool {
        func matches(_ candidate: MenuBarItem, _ entry: MenuBarAgentWindow.Entry) -> Bool {
            DrawnItemFrame.appPID(ownerPID: candidate.ownerPID, sourcePID: candidate.sourcePID) == entry.ownerPID
                && abs(candidate.bounds.midX - entry.frame.midX) <= DrawnItemFrame.cropAgreementTolerance
                && MenuBarItemGeometry.barScreen(holding: candidate.bounds, among: [screen]) != nil
        }
        return entries.contains { entry in
            !entry.isOverflowIndicator
                && MenuBarItemGeometry.barScreen(holding: entry.frame, among: [screen]) != nil
                && matches(item, entry)
                && !peers.contains { $0.windowID != item.windowID && !$0.isSystemClone && matches($0, entry) }
        }
    }

    /// Whether macOS left a Visible item off the bar for lack of room. macOS 27 parks such an
    /// item at x == -1, and 27.0.1 also lays it on another item's seat behind its overflow arrow.
    static func isLeftOffTheBar(
        _ item: MenuBarItem, among peers: [MenuBarItem], screens: [CGRect], drawnEntries: [MenuBarAgentWindow.Entry]? = nil
    ) -> Bool {
        item.bounds.minX == MenuBarItemGeometry.transientSentinelX
            || looksNotShown(item, among: peers, screens: screens, drawnEntries: drawnEntries)
    }
}
