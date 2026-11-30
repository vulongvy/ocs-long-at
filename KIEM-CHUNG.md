# OCS Browser v3.1 — Tài liệu kiểm chứng trên iPhone thật

**Tên app ngoài màn hình chính: OCS Browser** — bản **3.1.0**, hỗ trợ **iOS 16.0 trở lên** (tương thích cả iOS 16.7.1 lẫn iOS 17/18, kích hoạt toàn bộ cơ chế WebKit/Proxy native trên iOS 17+ và tự động chạy cơ chế lưu trữ độc lập trên iOS 16).
Bundle ID giữ nguyên `com.ocslongat.manager` nên cài đè lên bản đang dùng bình thường, profile đã tạo ở bản trước vẫn mở được: các trường dữ liệu mới (loại tài khoản, loại proxy, bookmark, zoom...) tự nhận giá trị mặc định, loại tài khoản được suy từ tên nhóm cũ.
Lưu ý: cài đặt chung của app (UA mặc định, chế độ xem...) được đặt lại về mặc định của v3.1 một lần khi lên bản này — đây là chủ đích để UA Safari mới có hiệu lực.

## Cách đẩy lên GitHub để build IPA

Workflow có sẵn trong repo: `.github/workflows/build-ios.yml` — tự chạy khi **push lên nhánh `main`** (hoặc vào tab Actions bấm chạy tay), build bằng máy macOS của GitHub, xuất artifact **OCS-LONG-AT-iOS-IPA** (bên trong là file `OCS_LONG_AT.ipa`).

1. Giải nén `OCS-Browser-v3.1.zip`, chép đè toàn bộ nội dung vào thư mục clone của repo `vulongvy/ocs-long-at` (đúng cấu trúc: `MuseBox-iOS/`, `.github/`, `KIEM-CHUNG.md` ở gốc).
2. Tại thư mục clone: `git add -A` → `git commit -m "OCS Browser v3.1"` → `git push`.
3. Chờ Actions build xong, tải artifact, cài IPA như các bản trước.
4. Mở app lên iPhone và kiểm chứng theo các vòng dưới đây. **Chỉ khi chính bạn làm được trên máy thật thì mới tính là tính năng chạy.**

## Bản v3.1 sửa/thêm những gì (toàn bộ là cơ chế WebKit/iOS thật)

