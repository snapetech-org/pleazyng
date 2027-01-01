import { connection, http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { PrivateRoute } from './PrivateConnection';

export interface TvRow {
  Id: string;
  ChannelId: string;
  Name: string;
  ChannelName?: string;
  StartDate: string;
  TimerId?: string;
  SeriesTimerId?: string;
}
interface TvList { Items: TvRow[]; TotalRecordCount?: number; }
interface TvDefaults { ProgramId: string; ChannelId: string; StartDate: string; EndDate: string; }
export interface TvPage { rows: TvRow[]; more: boolean; }
export interface TimerChange { title: string; commit: () => Promise<void>; }

function validTvRow(row: TvRow): boolean {
  return !!row && typeof row.Id === 'string' && /^[\w-]{1,120}$/.test(row.Id) &&
    typeof row.ChannelId === 'string' && /^[\w-]{1,120}$/.test(row.ChannelId) &&
    typeof row.Name === 'string' && typeof row.StartDate === 'string' && Number.isFinite(Date.parse(row.StartDate));
}

interface Playback { Played?: boolean; PlayCount?: number; PlaybackPositionTicks?: number; UnplayedItemCount?: number; }
interface Stream {
  selected?: boolean | number | string; default?: boolean | number | string;
  IsExternal?: boolean | number | string; IsDefault?: boolean | number | string;
  streamType?: number | string; codec?: string; videoRangeType?: string; colorTrc?: string;
  Type?: string; Codec?: string; VideoRangeType?: string; ColorTransfer?: string;
  DOVIProfile?: number; DvProfile?: number; DOVIPresent?: boolean | number | string; DOVIRPUPresent?: boolean | number | string;
  DOVIELPresent?: boolean | number | string; DOVIBLCompatID?: number; DvBlSignalCompatibilityId?: number;
  VideoRange?: string; videoRange?: string;
  codecID?: string; codecTagString?: string; DvRpuPresentFlag?: boolean; DvElPresentFlag?: boolean;
  RpuPresentFlag?: boolean; ElPresentFlag?: boolean; DvVersionMajor?: number;
  VideoDoViTitle?: string; CodecTag?: string; CodecTagString?: string; codecTag?: string;
}
interface Source {
  Id: string; Container?: string; RunTimeTicks?: number; MediaStreams?: Stream[]; SupportsDirectPlay?: boolean | string | number;
  SupportsTranscoding?: boolean | string | number;
}
export interface Alternate { url: string; signal: string; }

export function isSdrAlternate(copy: Alternate): boolean {
  return copy.signal === 'sdr' || copy.signal === 'hevc' || copy.signal === 'encode';
}

export function nextAlternate(copies: Alternate[], current: string, pq: boolean, hlg: boolean): number {
  return copies.findIndex((copy: Alternate) => {
    if (copy.url === current) return false;
    if (copy.signal === 'plus' || copy.signal === 'pq') return pq;
    if (copy.signal === 'hlg') return hlg;
    return isSdrAlternate(copy);
  });
}

function streamFlag(flag?: boolean | string | number): boolean {
  return flag === true || flag === 1 || (typeof flag === 'string' && /^(1|true)$/i.test(flag.trim()));
}

// Keep the one-second ceiling for movies, but never treat a second
// as negligible for a short clip. Both lengths must be in the same units.
function sameVideoLength(original: number, candidate: number, second: number): boolean {
  return Number.isSafeInteger(original) && Number.isSafeInteger(candidate) && original > 0 && candidate > 0 &&
    Math.abs(original - candidate) <= Math.min(second, Math.min(original, candidate) / 50);
}

function playbackVideo(streams: Stream[] | undefined, plex: boolean): Stream | undefined {
  let best: Stream | undefined = undefined;
  let rank = 0;
  if (!Array.isArray(streams)) return undefined;
  for (const track of streams) {
    if (!track) continue;
    if (plex ? Number(track.streamType) !== 1 : track.Type !== 'Video' || streamFlag(track.IsExternal)) continue;
    const priority = plex && streamFlag(track.selected) ? 3 : streamFlag(plex ? track.default : track.IsDefault) ? 2 : 1;
    if (priority > rank) {
      rank = priority;
      best = track;
    }
  }
  return best;
}

function videoRange(value?: string): string {
  const label = typeof value === 'string' ? value.trim().toLowerCase() : '';
  if (label === 'hdr 10') return 'hdr10';
  if (label === 'hdr10+' || label === 'hdr 10+') return 'hdr10plus';
  return label === 'unknown' || label === 'unspecified' ? '' : label;
}

function dolbyRange(value?: string): boolean {
  return typeof value === 'string' && /^(?:dovi|dolby[-_ ]?vision)/i.test(value.trim());
}

function dolbyTag(tag?: string): boolean {
  return typeof tag === 'string' && /^(?:(?:dvhe|dvh1|dvav|dva1|dav1)(?:[./]|$)|(?:dolby[-_ ]?vision|dovi)$)/i.test(tag.trim());
}

function alternateSignal(track?: Stream, codec?: string): string {
  const name = typeof codec === 'string' ? codec.trim().toLowerCase() : '';
  const hevc = /^(hevc|h265|hvc1|hev1)$/.test(name);
  const avc = /^(h264|avc|avc1)$/.test(name);
  if (!hevc && !avc) return '';
  const primary = videoRange(track?.VideoRangeType ?? track?.videoRangeType);
  const secondary = videoRange(track?.VideoRange ?? track?.videoRange);
  const range = !primary || (primary === 'hdr' && secondary.length > 0) ? secondary : primary;
  const rawTransfer = (track?.ColorTransfer ?? track?.colorTrc ?? '').trim().toLowerCase();
  const transfer = /^(pq|st2084|smpte-st-2084)$/.test(rawTransfer) ? 'smpte2084' :
    rawTransfer === 'hlg' ? 'arib-std-b67' : rawTransfer === 'bt.709' ? 'bt709' : rawTransfer;
  // A partial Dolby record can survive even when the server omits the profile.
  if (track?.DOVIProfile != null || track?.DvProfile != null ||
    track?.DOVIBLCompatID != null || track?.DvBlSignalCompatibilityId != null ||
    streamFlag(track?.DOVIPresent) || streamFlag(track?.DOVIRPUPresent) || streamFlag(track?.DOVIELPresent) ||
    streamFlag(track?.DvRpuPresentFlag) || streamFlag(track?.DvElPresentFlag) ||
    streamFlag(track?.RpuPresentFlag) || streamFlag(track?.ElPresentFlag) || (track?.DvVersionMajor ?? 0) > 0 ||
    dolbyRange(primary) || dolbyRange(secondary) ||
    /dolby[ -]?vision|dovi/i.test(track?.VideoDoViTitle ?? '') ||
    dolbyTag(track?.CodecTagString) || dolbyTag(track?.CodecTag) || dolbyTag(track?.codecID) ||
    dolbyTag(track?.codecTagString) || dolbyTag(track?.codecTag)) return '';
  // Reject disagreements before reserving the sole retry slot for a signal.
  if (primary && secondary && primary !== secondary) {
    const samePq = /^hdr10(plus)?$/.test(primary) && /^hdr10(plus)?$/.test(secondary);
    const genericHdr = (primary === 'hdr' || secondary === 'hdr') && primary !== 'sdr' && secondary !== 'sdr';
    if (!samePq && !genericHdr) return '';
  }
  const pq = range === 'hdr10plus' || range === 'hdr10';
  const hlg = range === 'hlg';
  const sdr = range === 'sdr';
  const standard = transfer === 'bt709' || transfer === 'smpte170m';
  if (range === 'hdr' && standard) return '';
  if ((pq || hlg || sdr) && transfer && transfer !== 'unknown' && transfer !== 'unspecified') {
    if ((pq && transfer !== 'smpte2084') || (hlg && transfer !== 'arib-std-b67') ||
      (sdr && !standard)) return '';
  }
  if (hevc) {
    if (range === 'hdr10plus') return 'plus';
    if (hlg || transfer === 'arib-std-b67') return 'hlg';
    if (pq || transfer === 'smpte2084') return 'pq';
    if (sdr || standard) return 'hevc';
  }
  if (avc && (!range || sdr) && (!transfer || standard)) return 'sdr';
  return '';
}

interface Item {
  Id: string; Name: string; MediaType?: string; IsFolder?: boolean; Type?: string;
  UserData?: Playback; PartCount?: number; RunTimeTicks?: number; MediaSources?: Source[];
}
interface Items { Items: Item[]; TotalRecordCount?: number; }
interface User { Id: string; }
interface Login { AccessToken: string; User: User; }
interface Part { key: string; Stream?: Stream[]; }
interface Version { Part: Part[]; videoCodec?: string; container?: string; duration?: number; }
interface PlexItem {
  key: string; title: string; type: string; ratingKey?: string; Media?: Version[];
  viewCount?: number; viewOffset?: number; duration?: number; leafCount?: number; viewedLeafCount?: number;
}
interface Container { Directory?: PlexItem[]; Metadata?: PlexItem[]; totalSize?: number; size?: number; }
interface PlexReply { MediaContainer: Container; }
interface SavedPosition { time: number; duration: number; }
export interface Entry { id: string; reportId?: string; title: string; playable: boolean; watched?: boolean; resumeMs?: number; resumable?: boolean; durationMs?: number; sourceId?: string; canTranscode?: boolean; canDirectPlay?: boolean; }

// Bind the last retry to the original single-part library version. Keep
// authentication in the player's existing headers, including on a proxy.
function plexEncode(key: string): string {
  return '/video/:/transcode/universal/start.m3u8?hasMDE=1&path=%2Flibrary%2Fmetadata%2F' + key +
    '&mediaIndex=0&partIndex=0&protocol=hls&directPlay=0&directStream=0&directStreamAudio=0' +
    '&fastSeek=1&autoAdjustQuality=0&maxVideoBitrate=12000&maxAudioChannels=2' +
    '&X-Plex-Client-Profile-Name=Generic&X-Plex-Client-Profile-Extra=add-transcode-target%28type%3DvideoProfile%26context%3Dstreaming%26protocol%3Dhls%26container%3Dmpegts%26videoCodec%3Dh264%26audioCodec%3Daac%29';
}

function complete(played: boolean, position: number = 0, duration: number = 0): boolean {
  return played && (position <= 0 || (duration > 0 && position >= duration));
}

function checkpoint(position: number = 0, duration: number = 0, unitsPerMs: number = 1): number {
  if (!Number.isSafeInteger(position) || !Number.isSafeInteger(duration) || position <= 0 || position >= duration) return 0;
  return Math.floor(position / unitsPerMs);
}

function plexWatched(item: PlexItem): boolean {
  if (['artist', 'photo', 'photoalbum', 'folder'].includes(item.type)) return false;
  const total = item.leafCount ?? 0;
  const played = total > 0 ? (item.viewedLeafCount ?? 0) >= total : (item.viewCount ?? 0) > 0;
  return complete(played, item.viewOffset, item.duration);
}

function userWatched(row: Item): boolean {
  const data = row.UserData;
  if (!data || ['MusicArtist', 'Photo', 'PhotoAlbum', 'Folder'].includes(row.Type ?? '')) return false;
  if ((data.UnplayedItemCount ?? 0) > 0) return false;
  return complete(data.Played ?? ((data.PlayCount ?? 0) > 0), data.PlaybackPositionTicks, row.RunTimeTicks);
}
export interface Page { entries: Entry[]; more: boolean; }

interface ReportRoute { session: string; source?: string; method: string; }
interface PendingReport { path: string; body?: string; }
export interface LibraryPlan {
  url: string;
  fallback: Alternate[];
  report: (url: string, state: string, time: number, duration: number) => void;
}

export class Library {
  private base: string;
  private plex: boolean;
  private secret: string = '';
  private userId: string = '';
  private alternate: Map<string, Alternate[]> = new Map<string, Alternate[]>();

  private remember(id: string, path: string, signal: string): void {
    if (!signal || path === id) return;
    const choices: Alternate[] = this.alternate.get(id) ?? [];
    if (choices.some((entry: Alternate) => entry.signal === signal || entry.url === path)) return;
    choices.push({ url: path, signal: signal });
    this.alternate.set(id, choices);
  }
  // Zero means this source finished during the current connection.
  private positions: Map<string, SavedPosition> = new Map<string, SavedPosition>();

  private savedPosition(entry: Entry): number | undefined {
    const saved = this.positions.get(entry.id + this.selectedSource(entry));
    if (!saved) return undefined;
    const length = entry.durationMs ?? 0;
    if (length > 0 && (saved.time >= length ||
        (saved.duration > 0 && !sameVideoLength(length, saved.duration, 1000)))) return undefined;
    return saved.time;
  }

  resumePosition(entry: Entry): number {
    if (!entry.resumable) return 0;
    return this.savedPosition(entry) ?? entry.resumeMs ?? 0;
  }

  savePosition(entry: Entry, time: number, duration: number): void {
    if (!entry.resumable || !checkpoint(time, duration)) return;
    const length = entry.durationMs ?? 0;
    if (length > 0 && (time >= length || !sameVideoLength(length, duration, 1000))) return;
    this.positions.set(entry.id + this.selectedSource(entry), { time: time, duration: duration });
  }

  private restorePosition(entry: Entry): void {
    const time = this.savedPosition(entry);
    if (time === 0) {
      entry.watched = true;
      entry.resumeMs = undefined;
    } else if (entry.resumable && time !== undefined && time > 0) {
      entry.watched = false;
      entry.resumeMs = time;
    }
  }

  markComplete(entry: Entry): Entry {
    if (!entry.playable) return entry;
    this.positions.set(entry.id + this.selectedSource(entry), { time: 0, duration: entry.durationMs ?? 0 });
    return { id: entry.id, title: entry.title, playable: true, watched: true, reportId: entry.reportId, sourceId: entry.sourceId, resumable: entry.resumable, durationMs: entry.durationMs,
      canTranscode: entry.canTranscode, canDirectPlay: entry.canDirectPlay };
  }

  private device: string = util.generateRandomUUID();
  private privateRoute?: PrivateRoute;
  constructor(address: string, plex: boolean, privateRoute?: PrivateRoute) {
    const base = address.trim().replace(/\/+$/, '');
    if (!/^https?:\/\/[^\s/?#@]+(\/[^\s?#]*)?$/i.test(base)) throw new Error('Invalid server address');
    this.base = base;
    this.plex = plex;
    this.privateRoute = privateRoute;
  }

  headers(): Record<string, string> {
    const header: Record<string, string> = { 'Accept': 'application/json' };
    if (this.plex) {
      header['X-Plex-Token'] = this.secret;
      header['X-Plex-Client-Identifier'] = this.device;
      header['X-Plex-Product'] = 'Pleazyng';
    } else {
      header['Authorization'] = 'MediaBrowser Client="Pleazyng", Device="HarmonyOS", DeviceId="' +
        this.device + '", Version="1.0"' + (this.secret ? ', Token="' + this.secret + '"' : '');
    }
    return header;
  }

  private reportTail: Promise<void> = Promise.resolve();
  private pendingProgress?: PendingReport;
  private accountVersion: number = 0;

  private enqueueReport(path: string, body: string | undefined, progress: boolean, remove: boolean = false): void {
    if (progress && this.pendingProgress) {
      this.pendingProgress.path = path;
      this.pendingProgress.body = body;
      return;
    }
    const version = this.accountVersion;
    const task: PendingReport = { path: path, body: body };
    this.pendingProgress = progress ? task : undefined;
    this.reportTail = this.reportTail.then(async (): Promise<void> => {
      if (task === this.pendingProgress) this.pendingProgress = undefined;
      if (version !== this.accountVersion) return;
      try { await this.request(task.path, task.body, remove); } catch (_) { /* Keep playback independent of reporting. */ }
    });
  }

  private dvrVersion: number = 0;
  private async request(path: string, body?: string, remove: boolean = false): Promise<string> {
    const request = http.createHttp();
    try {
      const headers = this.headers();
      if (body) headers['Content-Type'] = 'application/json';
      const result = await request.request(this.base + path, {
        method: remove ? http.RequestMethod.DELETE : body ? http.RequestMethod.POST : http.RequestMethod.GET, header: headers,
        extraData: body, expectDataType: http.HttpDataType.STRING, readTimeout: 15000, connectTimeout: 10000,
        usingCache: false, maxLimit: 4194304,
        ...(this.privateRoute ? {
          usingProxy: { host: this.privateRoute.httpHost, port: this.privateRoute.httpPort } as connection.HttpProxy
        } : {})
      });
      if ((path.startsWith('/Sessions/Playing') || remove) && result.responseCode === 204) return '';
      if (path.startsWith('/LiveTv/') && (remove || body !== undefined) &&
        (result.responseCode === 204 || result.responseCode === 201)) return '';
      if (result.responseCode !== 200 || typeof result.result !== 'string') throw new Error('Server request failed');
      return result.result;
    } finally { request.destroy(); }
  }

  invalidateDvr(): void {
    this.dvrVersion++;
  }

  async tvPage(timers: boolean, start: number): Promise<TvPage> {
    if (this.plex || !this.secret || !this.userId || !Number.isInteger(start) || start < 0 || start > 1000000) {
      throw new Error('DVR unavailable');
    }
    const generation = ++this.dvrVersion;
    const path = timers ? 'Timers' : 'Programs?UserId=' + this.userId +
      '&HasAired=false&SortBy=StartDate&SortOrder=Ascending&Limit=40&StartIndex=' + start.toString();
    const result = JSON.parse(await this.request('/LiveTv/' + path)) as TvList;
    if (generation !== this.dvrVersion || !Array.isArray(result.Items)) throw new Error('No guide');
    const from = timers ? start : 0;
    const rows = result.Items.slice(from, from + 40).filter((row: TvRow): boolean => validTvRow(row));
    const more = timers ? result.Items.length > start + 40 :
      result.TotalRecordCount === undefined ? result.Items.length >= 40 : result.TotalRecordCount > start + 40;
    return { rows: rows, more: more };
  }

  async timerChange(row: TvRow, cancel: boolean): Promise<TimerChange> {
    if (this.plex || !this.secret || !validTvRow(row) || (!cancel && (row.TimerId || row.SeriesTimerId))) {
      throw new Error('Invalid recording');
    }
    const generation = ++this.dvrVersion;
    const id = row.Id;
    let plan = '';
    let title = (cancel ? 'Cancel recording of ' : 'Record ') + row.Name + ' on ' +
      (row.ChannelName || row.ChannelId) + ' at ' + new Date(row.StartDate).toLocaleString();
    if (!cancel) {
      plan = await this.request('/LiveTv/Timers/Defaults?ProgramId=' + id);
      const timer = JSON.parse(plan) as TvDefaults;
      if (generation !== this.dvrVersion || timer.ProgramId !== id || timer.ChannelId !== row.ChannelId ||
        Date.parse(timer.StartDate) !== Date.parse(row.StartDate) ||
        !(Date.parse(timer.EndDate) > Date.parse(timer.StartDate))) throw new Error('Guide changed');
      title += ' until ' + new Date(timer.EndDate).toLocaleString();
    }
    return { title: title + '?', commit: async (): Promise<void> => {
      if (generation !== this.dvrVersion) throw new Error('Stale confirmation');
      this.invalidateDvr();
      if (cancel) await this.request('/LiveTv/Timers/' + id, undefined, true);
      else await this.request('/LiveTv/Timers', plan);
    } };
  }

  async login(user: string, credential: string): Promise<void> {
    this.invalidateDvr();
    this.accountVersion++;
    this.pendingProgress = undefined;
    this.positions.clear();
    if (this.plex) { this.secret = credential; return; }
    const data = JSON.parse(await this.request('/Users/AuthenticateByName',
      JSON.stringify({ Username: user, Pw: credential }))) as Login;
    if (!data.User?.Id || !data.AccessToken || /["\r\n]/.test(data.AccessToken)) throw new Error('Sign in failed');
    this.userId = encodeURIComponent(data.User.Id);
    this.secret = data.AccessToken;
  }

  async browse(parent: string, start: number): Promise<Page> {
    const size = 60;
    if (this.plex) {
      const path = parent || '/library/sections';
      const data = (JSON.parse(await this.request(path + '?X-Plex-Container-Start=' + start +
        '&X-Plex-Container-Size=' + size)) as PlexReply).MediaContainer;
      const nodes = data.Metadata ?? data.Directory ?? [];
      const entries: Entry[] = [];
      for (let node of nodes) {
        if (!parent && /^\d+$/.test(node.key)) {
          entries.push({ id: '/library/sections/' + node.key + '/all', title: node.title, playable: false });
        } else if (node.Media?.length && node.Media[0].Part?.length) {
          const part = node.Media[0].Part[0].key;
          const duration = node.Media[0].duration ?? node.duration ?? 0;
          this.alternate.delete(part);
          if (!/^\/library\/parts\/\d+\/\d+\/[^/?#\\]+$/.test(part) ||
              /\/(?:\.|%2e){1,2}$/i.test(part)) continue;
          if (node.Media[0].Part.length === 1 && ['movie', 'episode', 'clip'].includes(node.type) &&
              node.ratingKey && /^[1-9]\d{0,18}$/.test(node.ratingKey)) {
            this.remember(part, plexEncode(node.ratingKey), 'encode');
          }
          if (duration > 0 && node.Media[0].Part.length === 1) {
            for (let version of node.Media) {
              const length = version.duration ?? 0;
              if (!version || version.Part?.length !== 1 || version.container !== 'mp4' ||
                  !sameVideoLength(duration, length, 1000)) continue;
              const key = version.Part[0].key;
              if (!/^\/library\/parts\/\d+\/\d+\/[\w-]+\.mp4$/i.test(key)) continue;
              const track = playbackVideo(version.Part[0].Stream, true);
              const codec = typeof track?.codec === 'string' && !track.codec.trim()
                ? version.videoCodec : track?.codec ?? version.videoCodec;
              this.remember(part, key, alternateSignal(track, codec));
            }
          }
          const entry: Entry = { id: part, title: node.title, playable: true, watched: plexWatched(node) };
          if (node.Media[0].Part.length === 1 && ['movie', 'episode', 'clip'].includes(node.type)) {
            entry.resumable = true;
            if (node.ratingKey && /^[1-9]\d{0,18}$/.test(node.ratingKey)) entry.reportId = node.ratingKey;
            entry.durationMs = duration;
            const position = node.duration && !sameVideoLength(node.duration, duration, 1000)
              ? 0 : checkpoint(node.viewOffset, duration);
            if (!entry.watched && position > 0) entry.resumeMs = position;
          }
          this.restorePosition(entry);
          entries.push(entry);
        } else if (node.ratingKey && /^\d+$/.test(node.ratingKey)) {
          entries.push({ id: '/library/metadata/' + node.ratingKey + '/children', title: node.title, playable: false, watched: plexWatched(node) });
        }
      }
      return { entries: entries, more: nodes.length >= size && start + nodes.length < (data.totalSize ?? 0) };
    }
    const prefix = '/Users/' + this.userId;
    const data = JSON.parse(await this.request(!parent ? prefix + '/Views' :
      prefix + '/Items?Fields=MediaSources,MediaStreams&ParentId=' + encodeURIComponent(parent) + '&SortBy=SortName&StartIndex=' + start +
      '&Limit=' + size)) as Items;
    const entries: Entry[] = [];
    for (let row of data.Items) {
      if (row.IsFolder || !parent) entries.push({ id: row.Id, title: row.Name, playable: false, watched: !!parent && userWatched(row) });
      else if (row.MediaType === 'Video' || row.MediaType === 'Audio') {
        const path = (row.MediaType === 'Audio' ? '/Audio/' : '/Videos/') + encodeURIComponent(row.Id) + '/stream?static=true';
        this.alternate.delete(path);
        if (row.MediaType === 'Video' && (row.PartCount ?? 1) <= 1 && row.MediaSources && row.MediaSources.length > 1 && row.MediaSources[0]) {
          const first = row.MediaSources[0];
          const duration = first.RunTimeTicks ?? row.RunTimeTicks ?? 0;
          for (const copy of row.MediaSources.slice(1)) {
            if (!copy || (copy.SupportsDirectPlay !== undefined && copy.SupportsDirectPlay !== null && !streamFlag(copy.SupportsDirectPlay))) continue;
            const length = copy.RunTimeTicks ?? 0;
            if (typeof copy.Id !== 'string' || !copy.Id || !/^[\w-]+$/.test(copy.Id) || copy.Id === first.Id || copy.Container !== 'mp4' ||
                !sameVideoLength(duration, length, 10000000)) continue;
            const track = playbackVideo(copy.MediaStreams, false);
            this.remember(path, path + '&MediaSourceId=' + copy.Id, alternateSignal(track, track?.Codec));
          }
        }
        const entry: Entry = { id: path, title: row.Name, playable: true, watched: userWatched(row) };
        if (row.MediaType === 'Video' && (row.PartCount ?? 1) === 1) {
          entry.resumable = true;
          if (/^[\w-]+$/.test(row.Id)) entry.reportId = row.Id;
          const length = row.MediaSources?.[0]?.RunTimeTicks ?? row.RunTimeTicks ?? 0;
          entry.durationMs = Math.round(length / 10000);
          const position = row.RunTimeTicks && !sameVideoLength(row.RunTimeTicks, length, 10000000)
            ? 0 : checkpoint(row.UserData?.PlaybackPositionTicks, length, 10000);
          if (!entry.watched && position > 0) entry.resumeMs = position;
        }
        const original = row.MediaSources?.[0]?.Id;
        const direct = row.MediaSources?.[0]?.SupportsDirectPlay;
        if (row.MediaType === 'Video' && direct !== undefined && direct !== null) entry.canDirectPlay = streamFlag(direct);
        const transcode = row.MediaSources?.[0]?.SupportsTranscoding;
        if (transcode !== undefined && transcode !== null) entry.canTranscode = streamFlag(transcode);
        if (row.MediaType === 'Video' && original) {
          if (typeof original === 'string' && /^[\x21-\x7e]{1,128}$/.test(original)) entry.sourceId = original;
          else { entry.canDirectPlay = false; entry.canTranscode = false; }
        }
        this.restorePosition(entry);
        entries.push(entry);
      }
    }
    return { entries: entries, more: !!parent && start + size < (data.TotalRecordCount ?? 0) };
  }

  fallbackUrls(entry: Entry): Alternate[] {
    const result: Alternate[] = [];
    const choices: Alternate[] = this.alternate.get(entry.id) ?? [];
    for (const signal of ['plus', 'pq', 'hlg', 'sdr', 'hevc']) {
      const copy = choices.find((item: Alternate) => item.signal === signal);
      if (copy) result.push({ url: this.routeUrl(copy.url), signal: signal });
    }
    if (this.plex) {
      const encode = choices.find((item: Alternate) => item.signal === 'encode');
      if (encode) result.push({ url: this.routeUrl(encode.url + '&session=' + util.generateRandomUUID()), signal: 'encode' });
    }
    if (!this.plex && entry.canTranscode !== false && /^\/Videos\/[\w-]+\/stream\?static=true$/.test(entry.id)) {
      const path = entry.id.split('/stream?')[0] + '/master.m3u8?VideoCodec=h264&AudioCodec=aac' +
        '&AllowVideoStreamCopy=false&AllowAudioStreamCopy=false&VideoBitrate=12000000&DeviceId=' + this.device + this.selectedSource(entry);
      result.push({ url: this.routeUrl(path), signal: 'encode' });
    }
    return result;
  }

  playbackPlan(entry: Entry): LibraryPlan {
    const id = entry.reportId;
    const version = this.accountVersion;
    const routes = new Map<string, ReportRoute>();
    const bind = (url: string, method: string): string => {
      if (!url || !id) return url;
      // Plex already assigned the session when constructing the fallback.
      const matchSession = /[?&]session=([a-zA-Z0-9-]+)(?:&|$)/.exec(url);
      const session = this.plex ? (matchSession ? matchSession[1] : '') : util.generateRandomUUID();
      const match = /[?&]MediaSourceId=([^&]+)/.exec(url);
      const source = match ? decodeURIComponent(match[1]) : undefined;
      const bound = this.plex ? url : url + '&PlaySessionId=' + session +
        (method === 'DirectPlay' ? '&DeviceId=' + this.device : '');
      routes.set(bound, { session: session, source: source, method: method });
      return bound;
    };
    const url = bind(this.mediaUrl(entry), 'DirectPlay');
    const fallback = this.fallbackUrls(entry);
    for (const copy of fallback) copy.url = bind(copy.url, copy.signal === 'encode' ? 'Transcode' : 'DirectPlay');
    let active = '';
    let last = 0;
    let paused = false;
    const update = (address: string, state: string, time: number, duration: number): void => {
      const route = routes.get(address);
      if (!route || !id || version !== this.accountVersion || !Number.isSafeInteger(time) || time < 0 ||
          !Number.isSafeInteger(duration) || duration <= 0 || !Number.isSafeInteger(duration * 10000)) return;
      const start = !active;
      if (start ? state !== 'playing' : active !== address) return;
      const stop = state === 'stopped' || state === 'completed';
      const now = Date.now();
      if (!start && !stop && paused === (state === 'paused') && now - last < 10000) return;
      last = now;
      active = stop ? '' : address;
      paused = state === 'paused';
      const position = state === 'completed' ? duration : Math.min(time, duration);
      if (this.plex) {
        this.enqueueReport('/:/timeline?ratingKey=' + id + '&key=%2Flibrary%2Fmetadata%2F' + id +
          '&time=' + position + '&duration=' + duration + '&state=' + (stop ? 'stopped' : state), undefined, !start && !stop);
      } else {
        const body = JSON.stringify({ ItemId: id, MediaSourceId: route.source, PlaySessionId: route.session,
          PositionTicks: position * 10000, IsPaused: paused, CanSeek: true, PlayMethod: route.method });
        this.enqueueReport('/Sessions/Playing' + (stop ? '/Stopped' : start ? '' : '/Progress'), body, !start && !stop);
      }
    };
    const report = (address: string, state: string, time: number, duration: number): void => {
      const route = routes.get(address);
      if (!route || version !== this.accountVersion) return;
      update(address, state, time, duration);
      // Failed preparation can leave an encoder running without a duration
      // or a playing event. Only the attempted conversion owns this cleanup.
      if (route.method !== 'Transcode' || (state !== 'stopped' && state !== 'completed')) return;
      routes.delete(address);
      if (active === address) active = '';
      if (!route.session) return;
      if (this.plex) {
        this.enqueueReport('/video/:/transcode/universal/stop?session=' + encodeURIComponent(route.session),
          undefined, false);
      } else {
        this.enqueueReport('/Videos/ActiveEncodings?deviceId=' + encodeURIComponent(this.device) +
          '&playSessionId=' + encodeURIComponent(route.session), undefined, false, true);
      }
    };
    return { url: url, fallback: fallback, report: report };
  }

  private selectedSource(entry: Entry): string {
    return !this.plex && entry.sourceId ? '&MediaSourceId=' + encodeURIComponent(entry.sourceId) : '';
  }

  mediaUrl(entry: Entry): string {
    return entry.canDirectPlay === false ? '' : this.routeUrl(entry.id + this.selectedSource(entry));
  }

  private routeUrl(path: string): string {
    const address = new URL(this.base + path);
    if (!this.privateRoute) return address.href;
    return this.privateRoute.proxy + address.pathname.replace(/^\/+/, '') + address.search;
  }
}
