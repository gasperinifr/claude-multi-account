# claude-multi-account Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Skill do Claude Code (instalável do GitHub) que monta várias contas Claude convivendo na mesma máquina, em Linux e Windows.

**Architecture:** Scripts fixos e testados (runtime, detector, instalador, desinstalador) em bash/zsh e PowerShell, dentro da pasta da skill; o SKILL.md conduz a conversa e chama o instalador com flags. Um registro `profiles.conf` é a única fonte de verdade lida pelos dois runtimes.

**Tech Stack:** bash ≥4 / zsh ≥5 (um arquivo compatível com os dois), PowerShell 5.1 e 7, batch (shims cmd), python3 opcional no detector. Testes: scripts bash/pwsh com `HOME` falso e `claude` falso no PATH.

**Spec:** `docs/superpowers/specs/2026-11-23-claude-multi-account-design.md`

## Global Constraints

- Perfil da conta existente = `default` = **sem** `CLAUDE_CONFIG_DIR` (nunca `CLAUDE_CONFIG_DIR=~/.claude`).
- Registro: `~/claude-profiles/profiles.conf`, linhas `name|config_dir|browser|browser_profile_dir`, `#` = comentário, ordem = número no seletor. `config_dir` ∈ `default` | caminho (`~/` expandido para `$HOME/`).
- `browser` ∈ `chrome|brave|edge|chromium|` (vazio = nenhum).
- Nome válido: `^[a-z0-9][a-z0-9-]{0,23}$`, e não em: `default agents attach auth auto-mode doctor gateway import install logs mcp plugin plugins purge respawn rm setup-token stop kill ultrareview update upgrade config migrate-installer`.
- Dois perfis nunca com o mesmo par `browser|browser_profile_dir` não vazio (instalador rejeita).
- Bloco nos arquivos de shell entre `# BEGIN claude-multi-account` e `# END claude-multi-account`; backup `<arquivo>.bak-claude-multi-account-<YYYYMMDDHHMMSS>` antes de qualquer edição.
- Nunca copiar/ler para fora: `.credentials.json`, `.claude.json`, `projects/` (exceto o link de memória), `history.jsonl`.
- Nenhuma mudança de PATH, política de execução ou export global sem a flag explícita correspondente.
- Comandos: `claude`, `ccl`, `ccp`, `ccb`, `ccw`, `ccn`, `new-claude-profile`; `-s` → `--dangerously-skip-permissions`.
- Variáveis removidas por `ccn`: `CLAUDE_CODE_CHILD_SESSION CLAUDE_CODE_SESSION_ID CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_MESSAGING_SOCKET CLAUDE_CODE_MESSAGING_TOKEN CLAUDE_PID CLAUDECODE`.
- Scripts e README principal em inglês; a skill conversa no idioma do usuário.
- Partes exclusivas do Windows (PATH do usuário, política, shims cmd, junction, `wt`) não têm teste em Windows real: README as marca como "not yet tested on real Windows".

## Review Focus

1. Nome de pasta de perfil de navegador com espaço (`Profile 1`) — deve chegar intacto ao `--profile-directory`. Teste em Task 1 (`ccb` com `Profile 1`) e Task 4.
2. Reexecutar o instalador com as mesmas flags — um bloco só, um backup novo, `profiles.conf` igual. Teste em Task 3.
3. Primeiro argumento que não é perfil (`claude -p "oi"`, `claude mcp list`) — repassa sem consumir. Teste em Task 1 e 4.
4. `claude` sem TTY e sem perfil (pipe/script) — bash: usa o último perfil sem perguntar; PowerShell: repassa sem mexer no ambiente. Teste em Task 1 e 4.
5. Seed de perfil cujo `settings.json` tem caminho absoluto do perfil de origem (`/home/u/.claude/statusline.mjs`) e `~/.claude.json` vizinho — reescreve `…/.claude/` mas não toca `….claude.json`. Teste em Task 3.

---

### Task 0: Ferramentas de teste sem instalar no sistema

- [ ] Extrair zsh (`apt-get download zsh zsh-common` + `dpkg -x`) e PowerShell 7 LTS (tarball oficial do GitHub) para o scratchpad; exportar `ZSH_BIN` e `PWSH_BIN` nos testes.
- [ ] Verificar: `$ZSH_BIN -fc 'echo $ZSH_VERSION'` e `$PWSH_BIN -NoProfile -c '$PSVersionTable.PSVersion'` imprimem versão.