| Hạng mục | Cách làm thật |
|---|---|
| Đăng nhập Google/YouTube | Profile không có UA riêng thì dùng **UA Safari iOS 18** của app (bản trước chạy UA trần của WKWebView nên Google chặn/đá vòng đăng nhập). Trạng thái có thêm **YouTube** (cookie trên youtube.com) và **Zalo** (suy đoán theo cookie phiên zalo.me) |
| Loại tài khoản (ProfileType) | Tạo profile chọn loại TRƯỚC: Facebook / Zalo / YouTube / Muse / Google-Gmail / Web chung. Tên + nhóm được gợi ý theo loại, tab đầu mở đúng trang chủ của loại, thẻ profile hiện icon + huy hiệu màu theo loại, đổi loại được cả sau khi tạo |
| Proxy 3 loại | HTTP = `ProxyConfiguration(httpCONNECTProxy:tlsOptions:nil)`; HTTPS = cùng init nhưng có `NWProtocolTLS.Options()`; SOCKS5 = `ProxyConfiguration(socksv5Proxy:)`. Chuỗi proxy có tiền tố scheme (`socks5://...`) thì tiền tố thắng picker. Đều `applyCredential` + `allowFailover = false` |
| Lịch sử | Xem được từ 3 chỗ: nút đồng hồ trong trình duyệt, ô **Lịch sử** trong lưới lối tắt, mục "Lịch sử duyệt web" trong chi tiết profile. Bấm 1 mục = mở lại trang đó. Xoá được từng mục (vuốt) lẫn xoá hết |
| Bookmark trang web | Nút sao trên thanh công cụ lưu trang của tab hiện tại theo từng profile; danh sách mở từ nút bookmarks / lưới lối tắt / chi tiết profile; đổi tên (nhấn giữ) + vuốt xoá |
| Lưới lối tắt | Nút lưới ở góc TRÁI trên cùng trong trình duyệt: ô dịch vụ (Facebook, Zalo, YouTube, Claude, Muse, Gmail, Google — loại của profile xếp đầu, tô nổi bật) + ô chức năng (Lịch sử, Yêu thích, Tab mới, Trang chủ, Chi tiết profile, Kiểm tra proxy, Desktop, Lưu PDF, Chụp ảnh trang, Sao lưu, Tải xuống, Tab ẩn danh, Test rò rỉ IP/DNS, Về danh sách) + trượt zoom trang |
| Popup / tab mới từ trang | `window.open` / `target=_blank` (luồng đăng nhập hay dùng) → mở **tab mới trong cùng profile**, không còn bấm mà không có phản ứng |
| Thanh địa chỉ (omnibox) | Gõ được: giống URL thì mở thẳng, còn lại tìm bằng máy tìm kiếm đã chọn trong Cài đặt (Google / DuckDuckGo / Bing) |
| Chế độ Desktop | Theo từng profile: UA Safari macOS + `preferredContentMode = .desktop`. Bật/tắt trong chi tiết profile hoặc ô Desktop ở lưới lối tắt |
| Tổng quan tab | Nút số tab trên thanh tab mở lưới các tab: bấm chuyển tab, × đóng, + thêm, "Đóng tất cả tab" (tự tạo 1 tab trang chủ thay thế — profile không bao giờ rơi vào 0 tab) |
| Tải xuống | Link tải / file trình duyệt không hiển thị được → `WKDownload` chạy trong chính phiên của profile (đúng proxy + đúng đăng nhập). File về `Documents/Profiles/<UUID profile>/Downloads/`, danh sách Tải xuống có tiến trình + nút Huỷ (huỷ hẳn, không giữ resume), mở/chia sẻ file, vuốt xoá = xoá cả file |
| Khoá app | Cài đặt → "Khoá app bằng Face ID / mã máy" (`deviceOwnerAuthentication`): mở app và quay lại từ nền đều bắt xác thực. Máy không có mã khoá/Face ID thì tự vô hiệu (không khoá nhầm chủ máy) |
| Sao lưu / Phục hồi | File gồm profile + cấu hình + proxy + tab + lịch sử + bookmark + **COOKIE ĐĂNG NHẬP** (đọc/ghi qua `WKHTTPCookieStore`). Tuỳ chọn đặt mật khẩu: AES-GCM, khoá suy ra PBKDF2-HMAC-SHA256 (salt 16 byte, 100.000 vòng), file `.ocsbackup`; sai mật khẩu báo lỗi rõ, không nạp nửa vời. Cái KHÔNG xuất được bằng API chính thống chỉ là **localStorage/IndexedDB** của trang |
| Xuất/nhập từng profile | Chi tiết profile → "Xuất profile này" (kèm cookie, tuỳ chọn mật khẩu). Màn hình chính → "Nhập profile" → thành profile MỚI (tên + " (nhập)"), cookie nạp vào kho của profile mới |
| Xuất từng file riêng | Sao lưu → "Xuất từng profile thành file riêng": mỗi profile 1 file mang tên profile, trong thư mục `Documents/OCS-Backup-<ngày giờ>/`, chia sẻ cả thư mục |
| Thư mục riêng từng profile | File lưu từ trình duyệt (PDF trang, ảnh chụp trang, file tải xuống) đều nằm trong `Documents/Profiles/<UUID profile>/` — không trộn chung |
| Cách ly nhìn thấy được | Chi tiết profile hiện: định danh kho (8 ký tự đầu của UUID), **số cookie của riêng profile đó**, số bản ghi dữ liệu theo loại, số file đã lưu |
| Quản lý cookie | Chi tiết profile → "Quản lý cookie theo domain": liệt kê cookie nhóm theo domain, vuốt xoá cookie 1 domain (xử lý đăng nhập kẹt), xoá sạch cookie |
| Cảnh báo trùng IP | Màn hình chính → "Kiểm tra tất cả proxy": gom IP thoát theo nhóm; ≥2 profile trùng IP = cảnh báo đỏ (nguy cơ liên đới tài khoản); proxy chết liệt kê riêng |
| Chặn bung app ngoài | Link scheme lạ (`fb://`, `zalo://`, `tel:`...) bị **huỷ + hiện thông báo**, không đá sang app Facebook/Zalo thật làm lộ liên kết tài khoản |
| Zoom trang | Stepper 50%–200% theo profile (lưới lối tắt hoặc chi tiết profile), áp bằng `WKWebView.pageZoom` |
| Tự xoá cache khi đóng | Toggle theo profile: rời trình duyệt thì xoá cache (giữ cookie + localStorage, giữ đăng nhập) |
| Mở nhanh profile | Mỗi profile có link `ocsbrowser://profile/<UUID>`: chi tiết profile → "Tạo lối tắt mở nhanh" để chia sẻ link. Mở link là vào thẳng trình duyệt của profile đó |
| Tab ẩn danh | Ô trong lưới lối tắt: trình duyệt mini dùng kho tạm (`nonPersistent` — chỗ DUY NHẤT trong app dùng kho tạm), không thuộc profile nào, đóng là mất hết cookie/lịch sử, không ghi vào lịch sử profile |
| Đặt lại toàn bộ | Cài đặt → Vùng nguy hiểm → "Đặt lại toàn bộ ứng dụng" (xác nhận 2 lần): xoá mọi profile + mọi kho dữ liệu + cài đặt về mặc định |
| CRUD đầy đủ | Cái gì tạo được thì sửa/xoá được: bookmark (tạo/đổi tên/xoá), lịch sử (xoá từng mục/xoá hết), tab (đóng từng cái/đóng tất cả), profile (xoá từ menu thẻ ở màn hình chính hoặc nút đỏ cuối chi tiết profile, xoá kèm kho dữ liệu). Profile nhập từ file hay nhân bản cũng sửa/xoá bằng đúng các đường này |

