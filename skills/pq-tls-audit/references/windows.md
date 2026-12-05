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
   DNS. Ask the user to install `jq`.
2. The shell of the agent is PowerShell 7 (`pwsh`). Use the forms below.
3. The shell is Windows PowerShell 5.1 (`powershell.exe`) or `cmd.exe`. Do not
   use it for the tests. Tell the user to start the agent from PowerShell 7,
   Git Bash or WSL.

Do not use `timeout.exe` of Windows. It waits for a number of seconds. It is
not the `timeout` of GNU coreutils, and it does not limit a command.

## Find OpenSSL

Do the check of `openssl-tests.md` ("Check OpenSSL"). OpenSSL 4.x also
qualifies when it lists `X25519MLKEM768` (D99). If `openssl` is not on the
`PATH`, try these full paths with `version` and `list -tls-groups`:

| Source | Path |
| --- | --- |
| winget `ShiningLight.OpenSSL.Light`, Chocolatey `openssl` | `C:\Program Files\OpenSSL-Win64\bin\openssl.exe` |
| Scoop `openssl` | `%USERPROFILE%\scoop\apps\openssl\current\bin\openssl.exe` |
| Git for Windows 2.56.1(2) | `C:\Program Files\Git\ucrt64\bin\openssl.exe` and `C:\Program Files\Git\usr\bin\openssl.exe` |

In PowerShell, start a full path with `&` and single quotes, for example
`& 'C:\Program Files\OpenSSL-Win64\bin\openssl.exe' version`. Use that form
in place of `openssl` in each test. `scripts/setup/check-tools.ps1` of the
repository prints the path that qualifies.

## PowerShell 7 forms

Make each test of `openssl-tests.md` with these changes:

1. Put the `openssl s_client` command in `Start-ThreadJob { $null | ... }`.
   `$null |` closes the input of `openssl`, the same as `</dev/null`.
2. Keep `2>&1`, and put it in the braces. For test D, write `2>$null` in
   place of `2>/dev/null`.
3. After the braces, write `| Wait-Job -Timeout 30 | Receive-Job`. This
   replaces `timeout 30`.
4. Replace `grep -e 'A' -e 'B'` with `Select-String -Raw -Pattern 'A','B'`.

Test B in PowerShell 7 is one command:

```powershell
Start-ThreadJob { $null | openssl s_client -connect HOST:443 -servername HOST -tls1_3 -groups X25519MLKEM768:SecP256r1MLKEM768:SecP384r1MLKEM1024:MLKEM1024:X25519:secp256r1:secp384r1 2>&1 } | Wait-Job -Timeout 30 | Receive-Job | Select-String -Raw -Pattern 'Negotiated TLS1.3 group','Peer Temp Key','Cipher is','Protocol','alert','closed'
```

Test D in PowerShell 7 is one command:

```powershell
Start-ThreadJob { $null | openssl s_client -connect HOST:443 -servername HOST 2>$null } | Wait-Job -Timeout 30 | Receive-Job | openssl x509 -noout -text | Select-String -Raw -Pattern 'Signature Algorithm','Public Key Algorithm'
```

Obey these rules:

1. A form is one pipeline with no `;`. Rule 10 of `SKILL.md` permits it.
2. When the time limit ends first, `Wait-Job` passes nothing and the form
   prints nothing. The test did not complete. Write "timeout" as the error
   line.
3. Read the output with the rules of `openssl-tests.md`. The lines are the
   same as on Linux.
4. For DNS, use `Resolve-DnsName -Name HOST` in place of `dig +short HOST`.
5. Keep the `jq` filters of the other files. `jq.exe` reads a PowerShell
   pipe, and a filter in single quotes works as written (D99). Do not replace
   a filter with `ConvertFrom-Json`: some filters keep secrets out of the
   output. If `jq` is not installed, do not run a command that needs a
   filter. Write that command in "Not checked".

## Evidence

This file uses D99 of `evidence.md`.
