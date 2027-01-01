// Keep credentials in this WebView session. Never display authenticated URLs.
import { libraryPlayback, reportQueue } from "./playback-session.js";
import { createDvr, setupDvr } from "./dvr.js";
import { parsePrivateProfile } from "./private-profile.js";
export const demoServer = "https://demo.jellyfin.org/stable";
const pageSize = 40;
const maxOpenSubsonicResponseBytes = 8 * 1024 * 1024;

async function openSubsonicJson(response) {
  const advertised = Number(response.headers.get("content-length"));
  if (Number.isFinite(advertised) && advertised > maxOpenSubsonicResponseBytes) throw new Error("Music response too large");
  const reader = response.body?.getReader();
  if (!reader) throw new Error("Missing music response");
  const decoder = new TextDecoder();
  let size = 0, body = "";
  try {
    for (;;) {
      const {value, done} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > maxOpenSubsonicResponseBytes) throw new Error("Music response too large");
      body += decoder.decode(value, {stream:true});
    }
    return JSON.parse(body + decoder.decode());
  } finally {
    await reader.cancel().catch(() => {});
  }
}

function streamFlag(flag) {
  return flag === true || flag === 1 || (typeof flag === "string" && /^(1|true)$/i.test(flag.trim()));
}

// Keep the one-second ceiling for movies, but never treat a second
// as negligible for a short clip. Both lengths must be in the same units.
function sameVideoLength(original, candidate, second) {
  return Number.isSafeInteger(original) && Number.isSafeInteger(candidate) && original > 0 && candidate > 0 &&
    Math.abs(original - candidate) <= Math.min(second, Math.min(original, candidate) / 50);
}

function playbackVideo(streams, plex) {
  let best;
  let rank = 0;
  if (!Array.isArray(streams)) return undefined;
  for (const track of streams) {
    if (!track) continue;
    if (plex ? Number(track.streamType) !== 1 : track.Type !== "Video" || streamFlag(track.IsExternal)) continue;
    const priority = plex && streamFlag(track.selected) ? 3 : streamFlag(plex ? track.default : track.IsDefault) ? 2 : 1;
    if (priority > rank) {
      rank = priority;
      best = track;
    }
  }
  return best;
}

function videoRange(value) {
  const label = typeof value === "string" ? value.trim().toLowerCase() : "";
  if (label === "hdr 10") return "hdr10";
  if (label === "hdr10+" || label === "hdr 10+") return "hdr10plus";
  return label === "unknown" || label === "unspecified" ? "" : label;
}

function dolbyRange(value) {
  return typeof value === "string" && /^(?:dovi|dolby[-_ ]?vision)/i.test(value.trim());
}

function dolbyTag(tag) {
  return typeof tag === "string" && /^(?:(?:dvhe|dvh1|dvav|dva1|dav1)(?:[./]|$)|(?:dolby[-_ ]?vision|dovi)$)/i.test(tag.trim());
}

// Keep one same-cut candidate per signal. A WebView's HDR media query
// permits a trial only. Unsupported decoders can still reject the source.
function alternateSignal(track, codec) {
  const name = typeof codec === "string" ? codec.trim().toLowerCase() : "";
  const hevc = /^(hevc|h265|hvc1|hev1)$/.test(name);
  const avc = /^(h264|avc|avc1)$/.test(name);
  if (!hevc && !avc) return null;
  const primary = videoRange(track?.VideoRangeType ?? track?.videoRangeType);
  const secondary = videoRange(track?.VideoRange ?? track?.videoRange);
  const range = !primary || (primary === "hdr" && secondary.length > 0) ? secondary : primary;
  const rawTransfer = String(track?.ColorTransfer ?? track?.colorTrc ?? "").trim().toLowerCase();
  const transfer = /^(pq|st2084|smpte-st-2084)$/.test(rawTransfer) ? "smpte2084" :
    rawTransfer === "hlg" ? "arib-std-b67" : rawTransfer === "bt.709" ? "bt709" : rawTransfer;
  // A partial Dolby record can survive even when the server omits the profile.
  if (track?.DOVIProfile != null || track?.DvProfile != null ||
    track?.DOVIBLCompatID != null || track?.DvBlSignalCompatibilityId != null ||
    streamFlag(track?.DOVIPresent) || streamFlag(track?.DOVIRPUPresent) || streamFlag(track?.DOVIELPresent) ||
    streamFlag(track?.DvRpuPresentFlag) || streamFlag(track?.DvElPresentFlag) ||
    streamFlag(track?.RpuPresentFlag) || streamFlag(track?.ElPresentFlag) || (track?.DvVersionMajor ?? 0) > 0 ||
    dolbyRange(primary) || dolbyRange(secondary) ||
    /dolby[ -]?vision|dovi/i.test(track?.VideoDoViTitle ?? "") ||
    dolbyTag(track?.CodecTagString) || dolbyTag(track?.CodecTag) || dolbyTag(track?.codecID) ||
    dolbyTag(track?.codecTagString) || dolbyTag(track?.codecTag)) return null;
  // Reject disagreements before reserving the sole retry slot for a signal.
  if (primary && secondary && primary !== secondary) {
    const samePq = /^hdr10(plus)?$/.test(primary) && /^hdr10(plus)?$/.test(secondary);
    const genericHdr = (primary === "hdr" || secondary === "hdr") && primary !== "sdr" && secondary !== "sdr";
    if (!samePq && !genericHdr) return null;
  }
  const pq = range === "hdr10plus" || range === "hdr10";
  const hlg = range === "hlg";
  const sdr = range === "sdr";
  const standard = transfer === "bt709" || transfer === "smpte170m";
  if (range === "hdr" && standard) return null;
  if ((pq || hlg || sdr) && transfer && transfer !== "unknown" && transfer !== "unspecified") {
    if ((pq && transfer !== "smpte2084") || (hlg && transfer !== "arib-std-b67") ||
      (sdr && !standard)) return null;
  }
  if (hevc) {
    if (range === "hdr10plus") return "plus";
    if (hlg || transfer === "arib-std-b67") return "hlg";
    if (pq || transfer === "smpte2084") return "pq";
    if (sdr || standard) return "hevc";
  }
  if (avc && (!range || sdr) && (!transfer || standard)) return "sdr";
  return null;
}

