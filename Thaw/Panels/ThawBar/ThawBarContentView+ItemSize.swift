//
//  ThawBarContentView+ItemSize.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension ThawBarItemSize {
    /// A status item's height, which the pictures in the bar are cropped to. An icon standing in
    /// for a picture is fitted to it, so it isn't smaller than the pictures beside it.
    static let appIconHeight: CGFloat = 24

    @MainActor
    func itemSpacing(offset: Double, captureMargins: [CGFloat] = []) -> CGFloat {
        let requested = ThawSpacing.base + CGFloat(offset).rounded()
        let margins = captureMargins.sorted()
        let middle = margins.count / 2
        let typical = margins.isEmpty ? 0 : (margins[(margins.count - 1) / 2] + margins[middle]) / 2
        // A wide capture can contain empty space belonging to its own app. Keep the
        // gap to at most one standard slot's padding unless the setting asks for more.
        let natural = min(typical, CGFloat(OwnStatusItemSpacing.systemDefault))
        return max(ThawSpacing.hairline, spacing(max(requested, natural)))
    }

    /// Both trimmed sides of one typical slot supply one gap between two glyphs.
    @MainActor
    func horizontalItemSpacing(offset: Double, images: some Sequence<MenuBarItemDisplayImage>) -> CGFloat {
        let margins = images.compactMap { image -> CGFloat? in
            guard case let .capture(capture) = image,
                  let trimmed = capture.horizontallyTrimmedCGImage,
                  trimmed.width < capture.cgImage.width
            else { return nil }
            let width = image.targetSize(fittingHeight: fittingHeight).width
            return width * CGFloat(capture.cgImage.width - trimmed.width) / CGFloat(capture.cgImage.width)
        }
        return itemSpacing(offset: offset, captureMargins: margins)
    }

    /// Keep empty columns available before pictures arrive and measure each glyph only once.
    @MainActor
    func columnWidths(columns: Int, images: some Sequence<MenuBarItemDisplayImage?>) -> [CGFloat] {
        var widths = Array(repeating: CGFloat.zero, count: columns)
        for (index, image) in images.enumerated() {
            guard let image else { continue }
            let column = index % columns
            widths[column] = max(widths[column], glyphSize(for: image).width)
        }
        return widths
    }

    /// The size the Thaw Bar draws an item's glyph at: fitted to the menu bar's
    /// height, or an icon standing in for a picture to a picture's, then scaled.
    @MainActor
    func glyphSize(for image: MenuBarItemDisplayImage) -> CGSize {
        guard case .icon = image else {
            return scaledGlyphSize(image.targetSize(fittingHeight: fittingHeight, trimsCapturePadding: true))
        }
        let intrinsic = image.pointSize
        let limit = min(fittingHeight.flatMap { $0 > 0 ? $0 : nil } ?? Self.appIconHeight, Self.appIconHeight)
        guard intrinsic.height > 0 else { return scaledGlyphSize(intrinsic) }
        // Down only, like every other glyph: a small icon isn't blurred up.
        let fit = min(1, limit / intrinsic.height)
        return scaledGlyphSize(CGSize(width: intrinsic.width * fit, height: intrinsic.height * fit))
    }
}

/// Kept out of ThawBarContentView.swift, which is at its SwiftLint baseline length.
extension ThawBarContentView {
    /// The item size saved for this bar's display.
    var itemSizing: ThawBarItemSize {
        ThawBarItemSize(
            fittingHeight: itemMaxHeight,
            scale: appState.settings.displaySettings.configuration(for: screen.displayID).thawBarItemScale,
            displayScale: screen.backingScaleFactor
        )
    }

    /// One row's height in the vertical and grid arrangements. The horizontal bar
    /// keeps the menu bar's height so it lines up under it.
    var itemRowHeight: CGFloat {
        itemSizing.rowHeight(fitting: contentHeight)
    }
}
