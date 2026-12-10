# Deploy Pleazyng billing on Timeways

The target is the existing Timeways Linux VM with 1 GiB RAM and one vCPU.
The deployment uses systemd, the existing TLS proxy, a filesystem jail and a
UID-scoped outbound firewall inside that VM. Keep the public hostname
`billing.pleazyng.app` so existing Pleazyng builds and Paymentwall callbacks
keep their URLs. When this hostname already has live billing routes, route only
`/account/v1/` to this service and preserve the existing hostname fallback.

## Live deployment checkpoint — 2026-11-30

The Timeways deployment is present; do not repeat the initial host installation
or replace the existing Tunnel fallback. A read-only check found the billing
socket, service and egress unit active. The ingress socket was
`root:pleazyng-billing-ingress` mode `0660`. The Cloudflare Tunnel was healthy
and its remote configuration routed `/account/v1/` and the two Paymentwall
sandbox paths to the TLS origin before the existing hostname fallback.

Public HTTPS probes returned `/health` 200, `/paymentwall/lg/sandbox` 200,
`/paymentwall/lg/sandbox/status` 400 without its required UID,
`/paymentwall/lg/pingback` 403 without a signed provider callback, and
`/lg/paymentwall/entitlement` 503 while live Paymentwall is disabled. Account
capabilities for Amazon and Play returned 404, so cross-store accounts were not
available in that checked deployment. These dated observations do not establish
the current service or provider state. The probe confirmed routing and the test page;
it does not prove a Paymentwall test purchase, signed pingback, live entitlement,
or enforcement of the host firewall across reload and reboot. Keep paid
entitlements disabled until the provider and store gates below pass.

The host configuration was inspected on the same date: lifetime accounts,
Amazon/Play stores, live Paymentwall, and Paymentwall Status API were disabled;
the two Paymentwall test flags were enabled. No lifetime-provider credentials
were installed in the billing credentials directory. The Paymentwall Merchant
Area reported project setup unfinished; its Payment Methods page showed
Test Payment at 0/0. The sandbox page can be reached, but a provider-issued
test transaction cannot be completed until Paymentwall makes a test method
available and finishes project activation. Do not enable account routes with
an empty verifier set or turn on live entitlements to work around this gate.
The hosted sandbox checkout was also opened in the Paymentwall test browser;
it displayed “Paymentwall test payment failed. No Pleazyng access was changed.”
This is a failed provider test, not a successful purchase qualification.

## Isolation boundaries

| Control | What the local agent should verify |
| --- | --- |
| Public ingress | A dedicated TLS vhost has a closed route allowlist. The service receives an inherited Unix socket. It cannot start in TCP mode with this profile. Only the TLS proxy's dedicated ingress group can connect. |
| Admin | Gifting uses a different Unix socket under a mode-0700 directory. The socket is mode 0600 and also requires an operator credential. The public server blocks the gift route even if a proxy rule is later added accidentally. |
| Filesystem | A dedicated static UID runs the static Go binary in a minimal root directory. Mount only the private billing state, runtime files and selected service credentials. The process has no root capabilities, host home directories, container manager sockets, SSH keys or other service configuration. |
| Service network | The firewall attaches an output chain matching only the billing UID. It blocks local addresses, private and metadata networks and the listed public aliases of protected services. In the normal profile it allows public TCP/443 and DNS to two specific public resolvers. The Go provider client resolves and pins vetted public IPs and authenticates the vendor hostname with TLS. The systemd IP deny list also blocks local/private addresses on systems with cgroup BPF support. |
| Resources | The service uses one Go scheduler thread, an adjustable 35% CPU quota, 96 MiB memory pressure target and 128 MiB hard limit. Signup/password work and outbound verification have separate limits; the socket backlog and HTTP timeouts are bounded. |

All processes on the VM share the host kernel. These controls reduce
filesystem, network and resource exposure from the billing process. They
depend on a supported, patched Linux kernel and trusted host administration.

## Before any host changes

Inspect the OS, systemd version, existing HTTP/TLS proxy, firewall manager and
current DNS for `billing.pleazyng.app`. Inventory the other services' bind
addresses, container and VPN networks, and public IPs or VIPs that route back
to them. Capture a baseline of their health and the current proxy/firewall
configuration. Keep a working management session during rollout. Use the
existing site's certificate and DNS workflow. If a CDN or tunnel is already
in front of the vhost, preserve its current fallback route and add
path-specific rules for `/account/v1/`, `/paymentwall/lg/sandbox`, and
`/paymentwall/lg/sandbox/status` to the billing TLS origin. Keep the pingback
route on its existing path. Use the connector's verified origin addresses at
the TLS proxy and pass only its verified client address. A DNS-only origin is
simpler for the billing IP allowlist.

