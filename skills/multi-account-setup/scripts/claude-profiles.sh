# claude-profiles.sh - several Claude Code accounts side by side (bash and zsh).
# Installed by the multi-account-setup skill; sourced from ~/.bashrc / ~/.zshrc.
#
#   claude [profile] [args]   open Claude Code in that account (no profile: picker)
#   claude work -s            -s = --dangerously-skip-permissions
#   ccp [profile]             pin a profile for this terminal
#   ccl                       list profiles and the account logged in on each
#   ccb [profile]             open the browser profile linked to that account
#   ccw [profile] [args]      browser + Claude Code (--chrome) together
#   ccn [profile]             new clean terminal window (no inherited session vars)
#   new-claude-profile <name> [browser] [browser_profile_dir]
#
# Registry: $CLAUDE_PROFILES_ROOT/profiles.conf, one line per profile:
#   name|config_dir|browser|browser_profile_dir
# config_dir "default" = the original ~/.claude (CLAUDE_CONFIG_DIR left unset).
#
# Written to run unchanged in bash and zsh: no associative arrays, no array
# indexing, no `read -p`, no reliance on word splitting.

CLAUDE_PROFILES_ROOT="${CLAUDE_PROFILES_ROOT:-$HOME/claude-profiles}"

_cma_profiles() {
    [ -f "$CLAUDE_PROFILES_ROOT/profiles.conf" ] || return 0
    grep -v '^[[:space:]]*#' "$CLAUDE_PROFILES_ROOT/profiles.conf" | grep '|'
}

_cma_field() { # <name> <field number>
    _cma_profiles | awk -F'|' -v n="$1" -v f="$2" '$1 == n { print $f; exit }'
}

_cma_resolve() { # <name|number> -> canonical name
    local want="$1" hit=""
    [ -n "$want" ] || return 1
    hit=$(_cma_profiles | awk -F'|' -v w="$want" '$1 == w { print $1; exit }')
    if [ -z "$hit" ]; then
        case "$want" in
            *[!0-9]*) ;;
            *) hit=$(_cma_profiles | awk -F'|' -v n="$want" 'NR == n { print $1; exit }') ;;
        esac
    fi
    [ -n "$hit" ] || return 1
    printf '%s\n' "$hit"
}

_cma_dir() { # <name> -> expanded config dir, or "default"
    local d
    d=$(_cma_field "$1" 2)
    case "$d" in
        default) echo default ;;
        "~/"*) echo "$HOME/${d#\~/}" ;;
        *) echo "$d" ;;
    esac
}

_cma_email() { # <name>
    local d cred json email
    d=$(_cma_dir "$1")
    if [ "$d" = default ]; then
        cred="$HOME/.claude/.credentials.json"; json="$HOME/.claude.json"
    else
        cred="$d/.credentials.json"; json="$d/.claude.json"
    fi
    if [ ! -f "$cred" ]; then echo "(not logged in)"; return; fi
    email=$(grep -o '"emailAddress"[[:space:]]*:[[:space:]]*"[^"]*"' "$json" 2>/dev/null \
        | head -1 | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/')
    echo "${email:-(logged in, account unknown)}"
}

_cma_last() {
    local last
    last=$(cat "$CLAUDE_PROFILES_ROOT/.last-profile" 2>/dev/null)
    _cma_resolve "$last" 2>/dev/null || _cma_profiles | head -1 | cut -d'|' -f1
}

_cma_select() { # prints the chosen profile name
    local count def ans hit try
    count=$(_cma_profiles | wc -l | tr -d ' ')
    if [ "$count" -eq 0 ]; then
        echo "No profiles in $CLAUDE_PROFILES_ROOT/profiles.conf" >&2
        return 1
    fi
    def=$(_cma_last)
    # one profile, or no terminal (pipe, script, cron): no question
    if [ "$count" -eq 1 ] || [ ! -t 0 ]; then
        echo "$def"
        return 0
    fi
    for try in 1 2 3; do
        ccl >&2
        printf '  Profile (Enter = %s): ' "$def" >&2
        read -r ans
        [ -z "$ans" ] && ans="$def"
        if hit=$(_cma_resolve "$ans"); then
            echo "$hit"
            return 0
        fi
        echo "  No profile '$ans'." >&2
    done
    return 1
}

_cma_activate() { # <name>; meant to run inside a subshell
    local d
    d=$(_cma_dir "$1")
    if [ "$d" = default ]; then
        unset CLAUDE_CONFIG_DIR
    else
        export CLAUDE_CONFIG_DIR="$d"
    fi
    echo "$1" > "$CLAUDE_PROFILES_ROOT/.last-profile" 2>/dev/null
    [ -t 1 ] && printf '\033]0;Claude [%s] - %s\007' "$1" "$(_cma_email "$1")"
}

ccl() {
    local i=0 name rest mark
    echo
    echo "  Claude Code profiles"
    _cma_profiles | while IFS='|' read -r name rest; do
        i=$((i + 1))
        mark=" "
        [ "$name" = "$CLAUDE_PROFILE" ] && mark="*"
        printf '   %s [%d] %-14s %s\n' "$mark" "$i" "$name" "$(_cma_email "$name")"
    done
    echo
}

ccp() {
    local p
    if [ -n "$1" ]; then
        if ! p=$(_cma_resolve "$1"); then
            echo "Profile '$1' not found."
            ccl
            return 1
        fi
    else
        p=$(_cma_select) || return 1
    fi
    export CLAUDE_PROFILE="$p"
    echo "$p" > "$CLAUDE_PROFILES_ROOT/.last-profile" 2>/dev/null
    [ -t 1 ] && printf '\033]0;Claude [%s]\007' "$p"
    echo "  profile pinned in this terminal: $p -> $(_cma_email "$p")"
}

_cma_real_claude() { # the real binary: first `claude` on PATH, else the old local install
    local d
    printf '%s\n' "$PATH" | tr ':' '\n' | while IFS= read -r d; do
        [ -n "$d" ] && [ -x "$d/claude" ] && [ ! -d "$d/claude" ] && { echo "$d/claude"; return 0; }
    done | head -1 | grep . && return 0
    [ -x "$HOME/.claude/local/claude" ] && { echo "$HOME/.claude/local/claude"; return 0; }
    return 1
}

# An `alias claude=...` (old local installer) would shadow the function; drop it.
unalias claude 2> /dev/null

function claude {
    local p="" a real rewrite=0 seen_dd=0
    local -a args
    args=()
    if [ $# -gt 0 ]; then
        case "$1" in
            -*) ;;
            *) if p=$(_cma_resolve "$1"); then shift; else p=""; fi ;;
        esac
    fi
    if [ -z "$p" ] && [ -n "$CLAUDE_PROFILE" ]; then
        p=$(_cma_resolve "$CLAUDE_PROFILE") || p=""
    fi
    if [ -z "$p" ]; then
        p=$(_cma_select) || return 1
    fi
    if ! real=$(_cma_real_claude); then
        echo "Claude Code (claude) not found on PATH." >&2
        return 1
    fi
    # -s = --dangerously-skip-permissions, only among the session's own options:
    # not after a subcommand (`mcp add -s user`) and not after `--`.
    case "${1:-}" in -*) rewrite=1 ;; esac
    for a in "$@"; do
        [ "$a" = "--" ] && seen_dd=1
        [ $rewrite -eq 1 ] && [ $seen_dd -eq 0 ] && [ "$a" = "-s" ] && a="--dangerously-skip-permissions"
        args+=("$a")
    done
    echo "  [$p] $(_cma_email "$p")" >&2
    # subshell: the account choice never leaks into the calling terminal
    ( _cma_activate "$p"; "$real" "${args[@]}" )
}

