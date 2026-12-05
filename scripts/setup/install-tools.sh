#!/bin/sh
# Install the tools that pq-tls-audit uses. It prints the plan first.
# Usage: install-tools.sh [--dry-run] [--yes] [--with-cloud-cli] [--help]
#   --dry-run         print the plan and exit; change nothing
#   --yes             run the plan. Without --yes the script prints the plan and changes nothing.
#                     When the user is not root, the script uses sudo for the package commands.
#   --with-cloud-cli  also install gcloud and aws where an automatic way exists
# The script never replaces the system OpenSSL. When the OS package is older than 3.5,
# it offers a container fallback (alpine:3.22 with OpenSSL 3.5 or later) and writes a
# wrapper script for it. The script does not install curl: only the Cloudflare API calls need it.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib.sh
. "$here/lib.sh"
pq_enable_pipefail

dry=0
yes=0
cloud=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=1 ;;
    --yes) yes=1 ;;
    --with-cloud-cli) cloud=1 ;;
    -h | --help)
      sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

FALLBACK_IMAGE=alpine:3.22
LOCAL_IMAGE=pq-tls-audit-openssl:3.5

# ---- 1. Detect the OS ----
os=unknown
pm=none
if [ "$(uname -s)" = Darwin ]; then
  os=macos
  pm=brew
elif [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  id_like=$(. /etc/os-release && echo "${ID:-} ${ID_LIKE:-}")
  # shellcheck disable=SC1091
  os_name=$(. /etc/os-release && echo "${PRETTY_NAME:-${ID:-unknown}}")
  case " $id_like " in
    *" alpine "*) os=alpine; pm=apk ;;
    *" debian "* | *" ubuntu "*) os=debian; pm=apt ;;
    *" fedora "* | *" rhel "* | *" centos "*) os="fedora or RHEL family"; pm=dnf ;;
  esac
  [ "$os" = unknown ] || os="$os ($os_name)"
fi
echo "OS: $os; package manager: $pm"
if [ "$pm" = none ]; then
  echo "This script has no package manager for this OS. Install the tools by hand." >&2
  echo "Run scripts/setup/check-tools.sh to see what is missing." >&2
  exit 1
fi
pm_bin=$pm
[ "$pm" = apt ] && pm_bin=apt-get
if ! pq_has "$pm_bin"; then
  echo "The program $pm_bin is not installed, so this script cannot install packages." >&2
  [ "$pm" = brew ] && echo "Install Homebrew (https://brew.sh), or install the tools by hand." >&2
  echo "Run scripts/setup/check-tools.sh to see what is missing." >&2
  exit 1
fi

# ---- 2. Find what is missing ----
need=""   # package names
notes=""  # lines to print in the plan
add_pkg() { need="$need $*"; }

ssl_ok=0
if pq_find_openssl >/dev/null; then ssl_ok=1; fi
ssl_present=0
pq_has openssl && ssl_present=1

pq_timeout_bin >/dev/null || case $pm in
  apt | dnf) add_pkg coreutils ;;
  apk) add_pkg coreutils ;;
  brew) add_pkg coreutils ;;
esac
pq_has jq || add_pkg jq
if ! pq_has dig && ! pq_has host; then
  case $pm in
    apt) add_pkg bind9-dnsutils ;;
    apk) add_pkg bind-tools ;;
    dnf) add_pkg bind-utils ;;
    brew) add_pkg bind ;;
  esac
fi
case $pm in apt) pq_has update-ca-certificates || add_pkg ca-certificates ;; esac

# candidate_version: print the OpenSSL version that the package manager would install, or nothing.
candidate_version() {
  case $pm in
    apt) apt-cache policy openssl 2>/dev/null | sed -n 's/^ *Candidate: *\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -n 1 ;;
    apk) apk policy openssl 2>/dev/null | sed -n 's/^ *\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)-r.*/\1/p' | head -n 1 ;;
    dnf) dnf -q repoquery --latest-limit=1 --qf '%{version}' openssl 2>/dev/null | head -n 1 ;;
    brew)
      # openssl@3 on Homebrew is 3.5 or later. Read the version when brew gives it.
      _bv=$(brew info --json=v2 openssl@3 2>/dev/null | sed -n 's/.*"stable": *"\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)".*/\1/p' | head -n 1)
      echo "${_bv:-3.5.0}"
      ;;
  esac
}

