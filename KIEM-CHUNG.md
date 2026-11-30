# OCS Browser v3 — Tài liệu kiểm chứng trên iPhone thật

**Tên app ngoài màn hình chính: OCS Browser** (bản 3.0.0, hỗ trợ iOS 16.0+ trở lên, tương thích tốt cả iOS 16.7.1 lẫn iOS 17/18).
Bundle ID giữ nguyên `com.ocslongat.manager` nên cài đè lên bản cũ bình thường.
Lưu ý dữ liệu: v3 dùng kho lưu profile mới nên danh sách profile seed cũ (24 profile mẫu của bản Antigravity) sẽ KHÔNG hiện lại — app mở lên trống, tự tạo profile thật của mình. Đây là chủ đích.

## Bản v3 khác bản cũ ở đâu (toàn bộ là cơ chế thật, không còn đồ vẽ)

| Hạng mục | Bản cũ | Bản v3 |
|---|---|---|
| Cách ly profile | iOS <17 rớt về kho dùng chung | Chỉ dùng `WKWebsiteDataStore(forIdentifier:)` theo từng profile, bỏ hẳn đường fallback dùng chung |
| Proxy | Ô nhập chữ, không dùng | Áp thật bằng `WKWebsiteDataStore.proxyConfigurations` (ProxyConfiguration HTTP CONNECT + user/pass, iOS 17+), có nút **Kiểm tra proxy** hiện IP thoát thật |
| Chấm đăng nhập FB | Công tắc bật tay, mặc định xanh | Đọc cookie thật trong kho của profile (`c_user` = đã ĐN Facebook, `SID`/`SAPISID` = đã ĐN Google). Chưa kiểm tra = chấm xám |
| Tab | Không có, 1 trang/profile | Tab thật: mỗi tab 1 WKWebView riêng, dùng chung kho cookie của profile, lưu lại khi tắt app |
| Profile mẫu | Tự đẻ 24 profile giả + số đếm nhóm bịa (16/20/18...) | Mở app = 0 profile, màn hình trống có nút "Tạo profile đầu tiên"; số đếm nhóm là số thật |
| Tiện ích | Không có | Theo từng profile: chặn quảng cáo (WKContentRuleList), chế độ tối (chích CSS), User-Agent riêng, tìm trong trang |
| Icon | File .ico Windows, project không có asset catalog | Icon từ **bộ icon OCS do user gửi**, đã chuẩn hoá 1024×1024 không alpha, đóng vào `AppIcon.appiconset` đúng chuẩn iOS |

## Cách đẩy lên GitHub để build IPA

Workflow có sẵn trong repo: `.github/workflows/build-ios.yml` — tự chạy khi **push lên nhánh `main`** (hoặc vào tab Actions bấm chạy tay *workflow_dispatch*), build bằng máy macOS của GitHub, xuất artifact tên **OCS-LONG-AT-iOS-IPA** (bên trong là file `OCS_LONG_AT.ipa`).

Cách làm trên máy tính của bạn:

1. Giải nén `MuseBox-v3.zip`, chép đè toàn bộ nội dung vào thư mục clone của repo `vulongvy/ocs-long-at` trên máy (đúng cấu trúc: `MuseBox-iOS/`, `.github/`, `KIEM-CHUNG.md` ở gốc).
2. Mở Terminal / PowerShell tại thư mục clone đó, chạy:
   ```
   git add -A
   git commit -m "OCS Browser v3: proxy that, tab that, trang thai cookie that"
   git push
   ```
3. Vào https://github.com/vulongvy/ocs-long-at/actions — chờ lượt build mới nhất xanh (khoảng vài phút). **Lượt build đầu tiên này cũng là phép thử biên dịch thật** (bản v3 được viết và kiểm tra tĩnh trên máy Linux, không có Xcode để biên dịch trước). Nếu build đỏ, mở log bước "Build App for iOS Device (Unsigned)" và gửi lại log cho Muse sửa.
4. Tải artifact **OCS-LONG-AT-iOS-IPA** → giải nén được `OCS_LONG_AT.ipa` → cài bằng Sideloadly như các lần trước (cắm cáp, kéo file IPA vào, bấm Start, sau đó vào Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị → Tin cậy).

