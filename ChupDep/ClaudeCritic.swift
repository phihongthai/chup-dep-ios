import Foundation
import Security
import UIKit

/// Lưu API key Anthropic trong Keychain của máy (không lưu trong code hay UserDefaults).
enum APIKeyStore {
    private static let service = "com.phihongthai.chupdep.anthropic"

    static var key: String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ value: String?) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }
}

/// Gửi ảnh lên Claude (Messages API) để nhận góp ý như một thợ ảnh.
/// Swift không có SDK chính thức của Anthropic nên gọi REST trực tiếp.
enum ClaudeCritic {
    enum CriticError: LocalizedError {
        case noKey, badKey, refused, server(String)
        var errorDescription: String? {
            switch self {
            case .noKey: "Chưa nhập API key."
            case .badKey: "API key không đúng hoặc đã bị thu hồi."
            case .refused: "AI từ chối phân tích ảnh này."
            case .server(let m): m
            }
        }
    }

    private static let system = """
    Bạn là thợ chụp ảnh chân dung du lịch, đang kèm một người chồng chụp ảnh cho vợ bằng iPhone. \
    Nhận xét bức ảnh bằng tiếng Việt, ngắn gọn, thân thiện, cụ thể, có thể làm ngay ở lần chụp sau.

    Trả lời đúng 4 phần, mỗi phần 1–3 gạch đầu dòng bắt đầu bằng "• ", không dùng markdown khác:
    ĐIỂM TỐT
    GÓC MÁY (cho người chụp: cầm cao hơn/thấp hơn, lùi xa/lại gần, lệch trái/phải, nghiêng/thẳng máy, bố cục)
    DÁNG (cho người được chụp: tay, chân, vai, cằm, ánh mắt, biểu cảm)
    ÁNH SÁNG & NỀN
    Cuối cùng một dòng "Chấm điểm: X/10".
    Tổng cộng dưới 170 từ. Không bình luận về ngoại hình hay cơ thể người trong ảnh, chỉ góp ý kỹ thuật chụp và tạo dáng.
    """

    static func critique(image: UIImage, scene: String, pose: String, shot: String) async throws -> String {
        guard let key = APIKeyStore.key, !key.isEmpty else { throw CriticError.noKey }
        guard let jpeg = downscaled(image, maxSide: 1280).jpegData(compressionQuality: 0.8) else {
            throw CriticError.server("Không đọc được ảnh.")
        }

        let body: [String: Any] = [
            "model": "claude-opus-5-5",
            "max_tokens": 4000,
            "output_config": ["effort": "medium"],
            // Nếu bị bộ lọc an toàn từ chối nhầm, server tự chạy lại trên model dự phòng phù hợp.
            "fallbacks": "default",
            "system": system,
            "messages": [[
                "role": "user",
                "content": [
                    ["type": "image",
                     "source": ["type": "base64", "media_type": "image/jpeg",
                                "data": jpeg.base64EncodedString()]],
                    ["type": "text",
                     "text": "Cảnh: \(scene). Dáng đang thử: \(pose). Kiểu ảnh: \(shot). Nhận xét giúp mình."],
                ],
            ]],
        ]

        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard status == 200 else {
            if status == 401 || status == 403 { throw CriticError.badKey }
            let msg = (json?["error"] as? [String: Any])?["message"] as? String
            switch status {
            case 429: throw CriticError.server("Gọi AI quá nhiều, thử lại sau ít phút.")
            case 500...: throw CriticError.server("Máy chủ AI đang bận (\(status)), thử lại sau.")
            default: throw CriticError.server(msg ?? "Lỗi \(status).")
            }
        }
        if json?["stop_reason"] as? String == "refusal" { throw CriticError.refused }

        // Phản hồi có thể gồm khối thinking + text: chỉ lấy text.
        let text = (json?["content"] as? [[String: Any]] ?? [])
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw CriticError.server("AI không trả lời.") }
        return text
    }

    private static func downscaled(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let s = image.size
        let scale = min(1, maxSide / max(s.width, s.height))
        guard scale < 1 else { return image }
        let size = CGSize(width: s.width * scale, height: s.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
