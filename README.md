# Sonora — Ứng dụng Nghe nhạc Cục bộ (Local Music Player) cho iPhone 15 Pro

**Sonora** là ứng dụng nghe nhạc offline viết bằng **Swift 5.9+**, **SwiftUI**, **SwiftData**, **AVFoundation** và **MediaPlayer**, được tối ưu riêng cho **iPhone 15 Pro (iOS 17+, ProMotion 120Hz, màn hình OLED Dark Mode, Dynamic Island)**.

---

## Tính năng nổi bật

- **Nhập nhạc linh hoạt & Đồng bộ trực tiếp với ứng dụng Tệp (Files):**
  - Hỗ trợ đầy đủ: `.mp3`, `.m4a`, `.flac`, `.wav`, `.aac`, `.alac`.
  - Hỗ trợ chọn nhiều tệp hoặc **chọn nguyên một thư mục** qua `fileImporter` (xử lý chuẩn Security-Scoped URL, chống trùng lặp theo mã băm **SHA-256** streaming không tốn RAM).
  - Bật sẵn `UIFileSharingEnabled` & `LSSupportsOpeningDocumentsInPlace`: thư mục **Sonora** hiển thị trực tiếp tại **Tệp (Files) → Trên iPhone của tôi → Sonora**. Chỉ cần kéo thả nhạc/folder vào đó và bấm **Quét thư mục App**.
  - Tự động đọc ID3/iTunes/FLAC metadata (tên bài, nghệ sĩ, album, thời lượng, ảnh bìa nhúng, lyrics nhúng) và hỗ trợ chỉnh sửa thông tin + đổi ảnh bìa từ Thư viện ảnh iPhone (`PhotosPicker`).
- **Trình phát nhạc chuyên nghiệp & Phát nền ổn định:**
  - Cấu hình `AVAudioSession` (`.playback` / `.default`) và `UIBackgroundModes: ["audio"]` phát nền mượt khi khóa màn hình hoặc chuyển ứng dụng.
  - Điều khiển đầy đủ trên **Màn hình khóa (Lock Screen)**, **Trung tâm điều khiển**, **Dynamic Island** và **AirPods/Bluetooth** (`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter`), hỗ trợ tua ngay trên màn hình khóa.
  - Tự động tạm dừng khi có cuộc gọi đến hoặc khi tháo tai nghe, tự phát tiếp sau khi kết thúc cuộc gọi.
  - Màn hình **Now Playing** nền động lấy tông màu chủ đạo ảnh bìa, thanh tua mượt có Haptic Feedback, **Lời bài hát đồng bộ `.lrc`** (chạm từng dòng để tua), **Hẹn giờ tắt nhạc** (15/30/45/60p, hết bài này), **AirPlay / Audio Output (`AVRoutePickerView`)**, và **Hàng đợi phát (Up Next)** kéo thả đổi thứ tự.
- **Quản lý Thư viện 4 Tab trực quan:**
  1. **Thư viện:** Bộ lọc nhanh (Mới thêm, Tên A-Z, Nghệ sĩ, Yêu thích, Nghe gần đây), vuốt sang phải để **Phát tiếp theo**, vuốt sang trái để **Xóa**.
  2. **Playlist:** Tạo/đổi tên/đổi ảnh bìa, ảnh ghép 4 bìa tự động, thêm nhiều bài cùng lúc, kéo thả sắp xếp thứ tự.
  3. **Thư mục:** Duyệt cây thư mục thực tế trong Sandbox và đồng bộ nhanh từ ứng dụng Tệp.
  4. **Tìm kiếm:** Tìm tức thì theo tên bài, nghệ sĩ, album, tên file gốc (**hỗ trợ tiếng Việt không dấu**).

---

## Cách 1: Build & Cài trực tiếp bằng Xcode (trên máy Mac)

### Yêu cầu
- macOS 14+ & **Xcode 15.0+** (hỗ trợ iOS 17 SDK).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen).

### Các bước thực hiện
1. Cài đặt XcodeGen (nếu chưa có):
   ```bash
   brew install xcodegen
   ```
2. Tạo file dự án `Sonora.xcodeproj` sạch từ `project.yml`:
   ```bash
   xcodegen generate
   ```
3. Mở dự án bằng Xcode:
   ```bash
   open Sonora.xcodeproj
   ```
