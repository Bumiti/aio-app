# Gửi mã xác minh bằng Gmail cá nhân

Luồng này dùng cho đăng ký, liên kết email khôi phục và đặt lại mật khẩu. Thư tay giữa các thành viên vẫn nằm trong app. Tài khoản Google triển khai script là người gửi, nên người nhận nhìn thấy địa chỉ đó. Bạn không cần lưu mật khẩu Gmail trên máy chủ hay mua tên miền.

## 1. Tạo script bằng Gmail muốn gửi

1. Mở [Google Apps Script](https://script.google.com/home) bằng đúng Gmail và chọn **New project**. Tạo dự án riêng tư, độc lập với Google Sheets. Người có quyền sửa dự án có thể đọc khóa.
2. Mở [gmail-otp.gs](../backend/tools/gmail-otp.gs), bấm **Copy raw file**. Thay toàn bộ nội dung `Code.gs` bằng đoạn vừa sao chép và bấm **Save**.
3. Chọn hàm **setup** trên thanh công cụ, bấm **Run**, kiểm tra tài khoản và cấp quyền gửi email. Hàm này tạo khóa và kiểm tra hạn mức, chưa gửi thư. Không chạy `doPost` từ trình soạn thảo.
4. Vào **Project Settings** (bánh răng) → **Script Properties**. Sao chép giá trị của `AIO_KEY`. Nếu chưa hiện, tải lại trang. Chỉ dán khóa vào biến bí mật trên Render.
5. Chọn **Deploy → New deployment → Select type → Web app**. Chọn **Execute as → Me** và **Who has access → Anyone** để máy chủ gọi được mà không cần đăng nhập Google. Bấm **Deploy** rồi sao chép **Web app URL** dạng `https://script.google.com/macros/s/…/exec`.

Chỉ mở quyền gọi Web app. Giữ dự án riêng tư. Script kiểm tra chữ ký do backend tạo, thời gian yêu cầu, người nhận và loại mã. Script chỉ dùng mẫu OTP cố định. Nếu Google Workspace chặn tùy chọn **Anyone**, hãy dùng Gmail cá nhân cho phép tùy chọn này hoặc dùng Resend.

## 2. Cấu hình Render

Trong [Render Dashboard](https://dashboard.render.com/), chọn dịch vụ API All in one → **Environment → Edit → Add variable**. Nhập cùng lúc hai biến sau, giữ nguyên hai dấu gạch dưới.

| Key | Value |
| --- | --- |
| `Mail__GoogleUrl` | Web app URL vừa sao chép, đuôi `/exec` |
| `Mail__GoogleKey` | Giá trị bí mật của `AIO_KEY` |

Bấm **Save and deploy** rồi đợi **Live**. Khi có một trong hai biến Gmail, backend chỉ dùng Gmail và yêu cầu đủ cả hai. Có thể giữ cấu hình Resend cũ. Muốn quay lại Resend, xóa cả hai biến Gmail và triển khai lại. Không đặt khóa trong app, Git, URL hay ảnh chụp. Nếu lộ khóa, xóa thuộc tính `AIO_KEY`, chạy lại **setup** và cập nhật khóa mới trên Render.

## 3. Kiểm tra

- Mở **Cá nhân → Hồ sơ → Xác minh email khôi phục** hoặc **Đăng ký**. Dùng một email khác do bạn quản lý, bấm **Gửi mã xác minh** và kiểm tra cả thư rác. Mã 8 chữ số có hiệu lực 10 phút. Chờ 60 giây trước khi yêu cầu lại.
- Nếu app báo chưa cấu hình, kiểm tra tên biến, URL triển khai và khóa. Nếu app báo chưa kết nối dịch vụ email, kiểm tra quyền **Anyone**, tài khoản triển khai, khóa và hạn mức tại **Executions** trong Apps Script. Sau khi sửa mã script, vào **Deploy → Manage deployments → Edit → New version** để cập nhật bản đang phục vụ.
- Để kiểm tra code bằng hộp thư giả, chạy `node tool/check_gmail.mjs` từ thư mục repo với .NET 10 và Node.js. Bài thử không gửi thư thật.

[Render Free](https://render.com/docs/free) chặn các cổng SMTP phổ biến. Cách này dùng HTTPS và [MailApp](https://developers.google.com/apps-script/reference/mail/mail-app). Google áp dụng [hạn mức người nhận mỗi ngày](https://developers.google.com/apps-script/guides/services/quotas), hiện là 100 lượt với tài khoản cá nhân. Xem thêm [triển khai Web app](https://developers.google.com/apps-script/guides/web).
