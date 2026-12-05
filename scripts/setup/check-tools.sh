#!/bin/sh
# Report which tools the pq-tls-audit skill can use. It changes nothing.
# Usage: check-tools.sh [--strict] [--help]
# Exit code: 0 always, unless --strict is set and a required tool is missing.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
pq_enable_pipefail

strict=0
for arg in "$@"; do
  case "$arg" in
    --strict) strict=1 ;;
    -h | --help)
      echo "Usage: check-tools.sh [--strict]"
      echo "Print one line for each tool. With --strict, exit 1 when a required tool is missing."
      exit 0
      ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

missing_required=0
cloud_found=0

line() { printf '%-9s %-8s %s\n' "$1" "$2" "$3"; }
# first_line CMD...: print the first line of the output of a command.
first_line() { "$@" 2>&1 | head -n 1 || true; }

# openssl
ssl=$(pq_find_openssl || true)
if [ -n "$ssl" ]; then
  line openssl found "$(pq_ssl_version "$ssl") at $ssl, ML-KEM groups listed; needed for the tests A, A2, B, C and D"
else
  sys=$(command -v openssl 2>/dev/null || true)
  if [ -n "$sys" ]; then
    v=$("$sys" version 2>/dev/null | head -n 1 || true)
    line openssl MISSING "found '$v' at $sys, but OpenSSL 3.5 or later with X25519MLKEM768 is needed for the tests A, A2 and B"
  else
    line openssl MISSING "needed for the tests A, A2, B, C and D (OpenSSL 3.5 or later)"
  fi
  missing_required=1
fi

# timeout
if tb=$(pq_timeout_bin); then
  line timeout found "$tb; needed to limit every network call"
else
  line timeout MISSING "needed to limit every network call"
  missing_required=1
fi

# jq
if pq_has jq; then
  line jq found "$(first_line jq --version); needed to read JSON output of gcloud and aws"
else
  line jq MISSING "needed to read JSON output of gcloud and aws"
  missing_required=1
fi

# dig or host (getent is the last resort that the skill allows)
if pq_has dig; then
  line dig found "$(first_line dig -v); needed to resolve the owner of a hostname"
elif pq_has host; then
  line host found "host; needed to resolve the owner of a hostname"
elif pq_has getent; then
  line getent found "getent hosts only; dig or host is better for the owner of a hostname"
else
  line dig/host MISSING "needed to resolve the owner of a hostname (optional: the report then says no DNS tool)"
fi

# curl
if pq_has curl; then
  line curl found "$(first_line curl --version | cut -d' ' -f1-2); needed for the Cloudflare API calls only"
else
  line curl MISSING "needed for the Cloudflare API calls only (optional)"
fi

# gcloud
if pq_has gcloud; then
  line gcloud found "$(first_line gcloud --version); needed for GCP audits"
  cloud_found=1
else
  line gcloud MISSING "needed for GCP audits only; see https://cloud.google.com/sdk/docs/install"
fi

# aws
if pq_has aws; then
  line aws found "$(first_line aws --version | cut -d' ' -f1); needed for AWS audits"
  cloud_found=1
else
  line aws MISSING "needed for AWS audits only; see https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
fi

# az, kubectl and wrangler (optional)
if pq_has az; then
  line az found "needed for Azure audits only"
else
  line az MISSING "needed for Azure audits only (optional)"
fi
if pq_has kubectl; then
  line kubectl found "optional, to read the objects of a Kubernetes cluster"
else
  line kubectl MISSING "optional, to read the objects of a Kubernetes cluster"
fi
if pq_has wrangler; then
  line wrangler found "optional, for Cloudflare Workers and tunnels without an API token"
else
  line wrangler MISSING "optional, for Cloudflare Workers and tunnels without an API token"
fi

# docker (optional)
if pq_has docker; then
  line docker found "$(first_line docker --version | cut -d, -f1); optional, for the OpenSSL container fallback and image checks"
else
  line docker MISSING "optional, for the OpenSSL container fallback and image checks"
fi

if [ "$cloud_found" -eq 0 ]; then
  echo "note: neither gcloud nor aws is installed. A hostnames-only audit needs neither."
fi

if [ "$strict" -eq 1 ] && [ "$missing_required" -eq 1 ]; then
  echo "strict: a required tool is missing" >&2
  exit 1
fi
exit 0
