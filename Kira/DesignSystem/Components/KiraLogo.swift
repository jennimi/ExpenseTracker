//
//  KiraLogo.swift
//  Kira
//
//  The Kira logo mark (puffy K + diamond + heart) and the bouncy loading screen built from it.
//  Geometry is in a 100×100 design space and matches "Kira Logo.svg" in the repo root.
//

import SwiftUI

// MARK: - Pose

/// Every animatable part of the logo. `.rest` is the static logo.
struct KiraLogoPose {
    var kY: CGFloat = 0
    var kScaleX: CGFloat = 1
    var kScaleY: CGFloat = 1
    var groundScale: CGFloat = 1
    var gemY: CGFloat = 0
    var gemAngle: Double = 0
    var gemScale: CGFloat = 1
    var heartY: CGFloat = 0
    var heartScale: CGFloat = 1

    static let rest = KiraLogoPose()
}

// MARK: - Mark

struct KiraLogoMark: View {
    var pose: KiraLogoPose = .rest
    var color: Color = .white
    /// Soft ground shadow under the K, used by the loading animation.
    var showsGround = false

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 100
            ZStack {
                if showsGround {
                    Ellipse()
                        .fill(color.opacity(0.22))
                        .frame(width: 46 * s, height: 5 * s)
                        .scaleEffect(pose.groundScale)
                        .position(x: 46 * s, y: 93 * s)
                }

                ZStack {
                    KGlyph(s: s)
                        .foregroundStyle(color)
                        .compositingGroup()
                        .opacity(0.4)
                        .offset(x: 2 * s, y: 3 * s)
                    KGlyph(s: s)
                        .foregroundStyle(color)
                }
                .scaleEffect(x: pose.kScaleX, y: pose.kScaleY, anchor: UnitPoint(x: 0.44, y: 0.85))
                .offset(y: pose.kY * s)

                RoundedRectangle(cornerRadius: 3.2 * s, style: .continuous)
                    .fill(color)
                    .frame(width: 14 * s, height: 14 * s)
                    .rotationEffect(.degrees(45 + pose.gemAngle))
                    .scaleEffect(pose.gemScale)
                    .position(x: 80 * s, y: 52 * s)
                    .offset(y: pose.gemY * s)

                Heart()
                    .fill(color)
                    .frame(width: 12.5 * s, height: 11.5 * s)
                    .rotationEffect(.degrees(-12))
                    .scaleEffect(pose.heartScale)
                    .position(x: 82 * s, y: 21 * s)
                    .offset(y: pose.heartY * s)
            }
            .frame(width: 100 * s, height: 100 * s)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// The puffy K: a fat stem plus two slightly thinner arms, all round-capped.
private struct KGlyph: View {
    let s: CGFloat

    var body: some View {
        ZStack {
            DesignPath(segments: [[(28, 30), (28, 72)]])
                .stroke(style: StrokeStyle(lineWidth: 26 * s, lineCap: .round))
            DesignPath(segments: [[(33, 55), (61, 28)], [(37, 47), (62, 73)]])
                .stroke(style: StrokeStyle(lineWidth: 22 * s, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Polylines given in the 100×100 design space, scaled to the shape's rect.
private struct DesignPath: Shape {
    let segments: [[(CGFloat, CGFloat)]]

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 100, sy = rect.height / 100
        var path = Path()
        for points in segments {
            guard let first = points.first else { continue }
            path.move(to: CGPoint(x: rect.minX + first.0 * sx, y: rect.minY + first.1 * sy))
            for p in points.dropFirst() {
                path.addLine(to: CGPoint(x: rect.minX + p.0 * sx, y: rect.minY + p.1 * sy))
            }
        }
        return path
    }
}

private struct Heart: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0.5, 1))
        path.addCurve(to: p(0, 0.32), control1: p(0.15, 0.75), control2: p(0, 0.55))
        path.addCurve(to: p(0.3, 0), control1: p(0, 0.12), control2: p(0.16, 0))
        path.addCurve(to: p(0.5, 0.14), control1: p(0.4, 0), control2: p(0.47, 0.05))
        path.addCurve(to: p(0.7, 0), control1: p(0.53, 0.05), control2: p(0.6, 0))
        path.addCurve(to: p(1, 0.32), control1: p(0.84, 0), control2: p(1, 0.12))
        path.addCurve(to: p(0.5, 1), control1: p(1, 0.55), control2: p(0.85, 0.75))
        path.closeSubpath()
        return path
    }
}

// MARK: - Loading

/// Full-screen purple splash with the logo hopping: the K squashes, jumps and lands,
/// the diamond follows with a spin, and the heart does a little heartbeat on landing.
struct KiraLoadingView: View {
    var message: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.accentPurple.ignoresSafeArea()

