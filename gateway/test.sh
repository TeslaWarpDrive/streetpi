#!/usr/bin/env bash
# Dev check for the away gateway. Needs Docker and a throwaway CA in a temp dir.
# It does not talk to the Pi, Cloudflare, or DNS, and it does not keep the keys.
set -euo pipefail

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$root"

python3 - <<'PY'
import json, re, sys
from pathlib import Path
text = Path("Caddyfile").read_text()
allow = json.loads(Path("allowlist.json").read_text())
if not isinstance(allow, list) or not allow:
    sys.exit("allowlist.json is not a list")
expected = {}
for row in allow:
    kind = "prefix" if "prefix" in row else "path"
    if set(row) != {"method", kind, "upstream"}:
        sys.exit(f"bad allowlist row: {row}")
    if row["upstream"] not in {"pihole", "netdata", "kuma", "gateway", "house-control"}:
        sys.exit(f"bad upstream: {row}")
    path = row[kind]
    if not re.fullmatch(r"/[A-Za-z0-9_/-]+", path):
        sys.exit(f"bad allowlist path: {path}")
    if (row["upstream"] == "house-control") != path.startswith("/house-control/"):
        sys.exit(f"wrong control upstream: {row}")
    if kind == "prefix":
        if not path.endswith("/") or row["upstream"] != "pihole":
            sys.exit(f"bad item prefix: {row}")
        local_name = path in {"/api/config/dns/hosts/", "/api/config/dns/cnameRecords/"}
        query = "[?]restart=false" if local_name else "([?].*)?"
        matcher = "vars_regexp {http.request.uri} ^" + path + "[^/?]+" + query + "$"
    else:
        matcher = "path " + path
    key = (row["method"], matcher)
    if key in expected:
        sys.exit(f"duplicate allowlist row: {key}")
    expected[key] = row

found = {}
for match in re.finditer(r"(?ms)^\s*@(\w+) \{\n(.*?)^\s*\}", text):
    name, body = match.groups()
    rule = re.fullmatch(r"\s*method ([A-Z ]+)\n\s*(.+)\s*", body)
    if not rule or name in found:
        sys.exit(f"bad or duplicate matcher: {name}")
    if name.startswith("control_"):
        # Only literal, anchored alternatives. Expand them to exact rows for comparison.
        route = re.fullmatch(
            r"vars_regexp \{http.request.uri\} \^(/house-control/[a-z]+)(?:/\(([a-z0-9_|-]+)\))?(/[a-z-]+)?\$",
            rule[2]
        )
        if not route or rule[1] not in ("GET", "POST"):
            sys.exit(f"bad house control matcher: {name}")
        names = route[2].split("|") if route[2] else []
        if "" in names:
            sys.exit(f"empty target in {name}")
        paths = [route[1] + "/" + target for target in names] or [route[1]]
        found[name] = [(rule[1], "path " + path + (route[3] or "")) for path in paths]
    else:
        found[name] = [(method, rule[2]) for method in rule[1].split()]
by_pair = {pair: name for name, pairs in found.items() for pair in pairs}
if len(by_pair) != sum(map(len, found.values())):
    sys.exit("duplicate method and matcher")
if by_pair.keys() != expected.keys():
    missing = sorted(expected.keys() - by_pair.keys())
    extra = sorted(by_pair.keys() - expected.keys())
    sys.exit(f"drift missing={missing} extra={extra}")

handles = {}
for match in re.finditer(r"handle\s+@([A-Za-z0-9_]+)\s*\{([^}]*)\}", text):
    if match[1] in handles:
        sys.exit(f"duplicate handle: {match[1]}")
    handles[match[1]] = match[2]
handles.pop("nojwt", None)
if set(handles) != set(found):
    missing = sorted(set(found) - set(handles))
    extra = sorted(set(handles) - set(found))
    sys.exit(f"matcher and handle names differ missing={missing} extra={extra}")

