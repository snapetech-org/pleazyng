import { Buffer } from 'node:buffer';
import { createHash, sign, verify, X509Certificate } from 'node:crypto';

const apps = {pleazyng:'org.snapetech.pleazyng'};
const encode = value => Buffer.from(JSON.stringify(value)).toString('base64url');
const json = part => JSON.parse(Buffer.from(part,'base64url').toString());
const rootG3 = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179';
export const digest = s => createHash('sha256').update(s).digest('hex');

export class InvalidProof extends Error {}
function requireProof(ok) { if (!ok) throw new InvalidProof(); }

// Node validates X.509 structure but does not expose arbitrary extensions.
// Walk only direct DER children so an OID in another value cannot match.
function children(bytes) {
  const items = [];
  for (let i=0; i<bytes.length;) {
    const tag = bytes[i++];
    let size = bytes[i++];
    if (size & 128) {
      const n = size & 127;
      requireProof(n>0 && n<=3 && i+n<=bytes.length && bytes[i]!==0);
      size = bytes.readUIntBE(i,n);
      requireProof(size>=128);
      i += n;
    }
    requireProof(i+size<=bytes.length);
    items.push({tag,value:bytes.subarray(i,i+size)});
    i += size;
  }
  return items;
}

// Apple App Store Server Library checks leaf 1.2.840.113635.100.6.11.1
// and intermediate 1.2.840.113635.100.6.2.1 in TBSCertificate.extensions.
export function hasStoreExtension(raw, intermediate) {
  const [cert] = children(raw);
  if (cert?.tag!==0x30) return false;
  const [tbs] = children(cert.value);
  if (tbs?.tag!==0x30) return false;
  const extensions = children(tbs.value).find(field=>field.tag===0xa3);
  if (!extensions) return false;
  const [list] = children(extensions.value);
  if (list?.tag!==0x30) return false;
  const oid = intermediate ? '2a864886f76364060201':'2a864886f76364060b01';
  return children(list.value).some(ext=>{
    if (ext.tag!==0x30) return false;
    const [name] = children(ext.value);
    return name?.tag===6 && name.value.toString('hex')===oid;
  });
}

function appleJWS(raw) {
  const parts = raw.split('.');
  requireProof(parts.length === 3 && raw.length <= 49152);
  const [h,p,s] = parts;
  const header = json(h);
  requireProof(header.alg === 'ES256' && header.x5c?.length === 3);
  const [leaf,issuer,root] = header.x5c.map(x=>new X509Certificate(Buffer.from(x,'base64')));
  requireProof(digest(root.raw) === rootG3 && issuer.ca && !leaf.ca &&
    leaf.checkIssued(issuer) && issuer.checkIssued(root) &&
    leaf.verify(issuer.publicKey) && issuer.verify(root.publicKey) &&
    hasStoreExtension(leaf.raw,false) && hasStoreExtension(issuer.raw,true) &&
    leaf.publicKey.asymmetricKeyDetails.namedCurve === 'prime256v1' &&
    verify('sha256',Buffer.from(h+'.'+p),{key:leaf.publicKey,dsaEncoding:'ieee-p1363'},Buffer.from(s,'base64url')));
  const data = json(p);
  requireProof(Number.isSafeInteger(data.signedDate) && data.signedDate <= Date.now()+300000 &&
    [leaf,issuer,root].every(c=>Date.parse(c.validFrom)<=data.signedDate && Date.parse(c.validTo)>=data.signedDate));
  return data;
}

async function request(url, init) {
  // Workers only supports follow or manual. Reject redirects below without forwarding credentials.
  const response = await fetch(url,{...init, redirect:'manual',signal:AbortSignal.timeout(4500)});
  if (!response.ok) throw new Error('Provider unavailable');
  return response;
}

function jwt(header, payload, key) {
  const iat = Math.floor(Date.now()/1000);
  const data = encode({typ:'JWT',...header})+'.'+encode({...payload,iat,exp:iat+300});
  return data+'.'+sign('sha256',Buffer.from(data),{key,dsaEncoding:'ieee-p1363'}).toString('base64url');
}

