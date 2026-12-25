# Muzic — Ứng dụng Nghe nhạc Offline & Trực tuyến Cá nhân hóa cho iPhone 15 Pro

**Muzic** là ứng dụng nghe nhạc cục bộ kết hợp nghe trực tuyến & tải nhạc từ YouTube, viết bằng **Swift 5.9+**, **SwiftUI**, **SwiftData**, **AVFoundation**, **MediaPlayer** và **YouTubeKit**, tối ưu riêng cho **iPhone 15 Pro (iOS 17+, ProMotion 120Hz, OLED Dark Mode tông film ấm, Dynamic Island)**.

---

## Điểm nổi bật của Muzic v2.0

### 1. Nghe nhạc trực tuyến & Tải về Offline (`.m4a`)
- **Tìm kiếm YouTube thông minh (InnerTube Video-Only):** Gửi bộ lọc chỉ lấy kết quả Video (`EgIQAQ==`), tự động loại bỏ Kênh, Playlist, Shorts và Livestream không có thời lượng cố định.
- **Phát trực tuyến ngay trên `AudioPlayerManager` (`alexeichhorn/YouTubeKit` `0.4.12`):**
  - Trích xuất luồng âm thanh `.m4a` tương thích gốc `AVPlayer` (`filterAudioOnly()` + `isNativelyPlayable` + `waitUntilAvailable()`).
  - Phát nền ổn định khi khóa màn hình, hiển thị ảnh bìa & điều khiển đầy đủ trên **Lock Screen**, **Control Center**, **Dynamic Island** và **AirPods**.
  - Trộn chung bài **Online + Offline** trong cùng một Hàng đợi phát (Up Next).
  - Tự động lấy lại URL stream mới khi gặp lỗi `403`/hết hạn hoặc gián đoạn giữa chừng.
- **Tải về nghe Offline (`DownloadManager`):**
  - Nút tải về kèm vòng tròn tiến trình `%` trực tiếp ở kết quả tìm kiếm và ngay trong màn hình **Now Playing**, hỗ trợ hủy tải và tải nhiều bài cùng lúc.
  - Lưu file `.m4a` vào `Documents/Music/Downloads`, lưu thumbnail độ phân giải cao vào bộ nhớ artwork nội bộ và tự động đồng bộ vào SwiftData (chống trùng lặp theo `youtubeVideoID` và ưu tiên phát bản local cho các lần mở sau).

### 2. Cá nhân hóa đậm chất Film Ấm áp
- Bảng màu OLED Dark Mode (`#0D110F`) phối **Xanh rêu trầm (`#24342C`)**, **Kem ấm (`#EDE5D5`)**, **Nâu trầm (`#4A3528`)** và kính mờ `.ultraThinMaterial`.
- **Màn hình chờ (Splash Overlay)**, **Header Thư viện kèm lời chào theo khung giờ**, **Nền Ambient Background** điều chỉnh được độ mờ/độ tối, **Bìa mặc định khi thiếu artwork**, và mục **Cá nhân hóa** cho phép đổi ảnh mới từ Thư viện ảnh iPhone bất cứ lúc nào.
- **App Icon chuẩn iOS 17+** (`1024×1024` RGB không kênh alpha).

### 3. Trình phát Offline chuyên nghiệp & Đồng bộ Tệp (Files)
- Hỗ trợ `.mp3`, `.m4a`, `.flac`, `.wav`, `.aac`, `.alac`, lời bài hát đồng bộ `.lrc` (chạm dòng để tua), Hẹn giờ tắt nhạc, AirPlay (`AVRoutePickerView`), và thư mục **Muzic** hiển thị trực tiếp trong ứng dụng **Tệp (Files)** của iPhone.

---

## Build & Cài đặt lên iPhone 15 Pro

### Cách 1: Build tự động file `Muzic.ipa` qua GitHub Actions (từ Windows)
1. Push mã nguồn lên GitHub → tab **Actions** → workflow **Build Muzic iOS IPA**.
2. Tải artifact **`Muzic-ipa`** → giải nén lấy file `Muzic.ipa`.
3. Kéo thả `Muzic.ipa` vào **Sideloadly** trên Windows để cài trực tiếp lên iPhone 15 Pro.

### Cách 2: Build bằng Xcode trên macOS
```bash
brew install xcodegen
xcodegen generate
open Muzic.xcodeproj
```
Chọn Team Apple ID tại **Signing & Capabilities** → kết nối iPhone 15 Pro → nhấn **`⌘ + R`**.
