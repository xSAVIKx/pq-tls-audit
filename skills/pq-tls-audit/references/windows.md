# Windows

Read this file when the shell of the agent runs on Windows. The commands of
the other files are POSIX shell commands. This file tells you which shell to
use, and it gives the PowerShell 7 forms of the OpenSSL tests. The tests, the
rules to read the output, the statuses and the report do not change.

## Select the shell

Use the first item that applies.

1. The shell of the agent is WSL or Git Bash (the bash of Git for Windows).
   Use the commands of the other files as they are written. Git for Windows
   2.56.1(2) has OpenSSL 4.1.0 with the ML-KEM groups, `timeout` and `grep`
   (D99). It has no `dig`, `host`, `getent` and `jq`. Use `nslookup HOST` for
   DNS. Ask the user to install `jq`. If the scope says "do not ask
   questions", or `jq` stays missing, do not run a command that needs a
   filter. Write that command in "Not checked".
2. The shell of the agent is PowerShell 7 (`pwsh`). Use the forms below.
3. The shell is Windows PowerShell 5.1 (`powershell.exe`) or `cmd.exe`. Do not
   use it for the tests. Tell the user to start the agent from PowerShell 7,
   Git Bash or WSL.

To find the shell: `$PSVersionTable.PSVersion.Major` is `7` in PowerShell 7
and `5` in Windows PowerShell. The variable `$IsWindows` does not exist in
Windows PowerShell 5.1. In `cmd.exe`, `echo %COMSPEC%` prints the path of
`cmd.exe`. In Git Bash, `uname -s` starts with `MINGW` or `MSYS`. WSL is a
Linux system, and `uname -s` prints `Linux` there.

The forms below were measured with PowerShell 7.6.10 (D99). Use PowerShell
7.3 or later. The Microsoft documentation says that earlier versions pass
arguments to a native program in a different way (the `Legacy` mode of
`$PSNativeCommandArgumentPassing`). In that mode, a `jq` filter in single
quotes loses its double quotes. If `$PSVersionTable.PSVersion` is lower than
7.3, tell the user to update PowerShell, or use Git Bash or WSL.

Do not use `timeout.exe` of Windows. It waits for a number of seconds. It is
not the `timeout` of GNU coreutils, and it does not limit a command.

## Find OpenSSL

Do the check of `openssl-tests.md` ("Check OpenSSL"). OpenSSL 4.x also
qualifies when it lists `X25519MLKEM768` (D99). If `openssl` is not on the
`PATH`, try these full paths with `version` and `list -tls-groups`:

| Source | Path |
| --- | --- |
| winget `ShiningLight.OpenSSL.Light`, Chocolatey `openssl` | `C:\Program Files\OpenSSL-Win64\bin\openssl.exe` |
| Scoop `openssl` | `$HOME\scoop\apps\openssl\current\bin\openssl.exe` |
| Git for Windows 2.56.1(2) | `C:\Program Files\Git\ucrt64\bin\openssl.exe` and `C:\Program Files\Git\usr\bin\openssl.exe` |

In PowerShell, start a full path with `&` and single quotes, for example
`& 'C:\Program Files\OpenSSL-Win64\bin\openssl.exe' version`. Use that form
in place of `openssl` in each test. For the Scoop path, use double quotes,
because PowerShell replaces `$HOME` only in double quotes:
`& "$HOME\scoop\apps\openssl\current\bin\openssl.exe" version`. PowerShell
does not replace the `cmd.exe` form `%USERPROFILE%`. In Git Bash, write the
Scoop path as `"$HOME/scoop/apps/openssl/current/bin/openssl.exe"`.
`scripts/setup/check-tools.ps1` of the repository prints the path that
qualifies. The Scoop path was not measured (D99).

## PowerShell 7 forms

Make each test of `openssl-tests.md` with these changes:

1. Put the `openssl s_client` command in `Start-ThreadJob { $null | ... }`.
   `$null |` closes the input of `openssl`, the same as `</dev/null`.
