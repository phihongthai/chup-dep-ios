import SwiftUI

struct ContentView: View {
    @StateObject private var camera = CameraModel()
    @State private var motion = MotionManager()
    @StateObject private var guidance = GuidanceEngine()
    @StateObject private var scene = SceneTracker()
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("shotType") private var shotRaw = ShotType.fullBody.rawValue
    @AppStorage("showDebug") private var showDebug = false
    @AppStorage("showGhost") private var showGhost = true
    @State private var poseByScene: [SceneCategory: String] = [:]
    @State private var tip: String?
    @AppStorage("autoSpeak") private var autoSpeak = true
    @State private var matcher = PoseMatcher()
    @State private var poseMatch: PoseMatch?
    @State private var lastSpoken: Date = .distantPast
    @State private var showAISettings = false

    private var shot: ShotType { ShotType(rawValue: shotRaw) ?? .fullBody }
    private var poses: [PoseSuggestion] { PoseLibrary.poses(for: scene.current) }
    private var selectedPose: PoseSuggestion? {
        poses.first { $0.id == poseByScene[scene.current] } ?? poses.first
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch camera.status {
            case .running, .starting:
                cameraScreen
            case .denied:
                message("Chưa có quyền dùng camera",
                        detail: "Vào Cài đặt › Chụp Đẹp › bật Camera.",
                        showSettings: true)
            case .unavailable(let reason):
                #if targetEnvironment(simulator)
                cameraScreen // Simulator không có camera: vẫn hiện giao diện để xem bố cục.
                #else
                message("Không mở được camera", detail: reason, showSettings: false)
                #endif
            }
        }
        .statusBarHidden()
        .sheet(isPresented: $showAISettings) { AISettingsSheet() }
        .onChange(of: camera.burst == nil) { _, closed in
            // Đang xem lại ảnh: tắt camera cho máy nghỉ.
            if closed { camera.start(); motion.start() } else { camera.stop(); motion.stop() }
        }
        .sheet(item: $camera.burst) { burst in
            ReviewSheet(burst: burst,
                        context: (scene: scene.current.title,
                                  pose: selectedPose?.name ?? "tự do",
                                  shot: shot.rawValue),
                        onSave: { camera.save($0) })
                .preferredColorScheme(.dark)
        }
        .persistentSystemOverlays(.hidden)
        .onAppear { camera.start(); motion.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { camera.start(); motion.start() } else { camera.stop(); motion.stop() }
        }
        .onChange(of: camera.result.frameID) { _, _ in
            let r = camera.result
            scene.update(labels: r.rawLabels, classifyID: r.classifyID)
            updatePoseMatch(r)
            let poseHint = poseMatch?.advice.map {
                Hint(kind: .pose, symbol: "figure.wave", title: "Vợ: " + $0,
                     detail: "Khớp dáng \(Int((poseMatch?.score ?? 0) * 100))% · đã đọc to cho vợ nghe")
            }
            guidance.update(result: r, pitch: motion.pitch, roll: motion.roll, shot: shot, poseHint: poseHint)
        }
        .onChange(of: guidance.current) { _, hint in
            // Nhắc vợ bằng giọng nói khi khung hình đã ổn và chỉ còn dáng chưa đúng.
            guard autoSpeak, let hint, hint.kind == .pose,
                  Date().timeIntervalSince(lastSpoken) > 4 else { return }
            lastSpoken = Date()
            Speaker.shared.say(hint.title.replacingOccurrences(of: "Vợ: ", with: ""))
        }
        .onChange(of: guidance.ready) { _, ready in
            guard ready, autoSpeak, showGhost, Date().timeIntervalSince(lastSpoken) > 2 else { return }
            lastSpoken = Date()
            Speaker.shared.say("Đẹp rồi, cười lên nào!")
        }
        .onChange(of: selectedPose?.id) { _, _ in matcher.reset(); poseMatch = nil }
        .onChange(of: scene.current) { _, newScene in
            if let pose = selectedPose { shotRaw = pose.shot.rawValue }
            showTip(newScene.tip)
        }
    }

    // MARK: - Màn hình chụp

    private var cameraScreen: some View {
        VStack(spacing: 0) {
            topBar
                .frame(height: 44)
                .padding(.horizontal, 12)

            ZStack(alignment: .top) {
                CameraPreview(session: camera.session)
                DebugOverlay(result: camera.result, showDetails: showDebug)
                if showGhost, let pose = selectedPose {
                    PoseGhostOverlay(pose: pose, shot: shot,
                                     centerX: guidance.anchorX ?? (shot == .closeUp ? 0.5 : 1.0 / 3),
                                     matched: (poseMatch?.score ?? 0) >= 0.8)
                }
                GuidanceOverlay(guidance: guidance)
                VStack(spacing: 8) {
                    if let pose = selectedPose { wifeBanner(pose) }
                    if let tip {
                        Text("💡 " + tip)
                            .font(.footnote)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if showDebug { debugPanel }
                }
                .padding(10)
            }
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .clipped()

            poseCarousel
                .padding(.top, 8)

            Spacer(minLength: 4)

            HStack {
                roundButton(showDebug ? "ladybug.fill" : "ladybug", label: "Thông số kỹ thuật") {
                    showDebug.toggle()
                }
                Spacer()
                shutter
                Spacer()
                roundButton(showGhost ? "figure.stand" : "figure.stand.line.dotted.figure.stand", label: "Bật tắt bóng dáng mẫu") {
                    showGhost.toggle()
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 4)

            if let msg = camera.lastSaveMessage {
                Text(msg).font(.footnote.bold()).foregroundStyle(.green)
            }
        }
        .foregroundStyle(.white)
    }

    private var topBar: some View {
        HStack {
            Menu {
                Button { scene.manual = nil } label: {
                    Label("Tự động (\(scene.detected.emoji) \(scene.detected.title))",
                          systemImage: scene.manual == nil ? "checkmark" : "wand.and.stars")
                }
                Divider()
                ForEach(SceneCategory.allCases) { cat in
                    Button { scene.manual = cat } label: {
                        if scene.manual == cat { Label("\(cat.emoji) \(cat.title)", systemImage: "checkmark") }
                        else { Text("\(cat.emoji) \(cat.title)") }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(scene.current.emoji) \(scene.current.title)").font(.subheadline.bold())
                    if scene.manual != nil { Image(systemName: "pin.fill").font(.caption2) }
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Theme.accent.opacity(0.85), in: Capsule())
                .foregroundStyle(.black)
            }

            Spacer()

            if showGhost, let m = poseMatch {
                let pct = Int(m.score * 100)
                Text("Dáng \(pct)%")
                    .font(.subheadline.bold().monospacedDigit())
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(m.score >= 0.8 ? Theme.accent : (m.score >= 0.6 ? Color.yellow : Color.orange),
                                in: Capsule())
                    .foregroundStyle(.black)
                    .accessibilityLabel("Khớp dáng \(pct) phần trăm")
                Spacer()
            }

            Menu {
                Picker("Kiểu ảnh", selection: $shotRaw) {
                    ForEach(ShotType.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                Divider()
                Toggle("Tự đọc lời nhắc cho vợ", isOn: $autoSpeak)
                Button { showAISettings = true } label: {
                    Label("Cài đặt AI nhận xét ảnh…", systemImage: "wand.and.stars")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(shot.rawValue).font(.subheadline)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.white.opacity(0.15), in: Capsule())
            }
        }
    }

    private func wifeBanner(_ pose: PoseSuggestion) -> some View {
        Button {
            Speaker.shared.say(pose.instruction)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                (Text("Dặn vợ: ").bold().foregroundColor(.yellow) + Text(pose.instruction))
                    .font(.footnote)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.body)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Đọc to lời dặn")
    }

    private var poseCarousel: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(poses) { pose in
                        let selected = pose.id == selectedPose?.id
                        Button {
                            poseByScene[scene.current] = pose.id
                            shotRaw = pose.shot.rawValue
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            VStack(spacing: 2) {
                                PoseThumbnail(skeleton: pose.skeleton)
                                    .opacity(selected ? 1 : 0.6)
                                    .frame(width: 40, height: 44)
                                Text(pose.name)
                                    .font(.caption2)
                                    .lineLimit(1)
                            }
                            .frame(width: 72, height: 68)
                            .background(selected ? Theme.accent.opacity(0.35) : Color.white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12)
                                .stroke(selected ? Theme.accent : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .id(pose.id)
                    }
                }
                .padding(.horizontal, 12)
            }
            .onChange(of: scene.current) { _, _ in
                if let id = selectedPose?.id { withAnimation { proxy.scrollTo(id, anchor: .leading) } }
            }
        }
    }

    private func updatePoseMatch(_ r: AnalysisResult) {
        guard showGhost, let pose = selectedPose, r.joints.count >= 4, r.imageSize.height > 0 else {
            if poseMatch != nil { poseMatch = nil; matcher.reset() }
            return
        }
        let aspect = r.imageSize.width / r.imageSize.height
        let m = matcher.match(observed: r.joints, aspect: aspect, target: pose.skeleton)
        if m != poseMatch { poseMatch = m }
    }

    private func showTip(_ text: String) {
        withAnimation { tip = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            if tip == text { withAnimation { tip = nil } }
        }
    }

    // MARK: - Debug

    private var debugPanel: some View {
        let r = camera.result
        return VStack(alignment: .leading, spacing: 3) {
            row("Góc máy", String(format: "%+.0f° %@", motion.pitch,
                                  motion.pitch < -5 ? "(chúc xuống)" : motion.pitch > 5 ? "(ngửa lên)" : "(ngang)"))
            row("Nghiêng máy", String(format: "%+.1f°", motion.roll))
            row("Chân trời", r.horizonAngle.map { String(format: "%+.1f°", $0) } ?? "không thấy")
            row("Khớp người", "\(r.joints.count)/19 · cao \(Int((r.personHeightRatio ?? 0) * 100))%")
            row("Nhãn", r.sceneLabels.prefix(3).map { "\($0.id) \(Int($0.confidence * 100))" }.joined(separator: ", "))
            row("Điểm cảnh", scene.debugScores)
            row("Vision", String(format: "%.0f ms · %.0f lần/giây", r.analysisMs, r.fps))
            row("Nhiệt máy", thermalText)
            if !guidance.others.isEmpty {
                row("Lỗi khác", guidance.others.map(\.title).joined(separator: ", "))
            }
        }
        .font(.caption.monospacedDigit())
        .padding(10)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }

    private var thermalText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "bình thường"
        case .fair: "hơi ấm"
        case .serious: "nóng — đã giảm tải"
        case .critical: "rất nóng"
        @unknown default: "?"
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(.white.opacity(0.6))
            Spacer()
            Text(v).multilineTextAlignment(.trailing)
        }
    }

    // MARK: - Nút

    private func roundButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 48, height: 48)
                .background(Color.white.opacity(0.1), in: Circle())
        }
        .accessibilityLabel(label)
    }

    private var shutter: some View {
        Button {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            camera.captureBurst()
        } label: {
            ZStack {
                Circle().stroke(guidance.ready ? Color.green : .white, lineWidth: 4).frame(width: 72, height: 72)
                Circle().fill(guidance.ready ? Color.green : .white).frame(width: 58, height: 58)
                    .scaleEffect(camera.isCapturing ? 0.8 : 1)
                if camera.isCapturing { ProgressView().tint(.black) }
            }
            .animation(.easeOut(duration: 0.2), value: guidance.ready)
            .animation(.easeOut(duration: 0.15), value: camera.isCapturing)
        }
        .disabled(camera.isCapturing)
        .accessibilityLabel("Chụp \(CameraModel.burstCount) tấm liên tiếp")
    }

    private func message(_ title: String, detail: String, showSettings: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.system(size: 44))
            Text(title).font(.title3.bold())
            Text(detail).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if showSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Button("Mở Cài đặt") { UIApplication.shared.open(url) }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(32)
    }
}

#Preview {
    ContentView()
}