async function playToken(service) {
  const url = 'https://oauth2.googleapis.com/token';
  const assertion = jwt({alg:'RS256'},{iss:service.client_email,aud:url,
    scope:'https://www.googleapis.com/auth/androidpublisher'},service.private_key);
  const res = await request(url,{method:'POST',body:new URLSearchParams({
    grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion})});
  const token = (await res.json()).access_token;
  if (!token) throw new Error('Missing access token');
  return {Authorization:'Bearer '+token};
}

export function playResult(data, sku, gift, sandbox=false) {
  const item = data.productLineItem?.[0];
  requireProof(sandbox ? data.testPurchaseContext?.fopType==='TEST' : !data.testPurchaseContext);
  requireProof(data.productLineItem?.length === 1 && item.productId === sku);
  const offer = item.productOfferDetails;
  const state = data.purchaseStateContext?.purchaseState;
  if (state === 'PENDING') return {pending:true};
  if (!['CANCELLED','PURCHASED'].includes(state)) throw new Error('Unknown purchase state');
  if (state === 'CANCELLED') return {owned:false};
  if (!offer || offer.quantity !== 1 || !['CONSUMPTION_STATE_CONSUMED','CONSUMPTION_STATE_YET_TO_BE_CONSUMED'].includes(offer.consumptionState))
    throw new Error('Incomplete purchase');
  const consumed = offer.consumptionState === 'CONSUMPTION_STATE_CONSUMED';
  return {owned:offer.refundableQuantity !== 0 && (gift || !consumed), consumed,
    order:data.obfuscatedExternalProfileId, buyer:data.obfuscatedExternalAccountId};
}

export function appleResult(tx, bundle, sku, gift, id, sandbox=false) {
  requireProof(tx.bundleId === bundle && tx.productId === sku && tx.environment === (sandbox ? 'Sandbox' : 'Production') &&
    tx.inAppOwnershipType === 'PURCHASED' && tx.quantity === 1 &&
    tx.type === (gift ? 'Consumable':'Non-Consumable') &&
    (gift ? tx.transactionId : tx.originalTransactionId) === id);
  return {owned:!tx.revocationDate,order:tx.appAccountToken?.toLowerCase()};
}

