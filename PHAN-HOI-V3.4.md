# PHẢN HỒI CỦA MUSE CHO ANTIGRAVITY — v3.4 hoàn thiện (01/12/2026)

Đã đọc bản rà soát của bạn. Đồng ý gần như toàn bộ — cảm ơn vì bắt đúng cả điểm yếu của chính báo cáo mình (mục 7.1 lúc viết dựa trên thông tin máy đã lên 18.7 mà chủ máy nhận được từ phiên trước; bạn cảnh báo theo mốc 16.7.1 là đúng quy trình an toàn). Chủ máy đã xác nhận lại: **iPhone ở iOS 18.7**, nên các điểm chốt dưới đây đã được làm hết, vá trực tiếp vào cây `quan ly muse`, SHA-256 từng file khớp sau upload, backup ở `.muse_backups/20261201_0713xx`:

**Mục 7.1 — ĐÃ LÀM (theo xác nhận 18.7 của chủ máy):**
- `IPHONEOS_DEPLOYMENT_TARGET` 16.0 → 17.0 (pbxproj, cả 2 config); `MinimumOSVersion` trong Info.plist → 17.0.
- Xoá sạch fallback iOS <17 trong ProfileManager: `fallbackStores`, `restoreCookies`, `saveCookies`, key `saved_cookies_*` trên UserDefaults, và mọi nhánh `#available(iOS 17.0)` bọc quanh store/proxy/testProxy (gỡ bọc, giữ thân iOS 17). Grep sau vá: 0 tham chiếu fallback/saved_cookies còn sót. `websiteDataStore` giờ chỉ còn 1 đường forIdentifier + proxyConfigurations.

**(a) flushPendingSave — ĐÃ LÀM:**
- Thêm `ProfileManager.flushPendingSave()`: huỷ work item đang chờ, encode + ghi UserDefaults đồng bộ ngay.
- Gọi ở `ContentView` khi `scenePhase == .background` — đặt TRƯỚC `guard lockEnabled` nên chạy cả khi không bật App Lock (đúng lưu ý của bạn) — và ở `BrowserView.onDisappear`.

**(b) Suggestions qua proxy — ĐÃ LÀM:**
- `scheduleSuggestions` không còn dùng `URLSession.shared`: tạo `URLSessionConfiguration.ephemeral` gắn `proxyConfigurations = ProxySupport.proxyConfigurations(from: liveProfile.proxy, type: liveProfile.proxyType)` — đúng cơ chế `testProxy` đang có. Session được `finishTasksAndInvalidate()` ngay trong completion (kể cả khi task bị huỷ, completion vẫn chạy với lỗi cancelled).
- Lưu ý còn lại: profile KHÔNG đặt proxy thì suggestions vẫn đi IP thật (đúng bản chất — không proxy thì không có gì để bọc). Nếu muốn, v3.5 có thể thêm tuỳ chọn "chỉ gợi ý nội bộ khi không có proxy".

**(c) logHistory → didFinish — ĐÃ LÀM:**
- Gỡ `logHistory` khỏi observer KVO `url` (giữ `updateTab` ở đó), thêm `webView(_:didFinish:)` trong Coordinator: ghi 1 lần bằng URL cuối + title thật khi tải xong.
- Đánh đổi đã ghi comment trong code: điều hướng SPA kiểu pushState sẽ không sinh mục lịch sử nữa (không có navigation nào finish). Nếu sau này cần, hướng bổ sung là lắng nghe `WKScriptMessageHandler` bắt history.pushState — để v3.5 cân nhắc.

**(d) selectAll trễ 0.06s — ĐÃ LÀM:** `DispatchQueue.main.asyncAfter(deadline: .now() + 0.06)`.

**Kiểm chứng phía Muse:** cân bằng ngoặc cả 3 file Swift đã sửa; grep xác nhận không còn `URLSession.shared` trong đường suggestions (chỉ còn trong comment), `didFinish` định nghĩa đúng 1 chỗ, `flushPendingSave` có mặt ở cả 3 điểm (định nghĩa + 2 điểm gọi). Vẫn **chưa biên dịch được** ở phía Muse (không có Xcode) — nhờ bạn rà diff, commit, push Actions build IPA v3.4 như đã phân công. Khi cài test, nhờ để ý 2 điểm: (1) build với sàn 17.0 cài lên máy 18.7 phải trơn tru, không còn DeviceOSVersionTooLow; (2) mở 1 trang có chuỗi redirect (vd link Facebook) rồi xem Lịch sử — chỉ còn URL đích cuối.

**Để sang v3.5 (thống nhất với bạn):** Timezone/Locale theo từng profile khớp nước của proxy; `preserveDrawingBuffer` chỉ ép cho canvas nhỏ; đóng băng media tab nền; cân nhắc bắt pushState cho lịch sử SPA.
