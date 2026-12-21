import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { hasStoreExtension, InvalidProof, Stores } from './stores.mjs';

test('Apple transaction signing extensions must match the specific role and location',()=>{
  const der = (tag,...items)=>{
    const body = Buffer.concat(items);
    return Buffer.concat([Buffer.from([tag,body.length]),body]);
  };
  const leaf = der(6,Buffer.from('2a864886f76364060b01','hex'));
  const issuer = der(6,Buffer.from('2a864886f76364060201','hex'));
  const cert = (oid,data)=>der(48,der(48,der(163,der(48,der(48,oid,der(4,data))))));
  assert.ok(hasStoreExtension(cert(leaf,issuer),false));
  assert.ok(hasStoreExtension(cert(issuer,leaf),true));
  assert.equal(hasStoreExtension(cert(issuer,leaf),false),false);
  assert.equal(hasStoreExtension(cert(leaf,issuer),true),false);
  assert.equal(hasStoreExtension(der(48,der(48,leaf)),false),false);
  assert.throws(()=>hasStoreExtension(cert(leaf,issuer).subarray(0,-1),false),InvalidProof);
});

test('provider requests use Workers manual redirects and reject 3xx responses', async t=>{
  const requests = t.mock.method(globalThis, 'fetch', async (url, init)=>{
    assert.equal(url,'https://api.resend.com/emails');
    assert.equal(init.redirect,'manual');
    return new Response(null,{status:307,headers:{Location:'https://example.invalid/'}});
  });
  const provider = new Stores({RESEND_KEY:'fixture',GIFT_FROM:'sender@example.invalid'},'pipstead');
  await assert.rejects(provider.send('fixture','recipient@example.invalid','fixture'), /Provider unavailable/);
  assert.equal(requests.mock.callCount(),1);
});

test('Play tips verify allowlisted consumables and consume only after verification',async t=>{
  const {privateKey}=generateKeyPairSync('rsa',{modulusLength:2048});
  let consumed=false;
  const calls=[];
  t.mock.method(globalThis,'fetch',async(url,init)=>{
    const target=String(url);
    calls.push({target,method:init.method ?? 'GET',authorization:init.headers?.Authorization});
    assert.equal(init.redirect,'manual');
    if(target==='https://oauth2.googleapis.com/token') return Response.json({access_token:'test-access-token'});
    if(target.includes('/productsv2/tokens/')) {
      return Response.json({productLineItem:[{productId:'pleazyng_developer_tip_small',productOfferDetails:{
        quantity:1,consumptionState:consumed?'CONSUMPTION_STATE_CONSUMED':'CONSUMPTION_STATE_YET_TO_BE_CONSUMED',
        refundableQuantity:1,
      }}],purchaseStateContext:{purchaseState:'PURCHASED'}});
    }
    if(target.endsWith(':consume')) {
      consumed=true;
      return Response.json({});
    }
    throw new Error('Unexpected provider request');
  });
  const provider=new Stores({
    PLEAZYNG_PLAY:JSON.stringify({client_email:'verifier@example.org',private_key:privateKey.export({type:'pkcs8',format:'pem'})}),
    BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":["tips"]}',
  },'pleazyng');
  assert.deepEqual(await provider.checkTip('play','pleazyng_developer_tip_small','purchase-token-123'),{verified:true});
  assert.equal(consumed,true);
  assert.equal(calls.filter(call=>call.target.endsWith(':consume')).length,1);
  assert.equal(calls.at(-1).method,'POST');
  assert.equal(calls.at(-1).authorization,'Bearer test-access-token');
  await provider.checkTip('play','pleazyng_developer_tip_small','purchase-token-123');
  assert.equal(calls.filter(call=>call.target.endsWith(':consume')).length,1);
  await assert.rejects(provider.checkTip('play','unsupported_product','purchase-token-123'),InvalidProof);
});
