import AVFoundation
import SwiftUI

/// Hiển thị hình từ camera. Dùng resizeAspect (4:3, có viền đen) để khớp đúng ảnh chụp ra.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        if let conn = view.previewLayer.connection, conn.isVideoRotationAngleSupported(90) {
            conn.videoRotationAngle = 90
        }
    }
}

/// Đổi toạ độ chuẩn hoá của ảnh sang toạ độ màn hình, theo kiểu aspect-fit
/// (khớp với `.resizeAspect` của preview).
struct FrameMapper {
    let imageSize: CGSize
    let viewSize: CGSize

    var displayRect: CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: viewSize) }
        let scale = min(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let w = imageSize.width * scale, h = imageSize.height * scale
        return CGRect(x: (viewSize.width - w) / 2, y: (viewSize.height - h) / 2, width: w, height: h)
    }

    func point(_ p: CGPoint) -> CGPoint {
        let r = displayRect
        return CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height)
    }

    func rect(_ n: CGRect) -> CGRect {
        let r = displayRect
        return CGRect(x: r.minX + n.minX * r.width, y: r.minY + n.minY * r.height,
                      width: n.width * r.width, height: n.height * r.height)
    }
}
