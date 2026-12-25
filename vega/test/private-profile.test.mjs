import test from "node:test";
import assert from "node:assert/strict";
import { parsePrivateProfile } from "../web/private-profile.js";

test("accepts a versioned encrypted-storage profile after native decryption", () => {
  const result = parsePrivateProfile(JSON.stringify({
    version: 1,
    provider: "WireGuard",
    address: "https://media.example:8443",
    control: "",
    config: "[Interface]\nPrivateKey = hidden\n",
    state: "",
  }));
  assert.deepEqual(result, {
    version: 1,
    provider: "WireGuard",
    address: "https://media.example:8443/",
    control: "",
    config: "[Interface]\nPrivateKey = hidden\n",
    state: "",
  });
});

test("accepts HTTP media origins only as private-route profile data", () => {
  const result = parsePrivateProfile(JSON.stringify({
    version: 1,
    provider: "WireGuard",
    address: "http://media.example:8096/jellyfin",
    control: "",
    config: "[Interface]\nPrivateKey = hidden\n",
    state: "",
  }));
  assert.equal(result?.address, "http://media.example:8096/jellyfin");
});

test("rejects profiles that could send the route to an unsafe or invalid origin", () => {
  const base = {version: 1, provider: "Tailcat", control: "", config: "tc-address"};
  for (const address of [
    "http://media.example",
    "ftp://media.example",
    "https://user:pass@media.example",
    "https://media.example/?token=secret",
    "https://media.example/#fragment",
  ]) {
    assert.equal(parsePrivateProfile(JSON.stringify({...base, address})), null);
  }
});

test("rejects malformed, oversized, unsupported and incomplete profiles", () => {
  assert.equal(parsePrivateProfile("not json"), null);
  assert.equal(parsePrivateProfile("x".repeat(65537)), null);
  assert.equal(parsePrivateProfile(JSON.stringify({version: 2, provider: "Tailcat"})), null);
  assert.equal(parsePrivateProfile(JSON.stringify({
    version: 1, provider: "WireGuard", address: "https://media.example", control: "", config: "",
  })), null);
});

test("keeps Tailscale state bounded inside the encrypted profile", () => {
  const profile = {version: 1, provider: "Tailscale or Headscale", address: "https://media.example", control: "", config: ""};
  assert.equal(parsePrivateProfile(JSON.stringify({...profile, state: "x".repeat(50001)})), null);
  assert.equal(parsePrivateProfile(JSON.stringify({...profile, state: "encrypted-storage-input"}))?.state, "encrypted-storage-input");
});
