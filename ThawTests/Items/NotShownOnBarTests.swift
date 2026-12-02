//
//  NotShownOnBarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawAXCore

/// Geometry identifies items assigned Visible that macOS is not drawing.
@MainActor
struct NotShownOnBarTests {
    private static let screens = [
        CGRect(x: 0, y: 0, width: 2560, height: 1440),
        CGRect(x: 2560, y: 290, width: 1710, height: 1107),
    ]

    @Test("A lower bar's own seat is shown, but shared seats and frames below it are not")
    func lowerDisplaySeats() {
        let seated = item("A", x: 3600, y: 295, windowID: 1)
        let neighbour = item("B", x: 3630, y: 295, windowID: 2)
        let phantom = item("C", x: 3600, y: 295, windowID: 3)
        let parked = item("D", x: 3600, y: 1068, windowID: 4)
        #expect(!NotShownOnBar.looksNotShown(seated, among: [seated, neighbour], screens: Self.screens))
        #expect(NotShownOnBar.looksNotShown(seated, among: [seated, phantom], screens: Self.screens))
        #expect(NotShownOnBar.looksNotShown(parked, among: [parked], screens: Self.screens))
    }

    private func item(_ title: String, x: CGFloat, y: CGFloat = 3, width: CGFloat = 24, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(title, x: x, y: y, width: width, windowID: windowID)
    }

    @Test("an item on a seat of its own is shown")
    func ownSeatIsShown() {
        let a = item("A", x: 1600, windowID: 1)
        let b = item("B", x: 1630, windowID: 2)
        #expect(!NotShownOnBar.looksNotShown(a, among: [a, b], screens: Self.screens))
    }

    @Test("an item reporting another item's seat is not shown")
    func sharedSeatIsNotShown() {
        let under = item("Under", x: 1747, width: 25, windowID: 1)
        let over = item("Over", x: 1745, width: 27, windowID: 2)
        #expect(NotShownOnBar.looksNotShown(under, among: [under, over], screens: Self.screens))
    }

    @Test("The overlap in the Rift report does not count Stats Battery as missing when it is drawn")
    func overlappingNeighbourIsConfirmedByItsDrawnSeat() {
        let battery = ItemsFixture.item("Battery", x: 1638, y: 7.5, width: 28, windowID: 1, ownerPID: 20, sourcePID: 20)
        let rift = ItemsFixture.item("Rift", x: 1648, y: 7.5, width: 18, windowID: 2, ownerPID: 21, sourcePID: 21)
        let peers = [battery, rift]
        let drawn = [MenuBarAgentWindow.Entry(ownerPID: 20, frame: CGRect(x: 1631, y: 0, width: 42, height: 33))]

        #expect(NotShownOnBar.looksNotShown(battery, among: peers, screens: Self.screens))
        #expect(!NotShownOnBar.looksNotShown(battery, among: peers, screens: Self.screens, drawnEntries: drawn))
        #expect(!NotShownOnBar.isLeftOffTheBar(battery, among: peers, screens: Self.screens, drawnEntries: drawn))
        #expect(NotShownOnBar.isLeftOffTheBar(rift, among: peers, screens: Self.screens, drawnEntries: drawn))
    }

    @Test("A shared seat cannot be attributed to either sibling when both have the same owner")
    func identicalSiblingFramesAreAmbiguous() {
        let first = ItemsFixture.item("One", x: 1638, width: 24, windowID: 1, ownerPID: 20, sourcePID: 20)
        let second = ItemsFixture.item("Two", x: 1638, width: 24, windowID: 2, ownerPID: 20, sourcePID: 20)
        let peers = [first, second]
        let drawn = [MenuBarAgentWindow.Entry(ownerPID: 20, frame: CGRect(x: 1631, y: 0, width: 38, height: 33))]

        #expect(NotShownOnBar.looksNotShown(first, among: peers, screens: Self.screens, drawnEntries: drawn))
        #expect(NotShownOnBar.looksNotShown(second, among: peers, screens: Self.screens, drawnEntries: drawn))
    }

    @Test("A drawn seat on a different display does not confirm the item's seat")
    func otherDisplayDoesNotConfirmSeat() {
        let target = ItemsFixture.item("Target", x: 1638, width: 24, windowID: 1, ownerPID: 20, sourcePID: 20)
        let other = item("Other", x: 1638, windowID: 2)
        let lowerDisplay = CGRect(x: 0, y: 1440, width: 2560, height: 1440)
        let drawn = [MenuBarAgentWindow.Entry(ownerPID: 20, frame: CGRect(x: 1631, y: 1440, width: 38, height: 33))]

        #expect(NotShownOnBar.looksNotShown(target, among: [target, other], screens: Self.screens + [lowerDisplay], drawnEntries: drawn))
    }

    @Test("an item below the bar is not shown")
    func belowTheBarIsNotShown() {
        let lost = item("Lost", x: 1600, y: 1157, windowID: 1)
        #expect(NotShownOnBar.looksNotShown(lost, among: [lost], screens: Self.screens))
    }

    @Test("an item with no size is not shown")
    func zeroSizeIsNotShown() {
        let flat = item("Flat", x: 1600, width: 0, windowID: 1)
        #expect(NotShownOnBar.looksNotShown(flat, among: [flat], screens: Self.screens))
    }

    @Test("Behind macOS's overflow arrow, a Visible item parked at x = -1 or on another item's seat is off the bar")
    func overflowedItemsAreOffTheBar() {
        let seated = item("Seated", x: 1600, windowID: 1)
        let neighbour = item("Neighbour", x: 1630, windowID: 2)
        let parked = item("Parked", x: -1, windowID: 3)
        let underSeated = item("Under", x: 1600, windowID: 4)

        #expect(!NotShownOnBar.isLeftOffTheBar(neighbour, among: [seated, neighbour], screens: Self.screens))
        #expect(NotShownOnBar.isLeftOffTheBar(parked, among: [seated, parked], screens: Self.screens))
        #expect(NotShownOnBar.isLeftOffTheBar(underSeated, among: [seated, underSeated], screens: Self.screens))
    }
}