ssl_pkg=openssl
[ "$pm" = brew ] && ssl_pkg=openssl@3
ssl_action=none   # none | install | fallback | recheck
# refresh_cmd: the command that reads the package lists again. dnf reads them by itself.
refresh_cmd=""
case $pm in
  apt) refresh_cmd="apt-get update" ;;
  apk) refresh_cmd="apk update" ;;
esac
if [ "$ssl_ok" -eq 1 ]; then
  notes="$notes
OpenSSL: found and qualifies, no change."
else
  cand=$(candidate_version || true)
  if [ -n "$cand" ] && ! pq_version_ge "$cand" 3 5; then
    ssl_action=fallback
    notes="$notes
OpenSSL: the OS package is $cand, older than 3.5. The script does not replace the system OpenSSL. See the container fallback below."
  elif [ "$ssl_present" -eq 1 ]; then
    # An older OpenSSL is installed and the repository has no version we can confirm.
    if [ -z "$cand" ] && [ -n "$refresh_cmd" ]; then
      # The package lists can be empty, for example in a fresh container. The plan stage changes
      # nothing, so the script reads the lists again only when it runs the plan.
      ssl_action=recheck
      notes="$notes
OpenSSL: an older OpenSSL is installed. The repository version is not known, because the package lists can be empty. With --yes, the script runs \"$refresh_cmd\" and reads the version again. If the repository has OpenSSL 3.5 or later, the package manager updates the openssl package. If not, the script keeps the system OpenSSL and uses the container fallback below."
    elif [ -z "$cand" ]; then
      ssl_action=fallback
      notes="$notes
OpenSSL: an older OpenSSL is installed and the repository version is unknown. The script does not replace the system OpenSSL. See the container fallback below."
    else
      ssl_action=install
      add_pkg "$ssl_pkg"
      if [ "$pm" = brew ]; then
        notes="$notes
OpenSSL: Homebrew has openssl@3 $cand. Homebrew installs it in its own directory and does not put it on the PATH. The openssl of macOS stays. scripts/setup/check-tools.sh prints the path to use."
      else
        notes="$notes
OpenSSL: the repository has $cand. The package manager updates the openssl package."
      fi
    fi
  else
    ssl_action=install
    add_pkg "$ssl_pkg"
    if [ -n "$cand" ]; then
      notes="$notes
OpenSSL: not installed. The package manager installs it (candidate: $cand). The script checks the version afterwards."
    else
      notes="$notes
OpenSSL: not installed. The package manager installs it. The repository version is not known before the install, because the package lists can be empty. The script checks the version afterwards."
    fi
  fi
fi

# ---- 3. Build the commands ----
# build_cmds: set cmds from need. lists_fresh=1 means that "apt-get update" ran already.
# With ssl_action=recheck, the plan has its own "apt-get update" line, so this one is not needed.
lists_fresh=0
build_cmds() {
  need=$(echo "$need" | xargs -n1 2>/dev/null | sort -u | xargs 2>/dev/null || true)
  cmds=""
  [ -n "$need" ] || return 0
  case $pm in
    apt)
      cmds="apt-get install -y --no-install-recommends $need"
      if [ "$lists_fresh" -eq 0 ] && [ "$ssl_action" != recheck ]; then
        cmds="apt-get update
$cmds"
      fi
      ;;
    apk) cmds="apk add --no-cache $need" ;;
    dnf) cmds="dnf install -y --setopt=install_weak_deps=False $need" ;;
    brew) cmds="brew install $need" ;;
  esac
}
build_cmds

# Homebrew: "brew install" does not upgrade an openssl@3 that is installed but too old.
if [ "$pm" = brew ]; then
  case " $need " in
    *" openssl@3 "*)
      if [ -n "$(brew list --versions openssl@3 2>/dev/null)" ]; then
        rest=$(printf '%s\n' "$need" | tr ' ' '\n' | grep -v '^openssl@3$' | xargs || true)
        cmds=""
        if [ -n "$rest" ]; then cmds="brew install $rest"; fi
        cmds="${cmds:+$cmds
}brew upgrade openssl@3"
      fi
      ;;
  esac
