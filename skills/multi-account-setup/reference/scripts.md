# Script reference

In the scripts, *profile* means an account (one line of `profiles.conf`); browser profiles are always called browser profiles.

All scripts live in `scripts/`, print one JSON line, and exit non-zero with `{"ok":false,"error":"..."}` on bad input. Nothing is written before validation passes.

## Registry: `~/claude-profiles/profiles.conf`

One line per account, `#` starts a comment, order = number in the picker:

```
name|config_dir|browser|browser_profile_dir
personal|default|brave|Default
work|~/claude-profiles/work|brave|Profile 1
```

- `config_dir`: `default` (the original `~/.claude`, `CLAUDE_CONFIG_DIR` unset), or a path. `~/` is expanded.
- `browser`: `chrome`, `brave`, `edge`, `chromium`, or empty. `browser_profile_dir` is the browser profile's **folder** (`Default`, `Profile 1`), not its display name. A folder that does not exist makes the browser open a blank new browser profile.
- One `default` at most; one account per browser profile.

## detect

`detect.sh` (Linux) / `detect.ps1` (Windows). Read-only.

| key | meaning |
|---|---|
| `os` | `linux`, `wsl`, `windows` |
| `shell`, `rc_files` | current shell; existing `~/.bashrc` / `~/.zshrc` (Windows: existing PowerShell profile scripts; all candidates in `ps_profiles`) |
| `config_dir_env` | `CLAUDE_CONFIG_DIR` in this session |
| `config_dir_exports` | hand-written `CLAUDE_CONFIG_DIR` settings outside our block (`file:line`, or Windows user/machine env vars) |
| `claude_path`, `claude_version` | the real Claude Code binary |
| `default_dir_exists`, `default_email` | `~/.claude` and the account logged in there (empty if not logged in) |
| `install_state` | `none`, `skill` (our `profiles.conf` exists), `manual` (`~/claude-profiles` without it) |
| `profiles` | current registry lines |
| `browsers` | `[{id, user_data_dir, local_state, profiles: [{dir, name}] or null}]` |
| Windows only | `execution_policy`, `claude_in_user_path`, `bin_in_user_path`, `powershell_version` |

## install

Linux:

```
install.sh --profile 'personal|default|brave|Default' --profile 'work|new|brave|Profile 1' \
           [--seed-from personal] [--shared-memory personal] [--shells bash,zsh] [--manual FILE] [--dry-run]
```

Windows (lines joined with `;` in one argument):

```
install.ps1 -Profiles 'personal|default|brave|Default;work|new|brave|Profile 1' `
            [-SeedFrom personal] [-SharedMemory personal] [-Manual FILE] [-AddToPath] [-SetExecutionPolicy] [-DryRun]
```

- A full install is declarative: `profiles.conf` becomes exactly the given lines; existing folders are kept. Safe to run again.
- `dir` = `new` means `~/claude-profiles/<name>`.
- `--seed-from` copies `settings.json`, `CLAUDE.md`, `keybindings.json`, `statusline*`, `skills/`, `commands/`, `agents/`, `hooks/`, `plugins/` into folders created in this run, rewriting absolute paths of the source folder. Never credentials, `.claude.json`, `projects/` or history.
- `--shared-memory SRC` links `projects/<home key>/memory` of every other account to SRC's (symlink on Linux, junction on Windows). A pre-existing memory folder is renamed `memory.before-link-<date>`.
- `--shells` (Linux) defaults to the shell startup files that exist (bash if none). Windows writes both `Documents/PowerShell/profile.ps1` and `Documents/WindowsPowerShell/profile.ps1`.
- Every edited shell file gets a backup `<file>.bak-claude-multi-account-<timestamp>`; the block sits between `# BEGIN claude-multi-account` and `# END claude-multi-account`.
- `--manual FILE` (`-Manual`): copies FILE to `~/claude-profiles/MANUAL.md` at the end of a successful run. Works in manage runs too.
- `--dry-run` (`-DryRun`): validates everything and writes nothing; prints `{"ok":true,"dry_run":true,"profiles":[...]}` with the lines `profiles.conf` would hold. Shell startup files that would change are the existing ones from `detect` (`rc_files`; on Windows both `ps_profiles` paths, created if missing).
- `-AddToPath`: prepends `~/claude-profiles/_bin` to the user PATH; installs `claude.cmd` only when the real `claude` is in the user PATH. `-SetExecutionPolicy`: RemoteSigned, CurrentUser scope. Pass these only with the user's yes.

Manage (one per run; `--seed-from`, `--shared-memory`, `--dry-run` still apply):

| Linux | Windows | effect |
|---|---|---|
| `--add LINE` | `-Add LINE` | append an account, create its folder |
| `--remove NAME` | `-Remove NAME` | drop from the list, keep the folder |
| `--rename OLD=NEW` | `-Rename OLD=NEW` | rename; moves `~/claude-profiles/OLD` too |
| `--set-browser 'name\|browser\|folder'` | `-SetBrowser ...` | relink the browser profile |

Output: `{"ok":true,"profiles":[...],"rc_files":[...],"backups":[...],"created":[...]}` (Windows adds `path_updated`, `cmd_claude_wrapper`, `execution_policy_set`).

## uninstall

`uninstall.sh [--shells bash,zsh]` / `uninstall.ps1`: removes our block (with backups) and, on Windows, the PATH entry. Keeps `~/claude-profiles` and `~/.claude`.
