import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador_pc.dart';

enum Sistema {
  windows('Windows', 'zip'),
  linux('Linux', 'tar.gz'),
  android('Android', 'apk');

  final String nome, extensao;
  const Sistema(this.nome, this.extensao);
}

/// O que cada sistema precisa saber fazer.
abstract class Instalador {
  Directory get dados;
  Sistema get tipo;
  Versao? versaoDe(AppInfo a) => switch (tipo) {
        Sistema.windows => a.windows,
        Sistema.linux => a.linux,
        Sistema.android => a.android,
      };
  Future<void> preparar();
  Future<String?> instalada(AppInfo a);

  /// Falso quando o sistema ainda vai pedir uma permissão à pessoa.
  Future<bool> liberado() async => true;
  Future<void> pedirPermissao() async {}
  Future<void> instalar(AppInfo a, File arquivo);

  /// Falso quando a instalação precisa de alguém na frente do computador.
  Future<bool> podeSozinho(AppInfo a) async => true;
  Future<void> abrir(AppInfo a);
  Future<void> desinstalar(AppInfo a);

  static Instalador doSistema() {
    if (Platform.isAndroid) return InstaladorAndroid();
    return Platform.isLinux ? InstaladorLinux() : InstaladorWindows();
  }
}

class InstaladorAndroid extends Instalador {
  static const _canal = MethodChannel('addes_launcher/nativo');
  late Directory _dados;

  /// Pacotes descobertos ao instalar, para apps que não os informam.
  Map<String, String> _pacotes = {};
  File get _arquivoPacotes => File('${_dados.path}/pacotes.json');
  String _pacote(AppInfo a) => a.pacote.isNotEmpty ? a.pacote : _pacotes[a.id] ?? '';

  @override
  Directory get dados => _dados;
  @override
  Sistema get tipo => Sistema.android;

  @override
  Future<void> preparar() async {
    _dados = Directory((await _canal.invokeMethod<String>('pasta'))!);
    try {
      _pacotes = (jsonDecode(await _arquivoPacotes.readAsString()) as Map).cast<String, String>();
    } catch (_) {
      _pacotes = {};
    }
  }

  @override
  Future<String?> instalada(AppInfo a) async {
    if (a.id == idDoLauncher) return versaoDoLauncher;
    if (_pacote(a).isEmpty) return null;
    final m = await _canal.invokeMapMethod<String, Object?>('instalado', {'pacote': _pacote(a)});
    return m?['versao'] as String?;
  }

  @override
  Future<bool> liberado() async => await _canal.invokeMethod<bool>('podeInstalar') ?? false;
  @override
  Future<void> pedirPermissao() => _canal.invokeMethod('pedirPermissao');

  @override
  Future<void> instalar(AppInfo a, File arquivo) async {
    final real = await _canal.invokeMethod<String>('pacoteDoArquivo', {'arquivo': arquivo.path});
    if (real == null) throw const Aviso('Este APK está com defeito.');
    if (_pacote(a).isNotEmpty && _pacote(a) != real) {
      throw Aviso('Este APK não é do ${a.nome}. Avise quem publica os apps.');
    }
    try {
      await _canal.invokeMethod('instalar', {'arquivo': arquivo.path, 'pacote': real});
    } on PlatformException catch (e) {
      throw Aviso(switch (e.code) {
        'cancelado' => 'Instalação cancelada.',
        'conflito' => 'O Android recusou: o ${a.nome} instalado foi assinado com outra chave ou não serve neste aparelho.',
        'espaco' => 'Falta espaço no aparelho.',
        'bloqueado' => 'O Android bloqueou a instalação deste app.',
        _ => 'O Android não instalou o app.${e.message == null ? '' : ' (${e.message})'}',
      });
    }
    if (a.pacote.isEmpty) {
      _pacotes[a.id] = real;
      await _arquivoPacotes.writeAsString(jsonEncode(_pacotes));
    }
  }

  @override
  Future<void> abrir(AppInfo a) async {
    if (await _canal.invokeMethod<bool>('abrir', {'pacote': _pacote(a)}) != true) {
      throw Aviso('Não consegui abrir o ${a.nome}.');
    }
  }

  @override
  Future<void> desinstalar(AppInfo a) => _canal.invokeMethod('desinstalar', {'pacote': _pacote(a)});
}
