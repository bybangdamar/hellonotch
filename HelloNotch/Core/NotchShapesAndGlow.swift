import SwiftUI

/// Traces only the visible outer perimeter of `NotchShape` (right ear → right → bottom → left → left ear)
/// WITHOUT the top horizontal edge touching the MacBook screen bezel, so strokes & blurs never leak at the top.
struct NotchOpenOutlineShape: Shape {
    let shape: NotchShape
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let earR = max(0, min(shape.concaveTopEarRadius, rect.width / 4, rect.height / 2))
        guard earR > 0 else {
            return shape.inset(by: inset).path(in: rect)
        }

        let r = CGRect(
            x: rect.minX + inset,
            y: rect.minY,
            width: max(0, rect.width - inset * 2),
            height: max(0, rect.height - inset)
        )
        let botR = max(0, min(shape.bottomCornerRadius - inset, (r.width - earR * 2) / 2, r.height / 2))

        var path = Path()
        // Start at top-right ear tip (no top horizontal edge!)
        path.move(to: CGPoint(x: r.maxX, y: r.minY))
        path.addQuadCurve(
            to: CGPoint(x: r.maxX - earR, y: r.minY + earR),
            control: CGPoint(x: r.maxX - earR, y: r.minY)
        )
        path.addLine(to: CGPoint(x: r.maxX - earR, y: r.maxY - botR))
        path.addQuadCurve(
            to: CGPoint(x: r.maxX - earR - botR, y: r.maxY),
            control: CGPoint(x: r.maxX - earR, y: r.maxY)
        )
        path.addLine(to: CGPoint(x: r.minX + earR + botR, y: r.maxY))
        path.addQuadCurve(
            to: CGPoint(x: r.minX + earR, y: r.maxY - botR),
            control: CGPoint(x: r.minX + earR, y: r.maxY)
        )
        path.addLine(to: CGPoint(x: r.minX + earR, y: r.minY + earR))
        path.addQuadCurve(
            to: CGPoint(x: r.minX, y: r.minY),
            control: CGPoint(x: r.minX + earR, y: r.minY)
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
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let earR = max(0, min(concaveTopEarRadius, insetRect.width / 4, insetRect.height / 2))
        let botR = max(0, min(bottomCornerRadius - insetAmount, (insetRect.width - earR * 2) / 2, insetRect.height / 2))

        if earR > 0 {
            var path = Path()
            // Top-left concave ear flaring smoothly from top bezel downward
            path.move(to: CGPoint(x: insetRect.minX, y: insetRect.minY))
            path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.minY))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.maxX - earR, y: insetRect.minY + earR),
                control: CGPoint(x: insetRect.maxX - earR, y: insetRect.minY)
            )
            path.addLine(to: CGPoint(x: insetRect.maxX - earR, y: insetRect.maxY - botR))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.maxX - earR - botR, y: insetRect.maxY),
                control: CGPoint(x: insetRect.maxX - earR, y: insetRect.maxY)
            )
            path.addLine(to: CGPoint(x: insetRect.minX + earR + botR, y: insetRect.maxY))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.minX + earR, y: insetRect.maxY - botR),
                control: CGPoint(x: insetRect.minX + earR, y: insetRect.maxY)
            )
            path.addLine(to: CGPoint(x: insetRect.minX + earR, y: insetRect.minY + earR))
            path.addQuadCurve(
                to: CGPoint(x: insetRect.minX, y: insetRect.minY),
                control: CGPoint(x: insetRect.minX + earR, y: insetRect.minY)
            )
            path.closeSubpath()
            return path
        }

        let topR = max(0, min(topCornerRadius - insetAmount, min(insetRect.width, insetRect.height) / 2))

        var path = Path()
        path.move(to: CGPoint(x: insetRect.minX + topR, y: insetRect.minY))
        path.addLine(to: CGPoint(x: insetRect.maxX - topR, y: insetRect.minY))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.maxX, y: insetRect.minY + topR),
            control: CGPoint(x: insetRect.maxX, y: insetRect.minY)
        )
        path.addLine(to: CGPoint(x: insetRect.maxX, y: insetRect.maxY - botR))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.maxX - botR, y: insetRect.maxY),
            control: CGPoint(x: insetRect.maxX, y: insetRect.maxY)
        )
        path.addLine(to: CGPoint(x: insetRect.minX + botR, y: insetRect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.minX, y: insetRect.maxY - botR),
            control: CGPoint(x: insetRect.minX, y: insetRect.maxY)
        )
        path.addLine(to: CGPoint(x: insetRect.minX, y: insetRect.minY + topR))
        path.addQuadCurve(
            to: CGPoint(x: insetRect.minX + topR, y: insetRect.minY),
            control: CGPoint(x: insetRect.minX, y: insetRect.minY)
        )
        path.closeSubpath()
        return path
    }
}
