import SwiftUI

// MARK: - Playwrite South Africa ("hello-playwrite-za.svg") Centerline Geometry & Pacing

/// Smooth stroke-by-stroke handwriting animation of "hello" traced directly from the
/// Playwrite South Africa wordmark (`assets/hello-playwrite-za.svg`, SIL Open Font License 1.1;
/// see `THIRD_PARTY_LICENSES/Playwrite_ZA_OFL.txt`).
private enum HelloPlaywriteCurves {
    /// Tight bounding box of the Playwrite ZA wordmark including its 83-unit stroke width.
    static let designBounds = CGRect(x: 48.0, y: 172.0, width: 2950.0, height: 1190.0)
    /// Matches Playwrite ZA's uniform rounded monoline stroke width (~83 design units).
    static let baseStrokeWidth: CGFloat = 83.0

    struct CubicSegment {
        let p0: CGPoint
        let c1: CGPoint
        let c2: CGPoint
        let p3: CGPoint
    }

    struct StrokeSpec {
        let segments: [CubicSegment]
        let prePauseWeight: Double
    }

    struct CurveSample {
        let point: CGPoint
        let arcLength: CGFloat
        /// Monotonic timing coordinate incorporating curvature-aware handwriting velocity.
        let timeOffset: Double
    }

    struct BakedStroke {
        let samples: [CurveSample]
        let startTime: Double
        let endTime: Double
        let totalArcLength: CGFloat
    }

    struct BakedWordmark {
        let strokes: [BakedStroke]
        let totalTime: Double
    }

    static let wordmark: BakedWordmark = bakeWordmark()

    /// Builds a G2-continuous tilted oval (4 affine-transformed circular arcs)
    /// starting at `startAngle` (radians, counterclockwise on screen) for Playwrite ZA's closed 'o'.
    private static func makeSlantedOval(
        center: CGPoint,
        axisA: CGPoint,
        axisB: CGPoint,
        startAngle: CGFloat,
        sweepAngle: CGFloat
    ) -> [CubicSegment] {
        let quarterCount = 4
        let step = sweepAngle / CGFloat(quarterCount)
        let kappa = (4.0 / 3.0) * tan(step / 4.0)

        func point(at theta: CGFloat) -> CGPoint {
            let c = cos(theta)
            let s = sin(theta)
            return CGPoint(
                x: center.x + c * axisB.x + s * axisA.x,
                y: center.y + c * axisB.y + s * axisA.y
            )
        }

        func derivative(at theta: CGFloat) -> CGPoint {
            let c = cos(theta)
            let s = sin(theta)
            return CGPoint(
                x: -s * axisB.x + c * axisA.x,
                y: -s * axisB.y + c * axisA.y
            )
        }

        var segments: [CubicSegment] = []
        segments.reserveCapacity(quarterCount)

        for i in 0..<quarterCount {
            let t0 = startAngle + CGFloat(i) * step
            let t1 = t0 + step
            let p0 = point(at: t0)
            let p3 = point(at: t1)
            let d0 = derivative(at: t0)
            let d1 = derivative(at: t1)
            let c1 = CGPoint(x: p0.x + kappa * d0.x, y: p0.y + kappa * d0.y)
            let c2 = CGPoint(x: p3.x - kappa * d1.x, y: p3.y - kappa * d1.y)
            segments.append(CubicSegment(p0: p0, c1: c1, c2: c2, p3: p3))
        }
        return segments
    }

