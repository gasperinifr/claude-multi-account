#!/usr/bin/env bash
# install.sh - non-interactive installer for claude-multi-account (Linux, bash/zsh).
# The multi-account-setup skill builds the command line from the conversation.
#
# Full install (declarative: profiles.conf becomes exactly these lines):
#   install.sh --profile 'name|dir|browser|browser_profile_dir' ... \
#              [--seed-from NAME] [--shared-memory SOURCE_NAME] [--shells bash,zsh] \
#              [--manual FILE] [--dry-run]
#   dir: "default" (the existing ~/.claude), "new" (~/claude-profiles/<name>) or a path.
# Manage an existing install (one of):
#   --add LINE | --remove NAME | --rename OLD=NEW | --set-browser 'name|browser|dir'
#   (--seed-from / --shared-memory / --dry-run also apply)
#
# Prints one JSON line: {"ok":true,...} or {"ok":false,"error":"..."} (exit 1).
# Never touches credentials, .claude.json, transcripts or anything outside
# ~/claude-profiles, the shell rc files it was told about, and backups of them.

set -u
ROOT="$HOME/claude-profiles"
BIN="$ROOT/_bin"
CONF="$ROOT/profiles.conf"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESERVED=" default agents attach auth auto-mode doctor gateway import install logs mcp plugin plugins purge respawn rm setup-token stop kill ultrareview update upgrade config migrate-installer "
BROWSERS=" chrome brave edge chromium "

j() { local s=${1//\\/\\\\}; s=${s//\"/\\\"}; printf '"%s"' "$s"; }
jarr() { local first=1 x; printf '['; for x in "$@"; do [ $first -eq 1 ] || printf ','; first=0; j "$x"; done; printf ']'; }
die() { printf '{"ok":false,"error":%s}\n' "$(j "$1")"; exit 1; }

profile_args=(); seed=""; shared=""; shells=""; manual=""; dry=0; op=""; op_arg=""
while [ $# -gt 0 ]; do
    case "$1" in
        --profile) profile_args+=("${2:-}"); shift 2 ;;
        --seed-from) seed="${2:-}"; shift 2 ;;
        --shared-memory) shared="${2:-}"; shift 2 ;;
        --shells) shells="${2:-}"; shift 2 ;;
        --manual) manual="${2:-}"; shift 2 ;;
        --dry-run) dry=1; shift ;;
        --add|--remove|--rename|--set-browser)
            [ -z "$op" ] || die "only one of --add/--remove/--rename/--set-browser at a time"
            op="${1#--}"; op_arg="${2:-}"; shift 2 ;;
        *) die "unknown argument: $1" ;;
    esac
done
[ ${#profile_args[@]} -gt 0 ] && [ -n "$op" ] && die "--profile cannot be combined with --$op"
[ ${#profile_args[@]} -gt 0 ] || [ -n "$op" ] || die "nothing to do: pass --profile lines or a manage option"

expand() { case "$1" in default) echo "$HOME/.claude" ;; "~/"*) echo "$HOME/${1#\~/}" ;; *) echo "$1" ;; esac; }
field() { printf '%s\n' "$1" | cut -d'|' -f"$2"; }

# ---- build the new list of conf lines ---------------------------------------
lines=()
normalize() { # LINE -> canonical conf line (dir "new" resolved)
    local n d b p
    n=$(field "$1" 1); d=$(field "$1" 2); b=$(field "$1" 3); p=$(field "$1" 4)
    [ "$d" = new ] && d="~/claude-profiles/$n"
    printf '%s|%s|%s|%s' "$n" "$d" "$b" "$p"
}

if [ -n "$op" ]; then
    [ -f "$CONF" ] || die "no existing install ($CONF missing); run a full install with --profile first"
    while IFS= read -r l; do lines+=("$l"); done < <(grep -v '^[[:space:]]*#' "$CONF" | grep '|')
fi
renamed_from=""; renamed_to=""; move_folder=0
case "$op" in
    "") for l in "${profile_args[@]}"; do lines+=("$(normalize "$l")"); done ;;
    add) lines+=("$(normalize "$op_arg")") ;;
    remove)
        new=(); found=0
        for l in "${lines[@]}"; do if [ "$(field "$l" 1)" = "$op_arg" ]; then found=1; else new+=("$l"); fi; done
        [ $found -eq 1 ] || die "profile '$op_arg' does not exist"
        lines=("${new[@]}") ;;
    rename)
        renamed_from="${op_arg%%=*}"; renamed_to="${op_arg#*=}"
        new=(); found=0
        for l in "${lines[@]}"; do
            if [ "$(field "$l" 1)" = "$renamed_from" ]; then
                found=1; d=$(field "$l" 2)
                if [ "$(expand "$d")" = "$ROOT/$renamed_from" ]; then d="~/claude-profiles/$renamed_to"; move_folder=1; fi
                l="$renamed_to|$d|$(field "$l" 3)|$(field "$l" 4)"
            fi
            new+=("$l")
        done
        [ $found -eq 1 ] || die "profile '$renamed_from' does not exist"
        lines=("${new[@]}") ;;
    set-browser)
        n=$(field "$op_arg" 1); new=(); found=0
        for l in "${lines[@]}"; do
            if [ "$(field "$l" 1)" = "$n" ]; then found=1; l="$n|$(field "$l" 2)|$(field "$op_arg" 2)|$(field "$op_arg" 3)"; fi
            new+=("$l")
        done
        [ $found -eq 1 ] || die "profile '$n' does not exist"
        lines=("${new[@]}") ;;
