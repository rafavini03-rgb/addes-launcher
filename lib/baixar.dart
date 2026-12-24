import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Erro com um texto que a pessoa entende.
class Aviso implements Exception {
  final String texto;
  const Aviso(this.texto);
  @override
  String toString() => texto;
}

class Rede {
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..userAgent = 'AddesLauncher';

  Future<HttpClientResponse> _abrir(Uri url, {int de = 0}) async {
    final req = await _http.getUrl(url);
    if (de > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$de-');
    final r = await req.close().timeout(const Duration(seconds: 40));
    if (r.statusCode == 200 || (r.statusCode == 206 && de > 0)) return r;
    await r.drain<void>().catchError((Object _) {});
    throw Aviso(switch (r.statusCode) {
      403 || 429 => 'O GitHub pediu para esperar um pouco. Tente de novo em alguns minutos.',
      404 => 'Este arquivo não está mais no GitHub.',
      _ => 'O GitHub respondeu ${r.statusCode}. Tente de novo.',
    });
  }

  Future<String> texto(Uri url) async {
    final r = await _abrir(url);
    final b = BytesBuilder(copy: false);
    await for (final p in r.timeout(const Duration(seconds: 40))) {
      b.add(p);
      if (b.length > 8 << 20) throw const Aviso('A lista de apps é grande demais.');
    }
    return utf8.decode(b.takeBytes());
  }

  /// Baixa para [destino] e só o cria se tamanho e SHA-256 conferirem.
  /// Um download interrompido continua de onde parou.
  Future<void> arquivo(Uri url, File destino, {required int tamanho, required String sha, required void Function(double) progresso}) async {
    if (await destino.exists() && await _confere(destino, tamanho, sha)) return;
    final parte = File('${destino.path}.parte');
    await parte.parent.create(recursive: true);
    for (var tentativa = 1;; tentativa++) {
      var feito = await parte.exists() ? await parte.length() : 0;
      if (feito > tamanho) {
        await parte.delete();
        feito = 0;
      }
      try {
        if (feito < tamanho) {
          final r = await _abrir(url, de: feito);
          if (r.statusCode == 200) feito = 0; // o servidor recomeçou do zero
          final saida = await parte.open(mode: feito == 0 ? FileMode.write : FileMode.append);
          try {
            await for (final p in r.timeout(const Duration(seconds: 40))) {
              await saida.writeFrom(p);
              feito += p.length;
              if (feito > tamanho) break;
              progresso(feito / tamanho);
            }
          } finally {
            await saida.close();
          }
        }
        if (feito != tamanho) throw const HttpException('incompleto');
        break;
      } on Aviso {
        rethrow;
      } on FileSystemException {
        throw const Aviso('Não consegui gravar o arquivo. Confira o espaço livre.');
      } catch (_) {
        if (tentativa >= 4) throw const Aviso('A internet caiu durante o download. Tente de novo; ele continua de onde parou.');
        await Future<void>.delayed(Duration(seconds: tentativa * 2));
      }
    }
    if (!await _confere(parte, tamanho, sha)) {
      await parte.delete();
      throw const Aviso('O arquivo chegou com defeito e foi descartado. Tente de novo.');
    }
    await parte.rename(destino.path);
  }

  static Future<bool> _confere(File f, int tamanho, String sha) async =>
      await f.length() == tamanho && (sha.isEmpty || (await sha256.bind(f.openRead()).first).toString() == sha);
}
