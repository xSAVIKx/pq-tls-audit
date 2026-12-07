#Requires -Version 7
<#
.SYNOPSIS
Install the tools that pq-tls-audit uses on Windows. It prints the plan first.

.DESCRIPTION
PowerShell 7 version of install-tools.sh, for Windows.
Usage: install-tools.ps1 [-DryRun] [-Yes] [-WithCloudCli] [-PackageManager auto|winget|scoop|choco]
  -DryRun          print the plan and exit; change nothing
  -Yes             run the plan; without -Yes the script prints the plan and changes nothing
  -WithCloudCli    also install gcloud and aws with the same package manager
  -PackageManager  use this package manager; the default (auto) is winget, then Scoop, then Chocolatey
The script never asks for administrator rights. When the plan needs them and the shell does
not have them, it says so and stops. It does not install curl: Windows 10 and later have curl.exe.
On Linux and macOS it prints the state of OpenSSL and names install-tools.sh.

.PARAMETER DryRun
Print the plan and change nothing.

.PARAMETER Yes
Run the plan.

.PARAMETER WithCloudCli
Also install gcloud and aws.

.PARAMETER PackageManager
auto, winget, scoop or choco.
#>
[CmdletBinding()]
param(
  [switch]$DryRun,
  [switch]$Yes,
  [switch]$WithCloudCli,
  [ValidateSet('auto', 'winget', 'scoop', 'choco')][string]$PackageManager = 'auto',
  [switch]$Help
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib.ps1')

if ($Help) {
  Get-Help -Detailed $PSCommandPath | Out-String | Write-Output
  exit 0
}

# ---- 1. Detect the OS ----
if (-not $script:PqWindows) {
  $os = if ($IsMacOS) { 'macOS' } else { 'Linux' }
  Write-Output "OS: $os; this script installs on Windows only."
  $ssl = Find-PqOpenSsl
  if ($ssl) {
    Write-Output "OpenSSL: $(Get-PqSslVersion $ssl) at $ssl qualifies."
  } else {
    Write-Output 'OpenSSL: no OpenSSL 3.5 or later with X25519MLKEM768 found.'
  }
  Write-Output 'Use scripts/setup/install-tools.sh on this OS. It knows apt, apk, dnf and Homebrew.'
  if ($DryRun) { Write-Output ''; Write-Output 'Dry run: nothing was changed.'; exit 0 }
  exit 1
}

if ($IsWindows) {
  $cim = Get-CimInstance Win32_OperatingSystem
  $osName = "$($cim.Caption) $($cim.Version) $($cim.OSArchitecture)"
} else {
  $osName = 'Windows (simulated with PQ_SETUP_ASSUME_WINDOWS=1)'
}
$admin = Test-PqAdmin
Write-Output "OS: $osName; administrator rights: $(if ($admin) { 'yes' } else { 'no' })"

# ---- 2. Select the package manager ----
# The packages of each manager. OpenSSL comes from the ShiningLight build in all three
# (checked 2026-12-05: winget ShiningLight.OpenSSL.Light 4.1.1, Scoop main/openssl 4.1.1,
# Chocolatey openssl 4.1.1). NeedsAdmin: the OpenSSL package installs for all users.
$managers = [ordered]@{
  winget = @{ NeedsAdmin = $true; OpenSsl = 'ShiningLight.OpenSSL.Light'; Jq = 'jqlang.jq'; Gcloud = 'Google.CloudSDK'; Aws = 'Amazon.AWSCLI' }
  scoop  = @{ NeedsAdmin = $false; OpenSsl = 'openssl'; Jq = 'jq'; Gcloud = 'extras/gcloud'; Aws = 'aws' }
  choco  = @{ NeedsAdmin = $true; OpenSsl = 'openssl'; Jq = 'jq'; Gcloud = 'gcloudsdk'; Aws = 'awscli' }
}
$present = @($managers.Keys | Where-Object { Test-PqHas $_ })
Write-Output "Package managers found: $(if ($present) { $present -join ', ' } else { 'none' })"

$pm = ''
if ($PackageManager -ne 'auto') {
  if ($present -notcontains $PackageManager) {
    [Console]::Error.WriteLine("The package manager $PackageManager is not installed.")
    exit 1
  }
  $pm = $PackageManager
} elseif ($present.Count -gt 0) {
  # Without administrator rights, a manager that needs none goes first.
  $usable = @($present | Where-Object { $admin -or -not $managers[$_].NeedsAdmin })
  $pm = if ($usable.Count -gt 0) { $usable[0] } else { $present[0] }
}

# ---- 3. Find what is missing ----
$notes = [System.Collections.Generic.List[string]]::new()
$pkgs = [System.Collections.Generic.List[string]]::new()   # keys: OpenSsl, Jq, Gcloud, Aws
$ssl = Find-PqOpenSsl
if ($ssl) {
  $notes.Add("OpenSSL: $(Get-PqSslVersion $ssl) at $ssl qualifies, no change.")
} else {
  $pkgs.Add('OpenSsl')
  $old = Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($old) {
    $notes.Add("OpenSSL: $($old.Source) is older than 3.5 or has no ML-KEM group. The script does not remove it. It installs a second OpenSSL.")
  }
  if ($pm) {
    $notes.Add("OpenSSL: the package $($managers[$pm].OpenSsl) of $pm (the ShiningLight build, 4.1.1 on 2026-12-05). The installer can leave its bin directory off the PATH. check-tools.ps1 prints the path to use.")
  }
}
if (-not (Test-PqHas jq)) {
  $pkgs.Add('Jq')
  $notes.Add('jq: the skill uses jq filters to keep secrets out of the output. jq.exe works in PowerShell, Git Bash and WSL.')
}
$cloudHint = [System.Collections.Generic.List[string]]::new()
if (-not (Test-PqHas gcloud)) {
  $cloudHint.Add('gcloud is missing. Official install guide: https://cloud.google.com/sdk/docs/install')
  if ($WithCloudCli) { $pkgs.Add('Gcloud') }
}
if (-not (Test-PqHas aws)) {
  $cloudHint.Add('aws is missing. Official install guide: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html')
  if ($WithCloudCli) { $pkgs.Add('Aws') }
}

# ---- 4. Build the commands ----
# Each command is an array: the program, then its arguments.
$cmds = [System.Collections.Generic.List[object]]::new()
if ($pm -and $pkgs.Count -gt 0) {
  $names = @($pkgs | ForEach-Object { $managers[$pm][$_] })
  switch ($pm) {
    'winget' {
      foreach ($n in $names) {
        $cmds.Add(@('winget', 'install', '--id', $n, '--exact', '--source', 'winget', '--silent',
            '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity'))
      }
    }
    'scoop' {
      if ($names -contains 'extras/gcloud') { $cmds.Add(@('scoop', 'bucket', 'add', 'extras')) }
      $cmds.Add(@('scoop', 'install') + $names)
    }
    'choco' {
      # "choco upgrade" also installs a package that is missing.
      $cmds.Add(@('choco', 'upgrade') + $names + @('-y', '--no-progress'))
    }
  }
}
$needAdmin = $pm -and $cmds.Count -gt 0 -and $managers[$pm].NeedsAdmin

# ---- 5. Print the plan ----
Write-Output ''
Write-Output 'PLAN'
foreach ($n in $notes) { Write-Output $n }
if ($cmds.Count -gt 0) {
  Write-Output "Commands ($pm$(if ($needAdmin) { ', needs administrator rights' })):"
  foreach ($c in $cmds) { Write-Output "  $($c -join ' ')" }
} elseif ($pkgs.Count -gt 0 -and -not $pm) {
  Write-Output 'No package manager found: winget, Scoop or Chocolatey. No command can run.'
  Write-Output '  winget: part of App Installer on Windows 10 and 11, and on Windows Server 2025 with Desktop Experience.'
  Write-Output '  Scoop (no administrator rights needed): https://scoop.sh'
  Write-Output '  Chocolatey: https://chocolatey.org/install'
  Write-Output '  Or install Git for Windows (https://gitforwindows.org): it has an OpenSSL with ML-KEM (4.1.0 in 2.56.1(2)), bash and GNU timeout.'
} else {
  Write-Output 'No package to install.'
}
foreach ($h in $cloudHint) { Write-Output $h }
if ($cloudHint.Count -gt 0 -and -not $WithCloudCli) {
  Write-Output 'The script installs no cloud CLI unless you give -WithCloudCli.'
}

if ($DryRun) {
  Write-Output ''
  Write-Output 'Dry run: nothing was changed.'
  exit 0
}
if ($pkgs.Contains('OpenSsl') -and -not $pm) {
  [Console]::Error.WriteLine('OpenSSL 3.5 or later is missing and no package manager is found. Install one of the programs above, then run this script again.')
  exit 1
}
if ($pkgs.Count -gt 0 -and -not $pm) {
  # install-tools.sh also stops with 1 when it has no package manager.
  [Console]::Error.WriteLine('A tool is missing and no package manager is found. Install one of the programs above, then run this script again.')
  exit 1
}
if ($cmds.Count -eq 0) {
  Write-Output ''
  Write-Output 'Result:'
  & (Join-Path $PSScriptRoot 'check-tools.ps1')
  exit 0
}
if (-not $Yes) {
  Write-Output ''
  Write-Output 'No command ran. Run this script again with -Yes to run the commands above.'
  exit 0
}
if ($needAdmin -and -not $admin) {
  Write-Output ''
  Write-Output "$pm needs administrator rights for this plan, and this shell does not have them."
  Write-Output 'The script does not ask for them. No command ran.'
  Write-Output 'Open PowerShell 7 with "Run as administrator" and run the script again, or run the commands above yourself.'
  Write-Output 'Scoop needs no administrator rights: install it, then use -PackageManager scoop.'
  exit 1
}

# ---- 6. Run the plan ----
$failed = 0
foreach ($c in $cmds) {
  Write-Output "+ $($c -join ' ')"
  # Use the program file (winget.exe, scoop.cmd, choco.exe), not a .ps1 shim of the same name.
  # A .ps1 shim runs in this session, with the error mode and the exit code rules of this script.
  $app = Get-Command $c[0] -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  $exe = if ($app) { $app.Source } else { $c[0] }
  $rest = @($c | Select-Object -Skip 1)
  # $null | : a command that reads standard input must not wait for it.
  $null | & $exe @rest 2>&1 | ForEach-Object { Write-Output "  $_" }
  $code = $LASTEXITCODE
  Write-Output "  exit code: $code"
  # winget gives -1978335189 (0x8A15002B, no applicable upgrade) when the package is already installed
  # (measured on Windows Server 2025, winget 1.29.380). The check in section 7 still finds a missing tool.
  if ($c[0] -eq 'winget' -and $code -eq -1978335189) {
    Write-Output '  The package is already installed. This is not a failure.'
  } elseif ($code -ne 0) {
    $failed++
  }
}

# ---- 7. Check the result ----
Update-PqPath
Write-Output ''
$ssl = Find-PqOpenSsl
$rc = 0
if ($ssl) {
  Write-Output "OpenSSL after the plan: $(Get-PqSslVersion $ssl) at $ssl"
  # No openssl on the PATH gives $null here. Strict mode stops the script on a property of $null.
  $first = Get-Command openssl -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $first -or $first.Source -ne $ssl) {
    Write-Output "This OpenSSL is not the first openssl on the PATH. Give the agent the full path, or set PQ_OPENSSL=$ssl for the scripts."
  }
} else {
  Write-Output 'OpenSSL 3.5 or later with X25519MLKEM768 is still not found.'
  $rc = 1
}
if ($failed -gt 0) {
  Write-Output "$failed command(s) gave a non-zero exit code. See the lines above."
  $rc = 1
}
Write-Output ''
Write-Output 'Result:'
& (Join-Path $PSScriptRoot 'check-tools.ps1')
exit $rc
