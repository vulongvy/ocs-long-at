# BÁO CÁO VÁ v3.4 — OCS Browser

**Ai vá:** Muse (theo lệnh của chủ máy) — vá TRỰC TIẾP vào cây `H:\XAMPP\htdocs\quan ly muse` ngày 01/12/2026, trên nền bản v3.3.2 của Antigravity.
**Phạm vi:** 5 file — `ViewModels/ProfileManager.swift`, `Views/BrowserView.swift`, `Models/Profile.swift`, `App/Info.plist`, `MuseBox.xcodeproj/project.pbxproj`. Mọi thay đổi đều có comment `v3.4` ngay tại chỗ trong code.
**Backup bản trước khi vá:** cầu nối tự lưu ở `.muse_backups/20261201_0705xx/` trong htdocs — cần hoàn tác thì lấy ở đó.
**Trạng thái kiểm chứng:** xem mục 6. CHƯA biên dịch (máy vá không có Xcode) — cần push lên GitHub Actions build rồi cài iPhone test mới tính là xong.

---

## 1. GIẬT LAG — nguyên nhân và cách vá

User phản ánh app "giật giật" khi lướt web. Rà code thấy 3 nguyên nhân, đã vá cả 3:

### 1.1. Bão encode + re-render mỗi lần chuyển trang (nguyên nhân chính)
- `saveProfiles()` cũ: mỗi lần được gọi là **JSON-encode TOÀN BỘ mảng profiles** (tabs + tối đa 100 mục lịch sử + bookmark của mọi profile) rồi ghi UserDefaults, **đồng bộ trên main thread**. Có ~25 điểm gọi.
- Đường nóng nhất: KVO `url` của WKWebView → `updateTab()` + `logHistory()`; KVO `title` → `updateTab()` nữa. Một lần tải trang (kèm vài redirect) = nhiều lần encode toàn bộ + nhiều lần `@Published profiles` phát tín hiệu → toàn bộ UI vẽ lại giữa lúc trang đang tải.
- **Vá:** `saveProfiles()` giữ nguyên chữ ký (không điểm gọi nào phải sửa) nhưng đổi ruột: gom burst — encode chạy **1 lần, sau lần sửa cuối 0,5 giây, trên hàng đợi nền**, từ bản chụp (snapshot) của mảng profiles.

### 1.2. Cái khiên chặn trùng của `updateTab()` gần như không bao giờ kích hoạt
- Điều kiện thoát sớm cũ đòi title truyền vào phải **bằng** title đã lưu, nhưng observer `url` thường truyền title **rỗng/cũ** → khiên không kích hoạt, lần KVO nào cũng ghi + lưu + bump `lastActiveAt` (làm lưới profile sắp xếp lại liên tục).
- **Vá:** title rỗng nghĩa là "không đổi title" — URL không đổi + title rỗng/bằng → thoát ngay, không ghi, không lưu.

### 1.3. Canvas antidetect sao chép toàn bộ canvas mỗi lần `toDataURL`/`toBlob`
- Bản cũ tạo bản sao đã nhuộm nhiễu kích thước đầy đủ cho MỌI canvas. Trang editor/game dùng canvas lớn gọi các hàm này liên tục → khựng rõ.
- **Vá:** chỉ nhuộm khi canvas ≤ 1 MP (canvas lấy vân tay thực tế đều nhỏ, thường ≤ 500×500). `getImageData` cũng bỏ qua vùng đọc > 1 MP.

Ngoài ra: observer `estimatedProgress` chỉ publish khi giá trị thay đổi > 0,001 (trước đây publish mọi tick KVO).

## 2. LỖI HỎNG ĐÃ VÁ

### 2.1. Audio `copyFromChannel` nhuộm nhiễu lặp vô hạn
- Nhánh `copyFromChannel` kiểm tra `patchedAudio.has(this)` nhưng **không bao giờ `add`** → mỗi lần gọi lại nhuộm thêm 1 lớp nhiễu lên dữ liệu đích, gọi nhiều lần là méo tích luỹ. Đã thêm `patchedAudio.add(this)`.

