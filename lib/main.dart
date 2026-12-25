import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'instalador.dart';
import 'instalador_pc.dart';
import 'loja.dart';
import 'telas.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final sistema = Instalador.doSistema();
  if (sistema is InstaladorPc && kReleaseMode) {
    await sistema.preparar();
    // Quem já foi aberto por outra cópia nunca abre mais uma: evita um ciclo.
    if (!args.contains(jaInstalado) && await sistema.instalarASiMesmo(File(Platform.resolvedExecutable))) exit(0);
    await sistema.anotarVersao(File(Platform.resolvedExecutable));
    if (await sistema.launcherPronto() != null) {
      await sistema.trocarLauncher();
      exit(0);
    }
  }
  final loja = Loja(sistema);
  try {
    await loja.lerAjustes();
  } catch (_) {
    // Abre no design padrão; iniciar() tenta de novo.
  }
  runApp(AddesLauncher(loja));
  loja.iniciar();
}
