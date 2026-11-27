import CoreVideo
import Foundation
import QuartzCore
import Vision

/// Chạy các request Vision trên từng khung hình camera.
/// Gọi `analyze` trên cùng một hàng đợi nối tiếp (queue của video output).
final class VisionAnalyzer {
    private let poseRequest = VNDetectHumanBodyPoseRequest()
    private let humanRequest: VNDetectHumanRectanglesRequest = {
        let r = VNDetectHumanRectanglesRequest()
        r.upperBodyOnly = false
        return r
    }()
    private let classifyRequest = VNClassifyImageRequest()
    private let horizonRequest = VNDetectHorizonRequest()

    // Nhận diện cảnh tốn hơn và cảnh ít thay đổi -> chạy thưa hơn.
    private let classifyInterval: CFTimeInterval = 0.5
    private let horizonInterval: CFTimeInterval = 0.33
    /// Khung người ít đổi và đã có khung xương bù -> chạy thưa.
    private let humanInterval: CFTimeInterval = 0.25
    private var lastHuman: CFTimeInterval = 0
    private var lastHumanBox: CGRect?
    private var lastClassify: CFTimeInterval = 0
    private var lastHorizon: CFTimeInterval = 0
    private var lastFrame: CFTimeInterval = 0
    private var smoothedFps: Double = 0
    private var frameCounter = 0
    private var classifyCounter = 0
    private var lastRawLabels: [AnalysisResult.SceneLabel] = []

    private var lastSceneLabels: [AnalysisResult.SceneLabel] = []
    private var lastHorizonAngle: Double?

    /// Từ khoá bị bỏ qua vì quá chung chung, không nói gì về phong cảnh.
    private let ignoredLabels: Set<String> = [
        "people", "adult", "person", "clothing", "portrait", "selfie", "hand",
        "face", "hair", "consumer_electronics", "screen", "machine",
    ]

    func analyze(pixelBuffer: CVPixelBuffer) -> AnalysisResult {
        let start = CACurrentMediaTime()
        var requests: [VNRequest] = [poseRequest]
        let runHuman = start - lastHuman >= humanInterval
        if runHuman { requests.append(humanRequest); lastHuman = start }

        let runClassify = start - lastClassify >= classifyInterval
        let runHorizon = start - lastHorizon >= horizonInterval
        if runClassify { requests.append(classifyRequest); lastClassify = start }
        if runHorizon { requests.append(horizonRequest); lastHorizon = start }

        // Buffer đã được xoay dọc ở AVCaptureConnection nên orientation = .up.
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        try? handler.perform(requests)

        var result = AnalysisResult()
        frameCounter &+= 1
        result.frameID = frameCounter
        result.imageSize = CGSize(width: CVPixelBufferGetWidth(pixelBuffer),
                                  height: CVPixelBufferGetHeight(pixelBuffer))

        // --- Dáng người ---
        if let pose = poseRequest.results?.max(by: { poseArea($0) < poseArea($1) }),
           let points = try? pose.recognizedPoints(.all) {
            for (name, p) in points where p.confidence > 0.3 {
                result.joints[name] = CGPoint(x: p.location.x, y: 1 - p.location.y)
            }
        }

        // --- Khung người ---
        if runHuman {
            lastHumanBox = humanRequest.results?
                .max(by: { area($0.boundingBox) < area($1.boundingBox) })
                .map { flip($0.boundingBox) }
        }
        if let box = lastHumanBox { // cũ tối đa 0,25 giây
            result.personBox = box
        } else if !result.joints.isEmpty {
            result.personBox = boxFromJoints(result.joints)
        }

        // --- Cảnh ---
        if runClassify, let obs = classifyRequest.results {
            classifyCounter &+= 1
            lastRawLabels = obs
                .filter { $0.confidence > 0.05 }
                .prefix(25)
                .map { .init(id: $0.identifier, confidence: $0.confidence) }
            lastSceneLabels = obs
                .filter { $0.confidence > 0.25 && !ignoredLabels.contains($0.identifier) }
                .prefix(5)
                .map { .init(id: $0.identifier, confidence: $0.confidence) }
        }
        result.sceneLabels = lastSceneLabels
        result.rawLabels = lastRawLabels
        result.classifyID = classifyCounter

        // --- Chân trời ---
        if runHorizon {
            if let h = horizonRequest.results?.first {
                lastHorizonAngle = Double(h.angle) * 180 / .pi
            } else {
                lastHorizonAngle = nil
            }
        }
        result.horizonAngle = lastHorizonAngle

        // --- Thời gian ---
        let end = CACurrentMediaTime()
        result.analysisMs = (end - start) * 1000
        if lastFrame > 0 {
            let instant = 1 / max(end - lastFrame, 0.001)
            smoothedFps = smoothedFps == 0 ? instant : smoothedFps * 0.9 + instant * 0.1
        }
        lastFrame = end
        result.fps = smoothedFps
        return result
    }

    // MARK: - Helpers

    private func area(_ r: CGRect) -> CGFloat { r.width * r.height }

    private func poseArea(_ obs: VNHumanBodyPoseObservation) -> CGFloat {
        guard let pts = try? obs.recognizedPoints(.all).values.filter({ $0.confidence > 0.3 }),
              !pts.isEmpty else { return 0 }
        let xs = pts.map(\.location.x), ys = pts.map(\.location.y)
        return (xs.max()! - xs.min()!) * (ys.max()! - ys.min()!)
    }

    /// Đổi rect từ hệ Vision (gốc dưới-trái) sang gốc trên-trái.
    private func flip(_ r: CGRect) -> CGRect {
        CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height)
    }

    private func boxFromJoints(_ joints: [VNHumanBodyPoseObservation.JointName: CGPoint]) -> CGRect {
        let xs = joints.values.map(\.x), ys = joints.values.map(\.y)
        let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
        // Mũi/mắt nằm dưới đỉnh đầu một chút -> nới phía trên.
        let headPad = (maxY - minY) * 0.08
        return CGRect(x: minX, y: max(0, minY - headPad),
                      width: maxX - minX, height: min(1, maxY - minY + headPad))
    }
}
