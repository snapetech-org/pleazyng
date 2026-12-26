import { Buffer } from 'node:buffer';
import { randomBytes, randomUUID, createPrivateKey, createPublicKey, scryptSync, sign, timingSafeEqual } from 'node:crypto';
import { digest, InvalidProof, Stores } from './stores.mjs';

const id = () => randomBytes(32).toString('hex');
const code = () => 'plr1-'+id();
const year = 365*86400000;
const json = (value={},status=200) => Response.json(value,{status,headers:{
  'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'}});
const fail = status => json({},status);
const equal = (a,b) => timingSafeEqual(Buffer.from(a,'hex'),Buffer.from(b,'hex'));
const passwordOK = s => typeof s==='string' && Buffer.byteLength(s)>=14 && Buffer.byteLength(s)<=256;
const hash = (password,salt) => scryptSync(password,salt,32,{N:32768,r:8,p:3,maxmem:48*1024*1024}).toString('hex');
// Keep abandoned checkout growth finite without deleting orders that may still be paid.
const maxGiftReservations = 1000;
const auth = ['register','recover','login'];
const security = ['password','recovery-code','revoke-sessions'];
const supported = [...auth,...security,'delete','logout','claim','state','gift-order','gift-purchase','gift-status','gift-pair','redeem'];
const pattern = /^\/account\/v1\/([a-z-]+)$/;

export async function accountRoute(request,env) {
  const url = new URL(request.url);
  const match = pattern.exec(url.pathname);
  if (!match) return fail(404);
  const app = 'pleazyng';
  const store = url.searchParams.get('store');
  const op = match[1];
  const provider = new Stores(env,app);
  if (op === 'tip') {
    if (!provider.tips(store)) return fail(404);
  } else if (op === 'capabilities') {
    if (!provider.enabled(store) && !provider.tips(store)) return fail(404);
  } else if (!provider.enabled(store)) return fail(404);
  // The claim page may only deposit a gift. It never gets an account session.
  if (!request.headers.get('CF-Connecting-IP')) return fail(403);
  if (op==='redeem') {
    if (request.headers.get('Origin')!==url.origin || request.headers.has('Authorization')) return fail(403);
  } else if (request.headers.has('Origin')) return fail(403);
  if (op==='tip' && request.headers.has('Authorization')) return fail(403);
  if (request.method !== (['state','capabilities'].includes(op)?'GET':'POST')) return fail(405);
  if (op === 'capabilities') {
    const purchases = provider.enabled(store);
    return json({available:purchases,import:purchases,accountSecurity:purchases,durableOffline:purchases,
      giftPairing:purchases,nativePurchases:purchases,nativeGift:provider.gifts(store),
      nativeTips:provider.tips(store),recoverNativeGift:purchases});
  }
  if (!supported.includes(op) && op!=='tip') return fail(404);
  const ip = request.headers.get('CF-Connecting-IP');
  if (!(await env.ACCOUNT_LIMIT.limit({key:ip})).success) return fail(429);
  if (request.method==='POST') {
    if (request.headers.get('Content-Type')?.split(';')[0].trim()!=='application/json' ||
        !request.body || Number(request.headers.get('Content-Length'))>65536) return fail(400);
    const chunks = [];
    let size = 0;
    for await (const chunk of request.body) {
      size += chunk.byteLength;
      if (size > 65536) return fail(413);
      chunks.push(chunk);
    }
    request = new Request(request.url, {method:'POST', headers:request.headers, body:Buffer.concat(chunks)});
  }
  if (op==='tip') {
    const body = await request.json().catch(()=>null);
    if (!body || typeof body!=='object' || Array.isArray(body) ||
        Object.keys(body).length!==2 || typeof body.productId!=='string' || typeof body.proof!=='string' ||
        body.productId.length>100 || body.proof.length>4096) return fail(400);
    try {
      const result = await provider.checkTip(store,body.productId,body.proof);
      return json(result.pending ? {pending:true} : {verified:result.verified===true});
    } catch (error) {
      return fail(error instanceof InvalidProof ? 422 : 503);
    }
  }
  return env.ACCOUNTS.get(env.ACCOUNTS.idFromName(app)).fetch(request);
}

