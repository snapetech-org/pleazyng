import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SteamCatalog } from './SteamCatalog';
import { CloudFile, FamilyChange, FamilyInvite, FamilyMember, FamilyState, SteamAccountTools, maxCloudBytes } from './SteamAccountTools';

interface FamilyAction { name: string; operation: string }

@Component
export struct SteamAccountPanel {
  catalog: SteamCatalog = new SteamCatalog();
  private tools?: SteamAccountTools;
  private alive = false;
  @State private mode = 'cloud';
  @State private working = false;
  @State private status = '';
  @State private appId = '';
  @State private write = false;
  @State private cloudPhase = 0;
  @State private files: CloudFile[] = [];
  @State private file?: CloudFile;
  @State private writeAction = '';
  @State private familyChallenge = '';
  @State private familySession = false;
  @State private family?: FamilyState;
  @State private action?: FamilyAction;
  @State private familyTarget = '';
  @State private familyGame = '';
  @State private familyRole = 1;
  @State private reviewed?: FamilyChange;

  aboutToAppear(): void {
    this.tools = new SteamAccountTools(this.catalog);
    this.alive = true;
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.catalog.cancel();
    const tools = this.tools;
    this.tools = undefined;
    if (tools) {
      tools.closeCloud().catch(() => {}).then(() => tools.closeFamily()).catch(() => {});
    }
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private async run(operation: () => Promise<void>): Promise<void> {
    if (this.working || !this.alive) return;
    this.working = true;
    this.status = '';
    try {
      await operation();
    } catch (error) {
      if (this.alive) this.status = (error as BusinessError).message || 'Steam did not complete the request.';
    } finally {
      if (this.alive) this.working = false;
    }
  }

  private async startCloud(): Promise<void> {
    if (!this.tools) return;
    const url = await this.tools.cloudStart(Number(this.appId), this.write);
    if (!this.alive) return;
    this.cloudPhase = 1;
    await this.context().openLink(url, { appLinkingOnly: false });
    this.status = 'Return after authorizing Steam Cloud and select Finish authorization.';
  }

  private async finishCloud(): Promise<void> {
    if (!this.tools) return;
    if (await this.tools.cloudFinish()) {
      if (!this.alive) return;
      this.cloudPhase = 2;
      await this.listCloud();
    } else this.status = 'Steam authorization is still pending.';
  }

  private async listCloud(): Promise<void> {
    this.file = undefined;
    this.writeAction = '';
    if (this.tools) this.files = await this.tools.cloudList();
  }

  private async saveCloud(): Promise<void> {
    const file = this.file;
    if (!this.tools || !file) return;
    const data = new util.Base64Helper().decodeSync(await this.tools.cloudDownload(file));
    if (data.length !== file.size) throw new Error('Steam Cloud download failed its size check.');
    const digest = cryptoFramework.createMd('SHA1');
    await digest.update({ data: data });
    const hash = await digest.digest();
    let hex = '';
    for (const byte of hash.data) hex += byte.toString(16).padStart(2, '0');
    if (hex !== file.sha.toLowerCase()) throw new Error('Steam Cloud download failed its integrity check.');
    if (!this.alive) return;
    const name = (file.name.split('/').pop() ?? 'steam-save').replace(/[^a-zA-Z0-9._ -]/g, '_');
    const destinations = await new picker.DocumentViewPicker(this.context()).save({ newFileNames: [name || 'steam-save'] });
    if (!this.alive || destinations.length !== 1) return;
    const destination = fs.openSync(destinations[0], fs.OpenMode.READ_WRITE);
    try {
      if (fs.statSync(destination.fd).size !== 0) {
        throw new Error('Choose a new, empty destination file so existing data is preserved.');
      }
      let written = 0;
      while (written < data.length) {
        const chunk = data.buffer.slice(data.byteOffset + written, data.byteOffset + data.length);
        const count = fs.writeSync(destination.fd, chunk);
        if (count <= 0 || count > data.length - written) throw new Error('Could not save the complete file.');
        written += count;
      }
      fs.truncateSync(destination.fd, data.length);
    } catch (error) {
      try {
        fs.truncateSync(destination.fd, 0);
      } catch (_) {
        // Keep the original write error; the destination was empty before this operation.
      }
      throw error;
    } finally {
      fs.closeSync(destination);
    }
    this.status = 'Steam Cloud file saved.';
  }

  private async changeCloud(): Promise<void> {
    const file = this.file;
    const operation = this.writeAction;
    this.writeAction = '';
    if (!file || !this.tools || !this.write || !operation) return;
    let replacement: string | undefined;
    if (operation === 'replace') {
      const source = await new picker.DocumentViewPicker(this.context()).select({ maxSelectNumber: 1 });
      if (!this.alive || source.length !== 1) return;
      const local = fs.openSync(source[0], fs.OpenMode.READ_ONLY);
      try {
        const size = fs.statSync(local.fd).size;
        if (size < 0 || size > maxCloudBytes) throw new Error('Select a file of 8 MB or less.');
        const buffer = new ArrayBuffer(size);
        if (size && fs.readSync(local.fd, buffer) !== size) throw new Error('Could not read the complete file.');
        replacement = new util.Base64Helper().encodeToStringSync(new Uint8Array(buffer));
      } finally {
        fs.closeSync(local);
      }
    }
    this.file = undefined;
    await this.tools.cloudWrite(file, replacement);
    if (this.alive) await this.listCloud();
  }

  private async startFamily(): Promise<void> {
    if (!this.tools) return;
    this.familyChallenge = await this.tools.familyStart();
    if (!this.alive) return;
    this.familySession = true;
    if (this.familyChallenge) await this.context().openLink(this.familyChallenge, { appLinkingOnly: false });
    else this.family = await this.tools.familyState();
  }

  private async pollFamily(): Promise<void> {
    if (!this.tools) return;
    this.familyChallenge = await this.tools.familyPoll();
    if (!this.alive) return;
    if (!this.familyChallenge) this.family = await this.tools.familyState();
    else this.status = 'Steam still needs your approval.';
  }

  private familyActions(): FamilyAction[] {
    const family = this.family;
    if (!family) return [];
    const actions: FamilyAction[] = [];
    if (family.is_not_member_of_any_group) {
      if (family.cooldown_seconds_remaining === 0) actions.push({ name: 'Create family', operation: 'create' });
      if (family.can_undelete_last_joined_family) actions.push({ name: 'Restore family', operation: 'restore' });
      if (family.pending_group_invites?.some(invite => !invite.awaiting_2fa))
        actions.push({ name: 'Accept invitation', operation: 'join' });
      return actions;
    }
    actions.push({ name: 'Select preferred lender', operation: 'preferredLender' });
    if (family.role === 1) {
      actions.push({ name: 'Rename family', operation: 'rename' });
      if (family.family_group.free_spots > 0) actions.push({ name: 'Invite a member', operation: 'invite' });
      if (family.family_group.pending_invites?.length) {
        actions.push({ name: 'Resend an invitation', operation: 'resendInvite' });
        actions.push({ name: 'Cancel an invitation', operation: 'cancelInvite' });
      }
      if (family.family_group.members?.length > 1) actions.push({ name: 'Remove a member', operation: 'remove' });
      actions.push({ name: 'Leave family', operation: 'leave' });
      if (family.family_group.members?.length === 1 && !family.family_group.pending_invites?.length)
        actions.push({ name: 'Delete family', operation: 'delete' });
    }
    return actions;
  }

  private async review(): Promise<void> {
    const operation = this.action?.operation;
    if (!this.tools || !operation) return;
    this.reviewed = undefined;
    const change: FamilyChange = { action: operation };
    const target = this.familyTarget.trim();
    if (operation === 'create' || operation === 'rename') change.name = target;
    if (operation === 'join') change.familyId = target;
    if (['invite', 'remove', 'resendInvite', 'cancelInvite', 'preferredLender'].includes(operation)) change.steamId = target;
    if (operation === 'invite') change.role = this.familyRole;
    if (operation === 'preferredLender') change.appId = Number(this.familyGame);
    await this.tools.reviewFamily(change);
    if (this.alive) this.reviewed = change;
  }

  private async commit(): Promise<void> {
    if (!this.tools || !this.reviewed) return;
    this.reviewed = undefined;
    this.family = undefined;
    const mobile = await this.tools.commitFamily();
    if (!this.alive) return;
    this.status = mobile ? 'Confirm the change in Steam Guard, then refresh.' : 'Steam accepted the request. Refresh for the latest state.';
    this.action = undefined;
  }

  @Builder
  private cloudPanel() {
    if (this.cloudPhase === 0) {
      TextInput({ text: this.appId, placeholder: 'Steam App ID' }).type(InputType.Number)
        .enabled(!this.working).onChange((value: string) => { this.appId = value })
      Row({ space: 10 }) {
        Text('Allow replacing and deleting saves').layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.write }).enabled(!this.working)
          .onChange((value: boolean) => { this.write = value })
      }
      Button('Authorize Steam Cloud').enabled(!this.working && /^[1-9][0-9]{0,9}$/.test(this.appId))
        .onClick(() => this.run(() => this.startCloud()))
    } else {
      Row({ space: 8 }) {
        if (this.cloudPhase === 1) {
          Button('Finish authorization').enabled(!this.working).onClick(() => this.run(() => this.finishCloud()))
        } else {
          Button('Refresh files').enabled(!this.working).onClick(() => this.run(() => this.listCloud()))
        }
        Button('Close Cloud session').enabled(!this.working).onClick(() => this.run(async () => {
          this.cloudPhase = 0;
          this.files = [];
          this.file = undefined;
          await this.tools?.closeCloud();
        }))
      }
      if (this.file) {
        Text(this.file.name).maxLines(2)
        if (this.writeAction) {
          Text((this.writeAction === 'delete' ? 'Delete ' : 'Replace ') + this.file.name + '?')
          Row({ space: 8 }) {
            Button('Confirm').enabled(!this.working).onClick(() => this.run(() => this.changeCloud()))
            Button('Cancel').onClick(() => { this.writeAction = '' })
          }
        } else {
          Row({ space: 8 }) {
            Button('Download').enabled(!this.working && this.file.size <= maxCloudBytes)
              .onClick(() => this.run(() => this.saveCloud()))
            if (this.write) {
              Button('Replace').enabled(!this.working).onClick(() => { this.writeAction = 'replace' })
              Button('Delete').enabled(!this.working).onClick(() => { this.writeAction = 'delete' })
            }
          }
        }
      }
      List({ space: 4 }) {
        ForEach(this.files, (file: CloudFile) => {
          ListItem() { Button(file.name).width('100%').enabled(!this.working).onClick(() => {
            this.file = file;
            this.writeAction = '';
          }) }
        }, (file: CloudFile) => file.name)
      }.width('100%').layoutWeight(1)
    }
  }

  @Builder
  private familyPanel() {
    if (!this.familySession) {
      Text('Approve a separate session in Steam to view or manage your family.')
      Button('Authorize Steam Families').enabled(!this.working).onClick(() => this.run(() => this.startFamily()))
    } else {
      Row({ space: 8 }) {
        if (this.familyChallenge) {
          Button('Check authorization').enabled(!this.working).onClick(() => this.run(() => this.pollFamily()))
        } else {
          Button('Refresh family').enabled(!this.working).onClick(() => this.run(async () => {
            this.reviewed = undefined;
            this.family = await this.tools?.familyState();
          }))
        }
        Button('Close Families session').enabled(!this.working).onClick(() => this.run(async () => {
          this.family = undefined;
          this.familyChallenge = '';
          this.familySession = false;
          this.action = undefined;
          this.reviewed = undefined;
          await this.tools?.closeFamily();
        }))
      }
      if (this.family) {
        Scroll() {
          Column({ space: 8 }) {
            Text(this.family.family_group.name || 'No Steam family').fontSize(22)
            ForEach(this.family.family_group.members ?? [], (member: FamilyMember) => {
              Text((member.role === 1 ? 'Adult' : 'Child') + ' · ' + member.steamid)
            }, (member: FamilyMember) => member.steamid)
            ForEach(this.family.family_group.pending_invites ?? [], (member: FamilyMember) => {
              Text('Pending member · ' + member.steamid)
            }, (member: FamilyMember) => member.steamid)
            ForEach(this.family.pending_group_invites ?? [], (invite: FamilyInvite) => {
              Text('Invitation to family ' + invite.family_groupid + ' from ' + invite.inviter_steamid)
            }, (invite: FamilyInvite) => invite.family_groupid)
            ForEach(this.familyActions(), (action: FamilyAction) => {
              Button(action.name).enabled(!this.working).onClick(() => {
                this.action = action;
                this.reviewed = undefined;
                this.familyTarget = '';
              })
            }, (action: FamilyAction) => action.operation)
            if (this.action) {
              if (['create', 'rename', 'join', 'invite', 'cancelInvite', 'resendInvite', 'remove', 'preferredLender'].includes(this.action.operation)) {
                TextInput({ text: this.familyTarget, placeholder: ['create', 'rename'].includes(this.action.operation) ?
                  'Family name' : this.action.operation === 'join' ? 'Family ID' : 'Member Steam ID' })
                  .enabled(!this.working && !this.reviewed).onChange((value: string) => { this.familyTarget = value })
              }
              if (this.action.operation === 'preferredLender') {
                TextInput({ text: this.familyGame, placeholder: 'Steam App ID' }).type(InputType.Number)
                  .enabled(!this.working && !this.reviewed).onChange((value: string) => { this.familyGame = value })
              }
              if (this.action.operation === 'invite') {
                Select([{ value: 'Adult' }, { value: 'Child' }]).selected(this.familyRole - 1)
                  .enabled(!this.working && !this.reviewed).onSelect((index: number) => { this.familyRole = index + 1 })
              }
              if (this.reviewed) {
                Text('Confirm ' + this.action.name + (this.familyTarget ? ' for ' + this.familyTarget : '') + '?')
                Row({ space: 8 }) {
                  Button('Confirm change').enabled(!this.working).onClick(() => this.run(() => this.commit()))
                  Button('Cancel').onClick(() => { this.reviewed = undefined })
                }
              } else {
                Button('Review ' + this.action.name).enabled(!this.working).onClick(() => this.run(() => this.review()))
              }
            }
          }.width('100%')
        }.layoutWeight(1)
      }
    }
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Button('Steam Cloud').enabled(!this.working).onClick(() => { this.mode = 'cloud' })
        Button('Steam Families').enabled(!this.working).onClick(() => { this.mode = 'family' })
      }
      if (this.mode === 'cloud') this.cloudPanel()
      else this.familyPanel()
      if (this.working) LoadingProgress().width(26).height(26)
      if (this.status) Text(this.status)
    }.width('100%').layoutWeight(1)
  }
}
