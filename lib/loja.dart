import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'estilo.dart';
import 'instalador.dart';
import 'instalador_pc.dart';

enum Situacao { emBreve, semVersao, instalar, atualizar, abrir, naFila, baixando, instalando }

class Loja extends ChangeNotifier {
  /// Designs que dá para escolher, e o escolhido.
  List<Estilo> estilos = Estilo.deFabrica;
  String _design = Estilo.padrao.id;
  Estilo get estilo => estilos.where((e) => e.id == _design).firstOrNull ?? Estilo.padrao;
  final Instalador sistema;
  final Rede rede;
  final Uri Function(String repo) releases;
  final Uri detalhes, designs, versoes;
  Loja(this.sistema, {Rede? rede, Uri Function(String repo)? releases, Uri? detalhes, Uri? designs, Uri? versoes})
      : rede = rede ?? Rede(),
        releases = releases ?? ((r) => Uri.https('api.github.com', '/repos/$r/releases', {'per_page': '100'})),
        detalhes = detalhes ?? Uri.https('raw.githubusercontent.com', '/$repositorio/main/loja/apps.json'),
        versoes = versoes ?? Uri.https('raw.githubusercontent.com', '/$repositorio/versoes/versoes.json'),
        designs = designs ?? Uri.https('raw.githubusercontent.com', '/$repositorio/main/loja/designs.json');

  List<AppInfo> apps = [];
  String _detalhes = '{}';

  /// O que esta tela mostra: o launcher não se lista, e o servidor é só do Linux.
  /// Primeiro os instalados (mesmo atualizando), depois os que dá para baixar e
  /// por fim os indisponíveis. Em cada grupo vale a ordem do loja/apps.json. Quem
  /// está sendo baixado só sobe quando termina, para não pular da mão da pessoa.
  List<AppInfo> get visiveis {
    final todos = _mostrados;
    int grupo(AppInfo a) => instaladas.containsKey(a.id) ? 0 : (sistema.versaoDe(a) != null ? 1 : 2);
    return [
      for (var g = 0; g < 3; g++) ...todos.where((a) => grupo(a) == g),
    ];
  }

  List<AppInfo> get _mostrados => [
        for (final a in apps)
          if (a.id != idDoLauncher && (!a.ehServidor || sistema.tipo == Sistema.linux)) a,
      ];
  @visibleForTesting
  set detalhesDeTeste(String d) => _detalhes = d;
  List<Aba> get abas => abasDe(_detalhes, _mostrados);
  final Map<String, String> instaladas = {};
  final Map<String, String> erros = {};
  final Map<String, double> _progresso = {};
  final Set<String> _instalando = {};
  final List<AppInfo> _fila = [];
  bool animado = true;
  bool carregando = true, automatico = true, comSistema = false, faltaPermissao = false;
  String? aviso; // problema geral, como falta de internet
  String? launcherPronto;
  bool _trabalhando = false, _conferindo = false;
  Timer? _relogio;
  Map<String, String> _dosApps = {}; // Releases dos repositórios de cada app
  String? _releases; // e as do repositório do launcher

  File get _ajustes => File('${sistema.dados.path}${Platform.pathSeparator}ajustes.json');
  File get _copia => File('${sistema.dados.path}${Platform.pathSeparator}catalogo.json');

  File get _copiaDesigns => File('${sistema.dados.path}${Platform.pathSeparator}designs.json');

  bool _lidos = false;

  /// Separado de iniciar para a primeira tela já abrir no design escolhido.
  Future<void> lerAjustes() async {
    if (_lidos) return;
    await sistema.preparar();
    _lidos = true;
    try {
      final j = jsonDecode(await _ajustes.readAsString()) as Map<String, dynamic>;
      automatico = j['automatico'] != false;
      animado = j['animacao'] != false;
      if (j['design'] is String) _design = j['design'] as String;
      comSistema = j['comWindows'] == true;
    } catch (_) {
      // Primeira vez: ficam os valores de fábrica.
    }
    try {
      if (await _copiaDesigns.exists()) estilos = Estilo.juntar(await _copiaDesigns.readAsString());
    } catch (_) {
      // Cópia com defeito: ficam os que vêm no launcher até baixar de novo.
    }
    // O que já está no aparelho, para abrir pronto e sem internet.
    await _prepararEstilo(baixar: false);
  }

