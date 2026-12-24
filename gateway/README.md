# Pi Stats gateway

This is the small gate on the Pi for away mode. Pi Keeper reviews it and deploys it. Nothing in this repository starts it, and nothing here changes the Pi, Cloudflare, or DNS.

At home the phone talks to the Pi on the house network (`192.168.1.78`): Pi-hole on `https` port 443, Netdata on port 19999, and Uptime Kuma on port 3001. Away from home the phone calls `https://pistats.thestreetfam.com`. That name is already published by the Cloudflare Tunnel `pi-grok-stats`. Cloudflare Access checks the service token. `cloudflared` is set to protect the hostname with Access, so it checks the Access JWT and then connects to `http://127.0.0.1:8448` with Host `pistats.thestreetfam.com`.

The gate is stock `caddy:2` with no plugins. The site address is `http://:8448`, so that Host matches. `bind 127.0.0.1` keeps the socket on `127.0.0.1`. It allows only the method and path pairs in `allowlist.json`. A `path` row matches an exact path. A `prefix` row requires one nonempty item after the final slash. Encoded slashes in a list URL stay inside that item. PUT and DELETE for individual host and CNAME records require exactly `?restart=false` to prevent a DNS restart. A missing query, a different value or any extra parameter returns 404. For other Pi-hole, Netdata and Kuma routes the gate ignores the query when matching and forwards it unchanged, including `type=block` and `type=allow`. Anything else is 404. A request with no `Cf-Access-Jwt-Assertion` header is 403. The gate checks that the header is present. It does not check the signature. The signature check is `cloudflared`'s job, which is why this socket stays on `127.0.0.1` and is not published on the LAN.

The prepared files allow Pi-hole rule edits and item reads for exact and regex rules on both lists. They also allow changes to block and allow lists, groups, clients, local hosts and CNAME records. Pi Keeper still needs to deploy the updated gate before these changes work on the live away connection. Mailbox and offline stay view-only. The phone checks each change with a fresh read and waits for a newer gravity timestamp after list changes. For added or enabled lists it then checks that Pi-hole has a usable copy, including a cached copy. The phone never reloads DNS.

Pi-hole is proxied to `https://127.0.0.1:443` with SNI `pi.hole` and the Pi-hole CA in `/etc/caddy/pihole-ca.pem`. Verification stays on. Do not set `insecure_skip_verify`. Netdata paths under `/netdata` are forwarded to `127.0.0.1:19999` with that prefix removed. Kuma paths under `/kuma` are forwarded to `127.0.0.1:3001` with that prefix removed. `GET /healthz` is answered by the gate itself.

Before the proxy, these headers are removed: `CF-Access-Client-Id`, `CF-Access-Client-Secret`, `Cf-Access-Jwt-Assertion`, and `Cookie`. The Pi-hole session header `X-FTL-SID` is left in place so Pi-hole can see the session. The body limit is 4KB. Gravity (`POST /api/action/gravity`) may wait 310 seconds for response headers. Every other proxy waits 30 seconds. `GET /api/queries` and `GET /api/logs/dnsmasq` are flushed immediately. Access logs and the runtime HTTP error log drop item values, the query string and the request headers before the line is written. There is no rate limit in Caddy.

Netdata's `GET /netdata/api/v2/data` fallback is on the allowlist. Kuma stays on the slug `house` only. Track A will force `house` when the phone is away, so a different slug is not on this gate.

## Prepared house control

The [listener contract](../docs/house-control.md) adds 158 exact method and path pairs under `/house-control`. The gate checks the escaped URI, rejects queries on these routes and keeps the full path. It drops the Pi-hole session header here and only passes Authorization to the HTTPS house control. Unknown service, container and monitor names return 404.

The default `control_closed` handler returns 404 even for known targets. The `control_https` snippet is for review. It needs Pi Keeper's choice of `HOUSE_CONTROL_PORT` and `HOUSE_CONTROL_TLS_NAME` with a trusted certificate. No listener port or credential is supplied. Keep `HOUSE_CONTROL_HANDLER` unset on the current HTTP loopback origin. The Docker test selects the HTTPS handler only for a disposable fixture. No change to Cloudflare, its rate limit or the public hostname is included.

## Before you deploy

