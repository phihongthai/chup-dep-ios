# Chụp Đẹp 📸

App iPhone giúp **chụp ảnh đẹp cho vợ / người yêu**. Giơ máy lên là app:

- **Nhận diện cảnh** (biển, núi, hoa, phố cổ, cà phê, hoàng hôn…) và **gợi ý dáng** hợp cảnh, hiện bóng dáng mẫu ngay trên khung hình.
- **Hướng dẫn người cầm máy**: xoay thẳng máy, lùi lại / lại gần, hạ máy ngang hông, lia trái / phải cho người vào đường 1/3…
- **So dáng người được chụp với dáng mẫu**, đọc to lời nhắc bằng tiếng Việt ("Chống tay trái lên hông", "Giơ tay phải cao hơn"…).
- **Rung + viền xanh khi mọi thứ đã chuẩn**.
- Chụp **5 tấm liên tiếp**, tự chọn tấm **mắt mở, nét nhất**.
- (Tuỳ chọn) **Nhờ AI (Claude) nhận xét ảnh**: góc máy, dáng, ánh sáng, chấm điểm.

Mọi phân tích trên khung hình chạy **offline trên máy** bằng Apple Vision (~30 khung/giây trên iPhone 13). Chỉ tính năng "Nhờ AI nhận xét" mới gửi ảnh lên mạng.

## Cài lên iPhone của bạn

Cần: **máy Mac có Xcode 16 trở lên**, **iPhone chạy iOS 17 trở lên**, cáp nối, và một Apple ID (tài khoản miễn phí cũng được).

1. Tải code về:
   ```bash
   git clone https://github.com/phihongthai/chup-dep-ios.git
   ```
2. Mở file `ChupDep.xcodeproj` bằng Xcode.
3. Bấm vào project **ChupDep** ở cột trái › target **ChupDep** › tab **Signing & Capabilities**:
   - **Team**: chọn Apple ID của bạn (chưa có thì *Add an Account…*).
   - **Bundle Identifier**: đổi thành tên riêng của bạn, ví dụ `com.tenban.chupdep` (Apple không cho trùng với người khác).
4. Cắm iPhone vào Mac, mở khoá màn hình, chọn **Tin cậy** máy tính này nếu được hỏi.
5. Trên thanh trên cùng của Xcode, chọn iPhone của bạn làm thiết bị chạy, rồi bấm **▶ Run** (⌘R).
6. Lần đầu chạy, iPhone sẽ chặn app. Vào:
   - **Cài đặt › Quyền riêng tư & Bảo mật › Chế độ nhà phát triển** → bật (máy khởi động lại).
   - **Cài đặt › Cài đặt chung › Quản lý VPN & Thiết bị** → chọn Apple ID của bạn → **Tin cậy**.
   - Bấm ▶ Run lần nữa.

> Với Apple ID miễn phí, app **hết hạn sau 7 ngày** — chỉ cần cắm máy và bấm Run lại.

Simulator không có camera nên app chỉ hiện giao diện, phải dùng iPhone thật để thử.

## Cách dùng

1. Giơ máy về phía người được chụp. Nút xanh trên cùng bên trái là **cảnh** app nhận ra — bấm vào để tự chọn nếu sai.
2. Chọn **dáng** ở thanh dưới. Bấm khung **"Dặn vợ"** để điện thoại đọc to lời dặn.
3. Làm theo **mũi tên vàng** để chỉnh máy. Sau đó app tự đọc lời nhắc chỉnh dáng.
4. Khi **viền xanh + rung + "Đẹp rồi, cười lên nào!"** → bấm chụp.
5. Trong màn **Xem lại**: tấm ⭐ là tấm đẹp nhất. Lưu 1 tấm hoặc cả 5.
6. Nút 🐞 hiện thông số kỹ thuật, nút 🧍 bật/tắt bóng dáng mẫu.

### Nhờ AI nhận xét (tuỳ chọn)

Cần API key của Anthropic (tạo tại [console.anthropic.com](https://console.anthropic.com), trả phí theo lượt dùng, khoảng 500–1.000đ mỗi lần nhận xét). Nhập key ở menu **Toàn thân ▾** (góc trên bên phải) › **Cài đặt AI nhận xét ảnh…**. Key chỉ lưu trong Keychain của iPhone.

Khi bấm "Nhờ AI nhận xét", ảnh đang xem được gửi tới máy chủ Anthropic để phân tích.

## Cấu trúc code

| File | Việc |
|---|---|
| `CameraModel.swift` | Camera, chụp liên tiếp, lưu ảnh |
| `VisionAnalyzer.swift` | Vision: dáng người, khung người, nhận diện cảnh, chân trời |
| `GuidanceEngine.swift` | Luật hướng dẫn góc máy (khoảng cách, độ cao, bố cục 1/3…) |
| `SceneCategory.swift` | Gộp nhãn Vision thành 11 loại cảnh |
| `PoseLibrary.swift` | Thư viện dáng mẫu (khung xương 19 điểm) theo cảnh |
| `PoseMatcher.swift` | So dáng người với dáng mẫu, sinh lời nhắc |
| `PoseGhost.swift` | Vẽ bóng dáng mẫu |
| `BurstPicker.swift` | Chọn ảnh mắt mở, mặt nét nhất |
| `ClaudeCritic.swift` | Gọi Claude API nhận xét ảnh |

Các ngưỡng (khoảng cách, % khớp dáng, mắt mở…) đều nằm ở đầu các file trên, dễ chỉnh.
