# Cấu hình sổ gia đình

PostgreSQL lưu sổ riêng theo tài khoản. All in one yêu cầu tài khoản riêng để mở sổ. Xem [hướng dẫn đăng nhập và quản trị](TAI-KHOAN.md).

## 1. Tạo PostgreSQL trên Neon

1. Tạo project PostgreSQL trên [Neon](https://console.neon.tech/). Chọn vùng gần nơi chạy API nếu có thể.
2. Trong Neon, bấm **Connect** và chọn database/role bạn sẽ dùng. Dùng kết nối **Direct** cho lần khởi tạo và nhập dữ liệu.
3. Lấy Host, Database, Username và Password từ Neon. Tạo chuỗi kết nối Npgsql theo mẫu dưới đây. Điền giá trị thật ngoài GitHub.

```text
Host=<host-neon>;Port=5432;Database=<database>;Username=<role>;Password=<password>;SSL Mode=VerifyFull;Channel Binding=Require

```

Khi PowerShell hỏi chuỗi kết nối, chỉ dán một dòng bắt đầu bằng `Host=`. Bỏ dấu ngoặc kép bao quanh cả dòng.

[Tài liệu kết nối Neon](https://neon.com/docs/connect/connect-from-any-app) · [Tham số Npgsql](https://www.npgsql.org/doc/connection-string-parameters.html)

## 2. Nhập dữ liệu lần đầu

Mở PowerShell ở thư mục repo và cài .NET 10 SDK. Seed nằm ở `.private/bumiti-initial-expenses.json`. Đây là dữ liệu riêng, thư mục đã được Git bỏ qua.

```powershell
$env:ConnectionStrings__Postgres = Read-Host 'Nhập chuỗi kết nối Npgsql'
$seedPath = (Resolve-Path -LiteralPath '.private\bumiti-initial-expenses.json' -ErrorAction Stop).ProviderPath
dotnet run --no-launch-profile --project backend/Bumiti.Api -- --import "$seedPath"
```

Lệnh tạo bảng nếu cần, kiểm tra toàn bộ dữ liệu trước khi ghi và nhập trong một transaction. Lần đầu với file hiện tại, kết quả dự kiến là **Imported 142 of 142**. Chạy lại cùng file sẽ nhập thêm **0**. Nếu muốn tạo database trống, dùng `dotnet run --project backend/Bumiti.Api -- --init-db`.

Nếu cần tạo lại seed từ workbook gốc, cài `openpyxl` bằng `python -m pip install openpyxl`. Chạy lệnh dưới đây với một đường dẫn đầu ra mới. Công cụ chỉ đọc hai tab `Chi - Bumiti` và `Chi - Em bé`, giữ ngày, nội dung, nhóm, chi chung và ghi chú, rồi đổi tiền từ nghìn đồng sang đồng. Nó sẽ báo lỗi nếu gặp dòng có dữ liệu thiếu hoặc danh mục chưa ánh xạ. Seed là bản nhập khởi đầu, không dùng file Excel đã sửa để cập nhật các khoản có sẵn trên app.

```powershell
python -X utf8 backend/tools/prepare_seed.py 'C:\duong-dan\so-chi-tieu.xlsx' .private/bumiti-initial-expenses.json
```

## 3. Chạy backend

Khởi tạo tài khoản theo [hướng dẫn All in one](TAI-KHOAN.md), sau đó chạy API local ở port 5158.

```powershell
$env:ASPNETCORE_URLS = 'http://127.0.0.1:5158'
dotnet run --no-launch-profile --project backend/Bumiti.Api
```

Để thử trên máy ảo Android bằng bản debug, dùng URL `http://10.0.2.2:5158`. Bản release chỉ nhận địa chỉ HTTPS.

Để đưa lên Render, tạo **Web Service** từ repo `Bumiti/aio-app`, nhánh `main`, chọn môi trường **Docker**, Dockerfile `backend/Dockerfile`, build context là thư mục gốc repo. Đặt Health Check Path là `/health`. Dockerfile tải gói giao diện từ GitHub Releases, kiểm tra SHA-256 và đóng gói chung với API. Thêm biến môi trường:

| Tên | Giá trị |
| --- | --- |
| `ConnectionStrings__Postgres` | Chuỗi Npgsql bên trên. Có thể dùng host pooled của cùng DB cho API. |
| `Mail__GoogleUrl` | Nếu dùng Gmail, nhập URL Web app kết thúc bằng `/exec`. Xem [các bước thiết lập](docs/gmail-otp.md). |
| `Mail__GoogleKey` | Nếu dùng Gmail, nhập giá trị `AIO_KEY` từ Script Properties. |
| `Mail__ApiKey` | Nếu dùng Resend, nhập khóa API và để trống cả hai biến Gmail. |
| `Mail__From` | Địa chỉ gửi đã xác minh của Resend. |
| `ASPNETCORE_HTTP_PORTS` | `10000` |
| `AllInOne__InitialAdminPassword` | Chỉ đặt để khởi tạo Admin khi chưa có. |

Trước khi mở app, kiểm tra `https://<service>.onrender.com/health` trả về `{"status":"ok"}`. Service miễn phí có thể mất thời gian đánh thức sau khi ngủ. [Docker trên Render](https://render.com/docs/docker)

## 4. Kết nối điện thoại

Mở All in one rồi nhập tài khoản và mật khẩu được cấp. Máy chủ mặc định lấy từ `TILY_API_URL` khi build hoặc dùng Render nếu không cấu hình. Trên điện thoại, chỉ Admin được chọn địa chỉ HTTPS khác tại **Giám sát → ⋮ → Quản trị tài khoản → Cài đặt máy chủ**. Thay đổi có hiệu lực từ lần đăng nhập sau trên thiết bị đó. Địa chỉ cũ từng nhập trước khi đăng nhập sẽ được bỏ qua. Để nhận khoản mới từ máy kia, kéo danh sách trong Chi tiêu xuống hoặc chạm nút tải lại ở Home.

Dữ liệu chi tiêu lưu trên máy chủ. Khoản chi cũ từng lưu riêng trong SQLite vẫn nằm trên điện thoại. All in one mở sổ máy chủ sau khi đăng nhập.

## 5. Dùng All in one web trên iPhone

Sau khi Render triển khai bản mới, mở địa chỉ gốc `https://<service>.onrender.com` trên Safari rồi nhập tên đăng nhập và mật khẩu All in one. Bản web lưu phiên trên trình duyệt nên không cần nhập địa chỉ API hoặc đăng nhập lại mỗi lần mở.

Muốn có biểu tượng All in one trên iPhone, mở trang trong Safari rồi chọn **Chia sẻ → Thêm vào màn hình chính**. Nếu có nút **Mở dưới dạng ứng dụng web**, bật nút đó. Sau khi mở từ biểu tượng lần đầu, Safari có thể yêu cầu đăng nhập lại. [Hướng dẫn của Apple](https://support.apple.com/guide/iphone/iphea86e5236/ios)

Web và Android dùng cùng DB. Khi cần xem khoản mới từ máy kia, tải lại danh sách bằng nút trên thanh trên. Để thoát trên thiết bị dùng chung, vào **Cài đặt → Đăng xuất**.

Khi cần phát hành giao diện web, chạy script lấy phiên bản từ pubspec.yaml, rồi đóng gói thư mục đầu ra:

```powershell
./tool/build-web.ps1
tar -czf Bumiti-Web.tar.gz -C build/web .
(Get-FileHash Bumiti-Web.tar.gz -Algorithm SHA256).Hash.ToLowerInvariant()
```

Đính kèm gói vào một GitHub Release dành cho web, trỏ tag vào commit đã build và đánh dấu **Pre-release** để giữ bản Android là Latest. Cập nhật URL và SHA-256 trong `backend/Dockerfile`, rồi push để Render triển khai. Nếu repo đang đặt Build Filters, bảo đảm `backend/Dockerfile` có trong các đường dẫn kích hoạt build.

## 6. Xuất Google Sheets

Từ phiên bản 2.0.1, đường dẫn xuất bằng khóa chung trả HTTP 410 để tránh đọc chéo các sổ cá nhân. Dừng trigger Apps Script cũ. Xem [hướng dẫn chuyển sổ và xác minh email](TAI-KHOAN.md).
