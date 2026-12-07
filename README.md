# Supermercado Idle

Jogo de gerenciamento de supermercado em câmera isométrica, feito em **Godot 4.7**
(renderer *Compatibility*, pensado para celular).

Os clientes entram sozinhos, pegam uma **cestinha** (até 2 itens) ou um **carrinho**
(3 ou mais), passam nas prateleiras, freezers, hortifrúti e padaria, fazem fila no
caixa, pagam e vão embora. Você administra: repõe estoque, amplia os móveis, libera
setores novos e compra melhorias.

## Como jogar

| Ação | Celular | PC (editor) |
|---|---|---|
| Mover a câmera | arrastar com 1 dedo | arrastar com botão esquerdo |
| Zoom | pinça com 2 dedos | roda do mouse |
| Selecionar um móvel | tocar nele | clicar nele |

- **Repor**: enche o estoque do móvel (você paga o custo de cada unidade).
- **Ampliar**: aumenta a capacidade do móvel.
- **Liberar**: os freezers, o hortifrúti e a padaria começam bloqueados.
- **Marketing**: os clientes chegam com mais frequência.
- **Repositor**: repõe sozinho o que estiver acabando.

O progresso é salvo automaticamente (`user://save.cfg`), inclusive quando o app vai
para segundo plano no Android.

## Instalar no celular (APK)

A cada `push`, o GitHub Actions gera um APK de debug:

1. Vá em **Releases** no GitHub e abra a pré-release **demo**.
2. Baixe `supermercado-idle.apk` direto pelo celular.
3. Permita "instalar apps de fontes desconhecidas" quando o Android pedir.

O APK também fica como *artifact* na aba **Actions** de cada execução.

## Estrutura

```
scenes/
  mercado.tscn            cena principal (monte o layout aqui, no editor)
  caixa.tscn              caixa registradora + operador + fila
  estacao_cestas.tscn     onde o cliente pega cestinha/carrinho
  expositores/            gôndolas, freezers, hortifrúti, padaria
entities/
  cliente.tscn            o NPC cliente
scripts/
  GameManager.gd          autoload: dinheiro, melhorias, save/load
  mercado.gd              orquestrador: grade A*, spawner, repositor, toque -> HUD
  construtor_loja.gd      @tool: monta piso, paredes, cercas e porta por código
  expositor.gd            qualquer móvel que vende algo (data-driven)
  caixa.gd                fila e atendimento
  cliente.gd              máquina de estados do cliente
  camera_iso.gd           câmera isométrica: pan, zoom, toque
  hud.gd                  interface montada por código
  grade.gd                conversão mundo <-> células da grade
  teste_fumaca.gd         teste automático rodado no CI
```

### Decisões de arquitetura

- **Navegação em grade (`AStarGrid2D`) em vez de NavigationMesh.** A loja é feita de
  ladrilhos 1x1. A grade é montada sozinha a partir do campo `tamanho` de cada móvel,
  não precisa de "bake" no editor e é leve no celular.
- **Clientes não são corpos físicos.** Eles seguem o caminho calculado. Isso é mais
  barato e evita clientes se empurrando.
- **Expositor data-driven.** Um único script; cada móvel só muda os valores no
  Inspetor (`preco`, `capacidade`, `custo_desbloqueio`, `tamanho`...).
- **Caixa como mediador da fila.** Os clientes não conversam entre si. O caixa diz a
  vaga de cada um e chama o próximo.
- **Sinais (Observer).** A HUD só escuta `GameManager` e `Expositor`. Ela nunca
  altera dinheiro ou estoque diretamente.

### Como adicionar um móvel novo

1. Duplique uma cena de `scenes/expositores/` e troque o modelo.
2. Ajuste no Inspetor: `id` (único!), `nome_produto`, `preco`, `tamanho`...
3. Posicione os `Marker3D` `Ponto*` na frente do móvel (é onde o cliente para).
4. Instancie dentro de `Mercado/Expositores` em `mercado.tscn`, alinhado à grade
   (largura ímpar: centro em `x.5`; largura par: centro em `x.0`).

## Teste automático

```bash
godot --headless --path . -- --smoke-test
```

Esse comando roda o jogo 8x acelerado por 240 segundos simulados e falha se um
cliente travar, se faltar caminho até algum móvel ou se poucos clientes forem
atendidos.

## Assets

Modelos 3D: [Kenney Mini Market](https://kenney.nl/assets/mini-market) (CC0).
