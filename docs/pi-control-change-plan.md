# Pi control change plan

Review-only plan for the Street house BetteriHome app. Checkout `/agent/repos/streetpi` on `bradley/household-services-f301` at `c4a5138`. This document prepares a later build. It does not edit the repo, deploy, call the live Pi, or change the gateway, router, DNS, or port forwards.

Pi Keeper reviews and deploys any gateway change. This plan names no deploy steps and holds no secrets.

Bradley approved preparing, not deploying, the change that would let the app manage the remaining Pi-hosted controls named below.

## What the tree does today

At home the phone talks to Pi-hole at `https://192.168.1.78/api` with the saved app password and `X-FTL-SID`, to Netdata at `http://192.168.1.78:19999` with no login, and to Kuma at `http://192.168.1.78:3001` for the public `house` status page. Away from home it calls `https://pistats.thestreetfam.com`. The gate at `127.0.0.1:8448` allows only the exact method and path pairs in `/agent/repos/streetpi/gateway/allowlist.json` and `/agent/repos/streetpi/gateway/Caddyfile`. Paths omit the query string. Anything else is 404. Mailbox and offline stay view-only.

Away Pi-hole writes already on the live gate: pause, resume, add one exact deny, add one exact allow, and gravity. Verification reads for those writes are already allowed.

Home-only Pi-hole writes already in the app, hidden on the away gateway, mailbox, and offline: remove or turn a rule off and back on (exact and regex), add, remove, or turn a block list or allow list, add, remove, or turn a group, add or remove a client record or change its comment, and add or remove a local host or CNAME when the app password may write config. Each write uses Face ID and a fresh Pi-hole read. List writes then run gravity and succeed only when `gravity.last_update` is newer. Local-name writes store the record with `restart=false`. The phone does not reload DNS.

`HouseholdAction` has no service restart, container restart, backup trigger, Kuma pause, Kuma force check, Home Assistant call, or streaming config write. `PiSideAsk.changes` is empty. The README says the app does not restart containers, run a backup, pause a Kuma monitor, or send Home Assistant credentials over HTTP.

The gate today proxies Pi-hole, Netdata, and Kuma only. `gateway/test.sh` requires `allowlist.json` and the Caddyfile matchers to be the same exact pairs, and it accepts upstreams `pihole`, `netdata`, `kuma`, and `gateway` only. Parameterized home writes cannot be named as exact paths. The gate body limit is 4KB. Gravity may wait 310 seconds. Every other proxy waits 30 seconds.

## Shared rules for every control in this plan

- Face ID protects the action. Confirmation copy names the house change in plain English and never names a person.
- Success needs a fresh read of the thing that changed. A 2xx reply alone is not success.
- Tests, previews, and snapshots use fixtures and never call a real host.
- Secrets stay in the iOS Keychain. The plan names credential slots, never values.
- Mailbox and offline stay view-only.
- The phone does not keep an SSH key, a Docker socket, or a shell.
- ATS keeps local networking for the house Pi and ordinary HTTPS for away hosts. `NSAllowsArbitraryLoads` stays unset.
- A new listener on the Pi binds in a way the phone can reach at home, and the away gate reaches it on the Pi itself. Publishing a new public hostname, opening a router port, or changing DNS is outside this plan.
- `gateway/test.sh` must keep `allowlist.json` and the Caddyfile in step. Adding a prefix matcher, a query matcher, or a new upstream means changing that check as well as both allow lists.

## Proposed Pi-side control

Several controls have no API the phone can call today. The prepared change would add one small authenticated control on the Pi, reachable at home and through the away gate. Call it the house control in this plan. It is not in the tree now.

The house control would:

- Accept only a closed set of named targets that the app already shows.
- Require a credential stored in the Keychain.
- Restart one named service or container, start the weekly SD backup, and report the state of that target.
- Refuse any name that is not on the closed set.
- Bind so the LAN phone and the local gate can reach it, and so it is not a new public site.

Exact port, process manager, and credential scheme are a later Pi Keeper decision. This plan does not install it.

