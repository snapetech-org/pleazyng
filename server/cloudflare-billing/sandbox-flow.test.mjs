import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { generateKeyPairSync, verify } from 'node:crypto';
import sandbox, { SandboxAccounts } from './sandbox.mjs';
import { Stores, digest, InvalidProof } from './stores.mjs';

const origin = 'https://pleazyng-billing-test.snape.tech';
const bundle = 'org.snapetech.pleazyng';

function sandboxClient(t, env) {
  const db = new DatabaseSync(':memory:');
  t.after(()=>db.close());
  const storage = {
    getAlarm:async()=>null, setAlarm:async()=>{},
    sql:{exec:(sql,...args)=>({toArray:()=>db.prepare(sql).all(...args)})},
    transactionSync(fn) {
      db.exec('BEGIN');
      try { const result=fn(); db.exec('COMMIT'); return result; }
      catch (err) { db.exec('ROLLBACK'); throw err; }
    },
  };
  const accounts = new SandboxAccounts({storage},env);
  const pass = 'a'.repeat(64);
  const bindings = {...env, TEST_HASH:digest(pass),
    ACCOUNT_LIMIT:{limit:async()=>({success:true})},
    ACCOUNTS:{idFromName:name=>name, get:()=>accounts}};
  return async (op, token, body={}, expected=200)=>{
    const headers = {'CF-Connecting-IP':'192.0.2.1','Content-Type':'application/json'};
    if (op==='redeem') headers.Origin=origin;
    else headers['X-Billing-Test']=pass;
    if (token) headers.Authorization='Bearer '+token;
    const request = new Request(origin+'/account/v1/'+op+'?store=play',{
      headers, method:op==='state'?'GET':'POST',
      body:op==='state'?undefined:JSON.stringify(body)});
    const response = await sandbox.fetch(request,bindings);
    assert.equal(response.status,expected,op);
    return response.json();
  };
}

function checkSignature(jwt, key) {
  const [header,payload,signature] = jwt.split('.');
  assert.ok(verify('sha256',Buffer.from(header+'.'+payload),
    {key,dsaEncoding:'ieee-p1363'},Buffer.from(signature,'base64url')));
  return JSON.parse(Buffer.from(payload,'base64url'));
}

