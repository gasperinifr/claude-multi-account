# Shared helpers for the bash test scripts. Source it; do not run it.
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS="$REPO/skills/multi-account-setup/scripts"
PASS=0; FAIL=0

# new_home: fresh fake HOME with a fake `claude` and fake browsers on PATH
new_home() {
    T_HOME="$(mktemp -d)"
    mkdir -p "$T_HOME/fakebin" "$T_HOME/claude-profiles"
    cat > "$T_HOME/fakebin/claude" <<'C'
#!/bin/sh
echo "DIR=${CLAUDE_CONFIG_DIR-unset} ARGS=$*"
C
    for b in brave-browser google-chrome microsoft-edge chromium; do
        cat > "$T_HOME/fakebin/$b" <<B
#!/bin/sh
for a in "\$@"; do printf '%s\n' "\$a"; done > "\$HOME/browser-args"
B
    done
    chmod +x "$T_HOME"/fakebin/*
}

# run_in <bash|zsh> <commands>: source the runtime in a clean shell without a TTY
run_in() {
    local sh="$1"; shift
    local cmd=". '$SCRIPTS/claude-profiles.sh'; $*"
    if [ "$sh" = zsh ]; then
        env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" ${EXTRA_ENV:-} "$ZSH_BIN" -f -c "$cmd" </dev/null 2>&1
    else
        env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" ${EXTRA_ENV:-} bash --norc --noprofile -c "$cmd" </dev/null 2>&1
    fi
}

check() { # check <desc> <expected-substring> <actual>
    if printf '%s' "$3" | grep -qF -- "$2"; then PASS=$((PASS+1)); else
        FAIL=$((FAIL+1)); printf 'FAIL: %s\n  expected to contain: %s\n  got: %s\n' "$1" "$2" "$3"; fi
}
check_not() {
    if printf '%s' "$3" | grep -qF -- "$2"; then
        FAIL=$((FAIL+1)); printf 'FAIL: %s\n  should not contain: %s\n  got: %s\n' "$1" "$2" "$3"; else PASS=$((PASS+1)); fi
}
finish() { echo "$PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]; }
