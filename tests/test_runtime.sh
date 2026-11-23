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

    out=$(run_in $sh 'claude trabalho mcp add -s user x')
    check "$sh: -s after a subcommand is left alone" "ARGS=mcp add -s user x" "$out"
    out=$(run_in $sh 'claude trabalho -p x -- -s')
    check "$sh: -s after -- is left alone" "ARGS=-p x -- -s" "$out"

    # an alias from an old local install, defined above our block
    if [ "$sh" = zsh ]; then
        out=$(env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" "$ZSH_BIN" -f -c "alias claude=/nonexistent/claude
. '$SCRIPTS/claude-profiles.sh'
claude trabalho -p oi
whence -w ccb" </dev/null 2>&1)
    else
        out=$(env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" bash --norc --noprofile -c "shopt -s expand_aliases
alias claude=/nonexistent/claude
. '$SCRIPTS/claude-profiles.sh'
claude trabalho -p oi
type -t ccb" </dev/null 2>&1)
    fi
    check "$sh: pre-existing alias does not hijack the wrapper" "DIR=$W ARGS=-p oi" "$out"
    check "$sh: functions still load with an alias present" "function" "$out"

    # claude only in ~/.claude/local (old local installer), not on PATH
    mkdir -p "$T_HOME/.claude/local"; mv "$T_HOME/fakebin/claude" "$T_HOME/.claude/local/claude"
    out=$(run_in $sh 'claude trabalho -p oi')
    check "$sh: falls back to ~/.claude/local/claude" "DIR=$W ARGS=-p oi" "$out"
    mv "$T_HOME/.claude/local/claude" "$T_HOME/fakebin/claude"
done
finish
