#!/usr/bin/env bash
# Checks that each reference file that SKILL.md names exists, that each reference file is named in
# SKILL.md, that each evidence ID has a line in evidence.md, that SKILL.md has fewer than 200 lines,
# and that the version is the same in SKILL.md (front matter and body), plugin.json, report.md and
# CHANGELOG.md.
# It also checks the syntax of the scripts in scripts/ with sh -n (bash -n for scripts/lab/), and runs shellcheck
# when it is installed. When pwsh is installed, it parses the .ps1 scripts and runs PSScriptAnalyzer if that module is there.
# It runs scripts/check-report.sh on the fixtures in evals/fixtures/: each valid-*.md must pass and each
# invalid-*.md must fail. It also checks that a changed valid fixture fails, and that the fixtures and
# evals/scenarios.md have no IP address, no account ID and no unknown evidence ID.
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
# grep -owE is POSIX. The GNU forms \b and \+ match nothing in the grep of macOS.
for id in $(grep -ohwE 'D[0-9]+' "$skill"/references/*.md "$skill/SKILL.md" | sort -u); do
  if ! grep -q "^| $id |" "$skill/references/evidence.md"; then echo "NO EVIDENCE LINE: $id"; fail=1; fi
done

lines=$(wc -l < "$skill/SKILL.md")
if [ "$lines" -ge 200 ]; then echo "TOO LONG: SKILL.md has $lines lines, the limit is 199"; fail=1; fi

v_skill=$(sed -n 's/^  version: "\(.*\)"$/\1/p' "$skill/SKILL.md")
v_plugin=$(sed -n 's/^  "version": "\(.*\)",$/\1/p' .claude-plugin/plugin.json)
if [ "$v_skill" != "$v_plugin" ]; then echo "VERSION: SKILL.md $v_skill, plugin.json $v_plugin"; fail=1; fi
if [ -z "$v_skill" ]; then echo "VERSION: no version in the front matter of SKILL.md"; fail=1; fi
if ! grep -qxF "Version: $v_skill" "$skill/SKILL.md"; then
  echo "VERSION: no line 'Version: $v_skill' in the body of SKILL.md"; fail=1
fi
if ! grep -qxF -- "- Skill version: $v_skill" "$skill/references/report.md"; then
  echo "VERSION: no line '- Skill version: $v_skill' in report.md"; fail=1
fi
if ! grep -q "^## $v_skill - " CHANGELOG.md; then
  echo "VERSION: no heading '## $v_skill - DATE' in CHANGELOG.md"; fail=1
fi

for f in scripts/*.sh scripts/setup/*.sh; do
  if ! sh -n "$f"; then echo "SYNTAX: $f"; fail=1; fi
done
for f in scripts/lab/*.sh; do
  if ! bash -n "$f"; then echo "SYNTAX: $f"; fail=1; fi
done
if command -v shellcheck >/dev/null 2>&1; then
  if ! shellcheck -S warning -x -P SCRIPTDIR scripts/*.sh scripts/setup/*.sh scripts/lab/*.sh; then echo "SHELLCHECK: findings"; fail=1; fi
else
  echo "note: shellcheck is not installed, so it did not run"
fi

# PowerShell scripts: a parse check, and PSScriptAnalyzer when the module is installed. The check installs nothing.
if command -v pwsh >/dev/null 2>&1; then
  # shellcheck disable=SC2016
  if ! pwsh -NoProfile -NonInteractive -Command '
    $fail = 0
    foreach ($f in @(Get-ChildItem -Path scripts -Recurse -Filter *.ps1)) {
      $e = $null
      [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$e)
      foreach ($x in @($e)) { "SYNTAX: $($f.FullName):$($x.Extent.StartLineNumber): $($x.Message)"; $fail = 1 }
    }
    if (Get-Module -ListAvailable PSScriptAnalyzer) {
      $r = @(Invoke-ScriptAnalyzer -Path scripts -Recurse -Severity Warning,Error -ExcludeRule PSUseShouldProcessForStateChangingFunctions)
      foreach ($x in $r) { "PSSCRIPTANALYZER: $($x.ScriptName):$($x.Line): $($x.RuleName): $($x.Message)"; $fail = 1 }
    } else {
      "note: PSScriptAnalyzer is not installed, so it did not run"
    }
    exit $fail'; then echo "POWERSHELL: findings"; fail=1; fi
else
  echo "note: pwsh is not installed, so the PowerShell scripts were not checked"
fi

if ! python3 -m py_compile scripts/check-report.py; then echo "SYNTAX: scripts/check-report.py"; fail=1; fi
rm -rf scripts/__pycache__

fixtures=evals/fixtures
n_valid=0
n_invalid=0
for f in "$fixtures"/valid-*.md; do
  n_valid=$((n_valid + 1))
  if ! out=$(sh scripts/check-report.sh "$f"); then echo "FIXTURE: $f must pass and does not:"; echo "$out"; fail=1; fi
done
for f in "$fixtures"/invalid-*.md; do
  n_invalid=$((n_invalid + 1))
  if sh scripts/check-report.sh "$f" >/dev/null; then echo "FIXTURE: $f must fail and passes"; fail=1; fi
done
if [ "$n_valid" -lt 3 ] || [ "$n_invalid" -lt 3 ]; then echo "FIXTURE: too few fixtures ($n_valid valid, $n_invalid invalid)"; fail=1; fi

# A changed copy of a valid fixture must fail. Each line is: name|sed expression.
base=$fixtures/valid-gcp-global-alb-pq-frontend-classical-backend.md
tmp=$(mktemp)
while IFS='|' read -r name expr; do
  sed "$expr" "$base" > "$tmp"
  if sh scripts/check-report.sh "$tmp" >/dev/null; then echo "MUTATION: no violation for: $name"; fail=1; fi
done <<'EOM'
status value|s/| CLASSICAL | docs/| PARTIAL | docs/
mode not in the list|s/^- Mode: gcp$/- Mode: gcp+other/
table separator|s/^| --- | --- | --- | --- | --- | --- | --- | --- |$/| a | b | c | d | e | f | g | h |/
evidence kind|s/| CLASSICAL | docs/| CLASSICAL | observed/
column name|s/| TLS policy |/| Policy |/
section order|s/^## What to change$/## Not checked X/
P1 with a P2 trap|s/^1\. \[P2\]/1. [P1]/
missing share line|/Remove them before you share it/d
missing address line|/Each test reached one address of the hostname/d
summary count|s/| client-edge | 1 | 0 |/| client-edge | 0 | 1 |/
EOM
rm -f "$tmp"

if grep -nE '(^|[^0-9.])[0-9]{1,3}(\.[0-9]{1,3}){3}([^0-9.]|$)|(^|[^0-9])[0-9]{12}([^0-9]|$)' "$fixtures"/*.md evals/scenarios.md; then
  echo "PRIVACY: an IP address or an account ID is in an eval file"; fail=1
fi
for id in $(grep -ohwE 'D[0-9]+' "$fixtures"/valid-*.md evals/scenarios.md | sort -u); do
  if ! grep -q "^| $id |" "$skill/references/evidence.md"; then echo "NO EVIDENCE LINE: $id (in evals)"; fail=1; fi
done

if [ "$fail" -eq 0 ]; then echo "ok: version $v_skill, all reference files and evidence IDs found, $n_valid valid and $n_invalid invalid fixtures"; fi
exit "$fail"
