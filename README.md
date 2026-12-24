# Addes Launcher

Instala e atualiza meus apps no Windows, no Linux (BookwormPup64) e no Android. As [Releases](../../releases) daqui são só as do launcher; cada app fica nas Releases do próprio repositório.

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

## Nova versão do launcher

Suba a versão em `pubspec.yaml` e em `lib/config.dart` e envie para `main`. O GitHub compila e publica.

O APK só é publicado com os segredos `ANDROID_CHAVE_BASE64` e `ANDROID_SENHA`, em Settings > Secrets and variables > Actions. Este repositório é público: nunca envie a pasta `chave-android` para cá.