## Checklist tự kiểm chứng trên iPhone (làm đủ 5 mục mới tính là đạt)

### 1. Hai profile độc lập thật
- [ ] Tạo profile **A** và **B**.
- [ ] Mở A → vào Facebook → đăng nhập tài khoản thật.
- [ ] Quay ra danh sách: thẻ A chấm **xanh "Đã ĐN FB"**, thẻ B chấm **đỏ "Chưa ĐN FB"** (nếu cả hai xám "Chưa kiểm tra" thì mở mục sửa profile A/B rồi bấm "Làm mới trạng thái").
- [ ] Mở B → vào Facebook: phải ở trạng thái **chưa đăng nhập**. Nếu B cũng đã đăng nhập sẵn như A → cách ly hỏng, báo lại ngay.

### 2. Proxy riêng từng profile
- [ ] Mở sửa profile A → điền proxy dạng `host:port` hoặc `user:pass@host:port` → bấm **Kiểm tra proxy**: phải hiện **IP của proxy**, khác IP nhà bạn (tự đối chiếu bằng cách mở Safari vào trang xem IP, hoặc kiểm tra profile B).
- [ ] Mở sửa profile B (không điền proxy) → **Kiểm tra proxy**: phải hiện **IP trực tiếp của máy/nhà bạn**.
- [ ] Mở trình duyệt của A lướt thử 1 trang xem IP (vd trang "what is my ip"): IP phải trùng IP proxy ở trên. Đổi proxy trong A xong phải **mở lại trình duyệt** mới có hiệu lực (giới hạn của WebKit: proxy chỉ áp cho trang được tạo sau khi đặt).

### 3. Tab thật trong 1 profile
- [ ] Mở profile A → bấm **+** mở tab 2 → tab 1 mở Muse.ai, tab 2 mở YouTube.
- [ ] Chuyển qua lại 2 tab: mỗi tab giữ đúng trang của nó.

### 4. Tắt app mở lại còn nguyên
- [ ] Vuốt tắt hẳn OCS Browser trong đa nhiệm → mở lại.
- [ ] Profile còn đủ, A vẫn đăng nhập Facebook (chấm xanh), các tab của A còn nguyên URL.

### 5. Chặn quảng cáo theo profile
- [ ] Sửa profile A: bật **Chặn quảng cáo**. Sửa profile B: tắt.
- [ ] Mở cùng một trang báo/trang tin nhiều quảng cáo ở cả A và B, so sánh: A phải ít quảng cáo hơn rõ rệt. (Bộ lọc là danh sách domain quảng cáo phổ biến dạng cơ bản — không phải EasyList đầy đủ nên không chặn 100%.)

## Giới hạn đã biết (nói thẳng, không giấu)

- **Chưa biên dịch thử trước được** — viết trên Linux không có Xcode; lượt GitHub Actions đầu tiên là phép thử biên dịch. Có lỗi thì gửi log về sửa.
- Trạng thái đăng nhập **Claude/Muse là suy đoán** theo tên cookie chứa "session" (hai trang này không công bố tên cookie chuẩn) — có thể sai. Facebook (`c_user`) và Google (`SID`/`SAPISID`) là tín hiệu đáng tin.
- Proxy hỗ trợ kiểu **HTTP CONNECT** (kiểu phổ biến của proxy dân dụng/bán lẻ). Proxy SOCKS5 thuần thì API này không đi trực tiếp được.
- Proxy hỏng/chết thì profile đó **không lướt web được** (cố ý chặn failover để không lộ IP thật trong lúc UI vẫn hiện có proxy).
- File backup JSON chỉ chứa thông tin profile + lịch sử + tab, **không chứa cookie** — chuyển máy khác phải đăng nhập lại.
- Chế độ tối là chích CSS đảo màu — trang nào cấu trúc lạ có thể hiển thị không hoàn hảo.
- Đăng nhập Google trong trình duyệt nhúng đôi khi bị Google khó tính ("trình duyệt không an toàn") — nếu gặp, chụp màn hình lỗi gửi lại, đừng cố bấm tiếp nhiều lần.
