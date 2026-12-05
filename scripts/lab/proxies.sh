#!/usr/bin/env bash
# Rebuilds the proxy lab of skills/pq-tls-audit/references/proxies.md.
# It starts one proxy at a time in a container, with a self-signed certificate, and measures two roles:
#   server    : the proxy is the TLS server. The host probes it with openssl s_client (tests A, B, C)
#               through a published port on 127.0.0.1.
#   upstream  : the proxy is a TLS client. The origin is an openssl s_server with -trace, in a container
#               (image ORIGIN_IMAGE, OpenSSL 3.5) on the same docker network, named "origin".
# Each proxy runs in these variants: "default" (no group setting), "pq" (X25519MLKEM768:X25519 set explicitly),
# "classical" (X25519 only, to show that the setting works), and for the Go proxies "godebug" (default
# configuration with GODEBUG=tlsmlkem=0).
# Usage: proxies.sh [--keep] [--out DIR] [--rmi] [PROXY ...]
#   PROXY   one of: nginx-stable nginx-alpine haproxy-lts haproxy-lts-alpine caddy traefik envoy
#           With no PROXY, all proxies run.
#   --out   result directory (default: ./proxies-out)
#   --keep  do not remove the lab network at the end
#   --rmi   also remove the images that this run pulled (proxies and ORIGIN_IMAGE). An image that was on the host before stays.
# The containers run with --user 0. With a rootless daemon that is your own user, so a private work directory is readable.
# Needs: docker, curl, and an OpenSSL 3.5 or later on the host (set PQ_OPENSSL to its path).
# The work directory must be a path that the docker daemon can see. A rootless daemon can not see /tmp of
# another mount namespace, so use a directory under your project, for example --out ./lab-out.
# The script starts containers. On a shared host, run it through the job limiter of that host, if it has one.
# Exit code: 0 when each lab step ran, 1 when a setup step failed, 2 for a wrong argument.
# The script uses the GNU program timeout. On macOS, install coreutils and put gtimeout on the PATH as timeout.
# Images are pulled with docker pull when they are missing. The script uses no other network.
set -uo pipefail

SSL=${PQ_OPENSSL:-openssl}
NET=pqlab
OUT=./proxies-out
KEEP=0
RMI=0
declare -A IMAGES=(
  [nginx-stable]=nginx:stable
  [nginx-alpine]=nginx:alpine
  [haproxy-lts]=haproxy:lts
  [haproxy-lts-alpine]=haproxy:lts-alpine
  [caddy]=caddy:2
  [traefik]=traefik:v3
  [envoy]=envoyproxy/envoy:v1.40-latest
)
ALL="nginx-stable nginx-alpine haproxy-lts haproxy-lts-alpine caddy traefik envoy"
PROXIES=""
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP=1 ;;
    --rmi) RMI=1 ;;
    --out) [ $# -ge 2 ] || { echo "--out needs a directory" >&2; exit 2; }; shift; OUT=$1 ;;
    -h | --help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) PROXIES="$PROXIES $1" ;;
  esac
  shift
done
[ -n "$PROXIES" ] || PROXIES=$ALL
# Check the names before the script changes anything.
for p in $PROXIES; do
  [ -n "${IMAGES[$p]:-}" ] || { echo "unknown proxy: $p (one of: $ALL)" >&2; exit 2; }
done
FAILED=0
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
W=$OUT/work
mkdir -p "$W"
chmod 755 "$W" 2>/dev/null || true
ORIGIN_PORT=4433
ORIGIN_IMAGE=haproxy:lts
HOSTPORT=18443
CTRS=""
RMI_IMAGES=""

log() { printf '%s\n' "$*" | tee -a "$OUT/summary.txt"; }

cleanup() {
  for c in $CTRS; do docker rm -f "$c" >/dev/null 2>&1; done
  if [ "$KEEP" -eq 0 ]; then docker network rm "$NET" >/dev/null 2>&1; fi
  if [ "$RMI" -eq 1 ]; then
    for i in $RMI_IMAGES; do docker rmi "$i" >/dev/null 2>&1; done
  fi
  return 0
}
trap cleanup EXIT