    private static let specs: [StrokeSpec] = [
        // 1) 'h' bottom-left entry curve -> tall narrow Playwrite loop -> straight ~10° slanted stem
        StrokeSpec(
            segments: [
                CubicSegment(p0: CGPoint(x: 90, y: 1308), c1: CGPoint(x: 182, y: 1304), c2: CGPoint(x: 268, y: 1210), p3: CGPoint(x: 412, y: 995)),
                CubicSegment(p0: CGPoint(x: 412, y: 995), c1: CGPoint(x: 556, y: 780), c2: CGPoint(x: 712, y: 540), p3: CGPoint(x: 734, y: 345)),
                CubicSegment(p0: CGPoint(x: 734, y: 345), c1: CGPoint(x: 743, y: 265), c2: CGPoint(x: 706, y: 214), p3: CGPoint(x: 648, y: 214)),
                CubicSegment(p0: CGPoint(x: 648, y: 214), c1: CGPoint(x: 588, y: 214), c2: CGPoint(x: 544, y: 267), p3: CGPoint(x: 522, y: 392)),
                CubicSegment(p0: CGPoint(x: 522, y: 392), c1: CGPoint(x: 468, y: 699), c2: CGPoint(x: 413, y: 1007), p3: CGPoint(x: 358, y: 1314))
            ],
            prePauseWeight: 0.0
        ),

        // 2) Continuous cursive flow: 'h' shoulder arch -> wide open 'e' -> twin 'l's -> kiss left wall of 'o'
        StrokeSpec(
            segments: [
                // 'h' shoulder arch & right leg
                CubicSegment(p0: CGPoint(x: 410, y: 1025), c1: CGPoint(x: 470, y: 910), c2: CGPoint(x: 576, y: 777), p3: CGPoint(x: 708, y: 777)),
                CubicSegment(p0: CGPoint(x: 708, y: 777), c1: CGPoint(x: 792, y: 777), c2: CGPoint(x: 834, y: 835), p3: CGPoint(x: 816, y: 945)),
                CubicSegment(p0: CGPoint(x: 816, y: 945), c1: CGPoint(x: 795, y: 1074), c2: CGPoint(x: 752, y: 1314), p3: CGPoint(x: 844, y: 1314)),

                // Sweep diagonally through 'e' crossbar -> open eye -> wide rounded bowl
                CubicSegment(p0: CGPoint(x: 844, y: 1314), c1: CGPoint(x: 964, y: 1314), c2: CGPoint(x: 1145, y: 1222), p3: CGPoint(x: 1282, y: 1098)),
                CubicSegment(p0: CGPoint(x: 1282, y: 1098), c1: CGPoint(x: 1345, y: 1041), c2: CGPoint(x: 1380, y: 962), p3: CGPoint(x: 1376, y: 882)),
                CubicSegment(p0: CGPoint(x: 1376, y: 882), c1: CGPoint(x: 1372, y: 814), c2: CGPoint(x: 1328, y: 778), p3: CGPoint(x: 1268, y: 778)),
                CubicSegment(p0: CGPoint(x: 1268, y: 778), c1: CGPoint(x: 1182, y: 778), c2: CGPoint(x: 1094, y: 882), p3: CGPoint(x: 1088, y: 1068)),
                CubicSegment(p0: CGPoint(x: 1088, y: 1068), c1: CGPoint(x: 1082, y: 1236), c2: CGPoint(x: 1162, y: 1314), p3: CGPoint(x: 1282, y: 1314)),

                // First tall 'l' loop, straight slanted downstroke & baseline turn
                CubicSegment(p0: CGPoint(x: 1282, y: 1314), c1: CGPoint(x: 1442, y: 1314), c2: CGPoint(x: 1628, y: 1175), p3: CGPoint(x: 1782, y: 955)),
                CubicSegment(p0: CGPoint(x: 1782, y: 955), c1: CGPoint(x: 1882, y: 812), c2: CGPoint(x: 2004, y: 565), p3: CGPoint(x: 2010, y: 345)),
                CubicSegment(p0: CGPoint(x: 2010, y: 345), c1: CGPoint(x: 2012, y: 258), c2: CGPoint(x: 1980, y: 214), p3: CGPoint(x: 1928, y: 214)),
                CubicSegment(p0: CGPoint(x: 1928, y: 214), c1: CGPoint(x: 1868, y: 214), c2: CGPoint(x: 1822, y: 272), p3: CGPoint(x: 1798, y: 402)),
                CubicSegment(p0: CGPoint(x: 1798, y: 402), c1: CGPoint(x: 1758, y: 620), c2: CGPoint(x: 1708, y: 892), p3: CGPoint(x: 1660, y: 1152)),
                CubicSegment(p0: CGPoint(x: 1660, y: 1152), c1: CGPoint(x: 1644, y: 1239), c2: CGPoint(x: 1686, y: 1314), p3: CGPoint(x: 1774, y: 1314)),

                // Second tall 'l' loop (+448 twin), straight downstroke & connector to left wall of 'o'
                CubicSegment(p0: CGPoint(x: 1774, y: 1314), c1: CGPoint(x: 1910, y: 1314), c2: CGPoint(x: 2082, y: 1170), p3: CGPoint(x: 2230, y: 950)),
                CubicSegment(p0: CGPoint(x: 2230, y: 950), c1: CGPoint(x: 2328, y: 804), c2: CGPoint(x: 2452, y: 565), p3: CGPoint(x: 2458, y: 345)),
                CubicSegment(p0: CGPoint(x: 2458, y: 345), c1: CGPoint(x: 2460, y: 258), c2: CGPoint(x: 2428, y: 214), p3: CGPoint(x: 2376, y: 214)),
                CubicSegment(p0: CGPoint(x: 2376, y: 214), c1: CGPoint(x: 2316, y: 214), c2: CGPoint(x: 2270, y: 272), p3: CGPoint(x: 2246, y: 402)),
                CubicSegment(p0: CGPoint(x: 2246, y: 402), c1: CGPoint(x: 2206, y: 620), c2: CGPoint(x: 2156, y: 892), p3: CGPoint(x: 2108, y: 1152)),
                CubicSegment(p0: CGPoint(x: 2108, y: 1152), c1: CGPoint(x: 2092, y: 1239), c2: CGPoint(x: 2134, y: 1314), p3: CGPoint(x: 2222, y: 1314)),
                CubicSegment(p0: CGPoint(x: 2222, y: 1314), c1: CGPoint(x: 2342, y: 1314), c2: CGPoint(x: 2452, y: 1236), p3: CGPoint(x: 2502, y: 1106))
            ],
            prePauseWeight: 140.0
        ),

        // 3) Playwrite ZA closed slanted 'o' drawn smoothly counterclockwise from ~1:30 o'clock
        StrokeSpec(
            segments: makeSlantedOval(
                center: CGPoint(x: 2728.0, y: 1049.0),
                axisA: CGPoint(x: 28.0, y: -271.0),
                axisB: CGPoint(x: 228.0, y: -62.0),
                startAngle: .pi / 3.0,
                sweepAngle: 2.0 * .pi
            ),
            prePauseWeight: 210.0
        )
    ]