### Task 1: Runtime bash/zsh

**Files:** Create `skills/multi-account-setup/scripts/claude-profiles.sh`; Test `tests/test_runtime.sh`, `tests/lib.sh`.

**Interfaces:**
- Produces: funções `claude ccl ccp ccb ccw ccn new-claude-profile`; internas `_cma_profiles` (imprime linhas válidas do conf), `_cma_field <name> <n>`, `_cma_resolve <name|number>` (imprime nome canônico, rc≠0 se não existe), `_cma_dir <name>` (imprime caminho expandido ou `default`), `_cma_email <name>`, `_cma_activate <name>` (exporta/desexporta, grava `.last-profile`, título).
- Variáveis: `CLAUDE_PROFILES_ROOT` (padrão `$HOME/claude-profiles`), `CLAUDE_PROFILE` (fixado por `ccp`).
- `new-claude-profile <nome> [browser] [browser_profile_dir]` chama `"$CLAUDE_PROFILES_ROOT/_bin/install.sh" --add "<nome>|new|<browser>|<dir>" --seed-from <perfil ativo ou default>`.

- [ ] **Teste (falha primeiro)** — `tests/lib.sh` cria HOME temporário, `claude` falso que imprime `DIR=${CLAUDE_CONFIG_DIR-unset} ARGS=$*`, navegador falso `brave-browser` que grava args num arquivo. `tests/test_runtime.sh` roda cada caso em bash e em zsh:
  - conf com `pessoal|default|brave|Default` e `trabalho|~/claude-profiles/trabalho|brave|Profile 1`
  - `claude trabalho -p oi` → `DIR=$HOME/claude-profiles/trabalho ARGS=-p oi`
  - `claude 1 x` → `DIR=unset ARGS=x` mesmo com `CLAUDE_CONFIG_DIR` previamente exportado
  - `claude mcp list` (com último = trabalho, sem TTY) → `ARGS=mcp list`, `DIR=…/trabalho`
  - `claude trabalho -s` → `ARGS=--dangerously-skip-permissions`
  - `ccp trabalho; claude` → `DIR=…/trabalho`
  - `ccl` com `.claude.json` falsos (`"emailAddress": "a@x.com"`) e `.credentials.json` → lista `pessoal` e `trabalho` com e-mails; sem credenciais → `(not logged in)`
  - `claude naoexiste` → repassa `naoexiste` como argumento (não é perfil)
  - `ccb trabalho` → navegador falso recebeu exatamente `--profile-directory=Profile 1` e `https://claude.ai/`
  - `ccb` em perfil sem navegador → mensagem e rc 1
- [ ] Rodar `bash tests/test_runtime.sh` → FAIL (arquivo não existe).
- [ ] Implementar. Sem `declare -A`, `read -p`, indexação de array ou `local -n`; prompt com `printf` + `read -r`. Executável do navegador: chrome→`google-chrome google-chrome-stable`, brave→`brave-browser brave brave-browser-stable`, edge→`microsoft-edge microsoft-edge-stable`, chromium→`chromium chromium-browser`; senão `flatpak run` de `com.google.Chrome|com.brave.Browser|com.microsoft.Edge|org.chromium.Chromium` se `flatpak info` passar. `ccn` como no original (x-terminal-emulator, gnome-terminal, konsole, xfce4-terminal, xterm).
- [ ] Rodar → PASS em bash e zsh.
- [ ] Commit `feat: bash/zsh runtime`.

### Task 2: Detector bash

**Files:** Create `skills/multi-account-setup/scripts/detect.sh`; Test `tests/test_detect.sh`.

**Interfaces:** Produces JSON em stdout:
`{"os","shell","rc_files":[...],"claude_path","claude_version","default_dir_exists","default_email","config_dir_env","profiles_root_exists","install_state":"none|skill|manual","profiles":[conf lines],"python":bool,"browsers":[{"id","user_data_dir","local_state","profiles":[{"dir","name"}]|null}]}`