esac

# ---- validate ---------------------------------------------------------------
[ ${#lines[@]} -gt 0 ] || die "at least one profile is required"
seen_names=" "; seen_browsers=" "; defaults=0
for l in "${lines[@]}"; do
    n=$(field "$l" 1); d=$(field "$l" 2); b=$(field "$l" 3); p=$(field "$l" 4)
    [[ "$n" =~ ^[a-z0-9][a-z0-9-]{0,23}$ ]] || die "invalid profile name '$n' (use lowercase letters, digits and '-', up to 24 chars)"
    case "$RESERVED" in *" $n "*) die "'$n' is reserved (it is a claude subcommand)";; esac
    case "$seen_names" in *" $n "*) die "profile name '$n' used twice";; esac
    seen_names="$seen_names$n "
    [ -n "$d" ] || die "profile '$n' has no config dir"
    [ "$d" = default ] && defaults=$((defaults + 1))
    if [ -n "$b$p" ]; then
        [ -n "$b" ] && [ -n "$p" ] || die "profile '$n': browser and browser profile folder go together"
        case "$BROWSERS" in *" $b "*) ;; *) die "profile '$n': unknown browser '$b' (chrome, brave, edge, chromium)";; esac
        case "$seen_browsers" in *" $b|$p "*) die "browser profile '$p' of $b is linked to two accounts; each account needs its own browser profile";; esac
        seen_browsers="$seen_browsers$b|$p "
    fi
done
[ $defaults -le 1 ] || die "only one profile can use the default ~/.claude"
dir_of() { local l; for l in "${lines[@]}"; do [ "$(field "$l" 1)" = "$1" ] && { expand "$(field "$l" 2)"; return 0; }; done; return 1; }
[ -z "$seed" ] || dir_of "$seed" > /dev/null || die "--seed-from: no profile '$seed'"
[ -z "$shared" ] || dir_of "$shared" > /dev/null || die "--shared-memory: no profile '$shared'"
[ -z "$manual" ] || [ -f "$manual" ] || die "--manual: file not found: $manual"
if [ $move_folder -eq 1 ] && [ -e "$ROOT/$renamed_to" ]; then die "folder $ROOT/$renamed_to already exists"; fi

backup() { # <file> -> prints backup path; copies the content even when the file is a symlink
    local b="$1.bak-claude-multi-account-$(date +%Y%m%d%H%M%S)" i=2 base
    base="$b"
    while [ -e "$b" ]; do b="$base-$i"; i=$((i + 1)); done
    cp -L "$1" "$b" && echo "$b"
}
block_state() { # <file> -> none | ok | broken
    local b e
    b=$(grep -c '^# BEGIN claude-multi-account' "$1" 2>/dev/null); e=$(grep -c '^# END claude-multi-account' "$1" 2>/dev/null)
    if [ "${b:-0}" -eq 0 ] && [ "${e:-0}" -eq 0 ]; then echo none
    elif [ "$b" -eq "$e" ]; then echo ok
    else echo broken; fi
}
strip_block() { awk '/^# BEGIN claude-multi-account/{skip=1; next} /^# END claude-multi-account/{skip=0; next} !skip' "$1"; }

if [ -z "$op" ] && [ -z "$shells" ]; then
    [ -f "$HOME/.bashrc" ] && shells="bash"
    [ -f "$HOME/.zshrc" ] && shells="${shells:+$shells,}zsh"
    [ -n "$shells" ] || shells=bash
fi
IFS=',' read -r -a shell_list <<< "$shells"
rc_list=()
for s in "${shell_list[@]}"; do
    case "$s" in bash) rc="$HOME/.bashrc" ;; zsh) rc="$HOME/.zshrc" ;; "") continue ;; *) die "unsupported shell '$s'" ;; esac
    [ "$(block_state "$rc")" = broken ] && die "$rc has a '# BEGIN claude-multi-account' line without its matching '# END' (or the reverse); fix it by hand first"
    rc_list+=("$rc")
done

if [ $dry -eq 1 ]; then
    printf '{"ok":true,"dry_run":true,"profiles":%s}\n' "$(jarr "${lines[@]}")"
    exit 0
fi

