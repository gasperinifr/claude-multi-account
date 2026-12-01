# claude-multi-account Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Claude Code skill (installable from GitHub) that sets up several Claude accounts living side by side on one machine, on Linux and Windows.

**Architecture:** Fixed, tested scripts (runtime, detector, installer, uninstaller) in bash/zsh and PowerShell, inside the skill folder; SKILL.md runs the conversation and calls the installer with flags. A `profiles.conf` registry is the single source of truth read by both runtimes.

**Tech Stack:** bash ≥4 / zsh ≥5 (one file compatible with both), PowerShell 5.1 and 7, batch (cmd shims), optional python3 in the detector. Tests: bash/pwsh scripts with a fake `HOME` and a fake `claude` on PATH.

**Spec:** `docs/superpowers/specs/2026-11-23-claude-multi-account-design.md`

## Global Constraints

- Profile for the existing account = `default` = `CLAUDE_CONFIG_DIR` **unset** (never `CLAUDE_CONFIG_DIR=~/.claude`).
- Registry: `~/claude-profiles/profiles.conf`, lines `name|config_dir|browser|browser_profile_dir`, `#` = comment, order = number in the picker. `config_dir` ∈ `default` | path (`~/` expanded to `$HOME/`).
- `browser` ∈ `chrome|brave|edge|chromium|` (empty = none).
- Valid name: `^[a-z0-9][a-z0-9-]{0,23}$`, and not one of: `default agents attach auth auto-mode doctor gateway import install logs mcp plugin plugins purge respawn rm setup-token stop kill ultrareview update upgrade config migrate-installer`.
- Two profiles never share the same non-empty `browser|browser_profile_dir` pair (the installer rejects it).
- Block in shell files between `# BEGIN claude-multi-account` and `# END claude-multi-account`; backup `<file>.bak-claude-multi-account-<YYYYMMDDHHMMSS>` before any edit.
- Never copy or read out: `.credentials.json`, `.claude.json`, `projects/` (except the memory link), `history.jsonl`.
- No change to PATH, execution policy or a global export without the matching explicit flag.
- Commands: `claude`, `ccl`, `ccp`, `ccb`, `ccw`, `ccn`, `new-claude-profile`; `-s` → `--dangerously-skip-permissions`.
- Variables removed by `ccn`: `CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_PID CLAUDECODE`.
- Scripts and the main README in English; the skill talks in the user's language.
- Windows-only parts (user PATH, policy, cmd shims, junction, `wt`) are not tested on real Windows: the README marks them "not yet tested on real Windows".

## Review Focus

1. Browser profile folder name with a space (`Profile 1`): must reach `--profile-directory` intact. Test in Task 1 (`ccb` with `Profile 1`) and Task 4.
2. Re-running the installer with the same flags: one block, one new backup, identical `profiles.conf`. Test in Task 3.
3. First argument that is not a profile (`claude -p "hi"`, `claude mcp list`): passed through unconsumed. Test in Task 1 and 4.
4. `claude` with no TTY and no profile (pipe/script): bash uses the last profile without asking; PowerShell passes through without touching the environment. Test in Task 1 and 4.
5. Seeding a profile whose `settings.json` has an absolute path of the source profile (`/home/u/.claude/statusline.mjs`) next to `~/.claude.json`: rewrite `…/.claude/` but leave `….claude.json` alone. Test in Task 3.

---

### Task 0: Test tools without installing them on the system

- [ ] Extract zsh (`apt-get download zsh zsh-common` + `dpkg -x`) and PowerShell 7 LTS (official GitHub tarball) into a scratch folder; export `ZSH_BIN` and `PWSH_BIN` for the tests.
- [ ] Check: `$ZSH_BIN -fc 'echo $ZSH_VERSION'` and `$PWSH_BIN -NoProfile -c '$PSVersionTable.PSVersion'` print a version.

### Task 1: bash/zsh runtime

