# Carioca RP — pacotes externos

Este repositório guarda os pacotes de conteúdo do **Carioca RP** para o
download obrigatório ao entrar no jogo. O APK é leve (sem os assets da
cidade); ao abrir, o jogo baixa daqui, salva no celular e só então monta
o mundo.

## Pacotes da v1.2.0

| Pacote | Conteúdo | Tamanho do `.pck` |
|---|---|---|
| `cidade.pck` | prédios, ruas, favela, porto, estação, carros, texturas, interface | 13.718.224 bytes |
| `skins.pck` | personagem do jogador e NPC feminina | 4.006.496 bytes |
| `animacoes.pck` | animações extras (acenar, telefone, emotes) | 132.960 bytes |
| `audios.pck` | mar, rua, trem, buzina, passos e cliques | 615.968 bytes |

Total: cerca de **18,5 MB** de pacotes.

## Por que arquivos `.b64` em partes?

A integração do GitHub usada pelo Muse não cria Release nem anexa
arquivo binário. Então cada `.pck` foi dividido em partes de texto
base64 em `packs/` (ex.: `cidade.pck.b64.013` … `cidade.pck.b64.013`).
O jogo baixa as partes listadas no `manifest.json`, decodifica, monta o
`.pck` em `user://packs/` (pasta do próprio app, sem pedir acesso total
ao celular) e carrega com `ProjectSettings.load_resource_pack`.

Na primeira vez precisa de internet. Depois os pacotes ficam salvos no
celular e o jogo entra direto (ele confere o tamanho de cada pacote;
se faltar ou estiver errado, baixa de novo).

## Como publicar uma versão nova

1. No projeto Godot, exportar os pacotes com os presets
   `PackCidade`, `PackSkins`, `PackAnimacoes` e `PackAudios`
   (`godot --headless --export-pack PackCidade packs/cidade.pck` etc.).
2. Dividir cada `.pck` em partes base64 de até 1,5 MB e atualizar
   `manifest.json` (versão, tamanhos, SHA-256 e lista de partes).
3. Subir `manifest.json`, este README e `packs/` neste repositório.
4. Gerar o APK leve com o preset `Android` (ele exclui os assets e já
   traz o manifesto novo embutido).

Se um dia os pacotes forem para uma **Release** do GitHub, basta trocar
o `base_url` do manifesto para a URL da Release e remover
`parts`/`encoding` de cada pacote — o jogo também baixa `.pck` direto.

Só publicar assets com licença livre verificada (Kenney, Quaternius,
Poly Haven e Freesound CC0 — ver CREDITOS no projeto do jogo).