  Future<void> iniciar() async {
    await lerAjustes();
    try {
      final j = jsonDecode(await _copia.readAsString()) as Map;
      if (j['dosApps'] is Map) _dosApps = (j['dosApps'] as Map).cast<String, String>();
      if (j['direto'] is int) _direto = DateTime.fromMillisecondsSinceEpoch(j['direto'] as int);
      _releases = j['releases'] as String;
      _detalhes = j['detalhes'] as String;
      apps = montarCatalogo(_releases!, _detalhes, dosApps: _dosApps);
      await conferirInstaladas();
    } catch (_) {}
    await atualizarCatalogo();
    _relogio = Timer.periodic(const Duration(minutes: 30), (_) => atualizarCatalogo(conferir: false));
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
      _ajustes.writeAsString(jsonEncode({'automatico': automatico, 'comWindows': comSistema, 'design': _design, 'animacao': animado}));

  Future<void> definirAnimacao(bool v) async {
    animado = v;
    notifyListeners();
    await _salvar();
    await _prepararEstilo();
  }

  Future<void> definirDesign(String id) async {
    _design = id;
    notifyListeners();
    await _salvar();
    await _prepararEstilo();
  }

  // ---- Imagem e fonte dos designs ----

  final Map<String, File> _arquivos = {};
  final Set<String> _fontes = {};

  /// O arquivo já no aparelho, ou null enquanto não chega.
  File? arquivoDe(Arquivo? a) => a == null ? null : _arquivos[a.nome];
  bool fontePronta(Estilo e) => e.fonte == null || _fontes.contains(e.familia);

  /// Baixa só o que o design escolhido usa e ainda não está guardado.
  Future<void> _prepararEstilo({bool baixar = true}) async {
    final e = estilo;
    // Animado usa a folha de quadros; parado, a imagem. Nunca baixa as duas à toa.
    for (final a in [?(animado && e.cenario != null ? e.cenario!.folha : e.imagem), ?e.fonte]) {
      if (_arquivos.containsKey(a.nome)) continue;
      final f = File('${sistema.dados.path}${Platform.pathSeparator}designs${Platform.pathSeparator}${a.nome}');
      try {
        if (!await f.exists()) {
          if (!baixar) continue;
          await rede.arquivo(a.url, f, tamanho: a.tamanho, sha: a.sha256, progresso: (_) {});
        }
        if (a == e.fonte) {
          await (FontLoader(e.familia)..addFont(f.readAsBytes().then((b) => ByteData.sublistView(b)))).load();
          _fontes.add(e.familia);
        }
        _arquivos[a.nome] = f;
        notifyListeners();
      } catch (_) {
        // Sem a imagem ou a fonte, o design aparece só com as cores. Tenta de
        // novo na próxima vez que conferir as novidades.
      }
    }
  }

  Future<void> _atualizarDesigns() async {
    try {
      final texto = await rede.texto(designs);
      estilos = Estilo.juntar(texto);
      await _copiaDesigns.writeAsString(texto);
      notifyListeners();
    } catch (_) {
      // Continua com os que já tinha.
    }
    await _prepararEstilo();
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

  DateTime? _direto; // última consulta direta à API
  static const _folga = Duration(minutes: 20);

  /// [conferir]: a pessoa abriu o launcher ou pediu; vale perguntar direto à API.
  Future<void> atualizarCatalogo({bool conferir = true}) async {
    if (_conferindo) return;
    _conferindo = true;
    carregando = true;
    notifyListeners();
    try {
      final (d, painel) = await (
        rede.texto(detalhes),
        rede.texto(versoes).then(lerVersoes).catchError((Object _) => <String, String>{}),
      ).wait;
      final repos = {repositorio, ...repositoriosDosApps(d)};
      // A API do GitHub só aceita 60 consultas por hora por internet. Ela serve
      // para ver na hora o que o robô ainda não viu, e só de vez em quando.
      final agora = DateTime.now(), direto = conferir && (_direto == null || agora.difference(_direto!).abs() >= _folga);
      if (direto) _direto = agora;
      Object? erro;
      final textos = await Future.wait([
        for (final x in repos)
          if (direto || painel[x] == null)
            rede.texto(releases(x)).then<String?>((t) => t, onError: (Object e) {
              if (x == repositorio) erro = e;
              return maisNova(painel[x], x == repositorio ? (painel[x] == null ? null : _releases) : _dosApps[x]);
            })
          else
            Future.value(maisNova(painel[x], x == repositorio ? _releases : _dosApps[x])),
      ]);
      final novos = <String, String>{};
      for (final (i, x) in repos.indexed) {
        final t = textos[i];
        if (t != null) novos[x] = t;
      }
      final r = novos.remove(repositorio);
      if (r == null) throw erro ?? const FormatException();
      apps = montarCatalogo(r, d, dosApps: novos);
      _detalhes = d;
      _releases = r;
      _dosApps = novos;
      aviso = null;
      await _copia.writeAsString(jsonEncode({'releases': r, 'detalhes': d, 'dosApps': novos, 'direto': _direto?.millisecondsSinceEpoch}));
      await conferirInstaladas();
    } on ParallelWaitError<Object?, (AsyncError?, AsyncError?)> catch (e) {
      final erro = e.errors.$1?.error;
      aviso = erro is Aviso ? erro.texto : 'Sem internet. Os apps instalados continuam abrindo.';
    } on Aviso catch (e) {
      aviso = e.texto;
    } on FormatException {
      aviso = 'A lista de apps está com defeito. Confira o loja/apps.json.';
    } catch (_) {
      aviso = 'Sem internet. Os apps instalados continuam abrindo.';
    } finally {
      _conferindo = false;
      carregando = false;
      notifyListeners();
    }
    unawaited(_atualizarDesigns());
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
