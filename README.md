# VocabWidget — App học từ vựng tiếng Anh qua Widget iOS

Ứng dụng iOS (SwiftUI + WidgetKit, hỗ trợ iOS 16+) hiển thị từ vựng tiếng Anh trên **Màn hình chính (2x2, 2x4)** và **Màn hình khoá**, tự động đổi từ theo thời gian và hỗ trợ nhập từ đa dạng.

## Tính năng chính
1. **Widget Màn hình chính (2x2 & 2x4)**:
   - Cỡ **2x2 (`systemSmall`)**: Hiển thị từ, loại từ, phiên âm, nghĩa nổi bật, cấp độ B1–C2 và nút đổi từ nhanh (iOS 17+).
   - Cỡ **2x4 (`systemMedium`)**: Hiển thị đầy đủ từ, phiên âm IPA, nghĩa, câu giải thích chi tiết cùng nút **Yêu thích** và **Đổi từ** ngay trên Widget (iOS 17+).
   - 5 giao diện màu tuỳ chọn (mặc định **Đêm vàng** tối giản, nổi bật).
2. **Widget Màn hình khoá**:
   - Dạng chữ nhật dưới đồng hồ (`accessoryRectangular`): Hiện từ + loại từ, nghĩa và câu giải thích ngắn.
   - Dạng một dòng trên đồng hồ (`accessoryInline`): `Eloquent (adj.) · Hùng biện`.
3. **3 cách nạp từ vựng vào App**:
   - **Nhập file `.txt`** từ ứng dụng Tệp (Files) — có sẵn file mẫu [`sample_vocab.txt`](sample_vocab.txt) và hỗ trợ xuất ngược ra `.txt`.
   - **Kho B1, B2, C1, C2**:
     - Nạp 1 chạm bộ chuẩn biên soạn sẵn (120 từ B1–C2).
     - **Tự động tìm & tải thêm từ trên mạng** theo đúng trình độ B1/B2/C1/C2 (tự tra loại từ, phiên âm IPA và dịch nghĩa tiếng Việt).
     - Tải thẳng từ một link `.txt` trên mạng (GitHub Raw, Pastebin...).
   - **Nhập trực tiếp** theo định dạng:
     ```text
     Từ vựng ( loại từ ) : nghĩa của từ
     ```
     (Có thể thêm giải thích sau dấu `-` hoặc `|`, ví dụ: `Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.`)
4. **Cơ chế đổi từ thông minh**:
   - **Theo thời gian (ưu tiên)**: Tuỳ chỉnh 5 phút, 15 phút, 30 phút, 1 giờ, 2 giờ, 4 giờ, 6 giờ, 12 giờ, hoặc 24 giờ.
   - **Mở khoá / Phím tắt iOS**: Hỗ trợ tự đổi khi mở app và tích hợp sẵn hành động **"Đổi từ vựng tiếp theo"** trong Apple **Phím tắt (Shortcuts)** để tạo tự động hoá.

---

## Cách tạo file `VocabWidget.ipa` miễn phí (không cần máy Mac)

Vì file `.ipa` bắt buộc phải biên dịch bằng Xcode trên macOS, dự án đã cấu hình sẵn **GitHub Actions (`.github/workflows/build-ipa.yml`)** chạy trên máy ảo macOS miễn phí của GitHub:

1. Tạo một repository mới trên [GitHub](https://github.com/new) (để **Public** để dùng máy ảo macOS miễn phí không tốn phút quota).
2. Mở PowerShell tại thư mục dự án này và đẩy mã nguồn lên GitHub:
   ```powershell
   git init
   git add .
   git commit -m "Initial VocabWidget iOS app"
   git branch -M main
   git remote add origin https://github.com/<TEN_GITHUB_CUA_BAN>/VocabWidget.git
   git push -u origin main
   ```
3. Mở repo trên trình duyệt → chọn tab **Actions** → chọn workflow **Build iOS IPA (VocabWidget)** (chạy khoảng 2–3 phút).
4. Khi hoàn tất (dấu tick xanh), kéo xuống mục **Artifacts** và bấm tải **`VocabWidget-iOS-IPA`** → giải nén sẽ có file **`VocabWidget.ipa`**.

---

## Cách cài `VocabWidget.ipa` lên iPhone

- **Cách 1 — Sideloadly (Windows/Mac, khuyên dùng)**:
  1. Tải [Sideloadly](https://sideloadly.io/), cắm iPhone vào máy tính qua cáp.
  2. Kéo thả file `VocabWidget.ipa` vào Sideloadly, nhập Apple ID miễn phí → bấm **Start**.
  3. Trên iPhone: vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → Tin cậy tài khoản Apple ID vừa ký.
  4. Bật **Chế độ nhà phát triển (Developer Mode)** nếu iOS yêu cầu (Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển).
- **Cách 2 — AltStore / SideStore / ESign / TrollStore**:
  - Mở trực tiếp `VocabWidget.ipa` để ký và cài đặt.
  - Ứng dụng đã tích hợp cơ chế tự nhận diện `App Group` động từ `embedded.mobileprovision`, giúp App chính và Widget Extension vẫn đồng bộ dữ liệu bình thường sau khi bị công cụ sideload đổi Bundle ID.

---

## Nếu bạn có máy Mac + Xcode
```bash
brew install xcodegen
xcodegen generate
open VocabWidget.xcodeproj
```
Chọn Team Apple ID của bạn ở cả 2 target `VocabWidget` và `VocabWidgetExtension`, chọn thiết bị iPhone rồi nhấn **Run (⌘R)**.
