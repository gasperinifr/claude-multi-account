#!/usr/bin/env bash
. "$(dirname "$0")/lib.sh"

detect() { env -i HOME="$T_HOME" PATH="${DPATH:-$T_HOME/fakebin:/usr/bin:/bin}" SHELL=/bin/zsh ${EXTRA_ENV:-} bash "$SCRIPTS/detect.sh"; }
q() { printf '%s' "$1" | python3 -c "import json,sys; d=json.load(sys.stdin); print($2)"; }

new_home; rmdir "$T_HOME/claude-profiles"
mkdir -p "$T_HOME/.config/BraveSoftware/Brave-Browser" "$T_HOME/.config/google-chrome" "$T_HOME/.claude"
printf '{"profile":{"info_cache":{"Default":{"name":"Francisco"},"Profile 1":{"name":"Work \\"main\\""}}}}' \
    > "$T_HOME/.config/BraveSoftware/Brave-Browser/Local State"
printf '{"profile":{"info_cache":{"Default":{"name":"Pessoa"}}}}' > "$T_HOME/.config/google-chrome/Local State"
printf '{"oauthAccount": {"emailAddress": "home@x.com"}}' > "$T_HOME/.claude.json"
printf '{}' > "$T_HOME/.claude/.credentials.json"
touch "$T_HOME/.bashrc"
printf 'export CLAUDE_CONFIG_DIR=/opt/cc\n' > "$T_HOME/.zshrc"

out=$(detect)
check "valid json" "ok" "$(q "$out" '"ok"')"
check "two browsers" "['brave', 'chrome']" "$(q "$out" 'sorted(b["id"] for b in d["browsers"])')"
check "brave profile names" "Work \"main\"" "$(q "$out" '[p["name"] for b in d["browsers"] if b["id"]=="brave" for p in b["profiles"] if p["dir"]=="Profile 1"][0]')"
check "install none" "none" "$(q "$out" 'd["install_state"]')"
check "default email" "home@x.com" "$(q "$out" 'd["default_email"]')"
check "shell" "zsh" "$(q "$out" 'd["shell"]')"
check "rc files" "['.bashrc', '.zshrc']" "$(q "$out" 'sorted(f.rsplit("/",1)[1] for f in d["rc_files"])')"
check "global export found" ".zshrc:1" "$(q "$out" 'd["config_dir_exports"]')"
check "claude found" "fakebin/claude" "$(q "$out" 'd["claude_path"]')"

out=$(EXTRA_ENV="CLAUDE_CONFIG_DIR=/tmp/x" detect)
check "config dir env" "/tmp/x" "$(q "$out" 'd["config_dir_env"]')"

mkdir -p "$T_HOME/claude-profiles/x"
check "manual install" "manual" "$(q "$(detect)" 'd["install_state"]')"
printf 'a|default||\n' > "$T_HOME/claude-profiles/profiles.conf"
out=$(detect)
check "skill install" "skill" "$(q "$out" 'd["install_state"]')"
check "profiles listed" "['a|default||']" "$(q "$out" 'd["profiles"]')"

# no python3 on PATH: profiles unknown, output still valid JSON
nopy="$T_HOME/nopy"; mkdir -p "$nopy"
for f in /usr/bin/* /bin/*; do case "${f##*/}" in python*) ;; *) ln -sf "$f" "$nopy/" 2>/dev/null ;; esac; done
out=$(DPATH="$T_HOME/fakebin:$nopy" detect)
check "no python: json still valid" "None" "$(q "$out" 'd["browsers"][0]["profiles"]')"
check "no python flag" "False" "$(q "$out" 'd["python"]')"
finish
