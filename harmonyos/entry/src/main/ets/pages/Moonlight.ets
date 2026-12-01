import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import * as moonlight from 'libpleazyng_games.so';
import {
  MoonlightAddress, MoonlightComputer, MoonlightGame, MoonlightHost, MoonlightLaunch, MoonlightPair
} from 'libpleazyng_games.so';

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
  @State private pin: string = '';
  @State private host: MoonlightHost | undefined = undefined;
  @State private games: MoonlightGame[] = [];
  @State private selected: MoonlightGame | undefined = undefined;
  @State private busy: boolean = false;
  @State private playing: boolean = false;
  @State private error: string = '';

  aboutToAppear(): void {
    this.pageCurrent = true;
    this.restore();
  }

  aboutToDisappear(): void {
    this.pageCurrent = false;
    this.lifecycle++;
    this.stop();
  }

  onPageHide(): void {
    this.stop();
  }

  private backgroundChanged(): void {
    if (this.background) this.stop();
  }

  private async restore(): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.directory = context.filesDir;
    try {
      const store = await preferences.getPreferences(context, 'moonlight_host');
      const address = await store.get('address', '');
      const port = await store.get('port', '47989');
      if (!this.pageCurrent) return;
      this.store = store;
      if (!this.address && typeof address === 'string') this.address = address;
      if (this.portText === '47989' && typeof port === 'string') this.portText = port;
    } catch (_) {}
  }

  private target(): MoonlightAddress {
    const input = this.address.trim();
    const address = input.startsWith('[') && input.endsWith(']') ? input.slice(1, -1) : input;
    const port = Number(this.portText);
    if (!/^[a-zA-Z0-9.:-]{1,253}$/.test(address) || !/^\d{1,5}$/.test(this.portText) || port < 1 ||
        port > 65535 || !this.directory) throw new Error('Enter a computer address and port.');
    return { address: address, port: port, directory: this.directory };
  }

  private computer(): MoonlightComputer {
    const target = this.target();
    if (!this.host) throw new Error('Connect to a computer first.');
    return { address: target.address, port: target.port, directory: target.directory, host: this.host.id };
  }

  private resetAddress(): void {
    this.host = undefined;
    this.games = [];
    this.error = '';
    this.pin = '';
  }

  private displayError(error: BusinessError): void {
    this.error = error.message || 'Moonlight could not connect.';
  }

  private async connect(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.resetAddress();
    const epoch = this.lifecycle;
    try {
      const target = this.target();
      const host = await moonlight.inspect(target);
      if (!this.pageCurrent || epoch !== this.lifecycle) return;
      this.host = host;
      if (this.store) {
        try {
          await this.store.put('address', target.address);
          await this.store.put('port', target.port.toString());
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
    const computer = this.computer();
    const request: MoonlightPair = {
      address: computer.address, port: computer.port, directory: computer.directory, host: computer.host, pin: this.pin
    };
    const epoch = this.lifecycle;
    this.busy = true;
    this.error = '';
    try {
      await moonlight.pair(request);
      if (!this.pageCurrent || epoch !== this.lifecycle) return;
      this.pin = '';
      this.host = await moonlight.inspect(computer);
      const games = await moonlight.games(computer);
      if (this.pageCurrent && epoch === this.lifecycle) this.games = games;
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
        game: this.selected.id, surface: this.surface.getXComponentSurfaceId()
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
        Text(this.selected?.title || 'Moonlight').fontSize(22).layoutWeight(1)
        if (this.selected) {
          Button('Disconnect').onClick(() => this.stop())
        }
      }.width('100%')
      if (this.selected) {
        Stack() {
          XComponent({ id: 'pleazyng-moonlight-picture', type: XComponentType.SURFACE, controller: this.surface })
            .width('100%').height('100%').onLoad(() => this.start()).onDestroy(() => this.stop())
          if (!this.playing) Text('Connecting to computer…').fontColor(Color.White)
        }.width('100%').layoutWeight(1).backgroundColor(Color.Black)
        Scroll() {
          Row({ space: 8 }) {
            Column({ space: 4 }) {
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
          TextInput({ text: this.address, placeholder: 'Sunshine or GameStream host' })
            .layoutWeight(1).enabled(!this.busy).onChange((value: string) => { this.address = value; this.resetAddress(); })
          TextInput({ text: this.portText, placeholder: '47989' }).type(InputType.Number)
            .width(90).enabled(!this.busy).onChange((value: string) => { this.portText = value; this.resetAddress(); })
        }
        Button('Connect').enabled(!this.busy).onClick(() => this.connect())
        if (this.host) {
          Text(this.host.name).fontSize(18)
          if (this.host.paired) {
            Button('Forget pairing').enabled(!this.busy).onClick(() => this.forget())
            List({ space: 6 }) {
              ForEach(this.games, (game: MoonlightGame) => {
                ListItem() {
                  Button(game.title).width('100%').enabled(!this.busy).onClick(() => {
                    this.error = '';
                    this.selected = game;
                  })
                }
              }, (game: MoonlightGame) => game.id)
            }.width('100%').layoutWeight(1)
          } else {
            Text('Select Pair, then enter this PIN on the host computer.')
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
