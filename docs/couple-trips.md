# All in one · Liên kết, lịch và tiện ích

## Dùng thử

- Từ Home, nhấn **+** cạnh chuông để mời theo tên đăng nhập. **Quét QR** mở máy quét hoặc **Mã của tôi**. QR chỉ chứa tên đăng nhập. Kiểm tra tên trước khi gửi. Tài khoản khách không có liên kết.
- Một người có thể có nhiều liên kết. Vào **Thông báo** để xem lời mời và thư chưa đọc khi mở trang. Hai bên vẫn có sổ riêng. Quyền xem chi tiêu riêng mặc định tắt và áp dụng theo từng liên kết.
- **Liên kết → Hẹn hò và thư** có ngày kỷ niệm, số ngày bên nhau, lịch hẹn tuần và tiến độ. Hai người đều đánh dấu hoàn thành được.
- **Liên kết → Chuyến đi và thư** cho phép tạo chuyến đi, ghi chú từng khoản, chọn người trả và những người dùng chung. Nhập 25 tương ứng 25.000 đồng. Tiền chia đều, số đồng lẻ phân lần lượt theo thứ tự danh sách. Người trả có thể trả hộ. Chỉ người tạo khoản mới được sửa hoặc xóa. Các khoản này độc lập với sổ cá nhân. Các thành viên được xem mọi khoản ghi trong chuyến đi của nhóm.
- **Xuất Excel** tạo tệp .xlsx gồm Khoản chi, Từng phần, Tổng hợp và Chuyển tiền. Kiểm tra người nhận trong bảng chia sẻ của máy. Tệp đã xuất vẫn tồn tại sau khi rời nhóm.
- **Thư tay** có các mốc 1 phút, 1 giờ, 1 ngày và 7 ngày. Chỉ người gửi và người nhận xem được qua API. Máy chủ giữ nội dung đến giờ giao cho người nhận. Thư không mã hóa đầu cuối. Mở lại hoặc kéo tải lại để kiểm tra thư mới. Khi rời nhóm, thư liên quan đến người rời bị xóa, các khoản chi đã ghi vẫn còn. Giải tán liên kết xóa dữ liệu của liên kết.
- **Lịch** có mũi tên dọc thu về tuần hoặc mở tháng. Mũi tên trái phải đổi khoảng xem. Chạm ngày để lọc riêng, chạm **Xem cả tuần** để trở lại. Chạm **Âm** để chọn ngày trong lịch âm Việt Nam.
- **Thời tiết** cho tìm thành phố hoặc lấy vị trí khi yêu cầu, làm tròn tọa độ đến hai chữ số thập phân. Chạm thẻ để xem 12 giờ và 5 ngày.
- **Đồng hồ** hiển thị giờ thiết bị và cho phép đặt báo thức từng lần ngay trong ứng dụng. Trên điện thoại cần cấp quyền thông báo và quyền hẹn chính xác nếu hệ điều hành yêu cầu. Thông báo dùng âm thanh hệ thống. Trên web cần giữ trang hoạt động.
- **Nhạc và video** chọn MP3 hoặc MP4 trước khi dán link YouTube. Chỉ dùng nguồn được phép tải. Giới hạn đầu ra 50 MB cho MP3 và 150 MB cho MP4. Android có thể lưu ra thư mục đã chọn. Web dùng mục tải về của trình duyệt.

## Cấu hình thử nghiệm

Dùng API .NET 10 cùng mã nguồn và PostgreSQL riêng. Khi API khởi động, Community.Initialize bổ sung cột ngày kỷ niệm và các bảng aio_plans, aio_trips, aio_bills, aio_letters. Sao lưu trước khi đưa thay đổi lên cơ sở dữ liệu thật. Dùng Android SDK 37 để build và Android API 24 trở lên để chạy.

| Biến môi trường trên API | Cách dùng |
| --- | --- |
| Weather__AccuWeatherKey | Khóa dịch vụ tùy chọn cho định vị, hiện tại, dự báo 12 giờ và 5 ngày. Khi không có khóa hoặc lỗi, ứng dụng gọi Open-Meteo. |
| Music__ConverterKey | Khóa tùy chọn cho cnv.cx. Khi bật, ID video được gửi cho dịch vụ. Chỉ nhận URL HTTPS của máy tải được cho phép và kiểm tra định dạng tệp. |
| Music__Downloader | Đường dẫn yt-dlp. Dockerfile đã cài công cụ, Node và FFmpeg. Dùng khi dịch vụ chuyển đổi bị lỗi hoặc không cấu hình. Giới hạn video 20 phút, không nhận phát trực tiếp. |
| Music__FfmpegDirectory | Thư mục chứa FFmpeg nếu chưa có trong PATH. |

Không đưa khóa vào Flutter, Git hay log. Nếu máy chủ tải bị từ chối, kiểm tra đường dự phòng trên chính môi trường chạy API. Kết quả có thể khác nhau giữa máy phát triển và máy chủ.

## Kiểm tra trước phát hành

- Chạy `flutter pub get`, `./tool/check-ui.ps1` và `dotnet build backend/Bumiti.Api -c Release`. Xem ảnh dữ liệu giả tại `build/ui-preview/index.html`.
- Chạy `node tool/check_spaces.mjs` với API cục bộ cổng 55597 trên **database thử nghiệm trống**, ba tài khoản khởi tạo cùng mật khẩu thử trong biến môi trường `AllInOne__InitialBumitPassword`. Script tạo và giải tán hai liên kết giả, đợi 61 giây để kiểm tra giao thư.
- Kiểm tra bằng hai thiết bị thực tế các quyền camera, GPS, báo thức khi khóa màn hình, phát video và chia sẻ Excel. Trên iPhone web dùng HTTPS.
- Bản web ghép vào Dockerfile được cố định theo tag và SHA-256. Khi phát hành cần cập nhật cả tệp web lẫn checksum rồi triển khai API tương ứng. Build tại máy không đổi trang đang chạy.
