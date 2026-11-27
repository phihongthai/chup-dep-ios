import CoreGraphics
import Foundation
import Vision

/// So dáng vợ (khớp Vision) với dáng mẫu bằng GÓC của từng đoạn xương,
/// nên không phụ thuộc vợ đứng xa/gần hay lệch trái/phải trong khung.
struct PoseMatch: Equatable {
    /// 0...1
    let score: Double
    /// Lời nhắc cho vợ (nil = dáng đã ổn).
    let advice: String?
}

final class PoseMatcher {
    private struct Bone {
        let a: J, b: J
        let weight: Double
    }

    private static let bones: [Bone] = [
        Bone(a: .leftShoulder, b: .leftElbow, weight: 1), Bone(a: .leftElbow, b: .leftWrist, weight: 0.8),
        Bone(a: .rightShoulder, b: .rightElbow, weight: 1), Bone(a: .rightElbow, b: .rightWrist, weight: 0.8),
        Bone(a: .leftHip, b: .leftKnee, weight: 1), Bone(a: .leftKnee, b: .leftAnkle, weight: 0.8),
        Bone(a: .rightHip, b: .rightKnee, weight: 1), Bone(a: .rightKnee, b: .rightAnkle, weight: 0.8),
        Bone(a: .neck, b: .root, weight: 0.6),
    ]

    private enum Limb: CaseIterable {
        case leftArm, rightArm, leftLeg, rightLeg
        var chain: (J, J, J) {
            switch self {
            case .leftArm: (.leftShoulder, .leftElbow, .leftWrist)
            case .rightArm: (.rightShoulder, .rightElbow, .rightWrist)
            case .leftLeg: (.leftHip, .leftKnee, .leftAnkle)
            case .rightLeg: (.rightHip, .rightKnee, .rightAnkle)
            }
        }
        var name: String {
            switch self {
            case .leftArm: "tay trái"
            case .rightArm: "tay phải"
            case .leftLeg: "chân trái"
            case .rightLeg: "chân phải"
            }
        }
        var isArm: Bool { self == .leftArm || self == .rightArm }
    }

    /// Độ lệch góc (độ) của đoạn xương lệch nhất để bắt đầu nhắc một tay/chân.
    var adviceThreshold: Double = 28
    /// Lệch dưới mức này coi như đúng (bù sai số đo của Vision).
    private let tolerance: Double = 12
    private var smoothed: Double?

    func reset() { smoothed = nil }

    /// - observed: khớp của vợ, toạ độ 0...1 trong khung (gốc trên-trái).
    /// - aspect: rộng/cao của ảnh, để đổi x về cùng đơn vị với y.
    func match(observed raw: [J: CGPoint], aspect: CGFloat, target: PoseSkeleton) -> PoseMatch? {
        let observed = raw.mapValues { CGPoint(x: $0.x * aspect, y: $0.y) }

        // Vợ có thể làm dáng đối xứng (đổi tay) — vẫn tính là đúng.
        let normal = evaluate(observed, target.joints)
        let mirrored = evaluate(observed, Self.mirror(target.joints))
        guard let best = [normal, mirrored].compactMap({ $0 }).max(by: { $0.score < $1.score }) else {
            smoothed = nil
            return nil
        }

        let s = smoothed.map { $0 * 0.8 + best.score * 0.2 } ?? best.score
        smoothed = s
        return PoseMatch(score: s, advice: best.advice)
    }

    // MARK: - Chấm điểm

    private struct Eval { let score: Double; let advice: String? }

    private func evaluate(_ obs: [J: CGPoint], _ tgt: [J: CGPoint]) -> Eval? {
        var total = 0.0, weights = 0.0, used = 0, worst = 1.0
        for bone in Self.bones {
            guard let d = angleDiff(obs, tgt, bone.a, bone.b) else { continue }
            let boneScore = max(0, 1 - max(0, d - tolerance) / 40)
            total += boneScore * bone.weight
            weights += bone.weight
            worst = min(worst, boneScore)
            used += 1
        }
        guard used >= 4, weights > 0 else { return nil }
        // Nửa điểm trung bình + nửa điểm của đoạn lệch nhất: sai MỘT tay cũng phải tụt điểm rõ.
        let score = 0.5 * (total / weights) + 0.5 * worst
        return Eval(score: score, advice: advice(obs, tgt))
    }

    private func advice(_ obs: [J: CGPoint], _ tgt: [J: CGPoint]) -> String? {
        // Tay/chân lệch nhiều nhất.
        var worst: (Limb, Double)?
        for limb in Limb.allCases {
            let (a, b, c) = limb.chain
            let diffs = [angleDiff(obs, tgt, a, b), angleDiff(obs, tgt, b, c)].compactMap { $0 }
            guard !diffs.isEmpty else { continue }
            let err = diffs.max()!
            if err > (worst?.1 ?? 0) { worst = (limb, err) }
        }

        if let (limb, err) = worst, err > adviceThreshold {
            return describe(limb, obs, tgt)
        }

        // Thân người nghiêng sai.
        if let d = angleDiff(obs, tgt, .neck, .root), d > 20 {
            return "Đứng thẳng người lên như dáng mẫu"
        }
        return nil
    }

