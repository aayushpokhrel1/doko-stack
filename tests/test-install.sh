#!/usr/bin/env bash
#
# Runs the real install.sh against a throwaway HOME and a throwaway tools folder, then asserts
# what landed. Clones the real tool repos, so it needs the network.
#
#   bash tests/test-install.sh
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT

export HOME="$SANDBOX/home"
# Keep uv and pipx inside the sandbox too: on Windows they ignore HOME.
export UV_TOOL_DIR="$HOME/.uv-tools" UV_TOOL_BIN_DIR="$HOME/.local/bin"
export PIPX_HOME="$HOME/.pipx" PIPX_BIN_DIR="$HOME/.local/bin"
export PATH="$SANDBOX/fakebin:$HOME/.local/bin:$PATH"
DIR="$SANDBOX/my tools"   # a space, on purpose
mkdir -p "$HOME" "$DIR" "$SANDBOX/fakebin"

# A fake `claude` that only records its arguments, so the plugin step runs without touching a
# real Claude Code install.
cat > "$SANDBOX/fakebin/claude" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$SANDBOX/claude.log"
EOF
chmod +x "$SANDBOX/fakebin/claude"

fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# An existing checkout under a folder name that is not the repo name, with a remote spelled
# differently. The installer must reuse it, not clone a second copy.
git clone -q https://github.com/aayushpokhrel1/delegation-pipeline "$DIR/Delegation Pipeline"
# SSH form, capitalised: how someone who cloned over SSH has it. Its pull fails in the sandbox (no
# key), which must only warn.
git -C "$DIR/Delegation Pipeline" remote set-url origin git@github.com:AayushPokhrel1/Delegation-Pipeline.git
export GIT_SSH_COMMAND="ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null"

for run in 1 2; do
  bash "$ROOT/install.sh" "$DIR" > "$SANDBOX/run$run.log" 2>&1
  code=$?
  check "run $run exits 0" "[ $code -eq 0 ] || { tail -40 '$SANDBOX/run$run.log'; false; }"
done

C="$HOME/.claude"
check "existing checkout reused" "[ ! -e '$DIR/delegation-pipeline' ]"
check "delegate launcher"        "[ -f '$C/bin/delegate' ]"
check "project-scaffold skill"   "[ -e '$C/skills/project-scaffold/SKILL.md' ]"
check "vault-note.py"            "[ -e '$C/bin/vault-note.py' ]"
check "design-pipeline skill"    "[ -e '$C/skills/design-pipeline/SKILL.md' ]"
check "continuation cloned"      "[ -d '$DIR/continuation-pipeline/.git' ]"
# By path, not PATH lookup: a wipboard already installed on this machine must not pass this.
check "wipboard runs"            "'$HOME/.local/bin/wipboard' --help >/dev/null 2>&1"
check "plugins installed"        "grep -q 'plugin install delegation-pipeline' '$SANDBOX/claude.log' && grep -q 'plugin install wipboard@wipboard' '$SANDBOX/claude.log'"
check "summary names full setup" "grep -q 'Full setup' '$SANDBOX/run2.log'"
# delegation-pipeline skips its "install the plugin yourself" lines under CLAUDE_CODE_STACK.
check "no duplicate plugin hint"  "! grep -q 'install the plugin:' '$SANDBOX/run2.log'"

# One broken tool: reported, the rest still run, and the exit code says so.
printf 'bogus https://github.com/aayushpokhrel1/does-not-exist.git\ncontinuation-pipeline https://github.com/aayushpokhrel1/continuation-pipeline.git\n' > "$SANDBOX/tools.txt"
CCS_TOOLS_FILE="$SANDBOX/tools.txt" GIT_TERMINAL_PROMPT=0 bash "$ROOT/install.sh" "$DIR" > "$SANDBOX/bad.log" 2>&1
code=$?
check "a failed tool exits non-zero" "[ $code -ne 0 ]"
check "the failed tool is named"     "grep -q 'FAILED *bogus' '$SANDBOX/bad.log'"
check "the others still ran"         "grep -q 'ok *continuation-pipeline' '$SANDBOX/bad.log'"

# No DIR given: the tools go into tools/ inside the repo. Run from a sandbox copy of the repo so
# this never touches the real checkout's tools/.
mkdir -p "$SANDBOX/stack"
cp "$ROOT/install.sh" "$SANDBOX/stack/"
printf 'continuation-pipeline https://github.com/aayushpokhrel1/continuation-pipeline.git\n' > "$SANDBOX/stack/tools.txt"
bash "$SANDBOX/stack/install.sh" > "$SANDBOX/default.log" 2>&1
check "default DIR is tools/ in the repo" "[ -d '$SANDBOX/stack/tools/continuation-pipeline/.git' ]"

[ "$fails" -eq 0 ] && echo "all checks passed" || { echo "$fails check(s) failed"; exit 1; }