test('sandbox gift uses test evidence, consumes once, retries identical mail and honors refund',async t=>{
  const email = 'recipient@example.invalid';
  const {privateKey,publicKey} = generateKeyPairSync('rsa',{modulusLength:2048});
  const call = sandboxClient(t,{
    PLEAZYNG_PLAY:JSON.stringify({client_email:'service@example.invalid',
      private_key:privateKey.export({type:'pkcs8',format:'pem'})}),
    BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":"gifts"}', TEST_INBOX:email,
    RESEND_KEY:'fixture', GIFT_FROM:'sender@example.invalid',
  });
  const register = handle=>call('register',null,{handle,password:'long fixture passphrase'});
  const buyer = await register('buyer1');
  const recipient = await register('recipient1');
  const reserve = (address,status)=>call('gift-order',buyer.token,{email:address,confirm:address},status);
  await reserve('other@example.invalid',400);
  const {order} = await reserve(email,200);
  const receipt = 'fixture/payment+token';
  const base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+bundle+'/purchases/';
  const token = encodeURIComponent(receipt);
  const mail = [];
  let testCard=false, consumed=0, refunded=false;
  t.mock.method(globalThis,'fetch',async (url,init)=>{
    assert.equal(init.redirect,'manual');
    if (url==='https://oauth2.googleapis.com/token') {
      assert.equal(checkSignature(init.body.get('assertion'),publicKey).aud,url);
      return Response.json({access_token:'fixture-oauth'});
    }
    if (url==='https://api.resend.com/emails') {
      mail.push({key:init.headers['Idempotency-Key'],body:JSON.parse(init.body)});
      return mail.length===1 ? new Response(null,{status:503}) : Response.json({id:'accepted'});
    }
    assert.equal(init.headers.Authorization,'Bearer fixture-oauth');
    if (url===base+'products/pleazyng_lifetime_gift/tokens/'+token+':consume') {
      assert.equal(init.method,'POST');
      consumed++;
      return new Response(null,{status:204});
    }
    assert.equal(url,base+'productsv2/tokens/'+token);
    return Response.json({
      testPurchaseContext:testCard?{fopType:'TEST'}:undefined,
      purchaseStateContext:{purchaseState:refunded?'CANCELLED':'PURCHASED'},
      obfuscatedExternalAccountId:digest(buyer.accountId), obfuscatedExternalProfileId:order,
      productLineItem:[{productId:'pleazyng_lifetime_gift',productOfferDetails:{
        quantity:1,consumptionState:consumed?'CONSUMPTION_STATE_CONSUMED':'CONSUMPTION_STATE_YET_TO_BE_CONSUMED'}}],
    });
  });
  await call('gift-purchase',buyer.token,{receipt},422);
  assert.equal(consumed,0);
  assert.equal(mail.length,0);
  testCard=true;
  assert.equal((await call('gift-purchase',buyer.token,{receipt})).status,'pending');
  assert.equal(consumed,1);
  assert.equal((await call('gift-status',buyer.token)).status,'fulfilled');
  assert.equal(consumed,1);
  assert.equal(mail.length,2);
  assert.deepEqual(mail[1],mail[0]);
  assert.equal(mail[0].key,'pleazyng-'+order);
  assert.deepEqual(mail[0].body.to,[email]);
  assert.ok(mail[0].body.subject.startsWith('[TEST]'));
  const link = new URL(mail[0].body.text.split('\n').at(-1));
  assert.equal(link.origin+link.pathname,origin+'/gift/claim');
  assert.match(link.hash,/^#pleazyng\/[a-f0-9]{64}$/);
  const code = link.hash.split('/')[1];
  const pair = (await call('gift-pair',recipient.token)).pair.split('.')[1];
  assert.ok((await call('redeem',null,{code,pair})).claimed);
  await call('redeem',null,{code,pair},401);
  assert.equal((await call('state',recipient.token)).owned,true);
  refunded=true;
  assert.equal((await call('state',recipient.token)).owned,false);
});

test('sandbox lifetime purchase verifies with Play test evidence and restores across account sessions',async t=>{
  const {privateKey,publicKey} = generateKeyPairSync('rsa',{modulusLength:2048});
  const call = sandboxClient(t,{
    PLEAZYNG_PLAY:JSON.stringify({client_email:'service@example.invalid',
      private_key:privateKey.export({type:'pkcs8',format:'pem'})}),
    BILLING_ROLLOUT:'{}',
  });
  const purchaseToken='fixture/lifetime+token';
  let purchaseState='PURCHASED';
  const requests=[];
  const base='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+bundle+'/purchases/';
  t.mock.method(globalThis,'fetch',async (url,init)=>{
    assert.equal(init.redirect,'manual');
    if (url==='https://oauth2.googleapis.com/token') {
      assert.equal(checkSignature(init.body.get('assertion'),publicKey).aud,url);
      return Response.json({access_token:'fixture-oauth'});
    }
    requests.push(url);
    assert.equal(init.headers.Authorization,'Bearer fixture-oauth');
    assert.equal(url,base+'productsv2/tokens/'+encodeURIComponent(purchaseToken));
    return Response.json({
      testPurchaseContext:{fopType:'TEST'},
      purchaseStateContext:{purchaseState},
      productLineItem:[{productId:'pleazyng_lifetime_unlock',productOfferDetails:{
        quantity:1,consumptionState:'CONSUMPTION_STATE_YET_TO_BE_CONSUMED'}}],
    });
  });

  const first=await call('register',null,{handle:'buyer1',password:'long fixture passphrase'});
  const second=await call('login',null,{handle:'buyer1',password:'long fixture passphrase'});
  await call('claim',first.token,{store:'play',receipt:purchaseToken});
  assert.equal((await call('state',second.token)).owned,true);
  assert.equal(requests.length,2);
  assert.ok(requests.every(url=>url.includes(encodeURIComponent(purchaseToken))));

  purchaseState='CANCELLED';
  assert.equal((await call('state',second.token)).owned,false);
});

test('Apple lookup signs for Pleazyng, isolates hosts and rejects unsigned transactions',async t=>{
  const {privateKey,publicKey} = generateKeyPairSync('ec',{namedCurve:'prime256v1'});
  const PLEAZYNG_APPLE = JSON.stringify({issuer:'fixture',keyId:'fixture',
    private_key:privateKey.export({type:'pkcs8',format:'pem'})});
  const urls = [];
  t.mock.method(globalThis,'fetch',async (url,init)=>{
    urls.push(url);
    const claims = checkSignature(init.headers.Authorization.slice(7),publicKey);
    assert.equal(claims.bid,bundle);
    assert.equal(claims.aud,'appstoreconnect-v1');
    return Response.json({signedTransactionInfo:'unsigned'});
  });
  for (const sandboxOnly of [true,false]) {
    const stores = new Stores({PLEAZYNG_APPLE,sandboxOnly},'pleazyng');
    await assert.rejects(stores.check('apple','1234',true),InvalidProof);
  }
  assert.deepEqual(urls,[
    'https://api.storekit-sandbox.apple.com/inApps/v1/transactions/1234',
    'https://api.storekit.apple.com/inApps/v1/transactions/1234',
  ]);
});