// A single-part Plex movie can still play when no direct copy decodes.
// The server owns the actual tone map. Never expose a remote URL as path.
function plexEncode(key, device) {
  return "/video/:/transcode/universal/start.m3u8?hasMDE=1&path=%2Flibrary%2Fmetadata%2F" + key +
    "&mediaIndex=0&partIndex=0&protocol=hls&directPlay=0&directStream=0&directStreamAudio=0" +
    "&fastSeek=1&autoAdjustQuality=0&maxVideoBitrate=12000&maxAudioChannels=2" +
    "&X-Plex-Client-Profile-Name=Generic&X-Plex-Client-Profile-Extra=add-transcode-target%28type%3DvideoProfile%26context%3Dstreaming%26protocol%3Dhls%26container%3Dmpegts%26videoCodec%3Dh264%26audioCodec%3Daac%29" +
    "&X-Plex-Product=Pleazyng&X-Plex-Client-Identifier=" + device;
}

export async function connect(provider, address, username, password, privateProxy = "") {
  const url = new URL(address.trim());
  if (!new Set(["http:", "https:"]).has(url.protocol) || url.username || url.password || /[?#]/.test(url.href) ||
      (url.protocol === "http:" && !privateProxy))
    throw new Error("Invalid server");
  const serverPath = url.pathname.replace(/\/+$/, "");
  let base = url.href.replace(/\/+$/, "");
  if (privateProxy) {
    const route = new URL(privateProxy);
    if (route.protocol !== "http:" || route.hostname !== "127.0.0.1" ||
        route.username || route.password || route.search || route.hash ||
        !/^\/[A-Za-z0-9_-]{20,80}\/$/.test(route.pathname))
      throw new Error("Invalid private route");
    // Every API and media request uses this loopback capability. There is no
    // direct-network fallback if the native tunnel stops or rejects a request.
    base = route.href.replace(/\/$/, "") + serverPath;
  }
  const plex = provider === "Plex";
  const openSubsonic = provider === "OpenSubsonic";
  const randomId = () => Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, "0")).join("");
  const device = randomId();
  const headers = { Accept: "application/json" };
  const options = { headers, redirect: "error", credentials: "omit", cache: "no-store" };
  async function request(path, method = "GET", body) {
    const response = await fetch(base + path, {
      ...options, method, body, signal: AbortSignal.timeout(15000),
    });
    if (!response.ok) throw new Error("Server request failed");
    return response;
  }

  let token, user;
  if (openSubsonic) {
    token = password.trim();
    if (!token || token.length > 1800) throw new Error("Missing or oversized OpenSubsonic API key");
    const params = new URLSearchParams({apiKey:token, v:"1.16.1", c:"Pleazyng-Vega", f:"json"});
    const response = await request("/rest/ping.view?" + params.toString());
    const envelope = (await openSubsonicJson(response))["subsonic-response"];
    if (envelope?.status !== "ok") throw new Error("OpenSubsonic authentication failed");
  } else if (plex) {
    token = password.trim();
    if (!token) throw new Error("Missing Plex token");
    headers["X-Plex-Token"] = token;
    headers["X-Plex-Client-Identifier"] = device;
    headers["X-Plex-Product"] = "Pleazyng";
  } else {
    if (!["Jellyfin", "Emby"].includes(provider) || !username.trim()) throw new Error("Invalid account");
    const auth = provider === "Emby" ? "X-Emby-Authorization" : "Authorization";
    headers[auth] = 'MediaBrowser Client="Pleazyng", Device="Vega", DeviceId="' + device + '", Version="3.0.61"';
    headers["Content-Type"] = "application/json";
    const res = await request("/Users/AuthenticateByName", "POST", JSON.stringify({Username: username.trim(), Pw: password}));
    const data = await res.json();
    token = data.AccessToken;
    user = data.User?.Id;
    if (!/^[\w-]+$/.test(user || "") || !/^[\w.-]+$/.test(token || "")) throw new Error("Invalid session");
    headers[auth] += ', Token="' + token + '"';
    if (provider === "Emby") headers["X-Emby-Token"] = token;
  }

  // Keep local finishes scoped to this connection. Server titles and stream
  // URLs stay unchanged, even when a title starts with a check of its own.
  // A zero checkpoint denotes completion. Keys exclude the connection token.
  const checkpoints = new Map();
  const sourceLengths = new WeakMap();
  function checkpoint(row) {
    const saved = checkpoints.get(row.path);
    const length = sourceLengths.get(row);
    if (!saved || (length > 0 && saved.duration > 0 &&
        !sameVideoLength(length, saved.duration, 1000))) return undefined;
    if (length > 0 && saved.seconds * 1000 >= length) return undefined;
    return saved.seconds;
  }
  const recovery = new WeakMap();
  const videoIds = new WeakMap();
  const reports = reportQueue(request);
  const refused = new WeakSet();
  function remember(row, signal, path) {
    if (!signal) return;
    const choices = recovery.get(row) ?? new Map();
    if (!choices.has(signal) && !Array.from(choices.values()).includes(path)) choices.set(signal, path);
    recovery.set(row, choices);
  }
  function fallbacks(row, hdr = false) {
    if (!token) return [];
    const order = hdr ? ["plus", "pq", "hlg", "sdr", "hevc", "encode"] : ["sdr", "hevc", "encode"];
    return order.flatMap(signal => {
      const path = recovery.get(row)?.get(signal);
      if (!path) return [];
      const auth = plex && signal === "encode" ? "&session=" + randomId() + "&X-Plex-Token=" : "";
      return [base + path + auth + encodeURIComponent(token)];
    });
  }
  // HTML video cannot set custom headers. Bind playback to the selected server.
  function stream(item) {
    if (!token || !/^\/(Videos|library\/parts)\//.test(item.path)) throw new Error("Invalid video");
    return refused.has(item) ? null : base + item.path + encodeURIComponent(token);
  }
  function video(title, path, played, position, duration, singlePart, sourceDuration) {
    const resuming = position > 0 && !(duration > 0 && position >= duration);
    const row = {title, path, watched: played && !resuming};
    const units = plex ? 1000 : 10000000;
    const length = sourceDuration ?? duration;
    if (singlePart) sourceLengths.set(row, Number.isSafeInteger(length) ? Math.round(length / (units / 1000)) : 0);
    const local = checkpoint(row);
    if (local === 0) row.watched = true;
    else if (singlePart && local > 0) {
      row.watched = false;
      row.resumeSeconds = local;
    } else if (singlePart && !row.watched && Number.isSafeInteger(position) && Number.isSafeInteger(length) &&
        position > 0 && position < length && (!(duration > 0) || sameVideoLength(duration, length, units))) {
      row.resumeSeconds = position / units;
    }
    return row;
  }
  const tracks = new WeakMap();
  const musicTrackIds = new WeakMap();
  const musicStarIds = new WeakMap();
  let artistCache;
  const validSonicId = value => typeof value === "string" && value.length > 0 && value.length <= 2048 && !/[\u0000-\u001f\u007f]/.test(value);
  function sonicRows(rows, kind, artist = "") {
    if (!Array.isArray(rows)) rows = rows ? [rows] : [];
    return rows.slice(0, pageSize).flatMap(row => {
      if (!validSonicId(row?.id)) return [];
      const title = typeof row.name === "string" ? row.name.trim() : typeof row.title === "string" ? row.title.trim() : "";
      if (!title) return [];
      const item = {kind, ...(kind === "track" ? {} : {id:row.id}), title};
      const credit = typeof row.artist === "string" ? row.artist.trim() : artist;
      if (credit && kind === "track") item.title = credit + " — " + title;
      if (kind === "track") {
        const stream = new URLSearchParams({v:"1.16.1", c:"Pleazyng-Vega", id:row.id, format:"mp3"});
        tracks.set(item, "/rest/stream.view?" + stream.toString() + "&apiKey=");
        if (openSubsonic) musicTrackIds.set(item, row.id);
      }
      if (openSubsonic && ["track", "album", "artist"].includes(kind)) {
        musicStarIds.set(item, {id:row.id, kind});
        item.starred = typeof row.starred === "string" ? row.starred.length > 0 : row.starred === true || (Number.isFinite(row.starred) && row.starred > 0);
      }
      return [item];
    });
  }
  async function music(start = 0, query = "", mode = "search", target = "") {
    if (!token || !Number.isSafeInteger(start) || start < 0) throw new Error("Invalid music session");
    if (openSubsonic) {
      const params = (values = {}) => new URLSearchParams({apiKey:token, v:"1.16.1", c:"Pleazyng-Vega", f:"json", ...values});
      const call = async (method, values = {}) => {
        const data = await openSubsonicJson(await request("/rest/" + method + ".view?" + params(values).toString()));
        const envelope = data?.["subsonic-response"];
        if (envelope?.status !== "ok") throw new Error("OpenSubsonic music request failed");
        if (!token) throw new Error("Music session closed");
        return envelope;
      };
      if (mode === "search") {
        const term = query.trim();
        if (!term) return {items:[], more:false, queryRequired:true};
        if (term.length > 200) throw new Error("Music search is too long");
        const envelope = await call("search3", {
          query:term, songCount:String(pageSize), songOffset:String(start), artistCount:"0", albumCount:"0",
        });
        const rows = envelope.searchResult3?.song;
        return {items:sonicRows(rows, "track"), more:(Array.isArray(rows) ? rows.length : rows ? 1 : 0) === pageSize};
      }
      if (mode === "artists") {
        if (!artistCache) {
          const envelope = await call("getArtists");
          const groups = envelope.artists?.index;
          const rows = Array.isArray(groups) ? groups.flatMap(group => Array.isArray(group?.artist) ? group.artist : group?.artist ? [group.artist] : []) : [];
          artistCache = rows.filter(row => validSonicId(row?.id) && typeof row.name === "string" && row.name.trim());
        }
        const rows = artistCache.slice(start, start + pageSize);
        return {items:sonicRows(rows, "artist"), more:start + pageSize < artistCache.length};
      }
      if (mode === "albums" || mode === "recent" || mode === "frequent") {
        const type = mode === "recent" ? "newest" : mode === "frequent" ? "frequent" : "alphabeticalByName";
        const values = {type, size:String(pageSize), offset:String(start)};
        const envelope = await call("getAlbumList2", values);
        const rows = envelope.albumList2?.album;
        const count = Array.isArray(rows) ? rows.length : rows ? 1 : 0;
        return {items:sonicRows(rows, "album"), more:count === pageSize};
      }
      if (mode === "starredTracks" || mode === "starredAlbums" || mode === "starredArtists") {
        const envelope = await call("getStarred2");
        const starred = envelope.starred2 || {};
        const key = mode === "starredTracks" ? "song" : mode === "starredAlbums" ? "album" : "artist";
        const kind = mode === "starredTracks" ? "track" : mode === "starredAlbums" ? "album" : "artist";
        const rows = Array.isArray(starred[key]) ? starred[key] : starred[key] ? [starred[key]] : [];
        return {items:sonicRows(rows.slice(start, start + pageSize), kind), more:start + pageSize < rows.length};
      }
      if (mode === "playlists") {
        const envelope = await call("getPlaylists");
        const rows = Array.isArray(envelope.playlists?.playlist)
          ? envelope.playlists.playlist : envelope.playlists?.playlist ? [envelope.playlists.playlist] : [];
        return {items:sonicRows(rows.slice(start, start + pageSize), "playlist"), more:start + pageSize < rows.length};
      }
      if (!validSonicId(target)) throw new Error("Invalid OpenSubsonic browse target");
      if (mode === "artist") {
        const envelope = await call("getArtist", {id:target});
        const artist = envelope.artist;
        if (!artist || artist.id !== target) throw new Error("OpenSubsonic returned a different artist");
        const rows = Array.isArray(artist.album) ? artist.album : artist.album ? [artist.album] : [];
        const items = sonicRows(rows.slice(start, start + pageSize), "album", artist.name || "");
        return {items, more:start + pageSize < rows.length};
      }
      if (mode === "album") {
        const envelope = await call("getAlbum", {id:target});
        const album = envelope.album;
        if (!album || album.id !== target) throw new Error("OpenSubsonic returned a different album");
        const rows = Array.isArray(album.song) ? album.song : album.song ? [album.song] : [];
        const items = sonicRows(rows.slice(start, start + pageSize), "track", album.artist || "");
        return {items, more:start + pageSize < rows.length};
      }
      if (mode === "playlist") {
        const envelope = await call("getPlaylist", {id:target});
        const playlist = envelope.playlist;
        if (!playlist || playlist.id !== target) throw new Error("OpenSubsonic returned a different playlist");
        const rows = Array.isArray(playlist.entry) ? playlist.entry : playlist.entry ? [playlist.entry] : [];
        const items = sonicRows(rows.slice(start, start + pageSize), "track");
        return {items, more:start + pageSize < rows.length};
      }
      throw new Error("Unsupported OpenSubsonic music view");
    }
    const path = plex
      ? "/library/all?type=10&X-Plex-Container-Start=" + start + "&X-Plex-Container-Size=" + pageSize
      : "/Items?userId=" + user + "&Recursive=true&IncludeItemTypes=Audio&SortBy=SortName&Limit=" + pageSize + "&StartIndex=" + start;
    const data = await (await request(path)).json();
    const rows = plex ? data.MediaContainer?.Metadata : data.Items;
    const total = plex ? data.MediaContainer?.totalSize : data.TotalRecordCount;
    const items = [];
    if (!token) throw new Error("Music session closed");
    for (const row of Array.isArray(rows) ? rows.slice(0, pageSize) : []) {
      const title = plex ? row?.title : row?.Name;
      const artist = plex ? row?.grandparentTitle : row?.AlbumArtist;
      if (typeof title !== "string" || !title.trim()) continue;
      let path;
      if (plex) {
        if (row.type !== "track" || !Array.isArray(row.Media)) continue;
        const key = row.Media.map(m => m?.Part?.length === 1 && m.Part[0]?.key)
          .find(key => typeof key === "string" && /^\/library\/parts\/\d+\/\d+\/file\.(mp3|m4a|flac|ogg|wav)$/i.test(key));
        if (!key) continue;
        path = key + "?X-Plex-Token=";
      } else {
        if (row.Type !== "Audio" || typeof row.Id !== "string" || !/^[\w-]{1,64}$/.test(row.Id)) continue;
        path = "/Audio/" + row.Id + "/stream.mp3?AudioCodec=mp3&AudioBitRate=320000&api_key=";
      }
      const item = {title: typeof artist === "string" && artist.trim() ? artist + " — " + title : title};
      tracks.set(item, path);
      items.push(item);
    }
    return {items, more: total == null ? rows?.length === pageSize : start + pageSize < total};
  }
  async function videos(start = 0) {
    if (openSubsonic) throw new Error("OpenSubsonic is a music-only connection");
    const items = [];
    if (plex) {
      const res = await request("/library/all?type=1,4&X-Plex-Container-Start=" + start + "&X-Plex-Container-Size=" + pageSize);
      const {Metadata = [], totalSize} = (await res.json()).MediaContainer;
      for (const item of Metadata) {
        const part = item.Media?.[0]?.Part?.[0]?.key;
        const valid = path => /^\/library\/parts\/\d+\/\d+\/[^/?#\\]+$/.test(path) &&
          !/^(?:\.|%2e){1,2}$/i.test(path.split("/").pop());
        if (!valid(part)) continue;
        const row = video(item.title, part + "?X-Plex-Token=", Number(item.viewCount) > 0,
          item.viewOffset, item.duration, item.Media[0].Part.length === 1, item.Media[0].duration);
        items.push(row);
        // A different encode of the same item, never the next file of a stack.
        const duration = item.Media[0].duration ?? item.duration;
        if (item.Media[0].Part.length !== 1) continue;
        if (["movie", "episode", "clip"].includes(item.type) && typeof item.ratingKey === "string" &&
            /^[1-9]\d{0,18}$/.test(item.ratingKey)) {
          videoIds.set(row, item.ratingKey);
          remember(row, "encode", plexEncode(item.ratingKey, device));
        }
        if (!(duration > 0)) continue;
        for (const m of item.Media.slice(1)) {
          const key = m?.Part?.[0]?.key;
          if (m?.Part?.length !== 1 || !valid(key) || key === part || m.container !== "mp4" ||
              !sameVideoLength(duration, m.duration, 1000)) continue;
          const track = playbackVideo(m.Part[0].Stream, true);
          const codec = typeof track?.codec === "string" && !track.codec.trim()
            ? m.videoCodec : track?.codec ?? m.videoCodec;
          remember(row, alternateSignal(track, codec), key + "?X-Plex-Token=");
        }
      }
      return {items, more: totalSize == null ? Metadata.length === pageSize : start + pageSize < totalSize};
    }
    const path = provider === "Emby" ? "/Users/" + user + "/Items?" : "/Items?UserId=" + user + "&";
    const res = await request(path + "Recursive=true&IncludeItemTypes=Movie,Episode,Video&Fields=MediaSources,MediaStreams&SortBy=SortName&StartIndex=" + start + "&Limit=" + pageSize);
    const {Items, TotalRecordCount} = await res.json();
    for (const item of Items) {
      if (!/^[\w-]+$/.test(item.Id || "")) continue;
      const data = item.UserData;
      const sources = Array.isArray(item.MediaSources) ? item.MediaSources : [];
      const original = sources[0]?.Id;
      const selected = typeof original === "string" && /^[\x21-\x7e]{1,128}$/.test(original)
        ? "&MediaSourceId=" + encodeURIComponent(original) : "";
      items.push(video([item.SeriesName, item.Name].filter(Boolean).join(" · "),
        "/Videos/" + item.Id + "/stream?Static=true" + selected + "&api_key=",
        data?.Played ?? (data?.PlayCount > 0), data?.PlaybackPositionTicks, item.RunTimeTicks,
        (item.PartCount ?? 1) === 1, sources[0]?.RunTimeTicks));
      if ((item.PartCount ?? 1) === 1) videoIds.set(items.at(-1), item.Id);
      const direct = sources[0]?.SupportsDirectPlay;
      const invalidSource = original != null && original !== "" && !selected;
      if (invalidSource || (direct != null && !streamFlag(direct))) refused.add(items.at(-1));
      const duration = sources[0]?.RunTimeTicks ?? item.RunTimeTicks;
      for (const m of sources.slice(1)) {
        if (!sources[0] || item.PartCount > 1) break;
        if (!m || (m.SupportsDirectPlay != null && !streamFlag(m.SupportsDirectPlay))) continue;
        if (typeof m.Id !== "string" || !/^[\w-]+$/.test(m.Id || "") || m.Id === sources[0].Id || m.Container !== "mp4" ||
            !sameVideoLength(duration, m.RunTimeTicks, 10000000)) continue;
        const track = playbackVideo(m.MediaStreams, false);
        remember(items.at(-1), alternateSignal(track, track?.Codec),
          "/Videos/" + item.Id + "/stream?Static=true&MediaSourceId=" + m.Id + "&api_key=");
      }
      const transcode = sources[0]?.SupportsTranscoding;
      if (invalidSource || (transcode != null && !streamFlag(transcode))) continue;
      remember(items.at(-1), "encode", "/Videos/" + item.Id + "/master.m3u8?VideoCodec=h264&AudioCodec=aac" +
        "&AllowVideoStreamCopy=false&AllowAudioStreamCopy=false&VideoBitrate=12000000&DeviceId=" + device + selected + "&api_key=");
    }
    return {items, more: start + pageSize < TotalRecordCount};
  }
  return {
    videos, music,
    async reportMusicPlaybackCompleted(item) {
      const id = musicTrackIds.get(item);
      if (!openSubsonic || !token || !id) throw new Error("Invalid OpenSubsonic track");
      const values = new URLSearchParams({
        apiKey:token, v:"1.16.1", c:"Pleazyng-Vega", f:"json", id,
        time:String(Date.now()), submission:"true",
      });
      const data = await openSubsonicJson(await request("/rest/scrobble.view", "POST", values));
      if (data?.["subsonic-response"]?.status !== "ok") throw new Error("OpenSubsonic playback report failed");
      if (!token) throw new Error("Music session closed");
    },
    async setMusicStarred(item, starred) {
      const identity = musicStarIds.get(item);
      if (!openSubsonic || !token || !identity || typeof starred !== "boolean")
        throw new Error("Invalid OpenSubsonic favorite");
      const field = identity.kind === "track" ? "id" : identity.kind === "album" ? "albumId" : "artistId";
      const values = new URLSearchParams({
        apiKey:token, v:"1.16.1", c:"Pleazyng-Vega", f:"json", [field]:identity.id,
      });
      const method = starred ? "star" : "unstar";
      const response = await request("/rest/" + method + ".view", "POST", values);
      if (response.status !== 204) {
        const data = await openSubsonicJson(response);
        if (data?.["subsonic-response"]?.status !== "ok") throw new Error("OpenSubsonic favorite update failed");
      }
      if (!token) throw new Error("Music session closed");
      item.starred = starred;
    },
    audio(item) {
      if (!token || !tracks.has(item)) throw new Error("Invalid track");
      return base + tracks.get(item) + encodeURIComponent(token);
    },
    dvr: provider === "Jellyfin" || provider === "Emby" ? createDvr(request, user, () => !!token) : null,
    resumePosition(item) {
      return sourceLengths.has(item) ? checkpoint(item) ?? item.resumeSeconds : undefined;
    },
    progress(item, seconds, duration) {
      if (!token || !sourceLengths.has(item) || !Number.isFinite(seconds) || !Number.isFinite(duration) ||
          seconds <= 0 || seconds >= duration) return;
      const length = sourceLengths.get(item);
      const actual = Math.round(duration * 1000);
      if (length > 0 && (seconds * 1000 >= length || !sameVideoLength(length, actual, 1000))) return;
      checkpoints.set(item.path, {seconds, duration: actual});
      item.watched = false;
      item.resumeSeconds = seconds;
    },
    complete(item) {
      if (!token) return;
      checkpoints.set(item.path, {seconds: 0, duration: sourceLengths.get(item)});
      item.watched = true;
      delete item.resumeSeconds;
    },
    stream,
    playbackSession(item, hdr = false) {
      return libraryPlayback({urls: this.playbackUrls(item, hdr), id: videoIds.get(item), plex, device,
        randomId, queue: reports, connected: () => !!token});
    },
    playbackUrls(item, hdr = false) {
      const original = stream(item);
      const alternatives = fallbacks(item, hdr);
      return original ? [original, ...alternatives] : alternatives;
    },
    fallbacks,
    fallback(item) { return fallbacks(item)[0] ?? null; },
    async logout() {
      checkpoints.clear();
      token = "";
      await reports.drained();
      if (provider === "Jellyfin" || provider === "Emby") await request("/Sessions/Logout", "POST").catch(() => {});
    },
  };
}

export function setupLibrary(play, clear, privateRequest, privateStorage = () => Promise.resolve(null)) {
  const byId = id => document.getElementById(id);
  const providers = byId("providers"), login = byId("login"), library = byId("library");
  const address = byId("server"), user = byId("username"), secret = byId("password");
  const privateConfig = byId("private-config");
  const privateProvider = byId("private-provider"), privateControl = byId("private-control");
  const privateRemember = byId("private-remember");
  const privateQr = byId("private-qr"), privateAuth = byId("private-auth");
  const privatePair = byId("private-pair"), privatePairPanel = byId("private-pair-panel");
  const privatePairImage = byId("private-pair-image");
  const demo = byId("demo"), message = byId("message"), list = byId("videos");
  const previous = byId("previous"), next = byId("next"), submit = byId("signin");
  const musicStar = byId("music-star");
  let provider, session, page, privateToken, privateProxy = "", privateRouteKey = "", privateRouteConfig = "", start = 0;
  let musicQuery = "", musicMode = "search", musicBrowseMode = "search", musicTarget = "", musicStack = [];
  let musicStarBusy = false;
  let formSavedProfile = null;
  let pairingToken = "", pairingGeneration = 0;
  function stopPairing() {
    const token = pairingToken;
    pairingToken = "";
    pairingGeneration++;
    privatePairPanel.hidden = true;
    privatePairImage.removeAttribute("src");
    privatePair.disabled = false;
    if (token) privateRequest({op:"cancel",token}).catch(() => {});
  }
  const savedProfile = Promise.resolve().then(() => privateStorage({op:"get"})).then(value => {
    return parsePrivateProfile(value);
  }).catch(() => null);
  let playingMusic = false;
  const switchLibrary = byId("switch-library");
  function busy(value) {
    switchLibrary.disabled = value;
    for (const control of [...login.elements, ...byId("music-search").elements, byId("music-mode"), byId("music-back"), previous, next, musicStar, byId("logout")]) control.disabled = value;
  }
  const resetDvr = setupDvr(() => session);
  function reset() {
    resetDvr();
    stopPairing();
    if (session) clear();
    // Keep the old tunnel available until its final report and logout drain.
    const closing = session?.logout();
    const token = privateToken;
    if (token) Promise.resolve(closing).then(() => privateRequest({op:"stop",token})).catch(() => {});
    privateToken = undefined;
    privateProxy = "";
    privateRouteKey = "";
    privateRouteConfig = "";
    session = page = undefined;
    playingMusic = false;
    musicStarBusy = false;
    musicStar.hidden = true;
    musicStar.disabled = true;
    musicQuery = "";
    musicMode = "search";
    musicBrowseMode = "search";
    musicTarget = "";
    musicStack = [];
    byId("music-mode").value = musicBrowseMode;
    byId("music-view-row").hidden = true;
    byId("music-back").hidden = true;
    byId("music-search").hidden = true;
    byId("music-query").value = "";
    list.replaceChildren();
    login.reset();
    privateAuth.hidden = true;
    login.hidden = library.hidden = true;
    providers.hidden = false;
    message.textContent = "";
    providers.querySelector("button").focus();
  }
  privateProvider.onchange = () => {
    const wg = privateProvider.value === "WireGuard";
    const tail = privateProvider.value === "Tailscale or Headscale";
    const cat = privateProvider.value === "Tailcat";
    byId("private-config-label").textContent = wg ? "WireGuard client config" : cat ? "Tailcat listener address" : "No config needed";
    privateConfig.hidden = !wg && !cat;
    privateQr.parentElement.hidden = !wg;
    byId("private-control-row").hidden = !tail;
    privatePair.hidden = !cat;
    privateConfig.placeholder = wg ? "[Interface]\nPrivateKey = …\nAddress = …\nDNS = …\n\n[Peer]\nPublicKey = …\nEndpoint = …\nAllowedIPs = …" : "Enter the listener address supplied by the server owner.";
  };
  privateQr.onchange = async () => {
    const file = privateQr.files?.[0];
    if (!file) return;
    if (file.size > 11 * 1024 * 1024) { message.textContent = "Choose a QR image smaller than 11 MB."; privateQr.value = ""; return; }
    try {
      const data = await new Promise((resolve, reject) => {
        const reader = new FileReader();
        reader.onload = () => resolve(String(reader.result).split(",")[1] || "");
        reader.onerror = reject;
        reader.readAsDataURL(file);
      });
      const result = JSON.parse(await privateRequest({op:"qr",image:data}));
      if (typeof result.config !== "string") throw new Error("This QR is not a WireGuard client configuration.");
      privateConfig.value = result.config;
      privateProvider.value = "WireGuard";
      privateProvider.onchange();
      message.textContent = "WireGuard QR imported. Check the server address, then sign in.";
    } catch (error) {
      message.textContent = error instanceof Error ? error.message : "Could not read that QR image.";
    } finally {
      privateQr.value = "";
    }
  };
  privatePair.onclick = async () => {
    stopPairing();
    const generation = pairingGeneration;
    privatePair.disabled = true;
    message.textContent = "Preparing a one-time Tailcat setup code…";
    try {
      const started = JSON.parse(await privateRequest({op:"receive"}));
      if (generation !== pairingGeneration) {
        if (typeof started.id === "string") privateRequest({op:"cancel",token:started.id}).catch(() => {});
        return;
      }
      if (started.error || typeof started.id !== "string" || typeof started.image !== "string")
        throw new Error("Could not prepare Tailcat setup.");
      pairingToken = started.id;
      privatePairImage.src = "data:image/png;base64," + started.image;
      privatePairPanel.hidden = false;
      message.textContent = "Scan the QR code with Pleazyng on your phone.";
      for (let attempt = 0; attempt < 165 && generation === pairingGeneration; attempt++) {
        await new Promise(resolve => setTimeout(resolve, 1100));
        const received = JSON.parse(await privateRequest({op:"poll",token:started.id}));
        if (typeof received.address !== "string" || typeof received.config !== "string") continue;
        pairingToken = "";
        address.value = received.address;
        privateProvider.value = "Tailcat";
        privateConfig.value = received.config;
        privateProvider.onchange();
        privatePairPanel.hidden = true;
        privatePairImage.removeAttribute("src");
        message.textContent = "Tailcat setup received securely. Sign in to use this private connection.";
        privateConfig.focus();
        return;
      }
      if (generation === pairingGeneration) message.textContent = "The Tailcat setup code expired. Create a new code to try again.";
    } catch (error) {
      if (generation === pairingGeneration)
        message.textContent = error instanceof Error ? error.message : "Could not pair this device.";
    } finally {
      if (generation === pairingGeneration) privatePair.disabled = false;
    }
  };
  for (const button of providers.querySelectorAll("button[data-provider]")) {
    button.onclick = async () => {
      provider = button.dataset.provider;
      providers.hidden = true;
      login.hidden = false;
      byId("service").textContent = provider;
      const musicOnly = provider === "OpenSubsonic";
      byId("user-row").hidden = user.disabled = provider === "Plex" || musicOnly;
      user.required = provider !== "Plex" && !musicOnly;
      secret.required = provider === "Plex" || musicOnly;
      byId("secret-label").textContent = provider === "Plex" ? "Plex access token" : musicOnly ? "OpenSubsonic API key" : "Password (optional)";
      secret.autocomplete = musicOnly ? "new-password" : "off";
      demo.hidden = provider !== "Jellyfin";
      const saved = await savedProfile;
      if (saved) {
        formSavedProfile = saved;
        address.value = saved.address;
        privateProvider.value = saved.provider;
        privateControl.value = saved.control;
        privateConfig.value = saved.config;
        privateRemember.checked = true;
        privateProvider.onchange();
        message.textContent = "Saved private connection loaded on this device.";
      } else formSavedProfile = null;
      (demo.hidden ? address : demo).focus();
    };
  }
  demo.onclick = () => {
    address.value = demoServer;
    user.value = "demo";
    secret.value = "";
    message.textContent = "Public Jellyfin demo · No password required.";
    submit.focus();
  };
  function optionLabel(item) {
    return item.watched ? "✓ " + item.title : item.title;
  }
  function updateMusicSelection() {
    const item = page?.items[list.selectedIndex];
    if (playingMusic && provider === "OpenSubsonic" && ["track", "album", "artist"].includes(item?.kind)) {
      musicStar.hidden = false;
      musicStar.textContent = item.starred ? "Unstar" : "Star";
      musicStar.disabled = musicStarBusy;
    } else {
      musicStar.hidden = true;
      musicStar.disabled = true;
    }
  }
  async function showPage(offset, music = playingMusic) {
    busy(true);
    message.textContent = music ? "Loading music…" : "Loading videos…";
    try {
      const result = await (music ? session.music(offset, musicQuery, musicMode, musicTarget) : session.videos(offset));
      playingMusic = music;
      switchLibrary.hidden = provider === "OpenSubsonic";
      switchLibrary.textContent = music ? "Videos" : "Music";
      const openSubsonic = music && provider === "OpenSubsonic";
      byId("music-view-row").hidden = !openSubsonic;
      byId("music-mode").value = musicBrowseMode;
      byId("music-search").hidden = !(openSubsonic && musicMode === "search");
      byId("music-back").hidden = !(openSubsonic && musicStack.length);
      byId("library-label").textContent = !music ? "Videos" : openSubsonic ? ({
        search:"Tracks", artists:"Artists", albums:"Albums", recent:"Recent albums", frequent:"Most played albums",
        starredTracks:"Starred tracks", starredAlbums:"Starred albums", starredArtists:"Starred artists",
        playlists:"Playlists", artist:"Albums", album:"Tracks", playlist:"Tracks",
      }[musicMode] || "Tracks") : "Tracks";
      byId("watch").textContent = music ? "Play track" : "Play video";
      page = result;
      start = offset;
      list.replaceChildren(...page.items.map((item, index) => new Option(optionLabel(item), String(index))));
      login.hidden = true;
      library.hidden = false;
      byId("dvr-buttons").hidden = !session.dvr;
      previous.hidden = start === 0;
      next.hidden = !page.more;
      byId("watch").disabled = list.disabled = !page.items.length;
      if (openSubsonic && page.items.length) {
        list.onchange = () => {
          const selected = page?.items[list.selectedIndex];
          byId("watch").textContent = selected?.kind === "artist" ? "Open artist" :
            selected?.kind === "album" ? "Open album" : selected?.kind === "playlist" ? "Open playlist" : "Play track";
          updateMusicSelection();
        };
        list.onchange();
      } else {
        list.onchange = null;
        updateMusicSelection();
      }
      message.textContent = page.items.length ? "" : music && page.queryRequired ? "Search for an artist, album, or track." : music ? "No playable tracks on this page." : "No videos found on this page.";
    } catch {
      message.textContent = music ? "Could not load music." : "Could not load videos. Check the server and library access.";
      if (!page) {
        session.logout();
        session = undefined;
      }
    } finally {
      busy(false);
      (login.hidden ? (list.disabled ? byId("logout") : byId("watch")) : address).focus();
    }
  }
  async function persistPrivateProfile(profile) {
    if (!profile) return;
    if (privateRemember.checked) {
      const serialized = JSON.stringify(profile);
      if (serialized.length > 65536) throw new Error("This private connection profile is too large to save securely.");
      await privateStorage({op:"set",value:serialized});
    } else await privateStorage({op:"remove"});
  }
  login.onsubmit = async event => {
    event.preventDefault();
    if (submit.disabled || login.hidden) return;
    busy(true);
    message.textContent = "Signing in…";
    try {
      let route = "";
      let profileToRemember;
      if (privateProvider.value !== "" && (privateConfig.value.trim() || privateProvider.value !== "WireGuard")) {
        const server = new URL(address.value.trim());
        if (!new Set(["http:", "https:"]).has(server.protocol) || server.username || server.password || server.search || server.hash)
          throw new Error("Private media servers must use an HTTP or HTTPS origin.");
        const port = server.port || (server.protocol === "https:" ? "443" : "80");
        profileToRemember = {
          version: 1,
          provider: privateProvider.value,
          address: address.value.trim(),
          control: privateControl.value.trim(),
          config: privateConfig.value.trim(),
          state: formSavedProfile?.provider === privateProvider.value && formSavedProfile.address === address.value.trim() &&
            formSavedProfile.control === privateControl.value.trim() && formSavedProfile.config === privateConfig.value.trim()
            ? formSavedProfile.state : "",
        };
        const routeKey = [server.protocol, server.hostname, port, privateProvider.value, privateControl.value.trim()].join("|");
        if (privateToken) {
          if (routeKey !== privateRouteKey || privateConfig.value.trim() !== privateRouteConfig)
            throw new Error("Cancel this sign-in before changing the private server or provider.");
          const status = JSON.parse(await privateRequest({op:"status",token:privateToken}));
          if (status.ready !== true) {
            if (typeof status.url === "string" && /^https:\/\//i.test(status.url)) showTailnetApproval(status.url);
            busy(false);
            message.textContent = "Approve this device, then choose Sign in again.";
            return;
          }
          if (privateProvider.value === "Tailscale or Headscale" && typeof status.state === "string" && status.state.length <= 50000)
            profileToRemember.state = status.state;
          route = privateProxy;
        } else {
          const isTail = privateProvider.value === "Tailscale or Headscale";
          const config = privateProvider.value === "Tailcat" ? privateConfig.value.trim() : privateConfig.value;
          if (privateProvider.value === "Tailcat" && !config.startsWith("tc")) throw new Error("Enter the Tailcat listener address from your server owner.");
          if (isTail && privateControl.value && !/^https:\/\//i.test(privateControl.value.trim())) throw new Error("Headscale control URLs must use HTTPS.");
          const result = JSON.parse(await privateRequest({
            op:"start", provider:privateProvider.value === "Tailcat" ? "Tailcat" : isTail ? "Tailscale" : "WireGuard",
            control:privateControl.value.trim(), state:profileToRemember.state, host:server.hostname, port,
            scheme:server.protocol.slice(0, -1), config, proxy:true,
          }));
          if (result.error || typeof result.proxy !== "string" || typeof result.token !== "string")
            throw new Error("Private connection could not start.");
          route = privateProxy = result.proxy;
          privateToken = result.token;
          privateRouteKey = routeKey;
          privateRouteConfig = config.trim();
          await persistPrivateProfile(profileToRemember);
          if (typeof result.authUrl === "string" && /^https:\/\//i.test(result.authUrl) && result.ready !== true) {
            showTailnetApproval(result.authUrl);
            busy(false);
            message.textContent = "Approve this device, then choose Sign in again.";
            return;
          }
          privateAuth.hidden = true;
        }
        if (privateProvider.value === "Tailscale or Headscale") {
          message.textContent = "Tailscale connection ready.";
        }
      }
      session = await connect(provider, address.value, user.value, secret.value, route);
      if (profileToRemember && privateToken && privateProvider.value === "Tailscale or Headscale") {
        const status = JSON.parse(await privateRequest({op:"status",token:privateToken}));
        if (typeof status.state === "string" && status.state.length <= 50000) profileToRemember.state = status.state;
      }
      if (profileToRemember) await persistPrivateProfile(profileToRemember);
      else if (privateProvider.value === "") {
        await privateStorage({op:"remove"});
      }
      privateConfig.value = "";
      privateRouteConfig = "";
      await showPage(0, provider === "OpenSubsonic");
    } catch {
      if (privateToken) privateRequest({op:"stop",token:privateToken}).catch(() => {});
      privateToken = undefined;
      privateProxy = privateRouteKey = "";
      privateRouteConfig = "";
      busy(false);
      message.textContent = "Sign-in failed. Check the server address, private route and credentials.";
      address.focus();
    } finally {
      secret.value = "";
    }
  };
  function showTailnetApproval(url) {
    privateAuth.hidden = false;
    privateAuth.onclick = event => { event.preventDefault(); privateRequest({op:"openExternal",url}); };
  }
  switchLibrary.onclick = () => showPage(0, !playingMusic);
  byId("music-search").onsubmit = event => {
    event.preventDefault();
    const query = byId("music-query").value.trim();
    if (!query) {
      message.textContent = "Enter an artist, album, or track to search.";
      byId("music-query").focus();
      return;
    }
    musicQuery = query;
    showPage(0, true);
  };
  byId("music-mode").onchange = () => {
    musicBrowseMode = musicMode = byId("music-mode").value;
    musicTarget = "";
    musicStack = [];
    if (musicMode !== "search") musicQuery = "";
    showPage(0, true);
  };
  byId("music-back").onclick = () => {
    const previousView = musicStack.pop();
    if (!previousView) return;
    musicMode = previousView.mode;
    musicBrowseMode = previousView.browseMode;
    musicTarget = previousView.target;
    musicQuery = previousView.query;
    showPage(previousView.start, true);
  };
  previous.onclick = () => showPage(start - pageSize);
  next.onclick = () => showPage(start + pageSize);
  byId("cancel").onclick = byId("logout").onclick = reset;
  musicStar.onclick = async () => {
    const owner = session, rows = page, item = rows?.items[list.selectedIndex];
    if (!owner || musicStarBusy || provider !== "OpenSubsonic" || !["track", "album", "artist"].includes(item?.kind)) return;
    const starred = !item.starred;
    musicStarBusy = true;
    musicStar.disabled = true;
    try {
      await owner.setMusicStarred(item, starred);
      if (owner !== session) return;
      if (page === rows && rows.items.includes(item)) {
        if (!starred && ["starredTracks", "starredAlbums", "starredArtists"].includes(musicMode)) {
          await showPage(start, true);
        } else {
          updateMusicSelection();
          message.textContent = starred ? "Added to OpenSubsonic favorites." : "Removed from OpenSubsonic favorites.";
        }
      }
    } catch {
      if (owner === session) message.textContent = "Could not update the OpenSubsonic favorite. Try again.";
    } finally {
      if (owner === session) {
        musicStarBusy = false;
        updateMusicSelection();
      }
    }
  };
  byId("watch").onclick = () => {
    const owner = session, item = page.items[list.selectedIndex];
    if (!item) return;
    if (playingMusic) {
      if (provider === "OpenSubsonic" && ["artist", "album", "playlist"].includes(item.kind)) {
        musicStack.push({mode:musicMode, browseMode:musicBrowseMode, target:musicTarget, query:musicQuery, start});
        musicMode = item.kind;
        musicTarget = item.id;
        musicQuery = "";
        showPage(0, true);
        return;
      }
      if (provider === "OpenSubsonic" && item.kind && item.kind !== "track") return;
      const queue = page;
      function playTrack(index) {
        if (session !== owner || page !== queue || !queue.items[index]) return;
        list.selectedIndex = index;
        updateMusicSelection();
        const track = queue.items[index];
        play(owner.audio(track), () => {
          if (session !== owner || page !== queue) return;
          if (provider === "OpenSubsonic") void owner.reportMusicPlaybackCompleted(track).catch(() => {});
          playTrack(index + 1);
        });
      }
      playTrack(list.selectedIndex);
      byId("toggle").focus();
      return;
    }
    const playback = owner.playbackSession(item, globalThis.matchMedia?.("(video-dynamic-range: high)")?.matches);
    const [first, ...remaining] = playback.urls;
    if (!first) {
      message.textContent = "No compatible video copy or server conversion is available.";
      return;
    }
    function refreshLabel() {
      page.items.forEach((row, index) => {
        if (row.path === item.path) list.options[index].text = optionLabel(item);
      });
    }
    play(first, () => {
      if (owner !== session) return;
      owner.complete(item);
      refreshLabel();
    }, remaining, owner.resumePosition(item), (seconds, duration) => {
      if (owner !== session) return;
      const watched = item.watched;
      owner.progress(item, seconds, duration);
      if (watched !== item.watched) refreshLabel();
    }, playback);
    byId("toggle").focus();
  };
}
