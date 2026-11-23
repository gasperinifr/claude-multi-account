#!/usr/bin/env bash
# detect.sh - describe this machine for the multi-account-setup skill.
# Prints one JSON object on stdout. Read-only: changes nothing.

ROOT="$HOME/claude-profiles"

j() { # JSON string
    local s=${1//\\/\\\\}
    s=${s//\"/\\\"}
    s=${s//$'\t'/\\t}
    printf '"%s"' "$s"
}
jb() { if "$@"; then printf true; else printf false; fi; }
jarr() { # items as JSON string array
    local first=1 x
    printf '['
    for x in "$@"; do
        [ $first -eq 1 ] || printf ','
        first=0
        j "$x"
    done
    printf ']'
}

os=linux
grep -qi microsoft /proc/version 2>/dev/null && os=wsl

rc_files=()
for f in .bashrc .zshrc; do [ -f "$HOME/$f" ] && rc_files+=("$HOME/$f"); done

# CLAUDE_CONFIG_DIR exported by hand outside our own block
exports=()
for f in "${rc_files[@]}" "$HOME/.profile" "$HOME/.bash_profile" "$HOME/.zprofile" "$HOME/.zshenv"; do
    [ -f "$f" ] || continue
    while IFS= read -r hit; do exports+=("$f:$hit"); done < <(
        awk '/# BEGIN claude-multi-account/{skip=1} /# END claude-multi-account/{skip=0; next}
             !skip && /^[^#]*CLAUDE_CONFIG_DIR=/ {print NR}' "$f")
done

claude_path=$(command -v claude 2>/dev/null)
claude_version=""
[ -n "$claude_path" ] && claude_version=$("$claude_path" --version 2>/dev/null | head -1)

default_email=""
if [ -f "$HOME/.claude/.credentials.json" ]; then
    default_email=$(grep -o '"emailAddress"[[:space:]]*:[[:space:]]*"[^"]*"' "$HOME/.claude.json" 2>/dev/null \
        | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
fi

install_state=none
profiles=()
if [ -f "$ROOT/profiles.conf" ]; then
    install_state=skill
    while IFS= read -r line; do profiles+=("$line"); done < <(grep -v '^[[:space:]]*#' "$ROOT/profiles.conf" | grep '|')
elif [ -d "$ROOT" ]; then
    install_state=manual
fi

has_python=false
command -v python3 > /dev/null 2>&1 && has_python=true

browser_entry() { # <id> <candidate user-data dirs...>
    local id="$1" d ls profiles=null
    shift
    for d in "$@"; do
        ls="$d/Local State"
        [ -f "$ls" ] || continue
        if [ "$has_python" = true ]; then
            profiles=$(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
cache = d.get("profile", {}).get("info_cache", {})
print(json.dumps([{"dir": k, "name": v.get("name", "")} for k, v in cache.items()]))' "$ls" 2>/dev/null) || profiles=null
            [ -n "$profiles" ] || profiles=null
        fi
        printf '{"id":%s,"user_data_dir":%s,"local_state":%s,"profiles":%s}' "$(j "$id")" "$(j "$d")" "$(j "$ls")" "$profiles"
        return 0
    done
    return 1
}

C="$HOME/.config"; V="$HOME/.var/app"
browsers=()
e=$(browser_entry chrome "$C/google-chrome" "$V/com.google.Chrome/config/google-chrome") && browsers+=("$e")
e=$(browser_entry brave "$C/BraveSoftware/Brave-Browser" "$V/com.brave.Browser/config/BraveSoftware/Brave-Browser") && browsers+=("$e")
e=$(browser_entry edge "$C/microsoft-edge" "$V/com.microsoft.Edge/config/microsoft-edge") && browsers+=("$e")
e=$(browser_entry chromium "$C/chromium" "$V/org.chromium.Chromium/config/chromium" "$HOME/snap/chromium/common/chromium") && browsers+=("$e")

printf '{'
printf '"os":%s,' "$(j "$os")"
printf '"shell":%s,' "$(j "$(basename "${SHELL:-}")")"
printf '"rc_files":%s,' "$(jarr "${rc_files[@]}")"
printf '"config_dir_env":%s,' "$(j "${CLAUDE_CONFIG_DIR:-}")"
printf '"config_dir_exports":%s,' "$(jarr "${exports[@]}")"
printf '"claude_path":%s,' "$(j "$claude_path")"
printf '"claude_version":%s,' "$(j "$claude_version")"
printf '"default_dir_exists":%s,' "$(jb test -d "$HOME/.claude")"
printf '"default_email":%s,' "$(j "$default_email")"
printf '"profiles_root_exists":%s,' "$(jb test -d "$ROOT")"
printf '"install_state":%s,' "$(j "$install_state")"
printf '"profiles":%s,' "$(jarr "${profiles[@]}")"
printf '"python":%s,' "$has_python"
printf '"browsers":['
first=1
for e in "${browsers[@]}"; do [ $first -eq 1 ] || printf ','; first=0; printf '%s' "$e"; done
printf ']}\n'
