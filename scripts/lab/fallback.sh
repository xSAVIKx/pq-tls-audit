#!/usr/bin/env bash
# Rebuilds the fallback lab of the part "When the origin has no ML-KEM" in skills/pq-tls-audit/references/proxies.md.
# Question: what does the TLS client of a proxy do when the origin does not support X25519MLKEM768?
# For each client variant, the script starts one origin and one proxy in containers. The proxy is the TLS
# client. The origin is "openssl s_server -www -trace" (image ORIGIN_IMAGE, OpenSSL 3.5) on the same docker
# network, under the alias "origin". A curl request from the host to the published port of the proxy starts
# the upstream call. The trace of the origin gives the ClientHellos, the Hello Retry Request (HRR), the
# negotiated group, and the alert. The log and the response of the proxy give the error.
# Origins:
#   O1  TLS 1.2 and 1.3, -groups X25519                  (classical, no ML-KEM)
#   O2  TLS 1.2 and 1.3, -groups P-256                   (classical, no x25519, no ML-KEM)
#   O3  TLS 1.2 only (-tls1_2), -groups X25519:P-256     (no TLS 1.3), ECDSA P-256 certificate
#   O3R as O3, with an RSA 2048 certificate
# Client variants (a name is "proxy-variant"):
#   nginx-default nginx-pq nginx-pqonly haproxy-default haproxy-pqonly caddy-default traefik-default
#   envoy-default envoy-tls13
#   pq      = proxy_ssl_conf_command Groups X25519MLKEM768:X25519
#   pqonly  = Groups X25519MLKEM768 (nginx) or curves X25519MLKEM768 (HAProxy)
#   envoy-tls13 = tls_maximum_protocol_version TLSv1_3
# Usage: fallback.sh [--keep] [--rmi] [--out DIR] [--origins "O1 O2 O3 O3R"] [VARIANT ...]
#   With no VARIANT, all variants run. With no --origins, all origins run.
#   --out   result directory (default: ./fallback-out). It must be a path that the docker daemon can see.
#   --keep  do not remove the lab network at the end
#   --rmi   also remove the images that this run pulled (proxies and ORIGIN_IMAGE). An image that was on the host before stays.
# Output: OUT/summary.txt (one RESULT line for each case), OUT/results.tsv, and OUT/CASE/ with the trace,
#   the proxy log and the response body of each case.
# Needs: docker, curl, awk, and OpenSSL 3.5 or later on the host (set PQ_OPENSSL to its path).
# The containers run with --user 0. With a rootless daemon that is your own user.
# The script starts containers. On a shared host, run it through the job limiter of that host, if it has one.
# Exit code: 0 when each case ran, 1 when a setup step failed, 2 for a wrong argument.
# The script uses the GNU program timeout. On macOS, install coreutils and put gtimeout on the PATH as timeout.
# Images are pulled with docker pull when they are missing.
set -uo pipefail

SSL=${PQ_OPENSSL:-openssl}
NET=pqfb
OUT=./fallback-out
KEEP=0
RMI=0
ORIGINS="O1 O2 O3 O3R"
ORIGIN_IMAGE=haproxy:lts
ORIGIN_PORT=4433
declare -A IMAGES=(
  [nginx]=nginx:stable
  [haproxy]=haproxy:lts
  [caddy]=caddy:2
  [traefik]=traefik:v3
  [envoy]=envoyproxy/envoy:v1.40-latest
)
ALL="nginx-default nginx-pq nginx-pqonly haproxy-default haproxy-pqonly caddy-default traefik-default envoy-default envoy-tls13"
VARIANTS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP=1 ;;
    --rmi) RMI=1 ;;
    --out) [ $# -ge 2 ] || { echo "--out needs a directory" >&2; exit 2; }; shift; OUT=$1 ;;
    --origins) [ $# -ge 2 ] || { echo "--origins needs a list" >&2; exit 2; }; shift; ORIGINS=$1 ;;
    -h | --help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *) VARIANTS="$VARIANTS $1" ;;
  esac
  shift
