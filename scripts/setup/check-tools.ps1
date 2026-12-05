#Requires -Version 7
<#
.SYNOPSIS
Report which tools the pq-tls-audit skill can use. It changes nothing.

.DESCRIPTION
PowerShell 7 version of check-tools.sh. It prints one line for each tool: found or MISSING.
It runs on Windows, Linux and macOS.
Exit code: 0 always, unless -Strict is set and a required tool is missing.

.PARAMETER Strict
Exit 1 when a required tool is missing.
#>
[CmdletBinding()]
param(
  [switch]$Strict,
  [switch]$Help
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

if ($Help) {
  Write-Output 'Usage: check-tools.ps1 [-Strict]'
  Write-Output 'Print one line for each tool. With -Strict, exit 1 when a required tool is missing.'
  exit 0
}

$missingRequired = $false
$cloudFound = $false

function Out-Line([string]$Tool, [string]$State, [string]$Text) {
  Write-Output ('{0,-9} {1,-8} {2}' -f $Tool, $State, $Text)
}
# Get-FirstLine CMD ARGS: the first line of the output of a command, or empty.
function Get-FirstLine([string]$Cmd, [string[]]$Arguments) {
  $g = Get-Command $Cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $g) { return '' }
  # On Windows, gcloud, aws and az are .cmd files. Start them through cmd.exe.
  if ($IsWindows -and $g.Source -match '\.(cmd|bat)$') {
    $r = Invoke-PqNative -File $env:ComSpec -Arguments (@('/d', '/c', $g.Source) + $Arguments) -TimeoutSec 60
  } else {
    $r = Invoke-PqNative -File $g.Source -Arguments $Arguments -TimeoutSec 60
  }
  return (($r.Output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 1)
}

# openssl
$ssl = Find-PqOpenSsl
if ($ssl) {
  Out-Line openssl found "$(Get-PqSslVersion $ssl) at $ssl, ML-KEM groups listed; needed for the tests A, A2, B, C and D"
} else {
  $sys = Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($sys) {
    $v = Get-FirstLine $sys.Source @('version')
    Out-Line openssl MISSING "found '$v' at $($sys.Source), but OpenSSL 3.5 or later with X25519MLKEM768 is needed for the tests A, A2 and B"
  } else {
    Out-Line openssl MISSING 'needed for the tests A, A2, B, C and D (OpenSSL 3.5 or later)'
  }
  $missingRequired = $true
}

# timeout
$gitRoot = if ($IsWindows) { Get-PqGitRoot } else { '' }
if ($IsWindows) {
  # timeout.exe of Windows waits for a number of seconds. It is not the timeout of GNU coreutils.
  Out-Line timeout found 'PowerShell 7 jobs (Wait-Job -Timeout and Stop-Job), see references/windows.md; timeout.exe of Windows is a different program'
  if ($gitRoot -and (Test-Path -LiteralPath (Join-Path $gitRoot 'usr\bin\timeout.exe'))) {
    Out-Line timeout found "GNU timeout in Git Bash at $(Join-Path $gitRoot 'usr\bin\timeout.exe')"
  }
} elseif ($tb = Get-PqTimeoutBin) {
  Out-Line timeout found "$tb; needed to limit every network call"
} else {
  Out-Line timeout MISSING 'needed to limit every network call'
  $missingRequired = $true
}

# jq
if (Test-PqHas jq) {
  Out-Line jq found "$(Get-FirstLine jq @('--version')); needed to read JSON output of gcloud and aws"
} else {
  # jq.exe also works in a PowerShell pipe. The jq filters of the skill keep secrets out of the output.
  Out-Line jq MISSING 'needed to read JSON output of gcloud and aws'
  $missingRequired = $true
}

# DNS: Resolve-DnsName (Windows), then dig, host and getent.
if (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue) {
  Out-Line dns found 'Resolve-DnsName (PowerShell); needed to resolve the owner of a hostname'
} elseif (Test-PqHas dig) {
  Out-Line dig found "$(Get-FirstLine dig @('-v')); needed to resolve the owner of a hostname"
} elseif (Test-PqHas host) {
  Out-Line host found 'host; needed to resolve the owner of a hostname'
} elseif (Test-PqHas getent) {
  Out-Line getent found 'getent hosts only; dig or host is better for the owner of a hostname'
} else {
  Out-Line dig/host MISSING 'needed to resolve the owner of a hostname (optional: the report then says no DNS tool)'
}

# curl
if (Test-PqHas curl) {
  Out-Line curl found "$((Get-FirstLine curl @('--version')) -replace '^(\S+ \S+).*$', '$1'); needed for the Cloudflare API calls only"
} else {
  Out-Line curl MISSING 'needed for the Cloudflare API calls only (optional)'
}

# gcloud
if (Test-PqHas gcloud) {
  Out-Line gcloud found "$(Get-FirstLine gcloud @('--version')); needed for GCP audits"
  $cloudFound = $true
} else {
  Out-Line gcloud MISSING 'needed for GCP audits only; see https://cloud.google.com/sdk/docs/install'
}

# aws
if (Test-PqHas aws) {
  Out-Line aws found "$((Get-FirstLine aws @('--version')) -replace ' .*$', ''); needed for AWS audits"
  $cloudFound = $true
} else {
  Out-Line aws MISSING 'needed for AWS audits only; see https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html'
}

# az, kubectl and wrangler (optional)
if (Test-PqHas az) { Out-Line az found 'needed for Azure audits only' } else { Out-Line az MISSING 'needed for Azure audits only (optional)' }
if (Test-PqHas kubectl) {
  Out-Line kubectl found 'optional, to read the objects of a Kubernetes cluster'
} else {
  Out-Line kubectl MISSING 'optional, to read the objects of a Kubernetes cluster'
}
if (Test-PqHas wrangler) {
  Out-Line wrangler found 'optional, for Cloudflare Workers and tunnels without an API token'
} else {
  Out-Line wrangler MISSING 'optional, for Cloudflare Workers and tunnels without an API token'
}

# docker (optional)
if (Test-PqHas docker) {
  Out-Line docker found "$((Get-FirstLine docker @('--version')) -replace ',.*$', ''); optional, for the OpenSSL container fallback and image checks"
} else {
  Out-Line docker MISSING 'optional, for the OpenSSL container fallback and image checks'
}

# Windows: a POSIX shell runs the commands of the skill as they are written.
if ($IsWindows) {
  if ($gitRoot) {
    Out-Line gitbash found "$(Join-Path $gitRoot 'bin\bash.exe'); runs the POSIX commands of the skill as written"
  } else {
    Out-Line gitbash MISSING 'optional; Git for Windows gives bash, GNU timeout and an OpenSSL with ML-KEM'
  }
  if (Test-PqHas wsl) {
    Out-Line wsl found 'wsl.exe is present (a Linux distribution can still be missing); WSL runs the skill as on Linux'
  } else {
    Out-Line wsl MISSING 'optional; a Linux distribution in WSL runs the skill as on Linux'
  }
}

if (-not $cloudFound) {
  Write-Output 'note: neither gcloud nor aws is installed. A hostnames-only audit needs neither.'
}

if ($Strict -and $missingRequired) {
  [Console]::Error.WriteLine('strict: a required tool is missing')
  exit 1
}
exit 0