// One SQLite object per application. No await inside a credential or ownership mutation.
export class Accounts {
  constructor(ctx,env) {
    this.ctx = ctx;
    this.db = ctx.storage;
    this.env = env;
    if (env.BILLING_ALERT_TO && !env.sandboxOnly) {
      this.run('CREATE TABLE IF NOT EXISTS billing_alerts(event TEXT PRIMARY KEY,since INTEGER,count INTEGER,sent INTEGER)');
    }
    this.run('CREATE TABLE IF NOT EXISTS users(uid TEXT PRIMARY KEY, handle TEXT UNIQUE, salt TEXT, password TEXT, recovery TEXT, revision INTEGER DEFAULT 0)');
    this.run('CREATE TABLE IF NOT EXISTS sessions(token TEXT PRIMARY KEY, uid TEXT, expiry INTEGER)');
    this.run('CREATE INDEX IF NOT EXISTS by_user ON sessions(uid,expiry)');
    this.run('CREATE TABLE IF NOT EXISTS pairs(pair TEXT PRIMARY KEY, token TEXT UNIQUE, store TEXT, expiry INTEGER)');
    this.run('CREATE INDEX IF NOT EXISTS pair_expiry ON pairs(expiry)');
    this.run('CREATE TABLE IF NOT EXISTS claims(store TEXT, proof TEXT, uid TEXT, PRIMARY KEY(store,proof))');
    this.run('CREATE INDEX IF NOT EXISTS owner ON claims(uid)');
    this.run('CREATE TABLE IF NOT EXISTS gifts(ref TEXT PRIMARY KEY, buyer TEXT, store TEXT, created INTEGER, email TEXT, proof TEXT, secret TEXT UNIQUE, recipient TEXT, status TEXT, UNIQUE(store,proof))');
    this.run('CREATE INDEX IF NOT EXISTS outgoing ON gifts(buyer,store,created)');
    this.run('CREATE INDEX IF NOT EXISTS unpaid_gifts_by_buyer ON gifts(buyer,created) WHERE proof IS NULL');
    this.run('CREATE INDEX IF NOT EXISTS incoming ON gifts(recipient)');
    this.run('CREATE TABLE IF NOT EXISTS keys(name TEXT PRIMARY KEY, seed TEXT)');
    this.run('CREATE TABLE IF NOT EXISTS limits(name TEXT PRIMARY KEY, since INTEGER, count INTEGER)');
    this.run('CREATE INDEX IF NOT EXISTS since ON limits(since)');
    this.run("INSERT OR IGNORE INTO keys VALUES('offline',?)",id());
  }
  run(sql,...params) { return this.db.sql.exec(sql,...params).toArray(); }
  one(...args) { return this.run(...args)[0]; }
  limit(name,max) {
    const now = Date.now();
    this.run('DELETE FROM limits WHERE since<=?',now-60000);
    return this.one('INSERT INTO limits VALUES(?,?,1) ON CONFLICT(name) DO UPDATE SET count=count+1 RETURNING count',digest(name),now).count<=max;
  }
  session(token) {
    return this.one('SELECT u.* FROM users u JOIN sessions s ON u.uid=s.uid WHERE s.token=? AND s.expiry>?',token,Date.now());
  }
  issue(user,recoveryCode) {
    const token = id();
    this.run('DELETE FROM sessions WHERE uid=? AND (expiry<=? OR token IN (SELECT token FROM sessions WHERE uid=? ORDER BY expiry DESC LIMIT -1 OFFSET 19))',user.uid,Date.now(),user.uid);
    this.run('INSERT INTO sessions VALUES(?,?,?)',digest(token),user.uid,Date.now()+year);
    return json({token,handle:user.handle,accountId:user.uid,recoveryCode});
  }
  authenticate(op,body) {
    const handle = typeof body.handle==='string' ? body.handle.trim().toLowerCase():'';
    if (!/^[a-z0-9][a-z0-9._-]{3,39}$/.test(handle) || !passwordOK(body.password)) return fail(400);
    if (!this.limit('handle:'+handle,8)) return fail(429);
    const user = this.one('SELECT * FROM users WHERE handle=?',handle);
    if (op==='login') {
      const actual = hash(body.password,user?.salt ?? id());
      if (!user || !equal(user.password,actual)) return fail(401);
      return this.issue(user);
    }
    if (op==='recover') {
      if (!user || typeof body.recoveryCode!=='string' ||
          !equal(user.recovery,digest(user.uid+body.recoveryCode))) return fail(401);
      return this.rotate(user,body.password);
    }
    if (user) return fail(409);
    const uid = randomUUID(), salt = id(), recovery = code();
    this.run('INSERT INTO users(uid,handle,salt,password,recovery) VALUES(?,?,?,?,?)',uid,handle,salt,hash(body.password,salt),digest(uid+recovery));
    return this.issue({uid,handle},recovery);
  }
  rotate(user,password) {
    const salt = id(), recovery = code();
    this.run('UPDATE users SET salt=?,password=?,recovery=? WHERE uid=?',salt,hash(password,salt),digest(user.uid+recovery),user.uid);
    this.run('DELETE FROM sessions WHERE uid=?',user.uid);
    return this.issue(user,recovery);
  }
  manage(op,user,token,body) {
    const uid = user.uid;
    if (op==='logout') { this.run('DELETE FROM sessions WHERE token=?',token); return json(); }
    if (op==='delete') {
      this.run('DELETE FROM claims WHERE uid=?',uid);
      this.run('DELETE FROM sessions WHERE uid=?',uid);
      this.run('DELETE FROM users WHERE uid=?',uid);
      this.run("UPDATE gifts SET recipient=NULL,status='revoked' WHERE recipient=?",uid);
      this.run("DELETE FROM gifts WHERE buyer=? AND proof IS NULL",uid);
      return json();
    }
    const current = op==='password' ? body.currentPassword : body.password;
    if (!passwordOK(current) || !passwordOK(body.password) || !equal(user.password,hash(current,user.salt))) return fail(400);
    if (op==='password') return this.rotate(user,body.password);
    if (op==='recovery-code') {
      const recoveryCode = code();
      this.run('UPDATE users SET recovery=? WHERE uid=?',digest(uid+recoveryCode),uid);
      return json({recoveryCode});
    }
    if (typeof body.all!=='boolean') return fail(400);
    this.run('DELETE FROM sessions WHERE uid=? AND (token!=? OR ?=1)',uid,token,Number(body.all));
    return json();
  }
  // Fixed categories only. Never persist or email request data, identifiers or exceptions.
  #observe(event) {
    const threshold = {authentication:12, giftOrders:10, unavailable:5, delivery:3}[event];
    const {sandboxOnly, BILLING_ALERT_TO:to, RESEND_KEY:key, GIFT_FROM:from} = this.env;
    if (sandboxOnly || !threshold || !to || !key || !from) return;
    try {
      const now = Date.now();
      const {count,sent} = this.one(`INSERT INTO billing_alerts VALUES(?,?,1,0)
        ON CONFLICT(event) DO UPDATE SET
          count=CASE WHEN since<=? THEN 1 ELSE count+1 END,
          since=CASE WHEN since<=? THEN excluded.since ELSE since END
        RETURNING count,sent`,event,now,now-900000,now-900000);
      if (count<threshold || (sent && now-sent<3600000)) return;
      // Reserve before I/O to bound mail even when the provider fails.
      this.run('UPDATE billing_alerts SET sent=? WHERE event=?',now,event);
      this.ctx.waitUntil(fetch('https://api.resend.com/emails',{
        method:'POST',redirect:'error',signal:AbortSignal.timeout(5000),
        headers:{Authorization:'Bearer '+key,'Content-Type':'application/json',
          'Idempotency-Key':'billing-pleazyng-'+event+'-'+now},
        body:JSON.stringify({from,to:[to],subject:'pleazyng billing alert: '+event,
          text:count+' '+event+' events in a 15 minute window. Check the pleazyng BILLING-SECURITY.md.'}),
      }).then(response=>{ if (!response.ok) console.warn('Billing notification failed'); })
        .catch(()=>console.warn('Billing notification failed')));
    } catch { console.warn('Billing monitoring unavailable'); }
  }
  async fetch(request) {
    const response = await this.#handle(request);
    const op = pattern.exec(new URL(request.url).pathname)?.[1];
    if ((auth.includes(op)||security.includes(op)) && [400,401,429].includes(response.status)) {
      this.#observe('authentication');
    } else if (op==='gift-order' && response.ok) {
      this.#observe('giftOrders');
    } else if (response.status>=500) {
      this.#observe('unavailable');
    }
    return response;
  }
  async #handle(request) {
    try {
      const url = new URL(request.url);
      const op = pattern.exec(url.pathname)?.[1];
      if (!op || !supported.includes(op)) return fail(404);
      const app = 'pleazyng';
      const store = url.searchParams.get('store');
      const provider = new Stores(this.env,app);
      if (!provider.enabled(store)) return fail(404);
      const body = request.method==='POST' ? await request.json().catch(()=>null) : {};
      if (!body || typeof body!=='object' || Array.isArray(body)) return fail(400);
      if (auth.includes(op)||security.includes(op)) {
        if (!this.limit('passwords',60)||!this.limit('ip:'+request.headers.get('CF-Connecting-IP'),12)) return fail(429);
      }
      if (auth.includes(op)) return this.db.transactionSync(()=>this.authenticate(op,body));
      const bearer = /^Bearer ([0-9a-f]{64})$/.exec(request.headers.get('Authorization')||'');
      let token = bearer && digest(bearer[1]);
      if (op==='redeem') {
        if (bearer || typeof body.pair!=='string' || !/^[a-f0-9]{32}$/.test(body.pair)) return fail(400);
        token = this.one('SELECT token FROM pairs WHERE pair=? AND store=? AND expiry>?',digest(body.pair),store,Date.now())?.token;
      }
      const user = token && this.session(token);
      if (!user) return fail(401);
      if (security.includes(op)||op==='delete'||op==='logout')
        return this.db.transactionSync(()=>this.manage(op,user,token,body));
      if (!this.limit('requests:'+user.uid,30)) return fail(429);
      return await this.billing({op,body,store,app,user,token,url,provider});
    } catch (e) { return fail(e instanceof InvalidProof ? 422:503); }
  }
  async billing({op,body,store,app,user,token,url,provider}) {
    const uid = user.uid;
    if (op==='claim') {
      if (body.store!==store) return fail(400);
      const payment = await provider.check(store,body.receipt,false,true);
      if (!payment.owned) return fail(422);
      if (!this.session(token)) return fail(401);
      const prior = this.one('SELECT uid FROM claims WHERE store=? AND proof=?',store,payment.proof);
      if (prior) return prior.uid===uid ? json():fail(409);
      if (this.one('SELECT count(*) AS n FROM claims WHERE uid=?',uid).n>=12) return fail(409);
      this.db.transactionSync(()=>{
        this.run('INSERT INTO claims VALUES(?,?,?)',store,payment.proof,uid);
        this.run('UPDATE users SET revision=revision+1 WHERE uid=?',uid);
      });
      return json();
    }
    if (op==='state') {
      const device = url.searchParams.get('device');
      const offline = url.searchParams.get('offline')==='1';
      if (offline && !/^[a-f0-9]{64}$/.test(device)) return fail(400);
      const proofs = this.run("SELECT store,proof,0 AS gift FROM claims WHERE uid=? UNION ALL SELECT store,proof,1 AS gift FROM gifts WHERE recipient=? AND status='claimed'",uid,uid);
      let unavailable = false, owned = false;
      for (const proof of proofs) {
        try {
          const p = await provider.check(proof.store,proof.proof,!!proof.gift);
          if (p.owned) { owned=true; break; }
          if (p.pending) unavailable=true;
        } catch { unavailable=true; }
      }
      const current = this.session(token);
      if (!current) return fail(401);
      if ((!owned && unavailable) || current.revision!==user.revision) return fail(503);
      if (!offline) return json({owned});
      const seed = this.one("SELECT seed FROM keys WHERE name='offline'").seed;
      const key = createPrivateKey({key:Buffer.from('302e020100300506032b657004220420'+seed,'hex'),type:'pkcs8',format:'der'});
      const payload = Buffer.from(JSON.stringify({version:1,audience:app+(this.env.sandboxOnly ? '.sandbox' : '')+'.account.v1',accountId:uid,store,device,issuedAt:Math.floor(Date.now()/1000),owned}));
      return json({owned,grant:{algorithm:'Ed25519',payload:payload.toString('base64url'),
        publicKey:createPublicKey(key).export({format:'jwk'}).x,signature:sign(null,payload,key).toString('base64url')}});
    }
    return this.gift({op,body,store,uid,token,provider});
  }
  async gift({op,body,store,uid,token,provider}) {
    if (op==='gift-pair') {
      const pair = randomBytes(16).toString('hex');
      this.db.transactionSync(()=>{
        this.run('DELETE FROM pairs WHERE expiry<=? OR token=?',Date.now(),token);
        this.run('INSERT INTO pairs VALUES(?,?,?,?)',digest(pair),token,store,Date.now()+600000);
      });
      return json({pair:store+'.'+pair});
    }
    if (op==='gift-order') {
      if (!provider.gifts(store)) return fail(404);
      const email = typeof body.email==='string' ? body.email.trim():'';
      const confirmation = typeof body.confirm==='string' ? body.confirm.trim():'';
      if (this.env.sandboxOnly && email!==this.env.TEST_INBOX) return fail(400);
      if (email!==confirmation || email.length>254 ||
          !/^[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,63}$/.test(email)) return fail(400);
      if (!this.limit('orders:'+uid,5)) return fail(429);
      const order = randomUUID();
      const created = Date.now();
      const reserved = this.db.transactionSync(()=>{
        this.run("DELETE FROM gifts WHERE proof IS NULL AND created<?",created-30*86400000);
        if (this.one('SELECT count(*) AS n FROM gifts WHERE buyer=? AND proof IS NULL',uid).n>=maxGiftReservations) return false;
        this.run("INSERT INTO gifts(ref,buyer,store,created,email,status) VALUES(?,?,?,?,?,'reserved')",order,uid,store,created,email);
        return true;
      });
      if (!reserved) return fail(409);
      return json({order,buyer:digest(uid)});
    }
    if (op==='gift-status') {
      const last = this.one('SELECT * FROM gifts WHERE buyer=? AND store=? ORDER BY created DESC LIMIT 1',uid,store);
      if (!last || last.status==='reserved') return json();
      if (last.status==='pending') return this.fulfill(last,provider);
      return json({order:last.ref,status:last.status==='revoked'?'revoked':'fulfilled'});
    }
    if (op==='gift-purchase') {
      const payment = await provider.check(store,body.receipt,true,true);
      if (!this.session(token)) return fail(401);
      if (payment.pending) return json({pending:true});
      if (!payment.owned) return json({revoked:true});
      if (!payment.order || (store==='play' && payment.buyer!==digest(uid))) return fail(422);
      const order = this.one('SELECT * FROM gifts WHERE ref=? AND store=? AND buyer=?',payment.order,store,uid);
      if (!order || (order.proof && order.proof!==payment.proof)) return fail(409);
      if (!order.proof) {
        this.run("INSERT OR IGNORE INTO keys VALUES('application',?)",provider.app);
        if (this.db.setAlarm) await this.db.setAlarm(Date.now()+60000);
        if (!this.session(token)) return fail(401);
        if (payment.consumed || this.one('SELECT ref FROM gifts WHERE store=? AND proof=?',store,payment.proof)) return fail(409);
        if (!this.one("UPDATE gifts SET proof=?,secret=?,status='pending' WHERE ref=? AND proof IS NULL RETURNING ref",payment.proof,id(),order.ref)) return fail(409);
      }
      return this.fulfill(this.one('SELECT * FROM gifts WHERE ref=?',order.ref),provider);
    }
    if (op==='redeem') {
      if (typeof body.code!=='string'||!/^[a-f0-9]{64}$/.test(body.code)) return fail(400);
      const order = this.one("SELECT * FROM gifts WHERE secret=? AND status='fulfilled'",digest(body.code));
      if (!order || order.buyer===uid) return fail(409);
      const payment = await provider.check(order.store,order.proof,true);
      if (!payment.owned || payment.order!==order.ref) return fail(422);
      if (!this.session(token)) return fail(401);
      return this.db.transactionSync(()=>{
        const valid = this.one('DELETE FROM pairs WHERE pair=? AND token=? AND store=? AND expiry>? RETURNING token',digest(body.pair),token,store,Date.now());
        if (!valid) return fail(401);
        const claimed = this.one("UPDATE gifts SET recipient=?,secret=NULL,status='claimed' WHERE ref=? AND status='fulfilled' RETURNING ref",uid,order.ref);
        if (!claimed) return fail(409);
        this.run('UPDATE users SET revision=revision+1 WHERE uid=?',uid);
        return json({claimed:true});
      });
    }
    return fail(404);
  }
  async alarm() {
    const app = this.one("SELECT seed FROM keys WHERE name='application'")?.seed;
    if (app!=='pleazyng') return;
    const provider = new Stores(this.env,app);
    const batch = this.run("SELECT * FROM gifts WHERE status='pending' ORDER BY created LIMIT 5");
    if (batch.length) await this.db.setAlarm(Date.now()+300000);
    for (const order of batch) await this.fulfill(order,provider);
  }
  async fulfill(order,provider) {
    if (order.status==='revoked') return json({revoked:true,status:'revoked',order:order.ref});
    if (order.status==='pending') {
      try {
        const payment = await provider.check(order.store,order.proof,true);
        if (payment.pending) return json({pending:true,status:'pending',order:order.ref});
        if (!payment.owned || payment.order!==order.ref) {
          this.run("UPDATE gifts SET status='revoked',email=NULL,secret=NULL WHERE ref=? AND status='pending'",order.ref);
          return json({revoked:true,status:'revoked',order:order.ref});
        }
        if (order.store==='play' && !payment.consumed) await payment.consume();
        await provider.send(order.ref,order.email,order.secret);
        this.run("UPDATE gifts SET email=NULL,secret=?,status='fulfilled' WHERE ref=? AND status='pending'",digest(order.secret),order.ref);
      } catch { this.#observe('delivery'); return json({pending:true,status:'pending',order:order.ref}); }
    }
    return json({order:order.ref,status:'fulfilled'});
  }
}
