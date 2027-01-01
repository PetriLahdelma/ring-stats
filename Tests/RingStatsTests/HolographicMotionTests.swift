import AppKit
import Foundation
import SwiftUI
import Testing
@testable import RingStats

/// The Holographic hover twist and pinch.
@MainActor
struct HolographicMotionTests {
    private let size = CGSize(width: 840, height: 260)

    @Test func twistFollowsThePointerUpToThreeDegrees() {
        #expect(HolographicMotion.twist(at: CGPoint(x: 420, y: 100), in: size) == 0)
        #expect(HolographicMotion.twist(at: CGPoint(x: 840, y: 100), in: size) == 3)
        #expect(HolographicMotion.twist(at: CGPoint(x: 0, y: 100), in: size) == -3)
        #expect(HolographicMotion.twist(at: CGPoint(x: 630, y: 100), in: size) == 1.5)
        #expect(HolographicMotion.twist(at: CGPoint(x: 2000, y: 100), in: size) == 3)
    }

    /// Every corner of the popover, rotated by the maximum twist, stays inside
    /// the enlarged canvas, so no edge of the marble ever shows.
    @Test(arguments: [CGSize(width: 840, height: 260), CGSize(width: 420, height: 300), CGSize(width: 680, height: 600)])
    func twistedCanvasAlwaysCoversThePopover(size: CGSize) {
        let canvas = HolographicMotion.canvasSize(for: size)
        for sign in [-1.0, 1.0] {
            let angle = CGFloat(sign * HolographicMotion.maximumTwist * .pi / 180)
            for corner in [CGPoint(x: -1, y: -1), CGPoint(x: 1, y: -1), CGPoint(x: -1, y: 1), CGPoint(x: 1, y: 1)] {
                let x = corner.x * size.width / 2, y = corner.y * size.height / 2
                let rx = x * cos(angle) - y * sin(angle), ry = x * sin(angle) + y * cos(angle)
                #expect(abs(rx) <= canvas.width / 2 + 0.001, "\(size) \(sign)")
                #expect(abs(ry) <= canvas.height / 2 + 0.001, "\(size) \(sign)")
            }
        }
    }

    @Test func pointerMapsIntoTheCanvasThroughTheTwist() {
        let canvas = HolographicMotion.canvasSize(for: size)
        let center = HolographicMotion.canvasPoint(for: CGPoint(x: 420, y: 130), in: size, twist: 3)
        #expect(abs(center.x - canvas.width / 2) < 0.001 && abs(center.y - canvas.height / 2) < 0.001)
        let flat = HolographicMotion.canvasPoint(for: CGPoint(x: 700, y: 60), in: size, twist: 0)
        #expect(abs(flat.x - (700 + (canvas.width - 840) / 2)) < 0.001)
        let twisted = HolographicMotion.canvasPoint(for: CGPoint(x: 700, y: 60), in: size, twist: 3)
        #expect(twisted != flat)
    }

    /// A pinch at the very edge must not pull the edge inward and leave it
    /// empty: every pixel along each side stays fully opaque.
    @Test(arguments: [CGPoint(x: 2, y: 130), CGPoint(x: 838, y: 20), CGPoint(x: 420, y: 258)])
    func pinchNearAnEdgeKeepsTheEdgeFilled(pointer: CGPoint) throws {
        let source = try #require(NSImage(contentsOf: Self.marbleURL))
        let canvas = HolographicMotion.canvasSize(for: size)
        let point = HolographicMotion.canvasPoint(for: pointer, in: size, twist: 0)
        let image = try #require(HolographicDistorter().render(source: source, pointer: point, strength: 1, canvas: canvas, scale: 1))
        let width = image.width, height = image.height
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try #require(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
        var transparent = 0
        for y in 0..<height {
            for x in [0, 1, width - 2, width - 1] where pixels[(y * width + x) * 4 + 3] < 255 { transparent += 1 }
        }
        for x in 0..<width {
            for y in [0, 1, height - 2, height - 1] where pixels[(y * width + x) * 4 + 3] < 255 { transparent += 1 }
        }
        #expect(transparent == 0, "\(transparent) edge pixels are not opaque for a pinch at \(pointer)")
    }

    private static let marbleURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Sources/RingStats/Resources/Assets.xcassets/HolographicMarble.imageset/HolographicMarble.jpg")