export class Stores {
  constructor(env, app) {
    this.env = env;
    this.sandbox = env.sandboxOnly === true;
    this.app = app;
    this.bundle = apps[app];
  }
  config(store) {
    if (!this.bundle || !['apple','play'].includes(store)) return;
    const raw = this.env[(this.app+'_'+store).toUpperCase()];
    if (raw) return JSON.parse(raw);
  }
  rollout(store) {
    if (!this.bundle || !['apple','play'].includes(store)) return;
    const name = (this.app+'_'+store).toUpperCase();
    try {
      const mode = JSON.parse(this.env.BILLING_ROLLOUT || '{}')?.[name];
      const flags = new Set(
        mode === 'purchases' ? ['purchases'] :
        mode === 'gifts' ? ['purchases','gifts'] :
        Array.isArray(mode) ? mode :
        mode && typeof mode === 'object'
          ? Object.entries(mode).filter(([, enabled]) => enabled === true).map(([flag]) => flag)
          : [],
      );
      if (flags.has('gifts')) flags.add('purchases');
      if (!flags.size || [...flags].some(flag => !['purchases','gifts','tips'].includes(flag)) ||
          (!flags.has('purchases') && !flags.has('tips'))) return;
      const config = this.config(store);
      if (!config?.private_key || !(store==='apple' ? config.issuer && config.keyId : config.client_email)) return;
      return typeof mode === 'string' ? mode : [...flags];
    } catch { return; }
  }
  capabilities(store) {
    const mode = this.rollout(store);
    return new Set(
      mode === 'purchases' ? ['purchases'] :
      mode === 'gifts' ? ['purchases','gifts'] :
      Array.isArray(mode) ? mode : [],
    );
  }
  enabled(store) {
    return this.capabilities(store).has('purchases');
  }
  gifts(store) {
    return (!this.sandbox || !!this.env.TEST_INBOX) && this.capabilities(store).has('gifts') && !!this.env.RESEND_KEY && !!this.env.GIFT_FROM;
  }
  tips(store) {
    return this.capabilities(store).has('tips');
  }
  async checkTip(store, productId, proof) {
    requireProof(this.tips(store));
    const allowed = new Set([this.app+'_developer_tip_small',this.app+'_developer_tip_medium',this.app+'_developer_tip_large']);
    requireProof(allowed.has(productId));
    const config = this.config(store);
    requireProof(typeof proof === 'string');
    if (store === 'play') {
      requireProof(/^[A-Za-z0-9_+.=:/-]{12,4096}$/.test(proof));
      const headers = await playToken(config);
      const base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+this.bundle+'/purchases/';
      const token = encodeURIComponent(proof);
      const response = await request(base+'productsv2/tokens/'+token,{headers});
      const result = playResult(await response.json(),productId,true,this.sandbox);
      if (result.pending) return {pending:true};
      requireProof(result.owned);
      if (!result.consumed) await request(base+'products/'+productId+'/tokens/'+token+':consume',{method:'POST',headers});
      return {verified:true};
    }
    requireProof(/^[0-9]{4,40}$/.test(proof));
    const token = jwt({alg:'ES256',kid:config.keyId},{iss:config.issuer,aud:'appstoreconnect-v1',bid:this.bundle},config.private_key);
    const origin = this.sandbox ? 'https://api.storekit-sandbox.apple.com' : 'https://api.storekit.apple.com';
    const response = await request(origin+'/inApps/v1/transactions/'+proof,{headers:{Authorization:'Bearer '+token}});
    const transaction = appleJWS((await response.json()).signedTransactionInfo);
    requireProof(appleResult(transaction,this.bundle,productId,true,proof,this.sandbox).owned);
    return {verified:true};
  }
  async check(store, proof, gift, initial=false) {
    const config = this.config(store);
    if (!config) throw new Error('Missing verifier');
    const sku = this.app + (gift ? '_lifetime_gift':'_lifetime_unlock');
    requireProof(typeof proof === 'string');
    if (store === 'play') {
      requireProof(/^[A-Za-z0-9_+.=:/-]{12,4096}$/.test(proof));
      const headers = await playToken(config);
      const base = 'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/'+this.bundle+'/purchases/';
      const token = encodeURIComponent(proof);
      const r = await request(base+'productsv2/tokens/'+token,{headers});
      const result = playResult(await r.json(),sku,gift,this.sandbox);
      return {...result,proof,consume:()=>request(base+'products/'+sku+'/tokens/'+token+':consume',{method:'POST',headers})};
    }
    if (initial && !gift) {
      try {
        const tx = appleJWS(proof);
        requireProof(appleResult(tx,this.bundle,sku,false,tx.originalTransactionId,this.sandbox).owned);
        proof = tx.originalTransactionId;
      } catch { throw new InvalidProof(); }
    }
    requireProof(/^[0-9]{4,40}$/.test(proof));
    const token = jwt({alg:'ES256',kid:config.keyId},{iss:config.issuer,aud:'appstoreconnect-v1',bid:this.bundle},config.private_key);
    const origin = this.sandbox ? 'https://api.storekit-sandbox.apple.com' : 'https://api.storekit.apple.com';
    const response = await request(origin+'/inApps/v1/transactions/'+proof,
      {headers:{Authorization:'Bearer '+token}});
    const tx = appleJWS((await response.json()).signedTransactionInfo);
    return {...appleResult(tx,this.bundle,sku,gift,proof,this.sandbox),proof};
  }
  async send(order, email, code) {
    if (this.sandbox && (!this.env.TEST_INBOX || email!==this.env.TEST_INBOX)) throw new InvalidProof();
    const origin = this.sandbox ? 'https://pleazyng-billing-test.snape.tech' : 'https://billing.pleazyng.app';
    const name = 'Pleazyng';
    const res = await request('https://api.resend.com/emails',{method:'POST',
      headers:{Authorization:'Bearer '+this.env.RESEND_KEY,'Content-Type':'application/json','Idempotency-Key':this.app+'-'+order},
      body:JSON.stringify({from:this.env.GIFT_FROM,to:[email],subject:(this.sandbox?'[TEST] ':'')+'A lifetime gift for '+name,
        text:'Someone sent you lifetime access to '+name+'. Sign in or create your own account to claim it. Keep this personal link private.\n\n'+origin+'/gift/claim#'+this.app+'/'+code})});
    if (!(await res.json()).id) throw new Error('Delivery unconfirmed');
  }
}
