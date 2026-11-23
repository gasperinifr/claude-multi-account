# claude-multi-account — design

Data: 2026-11-23. Autor do pedido: Francisco. Base: o sistema dele em `~/claude-profiles` (README + `_bin/claude-profiles.sh`).

## Intenção

Qualquer usuário do Claude Code instala uma skill a partir do GitHub e ela monta, conversando com ele, várias contas Claude convivendo na mesma máquina, sem login/logout: uma pasta de configuração por conta, comandos no terminal para abrir cada uma, e cada conta ligada (opcionalmente) a um perfil próprio do Chrome/Brave/Edge para a extensão Claude in Chrome.

O sistema do Francisco funciona, mas é feito à mão para o PC dele (nomes, e-mails, pastas do Brave, só bash). A skill generaliza isso.

## Objetivos

- Funcionar em Linux (bash e zsh) e Windows (PowerShell e cmd).
- A skill guia: detecta o ambiente, pergunta quantas contas e o nome de cada uma, liga cada conta a um perfil de navegador (ou nenhum), instala, verifica e entrega um manual com os nomes do usuário.
- Comandos resultantes (mesmos nomes do sistema original):
  - `claude [perfil] [args]` — abre o Claude Code naquela conta; sem perfil, seletor com o último usado como padrão; `-s` vira `--dangerously-skip-permissions`.
  - `ccl` — lista perfis e o e-mail logado em cada um.
  - `ccp [perfil]` — fixa o perfil para o terminal atual.
  - `ccb [perfil]` — abre o navegador no perfil ligado àquela conta, em claude.ai.
  - `ccw [perfil]` — abre o navegador da conta e o Claude Code com `--chrome`.
  - `ccn [perfil]` — abre uma janela de terminal nova, sem variáveis herdadas de uma sessão do Claude Code.
  - `new-claude-profile <nome>` — cria mais uma conta depois da instalação.
- Reexecutar a skill é seguro: detecta a instalação existente e oferece adicionar conta, renomear, mudar navegador ou desinstalar.

## Não-objetivos

- macOS (credenciais no Keychain; sem como testar). O script bash tende a funcionar lá, mas não é prometido.
- fish, nushell e outros shells.
- Fazer o app Claude Desktop ou extensões de IDE trocarem de conta. O Desktop pode rodar a skill; os comandos resultantes são de terminal.
- Migrar instalações feitas à mão (como a do próprio Francisco): se `~/claude-profiles` existir sem o arquivo de registro da skill, ela para e explica.
- Criar perfis de navegador por script. A skill orienta o usuário a criar pela interface do navegador e detecta de novo.

## Antiobjetivos (falha mesmo se “funcionar”)

- Perder login, histórico, skills ou configurações da conta que o usuário já tem.
- Tocar em `.credentials.json`/tokens, ou apagar transcrições sem pedido explícito.
- Editar `.bashrc`/`.zshrc`/perfil do PowerShell sem backup, ou duplicar o bloco a cada execução.
- Mudar política de execução, PATH ou qualquer configuração de sistema sem perguntar.
- Duas contas ligadas ao mesmo perfil de navegador (a extensão só guarda um login por perfil; é a causa nº 1 de “o Claude Code não acha meu navegador”).
- Código gerado diferente para cada usuário (por isso os scripts são fixos e testados).

## Restrições técnicas verificadas

- `CLAUDE_CONFIG_DIR` é o mecanismo oficial. Com a variável definida, **tudo** vai para dentro da pasta, inclusive `.claude.json` (confirmado: `~/claude-profiles/principal/.claude.json`). Sem ela, o Claude Code usa `~/.claude/` + `~/.claude.json`.
- Consequência: a conta existente **não** pode virar `CLAUDE_CONFIG_DIR=~/.claude`, porque passaria a procurar `~/.claude/.claude.json` e perderia o estado global. O perfil padrão é “variável não definida”.
- A extensão Claude in Chrome guarda um login por perfil de navegador; sessão do Claude Code e extensão precisam estar na mesma conta.
- O mapa conta → navegador usa o nome da **pasta** do perfil (`Default`, `Profile 1`), não o nome exibido; pasta inexistente faz o navegador criar um perfil em branco (bug real do sistema original). Os nomes saem de `Local State` → `profile.info_cache`.
- Windows: PowerShell com política `Restricted` não carrega o perfil; `cmd` só enxerga o wrapper se a pasta dele vier antes do `claude` real no PATH do usuário.