    @Test func distorterRendersTheCanvasAtDisplayScale() throws {
        let marble = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/RingStats/Resources/Assets.xcassets/HolographicMarble.imageset/HolographicMarble.jpg")
        let source = try #require(NSImage(contentsOf: marble))
        let canvas = HolographicMotion.canvasSize(for: size)
        let image = try #require(HolographicDistorter().render(
            source: source, pointer: CGPoint(x: 600, y: 90), strength: 1, canvas: canvas, scale: 2
        ))
        #expect(image.width == Int((canvas.width * 2).rounded()))
        #expect(image.height == Int((canvas.height * 2).rounded()))
    }

    /// What the popover shows is the surface, not the image the other tests
    /// read: it must be the same picture, the same way up.
    @Test func surfaceShowsTheSamePictureAsTheImage() throws {
        let source = try #require(NSImage(contentsOf: Self.marbleURL))
        let canvas = HolographicMotion.canvasSize(for: size)
        let pointer = CGPoint(x: 600, y: 90)
        let distorter = HolographicDistorter()
        let image = try #require(distorter.render(source: source, pointer: pointer, strength: 1, canvas: canvas, scale: 1))
        distorter.update(source: source, pointer: pointer, canvas: canvas, scale: 1)
        #expect(distorter.isPinching)
        let surface = try #require(distorter.current)
        let width = surface.width, height = surface.height
        #expect(width == image.width && height == image.height)

        // The surface's layout: BGRA, top row first.
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let expected = try #require(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        let shown = surface.baseAddress.assumingMemoryBound(to: UInt8.self)
        var largest = 0
        for y in 0..<height {
            for byte in 0..<(width * 4) {
                largest = max(largest, abs(Int(shown[y * surface.bytesPerRow + byte]) - Int(expected[y * width * 4 + byte])))
            }
        }
        #expect(largest <= 3, "differs by up to \(largest) of 255")
    }

    @Test func framesAreReusedAndFreedWhenThePopoverCloses() throws {
        let source = try #require(NSImage(contentsOf: Self.marbleURL))
        let canvas = HolographicMotion.canvasSize(for: size)
        let distorter = HolographicDistorter()
        for x in stride(from: 100.0, to: 700, by: 50) {
            distorter.update(source: source, pointer: CGPoint(x: x, y: 90), canvas: canvas, scale: 1)
        }
        #expect((1...4).contains(distorter.surfaces.count))
        distorter.release()
        #expect(!distorter.isPinching)
        #expect(distorter.surfaces.isEmpty)
        #expect(distorter.current == nil)
    }

    /// The pinched foil is an AppKit view behind the content. While it is
    /// shown, a click must still reach the control above it. The pointer
    /// position is supplied, because SwiftUI's hover ignores made-up events.
    @Test func clicksReachTheContentWhileTheFoilIsShown() async throws {
        let marble = try #require(NSImage(contentsOf: Self.marbleURL))
        let previous = HolographicBackground.imageOverride
        HolographicBackground.imageOverride = marble
        defer { HolographicBackground.imageOverride = previous }
        let suite = "foil-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(AppTheme.holographic.rawValue, forKey: AppTheme.storageKey)

        var clicks = 0
        func shell(_ hover: CGPoint?) -> some View {
            MenuPopoverShell(geometry: PopoverGeometryModel(), previewHover: hover) {
                Button { clicks += 1 } label: {
                    Color.black.opacity(0.01).frame(width: 600, height: 200).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .defaultAppStorage(defaults)
            .frame(width: 600)
        }
        let hosting = NSHostingView(rootView: shell(nil))
        hosting.frame = CGRect(origin: .zero, size: CGSize(width: 600, height: hosting.fittingSize.height))
        let window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderFrontRegardless()
        defer { window.close() }

        func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
            ))
        }
        func foilIsShown(_ view: NSView) -> Bool {
            String(describing: type(of: view)).contains("FoilView") || view.subviews.contains(where: foilIsShown)
        }
        func waitUntil(_ condition: () -> Bool) async throws {
            for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(20)) }
        }
        try await Task.sleep(for: .milliseconds(100))
        #expect(!foilIsShown(hosting))

        let inside = CGPoint(x: 400, y: 90)
        hosting.rootView = shell(inside)
        try await waitUntil { foilIsShown(hosting) }
        #expect(foilIsShown(hosting))

        window.sendEvent(try event(.leftMouseDown, inside))
        window.sendEvent(try event(.leftMouseUp, inside))
        try await waitUntil { clicks == 1 }
        #expect(clicks == 1)
        #expect(foilIsShown(hosting))

        hosting.rootView = shell(nil)
        try await waitUntil { !foilIsShown(hosting) }
        #expect(!foilIsShown(hosting))
    }
}