done
[ -n "$VARIANTS" ] || VARIANTS=$ALL
for v in $VARIANTS; do
  case " $ALL " in *" $v "*) ;; *) echo "unknown variant: $v (one of: $ALL)" >&2; exit 2 ;; esac
done
for o in $ORIGINS; do
  case "$o" in O1 | O2 | O3 | O3R) ;; *) echo "unknown origin: $o (one of: O1 O2 O3 O3R)" >&2; exit 2 ;; esac
done

FAILED=0
mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
W=$OUT/work
mkdir -p "$W"
chmod 755 "$W" 2>/dev/null || true
: > "$OUT/summary.txt"
# The column order is the order of the words in trace_facts and lab_case.
printf 'variant\torigin\thttp\tclienthellos\thrr\ttls\tgroup\tfirst_key_shares\talert\tcipher\torigin_error\terror\n' > "$OUT/results.tsv"
HOSTPORT=18500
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
"$SSL" req -x509 -newkey rsa:2048 -nodes -keyout "$W/rsa-key.pem" -out "$W/rsa-cert.pem" \
  -days 2 -subj /CN=pqlab -addext subjectAltName=DNS:pqlab >/dev/null 2>&1 || { echo "could not create the RSA certificate" >&2; exit 1; }
cat "$W/cert.pem" "$W/key.pem" > "$W/both.pem"
chmod 644 "$W"/*.pem 2>/dev/null || true
"$SSL" version | tee "$OUT/host-openssl.txt"

# origin_args ORIGIN: the s_server options of an origin.
origin_args() {
  case "$1" in
    O1) echo "-groups X25519" ;;
    O2) echo "-groups P-256" ;;
    O3) echo "-tls1_2 -groups X25519:P-256" ;;
    O3R) echo "-tls1_2 -groups X25519:P-256 -cert /c/rsa-cert.pem -key /c/rsa-key.pem" ;;
  esac
}

# start_origin NAME ORIGIN. stdbuf makes the trace reach "docker logs" at once, also when the handshake fails.
start_origin() {
  local name=$1 args
  args=$(origin_args "$2")
  docker rm -f "$name" >/dev/null 2>&1
  CTRS="$CTRS $name"
  # shellcheck disable=SC2086  # args is a list of words on purpose
  docker run -d --name "$name" --network "$NET" --network-alias origin --user 0 -v "$W:/c:ro" --entrypoint stdbuf "$ORIGIN_IMAGE" \
    -oL -eL openssl s_server -accept "$ORIGIN_PORT" -cert /c/cert.pem -key /c/key.pem -www -trace $args \
    >/dev/null 2>"$OUT/$name.run-err.txt" || { log "$name: origin failed to start"; FAILED=1; }
  sleep 2
}

# trace_detail LOG: one line for each hello message and for the ServerKeyExchange. An HRR has the fixed random value
# 0xCF21AD74 (RFC 8446, section 4.1.3). Hex lines are dropped.
trace_detail() {
  awk '
    function nm(x) { sub(/^ecdh_/, "", x); return x }
    /^    [A-Za-z]+, Length=/ { sec = "" }
    /ClientHello, Length/ { n++; t[n] = "CH"; next }
    /ServerHello, Length/ { n++; t[n] = "SH"; next }
    /ServerKeyExchange, Length/ { n++; t[n] = "SKE"; next }
    /gmt_unix_time=0xCF21AD74/ { if (t[n] == "SH") hrr[n] = 1; next }
    /extension_type=supported_versions/ { sec = "sv"; next }
    /extension_type=supported_groups/ { sec = "sg"; next }
    /extension_type=key_share/ { sec = "ks"; next }
    /extension_type=/ { sec = ""; next }
    sec == "sv" && /\([0-9]+\)$/ { sv[n] = sv[n] (sv[n] ? "," : "") $1 " " $2; next }
    sec == "sg" && /\([0-9]+\)$/ { sg[n] = sg[n] (sg[n] ? "," : "") nm($1); next }
    sec == "ks" && /NamedGroup:/ { ks[n] = ks[n] (ks[n] ? "," : "") nm($2); next }
    /named_curve:/ { if (t[n] == "SKE") nc[n] = nm($2); next }
    END {
      for (i = 1; i <= n; i++) {
        if (t[i] == "CH") printf "ClientHello %d: versions=[%s] supported_groups=[%s] key_share=[%s]\n", i, sv[i], sg[i], ks[i]
        else if (t[i] == "SH" && hrr[i]) printf "ServerHello %d: HelloRetryRequest, selected_group=[%s]\n", i, ks[i]
        else if (t[i] == "SH") printf "ServerHello %d: versions=[%s] key_share=[%s]\n", i, sv[i], ks[i]
        else printf "ServerKeyExchange %d: named_curve=%s\n", i, nc[i]
      }
    }
  ' "$1"
}

# trace_facts LOG: key=value words: clienthellos, hrr, tls, group, first_key_shares.
trace_facts() {
  trace_detail "$1" | awk '
    /^ClientHello/ { ch++; if (ch == 1) { s = $0; sub(/.*key_share=\[/, "", s); sub(/\].*/, "", s); first = s } }
    /HelloRetryRequest/ { hrr = 1; lasthrr = NR }
    /^ServerHello/ && !/HelloRetryRequest/ {
      lastsh = NR
      tls = (index($0, "TLS 1.3") ? "1.3" : "1.2")
      s = $0; sub(/.*key_share=\[/, "", s); sub(/\].*/, "", s); g = s
    }
    /^ServerKeyExchange/ { s = $0; sub(/.*named_curve=/, "", s); g = s; tls = "1.2" }
    END {
      if (!lastsh) { tls = "none"; g = "none" }
      if (g == "") g = "none"
      printf "clienthellos=%d hrr=%s tls=%s group=%s first_key_shares=%s\n", ch, (hrr ? "yes" : "no"), tls, g, (first == "" ? "none" : first)
    }
  '
}