## Abordagens consideradas

1. **Skill + scripts fixos e testados (escolhida).** O repositório traz o runtime (bash/zsh e PowerShell + shim cmd), um detector de ambiente/navegadores e um instalador não interativo. A skill conduz a conversa e chama o instalador com os parâmetros. Mesmo código para todos; bug corrigido uma vez vale para todos.
2. Skill só com instruções, Claude escreve os scripts na hora. Adapta-se a qualquer máquina, mas cada usuário recebe código diferente e não testado. Rejeitada pelo antiobjetivo.
3. Instalador `curl | bash` / `irm | iex` com a skill como fachada. Funciona sem Claude, mas perde a condução, que é o ponto do pedido.

Escolha do Francisco: 1, com as decisões abaixo.

## Decisões tomadas

**Do Francisco:**
- Público: qualquer usuário; instala do GitHub como skill e a skill monta tudo.
- O nome de cada conta é escolhido durante a skill.
- Para cada conta, o usuário decide se liga a um perfil de navegador; a skill explica que cada conta precisa de perfil próprio (perfis diferentes do mesmo navegador bastam).
- Roda pelo Claude Code no terminal ou pelo Claude Desktop, porque mexe em arquivos e comandos do PC.
- Escopo completo na v1 (inclui os extras opcionais).

**Minhas (aprovadas na lista que ele confirmou):**
- A conta atual fica em `~/.claude` como perfil padrão (sem `CLAUDE_CONFIG_DIR`); contas novas em `~/claude-profiles/<nome>`.
- Distribuição: o repositório é um plugin marketplace (`/plugin marketplace add <dono>/claude-multi-account` + `/plugin install`) e também funciona copiando a pasta da skill para `~/.claude/skills/`.
- Backup antes de editar arquivo de shell; idempotente; caminho de desinstalação.
- Extras opcionais: memória compartilhada entre contas; aviso de que uma conta enxerga as conversas da outra (mesmo usuário do SO).

## Arquitetura

```
claude-multi-account/
├── .claude-plugin/
│   ├── plugin.json
│   └── marketplace.json
├── skills/multi-account-setup/
│   ├── SKILL.md                    a conversa guiada
│   ├── reference/troubleshooting.md
│   └── scripts/
│       ├── claude-profiles.sh      runtime bash/zsh (instalado em ~/claude-profiles/_bin)
│       ├── claude-profiles.ps1     runtime PowerShell
│       ├── claude.cmd + cc*.cmd    shims para cmd (chamam o .ps1)
│       ├── detect.sh / detect.ps1  ambiente + navegadores/perfis, saída JSON
│       ├── install.sh / install.ps1    instalador não interativo (flags)
│       └── uninstall.sh / uninstall.ps1
├── tests/                          testes com HOME falso e claude falso
├── README.md (EN) + README.pt-BR.md
└── LICENSE (MIT)
```

### Registro de perfis

`~/claude-profiles/profiles.conf`, lido pelos dois runtimes. Uma linha por perfil, separador `|`:

```
# name|config_dir|browser|browser_profile_dir
pessoal|default|brave|Default
trabalho|~/claude-profiles/trabalho|brave|Profile 1
teste|~/claude-profiles/teste||
```

- `default` = sem `CLAUDE_CONFIG_DIR` (a conta original em `~/.claude`).
- `browser` ∈ `chrome|brave|edge|chromium|` (vazio = sem navegador).
- Ordem das linhas = número no seletor.
- Nome: `^[a-z0-9][a-z0-9-]{0,23}$`, sem colidir com `default` nem com nomes começando em `_`.
- `.last-profile` guarda o último usado, como hoje.

### Runtime (comportamento herdado do script original, com estas mudanças)

- Lê `profiles.conf` em vez de varrer pastas.
- Perfil `default`: `unset CLAUDE_CONFIG_DIR`; e-mail lido de `~/.claude.json`. Demais: `export CLAUDE_CONFIG_DIR=<dir>`; e-mail de `<dir>/.claude.json` (`oauthAccount.emailAddress`).
- Chama o binário real (`command claude` no bash/zsh; no PowerShell, `Get-Command claude -CommandType Application -All` excluindo a pasta `_bin`).
- bash/zsh: um único arquivo compatível com os dois (sem `declare -A`, sem `read -p`, sem indexar arrays).
- `ccb`: localiza o executável do navegador escolhido (Linux: nomes no PATH; Windows: caminhos padrão em Program Files/LocalAppData) e abre `--profile-directory=<pasta> https://claude.ai/`.
- `ccn`: Linux tenta `x-terminal-emulator`, `gnome-terminal`, `konsole`, `xfce4-terminal`, `xterm`; Windows usa `wt` se existir, senão uma janela nova do PowerShell; em ambos remove `CLAUDE_CODE_*`, `CLAUDECODE`, `CLAUDE_PID`.
- Título da janela com perfil e e-mail.