2. Keep `2>&1`, and put it in the braces. For test D, write `2>$null` in
   place of `2>/dev/null`.
3. After the braces, write the text `T` below. It replaces `timeout 30`.
   Write it in full in each command:
   `| ForEach-Object { (Wait-Job $_ -Timeout 30), (Stop-Job $_ -PassThru) | Select-Object -Last 1 | Receive-Job -Wait -AutoRemoveJob }`.
4. Replace `grep -e 'A' -e 'B'` with `Select-String -Raw -Pattern 'A','B'`.
5. Write each command on one line. Remove the `\` at the end of a line of
   `openssl-tests.md`. PowerShell does not join lines with `\`.

`Wait-Job -Timeout 30` waits for 30 seconds at most. It does not stop the
job. `Stop-Job` stops the job and the `openssl` process of the job. Then
`Receive-Job -Wait -AutoRemoveJob` prints the output and removes the job. Do
not use `Wait-Job -Timeout 30 | Receive-Job` alone: after the time limit, the
`openssl` process continues in the session of the agent (D100).

Test B in PowerShell 7 is one command:

```powershell
Start-ThreadJob { $null | openssl s_client -connect HOST:443 -servername HOST -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1 2>&1 } | ForEach-Object { (Wait-Job $_ -Timeout 30), (Stop-Job $_ -PassThru) | Select-Object -Last 1 | Receive-Job -Wait -AutoRemoveJob } | Select-String -Raw -Pattern 'Negotiated TLS1.3 group','Peer Temp Key','Cipher is','Protocol','alert','closed','error','errno'
```

Test D in PowerShell 7 is one command:

```powershell
Start-ThreadJob { $null | openssl s_client -connect HOST:443 -servername HOST 2>$null } | ForEach-Object { (Wait-Job $_ -Timeout 30), (Stop-Job $_ -PassThru) | Select-Object -Last 1 | Receive-Job -Wait -AutoRemoveJob } | openssl x509 -noout -text | Select-String -Raw -Pattern 'Signature Algorithm','Public Key Algorithm'
```

Obey these rules:

1. A form is one pipeline with no `;`. Rule 10 of `SKILL.md` permits it.
2. When the time limit ends first, the form prints only the lines that
   `openssl` wrote before the limit, or nothing. No line `New, ..., Cipher is
   ...` with a cipher name means that the test did not complete. A host that
   does not answer can also end the test before the limit: on Windows, the
   TCP connect failed after 21 seconds, and the form printed nothing (D100).
   Write "timeout or no answer" as the error line when the form prints no
   `Cipher is` line, and write the seconds that the form took.
3. Read the output with the rules of `openssl-tests.md`. The lines are the
   same as on Linux.
4. For DNS, use `Resolve-DnsName -Name HOST` in place of `dig +short HOST`.
5. Keep the `jq` filters of the other files. `jq.exe` reads a PowerShell
   pipe, and a filter in single quotes works as written (D99). Do not replace
   a filter with `ConvertFrom-Json`: some filters keep secrets out of the
   output. If `jq` is not installed, do not run a command that needs a
   filter. Write that command in "Not checked".
6. A command of another file can read an environment variable in the POSIX
   form, for example `$ACCOUNT_ID` or `$CLOUDFLARE_API_TOKEN` in
   `cloudflare.md`. In PowerShell, write `$env:ACCOUNT_ID`. PowerShell
   replaces `$ACCOUNT_ID` with nothing when no PowerShell variable has that
   name. The `curl` text `--variable %CLOUDFLARE_API_TOKEN` stays as it is:
   `curl` reads that variable from the environment.
7. The form with `Stop-Job` was measured with PowerShell 7.5 on Linux and
   with PowerShell 7.6.10 on Windows Server 2025 (D100). The form with
   `Wait-Job -Timeout` alone leaves the `openssl` process and the job in the
   session on Windows too (D100).

## Evidence

This file uses D99 and D100 of `evidence.md`.
