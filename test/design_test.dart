import 'dart:convert';
import 'dart:io';

import 'package:addes_launcher/catalogo.dart';
import 'package:addes_launcher/instalador.dart';
import 'package:addes_launcher/loja.dart';
import 'package:addes_launcher/telas.dart';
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

  Loja loja(Instalador s) => Loja(s)
    ..carregando = false
    ..apps = montarCatalogo(
        jsonEncode([
          release('My Streaming 1.2.1', ['a.zip']),
          release('Studio Empire Tycoon 2.4', ['a.zip']),
          release('Jogo Velho 3.0', ['a.zip']),
        ]),
        File('loja/apps.json').readAsStringSync())
    ..instaladas['my-streaming'] = '1.2.1'
    ..instaladas['jogo-velho'] = '2.0';

  testWidgets("no design 80's, tocar no ícone abre o app, sem botão Abrir", (t) async {
    addTearDown(t.view.reset);
    for (final tamanho in [const Size(360, 1700), const Size(1280, 900)]) {
      t.view.physicalSize = tamanho;
      t.view.devicePixelRatio = 1;
      final s = Aberturas(tmp)..tem.addAll({'my-streaming': '1.2.1', 'jogo-velho': '2.0'});
      final l = loja(s)..design.value = Design.anos80;
      await t.pumpWidget(AddesLauncher(l));
      expect(find.text('Abrir'), findsNothing);
      expect(find.text('Toque para instalar'), findsOneWidget);
      expect(find.text('Em breve'), findsOneWidget);
      expect(find.text('Atualizar'), findsOneWidget);
      await t.tap(find.text('My Streaming'));
      await t.pump();
      expect(s.abertos, ['my-streaming']);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('troca o design pelos Ajustes', (t) async {
    addTearDown(t.view.reset);
    t.view.physicalSize = const Size(900, 900);
    t.view.devicePixelRatio = 1;
    final l = loja(Falso(tmp));
    await t.pumpWidget(AddesLauncher(l));
    expect(find.text('Abrir'), findsWidgets);
    await t.tap(find.byTooltip('Ajustes'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text("Design 80's"));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(l.design.value, Design.anos80);
    expect(find.text('Toque para instalar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('o design escolhido fica salvo', () async {
    await loja(Falso(tmp)).definirDesign(Design.anos80);
    final outra = Loja(Falso(tmp));
    expect(outra.design.value, Design.padrao);
    await outra.lerAjustes();
    expect(outra.design.value, Design.anos80);
  });
}