A house-control credential over plain HTTP on the home LAN is the same class of risk as sending a Home Assistant login over HTTP. The prepared app would send that credential only on HTTPS, or on a connection the product later accepts as safe. Until that listener is HTTPS, or Bradley accepts a home-LAN exception, away and home writes that need the house control stay unbuilt.

---

## 1. Away allowlist for the home Pi-hole writes already in the app

These writes already work at home. Away they are refused because `HomeWrite` is `homeOnly`, `ConnectionMode.awayLive` rejects home-only actions, and the gate has none of the write paths.

### What the app would call

The same Pi-hole v6 calls `PiholeHomeWrites` already builds. Paths below omit the query string, matching the gate.

**Rules**

| Action | Write | Verify |
| --- | --- | --- |
| Remove exact or regex deny or allow | `DELETE /api/domains/{deny\|allow}/{exact\|regex}/{name}` | `GET` the same item path. Success only when Pi-hole returns no such rule. |
| Turn that rule off or on | `PUT` the same item path with `enabled` and the current comment and groups | `GET` the same item path. Success only when `enabled` matches. |

The item `GET` is not on the gate today. Collection reads `GET /api/domains/deny`, `GET /api/domains/allow`, `GET /api/domains/deny/exact`, and `GET /api/domains/allow/exact` are already allowed. Away verification of a home rule write currently uses the item `GET`.

**Lists**

| Action | Write | Verify |
| --- | --- | --- |
| Add a block or allow list | `POST /api/lists` with `type=block` or `type=allow` | `GET /api/lists`, match address and kind, then the existing gravity POST, then `GET /api/stats/summary` until `gravity.last_update` is newer. |
| Turn a list off or on | `PUT /api/lists/{address}` with the same `type` | Same list read, then gravity, then the newer stamp. |
| Remove a list | `DELETE /api/lists/{address}` with the same `type` | Same list read, then gravity, then the newer stamp. |

`GET /api/lists` and `POST /api/action/gravity` are already allowed. Gravity already uses the long timeout.

**Groups**

| Action | Write | Verify |
| --- | --- | --- |
| Add a group | `POST /api/groups` | `GET /api/groups`. Success only when the name is present and enabled. |
| Turn a group off or on | `PUT /api/groups/{name}` | `GET /api/groups`. Success only when `enabled` matches. |
| Remove a group | `DELETE /api/groups/{name}` | `GET /api/groups`. Success only when the name is gone. |

`GET /api/groups` is already allowed.

**Clients**

| Action | Write | Verify |
| --- | --- | --- |
| Add a client record | `POST /api/clients` | `GET /api/clients`. Success only when that client is present. |
| Change a client comment | `PUT /api/clients/{client}` | `GET /api/clients`. Success only when the comment matches. |
| Remove a client record | `DELETE /api/clients/{client}` | `GET /api/clients`. Success only when that client is gone. |

`GET /api/clients` is already allowed. The Clients manage screen reads this list. Desk activity still comes from `GET /api/stats/top_clients`.

**Local names**

| Action | Write | Verify |
| --- | --- | --- |
| Add a host | `PUT /api/config/dns/hosts/{record}` with `restart=false` | `GET /api/config/dns/hosts`. Success only when the record is present. |
| Remove a host | `DELETE` the same item path with `restart=false` | Same GET. Success only when the record is gone. |
| Add a CNAME | `PUT /api/config/dns/cnameRecords/{record}` with `restart=false` | `GET /api/config/dns/cnameRecords`. Success only when the record is present. |
| Remove a CNAME | `DELETE` the same item path with `restart=false` | Same GET. Success only when the record is gone. |

Those two collection GETs are already allowed. The receipt already says name lookup may keep the old answer until the Pi reloads DNS, and that this phone does not reload DNS.

List addresses contain slashes. The app percent-encodes each path segment, so a list URL stays one segment.

### What must change on the Pi

No new listener. Pi-hole already accepts these writes at home when the app password is allowed to. If Pi-hole refuses a config write for local names, that is a Pi-hole permission fact. Home network reach does not need a new port.

### What must change on the gateway

Add the write methods and the item `GET`s to `allowlist.json` and the Caddyfile, both proxied to Pi-hole.

Exact pairs that can be added as they are:

- `POST /api/lists`
- `POST /api/groups`
- `POST /api/clients`

Parameterized paths need a matcher wider than today’s exact `path` lines, still closed to these collections:

- `GET`, `PUT`, and `DELETE` under `/api/domains/deny/exact/`, `/api/domains/deny/regex/`, `/api/domains/allow/exact/`, and `/api/domains/allow/regex/`
- `PUT` and `DELETE` under `/api/lists/`
- `PUT` and `DELETE` under `/api/groups/`
- `PUT` and `DELETE` under `/api/clients/`
- `PUT` and `DELETE` under `/api/config/dns/hosts/` and `/api/config/dns/cnameRecords/`

The gate should still ignore the query string when matching, and still forward the query the app sends (`type=block`, `type=allow`, `restart=false`). `gateway/test.sh` must learn those prefix rows, keep the two allow lists in step, and prove that a nearby path such as `/api/config` as a write, `/api/action/restartdns`, or an extra collection stays 404. Encoded slashes in a list address must still match one segment.

The Cloudflare Free rate-limit rule already counts paths that start with `/api/`, so these Pi-hole writes stay inside that rule. Changing the rule is outside this plan.

App changes that belong with the gate: stop treating these writes as home-only, show the same controls on the live away road, keep Face ID and the fresh read, and keep mailbox and offline refused.

### How the app verifies the result

The same fresh reads the home writes already use, listed above. An unconfirmed receipt stays unconfirmed. A Pi-hole 403 stays a refusal. Gravity still succeeds only on a newer `last_update`. Away gravity may still be cut by the edge near 100 seconds; the app already treats that cut as a later stamp check, not as proof by itself.

### What stays impossible without a further decision

- Pi-hole DNS restart, flush, Teleporter, and any write that reloads DNS after a local-name change. The tree still bans `/api/action/restartdns`, `/api/action/flush`, and `Restart DNS`.
- Query logging on or off. The app only reads `GET /api/config/dns/queryLogging`.
- Changing group membership of a rule, list, or client beyond the comment and enabled fields the current writes already send.
- Editing a local name in place. The current writes add or remove a record.
- Mailbox or offline Pi-hole writes.
- Deploying the widened gate. Pi Keeper does that after a later OK.

---

## 2. Service restarts

The service pages can check these Pi-hosted services and cannot restart them: Pi-hole, Unbound, DuckDNS updater, Netdata, Uptime Kuma, AIOStreams, MediaFlow Proxy, AIOMetadata, Home Assistant, HomeKit bridges, Matter Server, and RustDesk. Family sites and Letters with Lucy are public page checks, not Pi process controls in this tree.

Pi-hole’s own `POST /api/action/restartdns` is named in the tree only as a banned phrase. Unbound, the updater, HomeKit, Matter, and RustDesk have Kuma or TCP checks and no restart API.

### What the app would call

`POST` to the house control, naming one service from the closed set, asking for a restart. At home the phone would call the house-control address on the Pi. Away it would call the same path on `https://pistats.thestreetfam.com`.

The closed set would be the service names the app already uses, plus any host process those pages already treat as that service. A restart of Pi-hole through the house control is a different call from `/api/action/restartdns`. Shipping either one means changing the banned-phrase test that currently keeps DNS restart out of the app.

### What must change on the Pi

Install the house control. It must be able to restart each named service and then report whether that service is running. Pi-hole, Unbound, and Netdata are host services in the current checks. Uptime Kuma runs in Docker with host networking. Its only restart target is the `kuma` service. Streaming, Home Assistant, Matter, RustDesk, and the DuckDNS updater also have named containers. A service restart and a container restart may be the same act or two acts. That mapping is a Pi fact this tree does not record.

The control needs a credential. HTTPS on that listener is required before the app sends the credential, unless Bradley later accepts a home-LAN exception.

### What must change on the gateway

Add a house-control upstream. Allow only the restart `POST` and the state `GET` for the closed set. Keep the existing Pi-hole, Netdata, and Kuma reads. Update `gateway/test.sh` so the new upstream is legal and unknown names stay 404.