    // MARK: - Baking & Uniform Arc-Length Resampling

    private static func evalCubic(_ seg: CubicSegment, t: CGFloat) -> CGPoint {
        let u = 1.0 - t
        let uu = u * u
        let tt = t * t
        let x = uu * u * seg.p0.x
              + 3.0 * uu * t * seg.c1.x
              + 3.0 * u * tt * seg.c2.x
              + tt * t * seg.p3.x
        let y = uu * u * seg.p0.y
              + 3.0 * uu * t * seg.c1.y
              + 3.0 * u * tt * seg.c2.y
              + tt * t * seg.p3.y
        return CGPoint(x: x, y: y)
    }

    private static func bakeWordmark() -> BakedWordmark {
        var bakedStrokes: [BakedStroke] = []
        var cursorTime: Double = 0.0

        for spec in specs {
            cursorTime += spec.prePauseWeight
            let strokeStart = cursorTime

            var rawPoints: [CGPoint] = []
            let stepsPerSeg = 40
            for (segIdx, seg) in spec.segments.enumerated() {
                let startStep = segIdx == 0 ? 0 : 1
                for step in startStep...stepsPerSeg {
                    let t = CGFloat(step) / CGFloat(stepsPerSeg)
                    rawPoints.append(evalCubic(seg, t: t))
                }
            }

            var arcCumulative: [CGFloat] = [0]
            for i in 1..<rawPoints.count {
                let d = hypot(rawPoints[i].x - rawPoints[i - 1].x, rawPoints[i].y - rawPoints[i - 1].y)
                arcCumulative.append(arcCumulative[i - 1] + d)
            }
            let totalLen = arcCumulative.last ?? 1.0
            let sampleSpacing: CGFloat = 10.0
            let uniformCount = max(20, Int((totalLen / sampleSpacing).rounded()))

            var uniformPts: [CGPoint] = []
            uniformPts.reserveCapacity(uniformCount + 1)
            var uniformArcs: [CGFloat] = []
            uniformArcs.reserveCapacity(uniformCount + 1)

            var rawIdx = 0
            for k in 0...uniformCount {
                let targetArc = (CGFloat(k) / CGFloat(uniformCount)) * totalLen
                while rawIdx < arcCumulative.count - 2 && arcCumulative[rawIdx + 1] < targetArc {
                    rawIdx += 1
                }
                let a0 = arcCumulative[rawIdx]
                let a1 = arcCumulative[rawIdx + 1]
                let frac = (a1 > a0) ? ((targetArc - a0) / (a1 - a0)) : 0
                let p0 = rawPoints[rawIdx]
                let p1 = rawPoints[rawIdx + 1]
                uniformPts.append(CGPoint(
                    x: p0.x + (p1.x - p0.x) * frac,
                    y: p0.y + (p1.y - p0.y) * frac
                ))
                uniformArcs.append(targetArc)
            }

            var samples: [CurveSample] = []
            samples.reserveCapacity(uniformPts.count)
            var localTime = strokeStart

            for i in 0..<uniformPts.count {
                var curvature: CGFloat = 0
                if i > 0 && i < uniformPts.count - 1 {
                    let prev = uniformPts[i - 1]
                    let curr = uniformPts[i]
                    let next = uniformPts[i + 1]
                    let v1x = curr.x - prev.x
                    let v1y = curr.y - prev.y
                    let v2x = next.x - curr.x
                    let v2y = next.y - curr.y
                    let l1 = max(0.0001, hypot(v1x, v1y))
                    let l2 = max(0.0001, hypot(v2x, v2y))
                    let dotVal = max(-1.0, min(1.0, (v1x * v2x + v1y * v2y) / (l1 * l2)))
                    curvature = acos(dotVal) / max(1.0, (l1 + l2) * 0.5)
                }

                if i > 0 {
                    let ds = Double(uniformArcs[i] - uniformArcs[i - 1])
                    // Slightly slower around tight loop turns, brisk and fluid along straight stems.
                    let slowFactor = 1.0 + min(0.85, Double(curvature) * 52.0)
                    localTime += ds * slowFactor
                }

                samples.append(CurveSample(
                    point: uniformPts[i],
                    arcLength: uniformArcs[i],
                    timeOffset: localTime
                ))
            }

            bakedStrokes.append(BakedStroke(
                samples: samples,
                startTime: strokeStart,
                endTime: localTime,
                totalArcLength: totalLen
            ))
            cursorTime = localTime
        }

        return BakedWordmark(strokes: bakedStrokes, totalTime: max(1.0, cursorTime))
    }

