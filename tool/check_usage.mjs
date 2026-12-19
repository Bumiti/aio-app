// Only for a disposable loopback database and synthetic accounts.
import assert from 'node:assert/strict';
const base = 'http://127.0.0.1:55641/api/account/';
const password = process.env.AllInOne__InitialBumitPassword;
assert(password);
async function call(path, session, body, expected=200, method=body?'POST':'GET') {
  const response=await fetch(base+path,{method, headers:{
    'Content-Type':'application/json',
    'X-Aio-User':session?.user.id ?? '',
    Authorization:'Bearer '+(session?.token ?? ''),
    'X-Forwarded-For':'192.0.2.12',
    'CF-Connecting-IP':'192.0.2.13',
    'CF-IPCountry':'US',
  },body:JSON.stringify(body)});
  assert.equal(response.status,expected,method+' '+path+' returned '+response.status);
  if (expected===200) return response.json();
}
const login=username=>call('login',null,{username,password});
const a=await login('Bumiti'), b=await login('LyLy'), admin=await login('Admin');
const stats='admin/usage?days=7', history='admin/usage/history?days=7&user='+a.user.id;
const visit={consent:true,feature:'notes',device:'Demo Android',region:'Hà Nội',country:'VN'};
const clear=s=>call('usage',s,undefined,204,'DELETE');
await clear(a);await clear(b);
const countPath='usage/count';
const onlyFeature={feature:'clock'};
const baseline=(await call(stats,admin)).counts.clock??0;
await call(countPath,null,onlyFeature,401);
await call(countPath,admin,onlyFeature,403);
await call(countPath,{...a,user:b.user},onlyFeature,403);
await call(countPath,a,{feature:'unexpected'},400);
await Promise.all([a,a,b].map(s=>call(countPath,s,onlyFeature,204)));
const aggregate=await call(stats,admin);
assert.equal(aggregate.counts.clock,baseline+3);
assert.equal(aggregate.features.length,0);
assert.equal(aggregate.users.find(u=>u.id===a.user.id).visits,0);
assert.deepEqual((await call(history,admin)).events,[]);
assert.deepEqual((await call('admin/usage/history?days=7&feature=clock',admin)).events,[]);
assert(!(await call('admin/activity',admin)).logs.some(e=>e.route.includes(countPath)));
console.log('PASS aggregate opens, no per-user history, no count endpoint in activity logs');
for(const path of [stats,history]) {
  for(const s of [null,a,b]) await call(path,s,undefined,403);
}
await call('admin/usage?days=31',admin,undefined,400);
await call('usage',null,visit,401);
await call('usage',admin,visit,403);
await call('usage',{...a,user:b.user},visit,403);
await call('usage',a,{...visit,consent:false},400);
await call('usage',a,{...visit,feature:'user content'},400);
assert.equal((await call(stats,admin)).features.length,0);
for(let i=0;i<51;i++)await call('usage',a,visit,204);
await call('usage',b,visit,204);
await call('usage',b,{...visit,feature:'water'},204);
const report=await call(stats,admin);
assert.equal(report.users.find(u=>u.id===b.user.id).unique,2);
assert.equal(report.features[0].visits,52);
assert.equal(report.features[0].unique,2);
assert(!report.users.some(u=>u.id===admin.user.id));
const first=await call(history,admin);
assert.equal(first.events.length,50);
assert.equal(first.more,true);
assert(first.events.every(e=>!('ip' in e) && !('source' in e)));
assert.equal(first.events[0].country,'VN');
assert(!JSON.stringify(first).includes('192.0.2.'));
assert.equal(first.events[0].region,visit.region);
const next=await call(history+'&before='+first.events.at(-1).id,admin);
assert.equal(next.events.length,1);
assert.equal(next.more,false);
assert(!first.events.some(e=>e.id===next.events[0].id));
await clear(a);
assert.equal((await call(history,admin)).events.length,0);
const water=await call('admin/usage/history?feature=water&days=30',admin);
assert.equal(water.events[0].username,'LyLy');
assert.equal((await call(stats,admin)).features.length,2);
await clear(b);
console.log('PASS consent, roles, account separation, user and feature counts, history, pagination, purge');
