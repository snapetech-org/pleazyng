import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { verify, createPublicKey } from 'node:crypto';
import { Accounts } from './accounts.mjs';
import { InvalidProof, Stores, digest, playResult, appleResult } from './stores.mjs';

const password = 'test passphrase with enough characters';
function playFixture(app) {
  const name = app.toUpperCase()+'_PLAY';
  return {[name]:JSON.stringify({client_email:'test@example.org',private_key:'fixture'}),
    BILLING_ROLLOUT:JSON.stringify({[name]:'gifts'})};
}

function setup(app='pleazyng') {
  const db = new DatabaseSync(':memory:');
  const storage = {sql:{exec(q,...args){return {toArray:()=>db.prepare(q).all(...args)};}},
    transactionSync(fn){db.exec('BEGIN');try{const result=fn();db.exec('COMMIT');return result;}catch(e){db.exec('ROLLBACK');throw e;}}};
  const server = new Accounts({storage},{...playFixture(app),GIFT_FROM:'test',RESEND_KEY:'fixture'});
  const base = 'https://billing.pleazyng.app/account/v1/';
  const call = async (op,body={},token,status=200)=>{
    const get = op==='state';
    const res=await server.fetch(new Request(base+op+'?store=play&offline=1&device='+'a'.repeat(64),{
      method:get?'GET':'POST',headers:{Authorization:'Bearer '+token,'CF-Connecting-IP':'192.0.2.3'},
      body:get?undefined:JSON.stringify(body)}));
    assert.equal(res.status,status,op);
    return res.json();
  };
  call.db = db;
  return call;
}

test('recovery, session invalidation, signed states and deletion',async()=>{
  const call=setup();
  const first=await call('register',{handle:'buyer1',password});
  await call('register',{handle:'buyer1',password},null,409);
  const second=await call('login',{handle:'buyer1',password});
  const {grant}=await call('state',{},first.token);
  const key=createPublicKey({format:'jwk',key:{kty:'OKP',crv:'Ed25519',x:grant.publicKey}});
  assert.ok(verify(null,Buffer.from(grant.payload,'base64url'),key,Buffer.from(grant.signature,'base64url')));
  assert.equal(JSON.parse(Buffer.from(grant.payload,'base64url')).owned,false);
  await call('revoke-sessions',{password,all:false},second.token);
  await call('state',{},first.token,401);
  const recovery={handle:'buyer1',password:password+'!',recoveryCode:first.recoveryCode};
  const reset=await call('recover',recovery);
  await call('recover',recovery,null,401);
  await call('state',{},second.token,401);
  await call('delete',{},reset.token);
  await call('state',{},reset.token,401);
});

test('separate sessions, one owner, verified refund, durable gift retry and single redemption',async t=>{
  const call=setup(), other=setup();
  const buyer=await call('register',{handle:'buyer1',password});
  const recipient=await call('register',{handle:'other1',password});
  await other('state',{},buyer.token,401);
  let owned=true, offline=false, delivered, consumed=false, mailAttempts=0;
  const order=await call('gift-order',{email:'recipient@example.org',confirm:'recipient@example.org'},buyer.token);
  t.mock.method(Stores.prototype,'check',async(store,proof,gift)=>{
    if (offline) throw Error('provider offline');
    return {owned,proof,order:gift?order.order:null,buyer:digest(buyer.accountId),consumed,consume:()=>{consumed=true;}};
  });
  t.mock.method(Stores.prototype,'send',async(_,email,code)=>{
    if (++mailAttempts===1) throw Error('temporary failure');
    assert.equal(email,'recipient@example.org');delivered=code;
  });
  const claim={store:'play',receipt:'personal-token'};
  await call('claim',claim,buyer.token);
  await call('claim',claim,recipient.token,409);
  assert.equal((await call('state',{},buyer.token)).owned,true);
  offline=true;await call('state',{},buyer.token,503);offline=false;
  const payment={receipt:'gift-token'};
  assert.ok((await call('gift-purchase',payment,buyer.token)).pending);
  assert.ok(consumed);
  assert.equal((await call('gift-status',{},buyer.token)).status,'fulfilled');
  await call('gift-purchase',payment,buyer.token);
  assert.equal(mailAttempts,2);
  const pairFor = async token => (await call('gift-pair',{},token)).pair.split('.')[1];
  await call('redeem',{code:delivered,pair:await pairFor(buyer.token)},null,409);
  const stale = await pairFor(recipient.token);
  const pair = await pairFor(recipient.token);
  await call('redeem',{code:delivered,pair:stale},null,401);
  await call('redeem',{code:delivered,pair},recipient.token,400);
  await call('redeem',{code:delivered,pair},null);
  await call('redeem',{code:delivered,pair},null,401);
  await call('redeem',{code:delivered,pair:await pairFor(recipient.token)},null,409);
  assert.ok((await call('state',{},recipient.token)).owned);
  owned=false;
  assert.equal((await call('state',{},buyer.token)).owned,false);
  assert.equal((await call('state',{},recipient.token)).owned,false);
});