# proxy_error LOGFILE BODYFILE: the first line of the proxy log or of the response that names the failure.
proxy_error() {
  local l
  l=$(grep -i -m1 -e 'handshake' -e 'alert' -e 'tls' -e 'ssl' -e 'connection termination' -e 'remote error' -e 'EOF' -e ' SC-' "$1" 2>/dev/null | tr -d '\r' | cut -c1-260)
  if [ -z "$l" ]; then l=$(grep -i -m1 -e 'error' -e 'fail' -e 'reset' "$1" 2>/dev/null | tr -d '\r' | cut -c1-260); fi
  if [ -z "$l" ]; then l=$(head -c 160 "$2" 2>/dev/null | tr '\n\r' '  '); fi
  printf '%s' "$l"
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

# lab_case VARIANT ORIGIN docker-run-args... (image and command last)
lab_case() {
  local variant=$1 origin=$2 d code facts err oname=pqfb-origin pname=pqfb-proxy
  shift 2
  d=$OUT/$variant-$origin
  mkdir -p "$d"
  HOSTPORT=$((HOSTPORT + 1))
  start_origin "$oname" "$origin"
  if ! run_ctr "$pname" -p "127.0.0.1:$HOSTPORT:8443" "$@"; then
    FAILED=1; docker rm -f "$oname" >/dev/null 2>&1; return 1
  fi
  code=$(timeout 40 curl -sk -m 25 -o "$d/body.txt" -w '%{http_code}' "https://127.0.0.1:$HOSTPORT/" 2>"$d/curl-err.txt")
  # No status code: curl or timeout did not run. A proxy error still gives a code (502, 503 or 000).
  if [ -z "$code" ]; then log "$variant-$origin: no HTTP status code, see $d/curl-err.txt"; FAILED=1; fi
  sleep 1
  docker logs "$oname" > "$d/origin-trace.txt" 2>&1
  docker logs "$pname" > "$d/proxy.log" 2>&1
  trace_detail "$d/origin-trace.txt" > "$d/trace-summary.txt"
  facts="$(trace_facts "$d/origin-trace.txt") alert=$(sed -n 's/^.*description=//p' "$d/origin-trace.txt" | head -n 1 | tr ' ' '_' | grep . || echo none)"
  facts="$facts cipher=$(sed -n 's/^ *cipher_suite {[^}]*} //p' "$d/origin-trace.txt" | tail -n 1 | grep . || echo none)"
  facts="$facts origin_error=$(sed -n 's/^.*error:[0-9A-Fa-f]*:SSL routines:[^:]*:\([^:]*\):.*/\1/p' "$d/origin-trace.txt" | head -n 1 | tr ' ' '_' | grep . || echo none)"
  err=""
  if [ "$code" != 200 ]; then err=$(proxy_error "$d/proxy.log" "$d/body.txt"); fi
  {
    echo "== $variant against $origin ($(origin_args "$origin"))"
    sed 's/^/  /' "$d/trace-summary.txt"
  } >> "$OUT/summary.txt"
  log "RESULT variant=$variant origin=$origin http=$code $facts error=\"$err\""
  printf '%s\t%s\t%s\t%s\t%s\n' "$variant" "$origin" "$code" "$(printf '%s' "$facts" | sed 's/[a-z_]*=//g' | tr ' ' '\t')" "$err" >> "$OUT/results.tsv"
  docker rm -f "$pname" "$oname" >/dev/null 2>&1
}

# ---- configurations ----
nginx_conf() { # VARIANT
  local up=""
  case "$1" in
    pq) up="proxy_ssl_conf_command Groups X25519MLKEM768:X25519;" ;;
    pqonly) up="proxy_ssl_conf_command Groups X25519MLKEM768;" ;;
  esac
  cat <<CONF
