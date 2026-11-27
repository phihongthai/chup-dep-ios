import CoreGraphics
import Vision

typealias J = VNHumanBodyPoseObservation.JointName

/// Khung xương mẫu trong hệ toạ độ "thân người":
/// y: 0 = đỉnh đầu, 1 = gót chân của người đứng thẳng; x: 0 = giữa người, cùng đơn vị với y.
/// Quy ước như Vision: "left" là bên trái CỦA NGƯỜI (nhìn trực diện thì nằm bên phải ảnh, x > 0).
struct PoseSkeleton {
    var joints: [J: CGPoint]

    var minY: CGFloat { 0 }
    var maxY: CGFloat { (joints.values.map(\.y).max() ?? 1) + 0.03 }

    func with(_ changes: [J: (CGFloat, CGFloat)], remove: [J] = []) -> PoseSkeleton {
        var j = joints
        for (k, v) in changes { j[k] = CGPoint(x: v.0, y: v.1) }
        for k in remove { j[k] = nil }
        return PoseSkeleton(joints: j)
    }

    /// Nhìn từ phía sau: hình dáng giữ nguyên, nhưng bên trái/phải của người đổi phía trong ảnh.
    func fromBehind() -> PoseSkeleton {
        let swap: [J: J] = [
            .leftEye: .rightEye, .rightEye: .leftEye, .leftEar: .rightEar, .rightEar: .leftEar,
            .leftShoulder: .rightShoulder, .rightShoulder: .leftShoulder,
            .leftElbow: .rightElbow, .rightElbow: .leftElbow, .leftWrist: .rightWrist, .rightWrist: .leftWrist,
            .leftHip: .rightHip, .rightHip: .leftHip, .leftKnee: .rightKnee, .rightKnee: .leftKnee,
            .leftAnkle: .rightAnkle, .rightAnkle: .leftAnkle,
        ]
        var out: [J: CGPoint] = [:]
        for (k, p) in joints { out[swap[k] ?? k] = p }
        return PoseSkeleton(joints: out)
    }
}

enum BasePose {
    static let standing = PoseSkeleton(joints: [
        .nose: CGPoint(x: 0, y: 0.075),
        .leftEye: CGPoint(x: 0.02, y: 0.062), .rightEye: CGPoint(x: -0.02, y: 0.062),
        .leftEar: CGPoint(x: 0.045, y: 0.07), .rightEar: CGPoint(x: -0.045, y: 0.07),
        .neck: CGPoint(x: 0, y: 0.15),
        .leftShoulder: CGPoint(x: 0.1, y: 0.18), .rightShoulder: CGPoint(x: -0.1, y: 0.18),
        .leftElbow: CGPoint(x: 0.12, y: 0.33), .rightElbow: CGPoint(x: -0.12, y: 0.33),
        .leftWrist: CGPoint(x: 0.12, y: 0.46), .rightWrist: CGPoint(x: -0.12, y: 0.46),
        .root: CGPoint(x: 0, y: 0.52),
        .leftHip: CGPoint(x: 0.065, y: 0.52), .rightHip: CGPoint(x: -0.065, y: 0.52),
        .leftKnee: CGPoint(x: 0.06, y: 0.74), .rightKnee: CGPoint(x: -0.06, y: 0.74),
        .leftAnkle: CGPoint(x: 0.06, y: 0.96), .rightAnkle: CGPoint(x: -0.06, y: 0.96),
    ])

    /// Đứng dồn trọng tâm 1 chân, tay chống hông.
    static let handOnHip = standing.with([
        .leftHip: (0.065, 0.51), .rightHip: (-0.065, 0.53),
        .leftElbow: (0.18, 0.35), .leftWrist: (0.08, 0.49),
        .leftKnee: (0.02, 0.74), .leftAnkle: (0.03, 0.96),
        .rightKnee: (-0.07, 0.75), .rightAnkle: (-0.07, 0.97),
        .nose: (0.01, 0.077),
    ])

