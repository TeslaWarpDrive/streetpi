# House control contract for review

This is a proposed API for Pi Keeper. No listener is installed. Pi Keeper still chooses the port, process manager, TLS certificate, local service mapping and authentication scheme. There is no LAN exception, DNS change, additional public hostname or new router exposure.

The phone needs a trusted HTTPS origin reachable at home. The gateway needs an HTTPS connection to the same listener on the Pi. Require authentication on **every** request. The fixture protocol uses a bearer credential in the Authorization header. Settings stores the origin and credential together in the Keychain account `house.control`. Neither has a default. A changed address requires re-entering the credential. Do not send it to Pi-hole, Kuma, Netdata or the mailbox, follow redirects, or log headers or bodies.

The current tunnel sends requests to Caddy over HTTP on loopback. The running app keeps away house controls closed. The prepared gateway defaults to 404 for these routes. Before enabling them, Pi Keeper needs to ensure that the credential never crosses HTTP and review the route and rate-limit coverage. The existing Cloudflare rule does not count this prefix. The fixture gateway uses a matching HTTPS origin only. Mailbox and offline cannot write.

## Routes

All paths start with `/house-control`. No query, body, wildcard, arbitrary target or additional operation is accepted. Unknown names and routes return 404. The exact pairs are in [the allowlist](../gateway/allowlist.json). A POST can acknowledge acceptance with 2xx. GET returns 200 and a fresh, uncached JSON object with the indicated Boolean. Reject invalid credentials and refuse unsupported operations. Never interpret a name as a command.

| Target | State GET | Action POST | State field |
| --- | --- | --- | --- |
| Service | `/services/{service}` | `/services/{service}/restart` | `running` |
| Container | `/containers/{container}` | `/containers/{container}/restart` | `running` |
| Weekly SD backup | `/backup` | `/backup/start` | `running` |
| Monitor | `/monitors/{monitor}` | Append `/pause`, `/resume` or `/force-check` to the state path | `paused` |

| Service name | Route key |
| --- | --- |
| Pi-hole | `pihole` |
| Unbound | `unbound` |
| DuckDNS updater | `duckdns` |
| Netdata | `netdata` |
| Uptime Kuma | `kuma` |
| AIOStreams | `aiostreams` |
| MediaFlow Proxy | `mediaflow` |
| AIOMetadata | `aiometadata` |
| Home Assistant | `homeassistant` |
| HomeKit bridges | `homekit` |
| Matter Server | `matter` |
| RustDesk | `rustdesk` |

Uptime Kuma runs in Docker with host networking. Restart it through the `kuma` service route only.

The only container restart targets are `mediaflow-duckdns`, `aiostreams`, `mediaflow`, `mediaflow-caddy`, `aiometadata`, `redis`, `homeassistant`, `matter-server`, `rustdesk-hbbs-1` and `rustdesk-hbbr-1`. The family sites and Letters with Lucy remain page checks.

The only monitors are the 28 section and name pairs on the [house fixture](../StreetPiCore/Sources/StreetPiCore/StatusPageFixture.swift). Join section and name with a hyphen, lowercase, replace runs outside ASCII letters, digits and underscores with one hyphen and trim hyphens. For example, the Internet section's Unbound check maps to `internet-unbound`. Resolve the exact pair on the published `house` page on each request. Refuse missing and ambiguous matches. Never take a numeric ID from the caller. Kuma administration credentials stay on the Pi.

## Verification

Confirmation and Face ID precede the request. The phone sends one POST at most. It checks state immediately and can repeat the reads six times at ten-second intervals. A timeout, stale reading, changed connection or missing proof leaves the result unconfirmed.

- Require a running service and an independent check. Pi-hole needs `GET /api/info/login` with DNS answering. This restart uses the house listener exclusively. Netdata needs recognizable `/api/v1/info` or `/api/v2/info` data. Kuma needs its published `/api/status-page/house`. Other services need newer successful beats for the checks named on that service page.
- Require a running container, a newer successful beat for its matching container check and the exact Docker group in Netdata's `GET /api/v1/charts`.
- Start only the existing weekly SD job. Reject a concurrent start atomically with 409. The phone checks that the job is idle first and waits for it to finish. Only a newer successful Weekly SD backup beat confirms it. This does not test a restore.
- Pause and resume need a fresh matching `paused` value. A forced check needs a newer beat, even if the result is down. **Read Kuma** only fetches results.
- Compare beats from `GET /api/status-page/heartbeat/house` before and after the POST, using the same current monitor ID for each pair. A missing baseline prevents sending. The weekly check keeps its eight-day limit.