stream = {("GET", "/api/queries"), ("GET", "/api/logs/dnsmasq")}
gravity = {("POST", "/api/action/gravity")}
for key, row in expected.items():
    pair = (row["method"], row.get("path", row.get("prefix")))
    body = handles[by_pair[key]]
    upstream = row["upstream"]
    if pair in stream:
        expect = "import pihole_stream"
    elif pair in gravity:
        expect = "import pihole_gravity"
    elif upstream == "pihole":
        expect = "import pihole"
    elif upstream == "netdata":
        expect = "import netdata"
    elif upstream == "house-control":
        expect = "import house_control"
    elif upstream == "kuma":
        expect = "import kuma"
    else:
        expect = 'respond "ok" 200'
    if body.strip() != expect:
        sys.exit(f"{pair} handle is missing {expect!r}")

if text.count("flush_interval -1") != 1:
    sys.exit("flush_interval -1 must appear once")
if "response_header_timeout 310s" not in text:
    sys.exit("gravity timeout missing")
if text.count("response_header_timeout 30s") != 5:
    sys.exit("expected five 30s proxy timeouts")
for needle in (
    "import {$HOUSE_CONTROL_HANDLER:control_closed}",
    "reverse_proxy https://127.0.0.1:{$HOUSE_CONTROL_PORT}",
    "tls_server_name {$HOUSE_CONTROL_TLS_NAME}",
    "header_up -X-FTL-SID",
    "admin off",
    "auto_https off",
    "http://:8447",
    "log default",
    "bind 127.0.0.1",
    "max_size 4KB",
    "tls_server_name pi.hole",
    "tls_trust_pool file /etc/caddy/pihole-ca.pem",
    "uri strip_prefix /netdata",
    "uri strip_prefix /kuma",
    "@nojwt not header Cf-Access-Jwt-Assertion *",
    "request>headers delete",
    "resp_headers delete",
):
    if needle not in text:
        sys.exit(f"Caddyfile missing {needle}")
if "http://127.0.0.1:8447" in text:
    sys.exit("site address still pins Host to 127.0.0.1")
if text.count("request>headers delete") < 2:
    sys.exit("request headers must be dropped on the access log and the default log")
if "insecure_skip_verify" in text or "rate_limit" in text:
    sys.exit("Caddyfile contains a forbidden directive")
if "0.0.0.0" in text:
    sys.exit("Caddyfile listens beyond localhost")

compose = Path("compose.yaml").read_text()
for needle in (
    "pistats-gateway",
    "caddy:2@sha256:<PIN-ME>",
    "network_mode: host",
    "read_only: true",
    "cap_drop:",
    "- ALL",
    "cap_add:",
    "- NET_BIND_SERVICE",
    "no-new-privileges:true",
    "mem_limit: 64m",
    "cpus: 0.25",
    "pids_limit: 64",
    "unless-stopped",
    'max-size: "1m"',
    'max-file: "3"',
    "/etc/caddy/Caddyfile:ro",
    "/etc/caddy/pihole-ca.pem:ro",
    "/data",
    "/config",
    "/tmp",
):
    if needle not in compose:
        sys.exit(f"compose.yaml missing {needle}")
services = "pihole unbound duckdns netdata kuma aiostreams mediaflow aiometadata homeassistant homekit matter rustdesk"
containers = ("mediaflow-duckdns aiostreams mediaflow mediaflow-caddy aiometadata aiometadata_redis "
              "homeassistant matter-server rustdesk-hbbs-1 rustdesk-hbbr-1")
fixture = Path("../StreetPiCore/Sources/StreetPiCore/StatusPageFixture.swift").read_text()
monitors = set()
for section, key in re.findall(r'section\("([^"]+)", monitors: (\w+)\)', fixture):
    block = re.search(r"let " + key + r": \[StatusMonitor\] = \[(.*?)\]", fixture, re.S)
    for name in re.findall(r'monitor\(\d+, "([^"]+)"', block[1]):
        monitors.add(re.sub("[^a-z0-9_]+", "-", (section + "-" + name).lower()).strip("-"))
if len(monitors) != 28:
    sys.exit("review house monitor membership")
closed = {("GET", "/house-control/backup"), ("POST", "/house-control/backup/start")}
for group, targets, actions in [
    ("services", services.split(), ["restart"]), ("containers", containers.split(), ["restart"]),
    ("monitors", monitors, ["pause", "resume", "force-check"])
]:
    for target in targets:
        path = f"/house-control/{group}/{target}"
        closed.add(("GET", path))
        closed.update(("POST", path + "/" + action) for action in actions)
if closed != {(row["method"], row["path"]) for row in allow if row["upstream"] == "house-control"}:
    sys.exit("house control must match the closed set")