Prepare the new machine-local configuration while paid features are disabled.
Coordinate any access, quiet-hours change, or production reload with the host
owner. The supplied files do not install themselves.

## Install and verify the service

1. **Build the release.** Check out the reviewed commit, run
   `cd server && go test -race ./... && go vet ./...`, then run
   `server/deploy/timeways-billing/build-rootfs.sh /path/to/new-staging-dir`
   from the repository root. Build on a compatible machine with the Go
   version in `server/go.mod`. Record the commit and binary SHA-256. The
   output contains the static Linux binary, public CA bundle and dedicated
   resolver files; it contains no secrets. Set `BILLING_CA_BUNDLE` if the build
   machine's CA bundle is elsewhere.
2. **Create identities and directories.** Create a dedicated system user and
   group named `pleazyng-billing` with no login shell. Create a separate
   `pleazyng-billing-ingress` group. Give the ingress group only to the
   existing TLS proxy workers, using the mechanism supported by that proxy
   host, and verify the active workers received it. Install the staged root as
   `/var/lib/pleazyng-billing-root`, owned by root, with no writable files for
   the billing UID. Install the three unit files from
   `server/deploy/timeways-billing/` under `/etc/systemd/system/`. Systemd
   creates and mounts the private state and runtime directories. Check those
   mounts and the credential directory from the running service namespace.
3. **Filter only the billing UID.** Install `billing-egress.nft` as
   `/etc/pleazyng-billing/billing-egress.nft`, owned by root. Populate
   `protected_v4` and `protected_v6` for any nonlocal public aliases and
   upstream private networks that front protected services. Local destinations
   are already denied by the routing table check. If DNS must use a different
   public resolver, change its exact address in both the filter and staged
   `/etc/resolv.conf`. Check with `nft -c -f`, then start the egress unit.
   Integrate only this table into the host firewall manager's reload path if
   it rebuilds the full ruleset. Test reload persistence. Never apply a
   complete replacement input/forward ruleset for this deployment. Stop or
   leave the billing socket disabled if the UID rules cannot be enforced.
4. **Load configuration privately.** Install the nonsecret
   `billing.env.example` as `/etc/pleazyng-billing/billing.env` with production
   defaults disabled. Add a root-owned credential drop-in derived from
   `credentials.conf.example`. Enable only credentials for the storefronts
   being qualified, with the minimum provider permissions. Check
   `systemd-analyze verify` and inspect the unit for root, filesystem,
   memory/CPU, socket and egress settings. For a service with `RootDirectory=`,
   verify against a matching system root when available; the host verifier may
   look for `ExecStart` outside the service jail. Confirm the installed unit
   loads and the jailed executable actually starts. Run `systemctl daemon-reload`,
   start the egress unit and start the billing socket. Verify the public
   Unix socket is root:pleazyng-billing-ingress 0660 and the private state
   directory is 0700. Check logs for egress and namespace setup errors.
5. **Wire the account path without replacing existing billing routes.** For
   the current Timeways topology, install
   `server/deploy/timeways-billing/nginx-billing-site.conf` as a dedicated
   Nginx site. Update its connector source allowlist from the live Tunnel
   connections, retain a TLS certificate name valid for the tunnel's
   `originServerName`, run `nginx -t`, then reload Nginx. In the remotely
   managed Cloudflare Tunnel configuration, put a hostname-and-path rule for
   `billing.pleazyng.app` and `^/account/v1/.*$` before the existing hostname
   fallback. Point it to the TLS origin with certificate verification enabled,
   set `httpHostHeader` to `billing.pleazyng.app`, and set `originServerName`
   to a name covered by the origin certificate. Preserve the existing fallback
   service and final 404 rule; do not replace them. The proxy must overwrite
   `X-Pleazyng-Client-IP` with the verified Cloudflare client address and strip
   untrusted forwarding headers. A direct proxy deployment must use the socket
   peer address instead. Validate the proxy config before reload. Keep access
   logs off for this vhost and check that error logs do not contain request
   bodies or credentials. Never include private gifting or other Timeways
   services in the billing vhost. The Caddy site remains available for hosts
   that actually use Caddy.
6. **Prove isolation before taking payments.** Run `check-ingress.sh` from
   outside Timeways, and verify the existing services' pre-deployment smoke
   checks still pass. Locally check that billing owns no listening TCP socket,
   the proxy group cannot read the state/runtime/credential directories, and
   the billing UID cannot connect to the host's loopback, private or own
   public services. Test against known Timeways addresses and ports without
   putting credentials in diagnostic commands. Verify HTTPS connectivity
   to the approved provider endpoints and review the new filter's counters.
   Repeat the isolation checks after a firewall reload and after reboot.