**Files:** Create `skills/multi-account-setup/scripts/claude-profiles.sh`; Test `tests/test_runtime.sh`, `tests/lib.sh`.

**Interfaces:**
- Produces: functions `claude ccl ccp ccb ccw ccn new-claude-profile`; internal `_cma_profiles` (prints valid conf lines), `_cma_field <name> <n>`, `_cma_resolve <name|number>` (prints the canonical name, rc≠0 if missing), `_cma_dir <name>` (prints the expanded path or `default`), `_cma_email <name>`, `_cma_activate <name>` (exports/unexports, writes `.last-profile`, sets the title).
- Variables: `CLAUDE_PROFILES_ROOT` (default `$HOME/claude-profiles`), `CLAUDE_PROFILE` (pinned by `ccp`).
- `new-claude-profile <name> [browser] [browser_profile_dir]` calls `"$CLAUDE_PROFILES_ROOT/_bin/install.sh" --add "<name>|new|<browser>|<dir>" --seed-from <active profile or default>`.

- [ ] **Test (fails first)**: `tests/lib.sh` creates a temporary HOME, a fake `claude` that prints `DIR=${CLAUDE_CONFIG_DIR-unset} ARGS=$*`, and a fake `brave-browser` that writes its args to a file. `tests/test_runtime.sh` runs each case in bash and in zsh:
  - conf with `personal|default|brave|Default` and `work|~/claude-profiles/work|brave|Profile 1`
  - `claude work -p hi` → `DIR=$HOME/claude-profiles/work ARGS=-p hi`
  - `claude 1 x` → `DIR=unset ARGS=x` even with `CLAUDE_CONFIG_DIR` exported beforehand
  - `claude mcp list` (last = work, no TTY) → `ARGS=mcp list`, `DIR=…/work`
  - `claude work -s` → `ARGS=--dangerously-skip-permissions`
  - `ccp work; claude` → `DIR=…/work`
  - `ccl` with fake `.claude.json` files (`"emailAddress": "a@x.com"`) and `.credentials.json` → lists `personal` and `work` with e-mails; without credentials → `(not logged in)`
  - `claude nosuchprofile` → passes `nosuchprofile` as an argument (not a profile)
  - `ccb work` → the fake browser received exactly `--profile-directory=Profile 1` and `https://claude.ai/`
  - `ccb` on a profile without a browser → message and rc 1
- [ ] Run `bash tests/test_runtime.sh` → FAIL (file missing).
- [ ] Implement. No `declare -A`, `read -p`, array indexing or `local -n`; prompt with `printf` + `read -r`. Browser executable: chrome→`google-chrome google-chrome-stable`, brave→`brave-browser brave brave-browser-stable`, edge→`microsoft-edge microsoft-edge-stable`, chromium→`chromium chromium-browser`; otherwise `flatpak run` of `com.google.Chrome|com.brave.Browser|com.microsoft.Edge|org.chromium.Chromium` if `flatpak info` succeeds. `ccn` as in the original (x-terminal-emulator, gnome-terminal, konsole, xfce4-terminal, xterm).
- [ ] Run → PASS in bash and zsh.
- [ ] Commit `feat: bash/zsh runtime`.

### Task 2: bash detector

**Files:** Create `skills/multi-account-setup/scripts/detect.sh`; Test `tests/test_detect.sh`.

**Interfaces:** Produces JSON on stdout:
`{"os","shell","rc_files":[...],"claude_path","claude_version","default_dir_exists","default_email","config_dir_env","profiles_root_exists","install_state":"none|skill|manual","profiles":[conf lines],"python":bool,"browsers":[{"id","user_data_dir","local_state","profiles":[{"dir","name"}]|null}]}`