### Detector

`detect.sh`/`detect.ps1` imprimem JSON:
- SO, shell atual, arquivos de inicialização existentes (`.bashrc`, `.zshrc`, `$PROFILE`), local do `claude` real e versão;
- se `~/.claude` existe e o e-mail logado nele;
- se `~/claude-profiles` existe e se tem `profiles.conf` (instalação da skill) ou não (instalação manual → parar);
- Windows: política de execução efetiva, se a pasta `_bin` já está no PATH do usuário e se o `claude` real está no PATH do usuário ou da máquina;
- navegadores Chromium encontrados e, para cada um, a lista `pasta → nome exibido` dos perfis (lida de `Local State`).

### Instalador

Não interativo; a skill monta a linha de comando a partir da conversa. Exemplo:

```
install.sh --profile pessoal=default:brave:Default \
           --profile trabalho=new:brave:"Profile 1" \
           --seed-from default --shared-memory no --shells bash
```

Faz, nesta ordem e sem nada destrutivo:
1. Cria `~/claude-profiles/_bin`, copia o runtime, escreve `profiles.conf`.
2. Cria a pasta de cada perfil novo; se `--seed-from`, copia `settings.json`, `CLAUDE.md`, `skills/`, `commands/`, `agents/`, `hooks/`, `statusline*` e `plugins/` do perfil-modelo, reescrevendo caminhos absolutos da pasta de origem para a nova dentro de `settings.json`. Nunca copia credenciais, `.claude.json`, `projects/` nem histórico.
3. Memória compartilhada (opcional): a pasta `projects/<chave-da-home>/memory` de cada perfil novo vira link para a do perfil padrão (Linux symlink; Windows junction, que não exige admin). Vale só para conversas abertas na pasta pessoal, como no sistema original; documentado.
4. Arquivos de shell: backup `<arquivo>.bak-claude-multi-account-<data>`, depois bloco entre `# BEGIN claude-multi-account` / `# END claude-multi-account` com o `source`/dot-source. Se o bloco já existe, substitui.
5. Windows: só se a skill passar `--add-to-path` (o usuário autorizou), prefixa `_bin` no PATH do usuário para os shims de cmd; só se passar `--set-execution-policy` (autorizado), aplica `RemoteSigned` em `CurrentUser`.
6. Gera `~/claude-profiles/MANUAL.md` no idioma da conversa (a skill passa o texto; o instalador só grava) — com a tabela conta → perfil → navegador e o dia a dia.
7. Imprime resumo em JSON para a skill conferir.

Reexecução: lê `profiles.conf` atual; `--add`, `--remove <nome>` (só tira do registro; a pasta fica, a menos que `--delete-folder` com confirmação explícita), `--rename`, `--set-browser`.

### Desinstalador

Remove o bloco dos arquivos de shell e a entrada do PATH; deixa `~/claude-profiles` e `~/.claude` intactos e diz onde estão. Apagar pastas de perfis só com confirmação explícita na conversa.

### A conversa (SKILL.md)

1. Rodar o detector; dizer em 2–3 linhas o que encontrou e o que vai fazer. Se instalação manual detectada → parar e explicar. Se instalação da skill → modo gerenciar.
2. Mostrar o e-mail da conta atual e perguntar o nome dela; perguntar quantas contas novas e o nome de cada uma (validar o formato).
3. Navegador, conta a conta: listar navegadores e perfis detectados (nome exibido, nunca a pasta crua para o usuário); explicar por que cada conta precisa de perfil próprio; impedir repetição; se faltar perfil, orientar a criar no navegador e rodar o detector de novo; “sem navegador” é válido.
4. Copiar skills/configurações da conta atual para as novas? (padrão sim). Memória compartilhada? (padrão não, explicar o alcance).
5. Windows: se política de execução impede o perfil, ou se o cmd não vai enxergar o wrapper, explicar e pedir autorização para cada mudança.
6. Mostrar o resumo do que será feito; após o “sim”, rodar o instalador.
7. Verificar num shell novo (`bash -ic 'type claude; ccl'`, `zsh -ic ...`, `powershell -NoProfile -Command ". <runtime>; ccl"`).
8. Passos que só o usuário faz: abrir um terminal novo; para cada conta nova, `claude <nome>` e `/login` com a conta certa; logar o claude.ai e a extensão em cada perfil de navegador com a conta correspondente; testar com `ccw <nome>`.
9. Avisar: uma conta lê os arquivos da outra (inclusive conversas), porque é o mesmo usuário do SO.

