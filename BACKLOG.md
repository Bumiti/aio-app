# All in one · Backlog trước khi mở đăng ký công khai

Ghi nhận ngày 19/12/2026, sau bản 2.0.2. Các mục dưới đây dành cho đợt tiếp theo. Bản 2.0.3 tập trung vào Home, đồng hồ, thời tiết và tải media. Chỉ đánh dấu xong khi có bằng chứng kiểm thử.

## P0 · Trước khi mở rộng nhóm thử nghiệm

- [ ] Luân chuyển mật khẩu Neon, cập nhật Render và thu hồi thông tin cũ. Rà quyền tài khoản DB, khóa bên thứ ba, bí mật khởi tạo và quyền truy cập GitHub/Render. Không đưa giá trị bí mật vào Git hay báo cáo.
- [ ] Chuyển đăng ký sang mã mời do Admin cấp. Giới hạn số lượt, thời hạn, quyền thu hồi và xử lý hai lượt dùng đồng thời. Thử mã sai, hết hạn, đã dùng, bị thu hồi và đăng ký không có mã trên cả web lẫn mobile.
- [ ] Bổ sung CAPTCHA, hạn mức theo IP, tài khoản và địa chỉ email cho đăng ký, đăng nhập, yêu cầu và nhập OTP. Giữ hạn mức tổng và tránh làm nghẽn đăng nhập của người khác. Cảnh báo khi gần hết hạn mức gửi.
- [ ] Dùng hộp thư riêng của app. Thử đăng ký, liên kết và đặt lại mật khẩu qua email thật. Xử lý hết quota, lỗi dịch vụ, mã quá hạn và giới hạn gửi lại. Google Apps Script cá nhân có hạn mức theo lượt người nhận, kiểm tra lại trước mỗi đợt beta.
- [ ] Quản lý phiên và thiết bị. Hiển thị phiên hiện tại, thu hồi từng phiên, đăng xuất tất cả và xác nhận mật khẩu khi thao tác nhạy cảm. Kiểm tra phiên cũ sau đổi mật khẩu, khóa tài khoản và đăng xuất.
- [ ] Kiểm thử phân quyền bằng tài khoản giả khác nhau. Kiểm tra sổ, danh mục, tệp, xuất Excel, thư chưa đến, lịch đôi, người đã rời nhóm, Guest và Admin. Không tự bật chia sẻ khi tham gia, không hiện dữ liệu cũ sau chuyển tài khoản.
- [ ] Sao lưu tự động có mã hóa, quy định thời gian lưu, giới hạn người được đọc, cảnh báo lỗi. Khôi phục trên DB biệt lập và đối chiếu sổ, quyền chia sẻ, thư và bản ghi đã xóa. Đặt mục tiêu thời gian khôi phục và mức mất dữ liệu chấp nhận được.
- [ ] Thêm công tắc tính năng theo vai trò và từng tài khoản ở Admin. API thực thi cùng quyền với giao diện. Tạm ẩn tải YouTube cho người dùng công khai đến khi rõ quyền sử dụng nội dung và điều kiện dịch vụ.
- [ ] Đánh giá bảo mật độc lập cho kho mật khẩu. Kiểm tra lưu trữ trên thiết bị, khóa khi chuyển nền, sao chép và xóa clipboard, sao lưu hệ điều hành, đổi người dùng và rủi ro mất dữ liệu khi gỡ app. Hạn chế dùng mật khẩu thật trong beta.

## P1 · Vận hành beta có kiểm soát

- [ ] Theo dõi lỗi API, độ trễ, đăng nhập thất bại và hạn mức tài nguyên. Log hiện chỉ giữ 500 yêu cầu trong bộ nhớ. Bổ sung lưu log có thời hạn và cảnh báo, không ghi OTP, nội dung thư, mật khẩu, token hoặc link tải tạm.
- [ ] Tách xử lý media khỏi API chi tiêu. Đặt hạn mức số lần, thời lượng, kích thước và số tác vụ đồng thời theo người dùng. Dọn tệp tạm khi hủy, hết giờ hoặc khởi động lại. Kiểm tra trường hợp nhà cung cấp từ chối.
- [ ] Kiểm thử tải trên staging, đo tốc độ sau khi Render Free ngủ, thời gian phản hồi p95 và tỷ lệ lỗi khi tải video cùng lúc với ghi chi tiêu. Theo dõi chi phí Render, Neon, email, dự báo và lưu lượng. Xác định khi nào chuyển sang gói phù hợp.
- [ ] Mời từng đợt nhỏ, ví dụ 10–30 người, dựa trên kết quả đo tải. Ghi phản hồi theo thiết bị, phiên bản và bước tái hiện. Tách môi trường Dev, beta và chính thức, giữ dữ liệu cá nhân khỏi ảnh QC.
- [ ] Thêm chặn liên hệ, báo cáo, chống spam thư và lời mời, công cụ xử lý cho Admin. Nêu rõ thư hiện chưa mã hóa đầu cuối. Đánh giá mã hóa đầu cuối, quyền truy cập và thời hạn lưu thư sau khi rời nhóm.

## P2 · Trước khi phát hành rộng rãi

- [ ] Công bố chính sách quyền riêng tư, điều khoản sử dụng, thông tin hỗ trợ và cách xin quyền camera, vị trí, thông báo, tệp. Mô tả dữ liệu thu thập, mục đích, bên nhận, thời hạn lưu, quyền người dùng và dữ liệu cục bộ. Đối chiếu yêu cầu pháp lý và chính sách từng cửa hàng.
- [ ] Xóa tài khoản và dữ liệu qua app và đường dẫn web. Xác nhận danh tính, thu hồi phiên, quy định dữ liệu có liên quan người khác như khoản nhóm, thư, sổ cũ và bản sao lưu. Thử khởi động lại để bảo đảm dữ liệu đã xóa không bị khôi phục ngoài ý muốn.
- [ ] Android dùng keystore phát hành riêng, sao lưu khóa và lập kế hoạch chuyển đổi vì APK hiện ký bằng Android Debug. Hướng dẫn bảo toàn dữ liệu cục bộ. Tách bản Google Play và bản GitHub, bỏ quyền cài APK và tự cập nhật ngoài Play trong bản Play. Chuẩn bị AAB và khai báo Data safety.
- [ ] iPhone tiếp tục kiểm tra Safari và web. Nếu lên App Store, chuẩn bị Apple Developer, ký ứng dụng, TestFlight, khai báo quyền riêng tư, xóa tài khoản và kiểm thử thiết bị thật.
- [ ] Chuẩn hóa phát hành và rollback. Kiểm tra mã phiên bản, chữ ký, SHA-256, tương thích API cũ, sao lưu trước migration, thử phục hồi, smoke test sau deploy và giữ bản ổn định để quay lui.

## Tài liệu cần đối chiếu

[Render Free](https://render.com/docs/free) · [Hạn mức Apps Script](https://developers.google.com/apps-script/guides/services/quotas) · [Android Signing](https://developer.android.com/studio/publish/app-signing) · [Google Play và xóa tài khoản](https://support.google.com/googleplay/android-developer/answer/13327111) · [Nội dung người dùng](https://support.google.com/googleplay/android-developer/answer/9876937) · [Sở hữu trí tuệ](https://support.google.com/googleplay/android-developer/answer/9888072)
