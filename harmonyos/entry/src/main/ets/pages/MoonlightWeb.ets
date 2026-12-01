import { webview } from '@kit.ArkWeb';

interface Invite {
  address: string;
  origin: string;
}

interface PlayerParams {
  steam?: boolean;
}

function parseInvite(value: string, steam: boolean): Invite | undefined {
  const address = value.trim();
  if (address.length > 512) return undefined;
  const match = /^(https:\/\/([A-Za-z0-9.-]+|\[[A-Fa-f0-9:]+\])(?::([0-9]{1,5}))?)([/#][^\s\\]*)$/.exec(address);
  if (!match || (match[3] && (Number(match[3]) < 1 || Number(match[3]) > 65535))) return undefined;
  const path = match[4];
  const direct = /^\/p\/[A-Za-z0-9_-]{43}$/.test(path);
  const relayed = match[2].toLowerCase().startsWith('stream.') &&
    /^\/[A-Za-z0-9_-]{8,96}#(?:p=\/p&)?t=[A-Za-z0-9_-]{43}$/.test(path);
  const moonlightGateway = /^\/moonlight#[A-Fa-f0-9]{64}$/.test(path);
  const steamInvitation = /^\/?#[A-Fa-f0-9]{64}$/.test(path);
  if (steam ? !steamInvitation : !direct && !relayed && !moonlightGateway) return undefined;
  const port = match[3] ? Number(match[3]) : 443;
  const origin = 'https://' + match[2].toLowerCase() + (port === 443 ? '' : ':' + port.toString());
  return { address: origin + (path.startsWith('#') ? '/' : '') + path, origin: origin };
}

@Entry
@Component
struct MoonlightWeb {
  private controller: webview.WebviewController = new webview.WebviewController();
  @State private text: string = '';
  @State private address: string = '';
  @State private origin: string = '';
  @State private error: string = '';
  @State private closing: boolean = false;
  @State private steam: boolean = false;

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as PlayerParams | undefined;
    this.steam = params?.steam === true;
  }

  private join(): void {
    const invite = parseInvite(this.text, this.steam);
    if (!invite) {
      this.error = this.steam ? 'Enter a valid HTTPS Steam web player link.' :
        'Enter a valid HTTPS Moonlight player invitation.';
      return;
    }
    this.error = '';
    this.origin = invite.origin;
    this.address = invite.address;
    this.text = '';
  }

  private async leave(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    try {
      const gateway = this.steam || this.address.startsWith(this.origin + '/moonlight#');
      await Promise.race([
        this.controller.runJavaScript(gateway ? 'document.getElementById("disconnect")?.click()' :
          'navigator.sendBeacon("/api/share/player/leave",new Blob(["{}"],{type:"application/json"}))'),
        new Promise<void>((resolve) => { setTimeout(resolve, 1000); })
      ]);
    } catch (_) {
      // Destroying the surface also closes its media transport.
    }
    this.address = '';
    this.origin = '';
    this.error = '';
    this.closing = false;
  }

  onBackPress(): boolean {
    if (!this.address) return false;
    this.leave();
    return true;
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Button('Back').onClick(() => {
          if (this.address) this.leave();
          else this.getUIContext().getRouter().back();
        })
        Text(this.steam ? 'Steam Remote Play' : 'Moonlight').fontSize(20).layoutWeight(1)
        if (this.address) { Button('Disconnect').enabled(!this.closing).onClick(() => this.leave()) }
      }.width('100%')
      if (this.address && !this.error) {
        Web({ src: this.address, controller: this.controller, incognitoMode: true })
          .width('100%').layoutWeight(1)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .fileAccess(false)
          .mixedMode(MixedMode.None)
          .javaScriptOnWindowOpen(false)
          .multiWindowAccess(false)
          .onPermissionRequest((event) => { event?.request.deny(); })
          .onLoadIntercept((event) => {
            if (!event || !event.data.isMainFrame()) return false;
            const target = event.data.getRequestUrl();
            return target !== this.origin && !target.startsWith(this.origin + '/');
          })
          .onErrorReceive((event) => {
            if (event?.request.isMainFrame()) this.error = 'Unable to open the game stream.';
          })
          .onHttpErrorReceive((event) => {
            if (event?.request.isMainFrame()) this.error = 'Unable to open the game stream.';
          })
      } else if (!this.address) {
        Text(this.steam ? 'Enter the HTTPS link from your Pleazyng Steam player gateway.' :
          'Enter the HTTPS invitation from your MoonlightWeb host or Pleazyng gateway.')
        TextInput({ text: this.text, placeholder: this.steam ? 'Steam web player URL' : 'Moonlight invitation URL' })
          .onChange((value: string) => { this.text = value; })
        Button('Play').onClick(() => this.join())
      }
      if (this.error) { Text(this.error).fontColor('#C0392B') }
    }.padding(16).width('100%').height('100%')
  }
}
