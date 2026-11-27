import CoreMotion
import Foundation

/// Đọc góc cầm máy từ cảm biến trọng lực.
/// Cố ý KHÔNG phải ObservableObject: giá trị được đọc khi phân tích khung hình,
/// nên cảm biến đổi không bắt cả màn hình vẽ lại.
final class MotionManager {
    /// Camera chúc lên (+) / chúc xuống (−), độ. 0 = nhìn thẳng ngang.
    private(set) var pitch: Double = 0
    /// Máy nghiêng sang phải (+) / trái (−), độ. 0 = thẳng đứng.
    private(set) var roll: Double = 0
    private(set) var available = false

    private let manager = CMMotionManager()

    func start() {
        guard manager.isDeviceMotionAvailable else { return }
        available = true
        manager.deviceMotionUpdateInterval = 1.0 / 15
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let g = motion?.gravity else { return }
            // Máy dựng dọc: gravity ≈ (0, -1, 0). Úp màn hình lên trời (camera
            // nhìn xuống đất): gravity.z ≈ -1.
            self.pitch = asin(max(-1, min(1, g.z))) * 180 / .pi
            self.roll = atan2(g.x, -g.y) * 180 / .pi
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}
