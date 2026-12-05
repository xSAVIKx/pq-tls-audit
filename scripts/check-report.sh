#!/bin/sh
# Validates a pq-tls-audit report against the format rules of references/report.md.
# Usage: check-report.sh [--skill-dir DIR] [--no-version-match] [--list-rules] REPORT...
#   --skill-dir DIR      the skill directory (default: skills/pq-tls-audit of this repository)
#   --no-version-match   do not compare the version line with the version in SKILL.md
#   --list-rules         print the rules that are checked and the rules that are not checked
# Output: one line for each violation, in the form FILE:LINE: RULE: text.
# Exit code: 0 when no violation is found, 1 when a violation is found, 2 for a usage error.
# The checks are in check-report.py (python3, standard library only).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
if ! command -v python3 >/dev/null 2>&1; then
  echo "check-report: python3 is missing." >&2
  exit 2
fi
exec python3 -I "$here/check-report.py" "$@"
