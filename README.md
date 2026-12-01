# claude-multi-account

Use several Claude accounts on one computer at the same time (for example work and personal), without logging out and back in. A Claude Code skill walks you through the setup and does the file work with tested scripts.

[Português](README.pt-BR.md) · [Español](README.es.md)

## What you get

- One folder per account. Each keeps its own login, history, skills and settings.
- Terminal commands:

| command | what it does |
|---|---|
| `claude work` | open Claude Code in the `work` account |
| `claude` | pick an account from a list (Enter = last used) |
| `ccp work` | pin `work` for this terminal, so plain `claude` goes there |
| `ccl` | list accounts and who is logged in on each |
| `ccb work` | open the browser profile linked to `work`, at claude.ai |
| `ccw work` | open that browser and Claude Code with `--chrome`, together |
| `ccn work` | open a new clean terminal window for `work` |
| `new-claude-profile name` | add another account later |

- Optionally, one browser profile (Chrome, Brave, Edge or Chromium) per account, so the Claude in Chrome extension and the Claude Code session are always on the same account.
- **Accounts that work together.** Every account can see the others' conversations, so you can open a chat in one account and ask Claude to pick up, continue or fork a conversation started in another. Handy for big projects spread over several chats and accounts. Optionally, all accounts can also share the same memory notes.

The account you already use stays where it is (`~/.claude`). Nothing is lost.

## Other options

Claude Code does not switch accounts on its own yet. The usual route is pointing `CLAUDE_CONFIG_DIR` at a different folder per account, and there are good community tools built on that, such as [ai-profile-switch](https://github.com/ftery0/ai-profile-switch) (formerly claude-account-switch) and [aisw](https://github.com/burakdede/aisw). If you only need to switch logins in the terminal, they are a fine choice.

Three things set this project apart (as of December 2026):

- **Each account gets its own browser.** The setup pairs every account with a browser profile, and `ccw work` opens that browser and Claude Code with `--chrome` together. Claude in Chrome keeps only one login per browser profile, so without this the extension and the terminal easily end up on different accounts. The tools above do not handle the browser side.
- **Claude does the setup with you.** It is a Claude Code skill, installed with `/plugin`: you ask in plain words, Claude asks for names and browser profiles, shows exactly what will change, and only then runs the tested scripts. No extra runtime to install and no flags to learn.
- **Conversations carry over between accounts.** ai-profile-switch keeps history separate per profile by design. Here one account can continue another's work, so switching accounts mid-project does not mean starting over.

## Install

In Claude Code (the terminal, or the **Code** tab of the Claude Desktop app), logged into the account you already use:

```
/plugin marketplace add gasperinifr/claude-multi-account
/plugin install multi-account@multi-account
```

Then just ask: *"set up my Claude accounts"*. The skill detects your system, asks for a name for each account and which browser profile goes with it, shows what will change, and installs after you say yes.

Without the plugin system: copy `skills/multi-account-setup` into `~/.claude/skills/`.

## What changes on your computer

- `~/claude-profiles/`: one folder per new account, the commands in `_bin/`, the list of accounts in `profiles.conf`, and your personal `MANUAL.md`.
- A three-line block in `~/.bashrc` / `~/.zshrc` (Linux) or in your PowerShell profile (Windows), between `# BEGIN claude-multi-account` and `# END claude-multi-account`. A backup is made before every edit.
- Windows, only if you agree: `~/claude-profiles/_bin` at the front of your user PATH (for cmd), and PowerShell's execution policy set to RemoteSigned for your user.

Logins, conversations and credentials are never copied between accounts.

## Undo

Ask Claude to *"uninstall the multi-account setup"*. It removes the shell block (and the PATH entry on Windows) and keeps your account folders, so nothing is lost.

## Limits

- Linux (bash, zsh, including WSL) and Windows (PowerShell, cmd). macOS, fish and Git Bash are not supported yet.
- The Windows scripts are tested with PowerShell 7 on Linux; the Windows-only parts (user PATH, execution policy, cmd shims, folder junctions) have **not yet been tested on a real Windows machine**. Reports welcome.
- Claude Desktop: only its Code tab can run the skill, and the commands are for the terminal. The regular chat runs in the cloud and cannot touch your computer.
- Sharing conversations comes from all accounts living under the same OS user, so it is not isolation: each account can read the others' files. If that matters (for example, client data in the work account), use one OS user per account.

## Development

`bash tests/run_all.sh` runs everything (needs `zsh` and `pwsh`, or `ZSH_BIN` / `PWSH_BIN` pointing at them). Skill evaluation scenarios in `evals/`. Design and plan in `docs/superpowers/`.

MIT license.