4. Trong Xcode, chọn target **Sonora** → tab **Signing & Capabilities**:
   - Đánh dấu **Automatically manage signing**.
   - Chọn **Team** là Apple ID của bạn (tài khoản Apple miễn phí vẫn cài được trực tiếp lên iPhone!).
   - Đổi **Bundle Identifier** nếu cần (ví dụ: `com.<ten-cua-ban>.sonora`).
5. Kết nối **iPhone 15 Pro** bằng cáp USB-C, chọn thiết bị trên thanh công cụ Xcode và nhấn **`⌘ + R`** để build và cài đặt.
6. Trên iPhone (lần cài đầu tiên): vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → chọn tài khoản Apple ID của bạn → bấm **Tin cậy (Trust)**.

---

## Cách 2: Tạo file `.ipa` qua GitHub Actions (KHÔNG cần máy Mac — dùng ngay từ Windows)

Dự án đã tích hợp sẵn workflow tại [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) để build file `.ipa` miễn phí trên máy chủ macOS của GitHub.

### Bước 1: Đưa mã nguồn lên GitHub
Mở PowerShell tại thư mục dự án (`d:\Persnal\APPMZ`):
```powershell
git init
git add .
git commit -m "Initial commit: Sonora iOS Music Player"
git branch -M main
git remote add origin https://github.com/<username>/<repo-name>.git
git push -u origin main
```

### Bước 2: Tải file `Sonora-unsigned.ipa`
1. Mở repository của bạn trên trình duyệt web GitHub → chọn tab **Actions**.
2. Chọn workflow **Build Sonora iOS IPA** (tự động chạy sau khi push, hoặc bấm nút **Run workflow**).
3. Chờ khoảng 2–4 phút cho đến khi build báo dấu tích xanh.
4. Cuộn xuống mục **Artifacts** ở cuối trang run và tải xuống **`Sonora-unsigned-ipa`** (giải nén sẽ được file `Sonora-unsigned.ipa`).

### Bước 3: Cài `.ipa` lên iPhone 15 Pro từ Windows
Bạn có thể dùng một trong các công cụ phổ biến sau (đều hỗ trợ tài khoản Apple ID miễn phí):

- **Sideloadly (Đơn giản nhất trên Windows):**
  1. Tải [Sideloadly](https://sideloadly.io/) và cài iTunes/iCloud bản tải trực tiếp từ Apple (không dùng bản Microsoft Store).
  2. Cắm iPhone 15 Pro vào PC, mở Sideloadly, kéo thả file `Sonora-unsigned.ipa` vào.
  3. Nhập Apple ID của bạn → bấm **Start**.
  4. Trên iPhone: bật **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ Nhà phát triển (Developer Mode)** và **Tin cậy ứng dụng** trong **Cài đặt chung → Quản lý VPN & Thiết bị**.
- **SideStore / AltStore:**
  - Chép `Sonora-unsigned.ipa` vào ứng dụng Tệp trên iPhone → mở bằng **SideStore** hoặc **AltStore** để cài và tự động làm mới định kỳ 7 ngày ngay trên iPhone (không cần cắm máy tính).

---

## Mẹo sử dụng nhanh trên iPhone 15 Pro

- **Chép cả kho nhạc siêu nhanh:** Mở ứng dụng **Tệp (Files)** trên iPhone → chọn **Trên iPhone của tôi → Sonora → Music** → dán toàn bộ các thư mục nhạc bạn đã tải về vào đây → mở Sonora và kéo xuống để làm mới (hoặc bấm **Quét thư mục App**).
- **Lời bài hát đồng bộ (`.lrc`):** Đặt file `.lrc` có cùng tên với bài hát trong cùng thư mục (ví dụ `LacTroi.flac` và `LacTroi.lrc`). Khi phát nhạc, bấm biểu tượng lời bài hát ở góc dưới bên trái màn hình **Now Playing** — bạn có thể chạm vào bất kỳ câu hát nào để tua đến đúng đoạn đó.
- **Định dạng Lossless:** Các file `.flac`, `.wav`, `.alac` sẽ tự động hiển thị nhãn `LOSSLESS` và giữ nguyên chất lượng gốc khi phát qua AirPods / DAC ngoài USB-C trên iPhone 15 Pro.
