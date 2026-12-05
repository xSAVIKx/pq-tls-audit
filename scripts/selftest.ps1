#Requires -Version 7
<#
.SYNOPSIS
Self-test for the OpenSSL tests of pq-tls-audit (skills/pq-tls-audit/references/openssl-tests.md).

.DESCRIPTION
PowerShell 7 version of selftest.sh. It runs on Windows, Linux and macOS.
It checks the parsing rules with fixed text, with a local s_server, and with public endpoints.
Usage: selftest.ps1 [-Offline]
Environment: PQ_OPENSSL is the path of an OpenSSL 3.5 or later binary (optional).
Exit code: 0 when all checks pass, 1 when one check fails, 2 when no usable OpenSSL is found.

.PARAMETER Offline
Skip the checks that use the public network.
#>
[CmdletBinding()]
param(
  [switch]$Offline,
  [switch]$Help
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'setup/lib.ps1')

if ($Help) {
  Get-Help -Detailed $PSCommandPath | Out-String | Write-Output
  exit 0
}

$SSL = Find-PqOpenSsl
if (-not $SSL) {
  [Console]::Error.WriteLine('selftest: no OpenSSL 3.5 or later with X25519MLKEM768 found.')
  [Console]::Error.WriteLine('Run scripts/setup/install-tools.ps1 -DryRun, or set PQ_OPENSSL.')
  exit 2
}
Write-Output "OpenSSL: $(((Invoke-PqNative -File $SSL -Arguments @('version')).Output).Trim()) ($SSL)"

$script:pass = 0
$script:fail = 0
$script:skip = 0
function Write-Pass([string]$m) { $script:pass++; Write-Output "PASS  $m" }
function Write-Fail([string]$m) { $script:fail++; Write-Output "FAIL  $m" }
function Write-Skip([string]$m) { $script:skip++; Write-Output "SKIP  $m" }
function Test-Eq([string]$Name, [string]$Want, [string]$Got) {
  if ($Want -ceq $Got) { Write-Pass "$Name = $Got" } else { Write-Fail "${Name}: expected '$Want', got '$Got'" }
}

# ---- Parsing, as in openssl-tests.md ----
function Split-PqLine([string]$Out) { $Out -split "`r?`n" }
# Test-Completed OUT: true when the line "New, ..., Cipher is X" has a cipher name.
function Test-Completed([string]$Out) {
  [bool](Split-PqLine $Out | Where-Object { $_ -match '^New,.*Cipher is ' -and $_ -notmatch 'Cipher is \(NONE\)' })
}
# Get-Group OUT: the value of "Negotiated TLS1.3 group:", only for a completed handshake.
function Get-Group([string]$Out) {
  if (-not (Test-Completed $Out)) { return '' }
  foreach ($l in Split-PqLine $Out) { if ($l -match '^Negotiated TLS1\.3 group: *(.*)$') { return $Matches[1].Trim() } }
  return ''
}
# Get-PeerTemp OUT: the "Peer Temp Key:" value, for a classical exchange.
function Get-PeerTemp([string]$Out) {
  foreach ($l in Split-PqLine $Out) { if ($l -match '^Peer Temp Key: *(.*)$') { return $Matches[1].Trim() } }
  return ''
}
# Get-Protocol OUT: the "Protocol:" line, only for a completed handshake. Never the "New, TLSvX" line.
function Get-Protocol([string]$Out) {
  if (-not (Test-Completed $Out)) { return '' }
  foreach ($l in Split-PqLine $Out) { if ($l -match '^Protocol: *(.*)$') { return $Matches[1].Trim() } }
  return ''
}
# Get-Kind OUT: pq, classical or none, for one completed test.
function Get-Kind([string]$Out) {
  if (-not (Test-Completed $Out)) { return 'none' }
  if ((Get-Group $Out) -match 'MLKEM') { return 'pq' }
  if (Get-PeerTemp $Out) { return 'classical' }
  return 'none'
}

$fixturePq = @'
Peer signature type: ecdsa_secp256r1_sha256
Negotiated TLS1.3 group: X25519MLKEM768
New, TLSv1.3, Cipher is TLS_AES_256_GCM_SHA384
Protocol: TLSv1.3
'@
$fixtureClassical = @'
Peer Temp Key: X25519, 253 bits
New, TLSv1.3, Cipher is TLS_AES_128_GCM_SHA256
Protocol: TLSv1.3
'@
$fixtureFail = @'
error:0A000410:SSL routines:ssl3_read_bytes:ssl/tls alert handshake failure
Negotiated TLS1.3 group: <NULL>
New, (NONE), Cipher is (NONE)
Protocol: TLSv1.3
'@
$fixtureTls12 = @'
Peer Temp Key: ECDH, prime256v1, 256 bits
New, TLSv1.0, Cipher is ECDHE-RSA-AES128-SHA
Protocol: TLSv1.2
'@
# Windows line ends must give the same result.
$fixturePqCrlf = $fixturePq -replace "`r?`n", "`r`n"