print(f"closed: {len(closed)} exact house control pairs")
print(f"drift: {len(allow)} allowlist rows match {len(found)} matchers")
PY

if [[ "${1:-}" == "--static" ]]; then
	exit 0
fi

if ! docker info >/dev/null 2>&1; then
	if sudo -n docker info >/dev/null 2>&1; then
		docker() { sudo docker "$@"; }
	else
		echo "docker is not available" >&2
		exit 1
	fi
fi

tmp=$(mktemp -d)
chmod 700 "$tmp"
container=pistats-gateway-test
started=0

redact() {
	python3 -c '
import sys
text = sys.stdin.read()
for token in (
    "canary-not-a-secret",
    "fake-jwt-not-a-secret",
    "fake-access-client-id",
    "fake-access-client-secret",
    "fake-cookie-not-a-secret",
    "fake-sid-not-a-secret",
    "fixture-control-only",
):
    text = text.replace(token, "[redacted]")
sys.stdout.write(text)
'
}

cleanup() {
	status=$?
	if [[ "$status" -ne 0 && "$started" -eq 1 ]]; then
		echo "---- caddy logs (redacted) ----" >&2
		docker logs "$container" 2>&1 | redact >&2 || true
	fi
	docker rm -f "$container" >/dev/null 2>&1 || true
	if [[ -f "$tmp/pids" ]]; then
		while read -r pid; do
			kill "$pid" >/dev/null 2>&1 || true
		done <"$tmp/pids"
	fi
	rm -rf "$tmp"
	exit "$status"
}
trap cleanup EXIT

say() { printf '%s\n' "$*"; }
die() { printf 'FAIL %s\n' "$*" >&2; exit 1; }

# Throwaway CA and a pi.hole certificate. Keys stay in $tmp and are removed on exit.
openssl req -x509 -newkey rsa:2048 -nodes \
	-keyout "$tmp/ca.key" -out "$tmp/ca.pem" -days 1 \
	-subj "/CN=StreetPi Gateway Test CA" \
	-addext "basicConstraints=critical,CA:TRUE" \
	-addext "keyUsage=critical,keyCertSign,cRLSign" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes \
	-keyout "$tmp/pi.key" -out "$tmp/pi.csr" \
	-subj "/CN=pi.hole" >/dev/null 2>&1
cat >"$tmp/pi.ext" <<'EOF'
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:pi.hole
EOF
openssl x509 -req -in "$tmp/pi.csr" -CA "$tmp/ca.pem" -CAkey "$tmp/ca.key" \
	-CAcreateserial -out "$tmp/pi.crt" -days 1 \
	-extfile "$tmp/pi.ext" >/dev/null 2>&1
chmod 600 "$tmp/ca.key" "$tmp/pi.key"
chmod 644 "$tmp/ca.pem" "$tmp/pi.crt"
openssl x509 -in "$tmp/pi.crt" -noout -ext subjectAltName | grep -q 'DNS:pi.hole'

# Same name as the trusted cert, signed by a CA the gate does not have.
# Keys stay in $tmp. If verification were skipped, this cert would be accepted.
openssl req -x509 -newkey rsa:2048 -nodes \
	-keyout "$tmp/bad-ca.key" -out "$tmp/bad-ca.pem" -days 1 \
	-subj "/CN=StreetPi Untrusted Test CA" \
	-addext "basicConstraints=critical,CA:TRUE" \
	-addext "keyUsage=critical,keyCertSign,cRLSign" >/dev/null 2>&1
openssl req -newkey rsa:2048 -nodes \
	-keyout "$tmp/bad.key" -out "$tmp/bad.csr" \
	-subj "/CN=pi.hole" >/dev/null 2>&1
cat >"$tmp/bad.ext" <<'EOF'
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:pi.hole
EOF
openssl x509 -req -in "$tmp/bad.csr" -CA "$tmp/bad-ca.pem" -CAkey "$tmp/bad-ca.key" \
	-CAcreateserial -out "$tmp/bad.crt" -days 1 \
	-extfile "$tmp/bad.ext" >/dev/null 2>&1
chmod 600 "$tmp/bad-ca.key" "$tmp/bad.key"
chmod 644 "$tmp/bad-ca.pem" "$tmp/bad.crt"