            VStack(spacing: 28) {
                Group {
                    if reduceMotion {
                        KiraLogoMark(showsGround: true)
                    } else {
                        KeyframeAnimator(initialValue: KiraLogoPose.rest, repeating: true) { pose in
                            KiraLogoMark(pose: pose, showsGround: true)
                        } keyframes: { _ in
                            Self.keyframes
                        }
                    }
                }
                .frame(width: 140, height: 140)

                if let message {
                    Text(message)
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message ?? "Loading")
    }

    /// One 1.6s loop. Every track adds up to 1.6s so the parts stay in sync.
    @KeyframesBuilder<KiraLogoPose>
    static var keyframes: some Keyframes<KiraLogoPose> {
        let settle = Spring(duration: 0.5, bounce: 0.6)

        // K: anticipate (0–0.16), rise (–0.46), fall (–0.70), squash (–0.80), wobble, rest.
        KeyframeTrack(\.kY) {
            LinearKeyframe(0, duration: 0.16)
            CubicKeyframe(-18, duration: 0.30)
            CubicKeyframe(0, duration: 0.24)
            LinearKeyframe(0, duration: 0.90)
        }
        KeyframeTrack(\.kScaleY) {
            CubicKeyframe(0.82, duration: 0.16)
            CubicKeyframe(1.1, duration: 0.12)
            CubicKeyframe(1.0, duration: 0.18)
            LinearKeyframe(1.0, duration: 0.24)
            CubicKeyframe(0.84, duration: 0.10)
            SpringKeyframe(1.0, duration: 0.5, spring: settle)
            LinearKeyframe(1.0, duration: 0.30)
        }
        KeyframeTrack(\.kScaleX) {
            CubicKeyframe(1.1, duration: 0.16)
            CubicKeyframe(0.92, duration: 0.12)
            CubicKeyframe(1.0, duration: 0.18)
            LinearKeyframe(1.0, duration: 0.24)
            CubicKeyframe(1.12, duration: 0.10)
            SpringKeyframe(1.0, duration: 0.5, spring: settle)
            LinearKeyframe(1.0, duration: 0.30)
        }
        KeyframeTrack(\.groundScale) {
            LinearKeyframe(1, duration: 0.16)
            CubicKeyframe(0.55, duration: 0.30)
            CubicKeyframe(1, duration: 0.24)
            LinearKeyframe(1, duration: 0.90)
        }

        // Diamond: hops a beat after the K and does a quarter turn (looks identical, so it loops seamlessly).
        KeyframeTrack(\.gemY) {
            LinearKeyframe(0, duration: 0.30)
            CubicKeyframe(-13, duration: 0.32)
            CubicKeyframe(0, duration: 0.24)
            LinearKeyframe(0, duration: 0.74)
        }
        KeyframeTrack(\.gemAngle) {
            LinearKeyframe(0, duration: 0.30)
            CubicKeyframe(90, duration: 0.56)
            LinearKeyframe(90, duration: 0.74)
        }
        KeyframeTrack(\.gemScale) {
            LinearKeyframe(1, duration: 0.86)
            CubicKeyframe(0.8, duration: 0.08)
            SpringKeyframe(1, duration: 0.5, spring: settle)
            LinearKeyframe(1, duration: 0.16)
        }

        // Heart: a double heartbeat when the K lands, plus a slow float.
        KeyframeTrack(\.heartScale) {
            LinearKeyframe(1, duration: 0.72)
            CubicKeyframe(1.35, duration: 0.10)
            CubicKeyframe(0.95, duration: 0.10)
            CubicKeyframe(1.2, duration: 0.10)
            SpringKeyframe(1, duration: 0.4, spring: settle)
            LinearKeyframe(1, duration: 0.18)
        }
        KeyframeTrack(\.heartY) {
            CubicKeyframe(-2.5, duration: 0.8)
            CubicKeyframe(0, duration: 0.8)
        }
    }
}

#Preview("Loading") {
    KiraLoadingView(message: "Preparing your sheet…")
}

#Preview("Mark") {
    KiraLogoMark()
        .frame(width: 200, height: 200)
        .background(Color.accentPurple, in: .rect(cornerRadius: 44))
}
