// Run from the repo root. No Google accounts, environment secrets, or network calls to email providers.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHmac, randomUUID} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const output = execFileSync('dotnet', ['run', '--project', 'tool/CheckOtp', '--configuration', 'Release'], {encoding:'utf8'});
const requests = output.split(/\r?\n/).filter(line => line.startsWith('{"payload"')).map(line => JSON.parse(line));
assert.equal(requests.length, 3);
const sent = [], cache = new Map(), properties = new Map();
let quota = 10;
const context = {
  MailApp: {sendEmail: m => sent.push(m), getRemainingDailyQuota: () => quota},
  PropertiesService: {getScriptProperties: () => ({
    getProperty: k => properties.get(k), setProperty: (k,v) => properties.set(k,v)
  })},
  Utilities: {
    getUuid: randomUUID, Charset: {UTF_8:'utf8'}, base64Encode: bytes => bytes.toString('base64'),
    computeHmacSha256Signature: (body, key) => createHmac('sha256',key).update(body).digest()
  },
  ContentService: {MimeType:{JSON:'json'},createTextOutput: v => ({setMimeType: () => JSON.parse(v)})},
  LockService: {getScriptLock: () => ({tryLock: () => true, releaseLock() {}})},
  CacheService: {getScriptCache: () => ({get: k => cache.get(k), put: (k,v) => cache.set(k,v)})}
};
runInNewContext(readFileSync('backend/tools/gmail-otp.gs','utf8'), context);
context.setup();
const first = properties.get('AIO_KEY');
context.setup();
assert.ok(first.length >= 32 && first === properties.get('AIO_KEY') && sent.length === 0);
const deliver = body => context.doPost({postData:{contents:JSON.stringify(body)}}).ok;
assert.equal(deliver(requests[0]), false);
properties.set('AIO_KEY','x'.repeat(40));
for (const request of requests) {
  assert.equal(deliver({...request,payload:request.payload.replace('reader','other')}), false);
  assert.equal(deliver(request), true);
  assert.equal(deliver(request), true);
}
assert.equal(sent.length,3);
for (const mail of sent) {
  assert.equal(mail.to, 'reader+otp@example.org');
  assert.match(mail.body,/01234567/);
}
for (const change of [{issued:0}, {purpose:'custom'}, {code:'xyz'}, {email:'one@example.org,two@example.org'}, {email:'quota@example.org'}]) {
  if (change.email === 'quota@example.org') quota = 0;
  const payload = JSON.stringify({...JSON.parse(requests[0].payload),...change});
  const signature = createHmac('sha256',properties.get('AIO_KEY')).update(payload).digest('base64');
  assert.equal(deliver({payload,signature}),false);
}
assert.equal(sent.length,3);
console.log('OK Resend, Gmail redirects, signed .NET to Apps Script OTPs, replay, expiry and quota (mock mailboxes)');
