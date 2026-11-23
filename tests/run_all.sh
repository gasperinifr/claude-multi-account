#!/usr/bin/env bash
# Runs every test. Optional: ZSH_BIN and PWSH_BIN point at zsh / pwsh when not on PATH.
cd "$(dirname "$0")/.."
: "${ZSH_BIN:=$(command -v zsh)}"
: "${PWSH_BIN:=$(command -v pwsh)}"
export ZSH_BIN
rc=0
run() { echo "== $*"; "$@" || rc=1; }
run bash tests/test_runtime.sh
run bash tests/test_detect.sh
run bash tests/test_install.sh
if [ -n "$PWSH_BIN" ]; then run "$PWSH_BIN" -NoProfile -File tests/test_windows_side.ps1
else echo "== pwsh not found: PowerShell tests skipped"; rc=1; fi
[ -n "$ZSH_BIN" ] || { echo "== zsh not found: runtime ran in bash only"; rc=1; }
for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json; do
    python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f" || { echo "invalid JSON: $f"; rc=1; }
done
head -1 skills/multi-account-setup/SKILL.md | grep -qx -- '---' && grep -q '^name: multi-account-setup$' skills/multi-account-setup/SKILL.md \
    || { echo "SKILL.md frontmatter broken"; rc=1; }
if command -v claude > /dev/null; then run claude plugin validate .; fi
[ $rc -eq 0 ] && echo "ALL GREEN" || echo "SOMETHING FAILED"
exit $rc