    /// Exact cubic-bezier timing function (matches CoreAnimation CAMediaTimingFunction).
    static func cubicEase(_ t: Double, x1: Double, y1: Double, x2: Double, y2: Double) -> Double {
        let clamped = max(0.0, min(1.0, t))
        if clamped <= 0.0 || clamped >= 1.0 { return clamped }

        func sampleX(_ s: Double) -> Double {
            let u = 1.0 - s
            return 3.0 * u * u * s * x1 + 3.0 * u * s * s * x2 + s * s * s
        }
        func sampleDX(_ s: Double) -> Double {
            let u = 1.0 - s
            return 3.0 * u * u * x1 + 6.0 * u * s * (x2 - x1) + 3.0 * s * s * (1.0 - x2)
        }
        func sampleY(_ s: Double) -> Double {
            let u = 1.0 - s
            return 3.0 * u * u * s * y1 + 3.0 * u * s * s * y2 + s * s * s
        }

        var s = clamped
        for _ in 0..<5 {
            let err = sampleX(s) - clamped
            let d = sampleDX(s)
            if abs(err) < 1e-6 || abs(d) < 1e-6 { break }
            s = max(0.0, min(1.0, s - err / d))
        }
        return sampleY(s)
    }

    struct DrawnStroke {
        let path: Path
        let lineWidth: CGFloat
        let activeTip: CGPoint?
    }

