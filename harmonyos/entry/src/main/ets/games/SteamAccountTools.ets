import { http } from '@kit.NetworkKit';
import { SteamCatalog } from './SteamCatalog';

const secret = /^[A-Za-z0-9_-]{43}$/;
const steamId = /^[0-9]{17}$/;
const groupId = /^[1-9][0-9]{0,19}$/;
const sha = /^[a-fA-F0-9]{40}$/;
export const maxCloudBytes = 8 * 1024 * 1024;

export interface CloudFile { name: string; size: number; sha: string; modified: number }
interface CloudAction { action: string; filename?: string; expectedSha?: string; data?: string }
interface CloudResponse {
  appId?: number; steamId?: string; write?: boolean; read?: boolean; maxFileBytes?: number;
  session?: string; url?: string; steamCloudToken?: string; files?: CloudFile[];
  name?: string; sha?: string; data?: string; completed?: boolean;
}

export interface FamilyMember { steamid: string; role: number }
export interface FamilyInvite { inviter_steamid: string; family_groupid: string; role: number; awaiting_2fa: boolean }
export interface FamilyGroup {
  name: string; members: FamilyMember[]; pending_invites: FamilyMember[]; free_spots: number;
}
export interface FamilyState {
  family_groupid?: string; role: number; is_not_member_of_any_group: boolean;
  cooldown_seconds_remaining: number; can_undelete_last_joined_family: boolean;
  family_group: FamilyGroup; pending_group_invites: FamilyInvite[];
}
export interface FamilyChange { action: string; name?: string; steamId?: string; familyId?: string; appId?: number; role?: number }
interface FamilyOperation { operation: string; session?: string; consent?: boolean; change?: FamilyChange; review?: string }
interface FamilyResponse {
  session?: string; challenge?: string; steamId?: string; authorized?: boolean; expires?: number; pollSeconds?: number;
  available?: boolean; state?: FamilyState; review?: string; change?: FamilyChange; submitted?: boolean;
  steamConfirmationRequired?: boolean;
}

function json(response: http.HttpResponse): string {
  if (response.responseCode !== 200 || typeof response.result !== 'string') {
    if (response.responseCode === 409) throw new Error('Steam state changed or the outcome is unknown. Refresh before retrying.');
    throw new Error('The Steam relay declined the request (HTTP ' + response.responseCode.toString() + ').');
  }
  return response.result;
}

export class SteamAccountTools {
  private cloud = '';
  private cloudPoll = '';
  private appId = 0;
  private write = false;
  private family = '';
  private familyExpires = 0;
  private familyAuthorized = false;
  private familyReview = '';
  private reviewExpires = 0;
  private actor = '';
  private readonly catalog: SteamCatalog;

  constructor(catalog: SteamCatalog) { this.catalog = catalog; }

  private account(): string {
    const id = this.catalog.linkedAccount();
    if (!steamId.test(id) || (this.actor && id !== this.actor)) throw new Error('The linked Steam account changed.');
    this.actor = id;
    return id;
  }

  async cloudStart(appId: number, write: boolean): Promise<string> {
    this.account();
    if (!Number.isInteger(appId) || appId < 1 || appId > 0xffffffff || this.cloud || this.cloudPoll)
      throw new Error('Select a valid game and close any open Cloud session.');
    const capability = JSON.parse(json(await this.catalog.authorizedPost('/auth/steam/cloud/capabilities',
      JSON.stringify({ appId: appId })))) as CloudResponse;
    if (capability.appId !== appId || capability.read !== true || capability.maxFileBytes !== maxCloudBytes ||
        (write && capability.write !== true)) throw new Error('This relay does not support the requested Cloud access.');
    const result = JSON.parse(json(await this.catalog.authorizedPost('/auth/steam/cloud/start',
      JSON.stringify({ appId: appId, write: write })))) as CloudResponse;
    if (!result.session || !/^[A-Za-z0-9_-]{24}$/.test(result.session) || !result.url ||
        !this.catalog.cloudLink(result.url)) throw new Error('The Cloud relay returned an invalid authorization link.');
    this.cloudPoll = result.session;
    this.appId = appId;
    this.write = write;
    return result.url;
  }

  async cloudFinish(): Promise<boolean> {
    const actor = this.account();
    if (!this.cloudPoll) throw new Error('Start Cloud authorization first.');
    const response = await this.catalog.pollCloud(this.cloudPoll);
    if (response.responseCode === 204 || response.responseCode === 429) return false;
    this.cloudPoll = '';
    const result = JSON.parse(json(response)) as CloudResponse;
    if (result.steamId !== actor || !result.steamCloudToken || !secret.test(result.steamCloudToken))
      throw new Error('Steam did not authorize this account.');
    this.cloud = result.steamCloudToken;
    return true;
  }

  private async cloudAction(action: CloudAction): Promise<CloudResponse> {
    this.account();
    return JSON.parse(json(await this.catalog.cloudFiles(this.cloud, JSON.stringify(action)))) as CloudResponse;
  }

  async cloudList(): Promise<CloudFile[]> {
    const result = await this.cloudAction({ action: 'list' });
    if (result.appId !== this.appId || result.steamId !== this.actor || result.write !== this.write ||
        !Array.isArray(result.files) || result.files.length > 2000) throw new Error('Invalid Steam Cloud file list.');
    const names = new Set<string>();
    for (const file of result.files) {
      if (!file || typeof file.name !== 'string' || !file.name || file.name.length > 1024 ||
          /[\x00-\x1f\x7f]/.test(file.name) || names.has(file.name) || !Number.isInteger(file.size) ||
          file.size < 0 || file.size > 0xffffffff || !sha.test(file.sha) || !Number.isInteger(file.modified))
        throw new Error('Invalid Steam Cloud file entry.');
      names.add(file.name);
    }
    return result.files;
  }

