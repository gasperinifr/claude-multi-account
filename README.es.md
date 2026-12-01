# claude-multi-account

Usa varias cuentas de Claude en la misma computadora al mismo tiempo (por ejemplo, trabajo y personal), sin cerrar sesión y volver a entrar. Una skill de Claude Code te guía en la configuración y hace el trabajo en los archivos con scripts probados.

[English](README.md) · [Português](README.pt-BR.md)

## Qué obtienes

- Una carpeta por cuenta, cada una con su propio inicio de sesión, historial, skills y configuración.
- Comandos en la terminal:

| comando | qué hace |
|---|---|
| `claude trabajo` | abre Claude Code en la cuenta `trabajo` |
| `claude` | elige una cuenta de una lista (Enter = la última usada) |
| `ccp trabajo` | fija `trabajo` en esta terminal; `claude` solo va directo a ella |
| `ccl` | lista las cuentas y quién tiene la sesión iniciada en cada una |
| `ccb trabajo` | abre el perfil del navegador vinculado a `trabajo`, en claude.ai |
| `ccw trabajo` | abre ese navegador y Claude Code con `--chrome`, juntos |
| `ccn trabajo` | abre una ventana de terminal nueva y limpia para `trabajo` |
| `new-claude-profile nombre` | agrega otra cuenta más adelante |

- Opcional: un perfil de navegador (Chrome, Brave, Edge o Chromium) para cada cuenta, para que la extensión Claude in Chrome y la sesión de Claude Code estén siempre en la misma cuenta.
- **Cuentas que trabajan juntas.** Cada cuenta ve las conversaciones de las otras, así que puedes abrir un chat en una cuenta y pedirle a Claude que retome, continúe o bifurque una conversación empezada en otra. Muy útil en proyectos grandes repartidos en varios chats y cuentas. Opcionalmente, todas las cuentas también pueden compartir las mismas notas de memoria.

La cuenta que ya usas se queda donde está (`~/.claude`). No se pierde nada.

## Otras opciones

Claude Code todavía no cambia de cuenta por sí solo. El camino habitual es apuntar `CLAUDE_CONFIG_DIR` a una carpeta distinta para cada cuenta, y ya hay buenas herramientas de la comunidad hechas sobre eso, como [ai-profile-switch](https://github.com/ftery0/ai-profile-switch) (antes claude-account-switch) y [aisw](https://github.com/burakdede/aisw). Si solo necesitas cambiar de sesión en la terminal, cumplen bien.

Tres cosas distinguen a este proyecto (a diciembre de 2026):

- **Cada cuenta tiene su propio navegador.** La configuración vincula cada cuenta a un perfil del navegador, y `ccw trabajo` abre ese navegador y Claude Code con `--chrome` a la vez. Claude in Chrome solo guarda un inicio de sesión por perfil del navegador, así que sin esto la extensión y la terminal terminan fácilmente en cuentas distintas. Las herramientas de arriba no se ocupan del lado del navegador.
- **El propio Claude hace la configuración contigo.** Es una skill de Claude Code, instalada con `/plugin`: lo pides con tus palabras, Claude pregunta los nombres y los perfiles del navegador, muestra exactamente lo que va a cambiar y solo entonces ejecuta los scripts probados. Sin instalar otro runtime y sin memorizar opciones.
- **Las conversaciones pasan de una cuenta a otra.** ai-profile-switch mantiene el historial separado por perfil, a propósito. Aquí una cuenta puede continuar el trabajo de la otra, así que cambiar de cuenta a mitad de un proyecto no significa empezar de cero.

## Instalar

En Claude Code (en la terminal o en la pestaña **Code** de la app Claude Desktop), con la sesión iniciada en la cuenta que ya usas:

```
/plugin marketplace add gasperinifr/claude-multi-account
/plugin install multi-account@multi-account
```

Después solo pide: *"configura mis cuentas de Claude"*. La skill detecta tu sistema, te pide un nombre para cada cuenta y qué perfil del navegador va con ella, te muestra lo que va a cambiar e instala cuando dices que sí.

Sin el sistema de plugins: copia `skills/multi-account-setup` a `~/.claude/skills/`.

## Qué cambia en tu computadora

- `~/claude-profiles/`: una carpeta por cada cuenta nueva, los comandos en `_bin/`, la lista de cuentas en `profiles.conf` y tu `MANUAL.md` personal.
- Un bloque de tres líneas en `~/.bashrc` / `~/.zshrc` (Linux) o en tu perfil de PowerShell (Windows), entre `# BEGIN claude-multi-account` y `# END claude-multi-account`. Siempre con una copia de respaldo antes de cada cambio.
- En Windows, solo si estás de acuerdo: `~/claude-profiles/_bin` al principio del PATH de tu usuario (para cmd) y la política de ejecución de PowerShell en RemoteSigned para tu usuario.

Los inicios de sesión, las conversaciones y las credenciales nunca se copian entre cuentas.

## Deshacer

Pídele a Claude: *"desinstala la configuración de varias cuentas"*. Quita el bloque de los archivos de la shell (y la entrada del PATH en Windows) y conserva las carpetas de las cuentas, así que no se pierde nada.

## Límites

- Linux (bash, zsh, incluido WSL) y Windows (PowerShell, cmd). macOS, fish y Git Bash todavía no.
- Los scripts de Windows se probaron con PowerShell 7 en Linux; las partes exclusivas de Windows (PATH del usuario, política de ejecución, atajos de cmd, uniones de carpetas) **todavía no se probaron en un Windows real**. Los reportes son bienvenidos.
- Claude Desktop: solo su pestaña Code puede ejecutar la skill, y los comandos son de terminal. El chat normal corre en la nube y no puede tocar tu computadora.
- Compartir conversaciones viene de que todas las cuentas viven en el mismo usuario del sistema, así que no es aislamiento: cada cuenta puede leer los archivos de las otras. Si eso importa (por ejemplo, datos de clientes en la cuenta del trabajo), usa un usuario del sistema por cuenta.

## Desarrollo

`bash tests/run_all.sh` ejecuta todo (necesita `zsh` y `pwsh`, o `ZSH_BIN` / `PWSH_BIN` apuntando a ellos). Escenarios de evaluación de la skill en `evals/`. Diseño y plan en `docs/superpowers/`.

Licencia MIT.