pihole_port=18443
netdata_port=19998
kuma_port=18001
# Throwaway local fixture only. The production listener has no assigned port.
control_port=18444
python3 - "$tmp/Caddyfile" "$pihole_port" "$netdata_port" "$kuma_port" "$control_port" <<'PY'
import pathlib, sys
dest, pihole, netdata, kuma, control = sys.argv[1:]
text = pathlib.Path("Caddyfile").read_text()
text = text.replace("https://127.0.0.1:443", f"https://127.0.0.1:{pihole}")
text = text.replace("127.0.0.1:19999", f"127.0.0.1:{netdata}")
text = text.replace("127.0.0.1:3001", f"127.0.0.1:{kuma}")
text = text.replace("{$HOUSE_CONTROL_HANDLER:control_closed}", "control_https")
text = text.replace("{$HOUSE_CONTROL_PORT}", control)
text = text.replace("tls_server_name {$HOUSE_CONTROL_TLS_NAME}",
                    "tls_server_name pi.hole\n\t\t\ttls_trust_pool file /etc/caddy/pihole-ca.pem")
pathlib.Path(dest).write_text(text)
PY

: >"$tmp/pihole.jsonl"
: >"$tmp/netdata.jsonl"
: >"$tmp/kuma.jsonl"
: >"$tmp/house-control.jsonl"
: >"$tmp/pids"
python3 "$root/stubs/upstream.py" --name pihole --port "$pihole_port" \
	--record "$tmp/pihole.jsonl" --cert "$tmp/pi.crt" --key "$tmp/pi.key" \
	>"$tmp/pihole.err" 2>&1 &
pihole_pid=$!
echo "$pihole_pid" >>"$tmp/pids"
python3 "$root/stubs/upstream.py" --name netdata --port "$netdata_port" \
	--record "$tmp/netdata.jsonl" >"$tmp/netdata.err" 2>&1 &
echo $! >>"$tmp/pids"
python3 "$root/stubs/upstream.py" --name kuma --port "$kuma_port" \
	--record "$tmp/kuma.jsonl" >"$tmp/kuma.err" 2>&1 &
echo $! >>"$tmp/pids"

python3 "$root/stubs/upstream.py" --name house-control --port "$control_port" \
    --record "$tmp/house-control.jsonl" --cert "$tmp/pi.crt" --key "$tmp/pi.key" \
    >"$tmp/house-control.err" 2>&1 &
echo $! >>"$tmp/pids"

wait_code() {
	local url=$1 expect=$2
	local i code
	for i in $(seq 1 50); do
		code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 1 "$url" || true)
		if [[ "$code" == "$expect" ]]; then
			return 0
		fi
		sleep 0.2
	done
	die "timed out waiting for $url (last ${code:-none}, expected $expect)"
}
wait_code "https://127.0.0.1:${pihole_port}/ready" 200
wait_code "http://127.0.0.1:${netdata_port}/ready" 200
wait_code "http://127.0.0.1:${kuma_port}/ready" 200
wait_code "https://127.0.0.1:${control_port}/ready" 200
: >"$tmp/pihole.jsonl"
: >"$tmp/netdata.jsonl"
: >"$tmp/kuma.jsonl"
: >"$tmp/house-control.jsonl"

if ! docker image inspect caddy:2 >/dev/null 2>&1; then
	docker pull caddy:2 >/dev/null
fi
docker run --rm \
	-v "$root/Caddyfile:/etc/caddy/Caddyfile:ro" \
	-v "$tmp/ca.pem:/etc/caddy/pihole-ca.pem:ro" \
	caddy:2 caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null 2>&1

docker rm -f "$container" >/dev/null 2>&1 || true
docker run -d --name "$container" \
	--network host \
	--read-only \
	--tmpfs /data \
	--tmpfs /config \
	--tmpfs /tmp \
	--cap-drop ALL \
	--cap-add NET_BIND_SERVICE \
	--security-opt no-new-privileges \
	--memory 64m \
	--cpus 0.25 \
	--pids-limit 64 \
	-v "$tmp/Caddyfile:/etc/caddy/Caddyfile:ro" \
	-v "$tmp/ca.pem:/etc/caddy/pihole-ca.pem:ro" \
	caddy:2 caddy run --config /etc/caddy/Caddyfile --adapter caddyfile >/dev/null
