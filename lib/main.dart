import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'instalador.dart';
import 'instalador_windows.dart';
import 'loja.dart';
import 'telas.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sistema = Instalador.doSistema();
  if (sistema is InstaladorWindows && kReleaseMode) {
    await sistema.preparar();
    if (await sistema.instalarASiMesmo(File(Platform.resolvedExecutable))) exit(0);
    if (await sistema.launcherPronto() != null) {
      await sistema.trocarLauncher();
      exit(0);
    }
  }
  final loja = Loja(sistema);
  runApp(AddesLauncher(loja));
  loja.iniciar();
}