## Giới hạn phải biết trước (nói thẳng, không hứa quá)

- Động cơ vẫn là WebKit của Apple (mọi trình duyệt trên iOS đều vậy) — **không chạy được extension kiểu Chrome**, app cũng **không mượn được phiên Google của Safari/hệ thống**: mỗi profile tự đăng nhập và giữ phiên trong kho riêng của nó.
- "Đọc tài khoản Google" trong chi tiết profile là **dò email trong nội dung trang myaccount.google.com** (heuristic), không phải API chính thức — Google đổi giao diện là có thể không đọc được.
- Trạng thái Zalo và Claude/Muse là **suy đoán theo tên cookie phiên**, có thể lệch; Facebook/Google/YouTube đọc theo cookie phiên chuẩn nên tin cậy hơn.
- Backup không chứa localStorage/IndexedDB (iOS không cho xuất) → Facebook/YouTube/Google thường giữ được đăng nhập sau phục hồi; **Zalo Web / Muse có thể bắt đăng nhập lại** — đó là giới hạn nền tảng, không phải lỗi backup.
- iOS **không cho app tự thêm icon ra màn hình chính**: lối tắt mở nhanh là link `ocsbrowser://...`; muốn có icon ngoài màn hình chính thì mở link đã chia sẻ trong Safari → Chia sẻ → "Thêm vào Màn hình chính", hoặc tạo Shortcut của iOS trỏ tới link đó.
- Test rò rỉ IP/DNS dùng trang ngoài **ipleak.net** đo ngay trong phiên của profile (app không tự đo được WebRTC).

---

## VÒNG KIỂM CHỨNG — làm trên iPhone thật, theo thứ tự

### 1. Cách ly profile (nền tảng của mọi thứ)
1. Tạo profile A (loại Facebook), mở Facebook, đăng nhập tài khoản 1.
2. Tạo profile B, mở Facebook trong B → phải **chưa đăng nhập**.
3. Quay lại A → vẫn đăng nhập. ✅ nếu A/B độc lập hoàn toàn.

### 2. Cách ly nhìn thấy được (mục dữ liệu từng profile)
1. Sau vòng 1, mở chi tiết profile B → mục "Kho dữ liệu riêng": **số cookie của B phải không chứa phiên Facebook** (mở "Quản lý cookie theo domain" của B: không có domain facebook.com), định danh kho của B khác của A.
2. Mở chi tiết profile A: có cookie facebook.com, số cookie lớn hơn B rõ rệt. ✅

### 3. Phiên Google chung trong profile
1. Tạo profile loại **Google**, đăng nhập Google 1 lần trong profile đó.
2. Trong **cùng profile**, mở lần lượt: Gmail (`mail.google.com`), YouTube (`youtube.com`), Drive (`drive.google.com`) → **cả 3 phải vào thẳng, không hỏi đăng nhập lại** (cùng một phiên Google trong một kho dữ liệu).
3. Mở Gmail trong **profile khác** → phải **chưa đăng nhập** (cách ly). ✅

### 4. Đăng nhập Google/YouTube bằng UA Safari (vết thương cũ)
1. Tạo profile mới, mở YouTube, bấm đăng nhập Google → phải vào được, YouTube hiện avatar tài khoản.
2. Ra chi tiết profile → "Làm mới trạng thái": chấm **YouTube** và **Google/Gmail** phải xanh.
3. Bấm "Đọc tài khoản Google" → đối chiếu email hiện ra với tài khoản vừa đăng nhập.
4. ⚠️ Nếu vẫn bị Google chặn: **ghi lại NGUYÊN VĂN dòng lỗi Google hiện trên màn hình** và báo lại — đó là dữ kiện để xử tiếp, đừng tự kết luận nguyên nhân.