    /// Builds a clean centerline stroke path up to `currentTime` with exact sub-pixel tip interpolation.
    /// Using native rounded stroking instead of manual offset polygons prevents any self-intersection specks.
        static func buildStrokePath(
        for stroke: BakedStroke,
        currentTime: Double,
        scale: CGFloat,
        offset: CGPoint
    ) -> DrawnStroke? {
        guard currentTime > stroke.startTime, stroke.samples.count >= 2 else { return nil }

        let isComplete = currentTime >= stroke.endTime

        func toView(_ p: CGPoint) -> CGPoint {
            CGPoint(x: offset.x + p.x * scale, y: offset.y + p.y * scale)
        }

        var path = Path()
        path.move(to: toView(stroke.samples[0].point))

        let drawnArc: CGFloat
        let tipViewPoint: CGPoint

        if isComplete {
            for i in 1..<stroke.samples.count {
                path.addLine(to: toView(stroke.samples[i].point))
            }
            drawnArc = stroke.totalArcLength
            tipViewPoint = toView(stroke.samples[stroke.samples.count - 1].point)
        } else {
            var lo = 0
            var hi = stroke.samples.count - 1
            while lo < hi - 1 {
                let mid = (lo + hi) >> 1
                if stroke.samples[mid].timeOffset <= currentTime {
                    lo = mid
                } else {
                    hi = mid
                }
            }

            if lo >= 1 {
                for i in 1...lo {
                    path.addLine(to: toView(stroke.samples[i].point))
                }
            }

            let s0 = stroke.samples[lo]
            let s1 = stroke.samples[hi]
            let dt = max(1e-6, s1.timeOffset - s0.timeOffset)
            let frac = CGFloat(max(0.0, min(1.0, (currentTime - s0.timeOffset) / dt)))
            let tipDesign = CGPoint(
                x: s0.point.x + (s1.point.x - s0.point.x) * frac,
                y: s0.point.y + (s1.point.y - s0.point.y) * frac
            )
            tipViewPoint = toView(tipDesign)
            path.addLine(to: tipViewPoint)
            drawnArc = s0.arcLength + (s1.arcLength - s0.arcLength) * frac
        }

        // Smooth touchdown ramp during the first ~45 design units so pen entry never pops abruptly.
        let touchdown = isComplete ? 1.0 : min(1.0, 0.55 + 0.45 * (drawnArc / 45.0))
        let lineWidth = baseStrokeWidth * scale * touchdown

        return DrawnStroke(
            path: path,
            lineWidth: lineWidth,
            activeTip: isComplete ? nil : tipViewPoint
        )
    }

}

// MARK: - SwiftUI Hello Intro View
struct HelloIntroView: View {
    var isDark: Bool = true
    let onFinish: () -> Void

    @State private var startDate: Date?
    @State private var isFinished = false

    private let layoutSize = CGSize(width: 118, height: 44)
    /// Extra canvas bleed on all four sides so the soft halo never clips at top/bottom.
    private let glowBleed: CGFloat = 18
    private let leadDelay: TimeInterval = 0.06
    private let drawDuration: TimeInterval = 1.92
    private let holdDuration: TimeInterval = 0.68
    private let fadeDuration: TimeInterval = 0.38

    private var totalDuration: TimeInterval {
        leadDelay + drawDuration + holdDuration + fadeDuration
    }