A new path prefix would sit outside the current Free rate-limit expression, which counts `/api/`, `/netdata/api/`, and `/kuma/api/` only. Whether to widen that Cloudflare rule is a later decision. This plan does not change Cloudflare.

### How the app verifies the result

After the restart reply, read the house control’s state for that service, and re-read the check the page already uses:

- Pi-hole: `GET /api/info/login` reports DNS answering. A changed dnsmasq `pid` from `GET /api/logs/dnsmasq` is extra evidence.
- Unbound, DuckDNS, streaming, Home Assistant, HomeKit, Matter, RustDesk: the named Kuma checks on the `house` page, after a newer beat.
- Netdata: a fresh `GET` of `/api/v1/info` or `/api/v2/info`.
- Kuma: a fresh `GET /api/status-page/house`.

Success needs the service answering again. A restart reply with the old failed check is unconfirmed.

### What stays impossible without a further decision

- Restarting a name that is not on the closed set.
- Pairing a HomeKit accessory or a Matter device.
- Changing DuckDNS, the updater token, or the public hostname.
- Editing the family site or Letters with Lucy.
- Using SSH, a shell, or Pi-hole’s banned restart path as the app’s call.
- Installing the house control, choosing its port, or deploying the gate.

---

## 3. Container restarts

Container state today is a Netdata `cgroup.docker` reading and the named Kuma checks. The README says the app does not restart containers. Kuma names such as `Container: aiostreams` are checks.

Named containers on the service pages:

- `mediaflow-duckdns`
- `aiostreams`
- `mediaflow`
- `mediaflow-caddy`
- `aiometadata`
- `redis`
- `homeassistant`
- `matter-server`
- `rustdesk-hbbs-1`
- `rustdesk-hbbr-1`

### What the app would call

`POST` to the house control, naming one container from that closed set, asking for a restart. Same home address and away gate path as service restarts.

### What must change on the Pi

The house control must restart only those named containers and report whether each one is running. It must not accept a free-typed container name, an image pull, a compose edit, or a delete.

### What must change on the gateway

The same house-control upstream as service restarts. Allow the container restart `POST` and the container state `GET`. Unknown names stay 404.

### How the app verifies the result

Re-read the house control’s container state, the matching Kuma `Container: …` check, and the Netdata `cgroup.docker` reading for that container. Success needs the container running. A Kuma check that is still down, or a missing Netdata cgroup, stays unconfirmed.

### What stays impossible without a further decision

- Restarting a container the app does not already name.
- Creating, removing, or updating a container.
- Treating a Kuma container check as a restart API.
- Netdata writes that change alerts, charts, or settings.

---

## 4. Backup trigger

The weekly SD backup reports to Kuma as `Weekly SD backup`. The mailbox can report the last backup and cannot start one. The phone can read the check-in and cannot start a backup. A check-in is not a restore test.

### What the app would call

`POST` to the house control, asking it to start the existing weekly SD backup job. At home and away, the same house-control path as the restarts.

### What must change on the Pi

The house control must start the job the Pi already runs, refuse a second start while that job is running, and report whether a run is in progress. The job itself stays the Pi’s current backup. This plan does not change where the copy is stored.

### What must change on the gateway

Allow that backup `POST` and a backup state `GET` on the house-control upstream.

### How the app verifies the result

The start reply is not success. Success is a later Kuma beat for `Weekly SD backup` that is newer than the beat read before the trigger, and that beat reports success. The app already treats an eight-day backup limit on the live page. If the job is still running, the receipt stays waiting or unconfirmed. The mailbox still cannot start a backup; away start needs the live gate.

### What stays impossible without a further decision

- A restore test.
- Changing the backup schedule, destination, or retention.
- Starting a backup from the mailbox.
- Treating an old successful check-in as proof that this trigger ran.

---

## 5. Kuma pause or force check

The app reads `GET /api/status-page/house` and `GET /api/status-page/heartbeat/house`. **Read Kuma** fetches the latest results and does not start a new monitor run. The public page has no login. The tree names no Kuma login, Socket.IO session, or monitor-write path. Away, Kuma stays on slug `house` only.

### What the app would call

The public status-page GETs cannot pause a monitor or force a check. The prepared app would call the house control:

- pause one named monitor that the `house` page already shows
- resume that monitor
- force one new check of that monitor

Monitor identity stays the section name plus the monitor name, matching the current rule that tiles bind by name and never by a hardcoded id.

A second design would put a Kuma admin credential on the phone and speak Kuma’s own control API through the gate. That API is not named in this tree. The house-control path keeps the Kuma admin secret on the Pi.

### What must change on the Pi

The house control must log in to Kuma locally, pause or resume one named monitor, or ask Kuma to run one check, then report that monitor’s paused state. The public status page stays the read path the app already uses.

### What must change on the gateway

Keep the two public `house` GETs. Add the house-control pause, resume, force-check, and monitor-state paths. Do not open other Kuma slugs, the Kuma admin UI, or Socket.IO through the current `/kuma` prefix unless a later decision names that design.

### How the app verifies the result

- Pause: a later status-page or house-control read shows that named monitor paused.
- Resume: that monitor is no longer paused.
- Force check: the heartbeat GET already used by the app shows a newer beat for that monitor id after Kuma records it.

**Read Kuma** stays a fetch of the latest results. Force check is a separate Face ID action.

### What stays impossible without a further decision

- Adding, deleting, or editing a monitor.
- Changing the status-page slug away from `house` on the gate.
- Pausing a monitor from the mailbox.
- Putting a Kuma admin password on the phone, unless Bradley later picks that design over the house control.

---

## 6. Home Assistant over a safe connection

The house dashboard uses HTTP. BetteriHome will not send a login over that connection. The service page cannot control devices. Checks are Kuma only: `Home Assistant` and `Container: homeassistant`. The tree names no Home Assistant URL, port, or token.

A safe connection here means HTTPS, with the token in the Keychain, and no credential on plain HTTP.

### What the app would call

After Home Assistant answers HTTPS, the app would call Home Assistant’s HTTP API on that HTTPS origin:

- `GET /api/` to confirm the API is the one that accepted the token
- `GET /api/states` and `GET /api/states/{entity}` to read
- `POST /api/services/{domain}/{service}` for one confirmed device action

At home the phone would use the Home Assistant HTTPS address saved in Settings. Away, the gate would proxy a `/homeassistant` prefix, or another prefix Pi Keeper names, to that HTTPS listener on the Pi.

The token is a long-lived Home Assistant token in the Keychain. It is not the Pi-hole app password and not the away Access secret.

### What must change on the Pi

Home Assistant must answer HTTPS with a certificate the phone can trust. The current HTTP dashboard can stay for people in the house; BetteriHome will not send the token there. A Home Assistant user or token with the rights the chosen device actions need must exist. Pairing, add-on installs, and OS updates stay outside this call set.

If Home Assistant cannot offer HTTPS, the house control could hold the Home Assistant token and expose a small HTTPS device API. That is a further design. The product rule in the tree is that BetteriHome will not send a Home Assistant login over HTTP.

### What must change on the gateway

Add a Home Assistant upstream only after the Pi listener is HTTPS. Allow the named API paths above, or a closed subset of services Bradley later names. Keep stripping Access headers and cookies before the proxy, as the other upstreams do. Forward the Home Assistant `Authorization` header. The gate body limit is 4KB, which is enough for a normal service call and too small for a backup upload or a large config post.

Home Assistant’s own HTTPS port on the Pi is a Pi Keeper choice. The away path still goes through the existing tunnel hostname. This plan does not add a second public name.

### How the app verifies the result

After a device action, `GET /api/states/{entity}` must show the requested state. A service-call 200 with the old state is unconfirmed. Server health still uses the existing Kuma checks. Container restart of `homeassistant` stays the container control in section 3, verified by that container check.

### What stays impossible without a further decision

- Sending the Home Assistant token over HTTP.
- Controlling devices before HTTPS exists.
- Dwains Dashboard or HACS edits, add-on installs, and Home Assistant OS updates.
- Treating the Kuma Home Assistant check as a device API.
- Away Home Assistant while the gate has no Home Assistant upstream.

---

## 7. Native streaming config