events {}
http {
  server {
    listen 8443 ssl;
    ssl_certificate /c/cert.pem;
    ssl_certificate_key /c/key.pem;
    location / {
      proxy_pass https://origin:$ORIGIN_PORT;
      $up
    }
  }
}
CONF
}
haproxy_conf() { # VARIANT
  local srv=""
  [ "$1" = pqonly ] && srv="curves X25519MLKEM768"
  cat <<CONF
global
  log stdout format raw local0
defaults
  mode http
  log global
  option httplog
  timeout connect 5s
  timeout client 20s
  timeout server 20s
frontend fe
  bind :8443 ssl crt /c/both.pem
  default_backend be
backend be
  server origin origin:$ORIGIN_PORT ssl verify none $srv
CONF
}
caddy_conf() {
  cat <<CONF
{
  auto_https off
  admin off
}
https://:8443 {
  tls /c/cert.pem /c/key.pem
  reverse_proxy https://origin:$ORIGIN_PORT {
    transport http {
      tls_insecure_skip_verify
    }
  }
}
CONF
}
traefik_files() {
  cat > "$W/traefik-static.yml" <<CONF
entryPoints:
  websecure:
    address: ":8443"
providers:
  file:
    filename: /c/traefik-dyn.yml
log:
  level: INFO
accessLog: {}
CONF
  cat > "$W/traefik-dyn.yml" <<CONF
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
CONF
}
envoy_conf() { # VARIANT
  local up=""
  [ "$1" = tls13 ] && up="tls_maximum_protocol_version: TLSv1_3"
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
            tls_certificates:
            - certificate_chain: { filename: /c/cert.pem }
              private_key: { filename: /c/key.pem }
      filters:
      - name: envoy.filters.network.http_connection_manager
        typed_config:
          "@type": type.googleapis.com/envoy.extensions.filters.network.http_connection_manager.v3.HttpConnectionManager
          stat_prefix: ing
          access_log:
          - name: envoy.access_loggers.stdout
            typed_config:
              "@type": type.googleapis.com/envoy.extensions.access_loggers.stream.v3.StdoutAccessLog
              log_format:
                text_format_source:
                  inline_string: "ACCESS code=%RESPONSE_CODE% flags=%RESPONSE_FLAGS% details=%RESPONSE_CODE_DETAILS% transport_failure=%UPSTREAM_TRANSPORT_FAILURE_REASON%\n"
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

# ---- run ----
pulled=""
for v in $VARIANTS; do
  img=${IMAGES[${v%%-*}]}
  case " $pulled " in *" $img "*) continue ;; esac
  pulled="$pulled $img"
  if ! need_image "$img"; then
    log "FAILED: could not pull $img"; exit 1
  fi