started=1
jwt='fake-jwt-not-a-secret'
base='http://127.0.0.1:8447'
public_host=(-H 'Host: pistats.thestreetfam.com')
for i in $(seq 1 50); do
	code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 1 \
		"${public_host[@]}" "$base/healthz" || true)
	if [[ "$code" == "403" ]]; then
		break
	fi
	sleep 0.2
done
[[ "$code" == "403" ]] || die "public Host /healthz was ${code:-none}, expected 403"

common=(
	-H "Authorization: Bearer fixture-control-only"
	-H 'Host: pistats.thestreetfam.com'
	-H "Cf-Access-Jwt-Assertion: ${jwt}"
	-H "CF-Access-Client-Id: fake-access-client-id"
	-H "CF-Access-Client-Secret: fake-access-client-secret"
	-H "Cookie: sid=fake-cookie-not-a-secret"
	-H "X-FTL-SID: fake-sid-not-a-secret"
)

# Keep the exact requests for comparison with what the stubs receive.
python3 - >"$tmp/requests.tsv" <<'PY'
import json
samples = {
    "/api/lists/": "https%3A%2F%2Ffixture.test%2Fcanary-not-a-secret.txt",
    "/api/groups/": "Guest%20devices",
    "/api/clients/": "192.0.2.20",
    "/api/config/dns/hosts/": "192.0.2.10%20printer.test",
    "/api/config/dns/cnameRecords/": "alias.test%2Cprinter.test",
}
for row in json.load(open("allowlist.json")):
    if "prefix" in row:
        prefix = row["prefix"]
        path = prefix + samples.get(prefix, "ads.example.test")
    else:
        path = row["path"]
    queries = [""]
    if row["method"] != "GET":
        if path.startswith("/api/lists"):
            queries = ["?type=block", "?type=allow"]
        elif path.startswith("/api/config/dns/"):
            queries = ["?restart=false"]
    for query in queries:
        print(row["upstream"], row["method"], path + query, sep="\t")
PY
while IFS=$'\t' read -r _ method path; do
	if [[ "$method" == "POST" || "$method" == "PUT" ]]; then
		code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
			-X "$method" -H 'Content-Type: application/json' --data-binary '{}' \
			"${common[@]}" "$base$path" || true)
	else
		code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
			-X "$method" "${common[@]}" "$base$path" || true)
	fi
	case "$code" in
		2*) ;;
		*) die "$method $path returned $code, expected 2xx" ;;
	esac
done <"$tmp/requests.tsv"
say "allow: every allowlist row returned 2xx"

# Query strings are forwarded upstream and must not appear in the access log.
curl -sS -o /dev/null --max-time 5 "${common[@]}" \
	"$base/api/queries?n=canary-not-a-secret" || die "pihole query forward failed"
curl -sS -o /dev/null --max-time 5 "${common[@]}" \
	"$base/netdata/api/v1/data?chart=canary-not-a-secret" || die "netdata query forward failed"

