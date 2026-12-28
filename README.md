# mango-scripts

Scripts para automação do [MangoWC](https://mangowm.github.io): gerenciamento de inatividade, protetor de tela, perfis de energia, GameMode e atividade de controle Xbox.

Este repositório é separado do repositório [Minhas-Paradas](https://github.com/V0LtagE1z/Minhas-Paradas) que contém a minha [config.conf](https://github.com/V0LtagE1z/Minhas-Paradas/blob/main/config.conf) do MangoWC e do repositório [quickshell-mango](https://github.com/V0LtagE1z/quickshell-mango) que contém as minhas personalizações da interface [Quickshell](https://quickshell.org).

## Estrutura

```text
mango-scripts/
├── bin/
│   ├── gamemode-ppd-profile
│   ├── mango-game-session
│   ├── mango-gamepad-activity.py
│   ├── mango-idle-manager
│   ├── mango-idle-power
│   └── mango-screensaver
├── config/
│   └── gamemode.ini
├── docs/
│   └── steam-launch-options.txt
└── systemd/user/
    └── mango-gamepad-activity.service
```

## Comportamento atual

### Inatividade do desktop

O `mango-idle-manager` inicia o `swayidle` com os seguintes tempos:

| Tempo sem atividade | Ação                                                                         |
| ------------------: | ---------------------------------------------------------------------------- |
|           5 minutos | Inicia o vídeo de protetor de tela e aplica o perfil de economia de energia. |
|          20 minutos | Desliga a saída `DP-1`.                                                      |
|          30 minutos | Solicita suspensão pelo systemd.                                             |

Atividade de teclado/mouse e eventos sintéticos `KEY_WAKEUP` reiniciam os temporizadores do `swayidle`.

### Controle Xbox

`mango-gamepad-activity.py` acompanha o dispositivo `evdev` configurado em `DEVICE_PATH`, converte pressionamentos de botões e movimentos significativos de eixos em `KEY_WAKEUP` por meio do `ydotool` e tenta novamente a cada 3 segundos quando o controle desaparece.

O limiar atual dos eixos é 8% do intervalo reportado pelo dispositivo. O intervalo mínimo entre eventos sintéticos é 350 ms.

O serviço de usuário `mango-gamepad-activity.service` inicia o monitor automaticamente e depende de `ydotool.service`.

### GameMode e jogos

O `gamemode.ini` encaminha os hooks `start` e `end` para `mango-game-session`.

- `gamemode-ppd-profile start` salva o perfil atual, marca `gamemode-ppd-active` e seleciona `performance`.
- O `mango-idle-manager` verifica essa marca antes de executar cada ação de inatividade. Enquanto ela existe, protetor de tela, desligamento do monitor e suspensão automática são ignorados.
- `mango-game-session` encerra o protetor, liga `DP-1` e envia `KEY_WAKEUP` ao iniciar/encerrar a sessão.
- Ao terminar, `gamemode-ppd-profile end` remove o estado e restaura o perfil anterior, respeitando alterações manuais.

Para bloquear a suspensão pelo systemd durante a execução do jogo, use nas opções de inicialização da Steam:

```text
systemd-inhibit --what=sleep --mode=block --why="Jogo em execução" gamemoderun %command%
```

Uma cópia dessa linha está em `docs/steam-launch-options.txt`.

## Dependências

Pacotes/comandos usados em tempo de execução:

- `swayidle`
- `wlopm` (MangoWC)
- `systemd` e `systemd-inhibit`
- `ydotool` e a unidade de usuário `ydotool.service`
- `gamemode` / `gamemoded`
- `power-profiles-daemon` (`powerprofilesctl`)
- `python` e `python-evdev`
- `mpv` (vídeo do protetor de tela)
- `flock` (util-linux)

Para diagnóstico opcional: `libinput-tools` (`libinput debug-events`).

## Configurações específicas desta máquina

Os seguintes valores refletem a máquina onde os scripts foram validados e podem precisar de ajuste em outro equipamento:

- Saída do monitor: `DP-1` em `mango-idle-manager` e `mango-game-session`.
- Vídeo do protetor: `/home/gustavo/Videos/Screensavers/Screensaver 1.mp4` em `mango-screensaver`.
- Controle: caminho persistente `/dev/input/by-id/usb-Microsoft_Controller_3032373130303438363334333033-event-joystick` em `mango-gamepad-activity.py`.
- Caminhos de instalação: `~/.local/bin`, `~/.config/gamemode.ini` e `~/.config/systemd/user`.

O caminho do controle inclui o identificador do dispositivo atualmente conectado por USB. Uma conexão Bluetooth ou outro controle exigirá atualizar `DEVICE_PATH` e testar novamente.

## Instalação manual

A partir da raiz do repositório, instale os executáveis:

```sh
install -Dm700 bin/gamemode-ppd-profile "$HOME/.local/bin/gamemode-ppd-profile"
install -Dm700 bin/mango-game-session "$HOME/.local/bin/mango-game-session"
install -Dm700 bin/mango-gamepad-activity.py "$HOME/.local/bin/mango-gamepad-activity.py"
install -Dm700 bin/mango-idle-manager "$HOME/.local/bin/mango-idle-manager"
install -Dm700 bin/mango-idle-power "$HOME/.local/bin/mango-idle-power"
install -Dm755 bin/mango-screensaver "$HOME/.local/bin/mango-screensaver"
install -Dm644 systemd/user/mango-gamepad-activity.service "$HOME/.config/systemd/user/mango-gamepad-activity.service"
install -Dm600 config/gamemode.ini "$HOME/.config/gamemode.ini"
```

Ative/atualize os serviços de usuário:

```sh
systemctl --user daemon-reload
systemctl --user enable --now ydotool.service
systemctl --user enable --now mango-gamepad-activity.service
```

O `mango-idle-manager` é iniciado pelo autostart do MangoWC. A configuração atual da máquina contém:

```ini
exec_once=/home/gustavo/.local/bin/mango-idle-manager
```

A configuração do MangoWC é mantida no repositório separado de configuração.

> Antes de instalar em outra máquina, revise os caminhos específicos listados acima. Ao substituir `gamemode.ini`, integre a seção `[custom]` a outras configurações locais que precisem ser preservadas.

## Validação

Valide os scripts shell:

```sh
for script in bin/gamemode-ppd-profile bin/mango-game-session bin/mango-idle-manager bin/mango-idle-power bin/mango-screensaver; do
    sh -n "$script" || exit 1
done
```

Valide Python:

```sh
python -m py_compile bin/mango-gamepad-activity.py
```

Valide a unidade (quando `systemd-analyze` estiver disponível):

```sh
systemd-analyze --user verify systemd/user/mango-gamepad-activity.service
```

## Estado e segurança

Os arquivos de estado são criados em `$XDG_RUNTIME_DIR` e não pertencem ao repositório. Os scripts de perfil usam `umask 077` e `flock` para serializar alterações concorrentes.

Backups criados antes de atualizações devem permanecer fora do repositório; o `.gitignore` ignora nomes `*.backup*` e caches Python.

## Desenvolvimento

Este repositório contém as versões implantadas na máquina principal. Faça alterações primeiro aqui, valide os scripts, instale e teste. Não atualize automaticamente a config.conf do MangoWC do [Minhas-Paradas](https://github.com/V0LtagE1z/Minhas-Paradas) nem [quickshell-mango](https://github.com/V0LtagE1z/quickshell-mango): são projetos separados.

## Licença

Ainda não há arquivo de licença.
