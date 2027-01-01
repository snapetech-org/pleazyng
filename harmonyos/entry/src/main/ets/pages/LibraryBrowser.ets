import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { LibraryPlan, Entry, Library, TimerChange, TvRow } from './Library';
import { PrivateConnection, PrivateProfile, PrivateRoute } from './PrivateConnection';

@Component
export struct LibraryBrowser {
  openMedia: (plan: LibraryPlan, headers: Record<string, string>, finished: () => void, resumeMs: number) => void = () => {};
  @State private address: string = '';
  @State private user: string = '';
  @State private credential: string = '';
  @State private provider: string = 'Jellyfin';
  @State private privateProvider: string = 'None';
  @State private privateConfig: string = '';
  @State private privateControl: string = '';
  @State private rememberPrivate: boolean = true;
  @State private privateStatus: string = '';
  @State private approvalUrl: string = '';
  @State private pairingImage: string = '';
  @State private pairingBusy: boolean = false;
  @State private busy: boolean = false;
  @State private connected: boolean = false;
  @State private entries: Entry[] = [];
  @State private hasMore: boolean = false;
  @State private depth: number = 0;
  @State private message: string = '';
  @State private tvOpen: boolean = false;
  @State private tvTimers: boolean = false;
  @State private tvRows: TvRow[] = [];
  @State private tvStart: number = 0;
  @State private tvMore: boolean = false;
  @State private tvQuestion: string = '';
  private confirmation?: TimerChange;
  private server?: Library;
  private generation: number = 0;
  private parents: string[] = [];
  private start: number = 0;
  private context?: common.UIAbilityContext;
  private profile?: PrivateProfile;
  private route?: PrivateRoute;
  private routeToken: string = '';
  private routeKey: string = '';
  private pairingToken: string = '';
  private pairingGeneration: number = 0;

