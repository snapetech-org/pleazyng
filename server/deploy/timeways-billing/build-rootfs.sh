#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z "$1" || -e "$1" ]]; then
  printf 'Usage: %s NEW_OUTPUT_DIRECTORY\n' "$0" >&2
  exit 2
fi

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
server_dir="$(cd -- "$script_dir/../.." && pwd -P)"
trust_bundle="${BILLING_CA_BUNDLE:-/etc/ssl/certs/ca-certificates.crt}"
if [[ ! -r "$trust_bundle" ]]; then
  printf 'Readable CA bundle required at %s\n' "$trust_bundle" >&2
  exit 2
fi

mkdir -m 0755 -- "$1"
root="$(cd -- "$1" && pwd -P)"
install -d -m 0755 "$root/usr/local/libexec" "$root/etc/ssl/certs" "$root/run" "$root/var/lib"
(
  cd -- "$server_dir"
  CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o "$root/usr/local/libexec/pleazyng-billing" .
)
install -m 0644 "$trust_bundle" "$root/etc/ssl/certs/ca-certificates.crt"
cat > "$root/etc/resolv.conf" <<'DNS'
nameserver 9.9.9.9
nameserver 149.112.112.112
options timeout:2 attempts:2
DNS
chmod 0644 "$root/etc/resolv.conf"
