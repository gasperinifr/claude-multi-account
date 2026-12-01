---
name: multi-account-setup
description: Sets up several Claude Code accounts side by side on one computer (Linux or Windows), so the user switches accounts by command instead of logging out and in. Creates one config folder per account (CLAUDE_CONFIG_DIR), terminal commands (`claude <name>`, `ccl`, `ccw`) and links each account to its own browser profile for Claude in Chrome. Use when the user wants two or more Claude accounts or Claude Code profiles on the same machine (for example work and personal), or wants to add, rename, relink or remove one, or uninstall a setup made by this skill.
license: MIT
compatibility: Claude Code on Linux (bash or zsh, including WSL) or Windows (PowerShell, cmd). Not macOS.
allowed-tools: Bash(bash "${CLAUDE_SKILL_DIR}/scripts/detect.sh") Bash(powershell -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/scripts/detect.ps1")
---

# Multi-account setup

You walk the user through installing (or managing) several Claude Code accounts on this computer. Tested scripts in `scripts/` do every file change; your part is the conversation, the flags, and the checks. Assume the user may not know what an environment variable or a shell startup file is, and explain each change in one plain sentence.

How it works, for when they ask: Claude Code keeps login, history and skills in one folder, and `CLAUDE_CONFIG_DIR` picks the folder. The account they already have stays in `~/.claude` (registered with `config_dir` = `default`, meaning the variable stays unset); each new account gets `~/claude-profiles/<name>`. The commands are small shell functions that set the variable and call the real `claude`: `claude <name>` opens an account (no name: a picker), `ccl` lists accounts and their logins, `ccp <name>` pins an account for the current terminal, `ccb <name>` opens its browser profile at claude.ai, `ccw <name>` opens browser profile and Claude Code together, `ccn <name>` opens a clean new terminal window, `new-claude-profile <name>` adds an account later.

## Terms

- **account**: one Claude login with its own folder. The scripts call it a *profile* (`profiles.conf`, the `profiles` key in JSON), and so does `ccl`.
- **browser profile**: a Chrome/Brave/Edge profile. Always say "browser profile", never just "profile".
- **shell startup file**: `~/.bashrc`, `~/.zshrc`, or the PowerShell profile script (`rc_files` in `detect`).

## Running the scripts

- **Linux / WSL:** `bash "${CLAUDE_SKILL_DIR}/scripts/<name>.sh" [args]`
- **Windows** (also when your shell tool is Git Bash): `powershell -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/scripts/<name>.ps1" [args]`
- **macOS:** not supported. Say so and stop.

Every script prints one JSON line; `"ok":false` comes with an `error` that names the problem. Fix the input and run again. Every flag, the registry format and the output keys: [reference/scripts.md](reference/scripts.md).

## Steps

Copy this checklist and tick it off as you go:

```
- [ ] 1. Detect
- [ ] 2. Name the accounts
- [ ] 3. Link browser profiles
- [ ] 4. Extras
- [ ] 5. Windows permissions (Windows only)
- [ ] 6. Validate, confirm, install
- [ ] 7. Verify
- [ ] 8. Hand over
```

### 1. Detect

Run `detect`. Then branch on `install_state`:

- `manual`: `~/claude-profiles` exists but this skill did not make it (a hand-made setup). Explain that you will leave it alone, and stop.
- `skill`: already installed. Go to **Managing an existing setup**.
- `none`: continue.

If `config_dir_env` is set or `config_dir_exports` is not empty, the user already points Claude Code at a custom folder. Register that folder as a named account with its path as `config_dir` (not `default`); register `~/.claude` too only if it holds a login (`default_email` not empty). Show where the old setting lives and offer to comment it out, after backing the file up. Without that, the old global setting overrides the picker. Edit it only after a clear yes.

### 2. Name the accounts

1. Show the account found in `~/.claude` (`default_email`) and ask what to call it.
2. Ask how many more accounts and a name for each.

Names: lowercase letters, digits and `-`, up to 24 characters, and not a `claude` subcommand (`mcp`, `config`, `update`, `doctor`, `plugin`...). Suggest short names like `work` and `personal`. When a name breaks a rule, say which one and offer a valid spelling (accents and `ñ` dropped: `señora` → `senora`). Done when every account has a valid, unique name. Below, *current account* means the one in `~/.claude`.

### 3. Link browser profiles

Claude in Chrome keeps one login per browser profile, and the Claude Code session and the extension must be on the same account. So each account that will use the browser needs its own browser profile; different browser profiles of the same browser are enough.

For each account, list the browser profiles from `detect` by their display `name` (the folder in `dir` goes into the flags, not into the conversation) and ask which one, or none. Two accounts MUST NOT share a browser profile; the installer rejects it too. If they need a new browser profile: tell them to create it in the browser (profile menu > Add), sign in to claude.ai there with the matching account, then run `detect` again. If `profiles` is `null` for a browser, read its `local_state` file yourself: in `profile.info_cache`, the keys are folders and `.name` is the display name.

An account without a browser profile leaves both fields empty (`home|new||`). If `detect` found no browser, say so, skip the question, and give every account "none".

Done when every account has a browser profile or an explicit "none".

### 4. Extras

- **Copy setup** (`--seed-from <current>`): copies skills, commands, agents, hooks, plugins, `settings.json`, `CLAUDE.md` and the status line from the current account into the new ones (all or nothing). Default yes. Logins, history and conversations are never copied.
- **Shared memory** (`--shared-memory <current>`): all accounts read and write the same memory notes for conversations opened in the home folder. Default no. Tell them projects opened in other folders keep separate memory, and that an account's existing home-folder memory is moved aside to `memory.before-link-<date>`.

### 5. Windows permissions (Windows only)

Each of these changes a user setting: ask before each one, in one sentence.

- `execution_policy` is `Restricted`, `AllSigned` or `Undefined`: PowerShell will not load the commands. Offer `-SetExecutionPolicy` (RemoteSigned, this user only).
- cmd support: offer `-AddToPath` (puts `~/claude-profiles/_bin` first in the user PATH). If `claude_in_user_path` is false, tell them cmd gets `ccl`, `ccw`, `ccb`, `ccp` and `ccn` but `claude <name>` needs PowerShell, because Claude Code was installed for all users.

Git Bash on Windows gets no commands from this setup; point them to PowerShell or cmd.

### 6. Validate, confirm, install

1. Build the install command and run it with `--dry-run` (`-DryRun` on Windows) and without the manual. It validates everything and writes nothing. Fix any `"ok":false` before going on.
2. Show a short summary: each account, its folder, its browser profile, and every shell startup file that will change (each gets a backup).
3. After a clear yes, write a `MANUAL.md` in the user's language with your file tool, to a temp location (the session's scratch folder if it has one): their accounts and browser profiles, the daily commands with their real account names, the login steps from step 8, and "to undo, ask Claude to uninstall the multi-account setup".
4. Run the same command without the dry-run flag, adding `--manual <file>` (`-Manual`); the installer copies it to `~/claude-profiles/MANUAL.md`. Done when it returns `"ok":true`.

