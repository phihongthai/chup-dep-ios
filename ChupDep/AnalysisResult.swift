import CoreGraphics
import Vision

/// Kết quả phân tích của một khung hình. Toạ độ đều chuẩn hoá 0...1,
/// gốc ở góc TRÊN-TRÁI của ảnh dọc (đã đổi từ hệ toạ độ của Vision).
struct AnalysisResult {
    struct SceneLabel: Identifiable {
        let id: String
        let confidence: Float
    }

    var frameID = 0
    /// Tăng mỗi lần chạy nhận diện cảnh (≈ 2 lần/giây).
    var classifyID = 0
    /// Top nhãn đã lọc, để hiển thị debug.
    var sceneLabels: [SceneLabel] = []
    /// Nhiều nhãn hơn, ngưỡng thấp hơn, để chấm điểm loại cảnh.
    var rawLabels: [SceneLabel] = []
    var joints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    var personBox: CGRect?
    /// Góc chân trời Vision phát hiện (độ). Dương = nghiêng ngược chiều kim đồng hồ.
    var horizonAngle: Double?
    /// Kích thước ảnh (đã xoay dọc) mà Vision phân tích.
    var imageSize: CGSize = .zero
    var analysisMs: Double = 0
    var fps: Double = 0

    /// Phần trăm chiều cao khung hình mà người đang chiếm.
    var personHeightRatio: Double? {
        personBox.map { Double($0.height) }
    }
}

enum Skeleton {
    typealias J = VNHumanBodyPoseObservation.JointName

    static let bones: [(J, J)] = [
        (.nose, .neck),
        (.nose, .leftEye), (.nose, .rightEye),
        (.leftEye, .leftEar), (.rightEye, .rightEar),
        (.neck, .leftShoulder), (.neck, .rightShoulder),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.neck, .root),
        (.root, .leftHip), (.root, .rightHip),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]
}
