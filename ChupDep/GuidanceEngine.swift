import QuartzCore
import SwiftUI
import Vision

enum ShotType: String, CaseIterable, Identifiable {
    case fullBody = "Toàn thân"
    case halfBody = "Nửa người"
    case closeUp = "Cận mặt"
    var id: String { rawValue }
}

struct Hint: Equatable {
    enum Kind: Int, Comparable {
        // Thứ tự = độ ưu tiên (nhỏ = sửa trước).
        case noPerson, level, distance, height, framing, pan, pose
        static func < (a: Kind, b: Kind) -> Bool { a.rawValue < b.rawValue }
    }
    let kind: Kind
    let symbol: String
    let title: String
    let detail: String
}

/// Biến kết quả Vision + góc máy thành MỘT hướng dẫn chính cho người cầm máy.
///
/// Quy ước toạ độ: 0...1, gốc trên-trái của khung ảnh dọc.
/// Lưu ý chiều: lia máy sang PHẢI thì người trong khung trôi sang TRÁI;
/// ngửa máy LÊN thì người trôi XUỐNG.
final class GuidanceEngine: ObservableObject {
    @Published private(set) var current: Hint?
    @Published private(set) var others: [Hint] = []
    @Published private(set) var ready = false
    /// Đường dọc mà người nên đứng vào (để vẽ gợi ý), nếu đang lệch.
    @Published private(set) var targetX: CGFloat?
    /// Đường dọc người đang được "neo" vào (kể cả khi đã đúng) — để đặt bóng dáng mẫu.
    @Published private(set) var anchorX: CGFloat?

    // Làm mượt số đo để mũi tên không nhảy lung tung.
    private var smooth: [String: CGFloat] = [:]
    private var active: Set<String> = []
    private var candidate: Hint?
    private var candidateSince: CFTimeInterval = 0
    private var cleanSince: CFTimeInterval?
    private var lastPersonSeen: CFTimeInterval = 0

    private let switchDelay: CFTimeInterval = 0.35
    private let readyDelay: CFTimeInterval = 0.4

    /// - poseHint: lời nhắc chỉnh dáng cho vợ (từ PoseMatcher), ưu tiên thấp nhất —
    ///   người cầm máy sửa khung hình trước, rồi mới tới vợ sửa dáng.
    func update(result: AnalysisResult, pitch: Double, roll: Double, shot: ShotType, poseHint: Hint? = nil) {
        let now = CACurrentMediaTime()
        var hints: [Hint] = []
        var newTargetX: CGFloat?
        var newAnchorX: CGFloat?

        // 1. Máy có thẳng không (dùng cảm biến, luôn tin cậy hơn chân trời trong ảnh).
        let tilt = CGFloat(roll)
        if check("level", abs(tilt), enter: 2.5, exit: 1.0) {
            hints.append(Hint(kind: .level,
                              symbol: tilt > 0 ? "arrow.counterclockwise" : "arrow.clockwise",
                              title: "Xoay thẳng máy",
                              detail: String(format: "Đang nghiêng %.0f°", abs(tilt))))
        }

        let j = result.joints
        let hasPerson = result.personBox != nil || j.count >= 4
        if hasPerson { lastPersonSeen = now }

        if !hasPerson {
            smooth.removeAll()
            if now - lastPersonSeen > 0.6 {
                hints.append(Hint(kind: .noPerson, symbol: "person.fill.questionmark",
                                  title: "Chưa thấy người",
                                  detail: "Hướng máy về phía vợ, đứng cách 3–5 m"))
            }
        } else {
            let m = measure(result)

            // 2. Khoảng cách: người to/nhỏ so với khung.
            if let h = distanceHint(m, shot) { hints.append(h) }

            // 3. Độ cao máy (suy từ góc chúc/ngửa).
            if let h = heightHint(pitch: pitch, shot: shot) { hints.append(h) }

            // 4. Khoảng trống trên đầu / vị trí chân.
            if let h = framingHint(m, shot) { hints.append(h) }

            // 5. Bố cục ngang (đường 1/3).
            let (h, anchor) = panHint(m, shot)
            newAnchorX = anchor
            if let h { hints.append(h); newTargetX = anchor }

            if let poseHint { hints.append(poseHint) }
        }

        hints.sort { $0.kind < $1.kind }
        publish(hints, hasPerson: hasPerson, now: now)
        if targetX != newTargetX { targetX = newTargetX }
        if anchorX != newAnchorX { anchorX = newAnchorX }
    }

    // MARK: - Số đo

