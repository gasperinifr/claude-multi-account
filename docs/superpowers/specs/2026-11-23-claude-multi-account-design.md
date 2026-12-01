# claude-multi-account: design

Date: 2026-11-23. Based on the author's hand-made setup in `~/claude-profiles` (a README plus `_bin/claude-profiles.sh`).

## Intent

Any Claude Code user installs a skill from GitHub, and through a conversation it sets up several Claude accounts living side by side on one machine, with no logging in and out. Each account gets its own config folder and terminal commands to open it. Optionally, each account is linked to its own Chrome/Brave/Edge profile for the Claude in Chrome extension.

The original setup works, but it was built by hand for one PC: names, e-mails and Brave folders are hard-coded, and it is bash only. The skill generalizes it.

## Goals

- Work on Linux (bash and zsh) and Windows (PowerShell and cmd).
- The skill guides the user: it detects the environment, asks how many accounts and a name for each, links each account to a browser profile (or none), installs, verifies, and hands over a manual written with the user's own names.
- Resulting commands (same names as the original system):
  - `claude [profile] [args]`: opens Claude Code in that account. Without a profile, a picker with the last used one as default. `-s` becomes `--dangerously-skip-permissions`.
  - `ccl`: lists profiles and the e-mail logged in on each.
  - `ccp [profile]`: pins the profile for the current terminal.
  - `ccb [profile]`: opens the browser in the profile linked to that account, at claude.ai.
  - `ccw [profile]`: opens the account's browser and Claude Code with `--chrome`.
  - `ccn [profile]`: opens a new terminal window without variables inherited from a Claude Code session.
  - `new-claude-profile <name>`: adds another account after installation.
- Running the skill again is safe: it detects the existing install and offers to add an account, rename, change the browser, or uninstall.

## Non-goals

