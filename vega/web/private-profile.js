const providers = new Set(["WireGuard", "Tailscale or Headscale", "Tailcat"]);

export function parsePrivateProfile(value) {
  if (typeof value !== "string" || value.length > 65536) return null;
  try {
    const profile = JSON.parse(value);
    if (profile?.version !== 1 || !providers.has(profile.provider) ||
        typeof profile.address !== "string" || typeof profile.control !== "string" ||
        typeof profile.config !== "string" || profile.control.length > 2048 ||
        typeof (profile.state ?? "") !== "string" || profile.config.length > 60000 ||
        profile.state.length > 50000 || (profile.provider === "WireGuard" && !profile.config.trim())) return null;
    const url = new URL(profile.address);
    if (!new Set(["http:", "https:"]).has(url.protocol) || url.username || url.password || url.search || url.hash) return null;
    return {
      version: 1,
      provider: profile.provider,
      address: url.href,
      control: profile.control.trim(),
      config: profile.config,
      state: profile.state ?? "",
    };
  } catch {
    return null;
  }
}
