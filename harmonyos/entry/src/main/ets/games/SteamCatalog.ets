import { http } from '@kit.NetworkKit';

interface OAuthStartResponse {
  session?: string;
  url?: string;
}

interface CatalogResponse {
  steamCatalogToken?: string;
  steamId?: string;
  steamGames?: CatalogGame[];
  steamLibraryAvailable?: boolean;
  steamCatalogTruncated?: boolean;
}

export interface CatalogGame {
  appId: number;
  name: string;
}

export interface Catalog {
  id: string;
  games: CatalogGame[];
  visible: boolean;
  truncated: boolean;
}

export class SteamCatalog {
  private request: http.HttpRequest | undefined;
  private relay: string = '';
  private session: string = '';
  private token: string = '';
  private account: string = '';

  cancel(): void {
    this.request?.destroy();
    this.request = undefined;
    this.session = '';
  }

  private async send(path: string, method: http.RequestMethod, token?: string,
                     body?: string, maxLimit: number = 2 * 1024 * 1024,
                     readTimeout: number = 56000): Promise<http.HttpResponse> {
    if (this.request) throw new Error('A Steam account request is already running.');
    const request = http.createHttp();
    this.request = request;
    const headers: Record<string, string> = {};
    if (token) headers['Authorization'] = 'Bearer ' + token;
    if (body) headers['Content-Type'] = 'application/json';
    try {
      const result = await request.request(this.relay + path, {
        method: method, header: headers, extraData: body, usingCache: false,
        expectDataType: http.HttpDataType.STRING, maxLimit: maxLimit,
        connectTimeout: 7000, readTimeout: readTimeout
      });
      if (this.request !== request) throw new Error('Steam account request cancelled.');
      return result;
    } finally {
      if (this.request === request) {
        this.request = undefined;
        request.destroy();
      }
    }
  }

  linkedAccount(): string { return this.token ? this.account : ''; }

  authorizedPost(path: string, body: string): Promise<http.HttpResponse> {
    if (!this.token || !this.account || (path !== '/auth/steam/families' &&
        path !== '/auth/steam/cloud/start' && path !== '/auth/steam/cloud/capabilities')) {
      throw new Error('Link your Steam account to use this feature.');
    }
    return this.send(path, http.RequestMethod.POST, this.token, body);
  }

  cloudLink(url: string): boolean {
    const prefix = this.relay + '/auth/steam-cloud?state=';
    return url.startsWith(prefix) && /^[A-Za-z0-9_-]{24}$/.test(url.slice(prefix.length));
  }

  pollCloud(session: string): Promise<http.HttpResponse> {
    if (!this.account || !/^[A-Za-z0-9_-]{24}$/.test(session)) throw new Error('Invalid Steam Cloud session.');
    return this.send('/auth/result?session=' + encodeURIComponent(session), http.RequestMethod.GET);
  }

  cloudFiles(grant: string, body?: string): Promise<http.HttpResponse> {
    if (!/^[A-Za-z0-9_-]{43}$/.test(grant)) throw new Error('Authorize Steam Cloud first.');
    return this.send('/auth/steam/cloud/files', body === undefined ? http.RequestMethod.DELETE : http.RequestMethod.POST,
      grant, body, 12 * 1024 * 1024, body ? 125000 : 5000);
  }