Idioma: a skill conversa no idioma do usuário; scripts e README principal em inglês; README.pt-BR.md em português.

## Testes

- `tests/test_runtime.sh`: HOME temporário, `claude` falso no PATH que imprime `CLAUDE_CONFIG_DIR` e argumentos; cobre seleção por nome/número, padrão sem variável, `-s`, `ccp`, `ccl` com e-mails falsos, perfil inexistente. Roda em bash e zsh.
- `tests/test_install.sh`: instalação limpa, reexecução (sem bloco duplicado, backup feito), seed com reescrita de caminho, sem cópia de credenciais, memória compartilhada, desinstalação.
- `tests/test_detect.sh`: `Local State` falsos de Chrome/Brave.
- Equivalentes em Pester-free PowerShell (`tests/test_runtime.ps1`, `test_install.ps1`) rodando em `pwsh` no Linux; partes exclusivas do Windows (PATH do usuário, política, shim cmd, junction) ficam sem teste automatizado e são declaradas assim.
- zsh e pwsh obtidos sem instalar no sistema (pacote extraído / tarball no scratchpad).

## Decisões após a revisão do builder (minhas, marcadas para o Francisco conferir)

- **Git Bash e WSL.** WSL é Linux para todos os efeitos (navegadores do lado Linux). Git Bash no Windows fica fora da v1: o wrapper não é instalado nele, e a skill diz isso ao usuário. Mas o Claude Code no Windows executa comandos pelo Git Bash, então o SKILL.md chama os scripts do Windows como `powershell -NoProfile -ExecutionPolicy Bypass -File <script>.ps1`.
- **Shim do cmd.** `ccl.cmd`, `ccb.cmd`, `ccw.cmd`, `ccn.cmd` e `new-claude-profile.cmd` chamam o `.ps1`. `ccp.cmd` é batch puro (`set CLAUDE_PROFILE=%1`), porque um processo filho não consegue mudar o ambiente do cmd. `claude.cmd` só é instalado se o `claude` real estiver no PATH do usuário, onde `_bin` pode vir antes. Se estiver no PATH da máquina, o cmd fica sem `claude <perfil>` e a skill orienta a usar o PowerShell ou o `ccw`. O PATH da máquina nunca é editado.
- **Chamadas não interativas.** No PowerShell, se a entrada está redirecionada, não foi passado perfil e nenhum perfil foi fixado, o wrapper repassa a chamada ao `claude` real sem mexer no ambiente. Assim, programas que chamam `claude` pelo PATH não caem em conta nenhuma por acidente. No bash/zsh isso não acontece porque funções só existem em shells interativos.
- **`CLAUDE_CONFIG_DIR` já definido.** O detector informa. Se a variável aponta para uma pasta, essa pasta entra como perfil nomeado com o caminho dela, e `~/.claude` só vira perfil se tiver login. A skill mostra onde está o `export` global e, só com autorização, comenta a linha (com backup). Sem isso o seletor seria sobrescrito.
- **Claude Desktop.** Só a aba Code, que é o Claude Code local. O chat comum roda na nuvem e não acessa o PC. O README diz isso.
- **Nomes de perfil** não podem colidir com subcomandos do `claude` (`mcp`, `config`, `doctor`, `update`, `install`, `migrate-installer`, `setup-token`, `plugin`, `default`).
- **Renomear** muda o nome no registro e também a pasta, se ela estiver em `~/claude-profiles` e não houver sessão aberta nela.
- **Seed** reescreve caminhos absolutos em `settings.json` e nos `.json` de `plugins/`.
- **PowerShell 5.1 e 7.** O bloco vai no `$PROFILE.CurrentUserAllHosts` de cada versão instalada.

## Fica para quem constrói

Formato exato do JSON do detector e da saída do instalador; texto do SKILL.md; detalhes de localização dos executáveis de navegador no Windows; nome do repositório no GitHub (publicar só com autorização do Francisco).