    /// Bước đi về phía máy.
    static let walking = standing.with([
        .leftKnee: (0.07, 0.71), .leftAnkle: (0.09, 0.9),
        .rightKnee: (-0.05, 0.75), .rightAnkle: (-0.07, 0.97),
        .rightElbow: (-0.14, 0.32), .rightWrist: (-0.13, 0.44),
        .leftElbow: (0.1, 0.34), .leftWrist: (0.06, 0.45),
    ])

    /// Dang hai tay hình chữ V.
    static let armsOpen = standing.with([
        .leftElbow: (0.2, 0.1), .leftWrist: (0.29, 0.02),
        .rightElbow: (-0.2, 0.1), .rightWrist: (-0.29, 0.02),
        .leftAnkle: (0.09, 0.96), .rightAnkle: (-0.09, 0.96),
        .leftKnee: (0.075, 0.74), .rightKnee: (-0.075, 0.74),
    ])

    /// Một tay vuốt tóc, đầu hơi nghiêng.
    static let touchHair = handOnHip.with([
        .leftElbow: (0.17, 0.1), .leftWrist: (0.05, 0.035),
        .nose: (-0.01, 0.077), .leftEye: (0.012, 0.06), .rightEye: (-0.028, 0.066),
    ])

    /// Hai tay giữ vành mũ.
    static let holdHat = standing.with([
        .leftElbow: (0.15, 0.11), .leftWrist: (0.06, 0.02),
        .rightElbow: (-0.15, 0.11), .rightWrist: (-0.06, 0.02),
        .leftKnee: (0.02, 0.74), .leftAnkle: (0.03, 0.96),
    ])

    /// Ngồi (trên đá, bậc thềm, bãi cát), hai gối co lên.
    static let sitting = standing.with([
        .root: (0, 0.52), .leftHip: (0.07, 0.52), .rightHip: (-0.07, 0.52),
        .leftKnee: (0.13, 0.42), .rightKnee: (-0.01, 0.44),
        .leftAnkle: (0.14, 0.68), .rightAnkle: (0.0, 0.7),
        .leftElbow: (0.15, 0.32), .leftWrist: (0.13, 0.41),
        .rightElbow: (-0.11, 0.33), .rightWrist: (-0.02, 0.42),
    ])

    /// Quay lưng, ngoái đầu lại.
    static let lookBack: PoseSkeleton = standing.fromBehind().with([
        .nose: (0.05, 0.08), .rightEye: (0.035, 0.064), .rightEar: (0.0, 0.07),
        .rightElbow: (0.13, 0.33), .rightWrist: (0.1, 0.45),
        .leftKnee: (-0.03, 0.74), .leftAnkle: (-0.02, 0.96),
    ], remove: [.leftEye, .leftEar])

    /// Tựa tường / gốc cây, bắt chéo chân.
    static let leaning = standing.with([
        .nose: (0.03, 0.075), .leftEye: (0.05, 0.062), .rightEye: (0.01, 0.062),
        .leftEar: (0.075, 0.07), .rightEar: (-0.015, 0.07),
        .neck: (0.025, 0.15), .leftShoulder: (0.125, 0.185), .rightShoulder: (-0.075, 0.175),
        .rightElbow: (-0.1, 0.33), .rightWrist: (-0.05, 0.47),
        .leftElbow: (0.15, 0.34), .leftWrist: (0.13, 0.47),
        .leftKnee: (-0.01, 0.74), .leftAnkle: (-0.08, 0.96),
        .rightKnee: (-0.06, 0.74), .rightAnkle: (-0.02, 0.96),
    ])

