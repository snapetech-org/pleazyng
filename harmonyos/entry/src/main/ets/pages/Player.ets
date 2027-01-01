import { common } from '@kit.AbilityKit';
import { display, PiPWindow, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { SubtitleCue, parseSubtitles, subtitlesAt } from './SubtitleText';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { Pane, splitPanes } from './Pane';
import { hdrCapability } from '@kit.ArkGraphics2D';
import { Alternate, LibraryPlan, nextAlternate, isSdrAlternate } from './Library';
import { LibraryBrowser } from './LibraryBrowser';
import { WatchRoom } from './WatchRoom';
import { PodcastBrowser } from './PodcastBrowser';
import { PrivateConnection } from './PrivateConnection';

@Entry
@Component
struct Player {
  private surface: XComponentController = new XComponentController();
  private surfaceId: string = '';
  private player?: media.AVPlayer;
  private stopReport?: () => void;
  private lastAudioIndex: number = -1;
  private resumeRequest: number = 0;
  private pip?: PiPWindow.PiPController;
  private host?: window.Window;
  private file?: fs.File;
  private generation: number = 0;
  private alive: boolean = false;
  private releasing: Promise<void> = Promise.resolve();
  private insidePip: boolean = false;
  private surfaceWidth: number = 16;
  private surfaceHeight: number = 9;
  private originX: number = 0;
  private originY: number = 0;
  private viewWidth: number = 0;
  private viewHeight: number = 0;
  @StorageProp('background') @Watch('backgroundChanged') private inBackground: boolean = false;
  @State picture: Pane = new Pane(0, 0, 1, 1);
  @State transport: Pane = new Pane(0, 0, 1, 1);
  @State address: string = '';
  @State state: string = 'idle';
  @State status: string = '';
  @State duration: number = 0;
  @State elapsedMs: number = 0;
  private captionRequest: number = 0;
  private cues: SubtitleCue[] = [];
  @State subtitle: string = '';
  @State subtitleDelay: number = 0;
  @State captionCount: number = 0;
  @State showLibrary: boolean = false;
  @State showPodcasts: boolean = false;
  @State podcastTitle: string = '';
  @State superResolution: boolean = false;
  @State canPip: boolean = false;
  private room?: WatchRoom;
  @State private roomOpen: boolean = false;
  @State private roomActive: boolean = false;
  @State private roomNotice: string = '';
  @State private roomName: string = '';
  @State private roomTitle: string = '';
  @State private roomCode: string = '';
  @State private hostRegion: string = 'na';

  private startRoom(): void {
    const player = this.player;
    if (!player || !['playing', 'paused'].includes(player.state) || this.duration <= 0 || this.room) {
      this.roomNotice = 'Start a seekable video first.';
      return;
    }
    const client: WatchRoom = new WatchRoom(player, this.roomName, this.roomTitle, this.roomCode, this.hostRegion,
      (notice: string, left: boolean): void => {
        if (this.room !== client) return;
        if (left) this.room = undefined;
        if (this.alive) {
          this.roomNotice = notice;
          this.roomActive = !left;
        }
      });
    this.room = client;
    try { client.open(); }
    catch (_) {
      client.leave();
      this.room = undefined;
      this.roomActive = false;
      this.roomNotice = 'Check your display name, shared title, code and duration.';
    }
  }

  private contextForWindow(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private updateLayout = (): void => {
    const ui = this.getUIContext();
    const view = new Pane(0, 0, this.viewWidth, this.viewHeight);
    if (view.width < 1 || view.height < 1) return;
    const gaps: Pane[] = [];
    try {
      if (this.host && display.isFoldable()) {
        const status = display.getFoldStatus();
        const properties = this.host.getWindowProperties();
        const region = display.getCurrentFoldCreaseRegion();
        if (region.displayId === (properties.displayId ?? display.getDefaultDisplaySync().id)) {
          for (let i = 0; i < region.creaseRects.length; i++) {
            // Dual-hinge status encodes the first hinge in units and the second in tens.
            const half = status === 3 || (status > 10 && (i === 0 ? status % 10 === 3 : Math.floor(status / 10) === 2));
            if (!half) continue;
            const r = region.creaseRects[i];
            gaps.push(new Pane(ui.px2vp(r.left - properties.windowRect.left) - this.originX,
              ui.px2vp(r.top - properties.windowRect.top) - this.originY, ui.px2vp(r.width), ui.px2vp(r.height)));
          }
        }
      }
    } catch (_) { /* A rectangular window is sufficient on non-foldable displays. */ }
    const panes = splitPanes(view, gaps);
    if (panes.length > 1) {
      this.picture = panes[0];
      this.transport = panes[panes.length - 1];
    } else {
      const height = Math.max(1, Math.min(view.height * 0.65, view.height - Math.min(140, view.height / 2)));
      this.picture = new Pane(0, 0, view.width, height);
      this.transport = new Pane(0, height, view.width, view.height - height);
    }
  };

  aboutToAppear(): void {
    this.alive = true;
    try { this.canPip = PiPWindow.isPiPEnabled(); } catch (_) { this.canPip = false; }
    window.getLastWindow(this.contextForWindow()).then((win: window.Window) => {
      if (!this.alive) return;
      this.host = win;
      win.on('windowRectChange', this.updateLayout);
      this.updateLayout();
    }).catch(() => {});
    try {
      if (display.isFoldable()) {
        display.on('foldStatusChange', this.updateLayout);
        display.on('foldDisplayModeChange', this.updateLayout);
      }
    } catch (_) { this.updateLayout(); }
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.generation++;
    void PrivateConnection.stopAll();
    try { this.host?.off('windowRectChange', this.updateLayout); } catch (_) {}
    try { display.off('foldStatusChange', this.updateLayout); } catch (_) {}
    try { display.off('foldDisplayModeChange', this.updateLayout); } catch (_) {}
    if (this.pip) {
      this.pip.off('stateChange');
      this.pip.off('controlEvent');
      if (this.insidePip) this.pip.stopPiP().catch(() => {});
      this.pip = undefined;
    }
    this.releasePlayer();
  }

  private backgroundChanged(): void {
    if (this.inBackground && !this.insidePip) this.room?.leave();
    if (this.inBackground && !this.insidePip && this.player?.state === 'playing') {
      this.player.pause().catch(() => {});
    }
  }

  private clearSubtitles(): void {
    ++this.captionRequest;
    this.cues = [];
    this.captionCount = 0;
    this.subtitle = '';
    this.subtitleDelay = 0;
  }

  private updateSubtitles(): void {
    const line = subtitlesAt(this.cues, this.elapsedMs, this.subtitleDelay);
    if (line !== this.subtitle) this.subtitle = line;
  }

  private async chooseSubtitles(): Promise<void> {
    const request = ++this.captionRequest;
    const player = this.player;
    if (!player) return;
    let file: fs.File | undefined = undefined;
    try {
      const selected = await new picker.DocumentViewPicker(this.contextForWindow()).select({ maxSelectNumber: 1 });
      if (selected.length !== 1 || !this.alive || request !== this.captionRequest || player !== this.player) return;
      file = await fs.open(selected[0], fs.OpenMode.READ_ONLY);
      const size = (await fs.stat(file.fd)).size;
      if (size < 1 || size > 2097152) throw new Error('Invalid subtitle size');
      const bytes = new ArrayBuffer(size);
      if (await fs.read(file.fd, bytes) !== size) throw new Error('Incomplete subtitle');
      const text = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(bytes));
      if (!this.alive || request !== this.captionRequest || player !== this.player) return;
      const parsed = parseSubtitles(text);
      this.cues = parsed;
      this.captionCount = parsed.length;
      this.subtitleDelay = 0;
      this.updateSubtitles();
      this.status = '';
    } catch (_) {
      if (this.alive && request === this.captionRequest && player === this.player)
        this.status = 'Choose a UTF-8 SRT, WebVTT, SSA or ASS file up to 2 MiB.';
    } finally {
      try { if (file) fs.closeSync(file); } catch (_) {}
    }
  }

  private async releasePlayer(): Promise<void> {
    this.stopReport?.();
    this.stopReport = undefined;
    this.clearSubtitles();
    this.room?.leave();
    const old = this.player;
    const file = this.file;
    this.player = undefined;
    this.file = undefined;
    this.releasing = this.releasing.then(async (): Promise<void> => {
      try { if (old) await old.release(); } catch (_) {}
      try { if (file) fs.closeSync(file); } catch (_) {}
    });
    await this.releasing;
  }

  private async chooseFile(): Promise<void> {
    const generation = this.generation;
    try {
      const list = await new picker.DocumentViewPicker(this.contextForWindow()).select({ maxSelectNumber: 1 });
      if (this.alive && generation === this.generation && list.length === 1) await this.open(list[0], true);
    } catch (_) { this.status = 'File selection ended.'; }
  }

  private async open(
    source: string, local: boolean, headers: Record<string, string> = {}, preferSdr: boolean = false,
    audioOnly: boolean = false, finished?: () => void, fallback: Alternate[] = [], resumeMs: number = 0,
    plan?: LibraryPlan
  ): Promise<void> {
    let preferredHdr = false;
    let canPq = false;
    let canHlg = false;
    if (!local && !preferSdr) {
      try {
        const id = this.host?.getWindowProperties().displayId;
        const screen = id === undefined ? display.getDefaultDisplaySync() : display.getDisplayByIdSync(id);
        canPq = screen.hdrFormats.includes(hdrCapability.HDRFormat.VIDEO_HDR10);
        canHlg = screen.hdrFormats.includes(hdrCapability.HDRFormat.VIDEO_HLG);
        preferredHdr = canPq || canHlg || screen.hdrFormats.some((format: number) => format >= 1 && format <= 3);
      } catch (_) { /* Use the default strategy if capabilities are unavailable. */ }
    }
    if (!source && !local && finished) {
      const index = nextAlternate(fallback, '', canPq, canHlg);
      if (index < 0) {
        this.status = 'No compatible video copy or server conversion is available.';
        return;
      }
      const first = fallback[index];
      source = first.url;
      fallback = fallback.slice(index + 1);
      preferSdr = isSdrAlternate(first);
      if (preferSdr) preferredHdr = false;
    }
    if (!local && !/^https?:\/\/[^\s/]+/i.test(source)) {
      this.status = 'Enter an HTTP or HTTPS media address.';
      return;
    }
    if (!this.surfaceId) return;
    const generation = ++this.generation;
    const enhance = this.superResolution && !audioOnly && !preferSdr;
    let detailRequested = false;
    let position = resumeMs;
    const retryFormat = (error: BusinessError): boolean => {
      if (!this.alive || generation !== this.generation || audioOnly || local || error?.code !== 5400106) return false;
      const i = nextAlternate(fallback, source, canPq, canHlg);
      if (i >= 0) {
        const copy = fallback[i];
        const sdr = isSdrAlternate(copy);
        this.open(copy.url, false, headers, sdr, false, finished, fallback.slice(i + 1), position, plan);
        return true;
      }
      if (preferSdr || !preferredHdr || !/\.(m3u8|mpd)$/i.test(source.split(/[?#]/)[0])) return false;
      this.open(source, false, headers, true, false, finished, [], position, plan);
      return true;
    };
    try {
      await this.releasePlayer();
      if (!this.alive || generation !== this.generation) return;
      this.state = 'idle';
      this.duration = 0;
      this.elapsedMs = 0;
      if (!audioOnly) this.podcastTitle = '';
      this.status = '';
      const player = await media.createAVPlayer();
      if (!this.alive || generation !== this.generation) { await player.release(); return; }
      this.player = player;
      this.stopReport = (): void => plan?.report(source, 'stopped', position, this.duration);
      this.lastAudioIndex = -1;
      player.on('stateChange', async (state: string) => {
        if (this.player !== player) return;
        this.state = state;
        try {
          if (state === 'initialized') {
            if (!audioOnly) player.surfaceId = this.surfaceId;
            // Keep the existing adaptive HDR selection on network sources.
            if (enhance && !preferredHdr) {
              try {
                player.setPlaybackStrategy({ enableSuperResolution: true, preferredHdr: false });
                detailRequested = true;
              } catch (_) { /* Unsupported devices retain native playback. */ }
            }
            await player.prepare();
          } else if (state === 'prepared') {
            this.duration = Math.max(0, player.duration);
            if (preferSdr) this.status = 'Using compatibility playback.';
            if (resumeMs > 0 && this.duration > resumeMs) player.seek(Math.floor(resumeMs));
            if (detailRequested) {
              const smaller = player.width > 0 && player.width < 1920 && player.height > 0 && player.height < 1080;
              try {
                await player.setSuperResolution(smaller);
              } catch (_) {
                if (this.player === player && smaller) this.status = 'Super resolution unavailable. Using native video.';
              }
              if (this.player !== player || generation !== this.generation) return;
            }
            if (!this.inBackground || this.insidePip) await player.play();
          } else if (state === 'completed' && generation === this.generation) {
            this.subtitle = '';
            this.room?.leave();
            plan?.report(source, 'completed', position, this.duration);
            if (finished) finished();
          } else if (state === 'playing' || state === 'paused') {
            plan?.report(source, state, position, this.duration);
            if (!audioOnly && state === 'playing') this.rememberAudio(player);
            this.pip?.updatePiPControlStatus(PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE,
              state === 'playing' ? PiPWindow.PiPControlStatus.PLAY : PiPWindow.PiPControlStatus.PAUSE);
          }
        } catch (error) {
          if (this.player === player && !retryFormat(error as BusinessError)) {
            this.stopReport?.();
            this.status = 'Playback could not start.';
          }
        }
      });
      player.on('videoSizeChange', (width: number, height: number) => {
        if (this.player !== player || width <= 0 || height <= 0) return;
        this.surfaceWidth = width;
        this.surfaceHeight = height;
        try { this.pip?.updateContentSize(width, height); } catch (_) {}
      });
      player.on('timeUpdate', (time: number) => {
        if (this.player !== player) return;
        this.elapsedMs = time;
        if (this.captionCount > 0) this.updateSubtitles();
        if (time > 0 && generation === this.generation && player.state !== 'completed') {
          position = time;
          if (player.state === 'playing' || player.state === 'paused') plan?.report(source, player.state, time, this.duration);
        }
      });
      player.on('error', (error: BusinessError) => {
        if (this.player === player) { this.stopReport?.(); this.room?.leave(); }
        if (this.player === player && !retryFormat(error)) this.status = 'This source could not be played.';
      });
      if (local) {
        const file = fs.openSync(source, fs.OpenMode.READ_ONLY);
        this.file = file;
        player.fdSrc = { fd: file.fd };
      } else {
        const stream = media.createMediaSourceWithUrl(source, headers);
        await player.setMediaSource(stream, { preferredHdr: preferredHdr });
      }
    } catch (error) {
      if (generation === this.generation) {
        if (retryFormat(error as BusinessError)) return;
        this.status = 'Unable to open media.';
        this.state = 'idle';
        await this.releasePlayer();
      }
    }
  }

  private async openNativeGame(steam: boolean): Promise<void> {
    this.room?.leave();
    try {
      if (this.player?.state === 'playing') await this.player.pause();
      if (this.alive) await this.getUIContext().getRouter().pushUrl({ url: 'pages/Moonlight', params: { steam: steam } });
    } catch (_) { this.status = 'Unable to open the game player.'; }
  }

  private async openGamePlayer(steam: boolean): Promise<void> {
    this.room?.leave();
    try {
      if (this.player?.state === 'playing') await this.player.pause();
      if (this.alive) await this.getUIContext().getRouter().pushUrl({ url: 'pages/MoonlightWeb', params: { steam: steam } });
    } catch (_) { this.status = 'Unable to open the game player.'; }
  }

  private async audioIndexes(player: media.AVPlayer): Promise<number[]> {
    const descriptions = await player.getTrackDescription();
    const indexes: number[] = [];
    for (const entry of descriptions) {
      if (entry[media.MediaDescriptionKey.MD_KEY_TRACK_TYPE] === media.MediaType.MEDIA_TYPE_AUD) {
        indexes.push(entry[media.MediaDescriptionKey.MD_KEY_TRACK_INDEX] as number);
      }
    }
    return indexes;
  }

  private async rememberAudio(player: media.AVPlayer): Promise<void> {
    try {
      const indexes = await this.audioIndexes(player);
      const selected = await player.getSelectedTracks();
      if (this.player !== player || player.state !== 'playing') return;
      for (const index of indexes) {
        if (selected.includes(index)) this.lastAudioIndex = index;
      }
    } catch (_) {
      // Some streaming providers do not publish a track catalog.
    }
  }

  private async toggle(): Promise<void> {
    if (this.room) { this.room.control(); return; }
    const player = this.player;
    if (!player) return;
    try {
      const request = ++this.resumeRequest;
      if (player.state === 'playing') await player.pause();
      else if (['paused', 'prepared', 'completed'].includes(player.state)) {
        if (player.state === 'paused' && this.lastAudioIndex >= 0) {
          const previous = this.lastAudioIndex;
          let missing = false;
          try {
            const indexes = await this.audioIndexes(player);
            const selected = await player.getSelectedTracks();
            missing = indexes.includes(previous) && !indexes.some((index: number) => selected.includes(index));
          } catch (_) {
            // Unsupported track inspection must not prevent ordinary play.
          }
          if (this.player !== player || request !== this.resumeRequest || player.state !== 'paused') return;
          if (missing) await player.selectTrack(previous);
        }
        if (this.player === player && request === this.resumeRequest && (!this.inBackground || this.insidePip)) {
          await player.play();
        }
      }
    } catch (_) { this.status = 'Transport is unavailable.'; }
  }

  private async enterPip(): Promise<void> {
    if (this.insidePip || !this.player) return;
    this.insidePip = true;
    try {
      if (!this.pip) {
        const controller = await PiPWindow.create({ context: this.contextForWindow(), componentController: this.surface,
          templateType: PiPWindow.PiPTemplateType.VIDEO_PLAY, contentWidth: this.surfaceWidth, contentHeight: this.surfaceHeight });
        if (!this.alive) return;
        this.pip = controller;
        controller.on('stateChange', (state: PiPWindow.PiPState) => {
          if (state === PiPWindow.PiPState.STOPPED) { this.insidePip = false; this.backgroundChanged(); }
        });
        controller.on('controlEvent', (event: PiPWindow.ControlEventParam) => {
          if (event.controlType === PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE &&
              ((event.status === PiPWindow.PiPControlStatus.PLAY && this.state !== 'playing') ||
               (event.status === PiPWindow.PiPControlStatus.PAUSE && this.state === 'playing'))) this.toggle();
        });
      }
      await this.pip.startPiP();
    } catch (_) { this.insidePip = false; this.status = 'Picture in picture is unavailable on this display.'; }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      XComponent({ id: 'pleazyng-picture', type: XComponentType.SURFACE, controller: this.surface })
        .width(this.picture.width).height(this.picture.height).position({ x: this.picture.left, y: this.picture.top })
        .onLoad(() => { this.surfaceId = this.surface.getXComponentSurfaceId(); })
      if (this.subtitle.length > 0) {
        Column() {
          Text(this.subtitle).fontColor(Color.White).fontSize(18).textAlign(TextAlign.Center)
            .maxLines(5).backgroundColor('#B3000000').padding(4)
        }.width(this.picture.width).height(this.picture.height).justifyContent(FlexAlign.End)
          .padding({ left: 8, right: 8, bottom: 12 }).hitTestBehavior(HitTestMode.None)
          .position({ x: this.picture.left, y: this.picture.top })
      }
      Scroll() {
        Column({ space: 8 }) {
          TextInput({ text: this.address, placeholder: 'Media URL' }).onChange((s: string) => this.address = s)
          Flex({ wrap: FlexWrap.Wrap }) {
            Button('Open URL').onClick(() => this.open(this.address.trim(), false))
            Button(this.superResolution ? 'Super resolution: On' : 'Super resolution: Off').onClick(() => {
              this.superResolution = !this.superResolution;
              this.status = 'Applies to the next lower-resolution video. HDR selection takes priority.';
            })
            Button('Open file').onClick(() => this.chooseFile())
            if (this.state === 'playing' || this.state === 'paused') {
              Button('Open subtitles').onClick(() => this.chooseSubtitles())
            }
            if (canIUse('SystemCapability.OfficeService.PDFService.Core')) {
              Button('Read PDF').onClick(() => {
                this.room?.leave();
                if (this.player?.state === 'playing') this.player.pause().catch(() => {});
                this.getUIContext().getRouter().pushUrl({ url: 'pages/PublicationPreview' }).catch(() => {
                  this.status = 'PDF reader unavailable.';
                });
              })
            }
            Button(this.roomOpen ? 'Hide room' : 'Watch Together').onClick(() => this.roomOpen = !this.roomOpen)
            Button('Libraries').onClick(() => {
              this.showLibrary = !this.showLibrary;
              if (this.showLibrary) this.showPodcasts = false;
            })
            Button('Podcasts and saved media').onClick(() => {
              this.showPodcasts = !this.showPodcasts;
              if (this.showPodcasts) this.showLibrary = false;
            })
            Button('Moonlight').onClick(() => this.openNativeGame(false))
            Button('Steam Remote Play').onClick(() => this.openNativeGame(true))
            Button('MoonlightWeb').onClick(() => this.openGamePlayer(false))
            Button('Steam web player').onClick(() => this.openGamePlayer(true))
            Button(this.state === 'playing' ? 'Pause' : 'Play').onClick(() => this.toggle())
            if (this.canPip) { Button('Picture in picture').onClick(() => this.enterPip()) }
          }
          if (this.captionCount > 0) {
            Flex({ wrap: FlexWrap.Wrap }) {
              Text('Subtitle delay ' + (this.subtitleDelay / 1000).toFixed(1) + ' s').fontColor(Color.White)
              Button('Remove subtitles').onClick(() => this.clearSubtitles())
            }
            Slider({ value: this.subtitleDelay, min: -60000, max: 60000, step: 100 })
              .onChange((value: number) => {
                this.subtitleDelay = Math.round(value);
                this.updateSubtitles();
              })
          }
          if (this.roomOpen) {
            if (!this.roomActive) {
              Text('Use the same title and seekable video. The public relay sees your name and playback state. Hosting shares the title and duration.')
                .fontColor(Color.White)
              TextInput({ text: this.roomName, placeholder: 'Display name' }).maxLength(32)
                .onChange((value: string) => this.roomName = value)
              TextInput({ text: this.roomTitle, placeholder: 'Shared title' }).maxLength(512)
                .onChange((value: string) => this.roomTitle = value)
              TextInput({ text: this.roomCode, placeholder: 'Room code or blank to host' }).maxLength(12)
                .onChange((value: string) => this.roomCode = value)
              Flex({ wrap: FlexWrap.Wrap }) {
                ForEach(['na', 'eu', 'asia'], (region: string) => {
                  Button((this.hostRegion === region ? '✓ ' : '') + (region === 'na' ? 'North America' :
                    region === 'eu' ? 'Europe' : 'Asia')).onClick(() => this.hostRegion = region)
                }, (region: string) => region + this.hostRegion)
                Button(this.roomCode.trim() ? 'Join room' : 'Host room').onClick(() => this.startRoom())
              }
            }
          }
          if (this.roomActive || (this.roomOpen && this.roomNotice !== '')) {
            Text(this.roomNotice).fontColor(Color.White)
            if (this.roomActive) {
              Button('Leave room').onClick(() => this.room?.leave())
            }
          }
          if (this.podcastTitle) {
            Text(this.podcastTitle).fontColor(Color.White).fontSize(20)
          }
          if (this.duration > 0) {
            Slider({ value: this.elapsedMs, min: 0, max: this.duration }).onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                if (this.room) this.room.control(value);
                else this.player?.seek(Math.floor(value));
              }
            })
          }
          LibraryBrowser({ openMedia: (plan: LibraryPlan, headers: Record<string, string>, finished: () => void, resumeMs: number) => {
            this.open(plan.url, false, headers, false, false, finished, plan.fallback, resumeMs, plan);
          } }).visibility(this.showLibrary ? Visibility.Visible : Visibility.None)
          PodcastBrowser({ pageActive: this.showPodcasts && !this.inBackground, onLocal: (path: string, title: string, audio: boolean) => {
            this.podcastTitle = title;
            this.showPodcasts = false;
            this.open(path, true, {}, false, audio);
          }, onPlay: (address: string, title: string, audio: boolean, finished: () => void) => {
            this.podcastTitle = title;
            this.showPodcasts = false;
            this.open(address, false, {}, false, audio, finished);
          } }).visibility(this.showPodcasts ? Visibility.Visible : Visibility.None)
          if (this.status) { Text(this.status).fontColor(Color.White) }
        }.padding(12).width('100%')
      }.width(this.transport.width).height(this.transport.height).position({ x: this.transport.left, y: this.transport.top })
    }.backgroundColor(Color.Black).width('100%').height('100%')
    .onAreaChange((_: Area, area: Area) => {
      this.viewWidth = Number(area.width); this.viewHeight = Number(area.height);
      this.originX = Number(area.globalPosition.x); this.originY = Number(area.globalPosition.y);
      this.updateLayout();
    })
  }
}