Write-Output '== Parsing of fixed text =='
Test-Eq 'fixture pq: kind' pq (Get-Kind $fixturePq)
Test-Eq 'fixture pq: group' X25519MLKEM768 (Get-Group $fixturePq)
Test-Eq 'fixture pq, CRLF line ends: group' X25519MLKEM768 (Get-Group $fixturePqCrlf)
Test-Eq 'fixture classical: kind' classical (Get-Kind $fixtureClassical)
Test-Eq 'fixture failed handshake: completed' no $(if (Test-Completed $fixtureFail) { 'yes' } else { 'no' })
Test-Eq 'fixture failed handshake: kind (Protocol line ignored)' none (Get-Kind $fixtureFail)
Test-Eq 'fixture failed handshake: protocol' '' (Get-Protocol $fixtureFail)
Test-Eq 'fixture TLS 1.2: protocol (not the New line)' TLSv1.2 (Get-Protocol $fixtureTls12)
Test-Eq 'fixture TLS 1.2: kind' classical (Get-Kind $fixtureTls12)

# ---- Tests A, B and C against one endpoint ----
$G_B = 'X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1'
$G_A2 = 'SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024'
# Invoke-STest HOST PORT ARGS: run s_client with a time limit of 30 seconds, return the output.
function Invoke-STest([string]$TargetHost, [int]$Port, [string[]]$Extra) {
  $a = @('s_client', '-connect', "${TargetHost}:$Port")
  # An IP address gets no -servername (openssl-tests.md; RFC 6066 permits host names only).
  if ($TargetHost -notmatch '^[0-9.]+$') { $a += @('-servername', $TargetHost) }
  (Invoke-PqNative -File $SSL -Arguments ($a + $Extra) -TimeoutSec 30).Output
}
# Get-Verdict HOST PORT: apply the client-edge rules of the reference. PQ, CLASSICAL or UNKNOWN.
function Get-Verdict([string]$TargetHost, [int]$Port) {
  $kb = Get-Kind (Invoke-STest $TargetHost $Port @('-tls1_3', '-groups', $G_B))
  if ($kb -eq 'pq') { return 'PQ' }
  if ($kb -eq 'classical') { return 'CLASSICAL' }
  $a = Invoke-STest $TargetHost $Port @('-tls1_3', '-groups', 'X25519MLKEM768')
  $c = Invoke-STest $TargetHost $Port @('-tls1_2')
  if (Test-Completed $c) { return 'CLASSICAL' }
  if ((Get-Kind $a) -eq 'pq') { return 'PQ' }
  $a2 = Invoke-STest $TargetHost $Port @('-tls1_3', '-groups', $G_A2)
  if ((Get-Kind $a2) -eq 'pq') { return 'PQ' }
  return 'UNKNOWN'
}

# ---- Local server with a self-signed certificate ----
$work = Join-Path ([System.IO.Path]::GetTempPath()) "pq-selftest-$PID-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory -Path $work | Out-Null
$script:srv = $null

