# Troubleshooting

**`claude`, `ccl`... are not found.** The commands load when a terminal starts. Open a new terminal. Linux: check that the shell startup file (`~/.bashrc` or `~/.zshrc`) has the `# BEGIN claude-multi-account` block and that the user's shell is bash or zsh. Windows: run `Get-ExecutionPolicy`; `Restricted` blocks the PowerShell profile script (offer `-SetExecutionPolicy`). In cmd, the commands need `-AddToPath` and a new window.

**`Not logged in · Please run /login`.** That account's folder has no login yet. Run `/login` inside that session with the matching account (`ccl` shows which name maps to which account).

**An account's folder is logged into the wrong Claude login.** `/logout` in that session, then `/login` with the right one. Nothing breaks.

**Claude Code does not find the browser.** Almost always crossed accounts: the session and the Claude in Chrome extension must be on the same account. `ccl` shows the session's account; open that account's browser with `ccb <name>` and check who is signed in to the extension.

**The browser opened a blank browser profile.** The registry points at a browser profile folder that does not exist. Run `detect` again and relink with `--set-browser`, using the folder (`dir`), not the display name.

**"child session" or odd behaviour in a window opened from Claude Code.** It inherited the session's variables. `ccn <name>` opens a clean window.

**A skill installed in one account is missing in the other.** Expected: accounts are independent. Copy the skill folder from one account's `skills/` to the other's, or run the setup again with `--seed-from` for new accounts.

**`claude <name>` in cmd opens without asking or ignores the name.** `claude.cmd` is only installed when Claude Code is in the user PATH (`cmd_claude_wrapper` in the install output). Otherwise use PowerShell for `claude <name>`, or `ccw <name>` in cmd.

**Undo everything.** Run `uninstall`. Account folders and logins stay in `~/claude-profiles`; delete it by hand only if the user wants those accounts' data gone.