### 5. Tạo profile theo loại tài khoản
1. Tạo profile chọn loại **YouTube** → thẻ ở màn hình chính hiện huy hiệu **YTB** màu đỏ; mở lên, tab đầu là `youtube.com`.
2. Tạo profile loại **Zalo** → tab đầu mở `chat.zalo.me`.
3. Profile tạo từ bản trước (chưa có loại): mở app không crash, thẻ hiện loại suy từ nhóm cũ. ✅

### 6. Proxy từng profile + 3 loại proxy
1. Điền proxy vào profile A (để trống ở B) → trong A bấm "Kiểm tra proxy": ra **IP của proxy**; trong B: ra IP nhà. Mở trang web trong A phải qua proxy (IP thoát khác B).
2. Có proxy SOCKS5: đổi Loại proxy sang **SOCKS5**, điền proxy socks5 → Kiểm tra proxy bằng **chính nút đó** phải ra IP của proxy socks5.
3. Nếu chỉ có 1 loại proxy: test loại đang có và ghi rõ "chưa test loại còn lại".

### 7. Lưới lối tắt góc trái + lịch sử
1. Đang trong trình duyệt → bấm nút lưới **góc trái trên cùng** → thấy lưới lối tắt.
2. Bấm ô **Lịch sử** → mở được lịch sử của profile; bấm 1 mục → trang đó mở lại trong tab hiện tại.
3. Quay lại lưới, bấm ô **YouTube** khi đang ở trang khác → tab chuyển sang `youtube.com`.
4. Lướt 2 trang bất kỳ → mở Lịch sử từ nút đồng hồ trên thanh công cụ: thấy đủ cả 2; vào chi tiết profile → "Lịch sử duyệt web" cũng thấy đủ (3 lối vào, 1 dữ liệu).

### 8. Bookmark + vòng CRUD
1. Mở 1 trang → bấm **sao** trên thanh công cụ (sao vàng) → mở danh sách Yêu thích: thấy trang đó. Tắt app, mở lại: còn nguyên.
2. Trong danh sách Yêu thích: **nhấn giữ** trang đó → Đổi tên → tên mới hiện ra; vuốt → xoá được.
3. Vào Lịch sử: **vuốt xoá 1 mục ở giữa danh sách** → chỉ mục đó mất, các mục khác nguyên.
4. Mở tổng quan tab → "Đóng tất cả tab" → profile còn đúng 1 tab trang chủ, không lỗi.
5. Tạo 1 profile thừa → vào chi tiết của nó → nút đỏ **"Xoá profile này"** → xác nhận → profile biến mất; tạo lại profile cùng tên → mở Facebook phải **đăng nhập lại từ đầu** (kho dữ liệu cũ đã mất thật). ✅

### 9. Tab thật + popup đăng nhập
1. Trong 1 profile mở 3 tab 3 trang khác nhau → chuyển qua lại, mỗi tab giữ đúng trang của nó; tắt/mở app: tab còn nguyên.
2. Bấm 1 link có mở tab mới (hoặc đi qua luồng đăng nhập Google/Facebook có popup) → **tab mới tự mở trong cùng profile**, không đơ, không mất phiên.

### 10. Thanh địa chỉ + máy tìm kiếm
1. Gõ từ khoá (vd "thời tiết hôm nay") vào thanh địa chỉ → ra kết quả tìm kiếm.
2. Vào Cài đặt đổi máy tìm kiếm sang DuckDuckGo → quay lại gõ từ khoá → kết quả từ DuckDuckGo.

### 11. Sao lưu CÓ cookie + mật khẩu
1. Trong profile A (đã đăng nhập Facebook ở vòng 1): Cài đặt → Sao lưu & Phục hồi → bật "Đặt mật khẩu cho file backup", đặt mật khẩu, **Xuất File Sao Lưu** (file `.ocsbackup`).
2. Xoá profile A (kèm dữ liệu).
3. Phục hồi từ file vừa xuất → nhập đúng mật khẩu → mở profile A: **Facebook PHẢI còn đăng nhập**, chấm trạng thái xanh, bookmark + lịch sử quay lại đủ.
4. Thử lại với **mật khẩu sai** → phải báo sai mật khẩu rõ ràng và **không nạp nửa vời**.
5. (Kỳ vọng đúng giới hạn) Nếu trong profile có Zalo Web/Muse bắt đăng nhập lại sau phục hồi: đó là giới hạn localStorage đã ghi ở trên, **không tính là lỗi backup**.

