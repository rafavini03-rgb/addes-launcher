# Addes Launcher

Instala e atualiza meus apps no Windows, no Linux (BookwormPup64) e no Android. As [Releases](../../releases) daqui são só as do launcher; cada app fica nas Releases do próprio repositório.

O launcher lê as versões do `versoes.json`, no ramo `versoes`. Um robô (`.github/workflows/versoes.yml`) o refaz a cada 15 minutos mais ou menos, com as Releases de todos os apps do `loja/apps.json`. Para não esperar, rode o `Versoes` na aba Actions.

## Incluir um app

Em `loja/apps.json`:

```json
{ "nome": "Meu App", "descricao": "O que ele faz.", "cor": "#3A86FF", "repositorio": "rafavini03-rgb/meu_app" }
```

O repositório precisa ser **público**. Ícone (`icone`) e `"emBreve": true` são opcionais.

## Publicar uma versão de um app

No repositório do app, crie uma Release com o nome e a versão no título, como `Studio Empire Tycoon 2.4`, e anexe:

| Sistema | Arquivo |
| --- | --- |
| Windows | `.zip` |
| Linux | `.tar.gz` com `Linux` no nome |
| Android | `.apk` |

O launcher acha o programa dentro do pacote sozinho. Rascunhos e pré-lançamentos são ignorados. Cada arquivo pode ter até 2 GB.

## Abas

`"categoria": "Jogos"` coloca o app nessa aba; sem isso, ele fica em Apps. A ordem e os ícones ficam em `"abas"`, no começo do `loja/apps.json`. Ícones: `apps`, `jogos`, `musica`, `video`, `ferramentas`, `livros`, `trabalho`. Aba nova não exige atualizar o launcher.

## Designs

Os designs em `loja/designs.json` aparecem nos Ajustes sozinhos, sem versão nova do launcher. Imagem e fonte ficam em `loja/designs/` e só são baixadas quando alguém escolhe o design. Os campos estão em `lib/estilo.dart`:

- `modo`: `lista`, `grade` ou `icones`
- `efeito`: `plano`, `neon` ou `brilho`
- `cores`, `ceu`, `imagem`, `fonte`, `titulo`, `raio`, `lado`, `opacidade`

- `cenario`: versão animada, em pixels. Uma folha com os quadros do fundo e os recortes de cada item (`caminho`, `balanco`, `luz`, `vira`). A do Pixel é gerada por `ferramentas/design_pixel.py`

- `ambiente`: como o `cenario`, mas com movimento liso, ondas de luz (`ondas`) e itens que somem e aparecem (`opacidade`, `vaivem`, `soma`). O do Frutiger Aero é gerado por `ferramentas/design_2010.py`

Ao trocar um arquivo, atualize `tamanho` e `sha256`; o teste confere. Um modo, efeito ou cena que ainda não existe precisa de versão nova.

## Servidor do My Streaming

Só aparece no Linux. O launcher procura `MeuStreaming-Servidor-Linux-VERSÃO.tar.gz` nas Releases daqui e nas do `my_streaming`, e roda o `instalar.sh` do pacote: em um terminal na primeira vez, sem perguntas nas atualizações. O código está em `lib/servidor_linux.dart`.

## Nova versão do launcher

Suba a versão em `pubspec.yaml` e em `lib/config.dart` e envie para `main`. O GitHub compila e publica.

O APK só é publicado com os segredos `ANDROID_CHAVE_BASE64` e `ANDROID_SENHA`, em Settings > Secrets and variables > Actions. Este repositório é público: nunca envie a pasta `chave-android` para cá.