    /// Đứng nghiêng người, nhìn ra xa.
    static let profile = PoseSkeleton(joints: [
        .nose: CGPoint(x: 0.06, y: 0.08), .leftEye: CGPoint(x: 0.045, y: 0.065), .leftEar: CGPoint(x: 0.0, y: 0.072),
        .neck: CGPoint(x: 0.01, y: 0.15),
        .leftShoulder: CGPoint(x: 0.035, y: 0.18), .rightShoulder: CGPoint(x: -0.03, y: 0.18),
        .leftElbow: CGPoint(x: 0.03, y: 0.33), .rightElbow: CGPoint(x: -0.03, y: 0.33),
        .leftWrist: CGPoint(x: 0.07, y: 0.45), .rightWrist: CGPoint(x: -0.01, y: 0.46),
        .root: CGPoint(x: 0, y: 0.52), .leftHip: CGPoint(x: 0.03, y: 0.52), .rightHip: CGPoint(x: -0.03, y: 0.52),
        .leftKnee: CGPoint(x: 0.04, y: 0.74), .rightKnee: CGPoint(x: -0.02, y: 0.74),
        .leftAnkle: CGPoint(x: 0.06, y: 0.96), .rightAnkle: CGPoint(x: -0.04, y: 0.96),
    ])

    /// Cầm váy xoay, hai tay xoè thấp.
    static let twirl = standing.with([
        .leftElbow: (0.17, 0.3), .leftWrist: (0.25, 0.39),
        .rightElbow: (-0.17, 0.3), .rightWrist: (-0.25, 0.39),
        .leftKnee: (0.0, 0.74), .leftAnkle: (-0.02, 0.95),
        .nose: (0.015, 0.078),
    ])

    /// Ngồi xổm giữa hoa, tay chạm bông.
    static let crouch = standing.with([
        .root: (0, 0.5), .leftHip: (0.07, 0.5), .rightHip: (-0.07, 0.5),
        .leftKnee: (0.14, 0.4), .rightKnee: (-0.12, 0.42),
        .leftAnkle: (0.1, 0.64), .rightAnkle: (-0.08, 0.64),
        .leftElbow: (0.2, 0.3), .leftWrist: (0.27, 0.42),
        .rightElbow: (-0.13, 0.32), .rightWrist: (-0.1, 0.42),
    ])

    /// Chống cằm (cận mặt / nửa người).
    static let chinRest = standing.with([
        .leftElbow: (0.1, 0.36), .leftWrist: (0.02, 0.15),
        .nose: (0.0, 0.08), .leftEye: (0.018, 0.066), .rightEye: (-0.022, 0.06),
    ])

    /// Ngồi bàn, hai tay ôm ly.
    static let holdCup = standing.with([
        .leftElbow: (0.13, 0.36), .leftWrist: (0.025, 0.33),
        .rightElbow: (-0.13, 0.36), .rightWrist: (-0.025, 0.33),
        .nose: (0.02, 0.078),
    ])
}

/// Một gợi ý dáng cụ thể cho một loại cảnh.
struct PoseSuggestion: Identifiable, Equatable {
    let id: String
    let name: String
    /// Câu dặn vợ (đọc to được).
    let instruction: String
    let shot: ShotType
    let skeleton: PoseSkeleton

    static func == (a: PoseSuggestion, b: PoseSuggestion) -> Bool { a.id == b.id }
}

enum PoseLibrary {
    private static func p(_ id: String, _ name: String, _ shot: ShotType, _ s: PoseSkeleton, _ text: String) -> PoseSuggestion {
        PoseSuggestion(id: id, name: name, instruction: text, shot: shot, skeleton: s)
    }

