#Requires -Version 7
# Shared helpers for scripts/setup/*.ps1 and scripts/selftest.ps1. PowerShell 7.
# Dot-source this file. It does not run anything by itself.
# It works on Windows, Linux and macOS. $IsWindows selects the Windows parts.

Set-StrictMode -Version 3

# The test switch PQ_SETUP_ASSUME_WINDOWS=1 runs the Windows plan logic on Linux or macOS.
# It is for the tests of this repository only. It installs nothing.
# Only the plan logic of install-tools.ps1 reads $script:PqWindows. Each function below that reads
# the host (program paths, the registry, administrator rights, cmd.exe) uses $IsWindows on purpose:
# with the test switch on Linux, these functions must report the real host and must not call Windows.
$script:PqWindows = $IsWindows -or ($env:PQ_SETUP_ASSUME_WINDOWS -eq '1')

# Invoke-PqNative FILE ARGS [-TimeoutSec N] [-Stdin TEXT] [-RawArguments LINE]: run a program with a time limit.
# Standard input is closed at once (the same as </dev/null), or gets TEXT.
# -RawArguments gives the full argument line as one string, in place of ARGS. The function does not
# quote it. Use it only for cmd.exe, which has its own rules for quotation marks.
# Returns an object: Output (stdout, then stderr), ExitCode, TimedOut.
# On a timeout, the function stops the program and its child processes.
function Invoke-PqNative {
  param(
    [Parameter(Mandatory)][string]$File,
    [string[]]$Arguments = @(),
    [int]$TimeoutSec = 30,
    [string]$Stdin = '',
    [string]$RawArguments = ''
  )
  $psi = [System.Diagnostics.ProcessStartInfo]::new($File)
  if ($RawArguments) {
    $psi.Arguments = $RawArguments
  } else {
    foreach ($a in $Arguments) { $psi.ArgumentList.Add($a) }
  }
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $p = [System.Diagnostics.Process]::new()
  $p.StartInfo = $psi
  try {
    [void]$p.Start()
  } catch {
    return [pscustomobject]@{ Output = "cannot start ${File}: $($_.Exception.Message)"; ExitCode = -1; TimedOut = $false }
  }
  # Read both streams at the same time, so that a full pipe cannot block the program.
  $out = $p.StandardOutput.ReadToEndAsync()
  $err = $p.StandardError.ReadToEndAsync()
  # A program that ends before it reads its standard input closes the pipe. The write then fails.
  # That is not an error of this function: the exit code and the output tell the caller the result.
  try {
    if ($Stdin) { $p.StandardInput.Write($Stdin) }
    $p.StandardInput.Close()
  } catch [System.IO.IOException] {
    $null = $_
  }
  $timedOut = -not $p.WaitForExit($TimeoutSec * 1000)
  if ($timedOut) {
    try { $p.Kill($true) } catch { $null = $_ }
    [void]$p.WaitForExit(5000)
  } else {
    $p.WaitForExit()
  }
  $text = ''
  if ($out.Wait(5000)) { $text += $out.Result }
  if ($err.Wait(5000)) { $text += $err.Result }
  $code = if ($timedOut) { -1 } else { $p.ExitCode }
  $p.Dispose()
  [pscustomobject]@{ Output = $text; ExitCode = $code; TimedOut = $timedOut }
}

# Get-PqSslVersion BIN: the version number, for example 3.5.10. Empty for LibreSSL or no answer.
function Get-PqSslVersion([string]$Bin) {
  $r = Invoke-PqNative -File $Bin -Arguments @('version') -TimeoutSec 15
  foreach ($line in ($r.Output -split "`r?`n")) {
    if ($line -match '^OpenSSL (\d+\.\d+\.\d+)') { return $Matches[1] }
  }
  return ''
}

# Test-PqVersionGe VERSION MAJOR MINOR: true when VERSION is at least MAJOR.MINOR.
function Test-PqVersionGe([string]$Version, [int]$Major, [int]$Minor) {
  if ($Version -notmatch '^(\d+)\.(\d+)') { return $false }
  $maj = [int]$Matches[1]; $min = [int]$Matches[2]
  return ($maj -gt $Major) -or ($maj -eq $Major -and $min -ge $Minor)
}

# Test-PqSslOk BIN: true when BIN is OpenSSL 3.5 or later and lists X25519MLKEM768.
function Test-PqSslOk([string]$Bin) {
  if (-not $Bin) { return $false }
  if (-not (Test-Path -LiteralPath $Bin -PathType Leaf)) {
    # PQ_OPENSSL can be a command name, as in lib.sh. Find its file on the PATH.
    $cmd = Get-Command $Bin -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $cmd) { return $false }
    $Bin = $cmd.Source
  }
  $v = Get-PqSslVersion $Bin
  if (-not $v -or -not (Test-PqVersionGe $v 3 5)) { return $false }
  $r = Invoke-PqNative -File $Bin -Arguments @('list', '-tls-groups') -TimeoutSec 15
  return $r.Output -match 'X25519MLKEM768'
}

