import SwiftUI

/// Traces only the visible outer perimeter of `NotchShape` (right ear → right → bottom → left → left ear)
/// WITHOUT the top horizontal edge touching the MacBook screen bezel, so strokes & blurs never leak at the top.
nonisolated struct NotchOpenOutlineShape: Shape {
    var shape: NotchShape
    var inset: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let rawEarR = max(0, min(shape.concaveTopEarRadius, rect.width / 4, rect.height / 2))
        let rawTopR = max(0, min(shape.topCornerRadius - inset, min(rect.width, rect.height) / 2))
        let earR = (rawEarR > 0 && rawTopR > 0) ? max(0, rawEarR - rawTopR) : rawEarR
        guard earR > 0.05 else {
            return shape.inset(by: inset).path(in: rect)
        }

        let baseMargin = shape.horizontalMargin ?? earR
        let xLeft = rect.minX + baseMargin + inset
        let xRight = rect.maxX - baseMargin - inset
        let yTop = rect.minY
        let yBottom = max(yTop, rect.maxY - inset)
        let bodyWidth = max(0, xRight - xLeft)
        let clampedEarR = min(earR, baseMargin + inset, rect.height / 2)
        let botR = max(0, min(shape.bottomCornerRadius - inset, bodyWidth / 2, (yBottom - yTop) / 2))

        var path = Path()
        // Start at top-right ear tip (no top horizontal edge!)
        path.move(to: CGPoint(x: xRight + clampedEarR, y: yTop))
        path.addQuadCurve(
            to: CGPoint(x: xRight, y: yTop + clampedEarR),
            control: CGPoint(x: xRight, y: yTop)
        )
        path.addLine(to: CGPoint(x: xRight, y: yBottom - botR))
        path.addQuadCurve(
            to: CGPoint(x: xRight - botR, y: yBottom),
            control: CGPoint(x: xRight, y: yBottom)
        )
        path.addLine(to: CGPoint(x: xLeft + botR, y: yBottom))
        path.addQuadCurve(
            to: CGPoint(x: xLeft, y: yBottom - botR),
            control: CGPoint(x: xLeft, y: yBottom)
        )
        path.addLine(to: CGPoint(x: xLeft, y: yTop + clampedEarR))
        path.addQuadCurve(
            to: CGPoint(x: xLeft - clampedEarR, y: yTop),
            control: CGPoint(x: xLeft, y: yTop)
        )
        return path
    }
}

