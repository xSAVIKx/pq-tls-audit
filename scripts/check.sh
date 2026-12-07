#!/usr/bin/env bash
# Checks that each reference file that SKILL.md names exists, that each reference file is named in
# SKILL.md, that each evidence ID has a line in evidence.md, that SKILL.md has fewer than 200 lines,
# and that the version is the same in SKILL.md (front matter and body), plugin.json, report.md and
# CHANGELOG.md.
# It also checks the syntax of the scripts in scripts/ with sh -n (bash -n for scripts/lab/), and runs shellcheck
# when it is installed. When pwsh is installed, it parses the .ps1 scripts and runs PSScriptAnalyzer if that module is there.
# It runs scripts/check-report.sh on the fixtures in evals/fixtures/: each valid-*.md must pass, and each
# invalid-*.md must break the one rule that its first line names ("<!-- expect: RULE -->") and no other rule.
# It also checks changed copies of fixtures: each copy must break the rule that its line names, or must pass
# when the line says "ok". It checks that the fixtures and evals/scenarios.md have no IP address, no account ID
# and no unknown evidence ID.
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
# rule_codes prints the different rule codes of the checker output on stdin, with one space between them.
# An output line has the form FILE:LINE: RULE: text.
rule_codes() {
  sed -n 's/^[^:]*:[0-9]*: \([A-Z][A-Z0-9-]*\): .*$/\1/p' | sort -u | tr '\n' ' ' | sed 's/ $//'
}
for f in "$fixtures"/invalid-*.md; do
  n_invalid=$((n_invalid + 1))
  want=$(sed -n '1s/^<!-- expect: \([A-Z][A-Z0-9-]*\) -->$/\1/p' "$f")
  if [ -z "$want" ]; then echo "FIXTURE: $f has no first line '<!-- expect: RULE -->'"; fail=1; continue; fi
  if out=$(sh scripts/check-report.sh "$f"); then echo "FIXTURE: $f must fail and passes"; fail=1; continue; fi
  got=$(printf '%s\n' "$out" | rule_codes)
  if [ "$got" != "$want" ]; then echo "FIXTURE: $f must break only $want, and it breaks: $got"; fail=1; fi
done
if [ "$n_valid" -lt 3 ] || [ "$n_invalid" -lt 3 ]; then echo "FIXTURE: too few fixtures ($n_valid valid, $n_invalid invalid)"; fail=1; fi

# A changed copy of a fixture. Each line is: name|rule|fixture|sed expression.
# The copy must break the rule, and it can break other rules too. If the rule is "ok", the copy must pass.
# The address 192.0.2.10 is a documentation address (RFC 5737).
gcp=valid-gcp-global-alb-pq-frontend-classical-backend.md
edge=valid-edge-not-yours-pq-edge-classical-origin.md
run=invalid-cloudrun-image-two-rows.md
tmp=$(mktemp)
while IFS='|' read -r name want base expr; do
  case $base in gcp) base=$gcp ;; edge) base=$edge ;; run) base=$run ;; esac
  if [ ! -f "$fixtures/$base" ]; then echo "MUTATION: no fixture $base for: $name"; fail=1; continue; fi
  sed "$expr" "$fixtures/$base" > "$tmp"
  if cmp -s "$tmp" "$fixtures/$base"; then echo "MUTATION: the expression changes nothing for: $name"; fail=1; continue; fi
  if out=$(sh scripts/check-report.sh "$tmp"); then got=ok; else got=$(printf '%s\n' "$out" | rule_codes); fi
  case " $got " in
    *" $want "*) ;;
    *) echo "MUTATION: $name: expected $want, got: $got"; fail=1 ;;
  esac
done <<'EOM'
status value|STATUS|gcp|s/| CLASSICAL | docs/| PARTIAL | docs/
mode not in the list|HEADER|gcp|s/^- Mode: gcp$/- Mode: gcp+other/
table separator|COLUMNS|gcp|s/^| --- | --- | --- | --- | --- | --- | --- | --- |$/| a | b | c | d | e | f | g | h |/
evidence kind|EVIDENCE-TYPE|gcp|s/| CLASSICAL | docs/| CLASSICAL | observed/
column name|COLUMNS|gcp|s/| TLS policy |/| Policy |/
section order|SECTIONS|gcp|s/^## What to change$/## Not checked X/
P1 with a P2 trap|P1-TRAP|gcp|s/^1\. \[P2\]/1. [P1]/
missing share line|NOT-CHECKED-FIXED|gcp|/Remove them before you share it/d
missing address line|ADDRESS-LINE|gcp|/Each test reached one address of the hostname/d
half of the address line|ADDRESS-LINE|gcp|s/ If a hostname has more than one address, the other addresses were not tested\.//
IP address endpoint, no address line|ok|gcp|s/| app\.example\.com |/| 192.0.2.10:443 |/;/Each test reached one address of the hostname/d
summary count|SUMMARY|gcp|s/| client-edge | 1 | 0 |/| client-edge | 0 | 1 |/
row that starts with none|STATUS|gcp|s/^none$/| none | example-job | outbound HTTPS | INVALID | - | not read | - |/
row that only says none|ok|gcp|s/^none$/| none | none | none | none | none | none | none |/
table header removed|COLUMNS|gcp|/^| Provider | From | To |/,/^| --- |/d
P1 entry point is a part of a name|P1-ROW|gcp|s/^1\. \[P2\] GCP-BACKEND - example-global-lb - .*$/1. [P1] no trap - global-lb - Enable X25519MLKEM768 on the origin server./
P1 entry point is only in an Evidence cell|P1-ROW|edge|s/^2\. \[P1\] EDGE-NOT-YOURS - www\.example\.com - /2. [P1] EDGE-NOT-YOURS - origin.example.com - /;s/| example-origin-alb | origin\.example\.com |/| example-origin-alb | alb.example.com |/
EDGE-NOT-YOURS P1, the CLASSICAL rows are origin rows|ok|edge|s/^| third party | www\.example\.com | example-origin-alb | HTTPS | CLASSICAL | measured | .* | EDGE-NOT-YOURS |$/| third party | example-cdn | example-origin-alb | HTTPS | UNKNOWN | - | no test from the outside decides this hop | - |/;s/^| edge-backend | 0 | 2 | 0 | 0 | 0 |$/| edge-backend | 0 | 1 | 0 | 1 | 0 |/
EDGE-NOT-YOURS P1, no CLASSICAL row|P1-ROW|edge|s/| CLASSICAL | measured | C: Protocol: TLSv1\.2;/| UNKNOWN | - | not decided;/;s/| CLASSICAL | docs | D2, D8;/| UNKNOWN | - | not decided;/
one image, two destinations|ok|run|1d;s/service web-b | outbound HTTPS |/service web-b | api.example.org |/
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
