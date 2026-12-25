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
  String Function(Uri)? textos;
  final baixados = <Uri>[];

  @override
  Future<String> texto(Uri url) async => textos == null ? super.texto(url) : textos!(url);

  @override
  Future<void> arquivo(Uri url, File destino, {required int tamanho, required String sha, required void Function(double) progresso}) async {
    progresso(1);
    baixados.add(url);
    await destino.create(recursive: true);
    // Os arquivos dos designs existem de verdade no projeto.
    final real = File('loja/designs/${url.path.split('/loja/designs/').last}');
    if (url.path.contains('/loja/designs/') && await real.exists()) await destino.writeAsBytes(await real.readAsBytes());
  }
}