_cma_first_cmd() {
    local c
    for c in "$@"; do
        command -v "$c" > /dev/null 2>&1 && { echo "$c"; return 0; }
    done
    return 1
}

_cma_launch_browser() { # <browser id> <profile folder>
    local exe="" fp=""
    case "$1" in
        chrome)   exe=$(_cma_first_cmd google-chrome google-chrome-stable); fp=com.google.Chrome ;;
        brave)    exe=$(_cma_first_cmd brave-browser brave brave-browser-stable); fp=com.brave.Browser ;;
        edge)     exe=$(_cma_first_cmd microsoft-edge microsoft-edge-stable); fp=com.microsoft.Edge ;;
        chromium) exe=$(_cma_first_cmd chromium chromium-browser); fp=org.chromium.Chromium ;;
        *) echo "Unknown browser '$1'." >&2; return 1 ;;
    esac
    if [ -n "$exe" ]; then
        ( "$exe" "--profile-directory=$2" "https://claude.ai/" > /dev/null 2>&1 & )
        return 0
    fi
    if command -v flatpak > /dev/null 2>&1 && flatpak info "$fp" > /dev/null 2>&1; then
        ( flatpak run "$fp" "--profile-directory=$2" "https://claude.ai/" > /dev/null 2>&1 & )
        return 0
    fi
    echo "Browser '$1' not found." >&2
    return 1
}

ccb() {
    local p b d
    p=$(_cma_resolve "${1:-${CLAUDE_PROFILE:-$(_cma_last)}}") || { echo "Profile '$1' not found."; return 1; }
    b=$(_cma_field "$p" 3)
    d=$(_cma_field "$p" 4)
    if [ -z "$b" ] || [ -z "$d" ]; then
        echo "Profile '$p' has no browser profile linked. Run the setup skill again to link one."
        return 1
    fi
    _cma_launch_browser "$b" "$d" || return 1
    echo "Opened $b (browser profile folder '$d') for Claude profile '$p'."
}

ccw() {
    local p
    if [ -n "$1" ] && p=$(_cma_resolve "$1"); then
        shift
    else
        p="${CLAUDE_PROFILE:-}"
        [ -n "$p" ] || p=$(_cma_select) || return 1
    fi
    ccb "$p" || return 1
    sleep 1.5
    claude "$p" --chrome "$@"
}

ccn() { # new terminal window without the vars a Claude Code session leaves behind
    local p="$1" inner term
    inner="unset CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_PID CLAUDECODE CLAUDE_CONFIG_DIR; . '$CLAUDE_PROFILES_ROOT/_bin/claude-profiles.sh'; claude $p; exec \"\${SHELL:-bash}\" -i"
    for term in x-terminal-emulator gnome-terminal konsole xfce4-terminal xterm; do
        command -v "$term" > /dev/null 2>&1 || continue
        case "$term" in
            gnome-terminal) "$term" -- bash -c "$inner" ;;
            *) "$term" -e bash -c "$inner" ;;
        esac
        echo "  new clean window opened${p:+ for profile '$p'}"
        return 0
    done
    echo "No terminal emulator found (gnome-terminal, konsole, xfce4-terminal, xterm...)."
    return 1
}

new-claude-profile() { # <name> [browser] [browser_profile_dir]
    if [ -z "$1" ]; then
        echo "Usage: new-claude-profile <name> [chrome|brave|edge|chromium] [browser profile folder]"
        return 1
    fi
    bash "$CLAUDE_PROFILES_ROOT/_bin/install.sh" --add "$1|new|${2:-}|${3:-}" \
        --seed-from "$(_cma_profiles | head -1 | cut -d'|' -f1)"
}