  async begin(configured: string): Promise<string> {
    this.cancel();
    const value = configured.trim().replace(/\/$/, '');
    const endpoint = /^https:\/\/([A-Za-z0-9.-]+|\[[A-Fa-f0-9:]+\])(?::(\d{1,5}))?$/.exec(value);
    const port = endpoint?.[2] ? Number(endpoint[2]) : 443;
    if (!endpoint || value.length > 256 || port < 1 || port > 65535) {
      throw new Error('Enter the HTTPS origin of your Pleazyng Steam relay.');
    }
    const relay = 'https://' + endpoint[1].toLowerCase() + (port === 443 ? '' : ':' + port.toString());
    if (this.account && this.relay !== relay) throw new Error('Disconnect the current Steam relay first.');
    this.relay = relay;
    const response = await this.send('/auth/start', http.RequestMethod.POST, undefined, '{"service":"steam"}');
    if (response.responseCode !== 200 || typeof response.result !== 'string') {
      throw new Error('Steam sign-in is unavailable on that relay.');
    }
    const start = JSON.parse(response.result) as OAuthStartResponse;
    const prefix = this.relay + '/auth/steam?state=';
    if (typeof start.url !== 'string' || !start.url.startsWith(prefix) ||
        !/^[A-Za-z0-9_-]{16,128}$/.test(start.url.slice(prefix.length)) ||
        typeof start.session !== 'string' || !/^[A-Za-z0-9_-]{16,128}$/.test(start.session)) {
      throw new Error('The Steam relay sent an invalid sign-in link.');
    }
    this.session = start.session;
    return start.url;
  }

  async complete(): Promise<Catalog | undefined> {
    if (!this.session) return undefined;
    const session = this.session;
    const response = await this.send('/auth/result?session=' + encodeURIComponent(session), http.RequestMethod.GET);
    if (session !== this.session || response.responseCode === 204 || response.responseCode === 429) return undefined;
    this.session = '';
    if (response.responseCode !== 200 || typeof response.result !== 'string')
      throw new Error('Steam sign-in expired. Start again from Pleazyng.');
    const body = JSON.parse(response.result) as CatalogResponse;
    const catalog = this.catalog(body);
    this.token = typeof body.steamCatalogToken === 'string' && /^[A-Za-z0-9_-]{43}$/.test(body.steamCatalogToken)
      ? body.steamCatalogToken : '';
    this.account = catalog.id;
    return catalog;
  }

  async refresh(): Promise<Catalog> {
    if (!this.token) throw new Error('Sign in again to refresh the Steam library.');
    const response = await this.send('/auth/steam/library', http.RequestMethod.POST, this.token);
    if (response.responseCode === 401 || response.responseCode === 404) {
      this.token = '';
      throw new Error('Sign in again to refresh the Steam library.');
    }
    if (response.responseCode !== 200 || typeof response.result !== 'string')
      throw new Error('The Steam library could not be refreshed.');
    const catalog = this.catalog(JSON.parse(response.result) as CatalogResponse);
    if (catalog.id !== this.account) throw new Error('The Steam account returned by the relay changed.');
    return catalog;
  }

  async unlink(): Promise<void> {
    this.cancel();
    const token = this.token;
    this.token = '';
    this.account = '';
    if (token) {
      const response = await this.send('/auth/steam/library', http.RequestMethod.DELETE, token);
      if (response.responseCode !== 200 && response.responseCode !== 204 &&
          response.responseCode !== 401 && response.responseCode !== 404)
        throw new Error('Steam is disconnected here. The relay could not revoke access.');
    }
  }

  private catalog(body: CatalogResponse): Catalog {
    if (typeof body.steamId !== 'string' || !/^\d{17}$/.test(body.steamId))
      throw new Error('Steam sign-in did not return a verified account.');
    const games: CatalogGame[] = [];
    const ids = new Set<number>();
    if (body.steamLibraryAvailable === true && Array.isArray(body.steamGames)) {
      for (const row of body.steamGames.slice(0, 2000)) {
        if (!row || !Number.isInteger(row.appId) || row.appId < 1 || row.appId > 4294967295 ||
            typeof row.name !== 'string' || !row.name.trim() || row.name.length > 256 ||
            /[\x00-\x1f\x7f]/.test(row.name) || ids.has(row.appId)) continue;
        ids.add(row.appId);
        games.push({ appId: row.appId, name: row.name.trim() });
      }
      games.sort((left: CatalogGame, right: CatalogGame) => left.name.localeCompare(right.name));
    }
    return { id: body.steamId, games: games, visible: body.steamLibraryAvailable === true,
      truncated: body.steamCatalogTruncated === true };
  }
}