  async cloudDownload(file: CloudFile): Promise<string> {
    if (file.size > maxCloudBytes) throw new Error('This save exceeds the 8 MB transfer limit.');
    const result = await this.cloudAction({ action: 'download', filename: file.name, expectedSha: file.sha });
    if (result.name !== file.name || result.sha?.toLowerCase() !== file.sha.toLowerCase() ||
        typeof result.data !== 'string' || result.data.length > 12 * 1024 * 1024)
      throw new Error('Steam Cloud returned a different file.');
    return result.data;
  }

  async cloudWrite(file: CloudFile, replacement?: string): Promise<void> {
    if (!this.write) throw new Error('Authorize Cloud writes first.');
    const result = await this.cloudAction({ action: replacement === undefined ? 'delete' : 'upload',
      filename: file.name, expectedSha: file.sha, data: replacement });
    if (result.completed !== true) throw new Error('Steam did not confirm the file change. Refresh the file list.');
  }

  async closeCloud(): Promise<void> {
    const grant = this.cloud;
    this.cloud = '';
    this.cloudPoll = '';
    this.write = false;
    this.appId = 0;
    if (grant) await this.catalog.cloudFiles(grant);
  }

  private async familyAction(action: FamilyOperation): Promise<FamilyResponse> {
    this.account();
    if (this.family) action.session = this.family;
    const response = await this.catalog.authorizedPost('/auth/steam/families', JSON.stringify(action));
    if (response.responseCode === 204 && action.operation === 'close') return {};
    return JSON.parse(json(response)) as FamilyResponse;
  }

  private familyProgress(result: FamilyResponse): string {
    if (result.steamId !== this.actor || result.pollSeconds !== 5 || !Number.isInteger(result.expires) ||
        (result.expires ?? 0) * 1000 <= Date.now()) throw new Error('Steam rejected the Families session.');
    const challenge = result.challenge;
    if (challenge === '' && result.authorized === true) this.familyAuthorized = true;
    else if (!challenge || !/^https:\/\/s\.team\/q\/[1-9][0-9]{0,19}\/[1-9][0-9]{0,19}$/.test(challenge))
      throw new Error('Steam returned an invalid Families challenge.');
    this.familyExpires = (result.expires ?? 0) * 1000;
    return challenge ?? '';
  }

  async familyStart(): Promise<string> {
    if (this.family) throw new Error('Close the current Families session first.');
    if ((await this.familyAction({ operation: 'capabilities' })).available !== true)
      throw new Error('Steam Families is disabled on this relay.');
    const result = await this.familyAction({ operation: 'start', consent: true });
    if (!result.session || !secret.test(result.session)) throw new Error('Steam Families authorization failed.');
    const challenge = this.familyProgress(result);
    this.family = result.session;
    return challenge;
  }

  async familyPoll(): Promise<string> {
    if (!this.family || this.familyAuthorized || Date.now() >= this.familyExpires)
      throw new Error('Start a new Steam Families session.');
    return this.familyProgress(await this.familyAction({ operation: 'poll' }));
  }

  async familyState(): Promise<FamilyState> {
    if (!this.familyAuthorized) throw new Error('Authorize Steam Families first.');
    const result = await this.familyAction({ operation: 'state' });
    const state = result.state;
    if (result.steamId !== this.actor || !state || !state.family_group ||
        typeof state.is_not_member_of_any_group !== 'boolean' ||
        (!state.is_not_member_of_any_group && !groupId.test(state.family_groupid ?? '')) ||
        typeof state.family_group.name !== 'string' || state.family_group.name.length > 256)
      throw new Error('Invalid Steam Families state.');
    return state;
  }

  async reviewFamily(change: FamilyChange): Promise<void> {
    this.familyReview = '';
    const result = await this.familyAction({ operation: 'review', change: change });
    const returned = result.change;
    if (!this.familyAuthorized || !result.review || !secret.test(result.review) || !returned ||
        Object.keys(returned).length !== Object.keys(change).length ||
        returned.action !== change.action || returned.name !== change.name || returned.steamId !== change.steamId ||
        returned.familyId !== change.familyId || returned.appId !== change.appId || returned.role !== change.role ||
        !Number.isInteger(result.expires) || (result.expires ?? 0) * 1000 <= Date.now())
      throw new Error('Steam sent a different or expired review.');
    this.familyReview = result.review;
    this.reviewExpires = (result.expires ?? 0) * 1000;
  }

  async commitFamily(): Promise<boolean> {
    const ticket = this.familyReview;
    this.familyReview = '';
    if (!ticket || Date.now() >= this.reviewExpires) throw new Error('Review expired. Refresh and review again.');
    const result = await this.familyAction({ operation: 'commit', review: ticket });
    if (result.submitted !== true || typeof result.steamConfirmationRequired !== 'boolean')
      throw new Error('Steam did not confirm the change. Refresh before retrying.');
    return result.steamConfirmationRequired;
  }

  async closeFamily(): Promise<void> {
    try {
      if (this.family) await this.familyAction({ operation: 'close' });
    } finally {
      this.family = '';
      this.familyReview = '';
      this.familyAuthorized = false;
    }
  }
}
