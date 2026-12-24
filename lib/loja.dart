import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador.dart';
import 'instalador_windows.dart';

enum Situacao { emBreve, semVersao, instalar, atualizar, abrir, naFila, baixando, instalando }

class Loja extends ChangeNotifier {
  final Instalador sistema;
  final Rede rede;
  final Uri releases, detalhes;
  Loja(this.sistema, {Rede? rede, Uri? releases, Uri? detalhes})
      : rede = rede ?? Rede(),
        releases = releases ?? Uri.https('api.github.com', '/repos/$repositorio/releases', {'per_page': '100'}),
        detalhes = detalhes ?? Uri.https('raw.githubusercontent.com', '/$repositorio/main/loja/apps.json');

  List<AppInfo> apps = [];
  final Map<String, String> instaladas = {};
  final Map<String, String> erros = {};
  final Map<String, double> _progresso = {};
  final Set<String> _instalando = {};
  final List<AppInfo> _fila = [];
  bool carregando = true, automatico = true, comWindows = false, faltaPermissao = false;
  String? aviso; // problema geral, como falta de internet
  String? launcherPronto;
  bool _trabalhando = false, _conferindo = false;
  Timer? _relogio;

  File get _ajustes => File('${sistema.dados.path}${Platform.pathSeparator}ajustes.json');
  File get _copia => File('${sistema.dados.path}${Platform.pathSeparator}catalogo.json');

  Future<void> iniciar() async {
    await sistema.preparar();
    try {
      final j = jsonDecode(await _ajustes.readAsString()) as Map<String, dynamic>;
      automatico = j['automatico'] != false;
      comWindows = j['comWindows'] == true;
    } catch (_) {
      // Primeira vez: ficam os valores de fábrica.
    }
    try {
      final j = jsonDecode(await _copia.readAsString()) as Map;
      apps = montarCatalogo(j['releases'] as String, j['detalhes'] as String);
      await conferirInstaladas();
    } catch (_) {}
    await atualizarCatalogo();
    _relogio = Timer.periodic(const Duration(minutes: 30), (_) => atualizarCatalogo());
  }

  bool _fim = false;

  @override
  void dispose() {
    _fim = true;
    _relogio?.cancel();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_fim) super.notifyListeners();
  }

  Future<void> _salvar() =>
      _ajustes.writeAsString(jsonEncode({'automatico': automatico, 'comWindows': comWindows}));

  Future<void> definirAutomatico(bool v) async {
    automatico = v;
    notifyListeners();
    await _salvar();
    if (v) _atualizarSozinho();
  }

  Future<void> definirComWindows(bool v) async {
    comWindows = v;
    notifyListeners();
    await _salvar();
    final s = sistema;
    if (s is InstaladorWindows) await s.iniciarComWindows(v);
  }

  Future<void> atualizarCatalogo() async {
    if (_conferindo) return;
    _conferindo = true;
    carregando = true;
    notifyListeners();
    try {
      final (r, d) = await (rede.texto(releases), rede.texto(detalhes)).wait;
      apps = montarCatalogo(r, d);
      aviso = null;
      await _copia.writeAsString(jsonEncode({'releases': r, 'detalhes': d}));
      await conferirInstaladas();
    } on ParallelWaitError<Object?, (AsyncError?, AsyncError?)> catch (e) {
      final erro = (e.errors.$1 ?? e.errors.$2)?.error;
      aviso = erro is Aviso ? erro.texto : 'Sem internet. Os apps instalados continuam abrindo.';
    } on FormatException {
      aviso = 'A lista de apps está com defeito. Confira o loja/apps.json.';
    } catch (_) {
      aviso = 'Sem internet. Os apps instalados continuam abrindo.';
    } finally {
      _conferindo = false;
      carregando = false;
      notifyListeners();
    }
    if (automatico && aviso == null) _atualizarSozinho();
  }

  Future<void> conferirInstaladas() async {
    for (final a in apps) {
      final v = await sistema.instalada(a);
      if (v == null) {
        instaladas.remove(a.id);
      } else {
        instaladas[a.id] = v;
      }
    }
    final s = sistema;
    if (s is InstaladorWindows) launcherPronto = await s.launcherPronto();
    faltaPermissao = !await sistema.liberado();
    notifyListeners();
  }

  void _atualizarSozinho() {
    // Sem a permissão do Android, esperar a pessoa tocar em Atualizar.
    if (faltaPermissao) return;
    for (final a in apps) {
      if (situacao(a) == Situacao.atualizar && a.id != idDoLauncher) pedir(a);
    }
    // O launcher por último: no Android, atualizar a si mesmo fecha o app.
    for (final a in apps) {
      if (a.id == idDoLauncher && situacao(a) == Situacao.atualizar) pedir(a);
    }
  }

  Situacao situacao(AppInfo a) {
    if (_instalando.contains(a.id)) return Situacao.instalando;
    if (_progresso.containsKey(a.id)) return Situacao.baixando;
    if (_fila.contains(a)) return Situacao.naFila;
    final v = sistema.versaoDe(a), tem = instaladas[a.id];
    if (v == null) return tem != null ? Situacao.abrir : (a.emBreve ? Situacao.emBreve : Situacao.semVersao);
    if (tem == null) return Situacao.instalar;
    if (a.id == idDoLauncher && launcherPronto == v.versao) return Situacao.abrir;
    return comparar(v.versao, tem) > 0 ? Situacao.atualizar : Situacao.abrir;
  }

  double progresso(AppInfo a) => _progresso[a.id] ?? 0;

  void pedir(AppInfo a) {
    if (_fila.any((f) => f.id == a.id) || _progresso.containsKey(a.id) || _instalando.contains(a.id)) return;
    erros.remove(a.id);
    _fila.add(a);
    notifyListeners();
    _trabalhar();
  }

  Future<void> _trabalhar() async {
    if (_trabalhando) return;
    _trabalhando = true;
    while (_fila.isNotEmpty) {
      final a = _fila.removeAt(0);
      final v = sistema.versaoDe(a);
      if (v == null) continue;
      _progresso[a.id] = 0;
      notifyListeners();
      final arq = File('${sistema.dados.path}${Platform.pathSeparator}baixados${Platform.pathSeparator}${a.id}-${v.versao}.${sistema.windows ? 'zip' : 'apk'}');
      try {
        var ultimo = 0.0;
        await rede.arquivo(Uri.parse(v.url), arq, tamanho: v.tamanho, sha: v.sha256, progresso: (p) {
          if (p - ultimo < .01 && p < 1) return;
          _progresso[a.id] = ultimo = p;
          notifyListeners();
        });
        _progresso.remove(a.id);
        _instalando.add(a.id);
        notifyListeners();
        await sistema.instalar(a, arq);
        await arq.delete();
      } on Aviso catch (e) {
        erros[a.id] = e.texto;
      } catch (_) {
        erros[a.id] = 'Algo deu errado. Tente de novo.';
      } finally {
        _progresso.remove(a.id);
        _instalando.remove(a.id);
      }
      await conferirInstaladas();
    }
    _trabalhando = false;
  }

  Future<void> abrir(AppInfo a) => _tentar(a, () => sistema.abrir(a));
  Future<void> desinstalar(AppInfo a) => _tentar(a, () => sistema.desinstalar(a));

  Future<void> _tentar(AppInfo a, Future<void> Function() acao) async {
    erros.remove(a.id);
    try {
      await acao();
    } on Aviso catch (e) {
      erros[a.id] = e.texto;
    } catch (_) {
      erros[a.id] = 'Algo deu errado. Tente de novo.';
    }
    await conferirInstaladas();
  }
}