- [ ] **Test:** fake HOME with `~/.config/BraveSoftware/Brave-Browser/Local State` (`{"profile":{"info_cache":{"Default":{"name":"Alice"},"Profile 1":{"name":"Work"}}}}`) and `~/.config/google-chrome/Local State`; asserts (via `python3 -c` on the output): two browsers, `brave` with `Profile 1`→`Work`; `install_state` = `none`; with `~/claude-profiles/x/` and no conf → `manual`; with conf → `skill`; `CLAUDE_CONFIG_DIR=/tmp/x` → `config_dir_env` = `/tmp/x`. Case without python3 (reduced PATH) → `profiles: null` and the output is still valid JSON.
- [ ] FAIL → implement (JSON built with printf, escaping `"`/`\`; profiles read with `python3 -I` when available; native Linux locations, flatpak `~/.var/app/<id>/config/...` and snap `~/snap/chromium/common/chromium`) → PASS.
- [ ] Commit `feat: environment detector (bash)`.

### Task 3: bash installer and uninstaller

**Files:** Create `skills/multi-account-setup/scripts/install.sh`, `uninstall.sh`; Test `tests/test_install.sh`.

**Interfaces:**
- `install.sh --profile 'name|dir|browser|bprof' ... [--seed-from NAME] [--shared-memory SOURCE_NAME] [--shells bash,zsh] [--manual FILE] [--dry-run]`: declarative install; `profiles.conf` becomes exactly the given lines; `dir`=`new` becomes `~/claude-profiles/<name>`.
- Manage: `--add LINE`, `--remove NAME`, `--rename OLD=NEW`, `--set-browser 'name|browser|bprof'` (exclusive with `--profile`).
- Copies `claude-profiles.sh` and `install.sh` into `_bin/`. Final output: one JSON line `{"ok":true,"profiles":[...],"rc_files":[...],"backups":[...],"created":[...]}`; error → `{"ok":false,"error":"..."}` and rc≠0.
- `uninstall.sh [--shells bash,zsh]` removes the blocks (with a backup), deletes no folders, prints where they stayed.

- [ ] **Test:**
  - clean install with `personal|default|brave|Default` and `work|new|brave|Profile 1`, `--seed-from personal --shells bash` → conf with 2 lines (`work|~/claude-profiles/work|brave|Profile 1`), `_bin/claude-profiles.sh` exists, `.bashrc` has 1 block and there is 1 backup
  - seed: `~/.claude/settings.json` with `"command": "node $HOME/.claude/statusline.mjs"` and `"x": "$HOME/.claude.json"`, plus `~/.claude/skills/s/SKILL.md`, `~/.claude/.credentials.json`, `~/.claude/projects/p/a.jsonl` → in `work/`: settings rewritten to `…/claude-profiles/work/statusline.mjs`, `$HOME/.claude.json` untouched, skill copied, **no** credentials and **no** projects
  - identical re-run → 1 block, 2 backups, identical conf
  - invalid name (`Work`, `mcp`) → `ok:false`
  - same `brave|Default` on two profiles → `ok:false`
  - `--shared-memory personal` → `work/projects/<home key>/memory` is a symlink to `~/.claude/projects/<home key>/memory` (key = home path with every non-alphanumeric character replaced by `-`)
  - `--add 'extra|new||'` → conf with 3 lines, folder created; `--rename extra=other` → line and folder renamed; `--remove other` → gone from conf, folder kept
  - `uninstall.sh --shells bash` → block removed, folders intact
- [ ] FAIL → implement → PASS.
- [ ] Commit `feat: bash installer and uninstaller`.

### Task 4: Windows side (PowerShell + cmd)

**Files:** Create `scripts/claude-profiles.ps1`, `detect.ps1`, `install.ps1`, `uninstall.ps1`, `claude.cmd`, `ccl.cmd`, `ccb.cmd`, `ccw.cmd`, `ccn.cmd`, `new-claude-profile.cmd`, `ccp.cmd`, `cma-entry.ps1`; Test `tests/test_windows_side.ps1` (runs in pwsh on Linux).

**Interfaces:**
- Same conf, same function names and semantics as Task 1; `install.ps1` takes the same parameters with PowerShell names (`-Profile <string[]>`, `-SeedFrom`, `-SharedMemory`, `-Manual`, `-Add`, `-Remove`, `-Rename`, `-SetBrowser`, `-AddToPath`, `-SetExecutionPolicy`, `-DryRun`) and the same JSON output.
- Shims: `X.cmd` = `@powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0cma-entry.ps1" X %*`; `cma-entry.ps1` dot-sources the runtime and calls the function `$args[0]` with the rest. `ccp.cmd` = plain batch `set "CLAUDE_PROFILE=%~1"`.
- Real binary: `Get-Command claude -CommandType Application -All` excluding `_bin`.
- Non-interactive `claude` (`[Console]::IsInputRedirected`), no explicit profile and no `CLAUDE_PROFILE` → passes through without changing the environment.
- `$onWindows = $IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop'`; Windows-only branches guarded by it.
- PowerShell profiles: `<MyDocuments>\PowerShell\profile.ps1` and `<MyDocuments>\WindowsPowerShell\profile.ps1` (Windows); `~/.config/powershell/profile.ps1` outside Windows (tests only).
- `claude.cmd` installed only with `-AddToPath` and when the real `claude` is on the user PATH; `Unblock-File` on the copied scripts.
- Windows browsers: exe under `ProgramFiles`, `ProgramFiles(x86)`, `LOCALAPPDATA` + `Google\Chrome\Application\chrome.exe` | `BraveSoftware\Brave-Browser\Application\brave.exe` | `Microsoft\Edge\Application\msedge.exe` | `Chromium\Application\chrome.exe`; data under `LOCALAPPDATA\<same vendor>\User Data`.
- Shared memory on Windows: `New-Item -ItemType Junction`.

- [ ] **Test** (pwsh, fake HOME, fake `claude` as a script on PATH): the same cases as Task 1 (including `Profile 1` and the non-interactive passthrough), the detector with a fake `Local State`, clean install + re-run + seed + invalid name + duplicate browser profile, and parity: the conf written by `install.ps1` is byte-identical to the one from `install.sh` for the same inputs.
- [ ] FAIL → implement → PASS in pwsh 7.
- [ ] Commit `feat: windows side (powershell + cmd shims)`.

### Task 5: Skill, plugin and documentation

**Files:** Create `skills/multi-account-setup/SKILL.md`, `skills/multi-account-setup/reference/troubleshooting.md`, `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `README.md`, `README.pt-BR.md`, `LICENSE`, `tests/run_all.sh`.

- [ ] SKILL.md: frontmatter (`name: multi-account-setup`, description with triggers); the 9-step flow from the spec; how to call the scripts on each OS (`bash <dir>/scripts/x.sh`; on Windows `powershell -NoProfile -ExecutionPolicy Bypass -File <dir>\scripts\x.ps1`, including when the shell tool is Git Bash); show the browser profile's display name; validations; what only the user can do; the cross-reading warning; manage mode; never delete a folder on `--remove` without confirmation; write MANUAL.md in the conversation's language and pass it with `--manual`.
- [ ] troubleshooting.md: the cases from the original README, generalized (not logged in, wrong account, browser not found, child session, skill missing in the other account, undo).
- [ ] Manifests in the format of an existing marketplace (plugin `source: "./"`).
- [ ] READMEs: what it is, install (`/plugin marketplace add <owner>/claude-multi-account`, `/plugin install multi-account-setup@claude-multi-account`, or copy the folder), what changes on the PC, uninstall, limits (macOS, Git Bash, Desktop Code tab only, Windows not yet tested on a real machine).
- [ ] `tests/run_all.sh` runs the bash tests (in bash and zsh) and pwsh; checks the SKILL.md frontmatter and the manifests' JSON.
- [ ] Run `bash tests/run_all.sh` → all PASS.
- [ ] Commit `feat: skill, plugin manifests and docs`.

### Task 6: Final review

- [ ] A fresh reviewer (subagent) reads spec + plan + the whole branch; fix what is real; `bash tests/run_all.sh` green; commit.
