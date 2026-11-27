import SwiftUI

/// Lớp vẽ đè lên camera: lưới 1/3, khung xương, khung người, đường chân trời.
struct DebugOverlay: View {
    let result: AnalysisResult
    var showDetails = false

    var body: some View {
        GeometryReader { geo in
            let mapper = FrameMapper(imageSize: result.imageSize, viewSize: geo.size)
            Canvas { ctx, _ in
                let frame = mapper.displayRect
                drawThirds(ctx, frame)
                drawHorizon(ctx, frame)
                if showDetails {
                    drawPersonBox(ctx, mapper)
                    drawSkeleton(ctx, mapper)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawThirds(_ ctx: GraphicsContext, _ r: CGRect) {
        var path = Path()
        for i in 1...2 {
            let x = r.minX + r.width * CGFloat(i) / 3
            let y = r.minY + r.height * CGFloat(i) / 3
            path.move(to: CGPoint(x: x, y: r.minY)); path.addLine(to: CGPoint(x: x, y: r.maxY))
            path.move(to: CGPoint(x: r.minX, y: y)); path.addLine(to: CGPoint(x: r.maxX, y: y))
        }
        ctx.stroke(path, with: .color(.white.opacity(0.25)), lineWidth: 0.5)
    }

    private func drawHorizon(_ ctx: GraphicsContext, _ r: CGRect) {
        guard let angle = result.horizonAngle else { return }
        let level = abs(angle) < 1.5
        let c = CGPoint(x: r.midX, y: r.midY)
        let half = r.width * 0.35
        // Vision đo góc với trục y hướng lên; màn hình y hướng xuống -> đảo dấu.
        let rad = -angle * .pi / 180
        let dx = cos(rad) * half, dy = sin(rad) * half
        var path = Path()
        path.move(to: CGPoint(x: c.x - dx, y: c.y - dy))
        path.addLine(to: CGPoint(x: c.x + dx, y: c.y + dy))
        ctx.stroke(path, with: .color(level ? .green : .yellow), lineWidth: 2)
    }

    private func drawPersonBox(_ ctx: GraphicsContext, _ m: FrameMapper) {
        guard let box = result.personBox else { return }
        let r = m.rect(box)
        ctx.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(.cyan.opacity(0.8)), lineWidth: 1.5)
        let pct = Int((result.personHeightRatio ?? 0) * 100)
        ctx.draw(Text("Người: \(pct)% chiều cao").font(.caption2.bold()).foregroundColor(.cyan),
                 at: CGPoint(x: r.minX + 4, y: max(r.minY - 10, m.displayRect.minY + 8)), anchor: .leading)
    }

    private func drawSkeleton(_ ctx: GraphicsContext, _ m: FrameMapper) {
        let j = result.joints
        guard !j.isEmpty else { return }
        var bones = Path()
        for (a, b) in Skeleton.bones {
            guard let pa = j[a], let pb = j[b] else { continue }
            bones.move(to: m.point(pa)); bones.addLine(to: m.point(pb))
        }
        ctx.stroke(bones, with: .color(.green.opacity(0.9)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        for p in j.values {
            let s = m.point(p)
            ctx.fill(Path(ellipseIn: CGRect(x: s.x - 3.5, y: s.y - 3.5, width: 7, height: 7)), with: .color(.white))
        }
    }
}
