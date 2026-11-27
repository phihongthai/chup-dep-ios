import SwiftUI

/// Đặt khung xương mẫu (toạ độ thân người) vào khung ảnh (toạ độ 0...1).
struct PosePlacement {
    let skeleton: PoseSkeleton
    let shot: ShotType
    /// Vị trí ngang (0...1) của giữa người trong khung.
    let centerX: CGFloat
    /// Tỉ lệ rộng/cao của khung ảnh (3:4 -> 0.75).
    var frameAspect: CGFloat = 0.75

    /// Chiều cao cả người (đỉnh đầu -> chân) tính theo chiều cao khung, và vị trí đỉnh đầu.
    private var scaleAndTop: (CGFloat, CGFloat) {
        let j = skeleton.joints
        switch shot {
        case .fullBody:
            // Đỉnh đầu ở 16% (chừa chỗ cho khung lời dặn), chân ở 90%.
            return ((0.90 - 0.16) / skeleton.maxY, 0.16)
        case .halfBody:
            // Đỉnh đầu ở 10%, hông ở 85% (khớp ngưỡng nửa người của GuidanceEngine).
            let hip = j[.root]?.y ?? 0.52
            return ((0.85 - 0.10) / hip, 0.10)
        case .closeUp:
            // Đỉnh đầu ở 14%, cổ ở 52%.
            let neck = j[.neck]?.y ?? 0.15
            return ((0.52 - 0.14) / neck, 0.14)
        }
    }

    /// Toạ độ chuẩn hoá trong khung (0...1, gốc trên-trái).
    func point(_ p: CGPoint) -> CGPoint {
        let (scale, top) = scaleAndTop
        return CGPoint(x: centerX + p.x * scale / frameAspect, y: top + p.y * scale)
    }

    func framePoints() -> [J: CGPoint] {
        skeleton.joints.mapValues(point)
    }

    /// Độ dày chi, theo chiều cao khung.
    var limbWidth: CGFloat { scaleAndTop.0 * 0.034 }
    var headRadius: CGFloat { scaleAndTop.0 * 0.058 }
}

enum PoseFigure {
    /// Vẽ bóng người từ các điểm khớp đã đổi sang toạ độ màn hình.
    static func draw(in ctx: inout GraphicsContext, points pts: [J: CGPoint],
                     limb: CGFloat, head: CGFloat, color: Color) {
        ctx.drawLayer { layer in
            var limbs = Path()
            let segs: [(J, J)] = [
                (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
                (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
                (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
                (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
                (.neck, .leftShoulder), (.neck, .rightShoulder),
            ]
            for (a, b) in segs {
                guard let pa = pts[a], let pb = pts[b] else { continue }
                limbs.move(to: pa); limbs.addLine(to: pb)
            }
            layer.stroke(limbs, with: .color(color), style: StrokeStyle(lineWidth: limb, lineCap: .round, lineJoin: .round))

            // Thân: vai -> eo thon -> hông nở.
            if let ls = pts[.leftShoulder], let rs = pts[.rightShoulder],
               let lh = pts[.leftHip], let rh = pts[.rightHip] {
                let mid = CGPoint(x: (ls.x + rs.x + lh.x + rh.x) / 4, y: 0)
                func waist(_ s: CGPoint, _ h: CGPoint) -> CGPoint {
                    let p = CGPoint(x: s.x + (h.x - s.x) * 0.62, y: s.y + (h.y - s.y) * 0.62)
                    return CGPoint(x: mid.x + (p.x - mid.x) * 0.72, y: p.y)
                }
                func hipOut(_ h: CGPoint) -> CGPoint {
                    CGPoint(x: mid.x + (h.x - mid.x) * 1.35, y: h.y)
                }
                var torso = Path()
                torso.move(to: ls)
                torso.addLine(to: rs)
                torso.addQuadCurve(to: hipOut(rh), control: waist(rs, rh))
                torso.addLine(to: hipOut(lh))
                torso.addQuadCurve(to: ls, control: waist(ls, lh))
                torso.closeSubpath()
                layer.fill(torso, with: .color(color))
                layer.stroke(torso, with: .color(color), style: StrokeStyle(lineWidth: limb * 0.9, lineJoin: .round))
            }

            // Cổ + đầu.
            if let neck = pts[.neck] {
                let headCenter: CGPoint = {
                    let face = [pts[.nose], pts[.leftEye], pts[.rightEye], pts[.leftEar], pts[.rightEar]].compactMap { $0 }
                    guard !face.isEmpty else { return CGPoint(x: neck.x, y: neck.y - head * 1.6) }
                    let x = face.map(\.x).reduce(0, +) / CGFloat(face.count)
                    let y = face.map(\.y).reduce(0, +) / CGFloat(face.count)
                    return CGPoint(x: x, y: y - head * 0.05)
                }()
                var neckPath = Path()
                neckPath.move(to: neck); neckPath.addLine(to: headCenter)
                layer.stroke(neckPath, with: .color(color), style: StrokeStyle(lineWidth: limb * 0.8, lineCap: .round))
                layer.fill(Path(ellipseIn: CGRect(x: headCenter.x - head * 0.85, y: headCenter.y - head,
                                                  width: head * 1.7, height: head * 2)), with: .color(color))
            }
        }
    }
}

/// Bóng dáng mẫu phủ lên khung ảnh.
struct PoseGhostOverlay: View {
    let pose: PoseSuggestion
    let shot: ShotType
    let centerX: CGFloat
    var matched = false

    var body: some View {
        Canvas { ctx, size in
            let placement = PosePlacement(skeleton: pose.skeleton, shot: shot, centerX: centerX,
                                          frameAspect: size.width / size.height)
            let pts = placement.framePoints().mapValues { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            ctx.opacity = 0.32
            PoseFigure.draw(in: &ctx, points: pts,
                            limb: placement.limbWidth * size.height,
                            head: placement.headRadius * size.height,
                            color: matched ? Theme.accent : .white)
        }
        .allowsHitTesting(false)
        .animation(.easeOut(duration: 0.3), value: centerX)
    }
}

/// Ảnh thu nhỏ của một dáng (cho thanh chọn dáng).
struct PoseThumbnail: View {
    let skeleton: PoseSkeleton

    var body: some View {
        Canvas { ctx, size in
            let h = size.height * 0.9 / skeleton.maxY
            let top = size.height * 0.05
            let pts = skeleton.joints.mapValues { CGPoint(x: size.width / 2 + $0.x * h, y: top + $0.y * h) }
            PoseFigure.draw(in: &ctx, points: pts, limb: h * 0.05, head: h * 0.065, color: .white)
        }
    }
}
