#!/bin/sh
# Self-test for the OpenSSL tests of pq-tls-audit (skills/pq-tls-audit/references/openssl-tests.md).
# It checks the parsing rules with fixed text, with a local s_server, and with public endpoints.
# Usage: selftest.sh [--offline] [--help]
#   --offline  skip the checks that use the public network
# Environment: PQ_OPENSSL is the path of an OpenSSL 3.5 or later binary (optional).
# Exit code: 0 when all checks pass, 1 when one check fails, 2 when no usable OpenSSL is found.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=setup/lib.sh
. "$here/setup/lib.sh"
pq_enable_pipefail

offline=0
for arg in "$@"; do
  case "$arg" in
    --offline) offline=1 ;;
    -h | --help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

SSL=$(pq_find_openssl || true)
if [ -z "$SSL" ]; then
  echo "selftest: no OpenSSL 3.5 or later with X25519MLKEM768 found." >&2
  echo "Run scripts/setup/install-tools.sh --dry-run, or set PQ_OPENSSL." >&2
  exit 2
fi
TMO=$(pq_timeout_bin || true)
if [ -z "$TMO" ]; then
  echo "selftest: timeout is missing. Every network call needs it." >&2
  exit 2
fi
echo "OpenSSL: $("$SSL" version) ($SSL)"

pass=0
fail=0
skip=0
ok() { pass=$((pass + 1)); echo "PASS  $1"; }
bad() { fail=$((fail + 1)); echo "FAIL  $1"; }
note() { skip=$((skip + 1)); echo "SKIP  $1"; }
check_eq() { # name expected actual
  if [ "$2" = "$3" ]; then ok "$1 = $3"; else bad "$1: expected '$2', got '$3'"; fi
}

# ---- Parsing, as in openssl-tests.md ----
# completed OUT: print yes when the line "New, ..., Cipher is X" has a cipher name.
completed() {
  if printf '%s\n' "$1" | grep '^New,.*Cipher is ' | grep -qv 'Cipher is (NONE)'; then echo yes; else echo no; fi
}
# group OUT: the value of "Negotiated TLS1.3 group:", only for a completed handshake.
group() {
  [ "$(completed "$1")" = yes ] || return 0
  printf '%s\n' "$1" | sed -n 's/^Negotiated TLS1\.3 group: *//p' | head -n 1
}
# peer_temp OUT: the "Peer Temp Key:" value, for a classical exchange.
peer_temp() { printf '%s\n' "$1" | sed -n 's/^Peer Temp Key: *//p' | head -n 1; }
# protocol OUT: the "Protocol:" line, only for a completed handshake. Never the "New, TLSvX" line.
protocol() {
  [ "$(completed "$1")" = yes ] || return 0
  printf '%s\n' "$1" | sed -n 's/^Protocol: *//p' | head -n 1
}
# kind OUT: pq, classical or none, for one completed test.
kind() {
  [ "$(completed "$1")" = yes ] || { echo none; return 0; }
  case "$(group "$1")" in
    *MLKEM*) echo pq ;;
    *) if [ -n "$(peer_temp "$1")" ]; then echo classical; else echo none; fi ;;
  esac
}

fixture_pq='Peer signature type: ecdsa_secp256r1_sha256
Negotiated TLS1.3 group: X25519MLKEM768
New, TLSv1.3, Cipher is TLS_AES_256_GCM_SHA384
Protocol: TLSv1.3'
fixture_classical='Peer Temp Key: X25519, 253 bits
New, TLSv1.3, Cipher is TLS_AES_128_GCM_SHA256
Protocol: TLSv1.3'
fixture_fail='error:0A000410:SSL routines:ssl3_read_bytes:ssl/tls alert handshake failure
Negotiated TLS1.3 group: <NULL>
New, (NONE), Cipher is (NONE)
Protocol: TLSv1.3'
fixture_tls12='Peer Temp Key: ECDH, prime256v1, 256 bits
New, TLSv1.0, Cipher is ECDHE-RSA-AES128-SHA
Protocol: TLSv1.2'

echo "== Parsing of fixed text =="
check_eq "fixture pq: kind" pq "$(kind "$fixture_pq")"
check_eq "fixture pq: group" X25519MLKEM768 "$(group "$fixture_pq")"
check_eq "fixture classical: kind" classical "$(kind "$fixture_classical")"
check_eq "fixture failed handshake: completed" no "$(completed "$fixture_fail")"
check_eq "fixture failed handshake: kind (Protocol line ignored)" none "$(kind "$fixture_fail")"
check_eq "fixture failed handshake: protocol" "" "$(protocol "$fixture_fail")"
check_eq "fixture TLS 1.2: protocol (not the New line)" TLSv1.2 "$(protocol "$fixture_tls12")"
check_eq "fixture TLS 1.2: kind" classical "$(kind "$fixture_tls12")"