# need_image IMAGE: pull IMAGE when the host does not have it. RMI_IMAGES lists the images that
# this run pulled, so that --rmi does not remove an image that was on the host before.
need_image() {
  docker image inspect "$1" >/dev/null 2>&1 && return 0
  docker pull -q "$1" >/dev/null || return 1
  case " $RMI_IMAGES " in *" $1 "*) ;; *) RMI_IMAGES="$RMI_IMAGES $1" ;; esac
}

# ---- lab setup ----
docker network inspect "$NET" >/dev/null 2>&1 || docker network create "$NET" >/dev/null || exit 1
"$SSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$W/key.pem" -out "$W/cert.pem" \
  -days 2 -subj /CN=pqlab -addext subjectAltName=DNS:pqlab >/dev/null 2>&1 \
  || { echo "could not create the certificate with $SSL (OpenSSL 3.5 or later is needed; set PQ_OPENSSL)" >&2; exit 1; }
cat "$W/cert.pem" "$W/key.pem" > "$W/both.pem"
chmod 644 "$W"/*.pem 2>/dev/null || true
"$SSL" version | tee "$OUT/host-openssl.txt"

start_origin() { # NAME
  docker rm -f "$1" >/dev/null 2>&1
  CTRS="$CTRS $1"
  docker run -d --name "$1" --network "$NET" --network-alias origin --user 0 -v "$W:/c:ro" --entrypoint openssl "$ORIGIN_IMAGE" \
    s_server -accept "$ORIGIN_PORT" -cert /c/cert.pem -key /c/key.pem -www -trace -groups X25519MLKEM768:X25519 \
    >/dev/null 2>"$OUT/$1.run-err.txt" || log "$1: origin failed to start"
  sleep 2
}

# trace_summary LOG: for each hello message, the groups. Hex lines are dropped.
trace_summary() {
  awk '
    /ClientHello, Length/ { n++; kind="CH"; sec[n]="CH"; next }
    /ServerHello, Length/ { n++; kind="SH"; sec[n]="SH"; next }
    /extension_type=supported_groups/ { sub_="sg"; next }
    /extension_type=key_share/ { sub_="ks"; next }
    /extension_type=/ { sub_=""; next }
    sub_=="sg" && /\([0-9]+\)$/ { sg[n]=sg[n] (sg[n]?",":"") $1; next }
    sub_=="ks" && /NamedGroup:/ { g=$2; ks[n]=ks[n] (ks[n]?",":"") g; next }
    END { for (i=1;i<=n;i++) { if (sec[i]=="CH") printf "ClientHello supported_groups=[%s] key_share=[%s]\n", sg[i], ks[i]; else printf "ServerHello key_share=[%s]\n", ks[i] } }
  ' "$1"
}

# ---- server probe: tests A, B, C from openssl-tests.md ----
completed() { printf '%s\n' "$1" | grep '^New,.*Cipher is ' | grep -qv 'Cipher is (NONE)'; }
result_of() { # OUT -> "group, protocol" or "not completed"
  if completed "$1"; then
    g=$(printf '%s\n' "$1" | sed -n 's/^Negotiated TLS1\.3 group: *//p' | head -n 1)
    p=$(printf '%s\n' "$1" | sed -n 's/^Protocol: *//p' | head -n 1)
    t=$(printf '%s\n' "$1" | sed -n 's/^Peer Temp Key: *//p' | head -n 1)
    echo "group=${g:-none} peer_temp_key=${t:-none} protocol=$p"
  else
    echo "not completed ($(printf '%s\n' "$1" | grep -m1 -e 'alert' -e 'error' -e 'closed' | tr -d '\r' | cut -c1-90))"
  fi
}
probe_server() { # LABEL HOSTPORT
  local d=$OUT/$1 ip=127.0.0.1 port=$2 a b a2 c
  mkdir -p "$d"
  a=$(timeout 30 "$SSL" s_client -connect "$ip:$port" -servername pqlab -tls1_3 -groups X25519MLKEM768 </dev/null 2>&1); printf '%s\n' "$a" > "$d/server-A.txt"
  a2=$(timeout 30 "$SSL" s_client -connect "$ip:$port" -servername pqlab -tls1_3 -groups SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024 </dev/null 2>&1); printf '%s\n' "$a2" > "$d/server-A2.txt"
  b=$(timeout 30 "$SSL" s_client -connect "$ip:$port" -servername pqlab -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1 </dev/null 2>&1); printf '%s\n' "$b" > "$d/server-B.txt"
  c=$(timeout 30 "$SSL" s_client -connect "$ip:$port" -servername pqlab -tls1_2 </dev/null 2>&1); printf '%s\n' "$c" > "$d/server-C.txt"
  log "$1 server test A  (X25519MLKEM768 only): $(result_of "$a")"
  log "$1 server test A2 (other ML-KEM groups): $(result_of "$a2")"
  log "$1 server test B  (ML-KEM first, then classical): $(result_of "$b")"
  log "$1 server test C  (TLS 1.2 only): $(result_of "$c")"
}

