import SwiftUI

/// Hướng dẫn chính hiện to trong khung ảnh để người cầm máy liếc là hiểu.
struct GuidanceOverlay: View {
    @ObservedObject var guidance: GuidanceEngine

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let tx = guidance.targetX {
                    targetLine(x: tx * geo.size.width, height: geo.size.height)
                }
                if guidance.ready {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.green, lineWidth: 5)
                        .transition(.opacity)
                }
                VStack {
                    Spacer()
                    card
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                }
            }
            .animation(.easeOut(duration: 0.2), value: guidance.current)
            .animation(.easeOut(duration: 0.2), value: guidance.ready)
            .animation(.easeOut(duration: 0.25), value: guidance.targetX)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var card: some View {
        if guidance.ready {
            Label("Chuẩn rồi — chụp đi!", systemImage: "checkmark.circle.fill")
                .font(.title3.bold())
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(Color.green.opacity(0.9), in: Capsule())
                .foregroundStyle(.black)
        } else if let hint = guidance.current {
            HStack(spacing: 14) {
                Image(systemName: hint.symbol)
                    .font(.system(size: 34, weight: .bold))
                    .frame(width: 48)
                    .foregroundStyle(.yellow)
                    .id(hint.symbol)
                    .transition(.scale.combined(with: .opacity))
                VStack(alignment: .leading, spacing: 2) {
                    Text(hint.title).font(.title3.bold())
                    Text(hint.detail).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                }
                Spacer(minLength: 0)
                if !guidance.others.isEmpty {
                    Text("+\(guidance.others.count)")
                        .font(.caption.bold())
                        .padding(6)
                        .background(.white.opacity(0.2), in: Circle())
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
            .foregroundStyle(.white)
        }
    }

    private func targetLine(x: CGFloat, height: CGFloat) -> some View {
        Path { p in
            p.move(to: CGPoint(x: x, y: 0))
            p.addLine(to: CGPoint(x: x, y: height))
        }
        .stroke(Color.yellow.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
    }
}