# Get-PqGitRoot: the install directory of Git for Windows, or empty.
function Get-PqGitRoot {
  $g = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($g) {
    # git.exe is in <root>\cmd, <root>\bin or <root>\<toolchain>\bin.
    $d = Split-Path -Parent $g.Source
    foreach ($up in @($d, (Split-Path -Parent $d), (Split-Path -Parent (Split-Path -Parent $d)))) {
      if ($up -and (Test-Path -LiteralPath (Join-Path $up 'usr\bin\bash.exe'))) { return $up }
    }
  }
  foreach ($c in @("$env:ProgramFiles\Git", "$env:LOCALAPPDATA\Programs\Git")) {
    if ($c -and (Test-Path -LiteralPath (Join-Path $c 'usr\bin\bash.exe'))) { return $c }
  }
  return ''
}

# Get-PqOpenSslCandidate: the paths to try, in order. Each path can be missing.
function Get-PqOpenSslCandidate {
  $list = [System.Collections.Generic.List[string]]::new()
  if ($env:PQ_OPENSSL) { $list.Add($env:PQ_OPENSSL) }
  foreach ($c in @(Get-Command openssl -CommandType Application -All -ErrorAction SilentlyContinue)) { $list.Add($c.Source) }
  if ($IsWindows) {
    # ShiningLight (winget ShiningLight.OpenSSL.Light, Chocolatey openssl), FireDaemon, Scoop, Git for Windows.
    foreach ($pf in @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) | Where-Object { $_ } | Select-Object -Unique) {
      $list.Add((Join-Path $pf 'OpenSSL-Win64\bin\openssl.exe'))
      $list.Add((Join-Path $pf 'OpenSSL-Win64-ARM\bin\openssl.exe'))
      $list.Add((Join-Path $pf 'OpenSSL\bin\openssl.exe'))
      # FireDaemon: the directory names are from the page of the vendor (4.x and 3.5). They were not measured.
      foreach ($fd in 'FireDaemon OpenSSL 4', 'FireDaemon OpenSSL 3.5', 'FireDaemon OpenSSL 3') { $list.Add((Join-Path $pf "$fd\bin\openssl.exe")) }
    }
    $scoop = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $HOME 'scoop' }
    foreach ($app in 'openssl', 'openssl-light') { $list.Add((Join-Path $scoop "apps\$app\current\bin\openssl.exe")) }
    $git = Get-PqGitRoot
    if ($git) {
      # Git for Windows 2.56.1(2) has OpenSSL in ucrt64\bin and usr\bin. Older releases used mingw64\bin.
      foreach ($sub in 'ucrt64', 'clangarm64', 'mingw64', 'usr') { $list.Add((Join-Path $git "$sub\bin\openssl.exe")) }
    }
  } else {
    $brew = Get-Command brew -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($brew) {
      $r = Invoke-PqNative -File $brew.Source -Arguments @('--prefix', 'openssl@3') -TimeoutSec 30
      if ($r.ExitCode -eq 0 -and $r.Output.Trim()) { $list.Add((Join-Path ($r.Output -split "`r?`n")[0].Trim() 'bin/openssl')) }
    }
    $list.Add('/opt/homebrew/opt/openssl@3/bin/openssl')
    $list.Add('/usr/local/opt/openssl@3/bin/openssl')
  }
  return $list | Select-Object -Unique
}

# Find-PqOpenSsl: the path of the first OpenSSL that qualifies, or empty.
function Find-PqOpenSsl {
  foreach ($c in Get-PqOpenSslCandidate) {
    if (Test-PqSslOk $c) {
      if (Test-Path -LiteralPath $c -PathType Leaf) { return $c }
      return (Get-Command $c -CommandType Application | Select-Object -First 1).Source
    }
  }
  return ''
}

# Test-PqHas CMD: true when CMD is a program on the PATH.
function Test-PqHas([string]$Name) {
  [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue)
}

# Get-PqTimeoutBin: timeout or gtimeout on Linux and macOS. Empty on Windows, where
# timeout.exe is a different program (it waits) and the scripts use Invoke-PqNative.
function Get-PqTimeoutBin {
  if ($IsWindows) { return '' }
  foreach ($n in 'timeout', 'gtimeout') { if (Test-PqHas $n) { return $n } }
  return ''
}

# Test-PqAdmin: true when the process has administrator rights (Windows) or is root.
function Test-PqAdmin {
  if ($IsWindows) {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]::new($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  }
  if ($env:PQ_SETUP_ASSUME_ADMIN) { return $env:PQ_SETUP_ASSUME_ADMIN -eq '1' }
  return ((& id -u) -eq '0')
}

# Update-PqPath: read the PATH again from the registry, after an installer changed it.
function Update-PqPath {
  if (-not $IsWindows) { return }
  $have = @($env:Path -split ';' | Where-Object { $_ })
  foreach ($scope in 'Machine', 'User') {
    foreach ($d in @(([Environment]::GetEnvironmentVariable('Path', $scope) ?? '') -split ';' | Where-Object { $_ })) {
      if ($have -notcontains $d) { $have += $d }
    }
  }
  $env:Path = $have -join ';'
}
