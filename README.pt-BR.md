# claude-multi-account

Use várias contas Claude no mesmo computador ao mesmo tempo (por exemplo, trabalho e pessoal), sem precisar sair e entrar de novo. Uma skill do Claude Code conduz a configuração e faz o trabalho nos arquivos com scripts testados.

[English](README.md) · [Español](README.es.md)

## O que você ganha

- Uma pasta por conta, cada uma com login, histórico, skills e configurações próprios.
- Comandos no terminal:

| comando | o que faz |
|---|---|
| `claude trabalho` | abre o Claude Code na conta `trabalho` |
| `claude` | escolhe a conta numa lista (Enter = a última usada) |
| `ccp trabalho` | fixa `trabalho` neste terminal; `claude` sozinho vai direto para ela |
| `ccl` | lista as contas e quem está logado em cada uma |
| `ccb trabalho` | abre o perfil do navegador ligado a `trabalho`, no claude.ai |
| `ccw trabalho` | abre esse navegador e o Claude Code com `--chrome`, juntos |
| `ccn trabalho` | abre uma janela de terminal nova e limpa para `trabalho` |
| `new-claude-profile nome` | adiciona outra conta depois |

- Opcional: um perfil de navegador (Chrome, Brave, Edge ou Chromium) para cada conta, para que a extensão Claude in Chrome e a sessão do Claude Code fiquem sempre na mesma conta.
- **Contas que trabalham juntas.** Cada conta enxerga as conversas das outras, então você pode abrir um chat numa conta e pedir para o Claude retomar, continuar ou fazer um fork de uma conversa começada em outra. Ajuda muito em projetos grandes, divididos em vários chats e contas. Opcionalmente, todas as contas também podem compartilhar as mesmas notas de memória.

A conta que você já usa continua onde está (`~/.claude`). Nada se perde.

## Outras opções

O Claude Code ainda não troca de conta sozinho. O caminho comum é apontar `CLAUDE_CONFIG_DIR` para uma pasta diferente em cada conta, e já existem boas ferramentas da comunidade feitas em cima disso, como o [ai-profile-switch](https://github.com/ftery0/ai-profile-switch) (antigo claude-account-switch) e o [aisw](https://github.com/burakdede/aisw). Se você só precisa trocar de login no terminal, elas atendem bem.

Três coisas diferenciam este projeto (em dezembro de 2026):

- **Cada conta tem o próprio navegador.** A configuração liga cada conta a um perfil do navegador, e `ccw trabalho` abre esse navegador e o Claude Code com `--chrome` juntos. O Claude in Chrome guarda só um login por perfil do navegador, então sem isso a extensão e o terminal acabam facilmente em contas diferentes. As ferramentas acima não cuidam da parte do navegador.
- **O próprio Claude faz a configuração com você.** É uma skill do Claude Code, instalada com `/plugin`: você pede com suas palavras, o Claude pergunta os nomes e os perfis do navegador, mostra exatamente o que vai mudar e só então roda os scripts testados. Sem instalar outro runtime e sem decorar opções.
- **As conversas passam de uma conta para outra.** O ai-profile-switch mantém o histórico separado por perfil, de propósito. Aqui uma conta pode continuar o trabalho da outra, então trocar de conta no meio de um projeto não significa recomeçar do zero.

## Instalar

No Claude Code (no terminal ou na aba **Code** do app Claude Desktop), logado na conta que você já usa:

```
/plugin marketplace add gasperinifr/claude-multi-account
/plugin install multi-account@multi-account
```

Depois é só pedir: *"configura minhas contas Claude"*. A skill detecta o sistema, pergunta o nome de cada conta e qual perfil do navegador vai com ela, mostra o que vai mudar e instala depois do seu sim.

Sem o sistema de plugins: copie `skills/multi-account-setup` para `~/.claude/skills/`.

## O que muda no seu computador

- `~/claude-profiles/`: uma pasta por conta nova, os comandos em `_bin/`, a lista de contas em `profiles.conf` e o seu `MANUAL.md`.
- Um bloco de três linhas no `~/.bashrc` / `~/.zshrc` (Linux) ou no perfil do PowerShell (Windows), entre `# BEGIN claude-multi-account` e `# END claude-multi-account`. Sempre com backup antes.
- No Windows, só se você concordar: `~/claude-profiles/_bin` no começo do PATH do usuário (para o cmd) e a política de execução do PowerShell em RemoteSigned para o seu usuário.

Logins, conversas e credenciais nunca são copiados entre contas.

## Desfazer

Peça ao Claude: *"desinstala a configuração de várias contas"*. Ele remove o bloco dos arquivos do shell (e a entrada do PATH no Windows) e mantém as pastas das contas.

## Limites

- Linux (bash, zsh, inclusive WSL) e Windows (PowerShell, cmd). macOS, fish e Git Bash ainda não.
- Os scripts do Windows foram testados com PowerShell 7 no Linux; as partes exclusivas do Windows (PATH do usuário, política de execução, atalhos do cmd, junções de pasta) **ainda não foram testadas num Windows de verdade**.
- Claude Desktop: só a aba Code roda a skill, e os comandos são de terminal. O chat comum roda na nuvem e não acessa o seu computador.
- O compartilhamento de conversas vem de todas as contas ficarem no mesmo usuário do sistema, então não é isolamento: cada conta consegue ler os arquivos das outras. Se isso importa (por exemplo, dados de clientes na conta do trabalho), use um usuário do sistema para cada conta.

## Desenvolvimento

`bash tests/run_all.sh` roda tudo (precisa de `zsh` e `pwsh`, ou `ZSH_BIN` / `PWSH_BIN` apontando para eles). Cenários de avaliação da skill em `evals/`. Design e plano em `docs/superpowers/`.

Licença MIT.