denied=(
	"GET /house-control/services/unknown"
	"POST /house-control/services/letters/restart"
	"POST /house-control/services/site/restart"
	"GET /house-control/containers/unlisted"
	"POST /house-control/containers/unlisted/restart"
	"POST /house-control/containers/mediaflow/delete"
	"POST /house-control/services/pihole/restart?other=1"
	"POST /house-control/services/pihole/restart/extra"
	"GET /house-control/services/PIHOLE"
	"GET /house-control/monitors/unknown"
	"POST /house-control/monitors/unknown/pause"
	"POST /house-control/monitors/internet-unbound/edit"
	"POST /house-control/backup/restore"
	"GET /house-control/backup/start"
	"GET /homeassistant/api/states"
	"PUT /api/config/dns"
	"GET /admin/"
	"PUT /api/config"
	"POST /api/action/restartdns"
	"POST /api/action/flush"
	"POST /api/teleporter"
	"PUT /api/config/dns/queryLogging/true"
	"PUT /api/config/dns/extra/value"
	"PUT /api/config/dns/hosts/192.0.2.10%20printer.test"
	"DELETE /api/config/dns/hosts/192.0.2.10%20printer.test?restart=true"
	"PUT /api/config/dns/hosts/192.0.2.10%20printer.test?restart=false&extra=1"
	"DELETE /api/config/dns/cnameRecords/alias.test%2Cprinter.test"
	"PUT /api/config/dns/cnameRecords/alias.test%2Cprinter.test?restart=true"
	"DELETE /api/config/dns/cnameRecords/alias.test%2Cprinter.test?restart=false&restart=true"
	"PUT /api/extra/value"
	"PUT /api/domains/other/exact/x"
	"DELETE /api/domains/deny/other/x"
	"POST /api/domains/deny/exact/x"
	"PUT /api/groups/"
	"GET /api/clients/x"
	"DELETE /api/lists/https://fixture.test/file?type=block"
	"PUT /api/lists/a/b?type=allow"
	"GET /api/teleporter"
	"GET /kuma/dashboard"
	"GET /netdata/"
	"POST /api/queries"
	"GET /api/auth"
	"PUT /api/auth"
	"PATCH /api/dns/blocking"
	"POST /api/stats/summary"
	"DELETE /api/stats/summary"
	"GET /api/action/gravity"
	"DELETE /api/action/gravity"
	"POST /healthz"
	"PUT /healthz"
	"GET /api/config"
	"GET /api/config/dns"
	"POST /api/config/dns/hosts"
	"DELETE /api/domains/deny/exact"
	"GET /api/domains/deny/exact/x/extra"
	"POST /api/info/login"
	"GET /netdata/api/v1/info/extra"
	"POST /netdata/api/v1/data"
	"GET /kuma/api/status-page/house/extra"
	"POST /kuma/api/status-page/house"
	"GET /api/padd"
	"GET /metrics"
	"GET /api/v1/info"
	"POST /api/clients/x"
	"DELETE /api/queries"
	"GET /kuma/"
	"GET /netdata/api/"
	"OPTIONS /api/stats/summary"
	"GET /api/search"
	"POST /api/lists/x"
	"GET /admin"
	"GET /api/action/flush"
	"GET /api/queries/"
	"DELETE /api/domains/allow/exact"
	"GET /kuma/api/status-page/other"
	"GET /kuma/api/status-page/heartbeat/other"
)
if [[ "${#denied[@]}" -lt 30 ]]; then
	die "need at least 30 disallowed pairs"
fi
denied_ok=0
for pair in "${denied[@]}"; do
	method=${pair%% *}
	path=${pair#* }
	code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
		-X "$method" "${common[@]}" "$base$path" || true)
	if [[ "$code" != "404" ]]; then
		die "$method $path returned $code, expected 404"
	fi
	denied_ok=$((denied_ok + 1))
done
say "deny: $denied_ok disallowed pairs returned 404"

code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
	-H 'Host: pistats.thestreetfam.com' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" \
	"$base/admin/" || true)
[[ "$code" == "404" ]] || die "/admin/ with public Host returned $code, expected 404"
say "public host: /admin/ 404"

code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
	-H 'Host: pistats.thestreetfam.com' "$base/healthz" || true)
[[ "$code" == "403" ]] || die "GET /healthz without JWT returned $code"
code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
	-H 'Host: pistats.thestreetfam.com' "$base/api/stats/summary" || true)
[[ "$code" == "403" ]] || die "GET /api/stats/summary without JWT returned $code"
code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
	-X POST -H 'Host: pistats.thestreetfam.com' \
	-H 'Content-Type: application/json' --data-binary '{}' \
	-H 'X-No-Jwt-Probe: no-jwt-probe' "$base/api/auth" || true)
[[ "$code" == "403" ]] || die "POST /api/auth without JWT returned $code"
say "no jwt: 403"

python3 -c 'import os,sys; os.write(sys.stdout.fileno(), b"a"*5120)' >"$tmp/big.bin"
code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 5 \
	-X POST -H 'Host: pistats.thestreetfam.com' \
	-H 'Content-Type: application/octet-stream' \
	-H 'X-Body-Probe: big-body-probe' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" \
	--data-binary @"$tmp/big.bin" "$base/api/auth" || true)
[[ "$code" == "413" ]] || die "5120-byte body returned $code, expected 413"
say "body 5120: 413"

