import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { hdrCapability } from '@kit.ArkGraphics2D';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import * as moonlight from 'libpleazyng_games.so';
import {
  MoonlightAddress, MoonlightComputer, MoonlightGame, MoonlightHost, MoonlightLaunch, MoonlightPair
} from 'libpleazyng_games.so';
import { Catalog, CatalogGame, SteamCatalog } from '../games/SteamCatalog';
import { SteamAccountPanel } from '../games/SteamAccountPanel';

interface GamePlayerParams {
  steam?: boolean;
}

@Entry
@Component
struct Moonlight {
  private surface: XComponentController = new XComponentController();
  private pageCurrent: boolean = false;
  private lifecycle: number = 0;
  private poll: number = -1;
  private session: number = 0;
  private directory: string = '';
  private store: preferences.Preferences | undefined;
  private steamCatalog: SteamCatalog = new SteamCatalog();
  private catalogEpoch: number = 0;
  @StorageProp('background') @Watch('backgroundChanged') private background: boolean = false;
  @State private address: string = '';
  @State private portText: string = '47989';
  @State private steam: boolean = false;
  @State private hostId: string = '';
  @State private steamAppId: string = '';
  @State private controllerOnly: boolean = false;
  @State private streamQuality: number = 0;
  @State private streamCodec: number = 0;
  @State private streamAudio: number = 0;
  @State private controllerCount: number = 1;
  @State private physicalControllers: boolean = false;
  @State private fallbackVideo: boolean = false;
  @State private fallbackAudio: boolean = false;
  @State private negotiated: string = '';
  @State private hdr10: boolean = false;
  @State private pyrowave: boolean = false;
  @State private hdrSupported: boolean = false;
  @State private pin: string = '';
  @State private host: MoonlightHost | undefined = undefined;
  @State private games: MoonlightGame[] = [];
  @State private selected: MoonlightGame | undefined = undefined;
  @State private busy: boolean = false;
  @State private playing: boolean = false;
  @State private microphoneState: number = 0;
  @State private microphoneRequest: boolean = false;
  @State private error: string = '';
  @State private catalogPanelOpen: boolean = false;
  @State private steamToolsOpen: boolean = false;
  @State private catalogRelay: string = '';
  @State private catalogBusy: boolean = false;
  @State private catalogPending: boolean = false;
  @State private catalogStatus: string = '';
  @State private catalogQuery: string = '';
  @State private catalog: Catalog | undefined = undefined;

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as GamePlayerParams | undefined;
    this.steam = params?.steam === true;
    this.hdrSupported = this.displaySupportsHdr();
    this.physicalControllers = moonlight.controllersAvailable();
    this.portText = this.defaultPort();
    this.pageCurrent = true;
    this.restore();
  }

  private displaySupportsHdr(): boolean {
    try {
      return display.getDefaultDisplaySync().hdrFormats.includes(hdrCapability.HDRFormat.VIDEO_HDR10);
    } catch (_) { return false; }
  }

  aboutToDisappear(): void {
    this.pageCurrent = false;
    this.cancelCatalog();
    this.suspend();
  }

  onPageHide(): void {
    this.suspend();
  }

  private backgroundChanged(): void {
    if (this.background) this.suspend();
  }

  private suspend(): void {
    if (this.steam) moonlight.cancelPairing();
    if (this.selected || this.session) this.stop();
    else {
      this.lifecycle++;
      this.busy = false;
    }
  }

  private defaultPort(): string {
    return this.steam ? '27036' : '47989';
  }

  private async restore(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.directory = context.filesDir;
    try {
      const store = await preferences.getPreferences(context, this.steam ? 'steam_host' : 'moonlight_host');
      const address = await store.get('address', '');
      const port = await store.get('port', this.defaultPort());
      const hint = await store.get('host', '');
      if (!this.pageCurrent) return;
      this.store = store;
      if (!this.address && typeof address === 'string') this.address = address;
      if (this.portText === this.defaultPort() && typeof port === 'string') this.portText = port;
      if (this.steam && !this.hostId && typeof hint === 'string' && this.address === address) this.hostId = hint;
    } catch (_) {}
  }

  private target(): MoonlightAddress {
    const input = this.address.trim();
    const address = input.startsWith('[') && input.endsWith(']') ? input.slice(1, -1) : input;
    const port = Number(this.portText);
    if (!/^[a-zA-Z0-9.:-]{1,253}$/.test(address) || !/^\d{1,5}$/.test(this.portText) || port < 1 ||
        port > 65535 || !this.directory) throw new Error('Enter a computer address and port.');
    return { address: address, port: port, directory: this.directory, steam: this.steam };
  }

  private computer(): MoonlightComputer {
    const target = this.target();
    if (!this.host) throw new Error('Connect to a computer first.');
    return { address: target.address, port: target.port, directory: target.directory, host: this.host.id,
      steam: this.steam };
  }

  private resetAddress(): void {
    this.host = undefined;
    this.games = [];
    this.error = '';
    this.pin = '';
  }

  private displayError(error: BusinessError): void {
    this.error = error.message || 'Could not connect to the gaming computer.';
  }

  private async connect(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.resetAddress();
    const epoch = this.lifecycle;
    try {
      const target = this.target();
      const request: MoonlightComputer = { address: target.address, port: target.port, directory: target.directory,
        host: this.hostId.trim(), steam: this.steam };
      const host = await moonlight.inspect(request);
      if (!this.pageCurrent || epoch !== this.lifecycle) return;
      this.host = host;
      if (this.store) {
        try {
          await this.store.put('address', target.address);
          await this.store.put('port', target.port.toString());
          if (this.steam) await this.store.put('host', host.id);
          await this.store.flush();
        } catch (_) {}
      }
      if (host.paired) {
        const games = await moonlight.games(this.computer());
        if (this.pageCurrent && epoch === this.lifecycle) this.games = games;
      } else if (this.pageCurrent && epoch === this.lifecycle) {
        this.pin = this.createPin();
      }
    } catch (error) {
      if (this.pageCurrent && epoch === this.lifecycle) this.displayError(error as BusinessError);
    } finally {
      if (this.pageCurrent && epoch === this.lifecycle) this.busy = false;
    }
  }

  private createPin(): string {
    // The PIN gates pairing. Use the OS cryptographic random source below.
    return moonlight.pin();
  }

  private async pair(): Promise<void> {
    if (this.busy || !this.host || !/^\d{4}$/.test(this.pin)) return;
    const epoch = this.lifecycle;
    this.busy = true;
    this.error = '';
    try {
      const computer = this.computer();
      const request: MoonlightPair = {
        address: computer.address, port: computer.port, directory: computer.directory, host: computer.host,
        pin: this.pin, steam: this.steam
      };
      await moonlight.pair(request);
      if (!this.pageCurrent || epoch !== this.lifecycle) return;
      const games = await moonlight.games(computer);
      if (this.pageCurrent && epoch === this.lifecycle && this.host) {
        this.pin = '';
        this.host = { id: this.host.id, name: this.host.name, paired: true };
        this.games = games;
      }
    } catch (error) {
      if (this.pageCurrent && epoch === this.lifecycle) {
        this.displayError(error as BusinessError);
        this.pin = this.createPin();
      }
    } finally {
      if (this.pageCurrent && epoch === this.lifecycle) this.busy = false;
    }
  }

  private async forget(): Promise<void> {
    if (this.busy || !this.host) return;
    this.busy = true;
    const epoch = this.lifecycle;
    try {
      await moonlight.forget(this.computer());
      if (!this.pageCurrent || epoch !== this.lifecycle || !this.host) return;
      this.host = { id: this.host.id, name: this.host.name, paired: false };
      this.games = [];
      this.pin = this.createPin();
    } catch (error) {
      if (this.pageCurrent && epoch === this.lifecycle) this.displayError(error as BusinessError);
    } finally {
      if (this.pageCurrent && epoch === this.lifecycle) this.busy = false;
    }
  }

  private async start(): Promise<void> {
    if (!this.selected || this.busy || this.background) return;
    const epoch = this.lifecycle;
    this.busy = true;
    try {
      const computer = this.computer();
      const balanced = this.fallbackVideo || this.controllerOnly || this.streamQuality === 0;
      const request: MoonlightLaunch = {
        address: computer.address, port: computer.port, directory: computer.directory, host: computer.host,
        game: this.selected.id, surface: this.controllerOnly ? '' : this.surface.getXComponentSurfaceId(),
        steam: this.steam, controllerOnly: this.controllerOnly, compatibility: this.fallbackVideo,
        hdr10: this.hdr10 && !this.fallbackVideo && this.displaySupportsHdr(),
        pyrowave: this.pyrowave && !this.fallbackVideo,
        width: !balanced && this.streamQuality === 2 ? 3840 : 1920,
        height: !balanced && this.streamQuality === 2 ? 2160 : 1080,
        fps: !balanced && this.streamQuality === 1 ? 120 : 60,
        bitrate: this.steam ? (!balanced && this.streamQuality === 2 ? 36000 : 15000) :
          (!balanced && this.streamQuality === 2 ? 60000 : 30000),
        codec: ['automatic', 'h264', 'hevc', 'av1'][this.streamCodec],
        audioChannels: this.fallbackAudio ? 2 : [2, 4, 6, 8][this.streamAudio], controllers: this.controllerCount
      };
      const session = await moonlight.start(request);
      if (!this.pageCurrent || epoch !== this.lifecycle || this.background) {
        moonlight.stop(session);
        return;
      }
      this.session = session;
      this.poll = setInterval(() => {
        const state = moonlight.state(session);
        if (state === -3 && !this.fallbackVideo) {
          clearInterval(this.poll);
          this.poll = -1;
          moonlight.stop(session);
          this.session = 0;
          this.playing = false;
          this.negotiated = '';
          this.fallbackVideo = true;
          this.start();
          return;
        }
        if (state === -6 && this.streamAudio > 0 && !this.fallbackAudio) {
          clearInterval(this.poll);
          this.poll = -1;
          moonlight.stop(session);
          this.session = 0;
          this.playing = false;
          this.negotiated = '';
          this.fallbackAudio = true;
          this.start();
          return;
        }
        if (state < 0 || state === 2) {
          this.stop();
          if (state < 0) this.error = 'The game connection ended before playback could continue.';
        } else {
          this.playing = state === 1;
          if (this.playing && !this.controllerOnly) {
            const actual = moonlight.streamInfo(session);
            this.negotiated = `${actual.width} × ${actual.height} · ${actual.fps.toFixed(1)} fps · ` +
              `${actual.codec} · ${actual.audioChannels} audio channels · ${actual.droppedFrames} dropped frames`;
          }
          if (this.steam && !this.controllerOnly) {
            this.microphoneState = moonlight.microphoneState(session);
          }
        }
      }, 200);
    } catch (error) {
      if (this.pageCurrent && epoch === this.lifecycle) {
        this.stop();
        this.displayError(error as BusinessError);
      }
    } finally {
      if (this.pageCurrent && epoch === this.lifecycle) this.busy = false;
    }
  }

  private stop(): void {
    if (!this.selected && !this.session) return;
    this.lifecycle++;
    if (this.poll !== -1) clearInterval(this.poll);
    this.poll = -1;
    moonlight.stop(this.session);
    this.session = 0;
    this.selected = undefined;
    this.playing = false;
    this.fallbackVideo = false;
    this.fallbackAudio = false;
    this.negotiated = '';
    this.microphoneState = 0;
    this.microphoneRequest = false;
    this.busy = false;
  }

  private async toggleMicrophone(): Promise<void> {
    const session = this.session;
    const epoch = this.lifecycle;
    if (!session || !this.playing || this.microphoneRequest || this.background) return;
    if (this.microphoneState >= 2) {
      moonlight.setMicrophone(session, false);
      this.microphoneState = moonlight.microphoneState(session);
      return;
    }
    this.microphoneRequest = true;
    this.error = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const permissions = await abilityAccessCtrl.createAtManager().requestPermissionsFromUser(
        context, ['ohos.permission.MICROPHONE']);
      if (!this.pageCurrent || this.background || this.session !== session || this.lifecycle !== epoch) return;
      if (permissions.authResults[0] !== 0 || !moonlight.setMicrophone(session, true)) {
        this.error = 'The microphone could not be shared.';
      }
      this.microphoneState = moonlight.microphoneState(session);
    } catch (_) {
      if (this.session === session) this.error = 'The microphone could not be shared.';
    } finally {
      if (this.session === session) this.microphoneRequest = false;
    }
  }

  private cancelCatalog(): void {
    this.catalogEpoch++;
    this.steamCatalog.cancel();
    this.catalogBusy = false;
    this.catalogPending = false;
  }

  private async linkCatalog(): Promise<void> {
    if (this.catalogBusy) return;
    this.catalogBusy = true;
    this.catalogStatus = '';
    const epoch = this.catalogEpoch;
    try {
      const link = await this.steamCatalog.begin(this.catalogRelay);
      if (!this.pageCurrent || this.catalogEpoch !== epoch) return;
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(link, { appLinkingOnly: false });
      if (this.pageCurrent && this.catalogEpoch === epoch) {
        this.catalogPending = true;
        this.catalogStatus = 'After signing in, return here and select Finish sign-in.';
      }
    } catch (error) {
      if (this.pageCurrent && this.catalogEpoch === epoch) this.catalogStatus = (error as BusinessError).message;
    } finally {
      if (this.catalogEpoch === epoch) this.catalogBusy = false;
    }
  }

  private async updateCatalog(finish: boolean): Promise<void> {
    if (this.catalogBusy) return;
    this.catalogBusy = true;
    this.catalogStatus = '';
    const epoch = this.catalogEpoch;
    try {
      const library = finish ? await this.steamCatalog.complete() : await this.steamCatalog.refresh();
      if (!this.pageCurrent || this.catalogEpoch !== epoch) return;
      if (library) {
        this.catalog = library;
        this.catalogPending = false;
        this.catalogStatus = !library.visible ? 'Steam did not share the library.' :
          library.truncated ? 'The relay returned the first 2,000 games.' : '';
      } else {
        this.catalogStatus = 'Sign-in is still pending. Try again after Steam confirms.';
      }
    } catch (error) {
      if (this.pageCurrent && this.catalogEpoch === epoch) {
        this.catalogPending = false;
        this.catalogStatus = (error as BusinessError).message;
      }
    } finally {
      if (this.catalogEpoch === epoch) this.catalogBusy = false;
    }
  }

  private async unlinkCatalog(): Promise<void> {
    this.cancelCatalog();
    this.catalog = undefined;
    this.catalogQuery = '';
    this.catalogStatus = '';
    this.catalogBusy = true;
    const epoch = this.catalogEpoch;
    try {
      await this.steamCatalog.unlink();
    } catch (error) {
      if (this.pageCurrent && this.catalogEpoch === epoch) this.catalogStatus = (error as BusinessError).message;
    } finally {
      if (this.catalogEpoch === epoch) this.catalogBusy = false;
    }
  }

  private catalogGames(): CatalogGame[] {
    const query = this.catalogQuery.trim().toLowerCase();
    const games = this.catalog?.games ?? [];
    return query ? games.filter((game: CatalogGame) => game.name.toLowerCase().includes(query)) : games;
  }

  @Builder
  private catalogPanel() {
    Column({ space: 10 }) {
      if (!this.catalog) {
        Text('Link the Steam account through your Pleazyng relay. Pair a computer separately to play.')
        TextInput({ text: this.catalogRelay, placeholder: 'https://your-pleazyng-relay' })
          .enabled(!this.catalogBusy && !this.catalogPending).onChange((value: string) => { this.catalogRelay = value; })
        Row({ space: 8 }) {
          if (this.catalogPending) {
            Button('Finish sign-in').enabled(!this.catalogBusy).onClick(() => this.updateCatalog(true))
            Button('Cancel').onClick(() => this.cancelCatalog())
          } else {
            Button('Sign in with Steam').enabled(!this.catalogBusy).onClick(() => this.linkCatalog())
          }
        }
      } else {
        Row({ space: 8 }) {
          Button('Refresh').enabled(!this.catalogBusy).onClick(() => this.updateCatalog(false))
          Button('Disconnect Steam account').enabled(!this.catalogBusy).onClick(() => this.unlinkCatalog())
          Button('Cloud and Families').enabled(!this.catalogBusy && !!this.steamCatalog.linkedAccount())
            .onClick(() => { this.steamToolsOpen = true; })
        }
        TextInput({ text: this.catalogQuery, placeholder: 'Search your Steam games' })
          .onChange((value: string) => { this.catalogQuery = value; })
        if (!this.host?.paired) Text('Pair a Steam computer to launch a game.')
        List({ space: 6 }) {
          ForEach(this.catalogGames(), (game: CatalogGame) => {
            ListItem() {
              Button(game.name).width('100%').enabled(!!this.host?.paired && !this.busy).onClick(() => {
                this.error = '';
                this.selected = { id: game.appId.toString(), title: game.name };
                if (this.controllerOnly) this.start();
              })
            }
          }, (game: CatalogGame) => game.appId.toString())
        }.width('100%').layoutWeight(1)
      }
      if (this.catalogStatus) Text(this.catalogStatus)
      if (this.catalogBusy) LoadingProgress().width(28).height(28)
    }.width('100%').layoutWeight(1)
  }

  onBackPress(): boolean {
    if (this.steamToolsOpen) {
      this.steamToolsOpen = false;
      return true;
    }
    if (!this.selected) return false;
    this.stop();
    return true;
  }

  @Builder
  private control(label: string, button: string) {
    Button(label).enabled(this.playing)
      .onTouch((event: TouchEvent) => {
        if (!this.session || !this.playing) return;
        if (event.type === TouchType.Down) moonlight.button(this.session, button, true);
        if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          moonlight.button(this.session, button, false);
        }
      })
  }

  @Builder
  private stick(label: string, prefix: string) {
    Stack() {
      Text(label).fontSize(14)
    }.width(76).height(76).borderRadius(38).backgroundColor('#333D4F').onTouch((event: TouchEvent) => {
      if (!this.session || !this.playing) return;
      if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        moonlight.axis(this.session, prefix + 'X', 0);
        moonlight.axis(this.session, prefix + 'Y', 0);
        return;
      }
      if (!event.touches.length) return;
      const first = event.touches[0];
      moonlight.axis(this.session, prefix + 'X', Math.max(-1, Math.min(1, (first.x - 38) / 38)));
      moonlight.axis(this.session, prefix + 'Y', Math.max(-1, Math.min(1, (first.y - 38) / 38)));
    })
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Button('Back').onClick(() => {
          if (this.steamToolsOpen) this.steamToolsOpen = false;
          else if (this.selected) this.stop();
          else this.getUIContext().getRouter().back();
        })
        Text(this.selected?.title || (this.steam ? 'Steam Remote Play' : 'Moonlight')).fontSize(22).layoutWeight(1)
        if (this.selected && this.playing && this.microphoneState > 0) {
          Button(this.microphoneState === 3 ? 'Mute microphone' :
            this.microphoneState === 2 ? 'Cancel microphone' : 'Share microphone')
            .enabled(!this.microphoneRequest).onClick(() => this.toggleMicrophone())
        }
        if (this.selected) {
          Button('Disconnect').onClick(() => this.stop())
        }
        if (this.steam && !this.selected && !this.steamToolsOpen) {
          Button(this.catalogPanelOpen ? 'Gaming computer' : 'Steam account')
            .onClick(() => { this.catalogPanelOpen = !this.catalogPanelOpen; })
        }
      }.width('100%')
      if (this.selected) {
        if (this.fallbackVideo) {
          Text('Using compatible H.264 SDR at 1080p / 60 fps after the selected video path failed.').fontSize(12)
        }
        if (this.fallbackAudio) {
          Text('Using stereo because the selected surround format could not be opened.').fontSize(12)
        }
        if (this.negotiated) Text(this.negotiated).fontSize(12)
        if (this.controllerOnly) {
          Text(this.playing ? 'Controller connected' : 'Connecting controller…').layoutWeight(1)
        } else {
          Stack() {
            XComponent({ id: 'pleazyng-moonlight-picture', type: XComponentType.SURFACE, controller: this.surface })
              .width('100%').height('100%').onLoad(() => this.start()).onDestroy(() => this.stop())
            if (!this.playing) Text('Connecting to computer…').fontColor(Color.White)
          }.width('100%').layoutWeight(1).backgroundColor(Color.Black)
        }
        Scroll() {
          Row({ space: 8 }) {
            Column({ space: 4 }) {
              Row({ space: 4 }) {
                this.control('LT', 'leftTrigger')
                this.control('RT', 'rightTrigger')
              }
              this.control('↑', 'dpadUp')
              Row({ space: 4 }) { this.control('←', 'dpadLeft')
                this.control('→', 'dpadRight') }
              this.control('↓', 'dpadDown')
            }
            this.stick('Left stick', 'leftStick')
            Column({ space: 4 }) {
              Row({ space: 4 }) { this.control('LB', 'leftBumper')
                this.control('RB', 'rightBumper') }
              Row({ space: 4 }) { this.control('Back', 'back')
                this.control('Start', 'start') }
            }
            this.stick('Right stick', 'rightStick')
            Column({ space: 4 }) {
              Row({ space: 4 }) { this.control('Y', 'y')
                this.control('X', 'x') }
              Row({ space: 4 }) { this.control('B', 'b')
                this.control('A', 'a') }
            }
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      } else if (this.steamToolsOpen) {
        SteamAccountPanel({ catalog: this.steamCatalog })
      } else if (this.catalogPanelOpen && this.steam) {
        this.catalogPanel()
      } else {
        Row({ space: 8 }) {
          TextInput({ text: this.address, placeholder: this.steam ? 'Steam computer' : 'Sunshine or GameStream host' })
            .layoutWeight(1).enabled(!this.busy).onChange((value: string) => {
              this.address = value;
              this.hostId = '';
              this.resetAddress();
            })
          TextInput({ text: this.portText, placeholder: this.defaultPort() }).type(InputType.Number)
            .width(90).enabled(!this.busy).onChange((value: string) => {
              this.portText = value;
              this.hostId = '';
              this.resetAddress();
            })
        }
        if (this.steam) {
          TextInput({ text: this.hostId, placeholder: 'Steam host ID (optional on your LAN)' }).type(InputType.Number)
            .enabled(!this.busy).onChange((value: string) => { this.hostId = value; this.resetAddress(); })
        }
        Button('Connect').enabled(!this.busy).onClick(() => this.connect())
        if (this.host) {
          Text(this.host.name).fontSize(18)
          if (this.host.paired) {
            Button('Forget pairing').enabled(!this.busy).onClick(() => this.forget())
            if (this.steam) {
              Row({ space: 8 }) {
                Text('Use as controller').layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.controllerOnly })
                  .enabled(!this.busy).onChange((value: boolean) => { this.controllerOnly = value; })
              }
              if (!this.controllerOnly) {
                Row({ space: 8 }) {
                  Text('Pyrowave (experimental)').layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.pyrowave }).enabled(!this.busy)
                    .onChange((value: boolean) => { this.pyrowave = value })
                }
                if (this.pyrowave) {
                  Text('Pyrowave needs a compatible Vulkan GPU and can use 5–10× more bandwidth.').fontSize(12)
                }
              }
              Row({ space: 8 }) {
                TextInput({ text: this.steamAppId, placeholder: 'Steam App ID' }).type(InputType.Number)
                  .layoutWeight(1).onChange((value: string) => { this.steamAppId = value; })
                Button('Launch game').enabled(!this.busy && /^[1-9][0-9]{0,9}$/.test(this.steamAppId)).onClick(() => {
                  this.error = '';
                  this.selected = { id: this.steamAppId, title: 'Steam game' };
                  if (this.controllerOnly) this.start();
                })
              }
            }
            if (!this.controllerOnly) {
              if (this.hdrSupported) {
                Row({ space: 8 }) {
                  Text('HDR10').layoutWeight(1)
                  Toggle({ type: ToggleType.Switch, isOn: this.hdr10 }).enabled(!this.busy)
                    .onChange((value: boolean) => { this.hdr10 = value })
                }
              }
              Select([{ value: '1080p at 60 fps' }, { value: '1080p at 120 fps' }, { value: '4K at 60 fps' }])
                .selected(this.streamQuality).enabled(!this.busy).onSelect((index: number) => {
                  this.streamQuality = index;
                })
              if (!this.steam) {
                Select([{ value: 'Automatic codec' }, { value: 'H.264' }, { value: 'HEVC / H.264' },
                  { value: 'AV1 / H.264' }]).selected(this.streamCodec).enabled(!this.busy)
                  .onSelect((index: number) => { this.streamCodec = index; })
              }
              Select(this.steam ? [{ value: 'Stereo' }, { value: 'Quadraphonic' }, { value: '5.1 surround' }] :
                [{ value: 'Stereo' }, { value: 'Quadraphonic' }, { value: '5.1 surround' }, { value: '7.1 surround' }])
                .selected(this.streamAudio).enabled(!this.busy)
                .onSelect((index: number) => { this.streamAudio = index; })
              if (this.streamAudio > 0) {
                Text('Surround requires a compatible audio output. The device may downmix to stereo.').fontSize(12)
              }
            }
            if (this.physicalControllers) {
              Select([{ value: '1 controller' }, { value: '2 controllers' }, { value: '3 controllers' },
                { value: '4 controllers' }]).selected(this.controllerCount - 1).enabled(!this.busy)
                .onSelect((index: number) => { this.controllerCount = index + 1; })
              Text('Physical controller buttons and sticks are supported. Rumble and motion are unavailable.').fontSize(12)
            }
            List({ space: 6 }) {
              ForEach(this.games, (game: MoonlightGame) => {
                ListItem() {
                  Button(game.title).width('100%').enabled(!this.busy).onClick(() => {
                    this.error = '';
                    this.selected = game;
                    if (this.controllerOnly) this.start();
                  })
                }
              }, (game: MoonlightGame) => game.id)
            }.width('100%').layoutWeight(1)
          } else {
            Text(this.steam ? 'Select Pair, then enter this PIN in Steam → Settings → Remote Play → Pair Steam Link.' :
              'Select Pair, then enter this PIN on the host computer.')
            Text(this.pin).fontSize(32)
            Button('Pair').enabled(!this.busy && !!this.pin).onClick(() => this.pair())
          }
        }
        if (this.busy) Text('Waiting for computer…').fontSize(14)
      }
      if (this.error) Text(this.error).fontColor('#C0392B')
    }.padding(16).width('100%').height('100%')
  }
}
