# mango-scripts

Scripts para automação do [MangoWC](https://mangowm.github.io): gerenciamento de inatividade, protetor de tela, perfis de energia, GameMode, sessões de jogos e atividade de controle Xbox.

Este repositório é separado do repositório [Minhas-Paradas](https://github.com/V0LtagE1z/Minhas-Paradas), que contém a minha [config.conf](https://github.com/V0LtagE1z/Minhas-Paradas/blob/main/config.conf) do MangoWC, e do repositório [quickshell-mango](https://github.com/V0LtagE1z/quickshell-mango), que contém as minhas personalizações da interface [Quickshell](https://quickshell.org).

## Estrutura

```text
mango-scripts/
├── bin/
│   ├── gamemode-ppd-profile
│   ├── mango-clonehero-session-watch
│   ├── mango-game-session
│   ├── mango-gamepad-activity.py
│   ├── mango-idle-manager
│   ├── mango-idle-power
│   └── mango-screensaver
├── config/
│   └── gamemode.ini
├── docs/
│   └── steam-launch-options.txt
├── systemd/user/
│   ├── mango-clonehero-session-watch.service
│   └── mango-gamepad-activity.service
├── tests/
│   └── test-mango-clonehero-session-watch.sh
├── install.sh
└── README.md
```

## Comportamento

### Inatividade do desktop

O `mango-idle-manager` inicia o `swayidle` com os seguintes tempos:

| Tempo sem atividade | Ação |
| ------------------: | ----- |
| 5 minutos | Inicia o vídeo de protetor de tela e aplica o perfil de economia de energia. |
| 20 minutos | Desliga a saída `DP-1`. |
| 30 minutos | Solicita suspensão pelo systemd. |

Atividade de teclado/mouse e eventos sintéticos `KEY_WAKEUP` reiniciam os temporizadores do `swayidle`.

### Controle Xbox

`mango-gamepad-activity.py` acompanha o dispositivo `evdev` configurado em `DEVICE_PATH`, converte pressionamentos de botões e movimentos significativos de eixos em `KEY_WAKEUP` por meio do `ydotool` e tenta novamente a cada 3 segundos quando o controle desaparece.

O limiar atual dos eixos é 8% do intervalo reportado pelo dispositivo. O intervalo mínimo entre eventos sintéticos é 350 ms.

O serviço de usuário `mango-gamepad-activity.service` inicia o monitor automaticamente e depende de `ydotool.service`.

### GameMode e perfis de energia

O `gamemode.ini` encaminha os hooks `start` e `end` para `mango-game-session`.

- `gamemode-ppd-profile start` salva o perfil atual, marca `gamemode-ppd-active` e seleciona `performance`.
- O `mango-idle-manager` verifica essa marca antes de executar cada ação de inatividade. Enquanto ela existe, protetor de tela, desligamento do monitor e suspensão automática são ignorados.
- `mango-game-session` encerra o protetor, liga `DP-1` e envia `KEY_WAKEUP` ao iniciar/encerrar a sessão.
- Ao terminar, `gamemode-ppd-profile end` remove o estado e restaura o perfil anterior, respeitando alterações manuais.

### Clone Hero Launcher

O serviço de usuário `mango-clonehero-session-watch.service` integra o [Clone Hero](https://clonehero.net/) iniciado pelo Clone Hero Launcher, sem exigir parâmetros especiais no launcher e sem modificar arquivos da instalação do jogo.

O `mango-clonehero-session-watch`:

1. Procura processos com o nome `clonehero` e confere o caminho real de `/proc/<pid>/exe` para não identificar outro executável com o mesmo nome.
2. Consulta `gamemoded --status=PID` antes de usar `gamemoded --request=PID`. O comando `--request` alterna o estado do cliente; por isso, não deve ser chamado novamente para um PID já registrado.
3. Confirma o registro de cada novo PID, incluindo processos substitutos criados durante recarregamentos do Unity.
4. Executa o monitoramento da sessão sob `systemd-inhibit --what=sleep --mode=block`. O bloqueio continua ativo enquanto houver um processo correspondente e só é liberado depois de uma pequena janela de tolerância sem processos, evitando interrupção durante a troca de PID.
5. Continua ativo em segundo plano para detectar a próxima partida.

O monitor não substitui `gamemode-ppd-profile` nem os hooks existentes. Quando o GameMode inicia a sessão, os hooks atuais continuam responsáveis pelo perfil de energia, protetor de tela e atividade do MangoWC.

O caminho padrão monitorado é `~/Games/Clone Hero/clonehero`. O monitor mantém uma tolerância de 5 segundos sem processos para absorver recarregamentos do Unity; esse intervalo pode ser ajustado com `CLONEHERO_EXIT_GRACE`. Para outra instalação, configure `CLONEHERO_GAME_EXE` na unidade de usuário:

```sh
systemctl --user edit mango-clonehero-session-watch.service
```

Adicione:

```ini
[Service]
Environment="CLONEHERO_GAME_EXE=%h/Games/Outra Pasta/clonehero"
```

Depois aplique a alteração:

```sh
systemctl --user daemon-reload
systemctl --user restart mango-clonehero-session-watch.service
```

### Steam

Para outros jogos iniciados pela Steam, use nas opções de inicialização:

```text
systemd-inhibit --what=sleep --mode=block --why="Jogo em execução" gamemoderun %command%
```

Uma cópia dessa linha está em `docs/steam-launch-options.txt`. Essa integração é independente do monitor específico do Clone Hero.

## Dependências

Pacotes/comandos usados em tempo de execução:

- `swayidle`
- `wlopm` (MangoWC)
- `systemd`, `systemctl` e `systemd-inhibit`
- `ydotool` e a unidade de usuário `ydotool.service`
- `gamemode` / `gamemoded`
- `power-profiles-daemon` (`powerprofilesctl`)
- `pgrep` (procps-ng; utilizado pelo `mango-idle-manager` para verificar se o `swaylock` já está ativo e pelo monitor do Clone Hero para localizar processos).
- `readlink` (coreutils; utilizado pelo monitor do Clone Hero para verificar o caminho real do executável).
- `swaylock` (bloqueio automático da sessão pelo `mango-idle-manager`).
- `python` e `python-evdev`
- `mpv` (vídeo do protetor de tela)
- `flock` (util-linux)

Para diagnóstico opcional: `libinput-tools` (`libinput debug-events`).

## Configurações específicas desta máquina

Os seguintes valores refletem a máquina onde os scripts foram validados e podem precisar de ajuste em outro equipamento:

- Saída do monitor: `DP-1` em `mango-idle-manager` e `mango-game-session`.
- Vídeo do protetor: `/home/gustavo/Videos/Screensavers/Screensaver 1.mp4` em `mango-screensaver`.
- Controle: caminho persistente `/dev/input/by-id/usb-Microsoft_Controller_3032373130303438363334333033-event-joystick` em `mango-gamepad-activity.py`.
- Clone Hero: `~/Games/Clone Hero/clonehero` por padrão em `mango-clonehero-session-watch`; pode ser alterado com `CLONEHERO_GAME_EXE`.
- Caminhos de instalação: `~/.local/bin`, `~/.config/gamemode.ini` e `~/.config/systemd/user`.

O caminho do controle inclui o identificador do dispositivo atualmente conectado por USB. Uma conexão Bluetooth ou outro controle exigirá atualizar `DEVICE_PATH` e testar novamente.

## Instalação

A partir da raiz do repositório:

```sh
./install.sh
```

O instalador cria backups com sufixo de data/hora antes de substituir arquivos existentes, instala os executáveis e as unidades de usuário, recarrega o systemd e habilita os serviços necessários.

Na migração do monitor de Clone Hero instalado separadamente, o instalador:

- para e desabilita `clonehero-session-watch.service`;
- cria backups do serviço antigo e de `~/.local/bin/clonehero-session-watch`, se existirem;
- remove os caminhos antigos ativos;
- instala e habilita `mango-clonehero-session-watch.service`.

O instalador não modifica o diretório do Clone Hero. O `mango-idle-manager` continua sendo iniciado pelo autostart do MangoWC. A configuração atual da máquina contém:

```ini
exec_once=/home/gustavo/.local/bin/mango-idle-manager
```

A configuração do MangoWC é mantida no repositório separado de configuração.

> Antes de instalar em outra máquina, revise os caminhos específicos listados acima. Ao substituir `gamemode.ini`, integre a seção `[custom]` a outras configurações locais que precisem ser preservadas.

## Diagnóstico

Estado dos serviços:

```sh
systemctl --user status mango-clonehero-session-watch.service --no-pager
systemctl --user status mango-gamepad-activity.service --no-pager
```

Logs do monitor do Clone Hero:

```sh
journalctl --user -u mango-clonehero-session-watch.service -f
```

Com o Clone Hero aberto, confira o PID e o registro no GameMode:

```sh
pid=$(pgrep -n -x clonehero)
gamemoded --status="$pid"
systemd-inhibit --list --no-pager
```

O resultado esperado do GameMode contém `gamemode is active and [PID] registered`. A lista do systemd deve mostrar um inhibitor com o motivo `Clone Hero em execução` e modo `block`.

## Validação

Valide os scripts shell:

```sh
for script in bin/gamemode-ppd-profile bin/mango-clonehero-session-watch bin/mango-game-session bin/mango-idle-manager bin/mango-idle-power bin/mango-screensaver install.sh tests/test-mango-clonehero-session-watch.sh; do
    bash -n "$script" || exit 1
done
```

Execute os testes do monitor (não iniciam jogos nem alteram o GameMode do sistema):

```sh
bash tests/test-mango-clonehero-session-watch.sh
```

Valide Python:

```sh
python -m py_compile bin/mango-gamepad-activity.py
```

Valide as unidades (quando `systemd-analyze` estiver disponível):

```sh
systemd-analyze --user verify systemd/user/mango-gamepad-activity.service systemd/user/mango-clonehero-session-watch.service
```

## Desinstalação

Para remover somente a integração do Clone Hero:

```sh
systemctl --user disable --now mango-clonehero-session-watch.service
rm -- "$HOME/.local/bin/mango-clonehero-session-watch" "$HOME/.config/systemd/user/mango-clonehero-session-watch.service"
systemctl --user daemon-reload
```

Os backups criados pelo instalador permanecem no mesmo diretório dos arquivos originais e podem ser restaurados manualmente, se necessário.

## Estado e segurança

Os arquivos de estado são criados em `$XDG_RUNTIME_DIR` e não pertencem ao repositório. Os scripts de perfil usam `umask 077` e `flock` para serializar alterações concorrentes.

Backups criados antes de atualizações devem permanecer fora do repositório; o `.gitignore` ignora nomes `*.backup*` e caches Python.

## Desenvolvimento

Este repositório contém as versões implantadas na máquina principal. Faça alterações primeiro aqui, valide os scripts, instale e teste. Não atualize automaticamente a `config.conf` do MangoWC do [Minhas-Paradas](https://github.com/V0LtagE1z/Minhas-Paradas) nem [quickshell-mango](https://github.com/V0LtagE1z/quickshell-mango): são projetos separados.

## Licença

Ainda não há arquivo de licença.
