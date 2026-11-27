import ImageIO
import UIKit
import Vision

/// Một tấm trong loạt ảnh chụp liên tiếp.
struct BurstShot: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage
    /// Điểm tổng hợp (cao = đẹp hơn).
    let score: Double
    /// Chất lượng khuôn mặt theo Apple (nét, mắt, biểu cảm), 0...1.
    let faceQuality: Double?
    /// nil = không thấy mặt.
    let eyesOpen: Bool?
}

struct Burst: Identifiable {
    let id = UUID()
    let shots: [BurstShot]
    let bestIndex: Int
}

/// Chọn ảnh đẹp nhất trong loạt: ưu tiên mắt mở, mặt nét.
enum BurstPicker {
    static func rank(_ datas: [Data]) -> Burst? {
        let shots = datas.compactMap(analyze)
        guard !shots.isEmpty else { return nil }
        let best = shots.indices.max { shots[$0].score < shots[$1].score } ?? 0
        return Burst(shots: shots, bestIndex: best)
    }

    private static func analyze(_ data: Data) -> BurstShot? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true, // xoay đúng chiều theo EXIF
                  kCGImageSourceThumbnailMaxPixelSize: 1280,
              ] as CFDictionary)
        else { return nil }

        let quality = VNDetectFaceCaptureQualityRequest()
        let landmarks = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([quality, landmarks])

        // Mặt lớn nhất = vợ.
        let face = landmarks.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        let q = quality.results?.max { $0.boundingBox.width < $1.boundingBox.width }?.faceCaptureQuality.map(Double.init)

        var eyesOpen: Bool?
        if let lm = face?.landmarks, let l = lm.leftEye, let r = lm.rightEye {
            let open = (openness(l) + openness(r)) / 2
            eyesOpen = open > 0.17
        }

        var score = q ?? 0.4
        switch eyesOpen {
        case .some(true): score += 0.3
        case .some(false): score -= 0.6
        case nil: break
        }
        return BurstShot(data: data, preview: UIImage(cgImage: cg), score: score,
                         faceQuality: q, eyesOpen: eyesOpen)
    }

    /// Tỉ lệ cao/rộng của viền mắt: mắt nhắm ≈ 0.05–0.1, mở ≈ 0.25–0.4.
    private static func openness(_ eye: VNFaceLandmarkRegion2D) -> Double {
        let pts = eye.normalizedPoints
        guard pts.count >= 4 else { return 0.3 }
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let w = (xs.max()! - xs.min()!), h = (ys.max()! - ys.min()!)
        return w > 0 ? Double(h / w) : 0.3
    }
}
