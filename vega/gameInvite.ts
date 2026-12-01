export type GameInvite = {url: string; origin: string; title: string};

export function gameInvite(message: string): GameInvite | undefined {
  if (message.length > 650) return;
  let invite: {type?: unknown; protocol?: unknown; url?: unknown};
  try {
    invite = JSON.parse(message);
  } catch {
    return;
  }
  if (!invite || invite.type !== 'gameInvite' || typeof invite.url !== 'string' ||
      (invite.protocol !== 'steam' && invite.protocol !== 'moonlight')) return;
  const match = /^https:\/\/([a-z0-9.-]+|\[[a-f0-9:]+\])(?::([0-9]{1,5}))?([/#][^\s\\]*)$/i.exec(invite.url.trim());
  if (!match) return;
  const host = match[1].toLowerCase();
  const port = match[2] ? Number(match[2]) : 443;
  if (port < 1 || port > 65535 || host.startsWith('.') || host.endsWith('.') || host.includes('..')) return;
  const path = match[3];
  const steam = invite.protocol === 'steam';
  const valid = steam
    ? /^\/?#[a-f0-9]{64}$/i.test(path)
    : /^\/moonlight#[a-f0-9]{64}$/i.test(path) || /^\/p\/[A-Za-z0-9_-]{43}$/.test(path) || (host.startsWith('stream.') &&
        /^\/[A-Za-z0-9_-]{8,96}#(?:p=\/p&)?t=[A-Za-z0-9_-]{43}$/.test(path));
  if (!valid) return;
  const origin = 'https://' + host + (port === 443 ? '' : ':' + port);
  return {url: origin + (path.startsWith('#') ? '/' : '') + path, origin,
    title: steam ? 'Steam Remote Play' : 'Moonlight'};
}

export function allowGameNavigation(origin: string, url: string): boolean {
  return url === origin || url.startsWith(origin + '/');
}
