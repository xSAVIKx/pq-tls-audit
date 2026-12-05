# shellcheck shell=sh
# Shared helpers for scripts/setup/*.sh and scripts/selftest.sh.
# Source this file. It is POSIX sh. It does not run anything by itself.

# pq_ssl_version BIN: print the version number, for example 3.5.10. Print nothing for LibreSSL.
pq_ssl_version() {
  "$1" version 2>/dev/null | sed -n 's/^OpenSSL \([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -n 1
}

# pq_version_ge VERSION MAJOR MINOR: exit 0 when VERSION is at least MAJOR.MINOR.
pq_version_ge() {
  _maj=${1%%.*}
  _rest=${1#*.}
  _min=${_rest%%.*}
  case "$_maj$_min" in *[!0-9]* | '') return 1 ;; esac
  [ "$_maj" -gt "$2" ] || { [ "$_maj" -eq "$2" ] && [ "$_min" -ge "$3" ]; }
}

# pq_ssl_ok BIN: exit 0 when BIN is OpenSSL 3.5 or later and lists X25519MLKEM768.
pq_ssl_ok() {
  _v=$(pq_ssl_version "$1")
  [ -n "$_v" ] || return 1
  pq_version_ge "$_v" 3 5 || return 1
  "$1" list -tls-groups 2>/dev/null | grep -q 'X25519MLKEM768'
}

# pq_find_openssl: print the path of the first OpenSSL that qualifies.
# Order: $PQ_OPENSSL, openssl on PATH, Homebrew openssl@3 (brew --prefix, then the two fixed paths).
# Exit 1 when none qualifies.
pq_find_openssl() {
  for _c in "${PQ_OPENSSL:-}" "$(command -v openssl 2>/dev/null || true)"; do
    if [ -n "$_c" ] && pq_ssl_ok "$_c"; then printf '%s\n' "$_c"; return 0; fi
  done
  if command -v brew >/dev/null 2>&1; then
    _p=$(brew --prefix openssl@3 2>/dev/null || true)
    if [ -n "$_p" ] && [ -x "$_p/bin/openssl" ] && pq_ssl_ok "$_p/bin/openssl"; then
      printf '%s\n' "$_p/bin/openssl"
      return 0
    fi
  fi
  # A non-interactive sh can have no brew on the PATH. These are the fixed paths of openssl-tests.md.
  for _c in /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
    if [ -x "$_c" ] && pq_ssl_ok "$_c"; then printf '%s\n' "$_c"; return 0; fi
  done
  return 1
}

# pq_timeout_bin: print the name of the timeout program (timeout, or gtimeout on macOS).
pq_timeout_bin() {
  if command -v timeout >/dev/null 2>&1; then echo timeout; return 0; fi
  if command -v gtimeout >/dev/null 2>&1; then echo gtimeout; return 0; fi
  return 1
}

# pq_has CMD: exit 0 when CMD is on the PATH.
pq_has() { command -v "$1" >/dev/null 2>&1; }

# pq_enable_pipefail: turn on pipefail when the shell has it.
# shellcheck disable=SC3040
pq_enable_pipefail() { if (set -o pipefail) 2>/dev/null; then set -o pipefail; fi; }