# ---- apply ------------------------------------------------------------------
created=(); rc_done=(); backups=()
mkdir -p "$BIN" || die "cannot create $BIN"
if [ "$SRC" != "$BIN" ]; then
    for f in claude-profiles.sh install.sh uninstall.sh; do
        [ -f "$SRC/$f" ] && cp "$SRC/$f" "$BIN/$f"
    done
fi

if [ $move_folder -eq 1 ] && [ -d "$ROOT/$renamed_from" ]; then
    mv "$ROOT/$renamed_from" "$ROOT/$renamed_to" || die "could not rename folder"
    # shared-memory links pointing into the old folder follow it
    for l in "${lines[@]}"; do
        for link in "$(expand "$(field "$l" 2)")"/projects/*/memory; do
            [ -L "$link" ] || continue
            t=$(readlink "$link")
            case "$t" in "$ROOT/$renamed_from/"*) ln -sfn "$ROOT/$renamed_to/${t#"$ROOT/$renamed_from/"}" "$link" ;; esac
        done
    done
fi
if [ -n "$renamed_from" ] && [ "$(cat "$ROOT/.last-profile" 2>/dev/null)" = "$renamed_from" ]; then echo "$renamed_to" > "$ROOT/.last-profile"; fi

{
    echo "# claude-multi-account profiles: name|config_dir|browser|browser_profile_dir"
    echo "# config_dir \"default\" = the original ~/.claude. Order = number in the picker."
    printf '%s\n' "${lines[@]}"
} > "$CONF.tmp" && mv "$CONF.tmp" "$CONF" || die "cannot write $CONF"

replace_in_file() { # <file> <from> <to>  (plain text, no regex)
    local c
    c=$(cat "$1"; printf x); c=${c%x}
    c=${c//"$2\""/"$3\""}
    c=${c//"$2/"/"$3/"}
    printf '%s' "$c" > "$1"
}

seed_dir=""; [ -n "$seed" ] && seed_dir=$(dir_of "$seed")
for l in "${lines[@]}"; do
    d=$(field "$l" 2)
    [ "$d" = default ] && continue
    full=$(expand "$d")
    [ -d "$full" ] && continue
    mkdir -p "$full" || die "cannot create $full"
    created+=("$full")
    if [ -n "$seed_dir" ] && [ "$seed_dir" != "$full" ] && [ -d "$seed_dir" ]; then
        for f in settings.json CLAUDE.md keybindings.json "$seed_dir"/statusline*; do
            f="${f##*/}"
            [ -f "$seed_dir/$f" ] && cp -a "$seed_dir/$f" "$full/$f"
        done
        for sub in skills commands agents hooks plugins; do
            [ -d "$seed_dir/$sub" ] && cp -a "$seed_dir/$sub" "$full/"
        done
        [ -f "$full/settings.json" ] && replace_in_file "$full/settings.json" "$seed_dir" "$full"
        if [ -d "$full/plugins" ]; then
            for f in "$full"/plugins/*.json; do [ -f "$f" ] && replace_in_file "$f" "$seed_dir" "$full"; done
        fi
    fi
done

if [ -n "$shared" ]; then
    key=$(printf '%s' "$HOME" | sed 's/[^A-Za-z0-9]/-/g')
    src_mem="$(dir_of "$shared")/projects/$key/memory"
    mkdir -p "$src_mem"
    for l in "${lines[@]}"; do
        [ "$(field "$l" 1)" = "$shared" ] && continue
        t="$(expand "$(field "$l" 2)")/projects/$key/memory"
        mkdir -p "$(dirname "$t")"
        if [ -L "$t" ]; then rm "$t"
        elif [ -d "$t" ]; then mv "$t" "$t.before-link-$(date +%Y%m%d%H%M%S)"
        fi
        ln -s "$src_mem" "$t"
    done
fi

for rc in "${rc_list[@]}"; do
    if [ -f "$rc" ]; then
        b=$(backup "$rc") || die "could not back up $rc"
        backups+=("$b")
        # write through: keeps a symlinked rc (dotfile managers) a symlink
        strip_block "$rc" > "$rc.tmp-cma" && cat "$rc.tmp-cma" > "$rc" && rm -f "$rc.tmp-cma"
    fi
    {
        echo "# BEGIN claude-multi-account"
        echo '[ -f "$HOME/claude-profiles/_bin/claude-profiles.sh" ] && . "$HOME/claude-profiles/_bin/claude-profiles.sh"'
        echo "# END claude-multi-account"
    } >> "$rc"
    rc_done+=("$rc")
done

[ -n "$manual" ] && cp "$manual" "$ROOT/MANUAL.md"

printf '{"ok":true,"profiles":%s,"rc_files":%s,"backups":%s,"created":%s}\n' \
    "$(jarr "${lines[@]}")" "$(jarr "${rc_done[@]}")" "$(jarr "${backups[@]}")" "$(jarr "${created[@]}")"