    var body: some View {
        TimelineView(.animation(paused: isFinished)) { timeline in
            let elapsed = max(0.0, timeline.date.timeIntervalSince(startDate ?? timeline.date))
            let rawDraw = max(0.0, min(1.0, (elapsed - leadDelay) / drawDuration))
            let easedDraw = HelloPlaywriteCurves.cubicEase(rawDraw, x1: 0.30, y1: 0.0, x2: 0.20, y2: 1.0)
            let wordmark = HelloPlaywriteCurves.wordmark
            let currentTime = easedDraw * wordmark.totalTime

            let fadeStart = leadDelay + drawDuration + holdDuration
            let fadeProgress = max(0.0, min(1.0, (elapsed - fadeStart) / fadeDuration))
            let smoothFade = fadeProgress * fadeProgress * (3.0 - 2.0 * fadeProgress)
            let overallOpacity = max(0.0, 1.0 - smoothFade)
            let settleScale = 1.0 - smoothFade * 0.018

            Canvas(opaque: false, colorMode: .nonLinear, rendersAsynchronously: false) { context, size in
                guard overallOpacity > 0.002, rawDraw > 0.0 else { return }

                let innerWidth = max(1.0, size.width - glowBleed * 2.0 - 6.0)
                let innerHeight = max(1.0, size.height - glowBleed * 2.0 - 6.0)
                let vb = HelloPlaywriteCurves.designBounds
                let scale = min(innerWidth / vb.width, innerHeight / vb.height)
                let scaledW = vb.width * scale
                let scaledH = vb.height * scale
                let offset = CGPoint(
                    x: (size.width - scaledW) * 0.5 - vb.minX * scale,
                    y: (size.height - scaledH) * 0.5 - vb.minY * scale
                )

                var drawnStrokes: [HelloPlaywriteCurves.DrawnStroke] = []
                drawnStrokes.reserveCapacity(wordmark.strokes.count)
                var activeTip: CGPoint?

                for stroke in wordmark.strokes {
                    if let drawn = HelloPlaywriteCurves.buildStrokePath(
                        for: stroke,
                        currentTime: currentTime,
                        scale: scale,
                        offset: offset
                    ) {
                        drawnStrokes.append(drawn)
                        if let tip = drawn.activeTip {
                            activeTip = tip
                        }
                    }
                }
                guard !drawnStrokes.isEmpty else { return }

                let solidInk: Color = isDark ? .white : .black

                // Pass 1a: Soft atmospheric outer glow
                var outerGlow = context
                outerGlow.opacity = (isDark ? 0.44 : 0.14) * overallOpacity
                outerGlow.addFilter(.blur(radius: isDark ? 4.8 : 2.0))
                outerGlow.drawLayer { layer in
                    for item in drawnStrokes {
                        layer.stroke(
                            item.path,
                            with: .color(solidInk),
                            style: StrokeStyle(
                                lineWidth: item.lineWidth + (isDark ? 1.2 : 0.4),
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )
                    }
                }

                // Pass 1b: Crisp tight luminous halo directly hugging the stroke edge
                var innerGlow = context
                innerGlow.opacity = (isDark ? 0.62 : 0.18) * overallOpacity
                innerGlow.addFilter(.blur(radius: isDark ? 1.9 : 0.9))
                innerGlow.drawLayer { layer in
                    for item in drawnStrokes {
                        layer.stroke(
                            item.path,
                            with: .color(solidInk),
                            style: StrokeStyle(
                                lineWidth: item.lineWidth + (isDark ? 0.5 : 0.0),
                                lineCap: .round,
                                lineJoin: .round
                            )
                        )
                    }
                }

                // Pass 2: Unified crisp solid ink
                var inkCtx = context
                inkCtx.opacity = (isDark ? 0.98 : 0.88) * overallOpacity
                inkCtx.drawLayer { layer in
                    for item in drawnStrokes {
                        layer.stroke(
                            item.path,
                            with: .color(solidInk),
                            style: StrokeStyle(lineWidth: item.lineWidth, lineCap: .round, lineJoin: .round)
                        )
                    }
                }

                // Pass 3: Subtle moving pen-tip highlight while actively writing on dark surfaces
                if isDark, let tip = activeTip, rawDraw < 0.995 {
                    let tipFade = min(1.0, rawDraw * 14.0) * min(1.0, (1.0 - rawDraw) * 14.0)
                    let r: CGFloat = 5.5
                    let tipRect = CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2)
                    context.fill(
                        Path(ellipseIn: tipRect),
                        with: .radialGradient(
                            Gradient(colors: [
                                Color.white.opacity(0.40 * tipFade * overallOpacity),
                                Color.white.opacity(0.0)
                            ]),
                            center: tip,
                            startRadius: 0,
                            endRadius: r
                        )
                    )
                }
            }
            .frame(
                width: layoutSize.width + glowBleed * 2,
                height: layoutSize.height + glowBleed * 2
            )
            .scaleEffect(settleScale)
        }
        .frame(width: layoutSize.width, height: layoutSize.height)
        .onAppear {
            if startDate == nil {
                startDate = Date()
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(totalDuration + 0.02))
            guard !Task.isCancelled, !isFinished else { return }
            isFinished = true
            onFinish()
        }
        .onDisappear {
            isFinished = true
        }
    }
}