- macOS (credentials live in the Keychain; no way to test). The bash script will probably work there, but it is not promised.
- fish, nushell and other shells.
- Making the Claude Desktop app or IDE extensions switch accounts. Desktop can run the skill; the resulting commands are for the terminal.
- Migrating hand-made setups (like the author's own): if `~/claude-profiles` exists without the skill's registry file, the skill stops and explains.
- Creating browser profiles by script. The skill tells the user to create them in the browser UI and detects again.

## Anti-goals (failure even if it "works")

- Losing the login, history, skills or settings of the account the user already has.
- Touching `.credentials.json` or tokens, or deleting transcripts without an explicit request.
- Editing `.bashrc`/`.zshrc`/the PowerShell profile without a backup, or duplicating the block on every run.
- Changing the execution policy, PATH or any system setting without asking.
- Two accounts linked to the same browser profile (the extension keeps one login per profile; this is the number one cause of "Claude Code can't find my browser").
- Generated code that differs per user (that is why the scripts are fixed and tested).

## Verified technical constraints

- `CLAUDE_CONFIG_DIR` is the official mechanism. When it is set, **everything** goes inside that folder, including `.claude.json` (confirmed on the author's machine). Without it, Claude Code uses `~/.claude/` plus `~/.claude.json`.
- Consequence: the existing account **cannot** become `CLAUDE_CONFIG_DIR=~/.claude`, because Claude Code would then look for `~/.claude/.claude.json` and lose its global state. The default profile means "variable not set".
- The Claude in Chrome extension keeps one login per browser profile; the Claude Code session and the extension must be on the same account.
- The account-to-browser map uses the profile **folder** name (`Default`, `Profile 1`), not the display name. A folder that does not exist makes the browser create a blank profile (a real bug in the original system). Names come from `Local State` → `profile.info_cache`.
- Windows: PowerShell with the `Restricted` policy does not load the profile; `cmd` only sees the wrapper if its folder comes before the real `claude` in the user PATH.

## Approaches considered

1. **Skill plus fixed, tested scripts (chosen).** The repository ships the runtime (bash/zsh, and PowerShell plus cmd shims), an environment and browser detector, and a non-interactive installer. The skill runs the conversation and calls the installer with flags. Same code for everyone; a bug fixed once is fixed for all.
2. Skill with instructions only, Claude writes the scripts on the spot. Adapts to any machine, but every user gets different, untested code. Rejected by the anti-goal.
3. A `curl | bash` / `irm | iex` installer with the skill as a front. Works without Claude, but loses the guidance, which is the point of the request.

The author chose 1, with the decisions below.

## Decisions

**The author's:**
- Audience: any user; they install it from GitHub as a skill and the skill sets everything up.
- Each account's name is chosen during the skill.
- For each account, the user decides whether to link a browser profile; the skill explains that each account needs its own profile (different profiles of the same browser are enough).
- Runs from Claude Code in the terminal or from Claude Desktop, because it changes files and commands on the PC.
- Full scope in v1 (including the optional extras).

**Mine (approved in the list the author confirmed):**
- The current account stays in `~/.claude` as the default profile (no `CLAUDE_CONFIG_DIR`); new accounts go to `~/claude-profiles/<name>`.
- Distribution: the repository is a plugin marketplace (`/plugin marketplace add <owner>/claude-multi-account` plus `/plugin install`) and also works by copying the skill folder into `~/.claude/skills/`.
- Backup before editing any shell file; idempotent; an uninstall path.
- Optional extras: memory shared between accounts; a warning that one account can see the other's conversations (same OS user).

## Architecture

```
claude-multi-account/
├── .claude-plugin/
│   ├── plugin.json
│   └── marketplace.json
├── skills/multi-account-setup/
│   ├── SKILL.md                    the guided conversation
│   ├── reference/troubleshooting.md
│   └── scripts/
│       ├── claude-profiles.sh      bash/zsh runtime (installed into ~/claude-profiles/_bin)
│       ├── claude-profiles.ps1     PowerShell runtime
│       ├── claude.cmd + cc*.cmd    cmd shims (they call the .ps1)
│       ├── detect.sh / detect.ps1  environment + browsers/profiles, JSON output
│       ├── install.sh / install.ps1    non-interactive installer (flags)
│       └── uninstall.sh / uninstall.ps1
├── tests/                          tests with a fake HOME and a fake claude
├── README.md (EN) + README.pt-BR.md
└── LICENSE (MIT)
```

### Profile registry

`~/claude-profiles/profiles.conf`, read by both runtimes. One line per profile, `|` as separator:

```
# name|config_dir|browser|browser_profile_dir
personal|default|brave|Default
work|~/claude-profiles/work|brave|Profile 1
test|~/claude-profiles/test||
```

- `default` = no `CLAUDE_CONFIG_DIR` (the original account in `~/.claude`).
- `browser` ∈ `chrome|brave|edge|chromium|` (empty = no browser).
- Line order = number in the picker.
- Name: `^[a-z0-9][a-z0-9-]{0,23}$`, not colliding with `default` nor starting with `_`.
- `.last-profile` keeps the last one used, as today.

### Runtime (behaviour inherited from the original script, with these changes)

- Reads `profiles.conf` instead of scanning folders.
- `default` profile: `unset CLAUDE_CONFIG_DIR`; e-mail read from `~/.claude.json`. Others: `export CLAUDE_CONFIG_DIR=<dir>`; e-mail from `<dir>/.claude.json` (`oauthAccount.emailAddress`).
- Calls the real binary (`command claude` in bash/zsh; in PowerShell, `Get-Command claude -CommandType Application -All` excluding the `_bin` folder).
- bash/zsh: a single file compatible with both (no `declare -A`, no `read -p`, no array indexing).
- `ccb`: finds the chosen browser's executable (Linux: names on PATH; Windows: default paths under Program Files/LocalAppData) and opens `--profile-directory=<folder> https://claude.ai/`.
- `ccn`: Linux tries `x-terminal-emulator`, `gnome-terminal`, `konsole`, `xfce4-terminal`, `xterm`; Windows uses `wt` if present, otherwise a new PowerShell window. Both remove `CLAUDE_CODE_*`, `CLAUDECODE`, `CLAUDE_PID`.
- Window title shows the profile and e-mail.

### Detector

`detect.sh`/`detect.ps1` print JSON:
- OS, current shell, existing startup files (`.bashrc`, `.zshrc`, `$PROFILE`), location and version of the real `claude`;
- whether `~/.claude` exists and the e-mail logged in there;
- whether `~/claude-profiles` exists and whether it has `profiles.conf` (skill install) or not (manual install → stop);
- Windows: effective execution policy, whether `_bin` is already on the user PATH, and whether the real `claude` is on the user or machine PATH;
- Chromium browsers found and, for each, the `folder → display name` list of profiles (read from `Local State`).

### Installer

Non-interactive; the skill builds the command line from the conversation. Example:

```
install.sh --profile personal=default:brave:Default \
           --profile work=new:brave:"Profile 1" \
           --seed-from default --shared-memory no --shells bash
```

It does, in this order and with nothing destructive:
1. Creates `~/claude-profiles/_bin`, copies the runtime, writes `profiles.conf`.
2. Creates each new profile's folder; with `--seed-from`, copies `settings.json`, `CLAUDE.md`, `skills/`, `commands/`, `agents/`, `hooks/`, `statusline*` and `plugins/` from the source profile, rewriting absolute paths from the source folder to the new one inside `settings.json`. Never copies credentials, `.claude.json`, `projects/` or history.
3. Shared memory (optional): each new profile's `projects/<home key>/memory` folder becomes a link to the default profile's (Linux symlink; Windows junction, which does not need admin). Applies only to conversations opened in the home folder, as in the original system; documented.
4. Shell files: backup `<file>.bak-claude-multi-account-<date>`, then a block between `# BEGIN claude-multi-account` / `# END claude-multi-account` with the `source`/dot-source. If the block already exists, it is replaced.
5. Windows: only if the skill passes `--add-to-path` (the user agreed), prepends `_bin` to the user PATH for the cmd shims; only if it passes `--set-execution-policy` (agreed), applies `RemoteSigned` at `CurrentUser`.
6. Writes `~/claude-profiles/MANUAL.md` in the conversation's language (the skill provides the text; the installer only saves it), with the account → profile → browser table and the daily commands.
7. Prints a JSON summary for the skill to check.

Re-running: reads the current `profiles.conf`; `--add`, `--remove <name>` (only takes it off the registry; the folder stays unless `--delete-folder` with explicit confirmation), `--rename`, `--set-browser`.

### Uninstaller

Removes the block from shell files and the PATH entry; leaves `~/claude-profiles` and `~/.claude` intact and says where they are. Deleting profile folders only with explicit confirmation in the conversation.

### The conversation (SKILL.md)

1. Run the detector; say in 2 or 3 lines what it found and what it will do. Manual install detected → stop and explain. Skill install → manage mode.
2. Show the current account's e-mail and ask for its name; ask how many new accounts and the name of each (validate the format).
3. Browser, account by account: list detected browsers and profiles (display name, never the raw folder as the label); explain why each account needs its own profile; prevent reuse; if a profile is missing, tell the user to create it in the browser and run the detector again; "no browser" is valid.
4. Copy skills/settings from the current account into the new ones? (default yes). Shared memory? (default no, explain its reach).
5. Windows: if the execution policy blocks the profile, or cmd will not see the wrapper, explain and ask permission for each change.
6. Show a summary of what will be done; after a "yes", run the installer.
7. Verify in a fresh shell (`bash -ic 'type claude; ccl'`, `zsh -ic ...`, `powershell -NoProfile -Command ". <runtime>; ccl"`).
8. Steps only the user can do: open a new terminal; for each new account, `claude <name>` and `/login` with the right account; sign in to claude.ai and the extension in each browser profile with the matching account; test with `ccw <name>`.
9. Warn: one account can read the other's files (conversations included), because it is the same OS user.

Language: the skill talks in the user's language; scripts and the main README are in English; README.pt-BR.md is in Portuguese.

## Tests

- `tests/test_runtime.sh`: temporary HOME, a fake `claude` on PATH that prints `CLAUDE_CONFIG_DIR` and its arguments; covers selection by name/number, default without the variable, `-s`, `ccp`, `ccl` with fake e-mails, unknown profile. Runs in bash and zsh.
- `tests/test_install.sh`: clean install, re-run (no duplicate block, backup made), seed with path rewriting, no credential copy, shared memory, uninstall.
- `tests/test_detect.sh`: fake Chrome/Brave `Local State` files.
- PowerShell equivalents without Pester (`tests/test_runtime.ps1`, `test_install.ps1`) running in `pwsh` on Linux; Windows-only parts (user PATH, policy, cmd shim, junction) have no automated test and are declared as such.
- zsh and pwsh obtained without installing them on the system (extracted package / tarball in a scratch folder).

## Decisions after the builder review (mine, flagged for the author to check)

- **Git Bash and WSL.** WSL is Linux in every respect (Linux-side browsers). Git Bash on Windows is out of v1: the wrapper is not installed there and the skill says so. But Claude Code on Windows runs commands through Git Bash, so SKILL.md calls the Windows scripts as `powershell -NoProfile -ExecutionPolicy Bypass -File <script>.ps1`.
- **cmd shims.** `ccl.cmd`, `ccb.cmd`, `ccw.cmd`, `ccn.cmd` and `new-claude-profile.cmd` call the `.ps1`. `ccp.cmd` is plain batch (`set CLAUDE_PROFILE=%1`), because a child process cannot change cmd's environment. `claude.cmd` is installed only if the real `claude` is on the user PATH, where `_bin` can come first. If it is on the machine PATH, cmd gets no `claude <profile>` and the skill points to PowerShell or `ccw`. The machine PATH is never edited.
- **Non-interactive calls.** In PowerShell, if input is redirected, no profile was passed and none is pinned, the wrapper passes the call to the real `claude` without touching the environment, so programs that call `claude` through PATH do not land in an account by accident. In bash/zsh this cannot happen because functions only exist in interactive shells.
- **`CLAUDE_CONFIG_DIR` already set.** The detector reports it. If the variable points to a folder, that folder becomes a named profile with its own path, and `~/.claude` becomes a profile only if it holds a login. The skill shows where the global `export` is and, only with permission, comments the line out (with a backup). Otherwise it would override the picker.
- **Claude Desktop.** Only the Code tab, which is local Claude Code. The regular chat runs in the cloud and cannot reach the PC. The README says so.
- **Profile names** cannot collide with `claude` subcommands (`mcp`, `config`, `doctor`, `update`, `install`, `migrate-installer`, `setup-token`, `plugin`, `default`).
- **Rename** changes the name in the registry and also the folder, if it lives in `~/claude-profiles` and no session is open in it.
- **Seed** rewrites absolute paths in `settings.json` and in the `.json` files under `plugins/`.
- **PowerShell 5.1 and 7.** The block goes into `$PROFILE.CurrentUserAllHosts` of each installed version.

## Left to the builder

Exact JSON format of the detector and installer output; the text of SKILL.md; details of locating browser executables on Windows; the GitHub repository name (publish only with the author's approval).
