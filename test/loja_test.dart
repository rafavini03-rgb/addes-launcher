import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:addes_launcher/baixar.dart';
import 'package:addes_launcher/catalogo.dart';
import 'package:addes_launcher/config.dart';
import 'package:addes_launcher/instalador_pc.dart';
import 'package:addes_launcher/loja.dart';
import 'package:addes_launcher/servidor_linux.dart';

import 'apoio.dart';

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('addes_launcher'));
  tearDown(() async => tmp.delete(recursive: true).catchError((Object _) => tmp));

  test('a versão do pubspec e a do código são iguais', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains(RegExp('^version: $versaoDoLauncher\\+', multiLine: true)));
  });

  test('lê nome e versão do título das Releases', () {
    expect(comparar('1.10.0', '1.9.9'), 1);
    expect(comparar('2.4', '2.4.0'), 0);
    expect(idDoNome('Player de Música'), 'player-de-musica');
    final l = montarCatalogo(
        jsonEncode([
          release('My Streaming 1.3.0', ['MeuStreaming-Windows-1.3.0.zip']),
          release('My Streaming v1.2.1', ['MeuStreaming-1.2.1.apk', 'MeuStreaming-Windows-1.2.1.zip']),
          release('My Streaming 9.0', ['a.zip'], rascunho: true),
          release('Jogo Novo 0.1', ['jogo.zip']),
          release('sem versão', ['a.zip']),
          {
            'name': 'Falso 1.0',
            'assets': [
              {'name': 'a.zip', 'browser_download_url': 'https://outro.site/a.zip', 'size': 1}
            ]
          },
        ]),
        jsonEncode({
          'apps': [
            {'nome': 'My Streaming', 'cor': '#E5383B', 'icone': 'icones/a.png', 'executavel': '../fora.exe'},
            {'nome': 'Player de Música', 'emBreve': true},
          ]
        }));
    expect(l.map((a) => a.id), ['my-streaming', 'player-de-musica', 'jogo-novo']);
    expect(l[0].windows!.versao, '1.3.0');
    expect(l[0].android!.versao, '1.2.1');
    expect(l[0].cor, 0xFFE5383B);
    expect(l[0].executavel, '');
    expect(l[1].emBreve, isTrue);
  });

  test('app com repositório próprio vem das Releases de lá', () {
    const repo = 'rafavini03-rgb/my_streaming';
    final detalhes = jsonEncode({
      'apps': [
        {'nome': 'My Streaming', 'repositorio': repo},
        {'nome': 'Outro', 'repositorio': 'dono/../x'},
      ]
    });
    expect(repositoriosDosApps(detalhes), {repo});
    final velhas = jsonEncode([release('My Streaming 1.2.1', ['a-windows.zip', 'a.apk'])]);
    final l = montarCatalogo(velhas, detalhes, dosApps: {
      repo: jsonEncode([
        release('Meu Streaming v1.3.0', repo: repo, [
          'MeuStreaming-Servidor-Linux-1.0.0.tar.gz',
          'MeuStreaming-Linux-1.3.0.tar.gz',
          'MeuStreaming-Windows-1.3.0.zip',
        ]),
        release('v1.4', repo: repo, ['de-outro.zip'].map((n) => n.replaceAll('zip', 'txt')).toList()),
      ])
    });
    expect(l.first.windows!.versao, '1.3.0');
    expect(l.first.linux!.url, endsWith('/MeuStreaming-Linux-1.3.0.tar.gz'));
    expect(l.first.android!.versao, '1.2.1');
    // Sem acesso ao repositório do app, continua valendo o que há no launcher.
    expect(montarCatalogo(velhas, detalhes).first.windows!.versao, '1.2.1');
  });

  test('o servidor vira um item próprio, e a versão vem do arquivo', () {
    const repo = 'rafavini03-rgb/my_streaming';
    final detalhes = File('loja/apps.json').readAsStringSync();
    final daqui = jsonEncode([
      release('My Streaming Servidor 1.1.0', ['MeuStreaming-Servidor-Linux-1.1.0.tar.gz.sha256', 'MeuStreaming-Servidor-Linux-1.1.0.tar.gz']),
      release('My Streaming 1.3.0', ['MeuStreaming-Windows-1.3.0.zip', 'MeuStreaming-1.3.0.apk']),
    ]);
    var l = montarCatalogo(daqui, detalhes);
    var s = l.singleWhere((a) => a.ehServidor);
    expect(s.linux!.versao, '1.1.0');
    expect(s.linux!.url, endsWith('.tar.gz'));
    expect(l.indexOf(s), l.indexWhere((a) => a.id == 'my-streaming') + 1);
    expect(l.singleWhere((a) => a.id == 'my-streaming').linux, isNull);
    // Também quando passar para o repositório do My Streaming.
    l = montarCatalogo(daqui, detalhes, dosApps: {
      repo: jsonEncode([
        release('Meu Streaming v1.4.0', repo: repo, ['MeuStreaming-Windows-1.4.0.zip', 'MeuStreaming-Servidor-Linux-1.2.0.tar.gz'])
      ])
    });
    s = l.singleWhere((a) => a.ehServidor);
    expect(s.linux!.versao, '1.2.0');
    expect(l.singleWhere((a) => a.id == 'my-streaming').windows!.versao, '1.4.0');
  });

  test('o loja/apps.json é válido', () {
    final l = montarCatalogo('[]', File('loja/apps.json').readAsStringSync());
    expect(l.map((a) => a.id), containsAll([idDoLauncher, 'my-streaming', 'studio-empire-tycoon']));
    for (final a in l.where((a) => a.icone.isNotEmpty)) {
      expect(File('loja/${a.icone.split('/loja/').last}').existsSync(), isTrue, reason: a.nome);
    }
  });

  test('retoma download cortado', () async {
    final bytes = List<int>.generate(50000, (i) => i % 251);
    final intervalos = <String?>[];
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) async {
      final faixa = r.headers.value('range');
      intervalos.add(faixa);
      if (faixa == null) {
        final s = await r.response.detachSocket(writeHeaders: false);
        s.write('HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Length: ${bytes.length}\r\n\r\n');
        s.add(bytes.sublist(0, 20000));
        await s.flush();
        return s.close();
      }
      r.response.statusCode = 206;
      r.response.add(bytes.sublist(int.parse(faixa.substring(6, faixa.length - 1))));
      await r.response.close();
    });
    final alvo = File('${tmp.path}/a.zip');
    await Rede().arquivo(Uri.parse('http://127.0.0.1:${srv.port}/'), alvo,
        tamanho: bytes.length, sha: '${sha256.convert(bytes)}', progresso: (_) {});
    expect(alvo.readAsBytesSync(), bytes);
    expect(intervalos, [null, 'bytes=20000-']);
  });

  test('atualiza sozinho quando sai uma Release nova', () async {
    var versao = '1.0';
    var fora = false;
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) {
      if (fora) r.response.statusCode = 500;
      r.response.write(r.uri.path == '/r' ? jsonEncode([release('Jogo $versao', ['j.zip'])]) : '{"apps":[]}');
      r.response.close();
    });
    final sistema = Falso(tmp), rede = RedeFalsa();
    final loja = Loja(sistema, rede: rede, releases: (_) => Uri.parse('http://127.0.0.1:${srv.port}/r'), detalhes: Uri.parse('http://127.0.0.1:${srv.port}/d'), versoes: Uri.parse('http://127.0.0.1:${srv.port}/v'));
    addTearDown(loja.dispose);
    Future<void> ate(bool Function() ok) async {
      for (var i = 0; i < 200 && !ok(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(ok(), isTrue, reason: '${loja.erros} ${loja.aviso}');
    }

    await loja.iniciar();
    expect(loja.situacao(loja.apps.single), Situacao.instalar);
    loja.pedir(loja.apps.single);
    await ate(() => loja.situacao(loja.apps.single) == Situacao.abrir);
    versao = '1.1';
    await loja.atualizarCatalogo();
    await ate(() => loja.instaladas['jogo'] == '1.1');
    fora = true;
    await loja.atualizarCatalogo();
    expect(loja.aviso, contains('500'));
    expect(loja.apps, isNotEmpty);
  });

  test('com o limite da API estourado, a versão nova chega pelo versoes.json', () async {
    Map<String, Object?> com(String titulo, String data, {String repo = repositorio}) {
      final r = release(titulo, ['j.zip'], repo: repo);
      ((r['assets'] as List).single as Map)['updated_at'] = data;
      return r;
    }

    var painel = [com('Jogo 1.0', '2026-01-01T00:00:00Z')], naApi = [com('Jogo 1.1', '2026-01-02T00:00:00Z')];
    var bloqueada = false, consultas = 0, semPainel = false;
    final rede = RedeFalsa()
      ..textos = (u) {
        if (u.path == '/v') return semPainel ? throw const Aviso('404') : jsonEncode({'repos': {repositorio: painel, 'x/outro': [com('v2.0', '2026-01-01T00:00:00Z', repo: 'x/outro')]}});
        if (u.path != '/r') return '{"apps":[{"nome":"Outro","repositorio":"x/outro"}]}';
        consultas++;
        if (bloqueada) throw const Aviso('limite');
        return u.query == 'x/outro' ? '[]' : jsonEncode(naApi);
      };
    Loja nova() => Loja(Falso(tmp), rede: rede, releases: (r) => Uri.parse('http://x/r?$r'), detalhes: Uri.parse('http://x/d'), designs: Uri.parse('http://x/s'), versoes: Uri.parse('http://x/v'));
    String? versao(Loja l, String id) => l.apps.where((a) => a.id == id).firstOrNull?.windows?.versao;

    final a = nova();
    addTearDown(a.dispose);
    await a.lerAjustes();
    await a.atualizarCatalogo();
    expect(versao(a, 'jogo'), '1.1', reason: 'a API viu antes do robô');
    expect(consultas, 2);
    bloqueada = true;
    await a.atualizarCatalogo();
    expect(consultas, 2, reason: 'não repete a consulta direta logo em seguida');
    expect(versao(a, 'jogo'), '1.1', reason: 'o robô atrasado não faz voltar atrás');
    painel = [com('Jogo 1.2', '2026-01-03T00:00:00Z')];
    await a.atualizarCatalogo();
    expect(versao(a, 'jogo'), '1.2');

    // Outro aparelho, que já encontra a API bloqueada.
    await File('${tmp.path}/catalogo.json').delete();
    final b = nova();
    addTearDown(b.dispose);
    await b.lerAjustes();
    await b.atualizarCatalogo();
    expect(b.aviso, isNull);
    expect((versao(b, 'jogo'), versao(b, 'outro')), ('1.2', '2.0'));

    semPainel = true;
    await b.atualizarCatalogo();
    expect(b.aviso, 'limite');
    expect(versao(b, 'jogo'), '1.2');
  });

  test('descarta arquivo adulterado', () async {
    final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => srv.close(force: true));
    srv.listen((r) {
      r.response.headers.contentType = ContentType.binary;
      r.response.add([9, 9, 9]);
      r.response.close();
    });
    final alvo = File('${tmp.path}/x.zip');
    await expectLater(
        Rede().arquivo(Uri.parse('http://127.0.0.1:${srv.port}/'), alvo, tamanho: 3, sha: '${sha256.convert([1, 2, 3])}', progresso: (_) {}),
        throwsA(isA<Aviso>().having((a) => a.texto, 'texto', contains('defeito'))));
    expect(alvo.existsSync(), isFalse);
  });

  group('Windows de verdade', () {
    Future<File> zip(String nome, String conteudo) async {
      final d = Directory('${tmp.path}\\$nome\\A')..createSync(recursive: true);
      File('${d.path}\\A.exe').writeAsStringSync(conteudo);
      File('${d.path}\\crashpad_handler.exe').writeAsStringSync('auxiliar bem maior');
      final z = File('${tmp.path}\\$nome.zip');
      final r = await Process.run('tar.exe', ['-a', '-cf', z.path, '-C', d.parent.path, 'A']);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      return z;
    }

    AppInfo app(String v, {String id = 'a'}) => AppInfo(
        id: id, nome: 'App Ação', windows: Versao(versao: v, url: 'x', tamanho: 1));

    test('instala, atualiza, protege app aberto e desinstala', () async {
      final s = InstaladorWindows(raiz: Directory('${tmp.path}\\raiz com espaço'), atalhos: false);
      await s.preparar();
      await s.instalar(app('1.0'), await zip('v1', 'um'));
      expect(await s.instalada(app('1.0')), '1.0');
      final exe = File('${s.pasta('a').path}\\A\\A.exe');
      final zip2 = await zip('v2', 'dois');

      final aberto = await Process.start('cmd', ['/c', 'ping -n 30 127.0.0.1 >nul'], workingDirectory: exe.parent.path);
      await Future<void>.delayed(const Duration(seconds: 1));
      await expectLater(s.instalar(app('2.0'), zip2), throwsA(isA<Aviso>()));
      expect(exe.readAsStringSync(), 'um');
      await Process.run('taskkill', ['/F', '/T', '/PID', '${aberto.pid}']);
      await Future<void>.delayed(const Duration(seconds: 1));

      await s.instalar(app('2.0'), zip2);
      expect(exe.readAsStringSync(), 'dois');
      expect(await s.instalada(app('2.0')), '2.0');
      await s.desinstalar(app('2.0'));
      expect(await s.instalada(app('2.0')), isNull);
      expect(s.pasta('a').existsSync(), isFalse);
    });

    test('troca o próprio launcher', () async {
      final s = InstaladorWindows(raiz: Directory('${tmp.path}\\raiz'), atalhos: false);
      await s.preparar();
      File('${s.pastaDoLauncher.path}\\A\\A.exe')..createSync(recursive: true)..writeAsStringSync('velho');
      await s.instalar(app('99.0', id: idDoLauncher), await zip('novo', 'novo'));
      expect(await s.launcherPronto(), '99.0');
      await s.trocarLauncher(esperarPid: 999999);
      final exe = File('${s.pastaDoLauncher.path}\\A\\A.exe');
      for (var i = 0; i < 120; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (exe.existsSync() && exe.readAsStringSync() == 'novo') break;
      }
      final log = File('${s.raiz.path}\\troca.log');
      expect(exe.existsSync() ? exe.readAsStringSync() : 'sumiu', 'novo', reason: log.existsSync() ? log.readAsStringSync() : 'o PowerShell nem começou');
    }, timeout: const Timeout(Duration(seconds: 100)));
  }, skip: Platform.isWindows ? false : 'só no Windows');

  group('Linux de verdade', () {
    Future<File> pacote(String nome, String fala) async {
      final d = Directory('${tmp.path}/$nome/MeuApp/lib')..createSync(recursive: true);
      File('${d.path}/libgrande.so').writeAsStringSync('x' * 9000);
      final exe = File('${d.parent.path}/MeuApp')..writeAsStringSync('#!/bin/sh\necho $fala\n');
      await Process.run('chmod', ['755', exe.path, '${d.path}/libgrande.so']);
      final f = File('${tmp.path}/$nome.tar.gz');
      expect((await Process.run('tar', ['-czf', f.path, '-C', '${tmp.path}/$nome', 'MeuApp'])).exitCode, 0);
      return f;
    }

    AppInfo app(String v, {String id = 'meu-app'}) => AppInfo(id: id, nome: 'Meu App', linux: Versao(versao: v, url: 'x', tamanho: 1));

    test('instala, atualiza, protege app aberto, cria atalho e desinstala', () async {
      final casa = Directory('${tmp.path}/casa do João')..createSync();
      Directory('${casa.path}/Desktop').createSync();
      // Como no Puppy: o endereço usado é um atalho para o disco de verdade.
      Directory('${tmp.path}/sda1').createSync();
      Link('${casa.path}/dados').createSync('${tmp.path}/sda1');
      final s = InstaladorLinux(raiz: Directory('${casa.path}/dados'), casa: casa.path);
      await s.preparar();
      await s.instalar(app('1.0'), await pacote('v1', 'um'));
      expect(await s.instalada(app('1.0')), '1.0');
      final exe = File('${s.pasta('meu-app').path}/MeuApp/MeuApp');
      expect((await Process.run(exe.path, [])).stdout, 'um\n');
      final atalho = File('${casa.path}/Desktop/addes-meu-app.desktop');
      expect(atalho.readAsStringSync(), contains('Exec="${exe.path}"'));

      // Um programa de verdade rodando de dentro da pasta do app.
      final dorme = await File('/bin/sleep').copy('${exe.parent.path}/dorme');
      final p = await Process.start(dorme.path, ['30']);
      final zip2 = await pacote('v2', 'dois');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await expectLater(s.instalar(app('2.0'), zip2), throwsA(isA<Aviso>()));
      p.kill(ProcessSignal.sigkill);
      await p.exitCode;
      await s.instalar(app('2.0'), zip2);
      expect((await Process.run(exe.path, [])).stdout, 'dois\n');

      await s.iniciarComSistema(true);
      expect(File('${casa.path}/.config/autostart/addes-launcher.desktop').existsSync(), isTrue);
      await s.iniciarComSistema(false);
      expect(File('${casa.path}/.config/autostart/addes-launcher.desktop').existsSync(), isFalse);

      await s.desinstalar(app('2.0'));
      expect(await s.instalada(app('2.0')), isNull);
      expect(atalho.existsSync(), isFalse);
    });

    test('servidor: pergunta no terminal na primeira vez e atualiza calado depois', () async {
      final destino = Directory('${tmp.path}/disco/meu-streaming');
      Future<File> pacote(String v, {int codigo = 0}) async {
        final d = Directory('${tmp.path}/s$v/meu-streaming-servidor')..createSync(recursive: true);
        File('${d.path}/instalar.sh').writeAsStringSync("""
#!/bin/sh
[ $codigo = 0 ] || { echo 'Erro: disco cheio' >&2; exit $codigo; }
mkdir -p '${destino.path}'
if [ -t 0 ]; then echo sim > '${tmp.path}/teve-terminal'; else rm -f '${tmp.path}/teve-terminal'; fi
printf '#!/bin/sh\\necho $v\\n' > '${destino.path}/servidor'
printf '#!/bin/sh\\necho "Conta:  dono@teste.com"\\n' > '${destino.path}/meu-streaming'
chmod 755 '${destino.path}'/*
""");
        await Process.run('chmod', ['755', '${d.path}/instalar.sh']);
        final f = File('${tmp.path}/s$v.tar.gz');
        await Process.run('tar', ['-czf', f.path, '-C', d.parent.path, 'meu-streaming-servidor']);
        return f;
      }

      final s = InstaladorLinux(
          raiz: Directory('${tmp.path}/dados'), atalhos: false, casa: tmp.path, servidor: ServidorLinux(caminhos: ['${destino.path}/servidor']));
      AppInfo srv(String v) => app(v, id: idDoServidor);
      expect(await s.instalada(srv('1.0')), isNull);
      expect(await s.podeSozinho(srv('1.0')), isFalse);
      await s.instalar(srv('1.0'), await pacote('1.0'));
      expect(await s.instalada(srv('1.0')), '1.0');
      expect(File('${tmp.path}/teve-terminal').existsSync(), isTrue);

      expect(await s.podeSozinho(srv('1.1')), isTrue);
      await s.instalar(srv('1.1'), await pacote('1.1'));
      expect(await s.instalada(srv('1.1')), '1.1');
      expect(File('${tmp.path}/teve-terminal').existsSync(), isFalse);

      await expectLater(s.instalar(srv('1.2'), await pacote('1.2', codigo: 1)),
          throwsA(isA<Aviso>().having((a) => a.texto, 'texto', contains('disco cheio'))));
      await s.abrir(srv('1.1'));
      await Process.run('pkill', ['-f', 'rodar.sh']);
    }, skip: Platform.environment['DISPLAY'] == null ? 'precisa de tela' : false);
  }, skip: Platform.isLinux ? false : 'só no Linux');
}
