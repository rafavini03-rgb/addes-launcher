# Addes Launcher

Instala e atualiza meus apps no Windows e no Android. As versões vêm das [Releases](../../releases) deste repositório.

## Publicar uma versão

Em **Releases > Draft a new release**:

| Campo | Exemplo |
| --- | --- |
| Tag | `studio-empire-tycoon-2.4` |
| Título | `Studio Empire Tycoon 2.4` (nome do app e versão) |
| Arquivos | `.zip` para Windows, `.apk` para Android |

O launcher acha o `.exe` dentro do zip sozinho. Rascunhos e pré-lançamentos são ignorados. Cada arquivo pode ter até 2 GB.

App novo já aparece só com a Release. Para dar descrição, cor, ícone ou marcar "em breve", inclua-o em `loja/apps.json` com o mesmo nome do título.

## Nova versão do launcher

Suba a versão em `pubspec.yaml` e em `lib/config.dart` e envie para `main`. O GitHub compila e publica.

O APK só é publicado com os segredos `ANDROID_CHAVE_BASE64` e `ANDROID_SENHA`, em Settings > Secrets and variables > Actions. Este repositório é público: nunca envie a pasta `chave-android` para cá.
