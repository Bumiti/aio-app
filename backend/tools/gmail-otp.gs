// Tạo dự án Apps Script riêng bằng Gmail gửi thư. Chạy setup một lần.
function setup() {
  const properties = PropertiesService.getScriptProperties();
  if (!properties.getProperty('AIO_KEY')) {
    properties.setProperty('AIO_KEY', Utilities.getUuid() + Utilities.getUuid());
  }
  MailApp.getRemainingDailyQuota(); // Yêu cầu quyền gửi thư, không gửi thử.
}

function doPost(e) {
  const reply = ok => ContentService.createTextOutput(JSON.stringify({ok}))
    .setMimeType(ContentService.MimeType.JSON);
  try {
    const key = PropertiesService.getScriptProperties().getProperty('AIO_KEY');
    if (!key || key.length < 32 || e.postData.contents.length > 2048) return reply(false);
    const {payload, signature} = JSON.parse(e.postData.contents);
    if (typeof payload !== 'string' || typeof signature !== 'string') return reply(false);
    const expected = Utilities.base64Encode(
      Utilities.computeHmacSha256Signature(payload, key, Utilities.Charset.UTF_8)
    );
    if (expected.length !== signature.length) return reply(false);
    let mismatch = 0;
    for (let i = 0; i < expected.length; i++) {
      mismatch |= expected.charCodeAt(i) ^ signature.charCodeAt(i);
    }
    if (mismatch !== 0) return reply(false);

    const {email, purpose, code, issued} = JSON.parse(payload);
    if (!Number.isInteger(issued) || Math.abs(Date.now() / 1000 - issued) > 120 ||
        typeof email !== 'string' || email.length > 120 ||
        !/^[^\s@,;<>]+@[^\s@,;<>]+\.[^\s@,;<>]+$/.test(email) ||
        typeof code !== 'string' || !/^\d{8}$/.test(code) ||
        !['register', 'reset', 'bind'].includes(purpose)) return reply(false);

    const lock = LockService.getScriptLock();
    if (!lock.tryLock(3000)) return reply(false);
    try {
      const cache = CacheService.getScriptCache();
      if (cache.get(signature)) return reply(true);
      if (MailApp.getRemainingDailyQuota() < 1) return reply(false);
      const action = {register: 'đăng ký', reset: 'đặt lại mật khẩu', bind: 'liên kết email'}[purpose];
      MailApp.sendEmail({
        to: email,
        name: 'All in one',
        subject: 'All in one · Mã ' + action,
        body: 'Mã ' + action + ' của bạn là ' + code +
          '. Mã có hiệu lực 10 phút. Hãy giữ kín mã và bỏ qua nếu bạn không yêu cầu.'
      });
      cache.put(signature, 'sent', 300);
      return reply(true);
    } finally {
      lock.releaseLock();
    }
  } catch (_) {
    return reply(false);
  }
}
