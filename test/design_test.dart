import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:addes_launcher/animacao.dart';
import 'package:addes_launcher/catalogo.dart';
import 'package:addes_launcher/estilo.dart';
import 'package:addes_launcher/instalador.dart';
import 'package:addes_launcher/loja.dart';
import 'package:addes_launcher/telas.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

class Aberturas extends Falso {
  final abertos = <String>[];
  Aberturas(super.pasta);
  @override
  Future<void> abrir(AppInfo a) async => abertos.add(a.id);
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('design'));
  // No Windows, o arquivo de ajustes pode ainda estar sendo gravado.
  tearDown(() async => tmp.delete(recursive: true).catchError((Object _) => tmp));

  final detalhes = File('loja/apps.json').readAsStringSync(), designs = File('loja/designs.json').readAsStringSync();
  Loja loja(Instalador s) => Loja(s)
    ..carregando = false
    ..estilos = Estilo.juntar(designs)
    ..detalhesDeTeste = detalhes
    ..apps = montarCatalogo(
        jsonEncode([
          release('My Streaming 1.2.1', ['a.zip']),
          release('Studio Empire Tycoon 2.4', ['a.zip']),
          release('App Velho 3.0', ['a.zip']),
        ]),
        detalhes)
    ..instaladas['my-streaming'] = '1.2.1'
    ..instaladas['app-velho'] = '2.0';

  test('os designs publicados são válidos, e os arquivos batem', () {
    final lista = Estilo.juntar(designs), publicados = (jsonDecode(designs) as Map)['designs'] as List;
    expect(lista.map((e) => e.id), containsAll(['padrao', 'anos80', for (final d in publicados) (d as Map)['id']]));
    for (final e in lista) {
      for (final a in [?e.imagem, ?e.fonte, ?e.cenario?.folha]) {
        final b = File('loja/designs/${a.url.path.split('/loja/designs/').last}').readAsBytesSync();
        expect((b.length, '${sha256.convert(b)}'), (a.tamanho, a.sha256), reason: e.nome);
      }
    }
    for (final d in publicados.cast<Map>()) {
      final e = lista.singleWhere((e) => e.id == d['id']);
      expect(e.imagem != null, d['imagem'] != null, reason: 'imagem recusada');
      expect(e.fonte != null, d['fonte'] != null, reason: 'fonte recusada');
      final c = (d['ambiente'] ?? d['cenario']) as Map?;
      expect(e.cenario?.ondas.length ?? 0, (c?['ondas'] as List?)?.length ?? 0, reason: 'onda recusada');
      expect(e.cenario?.itens.length, (c?['itens'] as List?)?.length, reason: 'cenário recusado');
    }
  });

  test('instalados primeiro, depois os disponíveis, e os indisponíveis no fim', () {
    final l = Loja(Falso(tmp))
      ..detalhesDeTeste = '{}'
      ..apps = montarCatalogo(
          jsonEncode([for (final n in ['Livre A', 'Tenho A', 'Livre B', 'Velho A']) release('$n 2.0', ['a.zip'])]),
          jsonEncode({
            'apps': [
              for (final n in ['Breve', 'Livre A', 'Tenho A', 'Nada', 'Livre B', 'Velho A']) {'nome': n, 'emBreve': n == 'Breve'}
            ]
          }))
      ..instaladas['tenho-a'] = '2.0'
      ..instaladas['velho-a'] = '1.0';
    expect(l.visiveis.map((a) => a.nome), ['Tenho A', 'Velho A', 'Livre A', 'Livre B', 'Breve', 'Nada']);
  });

  test('design estranho não derruba o launcher nem troca o padrão', () {
    final l = Estilo.juntar(jsonEncode({
      'designs': [
        {'id': 'padrao', 'nome': 'Falso'},
        {'id': '../x', 'nome': 'Falso'},
        {'id': 'futuro', 'nome': 'Futuro', 'formato': 99},
        {'id': 'ok', 'nome': 'Ok', 'raio': 1e9, 'lado': 'x', 'modo': 'nada', 'cores': {'fundo': 'azul'}, 'imagem': {'arquivo': '../../x.png'}},
        7,
      ]
    }));
    expect(l.map((e) => e.nome), ['Padrão', "Retrowave 80's", 'Ok']);
    expect((l.last.raio, l.last.lado, l.last.modo, l.last.imagem), (60.0, 190.0, Modo.grade, null));
  });

  testWidgets('em todos os designs: abas, abrir e nada fora do lugar', (t) async {
    addTearDown(t.view.reset);
    for (final id in ['padrao', 'anos80', 'anos2010', 'pixel']) {
      for (final tamanho in [const Size(320, 1700), const Size(360, 1700), const Size(1280, 1100)]) {
        t.view.physicalSize = tamanho;
        t.view.devicePixelRatio = 1;
        final s = Aberturas(tmp)..tem.addAll({'my-streaming': '1.2.1', 'app-velho': '2.0'});
        final l = loja(s);
        l.definirDesign(id);
        await t.pumpWidget(AddesLauncher(l));
        await t.pump(const Duration(milliseconds: 300));
        final onde = '$id $tamanho';
        expect(t.takeException(), isNull, reason: onde);
        expect(find.text('My Streaming'), findsWidgets, reason: onde);
        expect(find.text('Studio Empire Tycoon'), findsNothing, reason: onde);
        expect(find.text('Em breve'), findsOneWidget, reason: onde);
        expect(find.text('Atualizar'), findsOneWidget, reason: onde);

        // Abas embaixo no celular, em cima no computador.
        final y = t.getCenter(find.text('Jogos')).dy;
        expect(tamanho.width < 600 ? y > tamanho.height - 80 : y < 200, isTrue, reason: '$onde: $y');

        if (id == 'padrao') {
          await t.tap(find.text('Abrir').first);
        } else {
          expect(find.text('Abrir'), findsNothing, reason: onde);
          final nome = t.getRect(find.text('My Streaming').first);
          await t.tapAt(nome.topCenter - const Offset(0, 70)); // no ícone, acima do nome
        }
        await t.pump();
        expect(s.abertos, ['my-streaming'], reason: onde);

        await t.tap(find.text('Jogos'));
        await t.pump();
        expect(find.text('Studio Empire Tycoon'), findsWidgets, reason: onde);
        expect(find.text('My Streaming'), findsNothing, reason: onde);
        expect(t.takeException(), isNull, reason: onde);
        await t.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('troca o design pelos Ajustes', (t) async {
    addTearDown(t.view.reset);
    t.view.physicalSize = const Size(900, 900);
    t.view.devicePixelRatio = 1;
    final l = loja(Falso(tmp));
    await t.pumpWidget(AddesLauncher(l));
    await t.tap(find.byTooltip('Ajustes'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text("Retrowave 80's"));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(l.estilo.id, 'anos80');
    expect(t.takeException(), isNull);

    // As miniaturas ficam no centro, e a animação já vem ligada.
    final nomes = [for (final e in l.estilos) t.getRect(find.text(e.nome))];
    final esquerda = nomes.map((r) => r.left).reduce((a, b) => a < b ? a : b), direita = nomes.map((r) => r.right).reduce((a, b) => a > b ? a : b);
    expect(((esquerda + direita) / 2 - 450).abs(), lessThan(60));
    expect(l.animado, isTrue);
    await t.tap(find.text('Animações'));
    await t.pump();
    expect(l.animado, isFalse);
    await t.pump(const Duration(seconds: 1));
    expect(t.takeException(), isNull);
  });

  test('design novo chega sem atualizar, fica guardado e abre sem internet', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final rede = RedeFalsa()..textos = (u) => switch (u.path) { '/r' || '/repos' => '[]', '/d' => detalhes, _ => designs };
    Loja nova() => Loja(Falso(tmp), rede: rede, releases: (_) => Uri.parse('http://x/r'), detalhes: Uri.parse('http://x/d'), designs: Uri.parse('http://x/designs'), versoes: Uri.parse('http://x/r'));
    final a = nova();
    addTearDown(a.dispose);
    await a.iniciar();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(a.estilos.map((e) => e.id), contains('anos2010'));
    expect(rede.baixados, isEmpty, reason: 'só baixa a imagem quando escolhem');
    await a.definirDesign('anos2010');
    expect(rede.baixados.length, 2);

    final b = Loja(Falso(tmp), rede: RedeFalsa()..textos = (_) => throw const SocketException('sem internet'));
    await b.lerAjustes();
    expect(b.estilo.id, 'anos2010');
    expect(b.arquivoDe(b.estilo.cenario!.folha), isNotNull);
    expect(b.arquivoDe(b.estilo.fonte), isNotNull);
  });

  test('Frutiger Aero sai do desenho original e se mexe', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Future<ui.Image> abrir(String nome) async => (await (await ui.instantiateImageCodec(File('loja/designs/2010/$nome').readAsBytesSync())).getNextFrame()).image;
    const tela = Size(960, 600);
    Future<ui.Image> desenhar(void Function(Canvas) f) {
      final g = ui.PictureRecorder();
      f(Canvas(g));
      return g.endRecording().toImage(960, 600);
    }

    Future<Uint8List> pontos(ui.Image i) async => (await i.toByteData())!.buffer.asUint8List();
    double diferenca(Uint8List a, Uint8List b) {
      var soma = 0;
      for (var k = 0; k < a.length; k++) {
        soma += (a[k] - b[k]).abs();
      }
      return soma / a.length;
    }

    final c = Estilo.juntar(designs).firstWhere((e) => e.id == 'anos2010').cenario!;
    final folha = await abrir('folha.webp'), parado = await abrir('fundo.jpg');
    final original = await pontos(await desenhar((q) => q.drawImageRect(
        parado, Offset.zero & const Size(1920, 1200), Offset.zero & tela, Paint()..filterQuality = FilterQuality.medium)));
    for (final s in [0, 6, 12, 18, 24, 36]) {
      final i = await desenhar((q) => CenarioAnimado.pintor(c, folha, s.toDouble()).paint(q, tela));
      final d = diferenca(await pontos(i), original);
      // ignore: avoid_print
      print('CICLO $s: $d');
      if (s == 0) {
        expect(d, lessThan(2.5), reason: 'o segundo zero tem de ser o desenho original');
      } else {
        expect(d, greaterThan(1));
      }
      if (Platform.isLinux && Platform.environment['GITHUB_REF_NAME'] == 'teste') {
        final b = base64Encode((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        for (var k = 0; k < b.length; k += 4000) {
          // ignore: avoid_print
          print('TELACICLO$s:${b.substring(k, k + 4000 > b.length ? b.length : k + 4000)}');
        }
      }
    }
  });
}
