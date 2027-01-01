import AppKit
import CoreImage
import IOSurface
import SwiftUI

/// Pastel marbled foil, like the examples in "Creating Holographic Effects in
/// CSS" (OpenReplay): domain-warped noise mapped through a repeating ramp of
/// pink, butter yellow, pale cyan, lavender, and mint. It is rendered once by
/// `scripts/assets/holographic_marble.swift` (2400 x 1200, seed 21) and bundled,
/// so it costs nothing at rest and stays sharp at every popover size.
///
/// Under the pointer the foil twists up to three degrees toward the side the
/// pointer is on and pinches in at the pointer, like pressing on foil. Only
/// the background moves; text and gauges stay still. Reduce Motion keeps it
/// flat.
struct HolographicBackground: View {
    /// Lets the state gallery supply the image, which lives in the app's
    /// compiled asset catalog and is not visible to the test process.
    @MainActor static var imageOverride: NSImage?

    /// The pointer in this view's coordinates, or nil when it is elsewhere.
    var hover: CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.popoverIsPresented) private var isPresented
    @StateObject private var distorter = HolographicDistorter()

    private var image: NSImage? {
        Self.imageOverride ?? NSImage(named: "HolographicMarble")
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let canvas = HolographicMotion.canvasSize(for: size)
            let pointer = reduceMotion ? nil : hover
            let twist = pointer.map { HolographicMotion.twist(at: $0, in: size) } ?? 0
            Group {
                if distorter.isPinching {
                    PinchedFoil(distorter: distorter)
                } else if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: canvas.width, height: canvas.height)
            .rotationEffect(.degrees(twist))
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: twist)
            .frame(width: size.width, height: size.height)
            .clipped()
            .onChange(of: isPresented) { _, presented in
                if !presented { distorter.release() }
            }
            .onChange(of: pointer) { _, point in
                distorter.update(
                    source: image,
                    pointer: point.map { HolographicMotion.canvasPoint(for: $0, in: size, twist: twist) },
                    canvas: canvas,
                    scale: displayScale
                )
            }
        }
    }
}

/// The geometry of the hover effect, kept free of rendering so it can be
/// tested.
enum HolographicMotion {
    static let maximumTwist = 3.0
    /// Core Image pinch strength at full effect.
    static let pinchScale = 0.45

    /// Degrees of twist: the pointer's horizontal distance from the center,
    /// up to `maximumTwist` at either edge.
    static func twist(at point: CGPoint, in size: CGSize) -> Double {
        guard size.width > 0 else { return 0 }
        let offset = (point.x - size.width / 2) / (size.width / 2)
        return max(-1, min(1, offset)) * maximumTwist
    }

    /// The canvas the marble is drawn into, just large enough that twisting it
    /// by `maximumTwist` never reveals a corner.
    static func canvasSize(for size: CGSize) -> CGSize {
        let angle = CGFloat(maximumTwist * .pi / 180)
        let (w, h) = (size.width, size.height)
        guard w > 0, h > 0 else { return size }
        // The bounding box of the popover rotated by the maximum twist. The
        // marble fills it, so at rest it is barely larger than the popover.
        return CGSize(width: w * cos(angle) + h * sin(angle), height: w * sin(angle) + h * cos(angle))
    }

    /// Maps the pointer from the popover into the enlarged, twisted canvas, so
    /// the pinch lands under the pointer.
    static func canvasPoint(for point: CGPoint, in size: CGSize, twist: Double) -> CGPoint {
        let canvas = canvasSize(for: size)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let angle = CGFloat(-twist * .pi / 180)
        let dx = point.x - center.x, dy = point.y - center.y
        let unrotated = CGPoint(
            x: dx * cos(angle) - dy * sin(angle),
            y: dx * sin(angle) + dy * cos(angle)
        )
        return CGPoint(x: unrotated.x + canvas.width / 2, y: unrotated.y + canvas.height / 2)
    }
}

/// Shows the distorter's current frame. The frame is a GPU surface handed
/// straight to the layer: as a SwiftUI image it was read back to the CPU,
/// color converted there, and uploaded again for every pointer move.
private struct PinchedFoil: NSViewRepresentable {
    let distorter: HolographicDistorter

    func makeNSView(context: Context) -> NSView {
        let view = FoilView()
        view.wantsLayer = true
        view.layer?.contentsGravity = .resize
        distorter.attach(view.layer)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    /// Decoration only: clicks go to the content above it.
    private final class FoilView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { false }
    }
}

/// Renders the pinched marble with Core Image on the GPU. It keeps one
/// context, renders at most one frame per run-loop turn, and eases the pinch
/// out when the pointer leaves.
@MainActor
final class HolographicDistorter: ObservableObject {
    /// Whether the pinched foil replaces the still marble.
    @Published private(set) var isPinching = false

    private static let context = CIContext(options: [.cacheIntermediates: false])
    private var base: (source: ObjectIdentifier, image: CIImage)?
    private var lastPointer: CGPoint?
    private var fade: Task<Void, Never>?
    private weak var layer: CALayer?
    /// The frames in rotation, so none is redrawn while it is on screen.
    private(set) var surfaces: [IOSurface] = []
    private static let maximumSurfaces = 4
    private(set) var current: IOSurface?

    func attach(_ layer: CALayer?) {
        self.layer = layer
        layer?.contents = current
    }

