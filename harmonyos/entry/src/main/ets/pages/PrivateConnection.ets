import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import * as privateNetwork from 'libpleazyng_private_network.so';

export interface PrivateProfile {
  version: number;
  provider: string;
  address: string;
  control: string;
  config: string;
  state: string;
}

export interface PrivateRoute {
  token: string;
  proxy: string;
  httpHost: string;
  httpPort: number;
}

const keyAlias = 'pleazyng.private.connections.v1';
const preferenceName = 'pleazyng.private-connections.v1';
const recordKey = 'encrypted-profile';
const profileAad = new Uint8Array([
  80, 108, 101, 97, 122, 121, 110, 103, 32, 112, 114, 105, 118, 97, 116, 101,
  32, 112, 114, 111, 102, 105, 108, 101, 32, 118, 49
]);

function hex(value: Uint8Array): string {
  let result = '';
  for (let index = 0; index < value.length; index++) result += value[index].toString(16).padStart(2, '0');
  return result;
}

function unhex(value: string): Uint8Array {
  if (!/^(?:[0-9a-f]{2})+$/i.test(value)) throw new Error('Invalid encrypted profile.');
  const result = new Uint8Array(value.length / 2);
  for (let index = 0; index < result.length; index++) result[index] = parseInt(value.slice(index * 2, index * 2 + 2), 16);
  return result;
}

