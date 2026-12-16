# Tài khoản All in one

All in one yêu cầu đăng nhập ngay khi mở app. Phiên trên Android và iOS được lưu trên thiết bị. Web dùng cookie HttpOnly. App mặc định kết nối máy chủ Render hiện tại, với mục **Cài đặt máy chủ** trên màn hình đăng nhập điện thoại.

| Tài khoản | Vai trò ban đầu |
| --- | --- |
| `Bumiti` | Quản trị viên |
| `LyLy` | Thành viên |
| `Admin` | Quản trị viên |

Backend đổi tên đăng nhập cũ từ `Bumit` sang `Bumiti` nếu tên mới còn trống. ID, mật khẩu, quyền và phiên của tài khoản được giữ lại. Tên `Bumit` vẫn đăng nhập được với tư cách tên thay thế.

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

Trên Render có thể đặt các biến này trước khi triển khai, rồi xóa các biến mật khẩu ban đầu khi đã đăng nhập được. API chi tiêu yêu cầu phiên tài khoản. Tác vụ xuất Sheets dùng mã Bumiti__ExportKey và chỉ đọc sổ gia đình.

## Quyền và dữ liệu

| Quyền | Sổ và danh mục | Quản trị tài khoản |
| --- | --- | --- |
| Quản trị viên | Sổ gia đình | Có |
| Thành viên gia đình | Sổ gia đình | |
| Khách (Guest) | Sổ cá nhân của chính tài khoản | |

Mở **Cài đặt → Quản trị tài khoản → Thêm tài khoản** để cấp tài khoản Guest. Khi đổi quyền hoặc khóa tài khoản, các phiên đang đăng nhập của tài khoản đó bị thu hồi. Các khoản chi cá nhân vẫn thuộc tài khoản đã tạo chúng.

## Tài khoản và tiện ích

- **Cài đặt → Hồ sơ** để cập nhật tên hiển thị, email và giới thiệu. Quản trị viên có thể tạo, khóa, cấp vai trò và đặt lại mật khẩu đăng nhập từ **Quản trị tài khoản**.
- **Cài đặt → Danh mục chi tiêu** để thêm nhãn, đổi tên, chỉnh màu hoặc ẩn khỏi màn hình thêm khoản chi. Các khoản cũ vẫn giữ danh mục đã gán.
- **Cài đặt → Kho mật khẩu** trên Android và iOS. Kho lưu riêng theo tài khoản trên thiết bị và yêu cầu xác thực mật khẩu All in one để mở. Sổ chi tiêu trên web dùng dữ liệu trên máy chủ.
- **Cài đặt → Thư viện nhạc** để lưu và mở link YouTube. Trên Android/iOS, nhập tệp MP3 hoặc tải từ URL MP3 trực tiếp, sau đó phát hoặc chia sẻ tệp đã lưu.
