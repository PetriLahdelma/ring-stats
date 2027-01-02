import AppKit
import SwiftUI
import Testing
@testable import RingStats
@testable import RingStatsCore

@Test func aStripThatFitsSpreadsToBothEdges() {
    // Five tiles at the default width leave 632 points between the margins.
    let layout = MetricStripLayout(scale: 1, count: 5, fitting: 632)
    let used = 5 * layout.itemWidth + 4 * layout.spacing
    #expect(layout.spacing == 43)
    #expect(used <= 632 && used > 632 - 4)
    // Dragging measures from the same geometry the tiles are drawn with.
    #expect(layout.stride == layout.itemWidth + 43)
}

@Test func aStripThatOverflowsKeepsTheMinimumGap() {
    for scale in TextSizePreference.allCases.map(\.scale) {
        let minimum = MetricStripLayout(scale: scale)
        #expect(MetricStripLayout(scale: scale, count: 5, fitting: 372) == minimum)
        // Before the first layout pass, and with a single stat.
        #expect(MetricStripLayout(scale: scale, count: 5, fitting: -14) == minimum)
        #expect(MetricStripLayout(scale: scale, count: 1, fitting: 792) == minimum)
    }
}

@Test func aShortStripStopsSpreading() {
    #expect(MetricStripLayout(scale: 1, count: 2, fitting: 792).spacing == 88)
}

/// Measures the bundled photograph under the veil the app draws, cropped as
/// the popover crops it, and checks the faintest text against its brightest
/// pixel.
@Test @MainActor func landscapeVeilKeepsDetailTextLegibleAtEverySize() throws {
    let asset = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/RingStats/Resources/Assets.xcassets/LandscapeBackground.imageset/LandscapeBackground.png")
    let photo = try #require(NSImage(contentsOf: asset)?.cgImage(forProposedRect: nil, context: nil, hints: nil))
    let veil = MenuPopoverBackground.landscapeVeil.map { stop in
        (Double(stop.location), Double(NSColor(stop.color).alphaComponent))
    }
    func veilOpacity(at y: Double) -> Double {
        guard let upper = veil.firstIndex(where: { $0.0 >= y }), upper > 0 else { return veil[0].1 }
        let (a, b) = (veil[upper - 1], veil[upper])
        return a.1 + (b.1 - a.1) * (y - a.0) / (b.0 - a.0)
    }
    func linear(_ value: Double) -> Double {
        value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
    for (width, height) in [(420, 261), (680, 261), (840, 261), (680, 340), (840, 390)] {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.interpolationQuality = .high
        let fill = max(Double(width) / Double(photo.width), Double(height) / Double(photo.height))
        let size = CGSize(width: Double(photo.width) * fill, height: Double(photo.height) * fill)
        context.draw(photo, in: CGRect(
            x: (Double(width) - size.width) / 2, y: (Double(height) - size.height) / 2,
            width: size.width, height: size.height
        ))
        let pixels = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        var worst = Double.infinity
        for row in 0..<height {
            let light = (1 - veilOpacity(at: Double(row) / Double(height - 1))) / 255
            // Only the brightest pixel of a row can be its worst.
            var brightest = (0, 0, 0)
            for column in 0..<width {
                let p = pixels + (row * width + column) * 4
                let rgb = (Int(p[0]), Int(p[1]), Int(p[2]))
                if 2126 * rgb.0 + 7152 * rgb.1 + 722 * rgb.2
                    > 2126 * brightest.0 + 7152 * brightest.1 + 722 * brightest.2 { brightest = rgb }
            }
            let (r, g, b) = (Double(brightest.0) * light, Double(brightest.1) * light, Double(brightest.2) * light)
            let text = luminance(0.78 + 0.22 * r, 0.78 + 0.22 * g, 0.78 + 0.22 * b)
            worst = min(worst, (text + 0.05) / (luminance(r, g, b) + 0.05))
        }
        #expect(worst >= 4.5, "\(width)x\(height): \(worst):1")
    }
}

/// The panel is sized before the popover settles. A strip that overflows
/// must not grow afterwards, which cut the arrow off when a mouse was
/// connected, as GitHub's Macs behave.
@Test(arguments: [PopoverLayout.minimumWidth, PopoverLayout.defaultWidth])
@MainActor func thePopoverKeepsItsMeasuredHeight(width: CGFloat) async throws {
    let fixture = try await GalleryFixture(state: .connected, theme: .ringStats)
    defer { fixture.release() }
    let hosting = NSHostingView(rootView: MenuPopoverShell(geometry: PopoverGeometryModel()) {
        MenuPopoverView(showConnection: {}).environmentObject(fixture.model)
    }
    .defaultAppStorage(fixture.defaults)
    .frame(width: width))
    let measured = hosting.fittingSize.height
    hosting.frame = CGRect(x: 0, y: 0, width: width, height: measured)
    let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    defer { window.close() }
    hosting.layoutSubtreeIfNeeded()
    for _ in 0..<5 { _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.02)) }
    #expect(hosting.fittingSize.height == measured)
}