# ---- Tests A, B and C against one endpoint ----
G_B='X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1'
G_A2='SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024'
# s_test HOST PORT SNAPSHOT_VAR_PREFIX ARGS...: run s_client with a timeout, print the output.
s_test() {
  _h=$1; _p=$2; shift 2
  # An IP address gets no -servername (openssl-tests.md; RFC 6066 permits host names only).
  case "$_h" in
    *[!0-9.]*) "$TMO" 30 "$SSL" s_client -connect "$_h:$_p" -servername "$_h" "$@" </dev/null 2>&1 || true ;;
    *) "$TMO" 30 "$SSL" s_client -connect "$_h:$_p" "$@" </dev/null 2>&1 || true ;;
  esac
}
# verdict HOST PORT: apply the client-edge rules of the reference. Print PQ, CLASSICAL or UNKNOWN.
verdict() {
  _h=$1; _p=$2
  _b=$(s_test "$_h" "$_p" -tls1_3 -groups "$G_B")
  _kb=$(kind "$_b")
  if [ "$_kb" = pq ]; then echo PQ; return 0; fi
  if [ "$_kb" = classical ]; then echo CLASSICAL; return 0; fi
  _a=$(s_test "$_h" "$_p" -tls1_3 -groups X25519MLKEM768)
  _c=$(s_test "$_h" "$_p" -tls1_2)
  if [ "$(completed "$_c")" = yes ]; then echo CLASSICAL; return 0; fi
  if [ "$(kind "$_a")" = pq ]; then echo PQ; return 0; fi
  _a2=$(s_test "$_h" "$_p" -tls1_3 -groups "$G_A2")
  if [ "$(kind "$_a2")" = pq ]; then echo PQ; return 0; fi
  echo UNKNOWN
}

# ---- Local server with a self-signed certificate ----
work=$(mktemp -d)
srv_pid=""
cleanup() {
  if [ -n "$srv_pid" ]; then kill "$srv_pid" 2>/dev/null || true; wait "$srv_pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT INT TERM

# start_server GROUPS PORT: start s_server and wait until it answers.
start_server() {
  "$SSL" s_server -accept "127.0.0.1:$2" -cert "$work/cert.pem" -key "$work/key.pem" \
    -groups "$1" -www -quiet </dev/null >"$work/server.log" 2>&1 &
  srv_pid=$!
  _i=0
  while [ "$_i" -lt 20 ]; do
    # Offer the group of the server. A system configuration can remove ML-KEM from the default groups.
    if "$TMO" 5 "$SSL" s_client -connect "127.0.0.1:$2" -groups "$1" </dev/null >/dev/null 2>&1; then return 0; fi
    kill -0 "$srv_pid" 2>/dev/null || break
    sleep 0.25 2>/dev/null || sleep 1
    _i=$((_i + 1))
  done
  echo "s_server did not start; log:" >&2
  head -n 5 "$work/server.log" >&2 || true
  return 1
}
stop_server() {
  if [ -n "$srv_pid" ]; then kill "$srv_pid" 2>/dev/null || true; wait "$srv_pid" 2>/dev/null || true; srv_pid=""; fi
}

echo "== Local server on 127.0.0.1 =="
if "$SSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 1 \
  -subj /CN=localhost -keyout "$work/key.pem" -out "$work/cert.pem" >/dev/null 2>&1; then
  base=$((20000 + $$ % 20000))
  # Server groups, then the expected verdict, then the expected result of test A (only ML-KEM offered).
  for spec in "X25519MLKEM768 PQ pq" "X25519 CLASSICAL none"; do
    # shellcheck disable=SC2086
    set -- $spec
    sg=$1; want=$2; want_a=$3
    port=$base
    base=$((base + 1))
    if start_server "$sg" "$port"; then
      check_eq "local server -groups $sg: verdict" "$want" "$(verdict 127.0.0.1 "$port")"
      a=$(s_test 127.0.0.1 "$port" -tls1_3 -groups X25519MLKEM768)
      check_eq "local server -groups $sg: test A kind" "$want_a" "$(kind "$a")"
      d=$(s_test 127.0.0.1 "$port" -tls1_3 -groups X25519)
      if [ "$want" = PQ ]; then
        # The server accepts only the ML-KEM group, so an X25519-only client cannot complete.
        check_eq "local server -groups $sg: X25519-only client" none "$(kind "$d")"
      else
        check_eq "local server -groups $sg: X25519-only client" classical "$(kind "$d")"
      fi
    else
      bad "local server -groups $sg: did not start"
    fi
    stop_server
  done
else
  bad "could not create a self-signed certificate"
fi

# ---- Public endpoints ----
echo "== Public endpoints =="
if [ "$offline" -eq 1 ]; then
  note "public endpoints (--offline)"
else
  for host in www.google.com cloudflare.com; do
    v=$(verdict "$host" 443)
    if [ "$v" = UNKNOWN ]; then
      bad "$host: verdict UNKNOWN (no network, or the host refuses the test)"
    else
      check_eq "$host: verdict" PQ "$v"
    fi
  done
  # Controls: hosts that offered only classical groups when this script was written (2026-12-05).
  # A control that turns PQ is not a failure of the skill. The list needs an update.
  for host in github.com www.wikipedia.org; do
    v=$(verdict "$host" 443)
    case "$v" in
      CLASSICAL) ok "$host: control verdict = CLASSICAL" ;;
      PQ) note "$host: control now offers ML-KEM; replace this control" ;;
      *) bad "$host: control verdict $v (no network, or the host refuses the test)" ;;
    esac
  done
  # Parsing trap: the protocol comes from the Protocol line, not from the New line.
  c=$(s_test cloudflare.com 443 -tls1_2)
  check_eq "cloudflare.com test C: protocol" TLSv1.2 "$(protocol "$c")"
fi

echo
echo "Summary: $pass passed, $fail failed, $skip skipped"
[ "$fail" -eq 0 ]
