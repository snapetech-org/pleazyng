import test from 'node:test';
import assert from 'node:assert/strict';
import worker, { sandboxSettings } from './sandbox.mjs';
import { playResult, appleResult, Stores, digest } from './stores.mjs';

test('sandbox only accepts test cards and Apple Sandbox, production never does',()=>{
  const play = {purchaseStateContext:{purchaseState:'PURCHASED'},productLineItem:[{productId:'sku',
    productOfferDetails:{quantity:1,consumptionState:'CONSUMPTION_STATE_YET_TO_BE_CONSUMED'}}]};
  const card = {...play,testPurchaseContext:{fopType:'TEST'}};
  assert.ok(playResult(card,'sku',false,true).owned);
  assert.throws(()=>playResult(play,'sku',false,true));
  assert.throws(()=>playResult({...play,testPurchaseContext:{}},'sku',false,true));
  assert.throws(()=>playResult(card,'sku',false));
  const apple={bundleId:'app',productId:'sku',quantity:1,type:'Consumable',transactionId:'1234',
    inAppOwnershipType:'PURCHASED',environment:'Sandbox'};
  assert.ok(appleResult(apple,'app','sku',true,'1234',true).owned);
  assert.throws(()=>appleResult(apple,'app','sku',true,'1234'));
  assert.throws(()=>appleResult({...apple,environment:'Production'},'app','sku',true,'1234',true));
});
test('tester gate and sandbox email restriction',async()=>{
  const pass='a'.repeat(64);
  const env={TEST_HASH:digest(pass),PLEAZYNG_PLAY:JSON.stringify({private_key:'fixture',client_email:'fixture'}),
    BILLING_ROLLOUT:'{}'};
  const url='https://pleazyng-billing-test.snape.tech/account/v1/capabilities?store=play';
  const headers={'CF-Connecting-IP':'192.0.2.10','X-Billing-Test':pass};
  assert.equal((await worker.fetch(new Request(url),env)).status,404);
  const response=await worker.fetch(new Request(url,{headers}),env);
  assert.equal(response.status,200);
  const capabilities=await response.json();
  assert.equal(capabilities.available,true);
  assert.equal(capabilities.nativePurchases,true);
  assert.equal(capabilities.nativeTips,true);
  assert.equal((await worker.fetch(new Request(url.replace('pleazyng-billing-test.snape.tech','billing.pleazyng.app'),{headers}),env)).status,404);
  await assert.rejects(new Stores({sandboxOnly:true,TEST_INBOX:'allowed@example.invalid'},'pleazyng')
    .send('test','other@example.invalid','unused'));
});

test('sandbox enables purchases and tips without dropping configured store capabilities',()=>{
  const current={
    PLEAZYNG_APPLE:'purchases',
    PLEAZYNG_PLAY:['purchases','gifts'],
    OTHER_STORE:['purchases'],
  };
  const env=sandboxSettings({BILLING_ROLLOUT:JSON.stringify(current)});
  assert.deepEqual(JSON.parse(env.BILLING_ROLLOUT),{
    PLEAZYNG_APPLE:['purchases','tips'],
    PLEAZYNG_PLAY:['purchases','gifts','tips'],
    OTHER_STORE:['purchases'],
  });
  const apple=new Stores({...env,PLEAZYNG_APPLE:JSON.stringify({private_key:'fixture',issuer:'fixture',keyId:'fixture'})},'pleazyng');
  const play=new Stores({...env,PLEAZYNG_PLAY:JSON.stringify({private_key:'fixture',client_email:'fixture'})},'pleazyng');
  assert.deepEqual([...apple.capabilities('apple')],['purchases','tips']);
  assert.deepEqual([...play.capabilities('play')],['purchases','gifts','tips']);
  assert.equal(env.sandboxOnly,true);
  assert.equal(env.SCORE_ROLLOUT,'disabled');
});

test('sandbox enables purchases and tips for omitted stores, respects explicit disablement and fails closed on malformed maps',()=>{
  const omitted=sandboxSettings({BILLING_ROLLOUT:'{}'});
  assert.deepEqual(JSON.parse(omitted.BILLING_ROLLOUT),{
    PLEAZYNG_APPLE:['purchases','tips'],PLEAZYNG_PLAY:['purchases','tips'],
  });
  const explicitTips=sandboxSettings({BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":"tips"}'});
  assert.deepEqual(JSON.parse(explicitTips.BILLING_ROLLOUT).PLEAZYNG_PLAY,['purchases','tips']);
  const disabled=sandboxSettings({BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":"disabled"}'});
  assert.equal(JSON.parse(disabled.BILLING_ROLLOUT).PLEAZYNG_PLAY,'disabled');
  const emptyArray=sandboxSettings({BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":[]}'});
  assert.deepEqual(JSON.parse(emptyArray.BILLING_ROLLOUT).PLEAZYNG_PLAY,[]);
  const allFalse=sandboxSettings({BILLING_ROLLOUT:'{"PLEAZYNG_PLAY":{"purchases":false,"tips":false}}'});
  assert.deepEqual(JSON.parse(allFalse.BILLING_ROLLOUT).PLEAZYNG_PLAY,{purchases:false,tips:false});
  const malformed=sandboxSettings({BILLING_ROLLOUT:'{'});
  assert.equal(malformed.BILLING_ROLLOUT,'{');
  assert.equal(new Stores({...malformed,PLEAZYNG_PLAY:JSON.stringify({private_key:'fixture',client_email:'fixture'})},'pleazyng').tips('play'),false);
});
