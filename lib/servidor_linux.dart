import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'baixar.dart';

/// O servidor de vídeos do My Streaming. Ele se instala com um programa próprio,
/// que faz perguntas em um terminal na primeira vez.
class ServidorLinux {
  /// Onde ele fica no Puppy e no Debian.
  final List<String> caminhos;

  /// Terminais conhecidos, com o que cada um pede antes do programa.
  final List<List<String>> terminais;
  ServidorLinux({
    this.caminhos = const ['/mnt/home/meu-streaming/servidor', '/opt/meu-streaming/servidor'],
    this.terminais = const [
      ['urxvt', '-e'],
      ['x-terminal-emulator', '-e'],
      ['lxterminal', '-e'],
      ['xfce4-terminal', '-x'],
      ['gnome-terminal', '--'],
      ['konsole', '-e'],
      ['xterm', '-e'],
    ],
  });

  String? get _programa => caminhos.where((c) => File(c).existsSync()).firstOrNull;

  Future<String?> versao() async {
    final p = _programa;
    if (p == null) return null;
    try {
      final r = await Process.run(p, ['versao']).timeout(const Duration(seconds: 10));
      final v = '${r.stdout}'.trim();
      return r.exitCode == 0 && RegExp(r'^\d+(\.\d+){0,3}$').hasMatch(v) ? v : '0';
    } catch (_) {
      return '0'; // está lá, mas não responde: oferecer a atualização
    }
  }

  /// O comando do servidor, que troca para o usuário certo.
  String get _comando {
    final aoLado = File('${File(_programa ?? caminhos.first).parent.path}/meu-streaming');
    return aoLado.existsSync() ? aoLado.path : 'meu-streaming';
  }

  Future<bool> _root() async => '${(await Process.run('id', ['-u'])).stdout}'.trim() == '0';

  /// Com a conta ligada, a atualização não pergunta nada. Sem ser root, o sudo
  /// ainda pede a senha.
  Future<bool> dispensaPessoa() async {
    if (_programa == null || !await _root()) return false;
    try {
      final r = await Process.run(_comando, ['status']).timeout(const Duration(seconds: 20));
      final texto = '${r.stdout}';
      return texto.contains('Conta:') && !texto.contains('falta entrar');
    } catch (_) {
      return false;
    }
  }

  Future<void> instalar(File pacote) async {
    final t = await Directory.systemTemp.createTemp('addes-servidor');
    try {
      final r = await Process.run('tar', ['--no-same-owner', '-xzf', pacote.path, '-C', t.path]);
      final pasta = '${t.path}/meu-streaming-servidor';
      if (r.exitCode != 0 || !await File('$pasta/instalar.sh').exists()) {
        throw const Aviso('Não consegui extrair o servidor. Confira o espaço livre e tente de novo.');
      }
      if (await dispensaPessoa()) {
        final p = await Process.start('$pasta/instalar.sh', const [], workingDirectory: pasta);
        await p.stdin.close(); // sem ninguém para responder, ele para em vez de esperar
        // Os dois textos precisam chegar inteiros antes de procurar o erro.
        const ler = Utf8Decoder(allowMalformed: true);
        final textos = Future.wait([p.stdout.transform(ler).join(), p.stderr.transform(ler).join()]);
        // Nunca interromper no meio: só desistir de esperar.
        final codigo = await p.exitCode.timeout(const Duration(minutes: 15), onTimeout: () => -1);
        if (codigo != 0) {
          final saida = await textos.timeout(const Duration(seconds: 5), onTimeout: () => const ['', '']);
          final erro = RegExp(r'^Erro: (.+)$', multiLine: true).firstMatch(saida.join('\n'))?.group(1);
          throw Aviso('O servidor não foi atualizado.${erro == null ? '' : ' $erro'}');
        }
        return;
      }
      final codigo = await _noTerminal(t, 'cd "\$pasta/meu-streaming-servidor" && \$admin ./instalar.sh');
      if (codigo != 0) throw const Aviso('A instalação do servidor não terminou. Toque em Instalar para tentar de novo.');
    } finally {
      await t.delete(recursive: true).catchError((Object _) => t);
    }
  }

  Future<void> situacao() => _mostrar('status');

  /// Tira os filmes deste computador do acervo; os arquivos ficam no disco.
  Future<void> sair() => _mostrar('sair');

  Future<void> _mostrar(String acao) async {
    final t = await Directory.systemTemp.createTemp('addes-servidor');
    // O terminal pode ficar aberto o tempo que a pessoa quiser.
    unawaited(_noTerminal(t, '\$admin "$_comando" $acao')
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() => t.delete(recursive: true).catchError((Object _) => t)));
    if (!await _comecou(t)) throw const Aviso(_semTerminal);
  }

  static const _semTerminal = 'Não consegui abrir um terminal neste Linux.';

  static Future<bool> _comecou(Directory t) async {
    for (var i = 0; i < 100; i++) {
      if (await File('${t.path}/pid').exists() || !await t.exists()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return false;
  }

  /// Roda [linha] em uma janela e devolve o código de saída. Alguns terminais
  /// voltam na hora, então quem avisa o fim é o próprio script.
  Future<int> _noTerminal(Directory t, String linha) async {
    final script = File('${t.path}/rodar.sh');
    await script.writeAsString('''
#!/bin/sh
pasta=\$(dirname "\$0")
echo \$\$ > "\$pasta/pid.novo" && mv "\$pasta/pid.novo" "\$pasta/pid"
admin=; [ "\$(id -u)" = 0 ] || admin=sudo
( $linha )
r=\$?
echo \$r > "\$pasta/fim.novo" && mv "\$pasta/fim.novo" "\$pasta/fim"
echo
printf 'Aperte Enter para fechar esta janela. '
read -r _
''');
    await Process.run('chmod', ['755', script.path]);
    var abriu = false;
    for (final x in terminais) {
      try {
        final p = await Process.start(x.first, [...x.skip(1), script.path]);
        unawaited(p.stdout.drain<void>());
        unawaited(p.stderr.drain<void>());
        abriu = true;
        break;
      } on ProcessException {
        continue; // este terminal não existe aqui
      }
    }
    if (!abriu || !await _comecou(t)) throw const Aviso(_semTerminal);
    final pid = (await File('${t.path}/pid').readAsString()).trim(), fim = File('${t.path}/fim');
    while (true) {
      if (await fim.exists()) return int.tryParse((await fim.readAsString()).trim()) ?? 1;
      // Fecharam a janela no meio.
      if (!await Directory('/proc/$pid').exists()) return await fim.exists() ? 0 : 1;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }
}
