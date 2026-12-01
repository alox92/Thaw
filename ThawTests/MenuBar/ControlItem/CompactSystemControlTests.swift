//
//  CompactSystemControlTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

@Suite("Compact system controls")
struct CompactSystemControlTests {
    @Test(arguments: ["Clock", "com.apple.menuextra.clock"])
    func clockAliases(title: String) {
        let tag = MenuBarItemTag(namespace: .menuBarAgent, title: title)
        #expect(CompactSystemControl(tag: tag) == .notificationCenter)
    }

    @Test(arguments: ["BentoBox-0", "ControlCenter", "com.apple.menuextra.controlcenter"])
    func controlCenterAliases(title: String) {
        let tag = MenuBarItemTag(namespace: .menuBarAgent, title: title)
        #expect(CompactSystemControl(tag: tag) == .controlCenter)
    }

    @Test("Only Apple’s original clock and Control Center qualify")
    func leavesOtherItemsAlone() {
        let unrelated = [
            MenuBarItemTag(namespace: .menuBarAgent, title: "Siri"),
            MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.controlcenter-BentoBox-1"),
            MenuBarItemTag(namespace: .thaw, title: "Clock"),
            MenuBarItemTag(namespace: .thaw, title: "BentoBox-0"),
        ]
        for tag in unrelated {
            #expect(CompactSystemControl(tag: tag) == nil)
        }
    }
}