# ---- upstream probe: the proxy calls the origin on the host ----
probe_upstream() { # LABEL HOSTPORT ORIGIN-CONTAINER
  local d=$OUT/$1 code
  mkdir -p "$d"
  code=$(curl -sk -m 20 -o "$d/upstream-body.txt" -w '%{http_code}' "https://127.0.0.1:$2/" 2>&1)
  sleep 1
  docker logs "$3" > "$d/origin-trace.txt" 2>&1
  log "$1 upstream: HTTP status through the proxy: $code"
  trace_summary "$d/origin-trace.txt" | sed "s/^/$1 upstream: /" | tee -a "$OUT/summary.txt"
  # The origin status page (-www) names the shared groups, the cipher and the protocol of the connection.
  grep -e '^Shared groups' -e '^New, ' -e 'Protocol  :' "$d/upstream-body.txt" | tr -s ' ' | sed "s/^/$1 upstream (origin status page): /" | tee -a "$OUT/summary.txt"
}

# lab_case LABEL docker-run-args... (the image and the command are the last arguments): start the origin and the proxy, run both probes, clean up.
lab_case() {
  local label=$1 name=pq-$1; shift
  HOSTPORT=$((HOSTPORT + 1))
  start_origin "pq-origin-$label"
  run_ctr "$name" -p "127.0.0.1:$HOSTPORT:8443" "$@" || { docker rm -f "pq-origin-$label" >/dev/null 2>&1; return 1; }
  probe_server "$label" "$HOSTPORT"
  probe_upstream "$label" "$HOSTPORT" "pq-origin-$label"
  finish_ctr "$name"; docker rm -f "pq-origin-$label" >/dev/null 2>&1
}

run_ctr() { # NAME [docker run args, image, command]
  local name=$1; shift
  CTRS="$CTRS $name"
  docker rm -f "$name" >/dev/null 2>&1
  docker run -d --name "$name" --network "$NET" --user 0 "$@" >/dev/null 2>"$OUT/$name.run-err.txt" || { log "$name: docker run failed: $(head -c 300 "$OUT/$name.run-err.txt")"; return 1; }
  sleep 4
  if [ "$(docker inspect -f '{{.State.Running}}' "$name")" != true ]; then
    log "$name: container exited"; docker logs "$name" 2>&1 | tail -15 | tee -a "$OUT/summary.txt"; return 1
  fi
}
finish_ctr() { docker logs "$1" > "$OUT/$1.log" 2>&1; docker rm -f "$1" >/dev/null 2>&1; }

# groups_of VARIANT: the explicit group list of a variant (colon form). Empty for "default" and "godebug".
groups_of() {
  case "$1" in
    pq) echo X25519MLKEM768:X25519 ;;
    classical) echo X25519 ;;
    *) echo "" ;;
  esac
}
# extra_of VARIANT: extra docker run arguments of a variant.
extra_of() { if [ "$1" = godebug ]; then echo "-e GODEBUG=tlsmlkem=0"; fi; }

# ---- nginx ----
nginx_conf() { # VARIANT
  local ssl_extra="" up_extra="" g
  g=$(groups_of "$1")
  if [ -n "$g" ]; then
    ssl_extra="ssl_ecdh_curve $g;"
    up_extra="proxy_ssl_conf_command Groups $g;"
  fi
  cat <<CONF
events {}
http {
  server {
    listen 8443 ssl;
    ssl_certificate /c/cert.pem;
    ssl_certificate_key /c/key.pem;
    $ssl_extra
    location / {
      proxy_pass https://origin:$ORIGIN_PORT;
      $up_extra
    }
  }
}
CONF
}
do_nginx() { # KEY
  local img=${IMAGES[$1]} v VARIANTS="default pq classical"
  log "== $1 image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"
  docker run --rm --network none --entrypoint nginx "$img" -V 2>&1 | grep -e '^nginx version' -e 'built with OpenSSL' | tee -a "$OUT/summary.txt"
  for v in $VARIANTS; do
    nginx_conf $v > "$W/nginx-$1-$v.conf"
    # shellcheck disable=SC2046  # extra_of prints zero or two words on purpose
    lab_case "$1-$v" $(extra_of $v) -v "$W/nginx-$1-$v.conf:/etc/nginx/nginx.conf:ro" -v "$W:/c:ro" "$img"
  done
}