function params(purpose: number, nonce?: Uint8Array, tag?: Uint8Array): huks.HuksParam[] {
  const result: huks.HuksParam[] = [
    { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
    { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: purpose },
    { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
    { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
    { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: profileAad }
  ];
  if (nonce) result.push({ tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce });
  if (tag) result.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag });
  return result;
}

async function ensureKey(): Promise<void> {
  const exists = await huks.isKeyItemExist(keyAlias, { properties: [] });
  if (exists) return;
  await huks.generateKeyItem(keyAlias, {
    properties: [
      { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
      { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
      {
        tag: huks.HuksTag.HUKS_TAG_PURPOSE,
        value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
      },
      { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
      { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM }
    ],
    inData: new Uint8Array(0)
  });
}

async function seal(value: string): Promise<string> {
  if (!value || value.length > 65536) throw new Error('Private profile is too large.');
  await ensureKey();
  const nonce = cryptoFramework.createRandom().generateRandomSync(12).data;
  const properties = params(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT, nonce);
  let handle = 0;
  let encrypted: huks.HuksReturnResult;
  try {
    const session = await huks.initSession(keyAlias, { properties: properties, inData: new Uint8Array(0) });
    handle = session.handle;
    const plain = util.TextEncoder.create('utf-8').encodeInto(value);
    encrypted = await huks.finishSession(handle, { properties: properties, inData: plain });
  } catch (_) {
    if (handle) await huks.abortSession(handle, { properties: properties, inData: new Uint8Array(0) }).catch(() => {});
    throw new Error('Protected profile storage is unavailable.');
  }
  const output = encrypted.outData;
  if (!output || output.length <= 16) throw new Error('Protected profile storage is unavailable.');
  const tag = output.slice(output.length - 16);
  const ciphertext = output.slice(0, output.length - 16);
  return 'h1.' + hex(nonce) + hex(tag) + hex(ciphertext);
}

async function open(envelope: string): Promise<string> {
  if (!envelope.startsWith('h1.')) throw new Error('Unsupported private profile.');
  const record = unhex(envelope.slice(3));
  if (record.length < 44 || record.length > 131116) throw new Error('Invalid encrypted profile.');
  const nonce = record.slice(0, 12);
  const tag = record.slice(12, 28);
  const ciphertext = record.slice(28);
  await ensureKey();
  const properties = params(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT, nonce, tag);
  let handle = 0;
  let decrypted: huks.HuksReturnResult;
  try {
    const session = await huks.initSession(keyAlias, { properties: properties, inData: new Uint8Array(0) });
    handle = session.handle;
    decrypted = await huks.finishSession(handle, { properties: properties, inData: ciphertext });
  } catch (_) {
    if (handle) await huks.abortSession(handle, { properties: properties, inData: new Uint8Array(0) }).catch(() => {});
    throw new Error('Could not open private profile.');
  }
  if (!decrypted.outData) throw new Error('Could not open private profile.');
  return util.TextDecoder.create('utf-8').decode(decrypted.outData);
}

export class PrivateConnection {
  private static activeRoutes: Set<string> = new Set<string>();

  static async load(context: common.UIAbilityContext): Promise<PrivateProfile | undefined> {
    const store = await preferences.getPreferences(context, preferenceName);
    const envelope = await store.get(recordKey, '') as string;
    if (!envelope) return undefined;
    const parsed = JSON.parse(await open(envelope)) as PrivateProfile;
    if (parsed.version !== 1 || !['WireGuard', 'Tailscale or Headscale', 'Tailcat'].includes(parsed.provider) ||
        typeof parsed.address !== 'string' || typeof parsed.control !== 'string' ||
        typeof parsed.config !== 'string' || typeof parsed.state !== 'string' ||
        parsed.config.length > 60000 || parsed.state.length > 50000 || parsed.control.length > 2048) {
      throw new Error('Saved private profile is invalid.');
    }
    if (parsed.control) {
      const control = new URL(parsed.control);
      if (control.protocol !== 'https:' || control.username || control.password || control.search || control.hash)
        throw new Error('Saved Headscale control address is unsafe.');
    }
    const server = new URL(parsed.address);
    if ((server.protocol !== 'https:' && server.protocol !== 'http:') || server.username || server.password || server.search || server.hash)
      throw new Error('Saved private profile has an unsafe server address.');
    return parsed;
  }

  static async save(context: common.UIAbilityContext, profile?: PrivateProfile): Promise<void> {
    const store = await preferences.getPreferences(context, preferenceName);
    await store.put(recordKey, profile ? await seal(JSON.stringify(profile)) : '');
    await store.flush();
  }

  static async request(request: Record<string, Object>): Promise<Record<string, Object>> {
    const result = JSON.parse(await privateNetwork.request(JSON.stringify(request))) as Record<string, Object>;
    if (typeof result.error === 'string') throw new Error(result.error);
    return result;
  }

  static async start(profile: PrivateProfile): Promise<PrivateRoute> {
    const server = new URL(profile.address);
    const provider = profile.provider === 'Tailcat' ? 'Tailcat' :
      profile.provider === 'Tailscale or Headscale' ? 'Tailscale' : 'WireGuard';
    if (profile.control.trim()) {
      const control = new URL(profile.control.trim());
      if (control.protocol !== 'https:' || control.username || control.password || control.search || control.hash)
        throw new Error('Headscale control addresses must use a clean HTTPS URL.');
    }
    const config = provider === 'Tailcat' ? profile.config.trim() : profile.config;
    if ((server.protocol !== 'https:' && server.protocol !== 'http:') || server.username || server.password || server.search || server.hash)
      throw new Error('Private server addresses must use a clean HTTP or HTTPS origin.');
    const result = await this.request({
      op: 'start', provider: provider, host: server.hostname, port: server.port || (server.protocol === 'https:' ? '443' : '80'),
      scheme: server.protocol.slice(0, -1),
      config: config, control: profile.control.trim(), state: profile.state, proxy: true
    });
    if (typeof result.token !== 'string' || result.token.length < 16 || result.token.length > 128 ||
        !/^[A-Za-z0-9_-]+$/.test(result.token) || typeof result.proxy !== 'string')
      throw new Error('Private connection route is unavailable.');
    const proxy = new URL(result.proxy);
    if (proxy.protocol !== 'http:' || proxy.hostname !== '127.0.0.1' || !proxy.port || proxy.username ||
        proxy.password || proxy.search || proxy.hash || proxy.pathname !== '/' + result.token + '/') {
      await this.stop(result.token).catch(() => {});
      throw new Error('Private connection route is unsafe.');
    }
    this.activeRoutes.add(result.token);
    return {
      token: result.token,
      proxy: result.proxy,
      httpHost: proxy.hostname,
      httpPort: Number(proxy.port)
    };
  }

  static async status(token: string): Promise<Record<string, Object>> {
    return this.request({ op: 'status', token: token });
  }

  static async stop(token: string): Promise<void> {
    try {
      await this.request({ op: 'stop', token: token });
    } finally {
      this.activeRoutes.delete(token);
    }
  }

  static async stopAll(): Promise<void> {
    const tokens: string[] = [];
    this.activeRoutes.forEach((token: string) => tokens.push(token));
    this.activeRoutes.clear();
    await Promise.all(tokens.map((token: string) =>
      this.request({ op: 'stop', token: token }).catch(() => {})));
  }

  static async decodeWireGuardQr(image: string): Promise<string> {
    const result = await this.request({ op: 'qr', image: image });
    if (typeof result.config !== 'string') throw new Error('This QR code is not a WireGuard configuration.');
    return result.config;
  }
}