7. **Set up recovery.** Establish an encrypted off-VM backup of both
   `lifetime-accounts.db` and LG's state file where used. Take a consistent
   snapshot or stop billing for a cold copy. Keep provider secrets in the
   existing secret backup path. Test restoring this database into an
   isolated nonpublic service and verify prior entitlements. Monitor
   queue/verification errors, resource headroom, disk free space and
   certificate expiry. Use an alert when paid service health or egress
   enforcement fails.

For rollback, disable the billing socket and service and revert only its
vhost or DNS change. Keep the database and private credential files for
recovery. Leave the billing UID filter installed until the service is stopped.
Check every existing Timeways service from the baseline again.

## Qualify and enable storefronts

Begin with Amazon Fire OS and Google Play. Confirm the signed builds and SKU,
install the Amazon RVS and Google Play service-account credentials, then set
`LIFETIME_ACCOUNTS_STORES="amazon play"` and enable accounts on the
approved deployment. Use `check-ingress.sh amazon play` to verify exposure
and capability. A production test charge or refund requires the owner's
authorization. The provider verifier rejects sandbox/test proofs in
production. For test purchases use separately controlled store test builds
and credentials where the provider supports it, keeping their data out of
the production database. Local fixture tests exercise the same claim and
revocation logic.

For each purchase source, buy once using the source's native billing. Link
the verified purchase to the optional Pleazyng account. On each destination,
use a fresh install with a different store account and sign into Pleazyng
after its trial ends. Verify the unlock without a destination transaction.
Repeat with an anonymous purchase linked later, restore, refund, and a
provider outage. Confirm a second active source keeps access after the first
is revoked.

| Lane | Local agent input and acceptance |
| --- | --- |
| Amazon Fire OS and Play | Amazon RVS secret, Play service account and exact production SKUs. Prove both directions on signed Fire TV and Play/Android TV packages. Validate each paid Android variant against its package ID. |
| Apple | App Store Server API key, issuer and key ID. Keep the existing free trial SKU and update its App Store Connect display name to **31-day Trial**. Verify signed iOS/tvOS/macOS paid builds, native restore, imported ownership and refunds in both directions. |
| Samsung | DPI app and non-consumable product, credential and Seller Office approval. Use a real supported TV in the enabled region; verify Checkout and refund, then enable both directions. |
| LG | Paymentwall merchant activation, live Status API and grants-signing configuration. Keep the canonical HTTPS URL and verify signed callback, approved local checkout, recovery and refund on a real webOS TV. Confirm the account flow with Seller Lounge. |
| Microsoft | Associate the Windows app to the dedicated Microsoft Entra app in Partner Center. Supply tenant/client IDs, private secret, the durable add-on Store ID and the matching four-character SKU. Verify x64/arm64 MSIX on real Windows store identity. Confirm scoped ticket issuance, StoreContext key creation, provider transaction verification, automatic renewal and a re-link after the old key is unusable. |
| Amazon Vega | The repository's Vega build is a playback preview. Complete the production client and native Vega billing on the existing Amazon ASIN. Amazon supports sharing IAP when both binaries use the same listing. Validate native restore and cross-store account import on actual Vega hardware. |
| Roku | Confirm the lifetime player product and account flow with Roku Partner Success. A native channel, approved Roku Pay product, on-device sign-in and Roku certification are open. Keep it outside the live matrix until qualified. |

Native purchase and restore must stay usable without a Pleazyng sign-in. Use
the existing on-device optional account flow. A TV QR pairing feature can
follow once there is an authenticated device approval design and the relevant
stores approve that sign-in flow. Do not use a QR code for an alternate
checkout or as a paid feature unlock key.

For approved operator gifts, enable the private credential and run
`gift-seat.py` on Timeways with the root-only credential path, recipient
Pleazyng account ID and one unique complimentary or settled order reference
per seat. Run it with `--revoke` for that seat's refund. Ingress must return
404 on both GET and POST to the gift route. The [consumer gifting handoff](consumer-gifting-handoff.md) covers the gated
web gift checkout, provider setup, recipient emails and claiming. Keep public
checkout disabled until the owner and destination stores qualify that flow.
Use issuer-approved Apple or Play offers for complimentary purchases when
appropriate.

Record the signed build, product IDs, tested device models, approval record
and every source-to-destination result in the release handoff. Account
availability on a store should follow the result for the actual public build.

[Store implementation runbook](lifetime-accounts.md) · [systemd service hardening](https://www.freedesktop.org/software/systemd/man/latest/systemd.exec.html) · [Caddy reverse proxy](https://caddyserver.com/docs/caddyfile/directives/reverse_proxy)
