import Foundation

/// Gộp ~1.300 nhãn của Vision thành vài loại cảnh có ý nghĩa khi chụp người.
enum SceneCategory: String, CaseIterable, Identifiable {
    case beach, mountain, flowers, forest, water, street, architecture, cafe, sunset, night, general

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beach: "Biển"
        case .mountain: "Núi · đồi"
        case .flowers: "Hoa · cánh đồng"
        case .forest: "Rừng · công viên"
        case .water: "Hồ · sông · thác"
        case .street: "Phố · phố cổ"
        case .architecture: "Kiến trúc"
        case .cafe: "Cà phê · trong nhà"
        case .sunset: "Hoàng hôn"
        case .night: "Ban đêm"
        case .general: "Cảnh chung"
        }
    }

    var emoji: String {
        switch self {
        case .beach: "🏖"
        case .mountain: "⛰"
        case .flowers: "🌸"
        case .forest: "🌳"
        case .water: "🏞"
        case .street: "🏮"
        case .architecture: "🏛"
        case .cafe: "☕"
        case .sunset: "🌅"
        case .night: "🌃"
        case .general: "📷"
        }
    }

    /// Mẹo cho người cầm máy, hiện khi vừa đổi cảnh.
    var tip: String {
        switch self {
        case .beach: "Giữ chân trời thẳng, đặt ở 1/3 trên hoặc dưới — đừng để cắt ngang cổ."
        case .mountain: "Lùi xa, cho vợ nhỏ trong khung để thấy núi hùng vĩ."
        case .flowers: "Hạ máy thấp, để hoa mờ ở tiền cảnh."
        case .forest: "Tìm chỗ nắng xuyên lá, tránh nắng loang lổ trên mặt."
        case .water: "Hạ máy sát mặt nước để bắt được bóng phản chiếu."
        case .street: "Dùng con đường dẫn mắt vào vợ, đợi lúc vắng người."
        case .architecture: "Đứng chính giữa cho cân đối, giữ máy thẳng để cột không bị nghiêng."
        case .cafe: "Cho vợ ngồi cạnh cửa sổ, ánh sáng hắt nghiêng vào mặt."
        case .sunset: "Ngược sáng: chạm vào mặt vợ để lấy nét, kéo độ sáng xuống."
        case .night: "Cho vợ đứng gần đèn, giữ máy thật chắc."
        case .general: "Chọn nền gọn, tránh cột điện, cây \"mọc\" trên đầu."
        }
    }

    /// Nhãn Vision -> trọng số. 1 = rất đặc trưng, 0.4 = gợi ý yếu.
    var keywords: [String: Double] {
        switch self {
        case .beach:
            ["beach": 1, "shore": 1, "ocean": 1, "sand": 0.8, "sand_dune": 0.6, "island": 0.6,
             "coral_reef": 0.6, "sunbathing": 0.8, "sailboat": 0.5, "pier": 0.5, "seashell": 0.5,
             "palm_tree": 0.4, "sandcastle": 0.8, "watersport": 0.5, "swimming": 0.4]
        case .mountain:
            ["mountain": 1, "hill": 1, "cliff": 1, "canyon": 1, "glacier": 0.8, "volcano": 0.8,
             "rocks": 0.6, "snow": 0.5, "desert": 0.6, "land": 0.3]
        case .flowers:
            ["flower": 1, "blossom": 1, "tulip": 1, "rose": 0.8, "sunflower": 1, "daisy": 1,
             "lily": 0.8, "orchid": 0.8, "flower_arrangement": 0.7, "bouquet": 0.6, "garden": 0.7,
             "rice_field": 1, "wheat": 0.8, "farm": 0.5, "orchard": 0.6, "vineyard": 0.6, "grass": 0.4]
        case .forest:
            ["forest": 1, "jungle": 1, "tree": 0.6, "park": 0.8, "foliage": 0.6, "vegetation": 0.5,
             "oak_tree": 0.6, "maple_tree": 0.7, "eucalyptus_tree": 0.6, "trail": 0.7, "path": 0.5,
             "plant": 0.3, "branch": 0.3]
        case .water:
            ["lake": 1, "river": 1, "waterfall": 1, "creek": 1, "water_body": 0.8, "waterways": 0.8,
             "fountain": 0.7, "rowboat": 0.6, "boat": 0.4, "dock": 0.6, "bridge": 0.4, "water": 0.4]
        case .street:
            ["street": 1, "alley": 1, "road": 0.7, "lantern": 0.9, "streetcar": 0.7,
             "traffic_light": 0.6, "street_sign": 0.6, "crowd": 0.4, "dirt_road": 0.5, "interior_shop": 0.4]
        case .architecture:
            ["building": 0.7, "structure": 0.5, "house_single": 0.6, "monument": 1, "castle": 1,
             "ruins": 1, "tower": 0.8, "belltower": 0.9, "clock_tower": 0.9, "arch": 0.9, "statue": 0.8,
             "museum": 0.9, "skyscraper": 0.8, "cityscape": 0.7, "stairs": 0.8, "door": 0.5,
             "window": 0.4, "balcony": 0.6, "porch": 0.5, "patio": 0.4]
        case .cafe:
            ["coffee": 1, "cup": 0.8, "tea_drink": 1, "drink": 0.7, "drinking_glass": 0.7, "table": 0.6,
             "tableware": 0.6, "restaurant": 1, "dining_room": 0.8, "dessert": 0.7, "cake": 0.6,
             "interior_room": 0.6, "living_room": 0.6, "bar": 0.7, "wood_processed": 0.4, "furniture": 0.4]
        case .sunset:
            ["sunset_sunrise": 1.6, "sun": 0.8]
        case .night:
            ["night_sky": 1.5, "fireworks": 1.2, "sparkler": 1, "nightclub": 1, "moon": 0.8]
        case .general:
            [:]
        }
    }
}

/// Theo dõi loại cảnh theo thời gian, tránh nhảy qua lại giữa các loại.
final class SceneTracker: ObservableObject {
    @Published private(set) var detected: SceneCategory = .general
    /// Người dùng tự chọn (nil = tự động).
    @Published var manual: SceneCategory?

    var current: SceneCategory { manual ?? detected }

    private var scores: [SceneCategory: Double] = [:]
    private var lastClassifyID = -1

    func update(labels: [AnalysisResult.SceneLabel], classifyID: Int) {
        guard classifyID != lastClassifyID else { return }
        lastClassifyID = classifyID

        var raw: [SceneCategory: Double] = [:]
        for label in labels {
            for cat in SceneCategory.allCases {
                if let w = cat.keywords[label.id] {
                    raw[cat, default: 0] += Double(label.confidence) * w
                }
            }
        }
        for cat in SceneCategory.allCases where cat != .general {
            scores[cat] = (scores[cat] ?? 0) * 0.7 + (raw[cat] ?? 0) * 0.3
        }

        guard let best = scores.max(by: { $0.value < $1.value }) else { return }
        let currentScore = scores[detected] ?? 0
        if best.value < 0.15 {
            if detected != .general { detected = .general }
        } else if best.key != detected,
                  best.value > 0.3,
                  detected == .general || best.value > currentScore * 1.3 {
            detected = best.key
        }
    }

    /// Điểm hiện tại của từng loại (để debug).
    var debugScores: String {
        scores.sorted { $0.value > $1.value }
            .prefix(3)
            .map { "\($0.key.emoji)\(String(format: "%.2f", $0.value))" }
            .joined(separator: " ")
    }
}