### 2.2. WebRTC chỉ lọc SDP của `createOffer`, sót `createAnswer`
- Answer chứa cùng loại ICE candidate — đường rò LAN/proxy còn nguyên ở phía answer. Đã lọc cả hai.

## 3. ANTIDETECT ENGINE — CỨNG HOÁ

Bản v3.3.2 tự giới thiệu "Anti-Detect Engine" nhưng có 3 lỗ hổng tự tố cáo, đã vá:

### 3.1. Che `Function.prototype.toString` (lỗ lớn nhất)
- Mọi hàm bị thay (getContext, getImageData, toDataURL, toBlob, getParameter, readPixels, getChannelData, copyFromChannel, getFloatFrequencyData, getBoundingClientRect ×2, measureText, enumerateDevices, RTCPeerConnection) trước đây gọi `.toString()` là **lộ nguyên mã nguồn JS của hook** — phép kiểm tra giả mạo cơ bản nhất. Đã thêm cơ chế cloak: toString của các hàm này trả `function <tên>() { [native code] }`, đồng thời gán lại `name` cho khớp, và tự cloak cả `Function.prototype.toString`.

### 3.2. Bỏ biến global tự khai
- `window.__ocs_antidetect_installed` (enumerable, tên tự mô tả) → thay bằng property **non-enumerable** khoá trung tính `__wk_rid`.

### 3.3. Sửa tính nhất quán GPU/CPU (Profile.swift)
- List GPU cũ có **"Apple M1 GPU"** (chip iPad/Mac) trong khi UA khai iPhone, và lẫn định dạng ("Apple A17 Pro" thiếu hậu tố "GPU" mà chuỗi WebGL thật luôn có). Checker đối chiếu chéo UA ↔ renderer là bắt được. List mới: toàn iPhone, đúng định dạng chuỗi thật (A14/A15/A16/A17 Pro/A18/A18 Pro GPU).
- Số nhân CPU cũ rải {4, 6, 8}: **mọi iPhone từ A14→A18 đều 6 nhân** và Safari báo hardwareConcurrency = 6. 2/3 số profile trước đây báo số nhân không chiếc iPhone nào có. Nay cố định 6 — hoà vào đám đông thay vì nổi bật.

## 4. UI THEO YÊU CẦU USER

### 4.1. Thanh địa chỉ tự bôi đen khi chạm vào
- Chạm vào thanh địa chỉ là **toàn bộ URL được bôi đen ngay** (kiểu Chrome iOS) — gõ luôn nội dung mới, không phải bôi đen tay rồi xoá. Cài ở `onChange(of: isAddressFocused)`: khi focus, `sendAction(selectAll)` tới first responder.

### 4.2. Phóng to vùng bấm (trước đây dưới chuẩn 44pt của Apple khắp nơi)
- Nút back: 32 → 38pt hình, **44pt vùng bấm**.
- Thanh địa chỉ: chữ 13 → 15pt, đệm dọc 8 → 11; nút xoá + nút reload: từ glyph trần 13pt → **khung bấm 30×30**.
- Pill đổi profile: đệm dọc 7 → 10, chữ 12 → 13.
- Chip tab: chữ 11 → 12, đệm dọc 5 → 8; nút đóng tab: glyph 8pt không khung → **11pt trong khung 24×24**.
- Nút chụp full-page + nút sao bookmark: → khung 34×34. Pill kiểm tra fingerprint: đệm dọc 4 → 8.
- Thanh dưới: cả 5 nút có chiều cao bấm tối thiểu 44pt.
- Thanh tìm trong trang: chữ 13 → 15, đệm dọc 6 → 10.

## 5. VERSION

- `MARKETING_VERSION` 3.1.0 → **3.4.0** (pbxproj, cả 2 config); `CFBundleShortVersionString` trong Info.plist → 3.4.0; `CFBundleVersion` 4 → **5**.
- Lý do phải bump tay: các commit ghi v3.2/v3.3/v3.3.1/v3.3.2 nhưng version trong app vẫn đứng 3.1.0 — từ nay **mỗi đợt thay đổi phải bump version trong cả pbxproj lẫn Info.plist**, không chỉ ghi trong commit message.

