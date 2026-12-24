# Raspberry Pi Stats

Raspberry Pi Stats is a native iPhone and iPad app for the Street house. Under the icon the name is Pi Stats, because the full name truncates. One app, one experience. It says what the house is doing in plain English. The GitHub repository stays `streetpi`. The code modules stay `StreetPi` and `StreetPiCore`.

On home Wi-Fi the app talks straight to the Pi. Away from home it tries the live gateway, then the view-only [mailbox](#away-mode). Tests, previews, and snapshots use fixtures and never open a socket. See `RELEASE-NOTES.md` for what each sideload changed.

## Manage Pi services

Open **House > Manage Pi services**. The attention filter shows services with a failed, missing, or old check. **Read Kuma** fetches the latest results. It does not start a new monitor run.

- **Streaming.** Compare local, public, and container checks for AIOStreams, MediaFlow Proxy, and AIOMetadata. At home, **Test page** checks the HTTPS address from this device without credentials or redirects. A response does not prove playback works. Open the dashboard in Safari inside Pi Stats for the service's own controls. Pi Stats does not pass its credentials to Safari.
- **Pi-hole.** Pause or resume blocking, or enter a domain to inspect its rules and last lookup. From the query log, allow a blocked name or block an allowed name when a new exact rule would take effect. From Domains, allow a blocked name. An exact allow takes priority over a block. Review a new exact allow or deny rule before sending it. **Upkeep** updates the block lists. On either live connection, Domains can also remove a rule or turn it off and back on, including a regex rule. Lists can add, remove, or turn a block list or an allow list off, then update. Add, remove, or turn groups on or off. Add or remove client records or edit their comments. Local names can be added or removed when the app password is allowed to write them. The mailbox and offline views stay read-only. Each change requires confirmation and Face ID. A separate read checks the switch and timer, the enabled rule, a newer list update time, or the matching list. If the app cannot verify the change, refresh before retrying. If Pi-hole refuses a write, the app shows that refusal. Try the site and check the query log to see what happened to the next lookup.
- **Other services.** Open Netdata charts and container readings, inspect the backup check-in, or check DNS, smart home, and RustDesk monitors. Each service page says what this phone cannot change. The family sites and Letters with Lucy stay page checks.
- **House control (prepared).** Settings starts empty. Saving a trusted HTTPS origin and its credential in Keychain makes the controls available at home. On a service page, restart that service or one of its listed containers. On Weekly SD backup, start the existing job. On Uptime Kuma, choose a house monitor to pause, resume or check once. Every change requires confirmation and Face ID. The app checks fresh state and independent readings before reporting success. A Pi-hole service restart goes through house control and never calls the Pi-hole DNS restart API.

The [house control contract](docs/house-control.md) lists the targets and checks. This repository does not install the listener. Pi Keeper still needs to provide HTTPS and review the gate. The current tunnel has an HTTP loopback hop, so the app keeps these new controls closed away from home. Mailbox and offline stay view-only.

Pi health is look-only. It shows the processor, temperature, memory, disk, and uptime, plus a day chart. Services and containers are readings. Alerts stay in the app and never name a person. The phone does not keep an SSH key.

### Native streaming settings are blocked

The repository names no HTTPS configuration API for AIOStreams, MediaFlow Proxy or AIOMetadata. Native changes to sources, sorting, filters, proxy settings, posters, details and Redis must wait for documented write and verification calls. Pi Stats does not submit dashboard forms. **Test page** and **Open dashboard** remain available at home only.

### Home Assistant

Settings has an empty HTTPS address and a masked long-lived token field. The Keychain account `homeassistant.longLivedToken` holds this pair separately from house control, Pi-hole and Access. Saving sends nothing. The fixture reader checks `GET /api/` before `GET /api/states` or `GET /api/states/{entity}`. It refuses HTTP, redirects, unrelated entity responses and any connection outside home mode.

The running app still uses Kuma for server health. No trusted listener address, token or approved device service list is supplied here, so device writes remain unavailable. No Home Assistant API route is open on the away gateway. Restarting the server or its container is a separate house control action.

## Away mode

At home the app talks to the Pi at `192.168.1.78`. Away from home it calls `https://pistats.thestreetfam.com`.

That name is published by the Pi's existing Cloudflare Tunnel, `pi-grok-stats`. Cloudflare Access checks a service token. `cloudflared` protects the hostname with Access, checks the Access JWT, and connects to `http://127.0.0.1:8448`. The public name is the Host, and the gate accepts it. The origin uses `127.0.0.1` because the gate binds IPv4 only. The gate allows only the paths in `gateway/allowlist.json`. Pi Keeper reviews and deploys the gate. The steps, checks, and undo are in `gateway/README.md`. Plain words for the house are in `docs/away-tunnel.md`.

Brandy does not set this up. Proton VPN can stay on. The phone is calling a public name, not the house address, so the VPN does not have to be off.

The Access token stays in the iOS Keychain. It is not in this repository. If it leaks, rotate it in Cloudflare Access and update the phone. The old token stops working. Do not paste it into chat.

Keep the decrypted IPA private.

The gate does not rate limit. One free Cloudflare rule does, described in `gateway/README.md`. The prepared gate files allow the same Pi-hole changes and verification reads as at home. **Pi Keeper still needs to deploy the updated gate** before rule edits, list changes, group and client changes, and local name changes work away from home. List changes require a fresh read and a newer gravity update time. Added or enabled lists also need a usable copy after gravity. The gate requires exactly `?restart=false` for host and CNAME writes. The phone never reloads DNS.

The Pi can still push a read-only report to a free Cloudflare Worker, the mailbox: live numbers every 10 seconds and a day of history every 5 minutes. Nothing on the Pi listens for that report, and no router port changes. See `mailbox/README.md`. The tunnel forwards the allowed API calls, including lookup logs and client lists, to the phone. The mailbox does not.

The app checks the connection again when it comes to the front, when the network changes, and on pull-to-refresh. It never reads the Wi-Fi name.

Away through the mailbox is view-only. A badge shows how old the numbers are: "Away · updated 12s ago", a stale look after a minute, and "Pi hasn't reported in 3 min" after three. Pausing, the allow and deny lists, the logs, top domains and devices, and the device list show "Only at home".

Settings > Away holds the mailbox address and the read token. The token is masked, lives only in the Keychain, shows "Saved" with no way to reveal it, and can be replaced or removed.

### Provisioned IPA

So nobody has to type anything on a phone, a build can carry the mailbox. After deploying, Bradley adds the repo secrets `AWAY_MAILBOX_URL` and `AWAY_READ_TOKEN` with `gh secret set`, reading from stdin. The commands are in `mailbox/README.md`.

With both secrets, the IPA step of CI also produces the `streetpi-provisioned-ipa-encrypted` artifact. On first launch, if this phone has no mailbox, the app fills the Keychain from the build. A mailbox already saved is kept, and Remove stays removed. A build without the secrets, including every local and test build, has no mailbox and Away stays unconfigured until someone fills in Settings.

This repository is public, and anyone signed in to GitHub can download its Actions artifacts. That is why the normal `streetpi-unsigned-ipa` artifact never holds the mailbox, and the provisioned one is encrypted with the read token. Open it with the read token in the `AWAY_READ_TOKEN` environment variable. Keep the decrypted IPA private, and never share the opened file:

```sh
openssl enc -d -aes-256-cbc -md sha256 -pbkdf2 -iter 200000 -pass env:AWAY_READ_TOKEN \
  -in StreetPi-provisioned.ipa.enc -out StreetPi-provisioned.ipa
```

The opened IPA holds the read token in plain form, so treat it like the token.

### What leaves the house

This list is the mailbox only. The tunnel is a different path, and it forwards the allowed API calls.

Only these numbers and words go to the mailbox:

- Ad blocker: on, off, or unknown, today's lookups and blocked count, the blocked percent, how many domains are on the lists, a count of active devices, and lookup totals for the last day.
- The Pi: processor, memory, temperature, disk, uptime, and processor use for the last day.
- Checks: how many are up, plus the name and state of the service checks on the Pi's allowlist.
- Whether the streaming proxy is healthy, when the weekly backup last ran and whether it worked, and whether each reading was fresh.

These never go to the mailbox: device or client names, IP and MAC addresses, the domains anyone looked up, top domains, hostnames, Wi-Fi names, people's names, ports, tokens, and passwords. The mailbox rejects a report with any field it doesn't know, so a bug on the Pi can't add one.

Cloudflare can see the report in transit, and stores the newest report and a day of history. The app has no analytics.

## Look

Aurora, dark only. There is no light palette and no appearance switch. Home is a Briefing and ring gauges for Processor, Temperature, Memory, and Disk. The Porch card and the Lampblack bar meters are retired. The only gradient is the Aurora glow family: the Home aura, the ring arcs, and the headline accent word. The launch film is `StreetPi/Resources/launch-film.mp4`, silent and full-screen on the Aurora ground. Tap to skip. It fades into the Home aura. Reduce Motion shows the poster, then fades, and does not play the video. Replace that one file to change the film. Do not add a second video. `LaunchOverlay` is the seam.

Keep Home compact and good-looking. A vertical stack is fine when the content fits. When a screen has a lot of data, many stat cards, graphs, or other dense information, do not make it a long one-card column. Choose the arrangement that looks best for that amount of content. There is no fixed column count. Large text must wrap or scroll, and nothing truncates or overlaps. The Home screen follows this.

Tabs are House, Ad blocker, Pi, and Settings. The iPad uses a sidebar.

Closed decisions are in `docs/project-context.md`. The rules are in `AGENTS.md`. Version 1.0.0 still draws the earlier porch screens, in Aurora colors. This section is the rule from 2026-10-24.

## Layout

- `StreetPiCore` — domain model, plain-English status, Pi and mailbox clients, fixtures. Pure Swift. `make test-core` runs on Linux.
- `StreetPi` — SwiftUI app. iOS 18 minimum, iPhone and iPad.
- `StreetPi.xcodeproj` — open this, or `StreetPi.xcworkspace`.
- `mailbox` — the Cloudflare Worker for Away mode. It has its own tests and deploy steps.

Bundle id defaults to `com.streetfam.streetpi`. Override `STREETPI_BUNDLE_IDENTIFIER` in `Config/Shared.xcconfig`. `STREETPI_APP_GROUP_IDENTIFIER` is reserved and is not an entitlement yet.

Secrets go in the iOS Keychain (`KeychainSecretStore`). Tests use `MemorySecretStore` and the strings `fixture-not-a-real-secret` and `fixture-not-a-real-password`. Those strings are never printed. The mailbox's tokens are Worker secrets, the read token's build copy is a repo secret seen only by the IPA step, and nothing logs a token or a report.

## CI

GitHub Actions runs the core tests and the mailbox tests on Ubuntu and, on a standard `macos-26` runner, the snapshot matrix plus an unsigned `StreetPi-unsigned.ipa`. Do not move that job to a large or extra-large runner.

A missing reference records on the next run, and that run fails. To re-record references after an intended look change, run the CI workflow by hand on the branch with `record` set to `failed`. Download the `design-snapshots` artifact, look at every changed image, and commit the ones that are right. A failed comparison uploads the new image as `snapshot-failures`. No code change turns recording on.

Snapshots cover Home, the ad blocker pages, the machine pages, alerts, Settings, Away mode, and the component gallery, in dark, default and largest Dynamic Type, on a small iPhone, a large iPhone, and an iPad.