fi

# Cloud CLI
cloud_cmds=""
cloud_hint=""
if ! pq_has gcloud; then
  cloud_hint="$cloud_hint
gcloud is missing. Official install guide: https://cloud.google.com/sdk/docs/install"
  [ "$cloud" -eq 1 ] && [ "$pm" = brew ] && cloud_cmds="$cloud_cmds
brew install --cask gcloud-cli"
fi
if ! pq_has aws; then
  cloud_hint="$cloud_hint
aws is missing. Official install guide: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
  if [ "$cloud" -eq 1 ]; then
    case $pm in
      brew) cloud_cmds="$cloud_cmds
brew install awscli" ;;
      apk) cloud_cmds="$cloud_cmds
apk add --no-cache aws-cli" ;;
    esac
  fi
fi

sudo_prefix=""
needs_root=0
case $pm in apt | apk | dnf) needs_root=1 ;; esac
if [ "$needs_root" -eq 1 ] && [ "$(id -u)" -ne 0 ]; then
  sudo_prefix="sudo "
fi

# ---- 4. Print the plan ----
echo
echo "PLAN"
if [ -n "$notes" ]; then printf '%s\n' "$notes" | sed '/^$/d'; fi
if [ -n "$cmds" ] || [ -n "$cloud_cmds" ] || [ "$ssl_action" = recheck ]; then
  echo "Commands${sudo_prefix:+ (user is not root, so each line starts with sudo)}:"
  [ "$ssl_action" = recheck ] && echo "  $sudo_prefix$refresh_cmd"
  [ -n "$cmds" ] && printf '%s\n' "$cmds" | sed "s|^|  $sudo_prefix|"
  [ -n "$cloud_cmds" ] && printf '%s\n' "$cloud_cmds" | sed '/^$/d' | sed "s|^|  $sudo_prefix|"
else
  echo "No package to install."
fi
if [ -n "$cloud_hint" ]; then
  printf '%s\n' "$cloud_hint" | sed '/^$/d'
  if [ "$cloud" -eq 0 ]; then
    echo "The script installs no cloud CLI unless you give --with-cloud-cli."
  elif [ -z "$cloud_cmds" ]; then
    echo "No automatic install for the cloud CLI on this OS. Use the guides above."
  fi
fi
if [ "$ssl_action" = fallback ] || [ "$ssl_action" = recheck ]; then
  echo "Container fallback for OpenSSL: image $FALLBACK_IMAGE, local image $LOCAL_IMAGE."
  if [ "$ssl_action" = recheck ]; then
    echo "  The script uses it only when the repository has no OpenSSL 3.5 or later."
  fi
  if pq_has docker; then
    echo "  docker is present. With --yes the script builds $LOCAL_IMAGE, prints its version and writes a wrapper script."
  else
    echo "  docker is missing. Install docker with the guide of your OS, then run this script again."
  fi
fi

if [ "$dry" -eq 1 ]; then
  echo
  echo "Dry run: nothing was changed."
  exit 0
fi

# ---- 5. Run the plan ----
# pkg_work: 1 when the plan has a command of the package manager. work: 1 when the plan changes the host.
pkg_work=0
if [ -n "$cmds" ] || [ -n "$cloud_cmds" ] || [ "$ssl_action" = recheck ]; then pkg_work=1; fi
work=$pkg_work
[ "$ssl_action" = fallback ] && work=1
if [ "$work" -eq 1 ] && [ "$yes" -ne 1 ]; then
  echo
  echo "No command ran. Run this script again with --yes to run the plan."
  if [ -n "$sudo_prefix" ] && [ "$pkg_work" -eq 1 ]; then
    echo "You are not root. With --yes the script uses sudo for the package commands."
    echo "You can also run the commands above yourself."
  fi
  exit 0
fi
if [ -n "$sudo_prefix" ] && [ "$pkg_work" -eq 1 ]; then
  pq_has sudo || { echo "sudo is not installed. Run the commands above as root." >&2; exit 1; }