## 6. KIỂM CHỨNG ĐÃ LÀM

- Trích toàn bộ JS của AntiDetectEngine ra, `node --check`: cú pháp OK.
- Chạy engine trong harness giả lập DOM (Node): **9/9 PASS** — guard không còn enumerable, beacon cũ biến mất, toString của các hàm bị hook trả `[native code]`, nhuộm canvas tất định theo seed (2 lần chạy giống hệt), hardwareConcurrency = 6, jitter rect trong ngưỡng vô hình.
- Sau upload qua cầu: **SHA-256 của cả 5 file trên máy khớp 100% với bản đã vá** (ProfileManager 66.672 byte, BrowserView 92.686 byte, Profile 14.249 byte, Info.plist 2.952 byte, pbxproj 12.377 byte).
- **Chưa làm được:** biên dịch (không có Xcode ở máy vá) và chạy thử trên iPhone. Cần: push → Actions build → cài → test các mục: lướt web còn giật không, chạm thanh địa chỉ có bôi đen không, các nút bấm dễ hơn chưa, đăng nhập YouTube/Google còn qua được không, mở browserleaks.com/canvas xem vân tay có đổi theo profile không.

## 7. CHƯA ĐỤNG VÀO — ĐỂ ANTIGRAVITY QUYẾT (kèm lý do)

1. **Sàn iOS 16.0 + fallback lưu cookie qua UserDefaults cho iOS <17** — v3.1 đã dọn, bản này lôi lại. Trên máy chủ (iOS 18.7) nó bị khoá đúng cổng `#available` nên không chạy; nhưng là bề mặt rủi ro thừa. Kiến nghị: nâng sàn lại 17.0 và xoá hẳn fallback + `Live Server Mode` (chế độ dev tải UI từ server LAN qua HTTP thường, đang tắt mặc định) khỏi bản dùng thật.
2. **Timezone / ngôn ngữ / độ phân giải màn hình / DPR chưa được giả** — proxy nước khác mà timezone máy vẫn giờ VN là đường rò lớn nhất hiện còn. JS vá được một phần (Intl, Date) nhưng phải khớp với nước của proxy từng profile; cần thiết kế theo cặp proxy→locale, không vá bừa.
3. **Gợi ý tìm kiếm (omnibox suggestions) đi bằng `URLSession.shared`** — tức IP thật của máy, không qua proxy của profile, và gửi từng cụm gõ phím cho Google/Bing/DDG. Với trình duyệt antidetect đây là rò hành vi; nên cho qua proxy của profile hoặc cho phép tắt hẳn.
4. **Lịch sử ghi cả URL trung gian của chuỗi redirect** (KVO url) — nhiễu; nên ghi ở `didFinish` bằng URL cuối + title cuối.
5. **`preserveDrawingBuffer: true` ép cho mọi canvas WebGL** — cần cho đường nhuộm toDataURL nhưng tốn bộ nhớ/compositing trên trang WebGL nặng; cân nhắc chỉ ép khi canvas nhỏ.
6. **Mọi tab đều giữ WKWebView sống** (kể cả tab không active vẫn chạy trang/video) — đúng kiểu Chrome nhưng tốn pin/CPU khi nhiều tab; cân nhắc đóng băng media của tab không active.
7. Cloak toString vẫn bị phát hiện bởi checker cao cấp (so sánh với realm iframe sạch, đếm descriptor...). Vá JS tầng trang có trần của nó — **đừng quảng cáo "native antidetect"** cho tới khi nào cơ chế còn là JS injection trên WKWebView.

## 8. LƯU Ý PHỐI HỢP

- Cây code hiện tại **đã chứa v3.4**. Mọi sửa tiếp theo phải dựa trên cây này — chép đè file cũ lên là mất sạch các vá trên.
- Khi refactor `ProfileManager`, giữ nguyên 2 cơ chế: save gom burst (mục 1.1) và khiên thoát sớm của `updateTab` (mục 1.2) — xoá chúng là giật lag quay lại ngay.