AIOStreams, MediaFlow Proxy, and AIOMetadata are Kuma checks plus fixed HTTPS pages:

- `https://aio.boxguy.duckdns.org:8443/`
- `https://boxguy.duckdns.org:8443/`
- `https://meta.boxguy.duckdns.org:8443/`

**Test page** is an unauthenticated header check. **Open dashboard** is Safari inside BetteriHome and does not pass BetteriHome credentials. Away, streaming dashboards stay closed. The pages say the phone cannot change sources, sorting, filters, the proxy, posters, details, or Redis. The tree names no config API for these services.

### What the app would call

Each service needs a named HTTPS config API. This tree does not name those paths. The prepared app would call only the paths a later reading of each service’s own API records, for the settings the service pages already name:

- AIOStreams: sources, sorting, and filters
- MediaFlow Proxy: the proxy settings the page already treats as the proxy
- AIOMetadata: posters, details, and Redis

Until those paths are named, the app has nothing safe to call. Guessing a dashboard form POST is outside this plan.

If a config API needs a login, that credential lives in the Keychain and is sent only on HTTPS. **Open dashboard** stays a separate Safari view.

At home the phone would call each service’s HTTPS config origin. Away, the gate would need an upstream per service, or one streaming prefix, to those HTTPS listeners. The current gate does not proxy the DuckDNS hosts.

### What must change on the Pi

Each streaming service must expose a config API the phone can call, on HTTPS, with a credential if the API requires one. If a service has only its HTML dashboard, native config stays impossible until that service gains an API or the house control wraps one. Redis itself is not given a public write from this plan unless AIOMetadata’s own API is the writer.

### What must change on the gateway

Add streaming config upstreams only for named API paths. Keep **Test page** as a home header check unless a later decision opens those pages away from home. Do not put the DuckDNS dashboard hosts on the gate as a general reverse proxy.

### How the app verifies the result

Re-read the same setting from the config API and succeed only when it matches the request. Then re-read the existing Kuma health checks. A matching setting does not prove playback. **Test page** still checks the address, not the contents, and still does not prove playback.

### What stays impossible without a further decision

- Native config while a service has no named API.
- Opening streaming dashboards away from home.
- Passing BetteriHome credentials into Safari.
- Treating a page check as proof of playback.
- Changing DuckDNS names or certificates for those hosts.

---

## Build order if Bradley later says to build

1. Widen the away gate and the app so the home Pi-hole writes already in the app work on the live away road, with the same Face ID and fresh reads. This step needs no new Pi listener.
2. Specify the house control’s closed set, HTTPS listener, and Keychain credential, then prepare service restarts, container restarts, backup trigger, and Kuma pause or force check against fixtures.
3. Prepare Home Assistant only after an HTTPS address and token slot exist.
4. Prepare native streaming config only after each service’s config API is named.

Each step stays in the repo until Pi Keeper is asked to change the Pi or deploy the gate.

## What this plan does not approve

- Deploying the gateway, installing a listener, or changing the Pi, router, DNS, or port forwards.
- Mailbox writes, Tailscale, SSH on the phone, or `NSAllowsArbitraryLoads`.
- Netdata setting writes, query-log switches, DNS reload, Teleporter, HomeKit or Matter pairing, site edits, backup restore, or Kuma monitor editing.
- Any secret value.

## Sources

- `/agent/repos/streetpi` at `c4a5138`
- `/cursor/stores/bc-577cb48d-66d1-4748-b019-be7e02a76c0c/internal/missing-pi-controls.md` (inventory at `c34905d`; home Pi-hole writes landed after that)
- `/agent/repos/streetpi/gateway/allowlist.json`
- `/agent/repos/streetpi/gateway/Caddyfile`
- `/agent/repos/streetpi/gateway/README.md`
- `/agent/repos/streetpi/gateway/test.sh`
- `/agent/repos/streetpi/README.md`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/HomeWrite.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/PiholeHomeWrites.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/PiholeHomeActions.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/DNSRoutes.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/ConnectionMode.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/PiService.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/ActionPolicy.swift`
- `/agent/repos/streetpi/StreetPiCore/Sources/StreetPiCore/PiSideAsk.swift`