    /// Diễn tả cách sửa một tay/chân bằng vị trí đầu mút (cổ tay/mắt cá) so với gốc (vai/hông).
    private func describe(_ limb: Limb, _ obs: [J: CGPoint], _ tgt: [J: CGPoint]) -> String {
        let (root, mid, end) = limb.chain
        let tip = obs[end] != nil && tgt[end] != nil ? end : mid
        guard let oR = obs[root], let oT = obs[tip], let tR = tgt[root], let tT = tgt[tip],
              let oScale = torso(obs), let tScale = torso(tgt) else {
            return "Chỉnh \(limb.name) giống dáng mẫu"
        }

        // Lời nhắc theo ý nghĩa: tay chống hông, tay chạm tóc/mũ/cằm.
        if limb.isArm, tip == end {
            let hip: J = limb == .leftArm ? .leftHip : .rightHip
            if let tH = tgt[hip], let oH = obs[hip],
               dist(tT, tH) < 0.4 * tScale, elbowBend(tgt, limb) < 130,
               dist(oT, oH) > 0.5 * oScale || elbowBend(obs, limb) > 150 {
                return "Chống \(limb.name) lên hông"
            }
            if let tN = tgt[.nose], let oN = obs[.nose],
               dist(tT, tN) < 0.6 * tScale, dist(oT, oN) > 0.75 * oScale {
                return tT.y < tN.y ? "Đưa \(limb.name) lên chạm tóc" : "Đưa \(limb.name) lên gần mặt"
            }
        }
        let vo = CGPoint(x: (oT.x - oR.x) / oScale, y: (oT.y - oR.y) / oScale)
        let vt = CGPoint(x: (tT.x - tR.x) / tScale, y: (tT.y - tR.y) / tScale)
        let dx = vt.x - vo.x, dy = vt.y - vo.y

        if abs(dy) >= abs(dx) {
            if limb.isArm {
                return dy < 0 ? "Giơ \(limb.name) cao hơn" : "Hạ \(limb.name) xuống"
            }
            return dy < 0 ? "Co \(limb.name) lên" : "Duỗi thẳng \(limb.name)"
        }

        // Hướng "ra ngoài" của tay/chân này: phía của vai/hông so với giữa người.
        let center = obs[.neck]?.x ?? obs[.root]?.x ?? oR.x
        let outward: CGFloat = oR.x >= center ? 1 : -1
        let goingOut = dx * outward > 0
        if limb.isArm {
            return goingOut ? "Đưa \(limb.name) ra xa người hơn" : "Khép \(limb.name) sát người"
        }
        return goingOut ? "Bước \(limb.name) ra rộng hơn" : "Khép \(limb.name) vào"
    }

    // MARK: - Helpers

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// Góc tại khuỷu/gối (độ): 180 = duỗi thẳng.
    private func elbowBend(_ j: [J: CGPoint], _ limb: Limb) -> Double {
        let (a, b, c) = limb.chain
        guard let pa = j[a], let pb = j[b], let pc = j[c] else { return 180 }
        let v1 = CGPoint(x: pa.x - pb.x, y: pa.y - pb.y), v2 = CGPoint(x: pc.x - pb.x, y: pc.y - pb.y)
        let cosA = (v1.x * v2.x + v1.y * v2.y) / max(1e-6, hypot(v1.x, v1.y) * hypot(v2.x, v2.y))
        return Double(acos(max(-1, min(1, cosA)))) * 180 / .pi
    }

    private func torso(_ j: [J: CGPoint]) -> CGFloat? {
        if let n = j[.neck], let r = j[.root] { return max(0.01, hypot(n.x - r.x, n.y - r.y)) }
        if let l = j[.leftShoulder], let r = j[.rightShoulder] { return max(0.01, hypot(l.x - r.x, l.y - r.y) * 1.6) }
        return nil
    }

    private func angleDiff(_ obs: [J: CGPoint], _ tgt: [J: CGPoint], _ a: J, _ b: J) -> Double? {
        guard let oa = obs[a], let ob = obs[b], let ta = tgt[a], let tb = tgt[b] else { return nil }
        let ao = atan2(ob.y - oa.y, ob.x - oa.x)
        let at = atan2(tb.y - ta.y, tb.x - ta.x)
        var d = abs(ao - at) * 180 / .pi
        if d > 180 { d = 360 - d }
        return Double(d)
    }

    /// Dáng đối xứng: lật x và đổi tên trái/phải.
    static func mirror(_ joints: [J: CGPoint]) -> [J: CGPoint] {
        let swap: [J: J] = [
            .leftEye: .rightEye, .rightEye: .leftEye, .leftEar: .rightEar, .rightEar: .leftEar,
            .leftShoulder: .rightShoulder, .rightShoulder: .leftShoulder,
            .leftElbow: .rightElbow, .rightElbow: .leftElbow, .leftWrist: .rightWrist, .rightWrist: .leftWrist,
            .leftHip: .rightHip, .rightHip: .leftHip, .leftKnee: .rightKnee, .rightKnee: .leftKnee,
            .leftAnkle: .rightAnkle, .rightAnkle: .leftAnkle,
        ]
        var out: [J: CGPoint] = [:]
        for (k, p) in joints { out[swap[k] ?? k] = CGPoint(x: -p.x, y: p.y) }
        return out
    }
}