1. Replace `<PIN-ME>` in `compose.yaml` with the digest of the `caddy:2` image you intend to run. `gateway/test.sh` uses the floating `caddy:2` tag on a dev machine so the placeholder does not have to be a real digest. Do not deploy the floating tag. A pull on 2026-11-01 resolved `caddy:2` to v2.11.7, digest `sha256:36c24ad91a7ff7bc4c87fe22bfa8df3c4b18da0773d73fc12ee2c52b98c0bb7e`. That observation is not a pin.
2. Choose where the Pi-hole CA certificate lives on the Pi. Edit the volume line so that host path is mounted at `/etc/caddy/pihole-ca.pem`, read-only. The container path is fixed because the Caddyfile trusts that file. Mount the certificate only. Do not mount a private key. Do not commit the certificate or the key.
3. Keep the socket on `127.0.0.1`. The site address is `http://:8448` and `bind 127.0.0.1` is the line that keeps it off other interfaces. Do not put the host back on the site address, or cloudflared's Host will match nothing. Do not listen on `0.0.0.0`, and do not publish the port in Compose. Host networking is there so the gate can reach the other listeners on the Pi, not so the LAN can reach the gate.
4. Point the existing tunnel hostname `pistats.thestreetfam.com` at `http://127.0.0.1:8448`, and send that public name as Host. The hostname stays protected with Access. Use `127.0.0.1` in the origin URL. `localhost` can resolve to `::1`, and this socket is IPv4 only, so `http://localhost:8448` does not reach the gate. This repository does not make that change.
5. On the Pi, confirm Pi-hole still requires a session for API calls from this machine:

```sh
pihole-FTL --config webserver.api.localAPIauth
```

The output should be `true`. The gate connects to Pi-hole at `127.0.0.1`. When this is `false`, Pi-hole treats that connection as already allowed, and a call with no `X-FTL-SID` returns data. Leave it `true`.
6. After `docker compose up`, run the "401 with no SID" check below before you add the rate limit or call the deploy done.

The stock image's binary is owned by a non-root user and has `cap_net_bind_service` set on the file. Dropping every capability makes Linux refuse to start it (`operation not permitted`). Compose drops every capability and adds `NET_BIND_SERVICE` back only so that file can be executed. Port 8448 does not need it. `no-new-privileges` is set. The root filesystem is read-only. `/data`, `/config`, and `/tmp` are tmpfs. Memory is 64m, CPUs are 0.25, and the process limit is 64. The container restarts unless stopped. Docker keeps three 1m JSON log files.

## Deploy

Run these on the Pi, from this directory, after the pin and the CA path are filled in.

```sh
docker compose up -d
docker compose ps
```

Then run the 401 check in Checks. Then add the Cloudflare rate limit rule below, and run the other checks.

## Rate limit

The free Cloudflare plan allows one rate limiting rule. Free allows only Path and Verified Bot in the expression; Host requires a paid plan. The only counting characteristic is IP. The only period is 10 seconds, and the only block duration is 10 seconds. Do not add a second rule, and do not add a rate limit to the Caddyfile. Availability is listed at <https://developers.cloudflare.com/waf/rate-limiting-rules/#availability>.

Use one rule:

- Expression, Path field only: the path starts with `/api/`, `/netdata/api/`, or `/kuma/api/`.

```
(starts_with(http.request.uri.path, "/api/") or starts_with(http.request.uri.path, "/netdata/api/") or starts_with(http.request.uri.path, "/kuma/api/"))
```

This Free rule cannot be scoped to `pistats.thestreetfam.com`. Matching paths on other hostnames in the zone share the IP counter and can block each other. Keep the Path-only rule to stay on the free plan.

- Characteristic: IP.
- Requests: 60 in 10 seconds. More than 60 requests from one IP in that period blocks for 10 seconds.
- Action: Block.
- Mitigation timeout: 10 seconds.

`/healthz` is not under those prefixes, so this rule does not count it. Cloudflare's counter can lag by a few seconds, and it counts per data center, so the Pi may still see a short burst.

## Gravity

Cloudflare cuts a proxied response at about 100 seconds. Gravity on the Pi can take longer. The gate waits up to 310 seconds for gravity's response headers, so the gate is not what cuts the call. The app expects the cut at about 100 seconds. A phone that stops waiting is not, by itself, a failed gravity run.

### R1 live cut test and ship gate

