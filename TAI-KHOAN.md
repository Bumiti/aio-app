# Tài khoản All in one

All in one yêu cầu đăng nhập ngay khi mở app. Android và iOS lưu phiên trên thiết bị khi chọn lưu đăng nhập. Web dùng cookie HttpOnly. Điện thoại tự kết nối máy chủ mặc định. Chỉ Admin được đổi địa chỉ tại **Giám sát → ⋮ → Quản trị tài khoản → Cài đặt máy chủ**. Địa chỉ mới áp dụng cho lần đăng nhập sau trên thiết bị đó. Có thể chọn **Dùng mặc định** rồi **Áp dụng** để khôi phục.

| Tài khoản | Vai trò ban đầu |
| --- | --- |
| `Bumiti` | Thành viên |
| `LyLy` | Thành viên |
| `Admin` | Quản trị viên |

Backend đổi tên đăng nhập cũ từ `Bumit` sang `Bumiti` nếu tên mới còn trống. ID và mật khẩu của tài khoản được giữ lại. Tên `Bumit` vẫn đăng nhập được với tư cách tên thay thế.

## Khởi tạo tài khoản

Tại thư mục gốc repo, thiết lập `ConnectionStrings__Postgres` của môi trường cần cấu hình. Mật khẩu phải dài từ 12 đến 128 ký tự.

**Nâng cấp môi trường đã có Bumiti và LyLy** · Chỉ cấp mật khẩu cho tài khoản Admin mới.

```powershell
$env:AllInOne__InitialAdminPassword = [System.Net.NetworkCredential]::new('', (Read-Host 'Mat khau ban dau cua Admin' -AsSecureString)).Password
try {
  dotnet run --no-launch-profile --project backend/Bumiti.Api -- --init-users
} finally {
  Remove-Item Env:AllInOne__InitialAdminPassword -ErrorAction SilentlyContinue
}
```

**Môi trường mới** · Đặt thêm `AllInOne__InitialBumitPassword` và `AllInOne__InitialLyLyPassword` trước khi chạy lệnh. Tên biến `InitialBumitPassword` được giữ để tương thích với cấu hình hiện có. Lệnh khởi tạo chỉ thêm tài khoản còn thiếu và giữ mật khẩu của tài khoản đã có.

Trên Render có thể đặt các biến này trước khi triển khai, rồi xóa các biến mật khẩu ban đầu khi đã đăng nhập được. API chi tiêu yêu cầu phiên tài khoản. Kiểm tra tài khoản Admin đang hoạt động trước khi chuyển phiên bản.

## Nâng cấp lên 2.0.1

1. Sao lưu DB, kiểm tra chủ tài khoản Bumiti, LyLy, Admin và tạm ngừng ghi trên bản cũ. Nếu thiếu Admin, cấu hình biến khởi tạo ở trên. Nếu chỉ có quản trị viên khác mà chưa có Admin hoạt động, API dừng khởi động để tránh mất quyền quản trị.
2. Lúc khởi động, API chỉ giữ quyền quản trị tổng cho Admin. Các quản trị viên khác thành thành viên và bị thu hồi phiên. API sao chép sổ cũ theo chủ sở hữu sang các bảng có khóa tài khoản, gồm cả bản ghi đã xóa. Chạy lại sẽ bỏ qua ID có sẵn. Dữ liệu nguồn được giữ nguyên. Bản ghi chuyển sang để riêng tư, cần đánh dấu lại nếu muốn chia sẻ.
3. Kiểm tra số bản ghi từng chủ. Không chạy song song API cũ sau khi mở đăng ký. Bản cũ sử dụng sổ chung và không đọc các khoản mới. Muốn hoàn tác cần dừng ghi, đối chiếu dữ liệu phát sinh và khôi phục từ bản sao lưu nếu cần.
4. Khóa xuất Google Sheets chung đã ngừng hoạt động. Dừng lịch xuất cũ và kiểm tra quyền xem các trang tính đã xuất trước đó.

| Tài khoản | Sổ sau nâng cấp | Liên kết | Quản trị |
| --- | --- | --- | --- |
| Bumiti | Bumiti | Có | Không |
| LyLy | Em bé | Có | Không |
| Admin | Ẩn trong giao diện giám sát | Ẩn | Có |
| Thành viên đăng ký mới | Riêng | Có | Không |
| Guest | Riêng | Không | Không |

## Email và quản trị