fi

run_lines() {
  # run_lines "<newline separated commands>"
  printf '%s\n' "$1" | sed '/^$/d' | while IFS= read -r cmd; do
    echo "+ $sudo_prefix$cmd"
    # </dev/null: a command that reads stdin must not read the next lines of the plan.
    # shellcheck disable=SC2086
    $sudo_prefix sh -c "$cmd" </dev/null
  done
}
if [ "$ssl_action" = recheck ]; then
  run_lines "$refresh_cmd"
  lists_fresh=1
  cand=$(candidate_version || true)
  if [ -n "$cand" ] && pq_version_ge "$cand" 3 5; then
    echo "The repository has OpenSSL $cand. The package manager updates the openssl package."
    ssl_action=install
    add_pkg "$ssl_pkg"
  else
    echo "The repository has no OpenSSL 3.5 or later (version found: ${cand:-none}). The script keeps the system OpenSSL and uses the container fallback."
    ssl_action=fallback
  fi
  build_cmds
fi
if [ -n "$cmds" ]; then run_lines "$cmds"; fi
if [ -n "$cloud_cmds" ]; then run_lines "$cloud_cmds"; fi

# ---- 6. Check the result ----
echo
if [ "$ssl_action" = install ] && ! pq_find_openssl >/dev/null; then
  echo "The installed OpenSSL is too old. The script keeps it and switches to the container fallback."
  ssl_action=fallback
fi

if [ "$ssl_action" = fallback ]; then
  if ! pq_has docker; then
    echo "OpenSSL 3.5 or later is not available and docker is missing." >&2
    echo "Install docker, or install OpenSSL 3.5 from another source, then run this script again." >&2
    exit 1
  fi
  echo "Build the local image $LOCAL_IMAGE from $FALLBACK_IMAGE"
  printf 'FROM %s\nRUN apk add --no-cache openssl\nENTRYPOINT ["openssl"]\n' "$FALLBACK_IMAGE" \
    | docker build -q -t "$LOCAL_IMAGE" - >/dev/null
  ver=$(docker run --rm "$LOCAL_IMAGE" version)
  groups=no
  docker run --rm "$LOCAL_IMAGE" list -tls-groups | grep -q X25519MLKEM768 && groups=yes
  echo "Container OpenSSL: $ver; X25519MLKEM768 listed: $groups"
  # A wrapper script, not a shell function: "timeout 30 openssl ..." and "sh -c" start a program
  # from a file, and they do not see a shell function.
  wrap_dir=${XDG_DATA_HOME:-$HOME/.local/share}/pq-tls-audit/bin
  wrapper=$wrap_dir/openssl
  mkdir -p "$wrap_dir"
  printf '#!/bin/sh\n# Made by pq-tls-audit install-tools.sh. Runs OpenSSL in the container image %s.\n# --init: without it, openssl is process 1 of the container and does not stop on the signal of "timeout".\nexec docker run --rm -i --init --network host %s "$@"\n' \
    "$LOCAL_IMAGE" "$LOCAL_IMAGE" > "$wrapper"
  chmod 755 "$wrapper"
  PQ_OPENSSL=$wrapper
  export PQ_OPENSSL
  cat <<FN

The wrapper script $wrapper runs the container OpenSSL.
The system OpenSSL stays as it is. To use the wrapper:

  - In the tests of the skill, write the full path $wrapper in place of "openssl"
    (openssl-tests.md, "Check OpenSSL", step 4). Tell the agent this path.
  - For the scripts of this repository: export PQ_OPENSSL=$wrapper

Limits:
  - The wrapper cannot read files outside the container. Tests A to D read only the
    network, so they work. The local server part of selftest.sh does not work with it.
  - Each call starts a container. A permission allowlist must permit this path.
  - The container uses the network of the host. With a rootless docker daemon it
    cannot reach 127.0.0.1 of the host.

For a one-shot check without the local image:

  docker run --rm $FALLBACK_IMAGE sh -c 'apk add -q openssl && openssl version'
FN
fi

echo
echo "Result:"
sh "$here/check-tools.sh"