- [ ] **Teste:** HOME falso com `~/.config/BraveSoftware/Brave-Browser/Local State` (`{"profile":{"info_cache":{"Default":{"name":"Francisco"},"Profile 1":{"name":"Work"}}}}`) e `~/.config/google-chrome/Local State`; asserts (via `python3 -c` sobre a saída): dois navegadores, `brave` com `Profile 1`→`Work`; `install_state` = `none`; com `~/claude-profiles/x/` sem conf → `manual`; com conf → `skill`; `CLAUDE_CONFIG_DIR=/tmp/x` → `config_dir_env` = `/tmp/x`. Caso sem python3 (PATH reduzido) → `profiles: null` e saída ainda é JSON válido.
- [ ] FAIL → implementar (JSON montado com printf e escape de `"`/`\`; perfis lidos com `python3 -I` se houver; locais Linux nativos, flatpak `~/.var/app/<id>/config/...` e snap `~/snap/chromium/common/chromium`) → PASS.
- [ ] Commit `feat: environment detector (bash)`.

### Task 3: Instalador e desinstalador bash

**Files:** Create `skills/multi-account-setup/scripts/install.sh`, `uninstall.sh`; Test `tests/test_install.sh`.

**Interfaces:**
- `install.sh --profile 'name|dir|browser|bprof' ... [--seed-from NAME] [--shared-memory SOURCE_NAME] [--shells bash,zsh] [--manual FILE] [--dry-run]` — instalação declarativa: `profiles.conf` passa a ser exatamente as linhas dadas; `dir`=`new` vira `~/claude-profiles/<name>`.
- Gerenciar: `--add LINE`, `--remove NAME`, `--rename OLD=NEW`, `--set-browser 'name|browser|bprof'` (exclusivos com `--profile`).
- Copia `claude-profiles.sh` e `install.sh` para `_bin/`. Saída final: uma linha JSON `{"ok":true,"profiles":[...],"rc_files":[...],"backups":[...],"created":[...]}`; erro → `{"ok":false,"error":"..."}` e rc≠0.
- `uninstall.sh [--shells bash,zsh]` remove os blocos (com backup), não apaga pastas, imprime onde ficaram.

- [ ] **Teste:**
  - instalação limpa com `pessoal|default|brave|Default` e `trabalho|new|brave|Profile 1`, `--seed-from pessoal --shells bash` → conf com 2 linhas (`trabalho|~/claude-profiles/trabalho|brave|Profile 1`), `_bin/claude-profiles.sh` existe, `.bashrc` tem 1 bloco e existe 1 backup
  - seed: `~/.claude/settings.json` com `"command": "node $HOME/.claude/statusline.mjs"` e `"x": "$HOME/.claude.json"`, mais `~/.claude/skills/s/SKILL.md`, `~/.claude/.credentials.json`, `~/.claude/projects/p/a.jsonl` → em `trabalho/`: settings reescrito para `…/claude-profiles/trabalho/statusline.mjs`, `$HOME/.claude.json` intacto, skill copiada, **sem** credenciais e **sem** projects
  - reexecução idêntica → 1 bloco, 2 backups, conf idêntico
  - nome inválido (`Trabalho`, `mcp`) → `ok:false`
  - mesmo `brave|Default` em dois perfis → `ok:false`
  - `--shared-memory pessoal` → `trabalho/projects/<chave-home>/memory` é symlink para `~/.claude/projects/<chave-home>/memory` (chave = caminho da home com todo caractere não alfanumérico trocado por `-`)
  - `--add 'extra|new||'` → conf com 3 linhas, pasta criada; `--rename extra=outro` → linha e pasta renomeadas; `--remove outro` → some do conf, pasta continua
  - `uninstall.sh --shells bash` → bloco removido, pastas intactas
- [ ] FAIL → implementar → PASS.
- [ ] Commit `feat: bash installer and uninstaller`.

### Task 4: Lado Windows (PowerShell + cmd)

**Files:** Create `scripts/claude-profiles.ps1`, `detect.ps1`, `install.ps1`, `uninstall.ps1`, `claude.cmd`, `ccl.cmd`, `ccb.cmd`, `ccw.cmd`, `ccn.cmd`, `new-claude-profile.cmd`, `ccp.cmd`, `cma-entry.ps1`; Test `tests/test_windows_side.ps1` (roda em pwsh no Linux).

**Interfaces:**
- Mesmo conf, mesmos nomes de função e semântica de Task 1; `install.ps1` aceita os mesmos parâmetros com nomes PowerShell (`-Profile <string[]>`, `-SeedFrom`, `-SharedMemory`, `-Manual`, `-Add`, `-Remove`, `-Rename`, `-SetBrowser`, `-AddToPath`, `-SetExecutionPolicy`, `-DryRun`) e a mesma saída JSON.
- Shims: `X.cmd` = `@powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0cma-entry.ps1" X %*`; `cma-entry.ps1` dot-sourcea o runtime e chama a função `$args[0]` com o resto. `ccp.cmd` = batch puro `set "CLAUDE_PROFILE=%~1"`.
- Binário real: `Get-Command claude -CommandType Application -All` excluindo `_bin`.
- `claude` não interativo (`[Console]::IsInputRedirected`), sem perfil explícito e sem `CLAUDE_PROFILE` → repassa sem mudar ambiente.
- `$onWindows = $IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop'`; ramos Windows-only guardados por ela.
- Perfis do PowerShell: `<MyDocuments>\PowerShell\profile.ps1` e `<MyDocuments>\WindowsPowerShell\profile.ps1` (Windows); `~/.config/powershell/profile.ps1` fora do Windows (só para teste).
- `claude.cmd` instalado só se `-AddToPath` e o `claude` real estiver no PATH do usuário; `Unblock-File` nos scripts copiados.
- Navegadores Windows: exe em `ProgramFiles`, `ProgramFiles(x86)`, `LOCALAPPDATA` + `Google\Chrome\Application\chrome.exe` | `BraveSoftware\Brave-Browser\Application\brave.exe` | `Microsoft\Edge\Application\msedge.exe` | `Chromium\Application\chrome.exe`; dados em `LOCALAPPDATA\<mesmo vendor>\User Data`.
- Memória compartilhada no Windows: `New-Item -ItemType Junction`.

- [ ] **Teste** (pwsh, HOME falso, `claude` falso em script no PATH): os mesmos casos de Task 1 (inclusive `Profile 1` e passthrough não interativo), detector com `Local State` falso, instalação limpa + reexecução + seed + nome inválido + duplicidade de navegador, e paridade: o conf gerado pelo `install.ps1` é byte a byte igual ao do `install.sh` para as mesmas entradas.
- [ ] FAIL → implementar → PASS em pwsh 7.
- [ ] Commit `feat: windows side (powershell + cmd shims)`.

### Task 5: Skill, plugin e documentação

**Files:** Create `skills/multi-account-setup/SKILL.md`, `skills/multi-account-setup/reference/troubleshooting.md`, `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `README.md`, `README.pt-BR.md`, `LICENSE`, `tests/run_all.sh`.

- [ ] SKILL.md: frontmatter (`name: multi-account-setup`, descrição com gatilhos em EN e PT); fluxo dos 9 passos do spec; como chamar scripts em cada SO (`bash <dir>/scripts/x.sh`; no Windows `powershell -NoProfile -ExecutionPolicy Bypass -File <dir>\scripts\x.ps1`, inclusive quando o tool de shell é Git Bash); regra de mostrar nome exibido do perfil do navegador; validações; o que só o usuário faz; aviso de leitura cruzada; modo gerenciar; nunca usar `--remove` com apagar pasta sem confirmação; gerar MANUAL.md no idioma da conversa e passar via `--manual`.
- [ ] troubleshooting.md: os casos do README original generalizados (não logado, conta errada, navegador não encontrado, child session, skill não aparece na outra conta, desfazer).
- [ ] Manifests no formato do marketplace `brag` (plugin `source: "./"`).
- [ ] READMEs: o que é, instalar (`/plugin marketplace add <owner>/claude-multi-account`, `/plugin install multi-account-setup@claude-multi-account`, ou copiar a pasta), o que muda no PC, desinstalar, limites (macOS, Git Bash, Desktop só aba Code, Windows ainda não testado em máquina real).
- [ ] `tests/run_all.sh` roda os testes bash (bash e zsh) e pwsh; validar frontmatter do SKILL.md e JSON dos manifests.
- [ ] Rodar `bash tests/run_all.sh` → tudo PASS.
- [ ] Commit `feat: skill, plugin manifests and docs`.

### Task 6: Revisão final

- [ ] Revisor novo (subagente) lê spec + plano + branch inteiro; corrigir o que for real; `bash tests/run_all.sh` verde; commit.
