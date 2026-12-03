//
//  FullscreenCaptureSkipTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Capturing over a full-screen app lights the screen recording indicator.
struct FullscreenCaptureSkipTests {
    @Test("A display showing a full-screen Space is skipped")
    func fullscreenSpaceIsSkipped() {
        #expect(SpaceInfo.isFullscreen(7) { $0 == 7 })
    }

    @Test("A desktop Space, or a display with no known Space, is captured")
    func desktopOrUnknownSpaceIsCaptured() {
        #expect(!SpaceInfo.isFullscreen(3) { $0 == 7 })
        #expect(!SpaceInfo.isFullscreen(nil) { _ in true })
    }

    @Test("The capture uses its resolved display's Space, even when the active Space is on another display")
    func resolvedDisplayTakesPrecedence() {
        #expect(Bridging.isMenuBarCaptureInFullscreenSpace(
            on: 2,
            currentSpace: { $0 == 2 ? 7 : 3 },
            activeMenuBarDisplay: { 1 },
            activeSpace: { 3 },
            isFullscreen: { $0 == 7 }
        ))
        #expect(!Bridging.isMenuBarCaptureInFullscreenSpace(
            on: 2,
            currentSpace: { $0 == 2 ? 3 : 7 },
            activeMenuBarDisplay: { 1 },
            activeSpace: { 7 },
            isFullscreen: { $0 == 7 }
        ))
    }

    @Test("The active Space fills in a missing result only on the active menu-bar display", arguments: [nil, 0] as [CGSSpaceID?])
    func activeSpaceFallback(unavailable: CGSSpaceID?) {
        #expect(Bridging.isMenuBarCaptureInFullscreenSpace(
            on: 2,
            currentSpace: { _ in unavailable },
            activeMenuBarDisplay: { 2 },
            activeSpace: { 7 },
            isFullscreen: { $0 == 7 }
        ))
        #expect(!Bridging.isMenuBarCaptureInFullscreenSpace(
            on: 2,
            currentSpace: { _ in unavailable },
            activeMenuBarDisplay: { 1 },
            activeSpace: { 7 },
            isFullscreen: { $0 == 7 }
        ))
    }
}