Chọn [Gmail qua Google Apps Script](docs/gmail-otp.md) hoặc Resend. Với Resend, cấu hình `Mail__ApiKey` và `Mail__From` trên máy chủ. Dùng địa chỉ gửi thuộc tên miền đã xác minh với [Resend](https://resend.com/docs/api-reference/emails/send-email). Khi thiếu cấu hình, API trả 503 cho yêu cầu gửi mã. Tài khoản cũ vẫn đăng nhập được. Trong Development có thể đặt `Mail__PickupDirectory` trỏ tới thư mục riêng bên ngoài repo và webroot để thử mã cục bộ. Xóa thư thử sau khi dùng.

Mỗi mã có 8 chữ số, dùng một lần trong 10 phút, tối đa 5 lần nhập. Gửi lại sau 60 giây. Email cũ chỉ có trong hồ sơ chưa đủ điều kiện khôi phục. Vào **Hồ sơ** để xác minh bằng mã và mật khẩu hiện tại. Đặt lại mật khẩu sẽ kết thúc các phiên đang đăng nhập.

**Quản trị → Hoạt động và log API** ghi nhận người dùng có yêu cầu xác thực trong 5 phút vừa qua và 500 yêu cầu gần nhất theo từng tiến trình. Dữ liệu mất khi khởi động lại. Bấm tải lại để cập nhật. Log hiển thị mẫu đường dẫn, thời gian, phương thức, mã phản hồi, thời lượng và tài khoản nếu xác định được. Không lưu nội dung yêu cầu, tham số truy vấn hoặc thông tin đăng nhập vào màn hình này.

Kho mật khẩu lưu tên miền, tên tài khoản và mật khẩu trên thiết bị theo tài khoản. Mở khóa bằng mật khẩu All in one. Không đưa nội dung kho vào các liên kết.

## Dữ liệu dùng thử

### Bản 2.1.1

**Mục đích là cải thiện phần mềm.** Nhóm phát triển dùng số lượt mở để ưu tiên nâng cấp các tiện ích phổ biến. Chia sẻ chi tiết giúp xác định các dòng máy cần kiểm thử. Màn đăng nhập có trang chính sách chỉ để đọc. Đăng nhập và đọc chính sách đều không bật thống kê.

Mặc định tắt với thành viên chưa chọn. Vào **Cá nhân → Dữ liệu dùng thử**, chọn **Chỉ đếm lượt mở** hoặc **Chia sẻ chi tiết**, rồi nhấn nút đồng ý tương ứng. Không cần nhập tỉnh/thành. Có thể quay lại để hủy, tắt thống kê hoặc xóa lịch sử đã gửi. Giữ nguyên lựa chọn đã lưu trên bản 2.1.0.

Trong bản mới, máy chủ không đọc địa chỉ IP để lập báo cáo. Android gửi mã quốc gia của mạng di động nếu có khi người dùng đồng ý chia sẻ chi tiết. Lần khởi động đầu tiên sau khi nâng cấp backend sẽ bỏ hai cột `ip` và `source` khỏi `aio_usage`. Triển khai backend mới trước ứng dụng. Việc này chỉ áp dụng cho bảng thống kê, không thay đổi nhật ký của nhà cung cấp hạ tầng hay các bản sao lưu.

Chế độ chỉ đếm gửi mã tiện ích qua phiên đã xác thực. Máy chủ kiểm tra tư cách thành viên rồi cộng vào bảng `aio_feature_counts` chỉ gồm giờ UTC, mã tính năng và tổng lượt. Yêu cầu đếm được bỏ qua trong màn Log API. Nhật ký vận hành khác vẫn hoạt động. Tổng theo giờ giữ tối đa 30 ngày hiển thị và được dọn khi khởi động hoặc mỗi giờ. Không thể tách riêng một cá nhân khỏi tổng đã cộng. Chức năng xóa lịch sử áp dụng cho các lượt chi tiết.

Trong Giám sát, tab Tính năng cộng hai nguồn và ghi riêng số lượt chỉ đếm. Tab Người dùng và lịch sử chỉ bao gồm lượt chia sẻ chi tiết. Các kỳ thống kê tổng hợp tính theo giờ, có thể thiếu một phần giờ ở đầu kỳ. Cần triển khai backend mới trước khi dùng bộ đếm.

### Thông tin về bản cũ 2.1.0

Trong bản cũ 2.1.0, thành viên có thể đồng ý hoặc từ chối khi app hỏi. Cả hai lựa chọn đều cho phép dùng các tiện ích. Cài đặt lưu riêng cho tài khoản trên từng thiết bị và máy chủ. Trong **Cá nhân → Dữ liệu dùng thử**, chọn **Tắt chia sẻ** để ngừng gửi từ máy này. **Tắt và xóa lịch sử dùng thử** còn xóa các lượt mở của tài khoản trên máy chủ. Nếu đã bật trên các thiết bị khác, hãy tắt ở từng máy. Guest và Admin không gửi lượt mở.

Khi bật, Admin xem được tên tài khoản, thời điểm, tên tiện ích được mở, thiết bị, IP và mã quốc gia nếu có. Android gửi hãng, model và phiên bản hệ điều hành. Web chỉ nêu nền tảng. Tỉnh/thành có thể để trống, nhập tay hoặc nhờ Android điền một lần bằng vị trí gần đúng. Android có thể dùng dịch vụ tra cứu địa chỉ của hệ thống. App chỉ gửi nội dung ô tỉnh/thành cho máy chủ All in one khi người dùng đồng ý. Không nhập địa chỉ nhà. IP và quốc gia phụ thuộc mạng hoặc proxy và có thể sai.

Dashboard đếm các lượt mở từ Home, Tìm kiếm và các lối tắt đã tích hợp, gồm mở Home khi khởi tạo phiên đã đồng ý. Số người là số tài khoản khác nhau. Số 0 có thể do chưa chia sẻ hoặc mất mạng. Không suy ra thời gian sử dụng hay số giao dịch từ lượt mở. Chọn **24 giờ**, **7 ngày** hoặc **30 ngày** gần nhất. Chỉ Admin có thể xem lịch sử. Mặc định IP được thu gọn.

Backend tự khởi tạo bảng PostgreSQL `aio_usage`. Truy vấn chỉ trả về tối đa 30 ngày. Máy chủ dọn bản ghi cũ khi khởi động và mỗi giờ khi đang chạy. Không lưu tọa độ, nội dung biểu mẫu, mật khẩu hay mã nhận dạng phần cứng trong bảng này. Nhật ký vận hành API ở trên độc lập với tùy chọn chia sẻ.
