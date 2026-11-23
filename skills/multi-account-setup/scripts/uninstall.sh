#!/usr/bin/env bash
# uninstall.sh - remove the claude-multi-account block from shell rc files.
# Keeps ~/claude-profiles (logins, history) and ~/.claude untouched.
#   uninstall.sh [--shells bash,zsh]
set -u
shells="bash,zsh"
[ "${1:-}" = "--shells" ] && shells="${2:-$shells}"

j() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "$s"; }
jarr() { local first=1 x; printf '['; for x in "$@"; do [ $first -eq 1 ] || printf ','; first=0; j "$x"; done; printf ']'; }

cleaned=(); backups=()
IFS=',' read -r -a list <<< "$shells"
for s in "${list[@]}"; do
    case "$s" in bash) rc="$HOME/.bashrc" ;; zsh) rc="$HOME/.zshrc" ;; *) continue ;; esac
    [ -f "$rc" ] && grep -q '^# BEGIN claude-multi-account' "$rc" || continue
    if [ "$(grep -c '^# BEGIN claude-multi-account' "$rc")" -ne "$(grep -c '^# END claude-multi-account' "$rc")" ]; then
        printf '{"ok":false,"error":%s}\n' "$(j "$rc has a BEGIN line without its matching END; fix it by hand first")"; exit 1
    fi
    b="$rc.bak-claude-multi-account-$(date +%Y%m%d%H%M%S)"
    [ -e "$b" ] && b="$b-u"
    cp -L "$rc" "$b" || { printf '{"ok":false,"error":%s}\n' "$(j "could not back up $rc")"; exit 1; }
    backups+=("$b")
    awk '/^# BEGIN claude-multi-account/{skip=1; next} /^# END claude-multi-account/{skip=0; next} !skip' "$rc" > "$rc.tmp-cma" \
        && cat "$rc.tmp-cma" > "$rc" && rm -f "$rc.tmp-cma"
    cleaned+=("$rc")
done
printf '{"ok":true,"cleaned":%s,"backups":%s,"kept":%s}\n' \
    "$(jarr "${cleaned[@]}")" "$(jarr "${backups[@]}")" "$(jarr "$HOME/claude-profiles" "$HOME/.claude")"
