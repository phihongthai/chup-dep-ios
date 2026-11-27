import AVFoundation
import Photos
import SwiftUI

/// Quản lý AVCaptureSession, đưa từng khung hình qua Vision và chụp ảnh.
final class CameraModel: NSObject, ObservableObject {
    enum Status: Equatable {
        case starting
        case running
        case denied
        case unavailable(String)
    }

    @Published var status: Status = .starting
    @Published var result = AnalysisResult()
    @Published var lastSaveMessage: String?
    /// Loạt ảnh vừa chụp, chờ người dùng xem lại.
    @Published var burst: Burst?
    @Published var isCapturing = false

    /// Số tấm mỗi lần bấm chụp.
    static let burstCount = 5
    private let burstQueue = DispatchQueue(label: "chupdep.burst")
    private var burstData: [Data] = []
    private var burstExpected = 0

    let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "chupdep.session")
    private let videoQueue = DispatchQueue(label: "chupdep.video", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private let analyzer = VisionAnalyzer()

    /// Số lần phân tích mỗi giây. 12 là đủ mượt cho hướng dẫn mà máy không nóng.
    /// Máy nóng lên (thermalState ≥ .serious) thì tự hạ xuống 6.
    private var analysisInterval: CFTimeInterval {
        ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue ? 1.0 / 6 : 1.0 / 12
    }
    private var lastAnalysis: CFTimeInterval = 0
    /// Đọc/ghi trên videoQueue.
    private var analysisPaused = false
    private var configured = false

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted { self?.startSession() } else { self?.status = .denied }
                }
            }
        default:
            status = .denied
        }
    }

    /// Tạm dừng phân tích Vision (camera vẫn chạy), ví dụ khi đang chụp liên tiếp.
    func setAnalysisPaused(_ paused: Bool) {
        videoQueue.async { [weak self] in self?.analysisPaused = paused }
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
    }

    private func startSession() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                if let error = self.configure() {
                    DispatchQueue.main.async { self.status = .unavailable(error) }
                    return
                }
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { self.status = .running }
        }
    }

    /// Trả về thông báo lỗi nếu không cấu hình được.
    private func configure() -> String? {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            return "Không tìm thấy camera sau (simulator không có camera, hãy chạy trên iPhone)."
        }
        guard let input = try? AVCaptureDeviceInput(device: device) else {
            return "Không mở được camera."
        }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // .photo cho khung 4:3 giống app Camera gốc -> thấy gì chụp nấy.
        session.sessionPreset = .photo

        guard session.canAddInput(input) else { return "Không thêm được input camera." }
        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(videoOutput) else { return "Không thêm được video output." }
        session.addOutput(videoOutput)

        if let conn = videoOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
            conn.videoRotationAngle = 90 // buffer dọc -> Vision dùng orientation .up
        }

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
        }
        return nil
    }

    // MARK: - Chụp ảnh

    /// Chụp liên tiếp vài tấm rồi tự chọn tấm đẹp nhất (mắt mở, mặt nét).
    func captureBurst() {
        guard !isCapturing else { return }
        isCapturing = true
        setAnalysisPaused(true) // nhường CPU cho chụp + chấm ảnh
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else {
                DispatchQueue.main.async { self?.isCapturing = false }
                return
            }
            if let conn = self.photoOutput.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90
            }
            self.burstQueue.sync {
                self.burstData = []
                self.burstExpected = Self.burstCount
            }
            for i in 0..<Self.burstCount {
                let settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .speed
                self.photoOutput.capturePhoto(with: settings, delegate: self)
                if i < Self.burstCount - 1 { Thread.sleep(forTimeInterval: 0.12) }
            }
        }
    }

    private func receive(_ data: Data?) {
        burstQueue.async { [weak self] in
            guard let self, self.burstExpected > 0 else { return }
            if let data { self.burstData.append(data) } else { self.burstExpected -= 1 }
            guard self.burstData.count >= self.burstExpected else { return }

            let datas = self.burstData
            self.burstData = []
            self.burstExpected = 0
            DispatchQueue.global(qos: .userInitiated).async {
                let burst = BurstPicker.rank(datas)
                DispatchQueue.main.async {
                    self.isCapturing = false
                    self.setAnalysisPaused(false)
                    if let burst { self.burst = burst } else { self.flash("Chụp lỗi") }
                }
            }
        }
    }

    func save(_ datas: [Data]) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] auth in
            guard auth == .authorized || auth == .limited else {
                self?.flash("Chưa cho phép lưu vào Ảnh")
                return
            }
            PHPhotoLibrary.shared().performChanges({
                for data in datas {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
                }
            }) { ok, _ in
                self?.flash(ok ? (datas.count > 1 ? "Đã lưu \(datas.count) ảnh ✓" : "Đã lưu vào Ảnh ✓") : "Lưu ảnh thất bại")
            }
        }
    }

    private func flash(_ message: String) {
        DispatchQueue.main.async {
            self.lastSaveMessage = message
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                if self.lastSaveMessage == message { self.lastSaveMessage = nil }
            }
        }
    }
}

extension CameraModel: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        guard !analysisPaused, now - lastAnalysis >= analysisInterval,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysis = now
        let r = analyzer.analyze(pixelBuffer: buffer)
        DispatchQueue.main.async { self.result = r }
    }
}

extension CameraModel: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        receive(error == nil ? photo.fileDataRepresentation() : nil)
    }
}
