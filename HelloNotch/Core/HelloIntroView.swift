import AppKit
import QuartzCore
import SwiftUI

/// Exact monoline cursive "hello" strokes converted directly from `assets/hello.svg`
/// (`viewBox="0 0 638 200"`, `stroke-width="14.8883"`).
private enum HelloSVGPath {
    static let viewBox = CGSize(width: 638, height: 200)
    static let baseStrokeWidth: CGFloat = 14.8883

    /// Stroke 1: entry upstroke and tall "h" loop down to baseline.
    static func stroke1(scale: CGFloat, offset: CGPoint) -> CGPath {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offset.x + x * scale, y: offset.y + y * scale)
        }
        let path = CGMutablePath()
        path.move(to: p(8.69141, 166.606))
        path.addCurve(to: p(89.8184, 98.0823), control1: p(36.2386, 151.292), control2: p(61.3402, 131.601))
        path.addCurve(to: p(120.121, 31.0553), control1: p(109.203, 75.2016), control2: p(119.625, 49.0755))
        path.addCurve(to: p(101.759, 7.49156), control1: p(120.369, 17.6563), control2: p(113.836, 7.49156))
        path.addCurve(to: p(74.7114, 40.9891), control1: p(88.3591, 7.49156), control2: p(79.9224, 17.6563))
        path.addCurve(to: p(54.1159, 190.409), control1: p(69.0042, 66.632), control2: p(64.7859, 96.0563))
        return path
    }

    /// Stroke 2: "h" arch flowing continuously through "e", "l", "l", "o", and exit flick.
    static func stroke2(scale: CGFloat, offset: CGPoint) -> CGPath {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: offset.x + x * scale, y: offset.y + y * scale)
        }
        let path = CGMutablePath()
        path.move(to: p(55.1621, 181.188))
        path.addCurve(to: p(107.962, 98.1009), control1: p(60.6248, 133.167), control2: p(81.4116, 98.1009))
        path.addCurve(to: p(131.071, 128.87), control1: p(123.843, 98.1009), control2: p(133.936, 110.756))
        path.addCurve(to: p(125.408, 163.113), control1: p(129.457, 139.54), control2: p(127.587, 150.458))
        path.addCurve(to: p(152.122, 191.401), control1: p(122.869, 178.994), control2: p(130.128, 191.401))
        path.addCurve(to: p(237.097, 145.968), control1: p(184.197, 191.401), control2: p(219.189, 173.576))
        path.addCurve(to: p(245.928, 119.937), control1: p(243.198, 136.562), control2: p(245.68, 128.126))
        path.addCurve(to: p(222.851, 93.8826), control1: p(246.176, 105.049), control2: p(237.739, 93.8826))
        path.addCurve(to: p(189.6, 142.518), control1: p(203.992, 93.8826), control2: p(189.6, 115.223))
        path.addCurve(to: p(239.208, 192.394), control1: p(189.6, 171.798), control2: p(205.481, 192.394))
        path.addCurve(to: p(359.198, 75.9115), control1: p(285.065, 192.394), control2: p(335.859, 137.345))
        path.addCurve(to: p(368.26, 31.2042), control1: p(365.788, 58.566), control2: p(368.26, 42.4595))
        path.addCurve(to: p(352.131, 7.61121), control1: p(368.26, 17.8586), control2: p(364.042, 7.61121))
        path.addCurve(to: p(325.828, 30.9658), control1: p(340.469, 7.61121), control2: p(332.776, 16.6671))
        path.addCurve(to: p(309.203, 98.5079), control1: p(317.688, 47.5497), control2: p(311.667, 71.4692))
        path.addCurve(to: p(349.936, 191.401), control1: p(303, 166.354), control2: p(316.895, 191.401))
        path.addCurve(to: p(457.285, 75.7216), control1: p(389.999, 191.401), control2: p(434.542, 135.587))
        path.addCurve(to: p(466.275, 31.2042), control1: p(463.803, 58.566), control2: p(466.275, 42.4595))
        path.addCurve(to: p(450.146, 7.61121), control1: p(466.275, 17.8586), control2: p(462.057, 7.61121))
        path.addCurve(to: p(423.843, 30.9658), control1: p(438.484, 7.61121), control2: p(430.791, 16.6671))
        path.addCurve(to: p(407.218, 98.5079), control1: p(415.703, 47.5497), control2: p(409.682, 71.4692))
        path.addCurve(to: p(444.416, 191.401), control1: p(401.015, 166.354), control2: p(414.91, 191.401))
        path.addCurve(to: p(499.471, 138.455), control1: p(473.874, 191.401), control2: p(489.877, 165.723))
        path.addCurve(to: p(544.935, 94.8751), control1: p(508.955, 111.5), control2: p(520.618, 94.8751))
        path.addCurve(to: p(580.915, 137.803), control1: p(565.034, 94.8751), control2: p(580.915, 109.763))
        path.addCurve(to: p(535.362, 192.394), control1: p(580.915, 168.821), control2: p(560.791, 192.146))
        path.addCurve(to: p(499.774, 147.232), control1: p(512.983, 192.642), control2: p(498.285, 174.528))
        path.addCurve(to: p(543.943, 94.8751), control1: p(501.511, 116.959), control2: p(519.873, 94.8751))
        path.addCurve(to: p(578.682, 107.778), control1: p(557.838, 94.8751), control2: p(569.51, 101.052))
        path.addCurve(to: p(630.047, 96.7716), control1: p(603.549, 125.919), control2: p(622.709, 114.709))
        return path
    }
}