done
need_image "$ORIGIN_IMAGE" || { log "FAILED: could not pull $ORIGIN_IMAGE"; exit 1; }
log "origin image $ORIGIN_IMAGE $(docker image inspect "$ORIGIN_IMAGE" -f '{{index .RepoDigests 0}}')"
docker run --rm --network none --entrypoint openssl "$ORIGIN_IMAGE" version 2>&1 | sed 's/^/origin /' | tee -a "$OUT/summary.txt"
for img in $pulled; do log "image $img $(docker image inspect "$img" -f '{{index .RepoDigests 0}}')"; done
# Print the version of the selected proxies only. A "docker run" of an image that is not selected would pull it.
for img in $pulled; do
  case "$img" in
    "${IMAGES[nginx]}") docker run --rm --network none --entrypoint nginx "$img" -V 2>&1 | grep -e '^nginx version' -e 'built with OpenSSL' | tee -a "$OUT/summary.txt" ;;
    "${IMAGES[haproxy]}") docker run --rm --network none "$img" haproxy -vv 2>&1 | grep -i -e '^HA-\?Proxy version' -e 'SSL library version' | tee -a "$OUT/summary.txt" ;;
    "${IMAGES[caddy]}") docker run --rm --network none "$img" caddy version 2>&1 | tee -a "$OUT/summary.txt" ;;
    "${IMAGES[traefik]}") docker run --rm --network none "$img" version 2>&1 | grep -e '^Version' -e '^Go version' | tee -a "$OUT/summary.txt" ;;
    "${IMAGES[envoy]}") docker run --rm --network none "$img" --version 2>&1 | grep version | tee -a "$OUT/summary.txt" ;;
  esac
done

for v in $VARIANTS; do
  proxy=${v%%-*}
  var=${v#*-}
  img=${IMAGES[$proxy]}
  case "$proxy" in
    nginx) nginx_conf "$var" > "$W/nginx-$var.conf" ;;
    haproxy) haproxy_conf "$var" > "$W/haproxy-$var.cfg" ;;
    caddy) caddy_conf > "$W/Caddyfile" ;;
    traefik) traefik_files ;;
    envoy) envoy_conf "$var" > "$W/envoy-$var.yaml" ;;
  esac
  for o in $ORIGINS; do
    case "$proxy" in
      nginx) lab_case "$v" "$o" -v "$W/nginx-$var.conf:/etc/nginx/nginx.conf:ro" -v "$W:/c:ro" "$img" ;;
      haproxy) lab_case "$v" "$o" -v "$W:/c:ro" "$img" haproxy -f "/c/haproxy-$var.cfg" ;;
      caddy) lab_case "$v" "$o" -v "$W:/c:ro" "$img" caddy run --config /c/Caddyfile --adapter caddyfile ;;
      traefik) lab_case "$v" "$o" -v "$W:/c:ro" "$img" --configFile=/c/traefik-static.yml ;;
      envoy) lab_case "$v" "$o" --entrypoint envoy -v "$W:/c:ro" "$img" -c "/c/envoy-$var.yaml" --log-level warn ;;
    esac
  done
done
exit "$FAILED"