test('reject test, mismatched or revoked store products',()=>{
  const apple={bundleId:'app',environment:'Production',productId:'sku',quantity:1,
    type:'Non-Consumable',inAppOwnershipType:'PURCHASED',originalTransactionId:'1234'};
  assert.throws(()=>appleResult(apple,'other','sku',false,'1234'));
  assert.equal(appleResult({...apple,revocationDate:123},'app','sku',false,'1234').owned,false);
  const play={productLineItem:[{productId:'sku',productOfferDetails:{quantity:1,consumptionState:'CONSUMPTION_STATE_YET_TO_BE_CONSUMED'}}],purchaseStateContext:{purchaseState:'PURCHASED'}};
  assert.ok(playResult(play,'sku',false).owned);
  assert.throws(()=>playResult({...play,testPurchaseContext:{}},'sku',false));
  assert.throws(()=>playResult(play,'other',false));
});

test('account ingress bounds streamed requests with no Content-Length',async()=>{
  const {accountRoute} = await import('./accounts.mjs');
  const env={...playFixture('pleazyng'),ACCOUNT_LIMIT:{limit:()=>({success:true})},
    ACCOUNTS:{idFromName:name=>name,get:name=>({fetch:async r=>Response.json({name,size:(await r.text()).length})})}};
  const post=body=>accountRoute(new Request('https://billing.pleazyng.app/account/v1/login?store=play',{
    method:'POST',headers:{'Content-Type':'application/json','CF-Connecting-IP':'192.0.2.7'},body}),env);
  assert.deepEqual(await (await post('{}')).json(),{name:'pleazyng',size:2});
  assert.equal((await post('x'.repeat(65537))).status,413);
});