    static func poses(for scene: SceneCategory) -> [PoseSuggestion] {
        let B = BasePose.self
        switch scene {
        case .beach:
            return [
                p("beach-open", "Dang tay", .fullBody, B.armsOpen, "Dang rộng hai tay, ngửa mặt đón gió, cười thật tươi."),
                p("beach-walk", "Đi mép nước", .fullBody, B.walking, "Đi chân trần dọc mép nước, mắt nhìn xuống chân, bước chậm."),
                p("beach-back", "Ngoái lại", .fullBody, B.lookBack, "Quay lưng ra biển, đi vài bước rồi ngoái đầu lại cười."),
                p("beach-hat", "Giữ mũ", .halfBody, B.holdHat, "Hai tay giữ vành mũ, nghiêng đầu nhẹ, nhìn xa."),
                p("beach-sit", "Ngồi cát", .fullBody, B.sitting, "Ngồi trên cát, co gối, tay để lên gối, nhìn ra biển."),
                p("beach-twirl", "Xoay váy", .fullBody, B.twirl, "Cầm hai bên váy, xoay nhẹ một vòng."),
            ]
        case .mountain:
            return [
                p("mt-open", "Dang tay", .fullBody, B.armsOpen, "Đứng trên chỗ cao, dang tay hướng ra thung lũng."),
                p("mt-profile", "Nhìn xa", .fullBody, B.profile, "Đứng nghiêng người, nhìn ra phía núi xa."),
                p("mt-sit", "Ngồi đá", .fullBody, B.sitting, "Ngồi trên tảng đá, co một chân, nhìn ra xa."),
                p("mt-back", "Ngoái lại", .fullBody, B.lookBack, "Quay lưng về phía núi, ngoái đầu lại cười."),
                p("mt-hip", "Chống hông", .fullBody, B.handOnHip, "Đứng dồn trọng tâm một chân, tay chống hông."),
            ]
        case .flowers:
            return [
                p("fl-hair", "Vuốt tóc", .halfBody, B.touchHair, "Một tay vuốt tóc, nghiêng đầu, cười mỉm."),
                p("fl-crouch", "Ngồi giữa hoa", .fullBody, B.crouch, "Ngồi xổm giữa hoa, tay chạm nhẹ một bông, nhìn bông hoa."),
                p("fl-profile", "Nghiêng người", .halfBody, B.profile, "Đứng nghiêng, cúi nhẹ ngửi hoa."),
                p("fl-twirl", "Xoay váy", .fullBody, B.twirl, "Cầm váy xoay nhẹ giữa cánh đồng."),
                p("fl-chin", "Hoa sát má", .closeUp, B.chinRest, "Cầm một bông hoa đưa sát má, nhìn thẳng vào máy."),
            ]
        case .forest:
            return [
                p("fo-walk", "Đi lối mòn", .fullBody, B.walking, "Đi chậm trên lối mòn, nhìn xuống đất như đang dạo."),
                p("fo-lean", "Tựa gốc cây", .fullBody, B.leaning, "Tựa lưng vào gốc cây, bắt chéo chân, nhìn lên tán lá."),
                p("fo-back", "Ngoái lại", .fullBody, B.lookBack, "Đi vào lối nhỏ rồi ngoái đầu lại."),
                p("fo-hair", "Vuốt tóc", .halfBody, B.touchHair, "Đứng chỗ có nắng, vuốt tóc, nhắm mắt cảm nhận."),
                p("fo-hip", "Chống hông", .fullBody, B.handOnHip, "Đứng giữa lối đi, tay chống hông, nhìn vào máy."),
            ]
        case .water:
            return [
                p("wa-profile", "Nhìn mặt nước", .fullBody, B.profile, "Đứng nghiêng bên mép nước, nhìn ra xa."),
                p("wa-sit", "Ngồi mép nước", .fullBody, B.sitting, "Ngồi ở mép hồ hoặc cầu gỗ, nhìn xuống mặt nước."),
                p("wa-back", "Ngoái lại", .fullBody, B.lookBack, "Quay lưng ra hồ, ngoái lại cười."),
                p("wa-hat", "Giữ mũ", .halfBody, B.holdHat, "Hai tay giữ mũ, nghiêng đầu, nhìn ra mặt nước."),
            ]
        case .street:
            return [
                p("st-walk", "Bước qua phố", .fullBody, B.walking, "Bước đi tự nhiên như đang dạo phố, không nhìn máy."),
                p("st-lean", "Tựa tường", .fullBody, B.leaning, "Tựa vai vào tường, bắt chéo chân, cười nhẹ."),
                p("st-back", "Ngoái lại", .fullBody, B.lookBack, "Đi về phía trước rồi ngoái đầu lại nhìn máy."),
                p("st-profile", "Ngắm đèn lồng", .halfBody, B.profile, "Đứng nghiêng, ngước nhìn đèn lồng hoặc ô cửa."),
                p("st-hat", "Giữ mũ", .halfBody, B.holdHat, "Hai tay chạm vành mũ, cười với máy."),
            ]
        case .architecture:
            return [
                p("ar-hip", "Chống hông", .fullBody, B.handOnHip, "Đứng giữa cửa hoặc cột, tay chống hông, nhìn vào máy."),
                p("ar-lean", "Tựa cột", .fullBody, B.leaning, "Tựa vào cột hoặc khung cửa, bắt chéo chân."),
                p("ar-walk", "Bước cầu thang", .fullBody, B.walking, "Bước lên một bậc cầu thang, quay mặt nhìn máy."),
                p("ar-profile", "Ngắm công trình", .fullBody, B.profile, "Đứng nghiêng, ngước nhìn lên công trình."),
                p("ar-open", "Dang tay", .fullBody, B.armsOpen, "Đứng chính giữa, dang tay cân đối."),
            ]
        case .cafe:
            return [
                p("ca-cup", "Ôm ly", .halfBody, B.holdCup, "Hai tay ôm ly, nhìn ra cửa sổ, cười mỉm."),
                p("ca-chin", "Chống cằm", .closeUp, B.chinRest, "Chống cằm lên tay, nhìn thẳng vào máy."),
                p("ca-hair", "Vuốt tóc", .halfBody, B.touchHair, "Vuốt tóc ra sau tai, nhìn xuống bàn."),
                p("ca-profile", "Nhìn cửa sổ", .halfBody, B.profile, "Quay mặt ra cửa sổ cho ánh sáng chiếu vào mặt."),
            ]
        case .sunset:
            return [
                p("su-profile", "Bóng nghiêng", .fullBody, B.profile, "Đứng nghiêng, ngước mặt nhẹ — ngược sáng tạo bóng đổ đẹp."),
                p("su-open", "Dang tay", .fullBody, B.armsOpen, "Dang tay về phía mặt trời."),
                p("su-hat", "Giữ mũ", .halfBody, B.holdHat, "Giữ vành mũ, quay mặt về phía nắng."),
                p("su-walk", "Bước đi", .fullBody, B.walking, "Đi chậm về phía máy, tóc bay trong nắng."),
            ]
        case .night:
            return [
                p("ni-hip", "Chống hông", .fullBody, B.handOnHip, "Đứng gần đèn, tay chống hông, đứng thật yên."),
                p("ni-chin", "Chống cằm", .closeUp, B.chinRest, "Đứng sát nguồn sáng, chống cằm, nhìn vào máy."),
                p("ni-back", "Ngoái lại", .halfBody, B.lookBack, "Quay lưng về phía đèn, ngoái lại cười."),
            ]
        case .general:
            return [
                p("ge-hip", "Chống hông", .fullBody, B.handOnHip, "Đứng dồn trọng tâm một chân, tay chống hông, cười."),
                p("ge-walk", "Bước đi", .fullBody, B.walking, "Bước đi tự nhiên về phía máy."),
                p("ge-hair", "Vuốt tóc", .halfBody, B.touchHair, "Một tay vuốt tóc, nghiêng đầu."),
                p("ge-back", "Ngoái lại", .fullBody, B.lookBack, "Quay lưng rồi ngoái đầu lại cười."),
                p("ge-profile", "Nhìn xa", .halfBody, B.profile, "Đứng nghiêng người, nhìn ra xa."),
                p("ge-chin", "Chống cằm", .closeUp, B.chinRest, "Chống cằm, nhìn thẳng vào máy."),
            ]
        }
    }
}
