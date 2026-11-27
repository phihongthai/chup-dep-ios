import SwiftUI

/// Xem lại loạt ảnh vừa chụp, tấm đẹp nhất được chọn sẵn.
struct ReviewSheet: View {
    let burst: Burst
    let context: (scene: String, pose: String, shot: String)
    let onSave: ([Data]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showSettings = false

    @State private var index: Int
    @State private var aiText: String?
    @State private var aiError: String?
    @State private var aiLoading = false

    init(burst: Burst, context: (scene: String, pose: String, shot: String),
         onSave: @escaping ([Data]) -> Void) {
        self.burst = burst
        self.context = context
        self.onSave = onSave
        _index = State(initialValue: burst.bestIndex)
    }

    private var shot: BurstShot { burst.shots[index] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TabView(selection: $index) {
                        ForEach(Array(burst.shots.enumerated()), id: \.element.id) { i, s in
                            Image(uiImage: s.preview)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(alignment: .topLeading) {
                                    if i == burst.bestIndex {
                                        Label("Đẹp nhất", systemImage: "star.fill")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .background(Theme.accent, in: Capsule())
                                            .foregroundStyle(.black)
                                            .padding(10)
                                    }
                                }
                                .tag(i)
                                .padding(.horizontal, 16)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .always))
                    .frame(height: 470)

                    info

                    VStack(spacing: 10) {
                        Button {
                            onSave([shot.data]); dismiss()
                        } label: {
                            Label("Lưu ảnh này", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .foregroundStyle(.black)

                        Button {
                            onSave(burst.shots.map(\.data)); dismiss()
                        } label: {
                            Text("Lưu cả \(burst.shots.count) tấm").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .controlSize(.large)
                    .padding(.horizontal, 16)

                    aiSection
                        .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            }
            .sheet(isPresented: $showSettings) { AISettingsSheet() }
            .navigationTitle("Xem lại")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Bỏ") { dismiss() }
                }
            }
        }
    }

    private var info: some View {
        HStack(spacing: 12) {
            switch shot.eyesOpen {
            case .some(true): Label("Mắt mở", systemImage: "eye").foregroundStyle(Theme.accent)
            case .some(false): Label("Nhắm mắt", systemImage: "eye.slash").foregroundStyle(.orange)
            case nil: Label("Không thấy mặt", systemImage: "face.dashed").foregroundStyle(.secondary)
            }
            if let q = shot.faceQuality {
                Label("Nét mặt \(Int(q * 100))%", systemImage: "sparkles")
            }
            Text("\(index + 1)/\(burst.shots.count)").foregroundStyle(.secondary)
        }
        .font(.subheadline)
    }

    @ViewBuilder
    private var aiSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                Task { await askAI() }
            } label: {
                HStack {
                    if aiLoading { ProgressView().tint(.white) } else { Image(systemName: "wand.and.stars") }
                    Text(aiLoading ? "AI đang xem ảnh…" : (aiText == nil ? "Nhờ AI nhận xét ảnh này" : "Nhận xét lại tấm đang xem"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(aiLoading)

            if let aiError {
                Text(aiError).font(.footnote).foregroundStyle(.orange)
            }
            if let aiText {
                Text(aiText)
                    .font(.callout)
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            }
            Text("Ảnh được gửi tới máy chủ Anthropic để phân tích.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func askAI() async {
        aiError = nil
        aiLoading = true
        defer { aiLoading = false }
        do {
            aiText = try await ClaudeCritic.critique(image: shot.preview, scene: context.scene,
                                                    pose: context.pose, shot: context.shot)
        } catch ClaudeCritic.CriticError.noKey {
            showSettings = true
        } catch {
            aiError = error.localizedDescription
        }
    }
}

/// Nhập API key Anthropic cho tính năng "Nhờ AI nhận xét".
struct AISettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = APIKeyStore.key ?? ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-…", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("API key Anthropic")
                } footer: {
                    Text("Tạo key tại console.anthropic.com. Key chỉ lưu trong Keychain của máy này. Mỗi lần nhận xét tốn khoảng 500–1.000đ (model Claude Opus 5.5).")
                }
                if APIKeyStore.key != nil {
                    Section {
                        Button("Xoá key", role: .destructive) {
                            APIKeyStore.set(nil); key = ""
                        }
                    }
                }
            }
            .navigationTitle("Cài đặt AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Huỷ") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        APIKeyStore.set(key.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
