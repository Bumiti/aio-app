// Bind this script to a private Google spreadsheet. Enable the Sheets advanced service.
function syncBumiti() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(1000)) return;
  try {
    const props = PropertiesService.getScriptProperties();
    const url = props.getProperty('BUMITI_API_URL');
    const key = props.getProperty('BUMITI_EXPORT_KEY');
    const spreadsheetId = props.getProperty('BUMITI_SPREADSHEET_ID');
    if (!url || !url.startsWith('https://') || !key || !spreadsheetId) {
      throw new Error('Thiếu URL HTTPS, mã xuất hoặc mã file Google Sheets.');
    }
    const response = UrlFetchApp.fetch(url.replace(/\/$/, '') + '/api/expenses/export', {
      headers: { Authorization: 'Bearer ' + key },
      muteHttpExceptions: true,
      followRedirects: false,
    });
    if (response.getResponseCode() !== 200) {
      throw new Error('Xuất chi tiêu thất bại, HTTP ' + response.getResponseCode());
    }
    const rows = JSON.parse(response.getContentText());
    const ss = SpreadsheetApp.openById(spreadsheetId);
    const tabName = 'Bumiti - Đồng bộ';
    const tab = ss.getSheetByName(tabName) || ss.insertSheet(tabName);
    const table = [['Ngày', 'Sổ', 'Nội dung', 'Số tiền (đ)', 'Nhóm', 'Chi chung?', 'Ghi chú', 'Mã khoản']];
    const groups = {
      food: 'Ăn uống bên ngoài', coffee: 'Cà phê – đồ uống', transport: 'Đi lại – xăng xe',
      home: 'Nhà cửa – hóa đơn', leisure: 'Giải trí – hẹn hò', other: 'Khác',
      health: 'Sức khỏe – thể thao', groceries: 'Đi chợ – nấu ăn', gifts: 'Quà – hiếu hỉ', shopping: 'Mua sắm',
    };
    for (const row of rows) {
      table.push([row.date, row.book === 'baby' ? 'Em bé' : 'Bumiti', row.title,
        row.amountVnd, groups[row.category] || row.category, row.shared ? '✓' : '', row.note, row.id]);
    }
    const endRow = Math.max(tab.getLastRow(), table.length);
    const requests = [];
    if (endRow > tab.getMaxRows()) {
      requests.push({ appendDimension: { sheetId: tab.getSheetId(), dimension: 'ROWS',
        length: endRow - tab.getMaxRows() } });
    }
    requests.push({ updateCells: {
      range: { sheetId: tab.getSheetId(), startRowIndex: 0, endRowIndex: endRow, startColumnIndex: 0, endColumnIndex: 8 },
      rows: table.map(row => ({
        values: row.map(value => ({ userEnteredValue:
          typeof value === 'number' ? { numberValue: value } : { stringValue: value } })),
      })),
      fields: 'userEnteredValue',
    } });
    Sheets.Spreadsheets.batchUpdate({ requests }, spreadsheetId);
  } finally {
    lock.releaseLock();
  }
}