struct OrbitGlowBorderView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees((t * 110.0).truncatingRemainder(dividingBy: 360.0))
            let gradient = AngularGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.45), location: 0.06),
                    .init(color: color, location: 0.22),
                    .init(color: .white, location: 0.26),
                    .init(color: .clear, location: 0.31),
                    .init(color: .clear, location: 0.56),
                    .init(color: color, location: 0.65),
                    .init(color: .clear, location: 0.73),
                    .init(color: .clear, location: 1.0)
                ],
                center: .center,
                angle: angle
            )
            ZStack {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                        .blur(radius: 7)
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .blur(radius: 2.5)
                } else {
                    shape.stroke(gradient, lineWidth: 10).blur(radius: 7)
                    shape.stroke(gradient, lineWidth: 5).blur(radius: 2.5)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

struct OrbitGlowBorderStrokeView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape, inset: 0.9)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees((t * 110.0).truncatingRemainder(dividingBy: 360.0))
            let gradient = AngularGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.35), location: 0.06),
                    .init(color: color, location: 0.22),
                    .init(color: .white, location: 0.26),
                    .init(color: .clear, location: 0.31),
                    .init(color: .clear, location: 0.56),
                    .init(color: color.opacity(0.9), location: 0.65),
                    .init(color: .clear, location: 0.73),
                    .init(color: .clear, location: 1.0)
                ],
                center: .center,
                angle: angle
            )
            Group {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                } else {
                    shape.strokeBorder(gradient, lineWidth: 1.8)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

struct ShimmerGlowBorderView: View {
    let shape: NotchShape
    let color: Color
    let maskTopEdge: Bool

    var body: some View {
        let outline = NotchOpenOutlineShape(shape: shape)
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let phase = (t * 0.55).truncatingRemainder(dividingBy: 1.0)
            let centerX = 1.4 - phase * 1.8
            let gradient = LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: color.opacity(0.65), location: 0.25),
                    .init(color: color, location: 0.50),
                    .init(color: color.opacity(0.65), location: 0.75),
                    .init(color: .clear, location: 1.0)
                ],
                startPoint: UnitPoint(x: centerX - 0.38, y: 0.5),
                endPoint: UnitPoint(x: centerX + 0.38, y: 0.5)
            )
            ZStack {
                if maskTopEdge {
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                        .blur(radius: 7)
                    outline.stroke(gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                        .blur(radius: 2.5)
                } else {
                    shape.stroke(gradient, lineWidth: 10).blur(radius: 7)
                    shape.stroke(gradient, lineWidth: 5).blur(radius: 2.5)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

nonisolated struct NotchShape: InsettableShape {
    var topCornerRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var concaveTopEarRadius: CGFloat = 0
    /// Optional fixed horizontal ear margin so the main body width stays 100% constant
    /// (zero horizontal swell/bounce) while morphing between Classic, Micro, and Capsule.
    var horizontalMargin: CGFloat? = nil
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(topCornerRadius, AnimatablePair(bottomCornerRadius, concaveTopEarRadius)) }
        set {
            topCornerRadius = newValue.first
            bottomCornerRadius = newValue.second.first
            concaveTopEarRadius = newValue.second.second
        }
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var shape = self
        shape.insetAmount += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        let rawEarR = max(0, min(concaveTopEarRadius, rect.width / 4, rect.height / 2))
        let rawTopR = max(0, min(topCornerRadius - insetAmount, min(rect.width, rect.height) / 2))
        // Keep concave ears and convex top rounding mutually exclusive through a smooth zero-crossing:
        // when transitioning Classic/Micro ↔ Capsule, ears flatten to 0 before top rounding expands (and vice versa).
        let earR = (rawEarR > 0 && rawTopR > 0) ? max(0, rawEarR - rawTopR) : rawEarR
        let topR = (rawEarR > 0 && rawTopR > 0) ? max(0, rawTopR - rawEarR) : rawTopR

        let baseMargin = horizontalMargin ?? earR
        let xLeft = rect.minX + baseMargin + insetAmount
        let xRight = rect.maxX - baseMargin - insetAmount
        let yTop = rect.minY + insetAmount
        let yBottom = max(yTop, rect.maxY - insetAmount)
        let bodyWidth = max(0, xRight - xLeft)
        let bodyHeight = max(0, yBottom - yTop)
        let botR = max(0, min(bottomCornerRadius - insetAmount, bodyWidth / 2, bodyHeight / 2))

        // Unified continuous morph: concave ears (`earR > 0`) smoothly collapse to flat corners
        // before convex top rounding (`topR > 0`) expands, keeping `xLeft` and `xRight` invariant.
        if earR > 0.05 {
            let clampedEarR = min(earR, baseMargin + insetAmount, bodyHeight / 2)
            var path = Path()
            path.move(to: CGPoint(x: xLeft - clampedEarR, y: yTop))
            path.addLine(to: CGPoint(x: xRight + clampedEarR, y: yTop))
            path.addQuadCurve(
                to: CGPoint(x: xRight, y: yTop + clampedEarR),
                control: CGPoint(x: xRight, y: yTop)
            )
            path.addLine(to: CGPoint(x: xRight, y: yBottom - botR))
            path.addQuadCurve(
                to: CGPoint(x: xRight - botR, y: yBottom),
                control: CGPoint(x: xRight, y: yBottom)
            )
            path.addLine(to: CGPoint(x: xLeft + botR, y: yBottom))
            path.addQuadCurve(
                to: CGPoint(x: xLeft, y: yBottom - botR),
                control: CGPoint(x: xLeft, y: yBottom)
            )
            path.addLine(to: CGPoint(x: xLeft, y: yTop + clampedEarR))
            path.addQuadCurve(
                to: CGPoint(x: xLeft - clampedEarR, y: yTop),
                control: CGPoint(x: xLeft, y: yTop)
            )
            path.closeSubpath()
            return path
        }

        let clampedTopR = max(0, min(topR, bodyWidth / 2, bodyHeight / 2))
        var path = Path()
        path.move(to: CGPoint(x: xLeft + clampedTopR, y: yTop))
        path.addLine(to: CGPoint(x: xRight - clampedTopR, y: yTop))
        path.addQuadCurve(
            to: CGPoint(x: xRight, y: yTop + clampedTopR),
            control: CGPoint(x: xRight, y: yTop)
        )
        path.addLine(to: CGPoint(x: xRight, y: yBottom - botR))
        path.addQuadCurve(
            to: CGPoint(x: xRight - botR, y: yBottom),
            control: CGPoint(x: xRight, y: yBottom)
        )
        path.addLine(to: CGPoint(x: xLeft + botR, y: yBottom))
        path.addQuadCurve(
            to: CGPoint(x: xLeft, y: yBottom - botR),
            control: CGPoint(x: xLeft, y: yBottom)
        )
        path.addLine(to: CGPoint(x: xLeft, y: yTop + clampedTopR))
        path.addQuadCurve(
            to: CGPoint(x: xLeft + clampedTopR, y: yTop),
            control: CGPoint(x: xLeft, y: yTop)
        )
        path.closeSubpath()
        return path
    }
}
