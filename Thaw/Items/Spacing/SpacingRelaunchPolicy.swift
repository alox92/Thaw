//
//  SpacingRelaunchPolicy.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// macOS 27 keeps its own items' padding. The spacing apply only restarts
/// bundles Thaw can open again, and leaves system-owned processes running.
nonisolated enum SpacingRelaunchPolicy {
    static func canRelaunch(executableURL: URL?, bundleURL: URL) -> Bool {
        bundleURL.pathExtension.lowercased() == "app"
            && !isSystemOwned(executableURL)
            && !isSystemOwned(bundleURL)
    }

    /// Matches the system-owned paths used by the Thaw 2 spacing policy.
    private static let systemPathPrefixes = ["/System/", "/usr/", "/bin/", "/sbin/", "/Library/Apple/"]

    private static func isSystemOwned(_ url: URL?) -> Bool {
        guard let url else { return false }
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        return systemPathPrefixes.contains { path.hasPrefix($0) }
    }
}
