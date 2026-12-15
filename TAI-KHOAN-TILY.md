# TiLy 1.2 · Đăng nhập và quản trị

TiLy giữ application ID Android, bundle ID iOS, domain Render và hai sổ **Bumiti / Em bé**. Backend bổ sung bảng tài khoản và phiên đăng nhập trong PostgreSQL hiện tại. Không cần nhập lại Excel.

| Tài khoản | Quyền ban đầu |
| --- | --- |
| `Bumit` | Admin |
| `LyLy` | Thành viên |

## Khởi tạo trên Neon

Giữ `ConnectionStrings__Postgres` trong PowerShell ở thư mục gốc repo. Nhập hai mật khẩu ban đầu riêng tư (12–128 ký tự), từ file trong `.private` hoặc do bạn tự đặt.

```powershell
$env:TiLy__InitialBumitPassword = [System.Net.NetworkCredential]::new('', (Read-Host 'Mat khau ban dau cua Bumit' -AsSecureString)).Password
$env:TiLy__InitialLyLyPassword = [System.Net.NetworkCredential]::new('', (Read-Host 'Mat khau ban dau cua LyLy' -AsSecureString)).Password
try {
  dotnet run --no-launch-profile --project backend/Bumiti.Api -- --init-users
} finally {
  Remove-Item Env:TiLy__InitialBumitPassword, Env:TiLy__InitialLyLyPassword -ErrorAction SilentlyContinue
}
```

Lệnh chỉ thêm tài khoản còn thiếu, giữ mật khẩu và quyền đã chỉnh của tài khoản có sẵn. Có thể để Render tự khởi tạo khi deploy bằng cách nhập hai biến môi trường trên Render và xóa chúng sau khi đã đăng nhập được.

## Đưa bản web và API mới lên Render

1. Khởi tạo hai tài khoản trước. Cập nhật gói Flutter Web cho Dockerfile theo [hướng dẫn phát hành web](CAU-HINH-DB.md#5-dùng-tily-web-trên-iphone). Từ source release, build bằng `flutter build web --release --no-web-resources-cdn --dart-define=BUMITI_HOSTED_WEB=true`.
2. Push source và tham chiếu gói web vào nhánh mà Render đang theo dõi. Giữ môi trường DB hiện tại. Để người đang dùng Android 1.1 có thời gian cập nhật, giữ `TiLy__RequireUserAuth=false` trong lần triển khai đầu.
3. Xác nhận Bumit và LyLy đăng nhập được trên web và TiLy 1.2. Sau đó đặt `TiLy__RequireUserAuth=true` trong Render để tắt đăng nhập và truy cập chi tiêu bằng mã gia đình cũ. Bản Android 1.1 sẽ cần cập nhật để tiếp tục mở sổ online. Tác vụ xuất Sheets vẫn dùng `Bumiti__ExportKey` riêng.
4. Trên Android, vào **Cài đặt → Đăng nhập TiLy**, điền địa chỉ HTTPS của Render. Web cùng địa chỉ tự nhận máy chủ và chỉ cần tên đăng nhập với mật khẩu.

## Quản trị

Bumit vào **Cài đặt → Quản trị tài khoản** để xem danh sách, tạo tài khoản, đổi vai trò, khóa/mở khóa và đặt lại mật khẩu. LyLy dùng hai sổ và có thể tự đổi mật khẩu ở Cài đặt. Khóa tài khoản hoặc đổi mật khẩu sẽ thu hồi các phiên hiện có. Quản trị viên không thể tự khóa hoặc tự hạ vai trò tại trang quản trị.

Phiên web dùng cookie HttpOnly, Secure và có hạn 30 ngày. Bản Android/iOS lưu phiên trong vùng lưu trữ bảo mật của hệ điều hành. Đăng xuất thu hồi phiên hiện tại. Khi cấp mật khẩu ban đầu, gửi riêng từng người và đổi sau khi đăng nhập lần đầu.