### 12. Xuất từng file riêng + xuất/nhập 1 profile
1. Sao lưu → "Xuất từng profile thành file riêng" → kiểm tra thư mục `OCS-Backup-<ngày giờ>`: **đúng 1 file cho mỗi profile, tên file là tên profile**.
2. Chi tiết 1 profile đang đăng nhập → "Xuất profile này" → màn hình chính → "Nhập profile" chọn file đó → xuất hiện profile mới tên có " (nhập)" và **vẫn còn đăng nhập**.

### 13. Quản lý cookie theo domain
1. Trong profile đang đăng nhập Facebook: chi tiết profile → "Quản lý cookie theo domain" → vuốt xoá domain `facebook.com` → mở lại Facebook trong profile đó: **văng đăng nhập**; profile khác vẫn nguyên. ✅

### 14. Cảnh báo trùng IP thoát
1. Đặt **cùng 1 proxy** cho 2 profile → màn hình chính → "Kiểm tra tất cả proxy" → phải hiện **cảnh báo trùng IP** liệt kê cả 2 profile.
2. Đổi 1 profile sang proxy khác → kiểm tra lại: hết cảnh báo trùng.

### 15. Tải xuống
1. Trong profile đã đăng nhập Google: mở Drive web (`drive.google.com`), tải 1 file về.
2. File phải hiện trong danh sách **Tải xuống** (nút tải trên thanh công cụ / ô Tải xuống trong lưới lối tắt), tải xong bấm mở/chia sẻ được.
3. Vuốt xoá mục đó → file cũng mất (kiểm tra lại danh sách + mở lại không còn).

### 16. Chặn bung app ngoài
1. Trong 1 profile, bấm link/thao tác có ý mở app Facebook/Zalo thật (link `fb://`, nút "Mở trong app"...) → app **không** bị đá sang app thật, hiện thông báo "Đã chặn mở app ngoài". ✅

### 17. Mở nhanh profile bằng link
1. Chi tiết profile → "Tạo lối tắt mở nhanh" → chia sẻ link `ocsbrowser://profile/...` (gửi vào Ghi chú/Tin nhắn của chính bạn).
2. Bấm vào link đó → app mở **thẳng trình duyệt của đúng profile đó**.
3. Muốn icon ngoài màn hình chính: mở link trong Safari → Chia sẻ → "Thêm vào Màn hình chính" (iOS không cho app tự tạo icon này).

### 18. Tab ẩn danh
1. Lưới lối tắt → "Tab ẩn danh" → lướt 1 trang, đăng nhập thử 1 trang bất kỳ → **Đóng** sheet.
2. Mở lại Tab ẩn danh → mọi thứ trống trơn (không còn đăng nhập); lịch sử của profile đang mở **không** có các trang vừa lướt ẩn danh. ✅

### 19. Test rò rỉ IP/DNS
1. Trong profile có proxy: lưới lối tắt → "Test rò rỉ IP/DNS" → trang ipleak.net mở trong tab hiện tại; IP hiện ra phải là **IP của proxy**, không phải IP nhà.

### 20. Face ID
1. Cài đặt → bật "Khoá app bằng Face ID / mã máy" → thoát app ra màn hình chính → mở lại: **bắt xác thực** mới vào được.
2. Đưa app xuống nền rồi quay lại: cũng bắt xác thực lại.

### 21. Chặn quảng cáo (A/B)
1. Profile bật "Chặn quảng cáo": mở 1 trang tin nhiều quảng cáo → đỡ quảng cáo hơn hẳn.
2. Profile tắt chặn quảng cáo mở cùng trang → quảng cáo hiện bình thường. (Bộ lọc là danh sách domain quảng cáo phổ biến, không phải EasyList đầy đủ.)

### 22. Khởi động lại còn nguyên
1. Tắt hẳn app (vuốt khỏi đa nhiệm), mở lại: profile, tab, lịch sử, bookmark, trạng thái đăng nhập đều còn nguyên.

---

## Lộ trình v3.2 (chưa làm — chỉ ghi để khỏi quên)

- Sao lưu tự động theo lịch lên iCloud Drive.
- User script tuỳ biến: dán JS riêng chạy theo từng profile.
- Dịch trang qua lớp phủ.
- Thống kê hoạt động theo ngày (số phiên, thời gian dùng theo profile).
- Mở lại tab vừa đóng.
