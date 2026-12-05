#!/usr/bin/env bash
# Checks that each reference file that SKILL.md names exists, that each reference file is named in
# SKILL.md, that each evidence ID has a line in evidence.md, that SKILL.md has fewer than 200 lines,
# and that the version is the same in SKILL.md, plugin.json and CHANGELOG.md.
# It also checks the syntax of the scripts in scripts/ with sh -n, and runs shellcheck when it is installed.
set -euo pipefail
cd "$(dirname "$0")/.."
skill=skills/pq-tls-audit
fail=0

for f in $(grep -o 'references/[a-z0-9-]*\.md' "$skill/SKILL.md" | sort -u); do
  if [ ! -f "$skill/$f" ]; then echo "MISSING: $skill/$f (named in SKILL.md)"; fail=1; fi
done
for f in "$skill"/references/*.md; do
  name="references/$(basename "$f")"
  if ! grep -q "$name" "$skill/SKILL.md"; then echo "NOT NAMED in SKILL.md: $name"; fail=1; fi
done
for id in $(grep -oh '\bD[0-9]\+\b' "$skill"/references/*.md "$skill/SKILL.md" | sort -u); do
  if ! grep -q "^| $id |" "$skill/references/evidence.md"; then echo "NO EVIDENCE LINE: $id"; fail=1; fi
done

lines=$(wc -l < "$skill/SKILL.md")
if [ "$lines" -ge 200 ]; then echo "TOO LONG: SKILL.md has $lines lines, the limit is 199"; fail=1; fi

v_skill=$(sed -n 's/^  version: "\(.*\)"$/\1/p' "$skill/SKILL.md")
v_plugin=$(sed -n 's/^  "version": "\(.*\)",$/\1/p' .claude-plugin/plugin.json)
if [ "$v_skill" != "$v_plugin" ]; then echo "VERSION: SKILL.md $v_skill, plugin.json $v_plugin"; fail=1; fi
for f in "$skill/SKILL.md" "$skill/references/report.md" CHANGELOG.md; do
  if ! grep -q "$v_skill" "$f"; then echo "VERSION $v_skill not in $f"; fail=1; fi
done

for f in scripts/*.sh scripts/setup/*.sh; do
  if ! sh -n "$f"; then echo "SYNTAX: $f"; fail=1; fi
done
if command -v shellcheck >/dev/null 2>&1; then
  if ! shellcheck -S warning -x -P SCRIPTDIR scripts/*.sh scripts/setup/*.sh; then echo "SHELLCHECK: findings"; fail=1; fi
else
  echo "note: shellcheck is not installed, so it did not run"
fi

if [ "$fail" -eq 0 ]; then echo "ok: version $v_skill, all reference files and evidence IDs found"; fi
exit "$fail"