# ---- HAProxy ----
haproxy_conf() { # VARIANT
  local bind="" srv="" g
  g=$(groups_of "$1")
  if [ -n "$g" ]; then
    bind="curves $g"
    srv="curves $g"
  fi
  cat <<CONF
global
  log stdout format raw local0
defaults
  mode http
  timeout connect 5s
  timeout client 20s
  timeout server 20s
frontend fe
  bind :8443 ssl crt /c/both.pem $bind
  default_backend be
backend be
  server origin origin:$ORIGIN_PORT ssl verify none $srv
CONF
}
do_haproxy() { # KEY
  local img=${IMAGES[$1]} v VARIANTS="default pq classical"
  log "== $1 image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"
  docker run --rm --network none "$img" haproxy -vv 2>&1 | grep -i -e '^HA-\?Proxy version' -e 'SSL library version' | tee -a "$OUT/summary.txt"
  for v in $VARIANTS; do
    haproxy_conf $v > "$W/$1-$v.cfg"
    start_origin pq-origin-check
    docker run --rm --network "$NET" --user 0 -v "$W:/c:ro" "$img" haproxy -c -f /c/$1-$v.cfg > "$OUT/$1-$v.check.txt" 2>&1 || log "$1-$v: config check failed: $(tail -5 "$OUT/$1-$v.check.txt")"
    docker rm -f pq-origin-check >/dev/null 2>&1
    # shellcheck disable=SC2046  # extra_of prints zero or two words on purpose
    lab_case "$1-$v" $(extra_of $v) -v "$W:/c:ro" "$img" haproxy -f /c/$1-$v.cfg
  done
}

# ---- Caddy ----
caddy_conf() { # VARIANT
  local tlsb="" tr="" g
  g=$(groups_of "$1" | tr 'A-Z:' 'a-z ')
  if [ -n "$g" ]; then
    tlsb="curves $g"
    tr="tls_curves $g"
  fi
  cat <<CONF
{
  auto_https off
  admin off
}
https://:8443 {
  tls /c/cert.pem /c/key.pem {
    $tlsb
  }
  reverse_proxy https://origin:$ORIGIN_PORT {
    transport http {
      tls_insecure_skip_verify
      $tr
    }
  }
}
CONF
}
do_caddy() {
  local img=${IMAGES[caddy]} v VARIANTS="default pq classical godebug"
  log "== caddy image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"
  docker run --rm --network none "$img" caddy version 2>&1 | tee -a "$OUT/summary.txt"
  docker run --rm --network none "$img" caddy build-info 2>&1 | grep -e '^go' | head -2 | tee -a "$OUT/summary.txt"
  for v in $VARIANTS; do
    caddy_conf $v > "$W/Caddyfile-$v"
    # shellcheck disable=SC2046
    lab_case "caddy-$v" $(extra_of $v) -v "$W:/c:ro" "$img" caddy run --config /c/Caddyfile-$v --adapter caddyfile
  done
}

