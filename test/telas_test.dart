import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:addes_launcher/catalogo.dart';
import 'package:addes_launcher/loja.dart';
import 'package:addes_launcher/telas.dart';
import 'package:flutter_test/flutter_test.dart';

import 'apoio.dart';

void main() {
  final tmp = Directory.systemTemp;
  testWidgets('mostra os apps no celular e no computador', (t) async {
    for (final tamanho in [const Size(360, 1400), const Size(1280, 720)]) {
      t.view.physicalSize = tamanho;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final loja = Loja(Falso(tmp))
        ..carregando = false
        ..apps = montarCatalogo(
            jsonEncode([release('My Streaming 1.2.1', ['a.zip']), release('Studio Empire Tycoon 2.4', ['a.zip'])]),
            File('loja/apps.json').readAsStringSync())
        ..instaladas['my-streaming'] = '1.0.0';
      await t.pumpWidget(AddesLauncher(loja));
      expect(find.text('Atualizar'), findsOneWidget);
      expect(find.text('Instalar'), findsOneWidget);
      expect(find.text('Em breve'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
  });
}
