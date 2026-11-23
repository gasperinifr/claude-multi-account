#!/usr/bin/env bash
# Runtime tests, run in bash and (if ZSH_BIN is set) zsh.
. "$(dirname "$0")/lib.sh"

shells="bash"; [ -n "$ZSH_BIN" ] && shells="bash zsh"

setup() {
    new_home
    cat > "$T_HOME/claude-profiles/profiles.conf" <<C
# name|config_dir|browser|browser_profile_dir
pessoal|default|brave|Default
trabalho|~/claude-profiles/trabalho|brave|Profile 1
semnav|~/claude-profiles/semnav||
C
    mkdir -p "$T_HOME/claude-profiles/trabalho" "$T_HOME/.claude"
}

for sh in $shells; do
    setup
    W="$T_HOME/claude-profiles/trabalho"

    out=$(run_in $sh 'claude trabalho -p oi')
    check "$sh: name selects dir" "DIR=$W ARGS=-p oi" "$out"

    out=$(EXTRA_ENV="CLAUDE_CONFIG_DIR=/elsewhere" run_in $sh 'claude 1 x')
    check "$sh: default profile unsets CLAUDE_CONFIG_DIR" "DIR=unset ARGS=x" "$out"

    echo trabalho > "$T_HOME/claude-profiles/.last-profile"
    out=$(run_in $sh 'claude mcp list')
    check "$sh: non-profile first arg passes through, last profile used without TTY" "DIR=$W ARGS=mcp list" "$out"

    out=$(run_in $sh 'claude naoexiste')
    check "$sh: unknown word is an argument" "ARGS=naoexiste" "$out"

    out=$(run_in $sh 'claude trabalho -s')
    check "$sh: -s expands" "ARGS=--dangerously-skip-permissions" "$out"

    echo pessoal > "$T_HOME/claude-profiles/.last-profile"
    out=$(run_in $sh 'ccp trabalho >/dev/null; claude')
    check "$sh: ccp pins profile" "DIR=$W ARGS=" "$out"

    printf '{"oauthAccount": {"emailAddress": "home@x.com"}}' > "$T_HOME/.claude.json"
    printf '{}' > "$T_HOME/.claude/.credentials.json"
    printf '{\n  "oauthAccount": {\n    "emailAddress": "work@x.com"\n  }\n}' > "$W/.claude.json"
    printf '{}' > "$W/.credentials.json"
    out=$(run_in $sh 'ccl')
    check "$sh: ccl shows default email" "home@x.com" "$out"
    check "$sh: ccl shows work email" "work@x.com" "$out"
    check "$sh: ccl marks not logged in" "(not logged in)" "$out"

    out=$(run_in $sh 'ccb trabalho; i=0; while [ ! -s "$HOME/browser-args" ] && [ $i -lt 20 ]; do sleep 0.1; i=$((i+1)); done; cat "$HOME/browser-args"')
    check "$sh: ccb passes profile dir with space intact" "--profile-directory=Profile 1" "$out"
    check "$sh: ccb opens claude.ai" "https://claude.ai/" "$out"

    out=$(run_in $sh 'ccb semnav; echo rc=$?')
    check "$sh: ccb without browser fails" "rc=1" "$out"

    out=$(run_in $sh 'claude 9; echo rc=$?')
    check "$sh: number out of range is an argument" "ARGS=9" "$out"
done
finish