Linux example (current account `personal`, new account `work`, both with browser profiles, setup copied):

```
bash "${CLAUDE_SKILL_DIR}/scripts/install.sh" --profile 'personal|default|brave|Default' \
  --profile 'work|new|brave|Profile 1' --seed-from personal --manual "<temp>/MANUAL.md"
```

Windows example (same accounts; lines joined with `;`, user agreed to both permissions):

```
powershell -NoProfile -ExecutionPolicy Bypass -File "${CLAUDE_SKILL_DIR}/scripts/install.ps1" -Profiles 'personal|default|chrome|Default;work|new|chrome|Profile 1' -SeedFrom personal -AddToPath -SetExecutionPolicy -Manual "<temp>/MANUAL.md"
```

### 7. Verify

Load the commands in a fresh shell and list the accounts:

- bash: `bash -ic 'ccl' 2>/dev/null` (the redirect hides job-control noise; if nothing prints, run it again without it to see the error); zsh: `zsh -ic 'ccl'`
- Windows: `powershell -NoProfile -Command '. $HOME/claude-profiles/_bin/claude-profiles.ps1; ccl'`, then `powershell -Command 'Get-Command ccl'` to prove the PowerShell profile itself loads them. Keep the single quotes: in Git Bash, double quotes would expand `$HOME` before PowerShell sees it.

Done when every account name appears. If not, see [reference/troubleshooting.md](reference/troubleshooting.md).

### 8. Hand over

Tell the user what only they can do, in order:

1. After this session, open a new terminal (the commands load when a terminal starts). On Windows: PowerShell or cmd, since Git Bash gets no commands.
2. For each new account: `claude <name>`, then `/login` with that account. The current account keeps its login.
3. For each linked browser profile: sign in to claude.ai and to the Claude in Chrome extension with the matching account.
4. Test with `ccw <name>` for an account with a browser profile (it opens that browser profile and Claude Code together), or with `claude <name>` when no account has one.
5. Their manual is `~/claude-profiles/MANUAL.md`; `ccl` shows which login each account has.

Then show them what the accounts can do together, as a feature: all accounts live under the same computer user, so one account can pick up a conversation started in another. Useful for big projects spread over several chats and accounts. Two ways:

- **Ask Claude.** In any account, ask it to read a conversation from another account and carry on from it. Conversations are the `.jsonl` files in `<account folder>/projects/<project folder>/` (the original account: `~/.claude/projects/`).
- **Resume it fully.** `claude --resume <id>` only looks in the current account, so first copy `<id>.jsonl` into the same `projects/<project folder>/` of the current account, then run `claude --resume <id> --fork-session` from that project's folder. The fork keeps the original untouched.

If they did not choose shared memory, mention they can turn it on later. Close with one sentence: this is not isolation, since each account can read the others' files, so for sensitive data (client data in a work account, say) use one OS user per account.

## Managing an existing setup

Show the current accounts (from `detect` or `ccl`) and ask what they want. Validate each change with the dry-run flag first, as in step 6. After any change, pass an updated manual with `--manual` so it stays accurate, and verify as in step 7.

- **Add an account:** steps 2 to 4 for it, then `install --add 'name|new|browser|folder' --seed-from <first account>`, then step 8 for it.
- **Rename:** `install --rename old=new`. It moves the folder too, so ask them to close that account's sessions first.
- **Turn on shared memory later:** run the full install again with the same `--profile` lines (read them from `profiles.conf`) plus `--shared-memory <account>` (Windows: same `-Profiles` plus `-SharedMemory <account>`), dry-run first.
- **Relink a browser profile:** `install --set-browser 'name|browser|folder'`, still one browser profile per account.
- **Remove an account:** `install --remove name` takes it off the list and keeps its folder. That folder holds the account's login, history and conversations. Delete it only when they explicitly ask, and only after showing its path and size (`du -sh <folder>`) and getting a fresh yes; ask them to close that account's sessions first. This is the one change you make by hand: `rm -rf "<folder>"` (Windows: `Remove-Item -Recurse -Force "<folder>"`).
- **Uninstall:** run `uninstall`. It removes the block from the shell startup files (with backups) and, on Windows, the PATH entry. It keeps `~/claude-profiles` and `~/.claude`; tell them where these are.