    private struct Metrics {
        var headTop: CGFloat      // đỉnh đầu
        var neckY: CGFloat?
        var hipY: CGFloat?
        var feetY: CGFloat?       // mắt cá thấp nhất
        var kneesSeen: Bool
        var centerX: CGFloat
        var facing: CGFloat       // >0 nhìn sang phải khung, <0 sang trái
    }

    private func measure(_ r: AnalysisResult) -> Metrics {
        let j = r.joints
        let box = r.personBox

        var headTop: CGFloat
        if let nose = j[.nose], let neck = j[.neck] {
            headTop = nose.y - 0.9 * max(0, neck.y - nose.y)
            if let b = box { headTop = min(headTop, b.minY) }
        } else {
            headTop = box?.minY ?? 0
        }

        let hips = [j[.leftHip], j[.rightHip]].compactMap { $0 }
        let hipY = j[.root]?.y ?? (hips.isEmpty ? nil : hips.map(\.y).reduce(0, +) / CGFloat(hips.count))
        let feetY = [j[.leftAnkle], j[.rightAnkle]].compactMap { $0?.y }.max()
        let centerX = j[.neck]?.x ?? box?.midX ?? 0.5

        var facing: CGFloat = 0
        if let nose = j[.nose], let neck = j[.neck] { facing = nose.x - neck.x }

        return Metrics(
            headTop: s("head", headTop),
            neckY: j[.neck].map { s("neck", $0.y) },
            hipY: hipY.map { s("hip", $0) },
            feetY: feetY.map { s("feet", $0) },
            kneesSeen: j[.leftKnee] != nil || j[.rightKnee] != nil,
            centerX: s("cx", centerX),
            facing: s("face", facing)
        )
    }

    // MARK: - Luật

    private func distanceHint(_ m: Metrics, _ shot: ShotType) -> Hint? {
        let back = { (why: String) in
            Hint(kind: .distance, symbol: "arrow.down.right.and.arrow.up.left", title: "Lùi lại", detail: why)
        }
        let closer = { (why: String) in
            Hint(kind: .distance, symbol: "arrow.up.left.and.arrow.down.right", title: "Lại gần hơn", detail: why)
        }

        switch shot {
        case .fullBody:
            guard let feet = m.feetY, feet < 0.98 else {
                return back(m.kneesSeen ? "Đang cắt mất bàn chân" : "Chưa thấy chân — cần cả người trong khung")
            }
            let span = feet - m.headTop
            if check("distFar", span, enter: 0.88, exit: 0.84) { return back("Người chiếm \(pct(span)) khung, nên ~75%") }
            if check("distNear", 0.6 - span, enter: 0, exit: -0.05) { return closer("Người chỉ chiếm \(pct(span)) khung") }

        case .halfBody:
            guard let hip = m.hipY, hip < 0.95 else {
                return back("Cần thấy tới hông")
            }
            let span = hip - m.headTop
            if check("distFar", span, enter: 0.84, exit: 0.8) { return back("Nửa người đang quá to") }
            if check("distNear", 0.5 - span, enter: 0, exit: -0.04) { return closer("Nửa người đang quá nhỏ") }

        case .closeUp:
            guard let neck = m.neckY else { return nil }
            let head = neck - m.headTop
            if check("distFar", head, enter: 0.45, exit: 0.41) { return back("Mặt đang quá sát") }
            if check("distNear", 0.24 - head, enter: 0, exit: -0.03) { return closer("Mặt nên chiếm ~1/3 khung") }
        }
        return nil
    }

    private func heightHint(pitch: Double, shot: ShotType) -> Hint? {
        switch shot {
        case .fullBody:
            if check("lowCam", -pitch, enter: 10, exit: 6) {
                return Hint(kind: .height, symbol: "arrow.down", title: "Hạ máy xuống ngang hông",
                            detail: "Máy chúc xuống làm chân trông ngắn")
            }
            if check("tooUp", pitch, enter: 20, exit: 15) {
                return Hint(kind: .height, symbol: "chevron.down.2", title: "Bớt ngửa máy",
                            detail: "Ngửa quá làm méo người")
            }
        case .halfBody:
            if check("lowCam", -pitch, enter: 14, exit: 9) {
                return Hint(kind: .height, symbol: "arrow.down", title: "Hạ máy xuống ngang ngực",
                            detail: "Đừng chụp từ trên xuống")
            }
        case .closeUp:
            if check("highCam", pitch, enter: 8, exit: 4) {
                return Hint(kind: .height, symbol: "arrow.up", title: "Nâng máy lên ngang mắt",
                            detail: "Chụp từ dưới lên dễ lộ cằm")
            }
            if check("lowCam", -pitch, enter: 22, exit: 16) {
                return Hint(kind: .height, symbol: "arrow.down", title: "Hạ máy xuống một chút",
                            detail: "Hơi cao quá, mặt bị ngắn")
            }
        }
        return nil
    }