hdr=$(curl -sS -D - -o /dev/null --max-time 5 \
	-H 'Host: pistats.thestreetfam.com' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" "$base/healthz")
printf '%s' "$hdr" | grep -qi '^x-content-type-options: nosniff' || die "missing nosniff on /healthz"
printf '%s' "$hdr" | grep -qi '^cache-control: no-store' || die "missing no-store on /healthz"
printf '%s' "$hdr" | grep -q '^HTTP/.* 200' || die "/healthz with JWT was not 200"
body=$(curl -sS --max-time 5 \
	-H 'Host: pistats.thestreetfam.com' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" "$base/healthz")
[[ "$body" == "ok" ]] || die "/healthz body was not ok"
say "healthz: 200 ok, nosniff, no-store"

python3 - "$tmp" <<'PY'
import json, sys
from pathlib import Path
tmp = Path(sys.argv[1])
by_up = {}
for line in (tmp / "requests.tsv").read_text().splitlines():
    upstream, method, path = line.split("\t")
    by_up.setdefault(upstream, set()).add((method, path))
by_up["pihole"].add(("GET", "/api/queries?n=canary-not-a-secret"))
by_up["netdata"].add(("GET", "/netdata/api/v1/data?chart=canary-not-a-secret"))

def load(name):
    path = tmp / f"{name}.jsonl"
    rows = []
    for line in path.read_text().splitlines():
        if line.strip():
            rows.append(json.loads(line))
    return rows

banned = {
    "cf-access-client-id",
    "cf-access-client-secret",
    "cf-access-jwt-assertion",
    "cookie",
}
banned_values = (
    "fake-jwt-not-a-secret",
    "fake-access-client-id",
    "fake-access-client-secret",
    "fake-cookie-not-a-secret",
)
pihole = load("pihole")
netdata = load("netdata")
kuma = load("kuma")
if not pihole or not netdata or not kuma:
    sys.exit("a stub recorded no requests")

def check(rows, upstream):
    received = set()
    saw_sid = False
    for row in rows:
        keys = {key.lower() for key in row["headers"]}
        if upstream == "house-control":
            if "x-ftl-sid" in keys or row["headers"].get("authorization") != "Bearer fixture-control-only":
                sys.exit("wrong house control headers")
        elif "authorization" in keys:
            sys.exit("control credential escaped to another upstream")
        if keys & banned:
            sys.exit(f"{upstream} saw a stripped header: {sorted(keys & banned)}")
        blob = json.dumps(row["headers"])
        for value in banned_values:
            if value in blob:
                sys.exit(f"{upstream} saw a stripped header value")
        if "no-jwt-probe" in blob:
            sys.exit(f"{upstream} saw a request with no JWT")
        if row["headers"].get("x-ftl-sid") == "fake-sid-not-a-secret":
            saw_sid = True
        path = row["path"]
        if upstream == "netdata":
            if row["path"].startswith("/netdata"):
                sys.exit(f"netdata prefix was not stripped: {row['path']}")
            gateway_path = "/netdata" + path
        elif upstream == "kuma":
            if row["path"].startswith("/kuma"):
                sys.exit(f"kuma prefix was not stripped: {row['path']}")
            gateway_path = "/kuma" + path
        else:
            gateway_path = path
        received.add((row["method"], gateway_path))
        if (row["method"], gateway_path) not in by_up[upstream]:
            sys.exit(f"unexpected {upstream} request {row['method']} {row['path']}")
    if received != by_up[upstream]:
        sys.exit(f"missing {upstream} requests: {by_up[upstream] - received}")
    return saw_sid

if not check(pihole, "pihole"):
    sys.exit("pihole stub did not see X-FTL-SID")
check(netdata, "netdata")
check(kuma, "kuma")
check(load("house-control"), "house-control")
joined = "\n".join(path.read_text() for path in (tmp/"pihole.jsonl", tmp/"netdata.jsonl", tmp/"kuma.jsonl"))
if "/healthz" in joined:
    sys.exit("healthz was proxied")
if "canary-not-a-secret" not in (tmp/"pihole.jsonl").read_text():
    sys.exit("pihole stub did not receive the query string")
if "chart=canary-not-a-secret" not in (tmp/"netdata.jsonl").read_text():
    sys.exit("netdata stub did not receive the query string")
if "/api/v1/data?chart=canary-not-a-secret" not in (tmp/"netdata.jsonl").read_text():
    sys.exit("netdata path was not stripped before the query")
print("stubs: access headers stripped, prefixes stripped, query forwarded")
PY

kill "$pihole_pid" 2>/dev/null || true
wait "$pihole_pid" 2>/dev/null || true
for i in $(seq 1 50); do
	if ! curl -sk --max-time 1 -o /dev/null "https://127.0.0.1:${pihole_port}/ready"; then
		break
	fi
	sleep 0.1
done

: >"$tmp/bad.jsonl"
python3 "$root/stubs/upstream.py" --name pihole-untrusted --port "$pihole_port" \
	--record "$tmp/bad.jsonl" --cert "$tmp/bad.crt" --key "$tmp/bad.key" \
	>"$tmp/bad.err" 2>&1 &
bad_pid=$!
echo "$bad_pid" >>"$tmp/pids"
wait_code "https://127.0.0.1:${pihole_port}/ready" 200
: >"$tmp/bad.jsonl"
code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 8 \
	-H 'Host: pistats.thestreetfam.com' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" \
	-H "CF-Access-Client-Id: fake-access-client-id" \
	-H "CF-Access-Client-Secret: fake-access-client-secret" \
	-H "Cookie: sid=fake-cookie-not-a-secret" \
	-H "X-FTL-SID: fake-sid-not-a-secret" \
	"$base/api/dns/blocking" || true)
[[ "$code" == "502" ]] || die "untrusted upstream certificate returned $code, expected 502"
if [[ -s "$tmp/bad.jsonl" ]]; then
	die "untrusted upstream certificate was accepted"
fi
say "upstream tls: 502"
kill "$bad_pid" 2>/dev/null || true
wait "$bad_pid" 2>/dev/null || true
for i in $(seq 1 50); do
	if ! curl -sk --max-time 1 -o /dev/null "https://127.0.0.1:${pihole_port}/ready"; then
		break
	fi
	sleep 0.1
done

code=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 8 \
	-H 'Host: pistats.thestreetfam.com' \
	-H "Cf-Access-Jwt-Assertion: ${jwt}" \
	-H "CF-Access-Client-Id: fake-access-client-id" \
	-H "CF-Access-Client-Secret: fake-access-client-secret" \
	-H "Cookie: sid=fake-cookie-not-a-secret" \
	-H "X-FTL-SID: fake-sid-not-a-secret" \
	"$base/api/stats/summary?n=canary-not-a-secret" || true)
[[ "$code" == "502" ]] || die "upstream down returned $code, expected 502"
say "upstream down: 502"

logs=$(docker logs "$container" 2>&1 || true)
printf '%s' "$logs" | python3 -c '
import json, sys
raw = sys.stdin.read()
banned = (
    "canary-not-a-secret",
    "fake-jwt-not-a-secret",
    "fake-access-client-id",
    "fake-access-client-secret",
    "fake-cookie-not-a-secret",
    "fake-sid-not-a-secret",
    "fixture-control-only",
)
for token in banned:
    if token in raw:
        sys.exit("log leaked a filtered value")
found = False
paths = set()
error_uris = []
for line in raw.splitlines():
    line = line.strip()
    if not line.startswith("{"):
        continue
    try:
        item = json.loads(line)
    except json.JSONDecodeError:
        continue
    logger = str(item.get("logger") or "")
    request = item.get("request") or {}
    if not isinstance(request, dict):
        request = {}
    uri = request.get("uri", "")
    if isinstance(uri, str) and ("?" in uri or "headers" in request or "resp_headers" in item):
        sys.exit(f"{logger or 'log'} kept a query string or headers")
    if logger.startswith("http.log.access"):
        found = True
        if not uri:
            sys.exit("access log dropped the path")
        paths.add(uri)
    if logger.startswith("http.log.error"):
        error_uris.append(uri)
if not found:
    sys.exit("no JSON access log lines")
if "/healthz" not in paths:
    sys.exit("access log did not keep the /healthz path")
if "/api/stats/summary" not in error_uris:
    sys.exit("http.log.error did not keep the failing path")
print("logs: query string and headers dropped, error path kept")
'

image=$(docker image inspect caddy:2 --format '{{index .RepoDigests 0}} {{.Id}}')
version=$(docker run --rm caddy:2 caddy version)
say "image: $version"
say "digest: $image"
say "PASS"
