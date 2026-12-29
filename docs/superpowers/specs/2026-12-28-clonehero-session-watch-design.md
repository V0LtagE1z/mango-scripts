# Clone Hero session monitor — design

## Intent

Integrar o Clone Hero Launcher aos scripts do Mango sem modificar a instalação do jogo. Quando o Clone Hero estiver aberto, registrar seu processo real no GameMode e manter um inhibitor de suspensão do systemd até que todos os processos correspondentes terminem. Os componentes ficam fora do diretório do jogo, para sobreviver às atualizações.

## Goals

- Detectar o executável real por meio de `/proc/<pid>/exe` e comparação de caminho canônico.
- Acompanhar trocas de PID/reloads do Unity.
- Consultar `gamemoded --status=PID` antes de `gamemoded --request=PID`, pois `--request` alterna o estado.
- Manter `systemd-inhibit --what=sleep --mode=block` enquanto existir ao menos um processo correspondente.
- Liberar o inhibitor automaticamente após a saída do último processo.
- Integrar o monitor à estrutura `bin/` e `systemd/user/`, ao `install.sh` e ao README.
- Migrar com segurança o serviço independente anteriormente instalado, mantendo backups.

## Non-goals

- Não modificar binários, dados Unity, configurações do launcher ou arquivos dentro da pasta do Clone Hero.
- Não alterar `config/gamemode.ini`, `mango-game-session`, `gamemode-ppd-profile` ou `mango-idle-manager`.
- Não criar outro gerenciador de perfil de energia.

## Approaches considered

1. **Monitor independente de usuário (selecionado).** Observa o executável real, solicita GameMode por PID e mantém o inhibitor sob um serviço systemd. É independente do launcher e das atualizações do jogo.
2. **Substituir/envolver o executável.** Rejeitado porque atualizações podem substituir o arquivo e quebrar a integração.
3. **Usar parâmetros de inicialização ou exportar variáveis no launcher.** Rejeitado porque o campo executa um comando anterior ao jogo e não garante que um wrapper ou ambiente seja herdado pelo processo real.

## Architecture

- `bin/mango-clonehero-session-watch`: monitor com modos `watch`, `--hold` e `--once`.
- `systemd/user/mango-clonehero-session-watch.service`: serviço de usuário habilitado no login.
- Caminho padrão: `$HOME/Games/Clone Hero/clonehero`; permite sobrescrita por `CLONEHERO_GAME_EXE`.
- Descoberta por `pgrep -x clonehero` seguida de validação de `/proc/<pid>/exe`.
- GameMode é consultado antes da operação de alternância e confirmado após o pedido.
- O serviço mantém `systemd-inhibit` ativo durante a sessão; uma janela curta de tolerância absorve a troca de PID do Unity.
- `install.sh` desativa o serviço legado, faz backup de seus arquivos e instala/ativa a unidade gerenciada pelo repositório.
- Testes usam procfs e comandos simulados, sem afetar a sessão real.

## Constraints and safety

- A instalação não requer root.
- O instalador mantém a convenção de backup antes de substituir arquivos.
- Falha ao registrar GameMode não pode liberar o inhibitor enquanto o jogo estiver ativo.
- A unidade continua monitorando depois que uma sessão termina.
- O monitor não altera a instalação nem as configurações do Clone Hero.