# Start-PqServer GROUPS PORT: start s_server and wait until it answers.
function Start-PqServer([string]$Groups, [int]$Port) {
  $empty = Join-Path $work 'empty.txt'
  Set-Content -LiteralPath $empty -Value '' -NoNewline
  $script:srv = Start-Process -FilePath $SSL -PassThru -NoNewWindow `
    -ArgumentList @('s_server', '-accept', "127.0.0.1:$Port", '-cert', (Join-Path $work 'cert.pem'),
    '-key', (Join-Path $work 'key.pem'), '-groups', $Groups, '-www', '-quiet') `
    -RedirectStandardInput $empty -RedirectStandardOutput (Join-Path $work 'server.log') `
    -RedirectStandardError (Join-Path $work 'server.err')
  for ($i = 0; $i -lt 20; $i++) {
    # Offer the group of the server. A system configuration can remove ML-KEM from the default groups.
    $r = Invoke-PqNative -File $SSL -Arguments @('s_client', '-connect', "127.0.0.1:$Port", '-groups', $Groups) -TimeoutSec 5
    if (Test-Completed $r.Output) { return $true }
    if ($script:srv.HasExited) { break }
    Start-Sleep -Milliseconds 250
  }
  [Console]::Error.WriteLine('s_server did not start; log:')
  foreach ($f in 'server.log', 'server.err') {
    $p = Join-Path $work $f
    if (Test-Path -LiteralPath $p) { Get-Content -LiteralPath $p -TotalCount 5 | ForEach-Object { [Console]::Error.WriteLine($_) } }
  }
  return $false
}
function Stop-PqServer {
  if ($script:srv) {
    try { if (-not $script:srv.HasExited) { $script:srv.Kill($true) } } catch { $null = $_ }
    try { [void]$script:srv.WaitForExit(5000) } catch { $null = $_ }
    $script:srv = $null
  }
}

try {
  Write-Output '== Local server on 127.0.0.1 =='
  # A minimal configuration file: a Windows build can have no default openssl.cnf.
  $cnf = Join-Path $work 'req.cnf'
  Set-Content -LiteralPath $cnf -Value "[req]`ndistinguished_name = dn`n[dn]`n"
  $req = Invoke-PqNative -File $SSL -TimeoutSec 60 -Arguments @('req', '-config', $cnf, '-x509', '-newkey', 'ec',
    '-pkeyopt', 'ec_paramgen_curve:prime256v1', '-nodes', '-days', '1', '-subj', '/CN=localhost',
    '-keyout', (Join-Path $work 'key.pem'), '-out', (Join-Path $work 'cert.pem'))
  if ($req.ExitCode -eq 0) {
    $base = 20000 + ($PID % 20000)
    # Server groups, the expected verdict, the expected result of test A (only ML-KEM offered).
    foreach ($spec in @(@('X25519MLKEM768', 'PQ', 'pq'), @('X25519', 'CLASSICAL', 'none'))) {
      $sg, $want, $wantA = $spec
      $port = $base
      $base++
      if (Start-PqServer $sg $port) {
        Test-Eq "local server -groups ${sg}: verdict" $want (Get-Verdict '127.0.0.1' $port)
        $a = Invoke-STest '127.0.0.1' $port @('-tls1_3', '-groups', 'X25519MLKEM768')
        Test-Eq "local server -groups ${sg}: test A kind" $wantA (Get-Kind $a)
        $d = Invoke-STest '127.0.0.1' $port @('-tls1_3', '-groups', 'X25519')
        if ($want -eq 'PQ') {
          # The server accepts only the ML-KEM group, so an X25519-only client cannot complete.
          Test-Eq "local server -groups ${sg}: X25519-only client" none (Get-Kind $d)
        } else {
          Test-Eq "local server -groups ${sg}: X25519-only client" classical (Get-Kind $d)
        }
      } else {
        Write-Fail "local server -groups ${sg}: did not start"
      }
      Stop-PqServer
    }
  } else {
    Write-Fail "could not create a self-signed certificate: $(($req.Output -split "`r?`n" | Select-Object -First 2) -join ' ')"
  }

  # ---- Public endpoints ----
  Write-Output '== Public endpoints =='
  if ($Offline) {
    Write-Skip 'public endpoints (-Offline)'
  } else {
    foreach ($h in 'www.google.com', 'cloudflare.com') {
      $v = Get-Verdict $h 443
      if ($v -eq 'UNKNOWN') {
        Write-Fail "${h}: verdict UNKNOWN (no network, or the host refuses the test)"
      } else {
        Test-Eq "${h}: verdict" PQ $v
      }
    }
    # Controls: hosts that offered only classical groups when selftest.sh was written (2026-12-05).
    # A control that turns PQ is not a failure of the skill. The list needs an update.
    foreach ($h in 'github.com', 'www.wikipedia.org') {
      $v = Get-Verdict $h 443
      switch ($v) {
        'CLASSICAL' { Write-Pass "${h}: control verdict = CLASSICAL" }
        'PQ' { Write-Skip "${h}: control now offers ML-KEM; replace this control" }
        default { Write-Fail "${h}: control verdict $v (no network, or the host refuses the test)" }
      }
    }
    # Parsing trap: the protocol comes from the Protocol line, not from the New line.
    $c = Invoke-STest 'cloudflare.com' 443 @('-tls1_2')
    Test-Eq 'cloudflare.com test C: protocol' TLSv1.2 (Get-Protocol $c)
  }
} finally {
  Stop-PqServer
  Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Output ''
Write-Output "Summary: $($script:pass) passed, $($script:fail) failed, $($script:skip) skipped"
if ($script:fail -eq 0) { exit 0 } else { exit 1 }