After Pi Keeper deploys the gateway, complete this checklist before track A ships. Record the date, Pi-hole FTL version, and each result. This repository does not run these live checks. Keep credentials out of commands, logs, screenshots, and the result record.

1. Note Pi-hole's `gravity.last_update`.
2. Start `POST /api/action/gravity` through the gate.
3. Drop the client after about 10 seconds.
4. Confirm `gravity.last_update` has changed. If it has not changed, gravity did not keep going after the cut. Redesign start-then-check-back before track A ships.
5. Through the public away hostname, request `/healthz` with an already revoked Access service key. Disable redirect following and record the HTTP status only. Confirm the status is **403**. A 302, 401, or other status does not pass this gate.
6. On the small iPhone, set Dynamic Type to the largest accessibility size. Open Settings after the rejected-key notice appears. Scroll to **Save new key**, enter a valid replacement key, and save it successfully. Confirm the notice clears and an away refresh succeeds. Record the result without capturing either key.

All steps must pass before shipping. Pi Keeper owns the live gateway checks. Do not revoke keys or change infrastructure as part of repository verification.

## Checks

Call `127.0.0.1`. A name such as `localhost` can resolve to IPv6, and the gate does not listen there. The samples use an obvious fake header. That is enough for these checks, because the gate only checks that the header is present. Do not put a real token in a shell command.

```sh
# No JWT. Host is the public name. Expect 403.
curl -sS -o /dev/null -w '%{http_code}\n' \
  -H 'Host: pistats.thestreetfam.com' \
  http://127.0.0.1:8448/healthz

# Header present. Expect 200 from the gate itself, body "ok".
curl -sS -D - \
  -H 'Host: pistats.thestreetfam.com' \
  -H 'Cf-Access-Jwt-Assertion: present' \
  http://127.0.0.1:8448/healthz

# Unknown path, header present. Expect 404, not an empty 200.
curl -sS -o /dev/null -w '%{http_code}\n' \
  -H 'Host: pistats.thestreetfam.com' \
  -H 'Cf-Access-Jwt-Assertion: present' \
  http://127.0.0.1:8448/admin/

# Pi-hole login info, header present. Expect the Pi-hole status, often 200.
curl -sS -o /dev/null -w '%{http_code}\n' \
  -H 'Host: pistats.thestreetfam.com' \
  -H 'Cf-Access-Jwt-Assertion: present' \
  http://127.0.0.1:8448/api/info/login

# JWT present, no X-FTL-SID. Expect 401 from Pi-hole when localAPIauth is true.
curl -sS -o /dev/null -w '%{http_code}\n' \
  -H 'Host: pistats.thestreetfam.com' \
  -H 'Cf-Access-Jwt-Assertion: present' \
  http://127.0.0.1:8448/api/stats/summary
```

The health response should include `X-Content-Type-Options: nosniff` and `Cache-Control: no-store`.

A cloudflared origin health check that calls `/healthz` without the JWT header gets 403. Access has already decided for requests that came through the tunnel. Prefer no separate origin health check, or send the header from the Pi only.

`gateway/test.sh --static` compares the allowlist and matchers with Python alone. Run `gateway/test.sh` for the full check. It needs Docker, builds a throwaway CA in a temp directory, and never writes a key into the repo. It is not a Pi deploy.

## Logs

`docker logs` shows JSON. The access log and the runtime HTTP error log drop item values, the query string and the request headers before a line is written. That includes `Cf-Access-Client-Id`, `Cf-Access-Client-Secret`, `Cf-Access-Jwt-Assertion`, and `X-FTL-SID` on a 502, a timeout, or a TLS failure. Do not turn on debug logging. Debug lines can put a URL back. The Docker log cap is 1m times 3 files.

## Undo

From this directory:

```sh
docker compose down
```

That stops the listener on `127.0.0.1:8448`. Leave the tunnel `pi-grok-stats` in place. If the public name should stop answering, pause that hostname on the existing tunnel. Do not delete the tunnel, and do not change DNS, as part of undoing the gate. Disable the rate limit rule in Cloudflare if you want the free-plan slot back.

## Allowlist

`allowlist.json` and the named matchers in the Caddyfile are the same list. Adding a path means editing both. `gateway/test.sh` fails if they drift. Upstream is `pihole`, `netdata`, `kuma`, `house-control` or `gateway`.
