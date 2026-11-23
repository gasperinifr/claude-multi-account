---
name: multi-account-setup
description: Sets up several Claude accounts side by side on one computer (Linux or Windows) so the user switches by command instead of logging out. One config folder per account, terminal commands (`claude <name>`, `ccl`, `ccw`...) and one browser profile per account for Claude in Chrome. Use when the user wants two or more Claude accounts on the same machine (work + personal, "duas contas Claude", "trocar de conta sem logout"), or wants to add, rename, relink or remove an account, or uninstall a setup made by this skill.
---

# Multi-account setup

You walk the user through installing (or managing) several Claude Code accounts on this computer. Tested scripts in `scripts/` (next to this file) do all the file work; your job is the conversation, the flags, and the checks. Talk in the user's language, in plain words: assume they may not know what a shell profile or an environment variable is.

How it works, in case they ask: Claude Code keeps everything (login, history, skills) in one folder, and the `CLAUDE_CONFIG_DIR` variable picks which folder. The account they already have stays in `~/.claude` (profile `config_dir` = `default`); each new account gets `~/claude-profiles/<name>`. The commands are small shell functions that set the variable and call the real `claude`.

## Running the scripts

`<skill>` below is this skill's base directory (shown when the skill loaded).

- **Linux / WSL:** `bash <skill>/scripts/<name>.sh [args]`
- **Windows** (including when your shell tool is Git Bash): `powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\<name>.ps1" [args]`
- **macOS:** not supported. Say so and stop.

Every script prints one JSON line. `"ok":false` comes with an `error`; fix the input and run again. Flag reference and exact formats: [reference/scripts.md](reference/scripts.md).

## Steps

### 1. Detect

Run `detect`. Done when you hold its JSON. Then branch on `install_state`:

- `manual`: `~/claude-profiles` exists but was not made by this skill (a hand-made setup). Explain that you will not touch it, and stop.
- `skill`: already installed. Go to **Managing an existing setup** below.
- `none`: continue.

If `config_dir_env` is set or `config_dir_exports` is not empty, the user already points Claude Code at a custom folder. That folder becomes a named profile with its path as `config_dir` (not `default`); `~/.claude` becomes a profile only if it holds a login (`default_email` not empty). Show where the old setting lives and offer to comment it out (back the file up first); without that, the old global setting overrides the picker. Only edit it with a clear yes.

### 2. Accounts and names

1. Show the account found in `~/.claude` (`default_email`) and ask what to call it.
2. Ask how many more accounts and a name for each.

Names: lowercase letters, digits and `-`, up to 24 characters, not a `claude` subcommand (`mcp`, `config`, `update`, `doctor`, `plugin`...). Suggest short names like `work`, `personal`. Done when every account has a valid, unique name.

### 3. A browser profile per account

Claude in Chrome keeps one login per browser profile, and the Claude Code session and the extension must be on the same account. So each account that will use the browser needs **its own** browser profile; different profiles of the same browser are enough.

For each account, list the browsers and profiles from `detect` by their display `name` (the folder `dir` is what goes in the flags, never shown as the main label) and ask which one, or none. Refuse to give one profile to two accounts. If they need a new profile: tell them to create it in the browser (profile menu > Add), sign in to claude.ai there with the matching account, then run `detect` again. If `profiles` is `null` for a browser, read its `local_state` file yourself (`profile.info_cache`: keys are folders, `.name` is the display name).

Done when every account has a browser profile or an explicit "none", with no profile used twice.

### 4. Extras

- **Copy setup:** copy skills, settings, hooks and plugins from the current account into the new ones (`--seed-from <current>`). Default yes. Logins, history and conversations are never copied.
- **Shared memory:** all accounts read and write the same memory notes for conversations opened in the home folder (`--shared-memory <current>`). Default no; explain that projects opened in other folders keep separate memory.

### 5. Windows only: permissions

Ask before each one, explaining it in a sentence:

- `execution_policy` is `Restricted`, `AllSigned` or `Undefined`: PowerShell will not load the commands. Offer `-SetExecutionPolicy` (sets RemoteSigned for this user only).
- cmd support: offer `-AddToPath` (puts `~/claude-profiles/_bin` first in the user PATH). If `claude_in_user_path` is false, say that in cmd only `ccl`, `ccw`, `ccb`, `ccp` and `ccn` will work and `claude <name>` needs PowerShell, because Claude Code was installed for all users.

Git Bash on Windows gets no commands from this setup; tell them to use PowerShell or cmd.

### 6. Install

1. Show a short summary: each account, its folder, its browser profile, and every file that will change (shell profile files from `detect`, with backups).
2. On a clear yes, write a `MANUAL.md` in the user's language to a temp file: their table of accounts and browser profiles, the daily commands with their real names, the login steps from step 8, and the line "to undo, ask Claude to uninstall the multi-account setup". Pass it with `--manual`.
3. Run `install`. Done when it returns `"ok":true`.

### 7. Verify

Load the commands in a fresh shell and list the profiles:

- bash: `bash -ic 'ccl' 2>/dev/null`; zsh: `zsh -ic 'ccl'`
- Windows: `powershell -NoProfile -Command '. $HOME\claude-profiles\_bin\claude-profiles.ps1; ccl'`, then `powershell -Command 'Get-Command ccl'` to prove the profile itself loads. Keep the single quotes: from Git Bash, double quotes would let bash expand `$HOME` into a path PowerShell cannot use.

Done when every account name appears. If not, see [reference/troubleshooting.md](reference/troubleshooting.md).

### 8. Hand over

Tell the user what only they can do, in order:

1. Close this terminal and open a new one (the commands load on start).
2. For each new account: `claude <name>`, then `/login` with **that** account.
3. For each linked browser profile: sign in to claude.ai and the Claude in Chrome extension with the matching account.
4. Test with `ccw <name>`: it opens that account's browser and Claude Code together.
5. Their manual is at `~/claude-profiles/MANUAL.md`; `ccl` shows which account each profile is logged into.

Also tell them plainly: all accounts live under the same computer user, so a session in one account can read the other account's files, including its conversations. That is what lets them ask one account to read, continue or fork a conversation from the other (`claude --resume <id> --fork-session`). If they need real separation, each account needs its own OS user.

## Managing an existing setup

Show the current profiles (from `detect` or `ccl`) and ask what they want:

- **Add an account:** steps 2 to 4 for the new one, then `install --add 'name|new|browser|folder' --seed-from <first profile>`, then step 8 for it.
- **Rename:** `install --rename old=new` (moves the folder too; ask them to close sessions of that account first).
- **Change browser profile:** `install --set-browser 'name|browser|folder'`, keeping one profile per account.
- **Remove an account:** `install --remove name` takes it off the list and keeps its folder. Deleting the folder destroys that account's login, history and conversations: do it only if they explicitly ask, after showing the folder path and its size.
- **Uninstall:** run `uninstall`. It removes the lines from the shell profiles (with backups) and, on Windows, the PATH entry. It keeps `~/claude-profiles` and `~/.claude`; tell them where these are.
