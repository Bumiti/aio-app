# All in one

Khi chỉnh UI Flutter, đọc [quy ước và checklist QC](docs/design-system.md) trước khi tạo component. Dùng theme trong `lib/src/tily_theme.dart` và widget chung ở `lib/src/aio_ui.dart`. Giữ trải nghiệm tiếng Việt, thông tin tài khoản và quyền Guest nhất quán.

Dùng dữ liệu giả cho ảnh duyệt. Phân biệt rõ kết quả widget test, bản Dev chạy trên thiết bị và bản đã phát hành. Chỉ thay đổi phiên bản khi có yêu cầu phát hành.