    private func framingHint(_ m: Metrics, _ shot: ShotType) -> Hint? {
        if check("headCut", 0.03 - m.headTop, enter: 0, exit: -0.02) {
            return Hint(kind: .framing, symbol: "chevron.up.2", title: "Ngửa máy lên chút",
                        detail: "Đang sát/cắt đỉnh đầu")
        }
        let maxHeadroom: CGFloat = shot == .fullBody ? 0.3 : 0.2
        if check("headroom", m.headTop - maxHeadroom, enter: 0, exit: -0.04) {
            return Hint(kind: .framing, symbol: "chevron.down.2", title: "Chúc máy xuống chút",
                        detail: "Thừa nhiều khoảng trống trên đầu")
        }
        if shot == .fullBody, let feet = m.feetY, check("feetHigh", 0.8 - feet, enter: 0, exit: -0.04) {
            return Hint(kind: .framing, symbol: "chevron.up.2", title: "Ngửa máy lên chút",
                        detail: "Để chân sát mép dưới → chân dài hơn")
        }
        return nil
    }

    private func panHint(_ m: Metrics, _ shot: ShotType) -> (Hint?, CGFloat?) {
        let x = m.centerX
        let targets: [CGFloat]
        if shot == .closeUp {
            targets = [1.0 / 3, 0.5, 2.0 / 3]
        } else if m.facing > 0.025 {
            targets = [1.0 / 3]              // nhìn sang phải -> đứng 1/3 trái, chừa chỗ phía trước mặt
        } else if m.facing < -0.025 {
            targets = [2.0 / 3]
        } else {
            targets = [1.0 / 3, 0.5, 2.0 / 3]
        }
        let t = targets.min(by: { abs($0 - x) < abs($1 - x) })!
        let off = x - t
        guard check("pan", abs(off), enter: 0.08, exit: 0.04) else { return (nil, t) }

        let why = t == 0.5 ? "Đưa vợ vào giữa" : (t < 0.5 ? "Đưa vợ vào đường 1/3 bên trái" : "Đưa vợ vào đường 1/3 bên phải")
        let face = targets.count == 1 ? " (chừa chỗ phía vợ nhìn)" : ""
        // Người lệch phải so với đích -> lia máy sang phải.
        let hint = off > 0
            ? Hint(kind: .pan, symbol: "arrow.right", title: "Lia máy sang phải", detail: why + face)
            : Hint(kind: .pan, symbol: "arrow.left", title: "Lia máy sang trái", detail: why + face)
        return (hint, t)
    }

    // MARK: - Helpers

    /// Ngưỡng có trễ: bật khi value > enter, chỉ tắt khi value < exit.
    private func check(_ key: String, _ value: CGFloat, enter: CGFloat, exit: CGFloat) -> Bool {
        let on = active.contains(key) ? value > exit : value > enter
        if on { active.insert(key) } else { active.remove(key) }
        return on
    }

    private func check(_ key: String, _ value: Double, enter: Double, exit: Double) -> Bool {
        check(key, CGFloat(value), enter: CGFloat(enter), exit: CGFloat(exit))
    }

    private func s(_ key: String, _ v: CGFloat, alpha: CGFloat = 0.3) -> CGFloat {
        let out = smooth[key].map { $0 + (v - $0) * alpha } ?? v
        smooth[key] = out
        return out
    }

    private func pct(_ v: CGFloat) -> String { "\(Int((v * 100).rounded()))%" }

    private func publish(_ hints: [Hint], hasPerson: Bool, now: CFTimeInterval) {
        let top = hints.first

        // Đổi hướng dẫn chính chỉ khi ứng viên mới giữ ổn định một lúc.
        if top != candidate {
            candidate = top
            candidateSince = now
        }
        if current == nil || now - candidateSince >= switchDelay || top?.kind == current?.kind {
            if current != candidate { current = candidate }
        }
        let rest = Array(hints.dropFirst())
        if rest != others { others = rest }

        // Sẵn sàng: có người và không còn lỗi nào trong một lúc.
        if hasPerson && hints.isEmpty {
            if cleanSince == nil { cleanSince = now }
            if !ready, let since = cleanSince, now - since >= readyDelay {
                ready = true
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        } else {
            cleanSince = nil
            if ready { ready = false }
        }
    }
}