  async aboutToAppear(): Promise<void> {
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const saved = await PrivateConnection.load(this.context);
      if (saved) {
        this.profile = saved;
        this.address = saved.address;
        this.privateProvider = saved.provider;
        this.privateControl = saved.control;
        this.privateConfig = saved.config;
        this.privateStatus = 'Saved private connection loaded from encrypted device storage.';
      }
    } catch (_) { this.privateStatus = 'Saved private connection could not be opened. Re-enter its settings.'; }
  }

  private chooseProvider(name: string): void {
    this.provider = name;
    this.credential = '';
    this.user = '';
    this.message = '';
    this.approvalUrl = '';
  }

  aboutToDisappear(): void {
    this.generation++;
    this.closeGuide();
    this.server = undefined;
    this.cancelPairing();
  }

  private disconnect(): void {
    this.generation++;
    if (this.routeToken) void PrivateConnection.stop(this.routeToken).catch(() => {});
    this.routeToken = '';
    this.route = undefined;
    this.routeKey = '';
    this.closeGuide();
    this.server = undefined;
    this.busy = false;
    this.connected = false;
    this.credential = '';
    this.entries = [];
    this.parents = [];
    this.depth = 0;
    this.hasMore = false;
    this.message = '';
  }

  private async importWireGuardQr(): Promise<void> {
    if (!this.context || this.busy) return;
    try {
      const files = await new picker.DocumentViewPicker(this.context).select({ maxSelectNumber: 1 });
      if (files.length !== 1) return;
      const file = fileIo.openSync(files[0].uri, fileIo.OpenMode.READ_ONLY);
      try {
        const size = Number(fileIo.statSync(file.fd).size);
        if (size < 1 || size > 11 * 1024 * 1024) throw new Error('Choose a clear QR image smaller than 11 MB.');
        const bytes = new ArrayBuffer(size);
        const read = fileIo.readSync(file.fd, bytes, { offset: 0, length: size });
        if (read !== size) throw new Error('The QR image could not be read.');
        const encoded = await new util.Base64Helper().encodeToString(new Uint8Array(bytes));
        this.privateConfig = await PrivateConnection.decodeWireGuardQr(encoded);
        this.privateProvider = 'WireGuard';
        this.privateStatus = 'WireGuard QR imported. Check the server address, then connect.';
      } finally { fileIo.closeSync(file.fd); }
    } catch (_) { this.privateStatus = 'Could not import that WireGuard QR image.'; }
  }

  private cancelPairing(): void {
    this.pairingGeneration++;
    if (this.pairingToken) void PrivateConnection.request({ op: 'cancel', token: this.pairingToken }).catch(() => {});
    this.pairingToken = '';
    this.pairingBusy = false;
    this.pairingImage = '';
  }

  private async pairTailcat(): Promise<void> {
    if (this.pairingBusy) { this.cancelPairing(); return; }
    const generation = ++this.pairingGeneration;
    this.pairingBusy = true;
    this.privateStatus = 'Preparing a one-time Tailcat phone pairing code.';
    try {
      const started = await PrivateConnection.request({ op: 'receive' });
      if (generation !== this.pairingGeneration) {
        if (typeof started.id === 'string') await PrivateConnection.request({ op: 'cancel', token: started.id });
        return;
      }
      if (typeof started.id !== 'string' || typeof started.image !== 'string') throw new Error('Pairing unavailable.');
      this.pairingToken = started.id;
      this.pairingImage = 'data:image/png;base64,' + started.image;
      this.privateStatus = 'Scan this one-time QR with Pleazyng on your phone.';
      for (let attempt = 0; attempt < 160 && generation === this.pairingGeneration; attempt++) {
        await new Promise<void>((resolve) => setTimeout(resolve, 1100));
        const received = await PrivateConnection.request({ op: 'poll', token: started.id });
        if (typeof received.address !== 'string' || typeof received.config !== 'string') continue;
        this.address = received.address;
        this.privateProvider = 'Tailcat';
        this.privateConfig = received.config;
        this.privateStatus = 'Tailcat setup received over its one-time private pairing channel.';
        this.pairingToken = '';
        this.pairingImage = '';
        this.pairingBusy = false;
        return;
      }
      if (generation === this.pairingGeneration) this.privateStatus = 'Pairing code expired. Create a new code to try again.';
    } catch (_) {
      if (generation === this.pairingGeneration) this.privateStatus = 'Could not pair this device.';
    } finally {
      if (generation === this.pairingGeneration) this.pairingBusy = false;
      if (this.pairingToken) {
        await PrivateConnection.request({ op: 'cancel', token: this.pairingToken }).catch(() => {});
        this.pairingToken = '';
      }
    }
  }

  private async openApproval(): Promise<void> {
    if (!this.context || !this.approvalUrl) return;
    try {
      const url = new URL(this.approvalUrl);
      if (url.protocol !== 'https:' || url.username || url.password || url.hash || url.search)
        throw new Error('Invalid approval address.');
      await this.context.openLink(url.href);
    } catch (_) {
      this.privateStatus = 'Could not open the Tailscale approval page. Copy the HTTPS address and open it in a browser.';
    }
  }

  private closeGuide(): void {
    this.server?.invalidateDvr();
    this.tvOpen = false;
    this.tvQuestion = '';
    this.tvRows = [];
    this.confirmation = undefined;
    this.message = '';
  }

  private async guide(timers: boolean, offset: number): Promise<void> {
    const server = this.server;
    if (!server || this.busy) return;
    this.closeGuide();
    this.busy = true;
    this.tvOpen = true;
    this.tvStart = offset;
    this.tvMore = false;
    this.tvTimers = timers;
    try {
      const page = await server.tvPage(timers, offset);
      if (server !== this.server) return;
      this.tvRows = page.rows;
      this.tvMore = page.more;
      if (!this.tvRows.length) this.message = 'No programs on this page.';
    } catch (_) {
      if (server === this.server) this.message = 'Check the guide, tuner and server permissions.';
    } finally { if (server === this.server) this.busy = false; }
  }

  private async reviewTimer(row: TvRow): Promise<void> {
    const server = this.server;
    if (!server || this.busy) return;
    this.busy = true;
    this.message = '';
    try {
      const change = await server.timerChange(row, this.tvTimers);
      if (server !== this.server) return;
      this.confirmation = change;
      this.tvQuestion = change.title;
    } catch (_) {
      if (server === this.server) this.message = 'Refresh the guide before scheduling this program.';
    } finally { if (server === this.server) this.busy = false; }
  }

  private async confirmTimer(): Promise<void> {
    const server = this.server;
    const plan = this.confirmation;
    if (!server || !plan || this.busy) return;
    this.confirmation = undefined;
    this.tvQuestion = '';
    this.busy = true;
    try {
      await plan.commit();
      if (server !== this.server) return;
      this.busy = false;
      await this.guide(true, 0);
    } catch (_) {
      if (server === this.server) {
        this.closeGuide();
        this.message = 'Check scheduled recordings before trying again.';
        this.busy = false;
      }
    }
  }

  private async load(parent: string, start: number, ancestors: string[]): Promise<void> {
    const server = this.server;
    if (!server) return;
    const generation = ++this.generation;
    this.busy = true;
    this.message = '';
    try {
      const page = await server.browse(parent, start);
      if (generation !== this.generation) return;
      this.entries = start ? this.entries.concat(page.entries) : page.entries;
      this.parents = ancestors;
      this.depth = ancestors.length;
      this.start = start;
      this.hasMore = page.more;
      this.connected = true;
    } catch (_) { if (generation === this.generation) this.message = 'Unable to read this library.'; }
    finally { if (generation === this.generation) this.busy = false; }
  }

  private play(server: Library, item: Entry): void {
    const plan = server.playbackPlan(item);
    const report = plan.report;
    plan.report = (url: string, state: string, time: number, duration: number): void => {
      if (this.server !== server) return;
      if (state === 'playing' || state === 'paused') server.savePosition(item, time, duration);
      report(url, state, time, duration);
    };
    this.openMedia(plan, server.headers(), () => {
      if (this.server !== server) return;
      const completed = server.markComplete(item);
      this.entries = this.entries.map((row: Entry): Entry => {
        if (row.id !== item.id || row.sourceId !== item.sourceId) return row;
        return completed;
      });
    }, server.resumePosition(item));
  }

  private async connect(): Promise<void> {
    const generation = ++this.generation;
    this.busy = true;
    this.message = '';
    try {
      let privateRoute = this.route;
      let activeProfile: PrivateProfile | undefined;
      if (this.privateProvider !== 'None') {
        const serverAddress = new URL(this.address.trim());
        if (serverAddress.protocol !== 'https:' || serverAddress.username || serverAddress.password ||
            serverAddress.search || serverAddress.hash) throw new Error('Private servers must use a clean HTTPS address.');
        if (this.privateProvider === 'Tailscale or Headscale' && this.privateControl.trim()) {
          const control = new URL(this.privateControl.trim());
          if (control.protocol !== 'https:' || control.username || control.password || control.search || control.hash)
            throw new Error('Headscale control addresses must use a clean HTTPS URL.');
        }
        if (this.privateProvider === 'WireGuard' && !this.privateConfig.trim()) throw new Error('Paste or import a WireGuard client configuration.');
        if (this.privateProvider === 'Tailcat' && !this.privateConfig.trim()) throw new Error('Enter or pair a Tailcat listener address.');
        activeProfile = {
          version: 1, provider: this.privateProvider, address: serverAddress.href,
          control: this.privateControl.trim(), config: this.privateConfig.trim(),
          state: this.profile?.provider === this.privateProvider && this.profile.address === serverAddress.href &&
              this.profile.control === this.privateControl.trim() && this.profile.config === this.privateConfig.trim()
            ? this.profile.state : ''
        };
        const nextRouteKey = [activeProfile.provider, activeProfile.address, activeProfile.control, activeProfile.config].join('|');
        if (this.routeToken && this.routeKey !== nextRouteKey) {
          await PrivateConnection.stop(this.routeToken).catch(() => {});
          this.routeToken = '';
          this.route = undefined;
          privateRoute = undefined;
        }
        if (privateRoute && this.routeToken) {
          if (this.privateProvider === 'Tailscale or Headscale') {
            const status = await PrivateConnection.status(this.routeToken);
            if (status.ready !== true) {
              this.approvalUrl = typeof status.url === 'string' && status.url.startsWith('https://') ? status.url : '';
              this.privateStatus = this.approvalUrl ? 'Approve this device, then return and press Connect again.' :
                'Waiting for the private connection to become ready.';
              return;
            }
            this.approvalUrl = '';
            if (typeof status.state === 'string' && status.state.length <= 50000) activeProfile.state = status.state;
          }
        } else {
          privateRoute = await PrivateConnection.start(activeProfile);
          this.route = privateRoute;
          this.routeToken = privateRoute.token;
          this.routeKey = nextRouteKey;
          if (this.privateProvider === 'Tailscale or Headscale') {
            const status = await PrivateConnection.status(this.routeToken);
            if (status.ready !== true) {
              this.approvalUrl = typeof status.url === 'string' && status.url.startsWith('https://') ? status.url : '';
              this.privateStatus = this.approvalUrl ? 'Approve this device, then return and press Connect again.' :
                'Waiting for Tailscale or Headscale approval.';
              if (this.rememberPrivate && this.context) await PrivateConnection.save(this.context, activeProfile);
              return;
            }
            this.approvalUrl = '';
            if (typeof status.state === 'string' && status.state.length <= 50000) activeProfile.state = status.state;
          }
        }
        this.privateStatus = 'Private route active. Requests stay on this route and fail closed if it drops.';
        if (this.context) await PrivateConnection.save(this.context, this.rememberPrivate ? activeProfile : undefined);
        this.profile = activeProfile;
      } else {
        if (this.routeToken) await PrivateConnection.stop(this.routeToken).catch(() => {});
        this.routeToken = '';
        this.route = undefined;
        this.routeKey = '';
        privateRoute = undefined;
        if (this.context) {
          await PrivateConnection.save(this.context, undefined);
          this.profile = undefined;
        }
      }
      const server = new Library(this.address, this.provider === 'Plex', privateRoute);
      await server.login(this.user, this.credential);
      if (generation !== this.generation) return;
      this.server = server;
      await this.load('', 0, []);
      if (this.connected) this.credential = '';
    } catch (_) {
      if (generation === this.generation) this.message = 'Unable to sign in. Check the server and private connection settings.';
      if (this.routeToken) void PrivateConnection.stop(this.routeToken).catch(() => {});
      this.routeToken = '';
      this.route = undefined;
      this.routeKey = '';
    }
    finally { if (generation === this.generation) this.busy = false; }
  }

  build() {
    Column({ space: 6 }) {
      if (!this.connected) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(['Jellyfin', 'Emby', 'Plex'], (name: string) => {
            Button(name).enabled(!this.busy && this.provider !== name).onClick(() => this.chooseProvider(name))
          })
        }
        TextInput({ text: this.address, placeholder: 'Server address' }).onChange((s: string) => this.address = s)
        if (this.provider !== 'Plex') { TextInput({ text: this.user, placeholder: 'Username' }).onChange((s: string) => this.user = s) }
        TextInput({ text: this.credential, placeholder: this.provider === 'Plex' ? 'Plex access token' : 'Password' })
          .type(InputType.Password).onChange((s: string) => this.credential = s)
        Text('Private connection').fontSize(18).fontWeight(FontWeight.Medium)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(['None', 'WireGuard', 'Tailscale or Headscale', 'Tailcat'], (name: string) => {
            Button(name).enabled(!this.busy && this.privateProvider !== name)
              .onClick(() => { this.privateProvider = name; this.privateStatus = ''; })
          })
        }
        if (this.privateProvider === 'WireGuard') {
          TextArea({ text: this.privateConfig, placeholder: 'Paste your WireGuard client config' })
            .height(150).onChange((s: string) => this.privateConfig = s)
          Button('Import WireGuard QR').enabled(!this.busy).onClick(() => this.importWireGuardQr())
        } else if (this.privateProvider === 'Tailscale or Headscale') {
          TextInput({ text: this.privateControl, placeholder: 'Headscale HTTPS control URL (optional)' })
            .onChange((s: string) => this.privateControl = s)
        } else if (this.privateProvider === 'Tailcat') {
          TextInput({ text: this.privateConfig, placeholder: 'Tailcat listener address' })
            .onChange((s: string) => this.privateConfig = s)
          Button(this.pairingBusy ? 'Cancel phone pairing' : 'Pair Tailcat from phone')
            .onClick(() => this.pairTailcat())
          if (this.pairingImage) Image(this.pairingImage).width(220).height(220).objectFit(ImageFit.Contain)
        }
        Button(this.rememberPrivate ? 'Remember connection securely: On' : 'Remember connection securely: Off')
          .onClick(() => this.rememberPrivate = !this.rememberPrivate)
        Text('Server settings and network keys are encrypted on this device. Sign-in passwords are never saved.')
          .fontSize(12).fontColor(Color.Gray)
        if (this.privateStatus) Text(this.privateStatus).fontSize(13).fontColor(Color.White)
        if (this.approvalUrl) Button('Open Tailscale approval').onClick(() => this.openApproval())
        Button('Connect').enabled(!this.busy).onClick(() => this.connect())
      } else {
        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.provider !== 'Plex') {
            Button('TV guide').enabled(!this.busy).onClick(() => this.guide(false, 0))
            Button('Scheduled recordings').enabled(!this.busy).onClick(() => this.guide(true, 0))
          }
          if (this.tvOpen) {
            Button('Library').enabled(!this.busy).onClick(() => this.closeGuide())
          } else if (this.depth > 0) {
            Button('Back').enabled(!this.busy).onClick(() => {
              const next = this.parents.slice(0, -1);
              this.load(next[next.length - 1] ?? '', 0, next);
            })
          }
          Button('Disconnect').onClick(() => this.disconnect())
        }
        if (this.tvOpen) {
          if (this.tvQuestion) {
            Text(this.tvQuestion).fontColor(Color.White)
            Button('Go back').onClick(() => {
              this.confirmation = undefined;
              this.tvQuestion = '';
              this.server?.invalidateDvr();
            })
            Button('Confirm change').enabled(!this.busy).onClick(() => this.confirmTimer())
          } else {
            ForEach(this.tvRows, (row: TvRow) => {
              Button((this.tvTimers ? 'Cancel recording · ' : row.TimerId || row.SeriesTimerId ? 'Scheduled · ' : 'Record · ') +
                row.Name + ' · ' + new Date(row.StartDate).toLocaleString())
                .enabled(!this.busy && (this.tvTimers || (!row.TimerId && !row.SeriesTimerId)))
                .onClick(() => this.reviewTimer(row))
            }, (row: TvRow) => JSON.stringify(row))
            if (this.tvStart > 0) {
              Button('Previous').enabled(!this.busy).onClick(() => this.guide(this.tvTimers, this.tvStart - 40))
            }
            if (this.tvMore) {
              Button('Next').enabled(!this.busy).onClick(() => this.guide(this.tvTimers, this.tvStart + 40))
            }
          }
        } else {
          ForEach(this.entries, (item: Entry) => {
            Button(item.watched ? '✓ ' + item.title : item.title).enabled(!this.busy).onClick(() => {
              if (item.playable && this.server) this.play(this.server, item);
              else this.load(item.id, 0, this.parents.concat([item.id]));
            })
          }, (item: Entry) => item.id + (item.watched ? ':played' : ':new'))
          if (this.hasMore) {
            Button('More').enabled(!this.busy).onClick(() => this.load(this.parents[this.depth - 1] ?? '', this.start + 60, this.parents))
          }
        }
      }
      if (this.message) { Text(this.message).fontColor(Color.White) }
    }.width('100%')
  }
}