    func update(source: NSImage?, pointer: CGPoint?, canvas: CGSize, scale: CGFloat) {
        guard let source, canvas.width > 0, canvas.height > 0 else { return }
        fade?.cancel()
        if let pointer {
            lastPointer = pointer
            show(source: source, pointer: pointer, strength: 1, canvas: canvas, scale: scale)
            return
        }
        guard let last = lastPointer else { return }
        fade = Task { [weak self] in
            for step in stride(from: 0.8, to: 0.1, by: -0.2) {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, !Task.isCancelled else { return }
                show(source: source, pointer: last, strength: step, canvas: canvas, scale: scale)
            }
            try? await Task.sleep(for: .milliseconds(16))
            guard let self, !Task.isCancelled else { return }
            settle()
        }
    }

    /// Returns to the still marble and frees the frames.
    private func settle() {
        if isPinching { isPinching = false }
        lastPointer = nil
        layer?.contents = nil
        current = nil
        surfaces = []
    }

    /// Also frees the decoded marble, for when the popover closes. Between
    /// hovers it stays, so the foil answers the pointer without a hitch.
    func release() {
        fade?.cancel()
        settle()
        guard base != nil else { return }
        base = nil
        Self.context.clearCaches()
    }

    private func show(source: NSImage, pointer: CGPoint, strength: Double, canvas: CGSize, scale: CGFloat) {
        guard let output = pinched(source: source, pointer: pointer, strength: strength, canvas: canvas, scale: scale),
              let surface = nextSurface(width: Int(output.extent.width), height: Int(output.extent.height)) else { return }
        let destination = CIRenderDestination(ioSurface: surface)
        destination.colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        // Core Image's origin is at the bottom, a surface's at the top.
        destination.isFlipped = true
        do {
            _ = try Self.context.startTask(toRender: output, to: destination).waitUntilCompleted()
        } catch {
            return
        }
        current = surface
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = surface
        CATransaction.commit()
        if !isPinching { isPinching = true }
    }

    private func nextSurface(width: Int, height: Int) -> IOSurface? {
        if let first = surfaces.first, first.width != width || first.height != height { surfaces = [] }
        if let free = surfaces.first(where: { $0 !== current && !$0.isInUse }) { return free }
        // The window server is holding on to every frame. Redraw one that is
        // no longer shown instead of growing without limit.
        if surfaces.count >= Self.maximumSurfaces { return surfaces.first { $0 !== current } }
        guard let surface = IOSurface(properties: [
            .width: width, .height: height, .bytesPerElement: 4, .pixelFormat: kCVPixelFormatType_32BGRA,
        ]) else { return nil }
        if let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, space)
        }
        surfaces.append(surface)
        return surface
    }

    /// The image surrounded on all eight sides by copies mirrored across its
    /// edges, so it continues seamlessly past its bounds.
    static func mirrorPadded(_ image: CIImage) -> CIImage {
        let e = image.extent
        func flip(_ sx: CGFloat, _ sy: CGFloat, _ tx: CGFloat, _ ty: CGFloat) -> CIImage {
            image.transformed(by: CGAffineTransform(a: sx, b: 0, c: 0, d: sy, tx: tx, ty: ty))
        }
        var result = image
        // Each copy overlaps the original by a pixel. The scaled marble's edges
        // fall between pixels, and without the overlap the seam is only
        // partly covered.
        for (sx, tx) in [(CGFloat(1), CGFloat(0)), (-1, 2 * e.minX + 1), (-1, 2 * e.maxX - 1)] {
            for (sy, ty) in [(CGFloat(1), CGFloat(0)), (-1, 2 * e.minY + 1), (-1, 2 * e.maxY - 1)] where sx != 1 || sy != 1 {
                result = result.composited(over: flip(sx, sy, tx, ty))
            }
        }
        return result
    }

    /// One frame as an image, for tests.
    func render(source: NSImage, pointer: CGPoint, strength: Double, canvas: CGSize, scale: CGFloat) -> CGImage? {
        pinched(source: source, pointer: pointer, strength: strength, canvas: canvas, scale: scale)
            .flatMap { Self.context.createCGImage($0, from: $0.extent) }
    }

    private func pinched(source: NSImage, pointer: CGPoint, strength: Double, canvas: CGSize, scale: CGFloat) -> CIImage? {
        let id = ObjectIdentifier(source)
        if base?.source != id {
            guard let cgImage = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            base = (id, CIImage(cgImage: cgImage))
        }
        guard let marble = base?.image else { return nil }
        let pixels = CGSize(width: (canvas.width * scale).rounded(), height: (canvas.height * scale).rounded())
        let fill = max(pixels.width / marble.extent.width, pixels.height / marble.extent.height)
        var placed = marble.transformed(by: CGAffineTransform(scaleX: fill, y: fill))
        placed = placed.transformed(by: CGAffineTransform(
            translationX: (pixels.width - placed.extent.width) / 2 - placed.extent.minX,
            y: (pixels.height - placed.extent.height) / 2 - placed.extent.minY
        ))
        guard let pinch = CIFilter(name: "CIPinchDistortion") else { return nil }
        // The pinch pulls pixels in from around the pointer. Near an edge it
        // would pull in nothing and bend the edge, so surround the marble with
        // mirrored copies of itself for it to draw from.
        pinch.setValue(Self.mirrorPadded(placed), forKey: kCIInputImageKey)
        // Core Image's origin is at the bottom.
        pinch.setValue(CIVector(x: pointer.x * scale, y: pixels.height - pointer.y * scale), forKey: kCIInputCenterKey)
        pinch.setValue(min(pixels.width, pixels.height) * 0.6, forKey: kCIInputRadiusKey)
        pinch.setValue(HolographicMotion.pinchScale * strength, forKey: kCIInputScaleKey)
        let bounds = CGRect(origin: .zero, size: pixels)
        return pinch.outputImage?.cropped(to: bounds)
    }
}