# ---- Traefik ----
traefik_files() { # VARIANT
  local opts="" g c
  g=$(groups_of "$1")
  if [ -n "$g" ]; then
    opts="  options:
    default:
      curvePreferences:"
    for c in ${g//:/ }; do opts="$opts
        - $c"; done
  fi
  cat > "$W/traefik-static-$1.yml" <<CONF
entryPoints:
  websecure:
    address: ":8443"
providers:
  file:
    filename: /c/traefik-dyn-$1.yml
log:
  level: INFO
CONF
  cat > "$W/traefik-dyn-$1.yml" <<CONF
http:
  routers:
    r:
      rule: "PathPrefix(\`/\`)"
      entryPoints: [websecure]
      service: s
      tls: {}
  services:
    s:
      loadBalancer:
        serversTransport: t
        servers:
          - url: "https://origin:$ORIGIN_PORT"
  serversTransports:
    t:
      insecureSkipVerify: true
tls:
  certificates:
    - certFile: /c/cert.pem
      keyFile: /c/key.pem
$opts
CONF
}
do_traefik() {
  local img=${IMAGES[traefik]} v VARIANTS="default pq classical godebug"
  log "== traefik image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"
  docker run --rm --network none "$img" version 2>&1 | grep -e '^Version' -e '^Go version' | tee -a "$OUT/summary.txt"
  for v in $VARIANTS; do
    traefik_files $v
    # shellcheck disable=SC2046
    lab_case "traefik-$v" $(extra_of $v) -v "$W:/c:ro" "$img" --configFile=/c/traefik-static-$v.yml
  done
}

# ---- Envoy ----
envoy_conf() { # VARIANT
  local curves="" up="" g
  g=$(groups_of "$1")
  if [ -n "$g" ]; then curves="ecdh_curves: [${g//:/, }]"; fi
  # Envoy uses TLS 1.2 as the highest version of an upstream client by default. The variants other than
  # "default" raise it to TLS 1.3, because TLS 1.2 has no ML-KEM group.
  up="$curves"
  case "$1" in default) ;; *) up="tls_maximum_protocol_version: TLSv1_3${curves:+, $curves}" ;; esac
  cat <<CONF
static_resources:
  listeners:
  - name: l
    address: { socket_address: { address: 0.0.0.0, port_value: 8443 } }
    filter_chains:
    - transport_socket:
        name: envoy.transport_sockets.tls
        typed_config:
          "@type": type.googleapis.com/envoy.extensions.transport_sockets.tls.v3.DownstreamTlsContext
          common_tls_context:
            tls_params: { $curves }
            tls_certificates:
            - certificate_chain: { filename: /c/cert.pem }
              private_key: { filename: /c/key.pem }
      filters:
      - name: envoy.filters.network.http_connection_manager
        typed_config:
          "@type": type.googleapis.com/envoy.extensions.filters.network.http_connection_manager.v3.HttpConnectionManager
          stat_prefix: ing
          http_filters:
          - name: envoy.filters.http.router
            typed_config:
              "@type": type.googleapis.com/envoy.extensions.filters.http.router.v3.Router
          route_config:
            virtual_hosts:
            - name: all
              domains: ["*"]
              routes:
              - match: { prefix: "/" }
                route: { cluster: origin }
  clusters:
  - name: origin
    type: STRICT_DNS
    connect_timeout: 5s
    load_assignment:
      cluster_name: origin
      endpoints:
      - lb_endpoints:
        - endpoint:
            address: { socket_address: { address: origin, port_value: $ORIGIN_PORT } }
    transport_socket:
      name: envoy.transport_sockets.tls
      typed_config:
        "@type": type.googleapis.com/envoy.extensions.transport_sockets.tls.v3.UpstreamTlsContext
        common_tls_context:
          tls_params: { $up }
CONF
}
do_envoy() {
  local img=${IMAGES[envoy]} v VARIANTS="default tls13 pq classical"
  log "== envoy image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"
  docker run --rm --network none "$img" --version 2>&1 | grep version | tee -a "$OUT/summary.txt"
  for v in $VARIANTS; do
    envoy_conf $v > "$W/envoy-$v.yaml"
    lab_case "envoy-$v" --entrypoint envoy -v "$W:/c:ro" "$img" -c /c/envoy-$v.yaml --log-level warn
  done
}

# Each proxy needs the origin. Pull its image here, so that --rmi knows that this run pulled it.
need_image "$ORIGIN_IMAGE" || { log "FAILED: could not pull $ORIGIN_IMAGE"; exit 1; }
for p in $PROXIES; do
  img=${IMAGES[$p]:-}
  if ! need_image "$img"; then
    log "FAILED: could not pull $img; $p did not run"
    FAILED=1
    continue
  fi
  case "$p" in
    nginx-*) do_nginx "$p" ;;
    haproxy-*) do_haproxy "$p" ;;
    caddy) do_caddy ;;
    traefik) do_traefik ;;
    envoy) do_envoy ;;
  esac
done
exit "$FAILED"
