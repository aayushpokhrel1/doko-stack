#!/usr/bin/env bash
#
# Installs the safe core of every tool in tools.txt (Linux, macOS, Git Bash).
#
#   ./install.sh [DIR]
#
# DIR is where the tools live, default: tools/ inside this repo (gitignored), so one folder holds
# the whole stack and deleting it removes the lot. Each tool is found there
# by its git remote (or cloned), pulled, and installed by ITS OWN installer: nothing here copies a
# tool's code or install logic. Nothing here makes a system change either (no sudo, sshd,
# Tailscale, WSL); those stay in each tool's full setup, which the summary names.
set -u

# Tells a tool's own installer it runs under this one, so it can skip steps this script does
# next (delegation-pipeline's "now install the plugin" lines).
export DOKO_STACK=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR="${1:-$ROOT/tools}"
TOOLS_FILE="${CCS_TOOLS_FILE:-$ROOT/tools.txt}"

have() { command -v "$1" >/dev/null 2>&1; }
warn() { printf ' warning: %s\n' "$*"; }

# Remotes are compared as lowercase "owner/repo", because the same repo is spelled several ways:
# https or SSH (git@github.com:owner/repo), with or without .git or a trailing /, any case.
# The tools moved from aayushpokhrel1 to enamelvault on 2026-12-16; checkouts cloned before then
# keep the old owner in their remote, so both owners compare equal or they would be cloned twice.
norm() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's#/*$##' -e 's#\.git$##' -e 's#:#/#g' |
    awk -F/ '{ print $(NF-1) "/" $NF }' | sed 's#^aayushpokhrel1/#enamelvault/#'
}

# Print the checkout in $1 whose origin is $2. Matched by remote, not folder name: local folder
# names differ from repo names ("Delegation Pipeline"), and cloning by name would duplicate them.
find_checkout() {
  want="$(norm "$2")"
  for d in "$1"/*/; do
    [ -e "$d.git" ] || continue
    got="$(git -C "$d" remote get-url origin 2>/dev/null)" || continue
    if [ "$(norm "$got")" = "$want" ]; then printf '%s' "${d%/}"; return 0; fi
  done
  return 1
}

# A plugin that fails to install is a warning, not a failed tool: the tool's own install worked.
plugin() {
  if ! have claude; then
    echo "    claude not on PATH; skipped the plugin. Later: claude plugin marketplace add $1 && claude plugin install $2"
    return 0
  fi
  # Add only when missing: re-adding a registered marketplace fails, and when settings.json
  # registers it from a local folder (a dev checkout) the GitHub add is refused outright.
  # The marketplace name is the repo part of owner/repo.
  if ! claude plugin marketplace list --json 2>/dev/null | grep -q "\"name\": *\"${1##*/}\""; then
    claude plugin marketplace add "$1" || warn "marketplace $1 did not add; run: claude plugin marketplace add $1"
  fi
  claude plugin install "$2" || warn "plugin $2 did not install; run: claude plugin install $2"
}

install_delegation_pipeline() {
  bash "$1/install.sh" || return 1
  plugin enamelvault/delegation-pipeline delegation-pipeline
}

# Sourced in a subshell: the file defines link_or_copy/say/warn, which must not leak into the
# next tool's install.
install_knowledge_pipeline() {
  ( KP_REPO_DIR="$1"; . "$1/scripts/install-scaffold.sh" && install_project_scaffold )
}

install_design_pipeline() { bash "$1/scripts/install.sh"; }

install_wipboard() {
  if have uv; then
    uv tool install wipboard || uv tool upgrade wipboard || return 1
  elif have pipx; then
    pipx install wipboard || return 1
  else
    py=""
    for c in python3 python; do
      # Run it, not just find it: on Windows `python3` is often the Store stub.
      if "$c" -c 'pass' >/dev/null 2>&1; then py="$c"; break; fi
    done
    [ -n "$py" ] || { warn "no uv, pipx or working python; install uv, then re-run"; return 1; }
    "$py" -m pip install --user wipboard || return 1
  fi
  plugin enamelvault/wipboard wipboard@wipboard
}

# Clone only. Its setup installs sshd and Tailscale and needs sudo, so it is named, not run.
install_continuation_pipeline() { :; }

full_setup() {
  case "$1" in
    delegation-pipeline) echo "    a DeepSeek key for the default backend (env DEEPSEEK_API_KEY or ~/.claude/delegate.config.json);"
                         echo "    OmniRoute (npx omniroute) only if you opt into the free backend" ;;
    knowledge-pipeline)  echo "    Graphify, claude-obsidian and the vault: bash \"$2/setup.sh\" (Linux, macOS, WSL)"
                         echo "    or ./setup.ps1 on Windows (needs WSL with metadata on the mount). Then Obsidian: https://obsidian.md" ;;
    design-pipeline)     echo "    nothing if its dependency check above said ok on every line; each MISSING line names where to get that skill" ;;
    wipboard)            echo "    register your folder of repos: wipboard init \"$DIR\". The phone Worker is optional" ;;
    continuation-pipeline) echo "    Tailscale on this machine and your phone, then: \"$2/setup.sh\" (uses sudo)"
                           echo "    or setup.ps1 from an elevated PowerShell. The app-path bridge is optional" ;;
  esac
}

mkdir -p "$DIR" || exit 1
results=""
failed=0
# fd 3, not stdin: git, uv and claude inside the loop would otherwise eat the rest of the list.
while read -r name url <&3; do
  case "$name" in ''|'#'*) continue ;; esac
  printf '\n=== %s\n' "$name"
  fn="install_$(printf '%s' "$name" | tr '-' '_')"
  path=""
  if ! declare -F "$fn" >/dev/null; then
    warn "no installer for $name in install.sh"
  elif path="$(find_checkout "$DIR" "$url")"; then
    echo "    found $path, pulling"
    git -C "$path" pull --ff-only -q || warn "pull failed; installing $path as it is"
  else
    path="$DIR/$name"
    echo "    cloning into $path"
    git clone -q "$url" "$path" || path=""
  fi
  if [ -n "$path" ] && "$fn" "$path"; then
    results="$results$(printf 'ok      %s|%s' "$name" "$path")
"
  else
    failed=1
    results="$results$(printf 'FAILED  %s|%s' "$name" "$path")
"
  fi
done 3< "$TOOLS_FILE"

printf '\n=== Summary\n'
printf '%s' "$results" | while IFS='|' read -r line path; do
  [ -n "$line" ] || continue
  echo "$line"
  [ -n "$path" ] && { echo "  Full setup still needs:"; full_setup "${line##* }" "$path"; }
done
exit "$failed"