private final class HelloShapeCanvasView: NSView {
    private let stroke1Layer = CAShapeLayer()
    private let stroke2Layer = CAShapeLayer()
    private var hasStartedAnimation = false
    private var finishTask: Task<Void, Never>?

    var onFinish: (() -> Void)?
    var isDark: Bool = true {
        didSet {
            if isDark != oldValue {
                applyStrokeAppearance()
            }
        }
    }

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        for shape in [stroke1Layer, stroke2Layer] {
            shape.fillColor = nil
            shape.lineCap = .round
            shape.lineJoin = .round
            shape.strokeStart = 0
            shape.strokeEnd = 0
            shape.shadowOpacity = 0.16
            shape.shadowRadius = 1.4
            shape.shadowOffset = .zero
            layer?.addSublayer(shape)
        }
        applyStrokeAppearance()
    }

    private func applyStrokeAppearance() {
        let ink = isDark
            ? NSColor.white.withAlphaComponent(0.98)
            : NSColor.black.withAlphaComponent(0.88)
        for shape in [stroke1Layer, stroke2Layer] {
            shape.strokeColor = ink.cgColor
            shape.shadowColor = ink.cgColor
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        finishTask?.cancel()
    }

    override func layout() {
        super.layout()
        guard bounds.width > 0, bounds.height > 0 else { return }

        let vb = HelloSVGPath.viewBox
        let scale = min(bounds.width / vb.width, bounds.height / vb.height)
        let scaledW = vb.width * scale
        let scaledH = vb.height * scale
        let offset = CGPoint(x: (bounds.width - scaledW) / 2, y: (bounds.height - scaledH) / 2)
        let lineWidth = HelloSVGPath.baseStrokeWidth * scale

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        stroke1Layer.frame = bounds
        stroke1Layer.lineWidth = lineWidth
        stroke1Layer.path = HelloSVGPath.stroke1(scale: scale, offset: offset)

        stroke2Layer.frame = bounds
        stroke2Layer.lineWidth = lineWidth
        stroke2Layer.path = HelloSVGPath.stroke2(scale: scale, offset: offset)
        CATransaction.commit()

        startAnimationIfNeeded()
    }

    private func startAnimationIfNeeded() {
        guard !hasStartedAnimation, let layer else { return }
        hasStartedAnimation = true

        let now = layer.convertTime(CACurrentMediaTime(), from: nil)
        let stroke1Duration: CFTimeInterval = 0.44
        let penLiftGap: CFTimeInterval = 0.03
        let stroke2Duration: CFTimeInterval = 1.38
        let holdDuration: CFTimeInterval = 0.65
        let fadeDuration: CFTimeInterval = 0.34

        let anim1 = CABasicAnimation(keyPath: "strokeEnd")
        anim1.fromValue = 0
        anim1.toValue = 1
        anim1.duration = stroke1Duration
        anim1.beginTime = now
        anim1.timingFunction = CAMediaTimingFunction(controlPoints: 0.42, 0.0, 0.45, 1.0)
        anim1.fillMode = .forwards
        anim1.isRemovedOnCompletion = false
        stroke1Layer.add(anim1, forKey: "drawStroke1")

        let anim2 = CABasicAnimation(keyPath: "strokeEnd")
        anim2.fromValue = 0
        anim2.toValue = 1
        anim2.duration = stroke2Duration
        anim2.beginTime = now + stroke1Duration + penLiftGap
        anim2.timingFunction = CAMediaTimingFunction(controlPoints: 0.36, 0.0, 0.24, 1.0)
        anim2.fillMode = .forwards
        anim2.isRemovedOnCompletion = false
        stroke2Layer.add(anim2, forKey: "drawStroke2")

        let totalDrawTime = stroke1Duration + penLiftGap + stroke2Duration
        finishTask = Task { @MainActor [weak self] in
            let holdMs = Int((totalDrawTime + holdDuration) * 1000)
            try? await Task.sleep(for: .milliseconds(holdMs))
            guard !Task.isCancelled, let self, let rootLayer = self.layer else { return }

            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1.0
            fade.toValue = 0.0
            fade.duration = fadeDuration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            rootLayer.add(fade, forKey: "fadeOut")

            try? await Task.sleep(for: .milliseconds(Int((fadeDuration + 0.02) * 1000)))
            guard !Task.isCancelled else { return }
            self.onFinish?()
        }
    }
}

private struct HelloShapeLayerView: NSViewRepresentable {
    let isDark: Bool
    let onFinish: () -> Void

    func makeNSView(context: Context) -> HelloShapeCanvasView {
        let view = HelloShapeCanvasView()
        view.isDark = isDark
        view.onFinish = onFinish
        return view
    }

    func updateNSView(_ nsView: HelloShapeCanvasView, context: Context) {
        nsView.isDark = isDark
        nsView.onFinish = onFinish
    }
}

struct HelloIntroView: View {
    var isDark: Bool = true
    let onFinish: () -> Void

    var body: some View {
        HelloShapeLayerView(isDark: isDark, onFinish: onFinish)
            .frame(width: 118, height: 37)
    }
}
