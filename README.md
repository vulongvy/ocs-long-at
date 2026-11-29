# OCS LONG AT - Trình Quản Lý Đa Tài Khoản Độc Lập iOS (Multi-Profile)

Ứng dụng iOS chuyên dụng mang thương hiệu **OCS LONG AT** giúp quản lý hàng loạt tài khoản **Muse.ai**, **Facebook**, **YouTube** theo mô hình Profile độc lập 100%.

---

## 🌟 Tính Năng Thông Minh Mới (v2.0)

1. **Thương hiệu OCS LONG AT**:
   * Tích hợp logo OCS chính thức.
   * Giao diện hiện đại kết hợp **Smart Cards** (Thẻ đa năng thông minh) + **MultiBox Grid** (Lưới 4 cột) + **Go Mobile List** (Thư mục nhóm).
2. **Nút Mở Nhanh 1-Chạm Trên Thẻ (1-Click Launch)**:
   * Ngay trên mỗi thẻ Muse 1, Muse 2... có sẵn 3 nút tắt:
     * `[Muse.ai]` (Tím) -> Mở trực tiếp Muse.ai.
     * `[Facebook]` (Xanh) -> Mở trực tiếp Facebook.
     * `[YouTube]` (Đỏ) -> Mở trực tiếp YouTube.
     * `[🕒 Lịch sử]` -> Mở xem danh sách các link đã duyệt của riêng profile đó.
3. **Lịch Sử Duyệt Web Độc Lập Từng Profile (Independent History)**:
   * Mỗi profile (Muse 1, Muse 2...) sở hữu **nhật ký lịch sử riêng biệt 100%**.
   * `Muse 1` vào trang nào thì chỉ lưu vào `Muse 1`, không bao giờ hiển thị sang `Muse 2`.
   * Có nút xóa lịch sử riêng cho từng profile hoặc xóa sạch toàn bộ.
4. **Dữ Liệu Thuần Cục Bộ (100% Offline Local Data)**:
   * Không lưu dữ liệu trên server bên thứ ba; toàn bộ dữ liệu, session, cookie lưu trữ trực tiếp trong Sandbox của ứng dụng trên iPhone (`WKWebsiteDataStore`).
5. **Trung Tâm Sao Lưu & Phục Hồi (Backup & Restore)**:
   * **Sao lưu (Backup)**: Xuất toàn bộ 24+ profiles, lịch sử riêng của từng profile, proxy, cookie ra file `.json` để lưu vào ứng dụng Files (Tệp) trên iPhone hoặc chuyển sang máy khác.
   * **Phục hồi (Restore)**: Nạp lại file `.json` sao lưu để khôi phục trạng thái ban đầu chỉ trong 1 giây.

---

## 🚀 Trải nghiệm ngay trên máy tính (Web Simulator)

Server đang chạy trực tiếp tại:
* **[http://localhost:3000](http://localhost:3000)**

---

## 📦 Hướng dẫn Build file `.ipa` từ Windows (Qua GitHub Actions)

1. Đẩy code lên GitHub:
   ```bash
   git init
   git add .
   git commit -m "OCS LONG AT iOS v2.0"
   git branch -M main
   git remote add origin https://github.com/<tai-khoan-cua-ban>/ocs-long-at.git
   git push -u origin main
   ```
2. Vào tab **Actions** trên GitHub, chờ máy ảo macOS biên dịch xong.
3. Tải file **`OCS_LONG_AT.ipa`** về từ mục **Artifacts**.
4. Dùng **Sideloadly** trên Windows để cài vào iPhone của bạn.
