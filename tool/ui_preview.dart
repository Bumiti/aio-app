import 'dart:convert';
import 'dart:io';

/// Build an offline review page from synthetic Flutter test fixtures only.
void main() {
  const screens = {
    'home': 'Trang chủ',
    'shortcuts': 'Sắp xếp tiện ích',
    'link-menu': 'Thêm liên kết',
    'login': 'Đăng nhập',
    'expenses': 'Chi tiêu',
    'filter': 'Tìm và lọc',
    'filtered': 'Kết quả lọc',
    'add': 'Thêm khoản chi',
    'amount': 'Nhập số tiền',
    'calendar': 'Lịch',
    'categories': 'Danh mục',
    'music': 'Nhạc và video',
    'media-error': 'Khi nguồn từ chối tải',
    'files': 'Tệp và ảnh',
    'vault': 'Kho mật khẩu',
    'search': 'Tìm kiếm',
    'personal': 'Cá nhân',
    'profile': 'Hồ sơ',
    'settings': 'Cài đặt',
    'admin': 'Quản trị',
    'monitor': 'Thống kê người dùng',
    'feature-stats': 'Thống kê tính năng',
    'history': 'Lịch sử sử dụng',
    'sharing': 'Dữ liệu dùng thử',
    'usage-policy': 'Chính sách dữ liệu dùng thử',
    'activity': 'Người dùng hoạt động',
    'api': 'Log API',
    'register': 'Đăng ký',
    'connections': 'Liên kết',
    'friend-qr': 'Mã kết bạn',
    'lunar': 'Lịch âm',
    'notices': 'Thông báo',
    'couple': 'Đôi mình',
    'water': 'Uống nước',
    'pair-water': 'Uống nước cùng nhau',
    'water-settings': 'Hẹn giờ uống nước',
    'notes': 'Ghi chú chung',
    'tasks': 'Việc cần làm',
    'letters': 'Thư tay',
    'trips': 'Chuyến đi',
    'split': 'Chia tiền',
    'forecast': 'Dự báo chi tiết',
    'weather': 'Thời tiết',
    'clock': 'Đồng hồ',
    'signout': 'Xác nhận đăng xuất',
    'week': 'Lịch tuần',
  };
  const modes = {
    'light': 'Sáng · 390 × 844',
    'dark': 'Tối · 390 × 844',
    'compact': '320 × 640 · Chữ 150%',
  };
  final images = {
    for (final name in screens.keys)
      name: [
        for (final mode in modes.keys)
          base64Encode(
            File('build/ui-preview/$name-$mode.png').readAsBytesSync(),
          ),
      ],
  };
  final output = File('build/ui-preview/index.html');
  output.writeAsStringSync('''<!doctype html>
<html lang="vi"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>All in one · Duyệt giao diện</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#eef3f1;color:#112f28;font:15px/1.5 system-ui,sans-serif}
main{max-width:1280px;margin:auto;padding:20px}h1{font-size:21px;margin:0}p{margin:4px 0;color:#4a625c}
header,nav,section{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
header{justify-content:space-between;margin-bottom:14px}
nav{color:#39534c}
select,button{min-height:44px;border-radius:12px;font:inherit;border:1px solid #cedbd6;background:white;color:inherit;padding:8px 12px}
select{font-weight:650;max-width:100%}button{cursor:pointer}button:hover{background:#d4f4e9}
section{align-items:flex-start;justify-content:center;gap:16px}figure{margin:0;flex:1;min-width:min(100%,276px);text-align:center}
figcaption{font-weight:600;margin:0 0 8px}img{max-width:100%;height:auto;border-radius:20px;box-shadow:0 4px 20px #123b3212}
@media(min-width:940px){img{max-height:calc(100vh - 172px);width:auto}}
</style>
<main><header><div><h1>All in one · Duyệt giao diện</h1><p>Ảnh Flutter với dữ liệu mẫu. Dùng phím ← → để đổi màn hình.</p></div>
<nav><button id="prev" aria-label="Màn trước">←</button>
<select id="screen" aria-label="Màn hình">
${screens.entries.map((e) => '<option value="${e.key}">${e.value}</option>').join('\n')}
</select><button id="next" aria-label="Màn sau">→</button><span id="count"></span></nav></header>
<section>${modes.values.map((m) => '<figure><figcaption>$m</figcaption><img alt="$m"></figure>').join('\n')}</section>
<p id="hint"></p></main>
<script>
const data=${jsonEncode(images)};
const menu=document.getElementById('screen');
function render(){
 const title=menu.selectedOptions[0].text;
 document.querySelectorAll('img').forEach((img,i)=>img.src='data:image/png;base64,'+data[menu.value][i]);
 document.getElementById('count').textContent=(menu.selectedIndex+1)+' / '+menu.length;
 document.getElementById('hint').textContent='Góp ý cho '+title+' · Ghi rõ chế độ, vị trí và điều bạn muốn thay đổi.';
 location.hash=menu.value;
}
function step(n){menu.selectedIndex=(menu.selectedIndex+n+menu.length)%menu.length;render()}
document.getElementById('prev').onclick=()=>step(-1);
document.getElementById('next').onclick=()=>step(1);
document.onkeydown=e=>{if(e.target===menu)return;if(e.key==='ArrowLeft')step(-1);if(e.key==='ArrowRight')step(1)};
menu.onchange=render;
function restore(){const name=location.hash.slice(1);if(Object.hasOwn(data,name))menu.value=name;render()}
window.onhashchange=restore;restore();
</script></html>''');
  stdout.writeln(output.absolute.path);
}
