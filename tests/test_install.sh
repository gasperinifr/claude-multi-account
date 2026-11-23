#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

inst() { env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" bash "$SCRIPTS/install.sh" "$@"; }
uninst() { env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" bash "$SCRIPTS/uninstall.sh" "$@"; }
R() { echo "$T_HOME/claude-profiles"; }
blocks() { grep -c '# BEGIN claude-multi-account' "$T_HOME/.bashrc"; }
nbackups() { ls "$T_HOME"/.bashrc.bak-claude-multi-account-* 2>/dev/null | wc -l | tr -d ' '; }

new_home; rmdir "$T_HOME/claude-profiles"
echo '# my bashrc' > "$T_HOME/.bashrc"
mkdir -p "$T_HOME/.claude/skills/s" "$T_HOME/.claude/projects/p"
cat > "$T_HOME/.claude/settings.json" <<J
{"statusLine": {"command": "node $T_HOME/.claude/statusline.mjs"}, "x": "$T_HOME/.claude.json"}
J
echo skill > "$T_HOME/.claude/skills/s/SKILL.md"
echo secret > "$T_HOME/.claude/.credentials.json"
echo '{}' > "$T_HOME/.claude/projects/p/a.jsonl"

ARGS=(--profile 'pessoal|default|brave|Default' --profile 'trabalho|new|brave|Profile 1' --seed-from pessoal --shells bash)
out=$(inst "${ARGS[@]}")
check "clean install ok" '"ok":true' "$out"
conf=$(grep -v '^#' "$(R)/profiles.conf")
check "conf default line" "pessoal|default|brave|Default" "$conf"
check "conf new line" "trabalho|~/claude-profiles/trabalho|brave|Profile 1" "$conf"
check "runtime copied" "yes" "$([ -f "$(R)/_bin/claude-profiles.sh" ] && [ -f "$(R)/_bin/install.sh" ] && echo yes)"
check "one block" "1" "$(blocks)"
check "one backup" "1" "$(nbackups)"
check "original rc content kept" "# my bashrc" "$(cat "$T_HOME/.bashrc")"

W="$(R)/trabalho"
check "settings path rewritten" "node $W/statusline.mjs" "$(cat "$W/settings.json")"
check ".claude.json neighbour untouched" "\"x\": \"$T_HOME/.claude.json\"" "$(cat "$W/settings.json")"
check "skill seeded" "skill" "$(cat "$W/skills/s/SKILL.md" 2>&1)"
check "no credentials copied" "absent" "$([ -e "$W/.credentials.json" ] || echo absent)"
check "no projects copied" "absent" "$([ -e "$W/projects/p" ] || echo absent)"

conf_before=$(cat "$(R)/profiles.conf")
out=$(inst "${ARGS[@]}")
check "rerun ok" '"ok":true' "$out"
check "rerun still one block" "1" "$(blocks)"
check "rerun new backup" "2" "$(nbackups)"
check "rerun same conf" "$conf_before" "$(cat "$(R)/profiles.conf")"

out=$(inst --profile 'Trabalho|new||' --shells bash); check "uppercase name rejected" '"ok":false' "$out"
out=$(inst --profile 'mcp|new||' --shells bash); check "reserved name rejected" '"ok":false' "$out"
out=$(inst --profile 'a|default|brave|Default' --profile 'b|new|brave|Default' --shells bash)
check "same browser profile twice rejected" '"ok":false' "$out"
out=$(inst --profile 'a|default|firefox|x' --shells bash); check "unknown browser rejected" '"ok":false' "$out"
check "rejections left conf alone" "$conf_before" "$(cat "$(R)/profiles.conf")"

out=$(inst "${ARGS[@]}" --shared-memory pessoal)
key=$(printf '%s' "$T_HOME" | sed 's/[^A-Za-z0-9]/-/g')
link="$W/projects/$key/memory"
check "memory is symlink" "yes" "$([ -L "$link" ] && echo yes)"
check "memory points to source" "$T_HOME/.claude/projects/$key/memory" "$(readlink "$link")"

out=$(inst --add 'extra|new||')
check "add ok" '"ok":true' "$out"
check "add appended" "extra|~/claude-profiles/extra||" "$(cat "$(R)/profiles.conf")"
check "add created folder" "yes" "$([ -d "$(R)/extra" ] && echo yes)"
out=$(inst --rename extra=outro)
check "rename ok" '"ok":true' "$out"
check "rename line" "outro|~/claude-profiles/outro||" "$(cat "$(R)/profiles.conf")"
check "rename folder" "yes" "$([ -d "$(R)/outro" ] && [ ! -e "$(R)/extra" ] && echo yes)"
out=$(inst --set-browser 'outro|chrome|Default')
check "set-browser" "outro|~/claude-profiles/outro|chrome|Default" "$(cat "$(R)/profiles.conf")"
out=$(inst --remove outro)
check "remove ok" '"ok":true' "$out"
check_not "remove drops line" "outro|" "$(cat "$(R)/profiles.conf")"
check "remove keeps folder" "yes" "$([ -d "$(R)/outro" ] && echo yes)"

out=$(inst --dry-run --add 'seco|new||')
check "dry run ok" '"ok":true' "$out"
check "dry run writes nothing" "absent" "$([ -d "$(R)/seco" ] || grep -q seco "$(R)/profiles.conf" || echo absent)"

# rename a profile registered with an absolute path inside ~/claude-profiles
out=$(inst --add "abs|$(R)/abs||")
echo marker > "$(R)/abs/marker"
out=$(inst --rename abs=novo)
check "rename abs ok" '"ok":true' "$out"
check "rename abs updates line" "novo|~/claude-profiles/novo||" "$(cat "$(R)/profiles.conf")"
check "rename abs keeps data reachable" "marker" "$(cat "$(R)/novo/marker" 2>&1)"
check "rename abs does not recreate old folder" "absent" "$([ -e "$(R)/abs" ] || echo absent)"
inst --remove novo > /dev/null

# rename the shared-memory source: links follow it
out=$(inst --add 'fonte|new||')
out=$(inst --shared-memory fonte --add 'leitor|new||')
out=$(inst --rename fonte=origem)
check "relinked after source rename" "$(R)/origem/projects/$key/memory" "$(readlink "$(R)/leitor/projects/$key/memory")"
inst --remove leitor > /dev/null; inst --remove origem > /dev/null

out=$(env -i HOME="$T_HOME" PATH="$T_HOME/fakebin:/usr/bin:/bin" bash --norc -c ". \"$(R)/_bin/claude-profiles.sh\"; new-claude-profile terceira chrome 'Profile 9'")
check "new-claude-profile via installed runtime" "terceira|~/claude-profiles/terceira|chrome|Profile 9" "$(cat "$(R)/profiles.conf")"
check "new-claude-profile seeded from first profile" "skill" "$(cat "$(R)/terceira/skills/s/SKILL.md" 2>&1)"

out=$(uninst --shells bash)
check "uninstall ok" '"ok":true' "$out"
check "block removed" "0" "$(blocks)"
check "rc content kept after uninstall" "# my bashrc" "$(cat "$T_HOME/.bashrc")"
check "profiles kept after uninstall" "yes" "$([ -d "$W" ] && [ -f "$(R)/profiles.conf" ] && echo yes)"

# symlinked rc (dotfile managers): backup must be a real copy, the link must survive
new_home; rmdir "$T_HOME/claude-profiles"
mkdir -p "$T_HOME/dotfiles"; echo '# real rc' > "$T_HOME/dotfiles/bashrc"; ln -s "$T_HOME/dotfiles/bashrc" "$T_HOME/.bashrc"
out=$(inst --profile 'a|default||' --shells bash)
bk=$(ls "$T_HOME"/.bashrc.bak-claude-multi-account-* | head -1)
check "backup of symlinked rc is a regular file" "regular" "$([ -f "$bk" ] && [ ! -L "$bk" ] && echo regular)"
check "backup holds the old content" "# real rc" "$(cat "$bk")"
check "rc symlink kept" "link" "$([ -L "$T_HOME/.bashrc" ] && echo link)"

# BEGIN without END: refuse instead of cutting the rest of the file
new_home; rmdir "$T_HOME/claude-profiles"
printf '# BEGIN claude-multi-account\nold line\necho important_after\n' > "$T_HOME/.bashrc"
before=$(cat "$T_HOME/.bashrc")
out=$(inst --profile 'a|default||' --shells bash)
check "unterminated block refused" '"ok":false' "$out"
check "unterminated block: rc untouched" "$before" "$(cat "$T_HOME/.bashrc")"
out=$(uninst --shells bash)
check "uninstall refuses unterminated block" "important_after" "$(cat "$T_HOME/.bashrc")"
finish