test('browser claim is isolated from native authentication and has a fresh script nonce', async()=>{
  const {claimPage}=await import('./claim.mjs');
  const {accountRoute}=await import('./accounts.mjs');
  const page=claimPage(), html=await page.text();
  const csp=page.headers.get('Content-Security-Policy');
  assert.doesNotMatch(csp,/unsafe-inline|unsafe-eval/);
  assert.notEqual(csp,claimPage().headers.get('Content-Security-Policy'));
  assert.match(csp,/frame-ancestors 'none'/);
  assert.ok(csp.includes("'nonce-"+html.match(/<script nonce="([^"]+)"/)[1]+"'"));
  assert.doesNotMatch(html,/type="password"|Authorization:|\/login|\/register/);
  const origin='https://billing.pleazyng.app';
  const env=playFixture('pleazyng');
  const attempt=(op,source,headers={})=>accountRoute(new Request(origin+'/account/v1/'+op+'?store=play',{
    method:'POST',headers:{Origin:source,'CF-Connecting-IP':'192.0.2.1',...headers},body:'{}'}),env);
  for(const op of ['login','register','gift-pair','delete','recover','logout'])
    assert.equal((await attempt(op,origin)).status,403);
  assert.equal((await attempt('redeem','https://example.org')).status,403);
  assert.equal((await attempt('redeem',origin,{Authorization:'Bearer test'})).status,403);
});

test('expiry, logout and session revocation invalidate outstanding pairs',async t=>{
  const call=setup();
  const first=await call('register',{handle:'testuser',password});
  const pair=async token=>(await call('gift-pair',{},token)).pair.split('.')[1];
  const redeem=async pair=>call('redeem',{pair,code:'c'.repeat(64)},null,401);
  const initial=await pair(first.token);
  const other=await call('login',{handle:'testuser',password});
  await call('revoke-sessions',{password,all:false},other.token);
  await redeem(initial);
  const next=await pair(other.token);
  const now=Date.now();
  t.mock.method(Date,'now',()=>now+601000);
  await redeem(next);
  const last=await pair(other.token);
  await call('logout',{},other.token);
  await redeem(last);
});

test('credentials alone never open a store and each rollout is isolated',()=>{
  const env=playFixture('pleazyng');
  const app=new Stores(env,'pleazyng');
  const other=new Stores(env,'other');
  env.PLEAZYNG_PLAY=JSON.stringify({...JSON.parse(env.PLEAZYNG_PLAY),qualified:true,gifts:true});
  for (const mode of [undefined,'{','null','{"PLEAZYNG_PLAY":true}','{"PLEAZYNG_PLAY":"unknown"}']) {
    env.BILLING_ROLLOUT=mode;
    assert.equal(app.enabled('play'),false);
  }
  env.BILLING_ROLLOUT='{"PLEAZYNG_PLAY":"purchases"}';
  assert.ok(app.enabled('play'));
  assert.equal(other.enabled('play'),false);
  assert.equal(app.enabled('apple'),false);
  assert.equal(app.gifts('play'),false);
  env.BILLING_ROLLOUT='{"PLEAZYNG_PLAY":"gifts"}';
  assert.equal(app.gifts('play'),false);
  env.RESEND_KEY='fixture';
  env.GIFT_FROM='test@example.org';
  assert.ok(app.gifts('play'));
  env.PLEAZYNG_PLAY='{}';
  assert.equal(app.enabled('play'),false);
});

test('gift-order rejects a non-string email confirmation as client input',async()=>{
  const call=setup();
  const buyer=await call('register',{handle:'giftbuyer',password});
  await call('gift-order',{email:'recipient@example.org',confirm:1},buyer.token,400);
});

test('gift reservations cap without deleting an order that may still be paid',async t=>{
  const call=setup();
  const buyer=await call('register',{handle:'giftcap',password});
  const created=Date.now();
  const insert=call.db.prepare("INSERT INTO gifts(ref,buyer,store,created,email,status) VALUES(?,?,'play',?,?,'reserved')");
  for (let i=0;i<1000;i++) {
    insert.run(i===0?'existing-reservation':'seed-'+i,buyer.accountId,created,'recipient@example.org');
  }
  await call('gift-order',{email:'new@example.org',confirm:'new@example.org'},buyer.token,409);
  assert.equal(call.db.prepare("SELECT count(*) AS n FROM gifts WHERE buyer=? AND proof IS NULL").get(buyer.accountId).n,1000);

  t.mock.method(Stores.prototype,'check',async()=>({owned:true,order:'existing-reservation',buyer:digest(buyer.accountId),proof:'verified-gift-proof',consumed:false,consume:async()=>{}}));
  t.mock.method(Stores.prototype,'send',async()=>{});
  const result=await call('gift-purchase',{receipt:'gift-receipt'},buyer.token);
  assert.equal(result.status,'fulfilled');
  assert.equal(call.db.prepare('SELECT status FROM gifts WHERE ref=?').get('existing-reservation').status,'fulfilled');
});

test('native tips require the exact rollout capability and never touch account storage',async t=>{
  const env={
    PLEAZYNG_PLAY:JSON.stringify({client_email:'test@example.org',private_key:'fixture'}),
    BILLING_ROLLOUT:JSON.stringify({PLEAZYNG_PLAY:['tips']}),
    ACCOUNT_LIMIT:{limit:()=>({success:true})},
    ACCOUNTS:{idFromName(){assert.fail('tips must not access account storage');}},
  };
  const {accountRoute}=await import('./accounts.mjs');
  const origin='https://billing.pleazyng.app';
  const get=()=>accountRoute(new Request(origin+'/account/v1/capabilities?store=play',{
    headers:{'CF-Connecting-IP':'192.0.2.8'},
  }),env);
  const post=(body,headers={})=>accountRoute(new Request(origin+'/account/v1/tip?store=play',{
    method:'POST',headers:{'CF-Connecting-IP':'192.0.2.8','Content-Type':'application/json',...headers},
    body:JSON.stringify(body),
  }),env);
  const capabilities=await (await get()).json();
  assert.equal(capabilities.available,false);
  assert.equal(capabilities.nativeTips,true);

  const verified=[];
  let invalidProof=false;
  t.mock.method(Stores.prototype,'checkTip',async(store,productId,proof)=>{
    assert.equal(store,'play');
    if (invalidProof || !['pleazyng_developer_tip_small','pleazyng_developer_tip_medium','pleazyng_developer_tip_large'].includes(productId)) {
      throw new InvalidProof();
    }
    verified.push({productId,proof});
    return {verified:true};
  });
  for (const productId of ['pleazyng_developer_tip_small','pleazyng_developer_tip_medium','pleazyng_developer_tip_large']) {
    assert.deepEqual(await (await post({productId,proof:'provider-proof'})).json(),{verified:true});
  }
  assert.equal(verified.length,3);
  assert.equal((await post({productId:'other_product',proof:'provider-proof'})).status,422);
  assert.equal((await post({productId:'pleazyng_developer_tip_small',proof:'provider-proof'},
    {Authorization:'Bearer account-token'})).status,403);
  assert.equal((await post({productId:'pleazyng_developer_tip_small',proof:'provider-proof'},
    {Origin:origin})).status,403);

  env.BILLING_ROLLOUT='{}';
  assert.equal((await get()).status,404);
  assert.equal((await post({productId:'pleazyng_developer_tip_small',proof:'provider-proof'})).status,404);
  invalidProof=true;
  env.BILLING_ROLLOUT='{"PLEAZYNG_PLAY":["tips"]}';
  assert.equal((await post({productId:'pleazyng_developer_tip_small',proof:'provider-proof'})).status,422);
});
