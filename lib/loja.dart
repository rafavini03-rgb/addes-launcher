import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador.dart';
import 'instalador_pc.dart';

enum Situacao { emBreve, semVersao, instalar, atualizar, abrir, naFila, baixando, instalando }

/// Aparências do launcher. O nome é o que aparece nos Ajustes.
enum Design {
  padrao('Padrão'),
  anos80("Design 80's");

  final String nome;
  const Design(this.nome);
}

class Loja extends ChangeNotifier {
  final design = ValueNotifier(Design.padrao);
  final Instalador sistema;
  final Rede rede;
  final Uri Function(String repo) releases;
  final Uri detalhes;
  Loja(this.sistema, {Rede? rede, Uri Function(String repo)? releases, Uri? detalhes})
      : rede = rede ?? Rede(),
        releases = releases ?? ((r) => Uri.https('api.github.com', '/repos/$r/releases', {'per_page': '100'})),
        detalhes = detalhes ?? Uri.https('raw.githubusercontent.com', '/$repositorio/main/loja/apps.json');

  List<AppInfo> apps = [];
  final Map<String, String> instaladas = {};
  final Map<String, String> erros = {};
  final Map<String, double> _progresso = {};
  final Set<String> _instalando = {};
  final List<AppInfo> _fila = [];
  bool carregando = true, automatico = true, comSistema = false, faltaPermissao = false;
  String? aviso; // problema geral, como falta de internet
  String? launcherPronto;
  bool _trabalhando = false, _conferindo = false;
  Timer? _relogio;
  Map<String, String> _dosApps = {}; // Releases dos repositórios de cada app

  File get _ajustes => File('${sistema.dados.path}${Platform.pathSeparator}ajustes.json');
  File get _copia => File('${sistema.dados.path}${Platform.pathSeparator}catalogo.json');

  bool _lidos = false;

  /// Separado de iniciar para a primeira tela já abrir no design escolhido.
  Future<void> lerAjustes() async {
    if (_lidos) return;
    await sistema.preparar();
    _lidos = true;
    try {
      final j = jsonDecode(await _ajustes.readAsString()) as Map<String, dynamic>;
      automatico = j['automatico'] != false;
      design.value = Design.values.asNameMap()[j['design']] ?? Design.padrao;
      comSistema = j['comWindows'] == true;
    } catch (_) {
      // Primeira vez: ficam os valores de fábrica.
    }
  }

  Future<void> iniciar() async {
    await lerAjustes();
    try {
      final j = jsonDecode(await _copia.readAsString()) as Map;
      if (j['dosApps'] is Map) _dosApps = (j['dosApps'] as Map).cast<String, String>();
      apps = montarCatalogo(j['releases'] as String, j['detalhes'] as String, dosApps: _dosApps);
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
      _ajustes.writeAsString(jsonEncode({'automatico': automatico, 'comWindows': comSistema, 'design': design.value.name}));

  Future<void> definirDesign(Design d) async {
    design.value = d;
    await _salvar();
  }

  Future<void> definirAutomatico(bool v) async {
    automatico = v;
    notifyListeners();
    await _salvar();
    if (v) _atualizarSozinho();
  }

  Future<void> definirComSistema(bool v) async {
    comSistema = v;
    notifyListeners();
    await _salvar();
    final s = sistema;
    if (s is InstaladorPc) await s.iniciarComSistema(v);
  }

  Future<void> atualizarCatalogo() async {
    if (_conferindo) return;
    _conferindo = true;
    carregando = true;
    notifyListeners();
    try {
      final (r, d) = await (rede.texto(releases(repositorio)), rede.texto(detalhes)).wait;
      final repos = repositoriosDosApps(d);
      // Se o repositório de um app falhar, vale o que já se sabia dele.
      final textos = await Future.wait([
        for (final x in repos) rede.texto(releases(x)).then<String?>((t) => t, onError: (Object _) => _dosApps[x]),
      ]);
      final novos = <String, String>{};
      for (final (i, x) in repos.indexed) {
        final t = textos[i];
        if (t != null) novos[x] = t;
      }
      apps = montarCatalogo(r, d, dosApps: novos);
      _dosApps = novos;
      aviso = null;
      await _copia.writeAsString(jsonEncode({'releases': r, 'detalhes': d, 'dosApps': novos}));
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
    if (s is InstaladorPc) launcherPronto = await s.launcherPronto();
    faltaPermissao = !await sistema.liberado();
    notifyListeners();
  }

  Future<void> _atualizarSozinho() async {
    // Sem a permissão do Android, esperar a pessoa tocar em Atualizar.
    if (faltaPermissao) return;
    for (final a in [...apps]) {
      if (situacao(a) == Situacao.atualizar && a.id != idDoLauncher && await sistema.podeSozinho(a)) pedir(a);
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
      final arq = File('${sistema.dados.path}${Platform.pathSeparator}baixados${Platform.pathSeparator}${a.id}-${v.versao}.${sistema.tipo.extensao}');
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
