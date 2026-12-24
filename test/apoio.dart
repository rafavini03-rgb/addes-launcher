import 'dart:io';

import 'package:addes_launcher/baixar.dart';
import 'package:addes_launcher/catalogo.dart';
import 'package:addes_launcher/config.dart';
import 'package:addes_launcher/instalador.dart';
import 'package:crypto/crypto.dart';

class Falso extends Instalador {
  final Directory pasta;
  final Map<String, String> tem = {};
  Falso(this.pasta);
  @override
  Directory get dados => pasta;
  @override
  Sistema get tipo => Sistema.windows;
  @override
  Future<void> preparar() async {}
  @override
  Future<String?> instalada(AppInfo a) async => tem[a.id];
  @override
  Future<void> instalar(AppInfo a, File arquivo) async => tem[a.id] = a.windows!.versao;
  @override
  Future<void> abrir(AppInfo a) async {}
  @override
  Future<void> desinstalar(AppInfo a) async => tem.remove(a.id);
}

Map<String, Object?> release(String titulo, List<String> arquivos, {List<int> bytes = const [1], bool rascunho = false, String repo = repositorio}) => {
      'name': titulo,
      'tag_name': 'x',
      'draft': rascunho,
      'assets': [
        for (final a in arquivos)
          {'name': a, 'browser_download_url': 'https://github.com/$repo/releases/download/x/$a', 'size': bytes.length, 'digest': 'sha256:${sha256.convert(bytes)}', 'state': 'uploaded'},
      ],
    };

class RedeFalsa extends Rede {
  @override
  Future<void> arquivo(Uri url, File destino, {required int tamanho, required String sha, required void Function(double) progresso}) async {
    progresso(1);
    await destino.create(recursive: true);
  }
}
