// Separate deployment. Never export this entry point from the live Worker.
import { Accounts as BaseAccounts, accountRoute } from './accounts.mjs';
import { claimPage } from './claim.mjs';
import { digest } from './stores.mjs';

const tipStores = ['PLEAZYNG_APPLE','PLEAZYNG_PLAY'];

function addSandboxBilling(mode) {
  if (mode === 'disabled' || mode === false || mode === null) return mode;
  if (mode === 'purchases' || mode === 'tips') return ['purchases','tips'];
  if (mode === 'gifts') return ['purchases','gifts','tips'];
  if (Array.isArray(mode)) return mode.length ? [...new Set([...mode,'purchases','tips'])] : mode;
  if (mode && typeof mode === 'object') {
    if (!Object.values(mode).some(enabled=>enabled===true)) return mode;
    return {...mode,purchases:true,tips:true};
  }
  return mode;
}

export function sandboxSettings(env) {
  let rollout;
  try {
    rollout = JSON.parse(env.BILLING_ROLLOUT || '{}');
  } catch {
    rollout = null;
  }
  if (rollout && typeof rollout === 'object' && !Array.isArray(rollout)) {
    rollout = {...rollout};
    for (const store of tipStores) {
      rollout[store] = Object.hasOwn(rollout,store)
        ? addSandboxBilling(rollout[store])
        : ['purchases','tips'];
    }
    env = {...env,BILLING_ROLLOUT:JSON.stringify(rollout)};
  }
  return {...env, sandboxOnly:true, SCORE_ROLLOUT:'disabled'};
}
export class SandboxAccounts extends BaseAccounts {
  constructor(ctx, env) { super(ctx, sandboxSettings(env)); }
}
const stop = status => new Response(null,{status,headers:{'Cache-Control':'no-store'}});
export default {
  async fetch(request,env) {
    const {origin,pathname} = new URL(request.url);
    if (origin!=='https://pleazyng-billing-test.snape.tech') return stop(404);
    if (pathname==='/health' && request.method==='GET') return stop(204);
    if (pathname==='/gift/claim' && request.method==='GET') return claimPage();
    if (!pathname.startsWith('/account/v1/')) return stop(404);
    if (pathname!=='/account/v1/redeem') {
      const pass = request.headers.get('X-Billing-Test');
      if (!pass || !/^[a-f0-9]{64}$/.test(pass) || digest(pass)!==env.TEST_HASH) return stop(404);
    }
    try { return await accountRoute(request,sandboxSettings(env)); }
    catch { return stop(503); }
  },
};
