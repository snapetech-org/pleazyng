import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import * as moonlight from 'libpleazyng_games.so';
import {
  MoonlightAddress, MoonlightComputer, MoonlightGame, MoonlightHost, MoonlightLaunch, MoonlightPair
} from 'libpleazyng_games.so';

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
  @StorageProp('background') @Watch('backgroundChanged') private background: boolean = false;
  @State private address: string = '';
  @State private portText: string = '47989';
  @State private steam: boolean = false;
  @State private hostId: string = '';
  @State private steamAppId: string = '';
  @State private controllerOnly: boolean = false;
  @State private pin: string = '';
  @State private host: MoonlightHost | undefined = undefined;
  @State private games: MoonlightGame[] = [];
  @State private selected: MoonlightGame | undefined = undefined;
  @State private busy: boolean = false;
  @State private playing: boolean = false;
  @State private error: string = '';

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as GamePlayerParams | undefined;
    this.steam = params?.steam === true;
    this.portText = this.defaultPort();
    this.pageCurrent = true;
    this.restore();
  }

  aboutToDisappear(): void {
    this.pageCurrent = false;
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
      const request: MoonlightLaunch = {
        address: computer.address, port: computer.port, directory: computer.directory, host: computer.host,
        game: this.selected.id, surface: this.controllerOnly ? '' : this.surface.getXComponentSurfaceId(),
        steam: this.steam, controllerOnly: this.controllerOnly
      };
      const session = await moonlight.start(request);
      if (!this.pageCurrent || epoch !== this.lifecycle || this.background) {
        moonlight.stop(session);
        return;
      }
      this.session = session;
      this.poll = setInterval(() => {
        const state = moonlight.state(session);
        if (state < 0 || state === 2) {
          this.stop();
          if (state < 0) this.error = 'The game connection ended before playback could continue.';
        } else {
          this.playing = state === 1;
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
    this.busy = false;
  }

  onBackPress(): boolean {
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
          if (this.selected) this.stop();
          else this.getUIContext().getRouter().back();
        })
        Text(this.selected?.title || (this.steam ? 'Steam Remote Play' : 'Moonlight')).fontSize(22).layoutWeight(1)
        if (this.selected) {
          Button('Disconnect').onClick(() => this.stop())
        }
      }.width('100%')
      if (this.selected) {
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
