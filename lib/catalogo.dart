import 'dart:convert';

import 'config.dart';

int comparar(String a, String b) {
  final x = a.split('.'), y = b.split('.');
  for (var i = 0; i < x.length || i < y.length; i++) {
    final n = i < x.length ? int.tryParse(x[i]) ?? 0 : 0;
    final m = i < y.length ? int.tryParse(y[i]) ?? 0 : 0;
    if (n != m) return n < m ? -1 : 1;
  }
  return 0;
}

final _id = RegExp(r'^[a-z0-9][a-z0-9-]{0,60}$');
final _sha = RegExp(r'^sha256:([0-9a-f]{64})$');
final _pacote = RegExp(r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$');
final _titulo = RegExp(r'^(.+?)[\s_-]+v?(\d+(?:\.\d+){0,3})$', caseSensitive: false);

/// Caminho relativo, com /, que não sai da pasta do app.
bool caminhoSeguro(String p) =>
    p.isNotEmpty && !p.contains(r'\') && !p.contains(':') && p.split('/').every((s) => s.isNotEmpty && s != '.' && s != '..');

/// "Player de Música" vira "player-de-musica".
String idDoNome(String nome) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in nome.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : para[i]);
  }
  return b.toString().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
}

/// Um instalador publicado.
class Versao {
  final String versao, url;
  final int tamanho;
  final String sha256; // vazio só em arquivos antigos do GitHub
  const Versao({required this.versao, required this.url, required this.tamanho, this.sha256 = ''});
}

class AppInfo {
  final String id, nome, descricao, icone;
  final int cor;
  final bool emBreve;

  /// Opcionais: sem eles, o launcher descobre sozinho ao instalar.
  final String executavel, pacote;
  final Versao? windows, linux, android;
  const AppInfo({
    required this.id,
    required this.nome,
    this.descricao = '',
    this.icone = '',
    this.cor = 0xFF5B6B7C,
    this.emBreve = false,
    this.executavel = '',
    this.pacote = '',
    this.windows,
    this.linux,
    this.android,
  });
}

class _Achado {
  final String nome;
  Versao? windows, linux, android;
  _Achado(this.nome);

  /// Cada sistema fica com a sua maior versão: um pode sair depois do outro.
  void somar(List<dynamic> arquivos, String versao, String repo) {
    Versao? maior(Versao? tem, Versao? nova) =>
        nova != null && (tem == null || comparar(nova.versao, tem.versao) > 0) ? nova : tem;
    windows = maior(windows, _arquivo(arquivos, versao, repo, '.zip', evitar: RegExp('linux|macos|servidor')));
    linux = maior(linux, _arquivo(arquivos, versao, repo, '.tar.gz', exigir: 'linux', evitar: RegExp('servidor|arm|aarch')));
    android = maior(android, _arquivo(arquivos, versao, repo, '.apk'));
  }
}

Versao? _arquivo(List<dynamic> arquivos, String versao, String repo, String fim, {String exigir = '', RegExp? evitar}) {
  for (final a in arquivos) {
    if (a is! Map || a['state'] == 'starter') continue; // envio ainda incompleto
    final nome = '${a['name']}'.toLowerCase(), url = '${a['browser_download_url']}', tamanho = a['size'];
    if (!nome.endsWith(fim) || !nome.contains(exigir) || (evitar?.hasMatch(nome) ?? false)) continue;
    if (!url.startsWith('https://github.com/$repo/releases/download/') || tamanho is! int || tamanho <= 0) continue;
    return Versao(versao: versao, url: url, tamanho: tamanho, sha256: _sha.firstMatch('${a['digest']}')?.group(1) ?? '');
  }
  return null;
}

final _repo = RegExp(r'^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$');
String? _repoDe(Object? j) {
  final r = j is Map ? j['repositorio'] : null;
  return r is String && _repo.hasMatch(r) ? r : null;
}

/// Repositórios próprios dos apps, citados no loja/apps.json.
Set<String> repositoriosDosApps(String detalhes) {
  final d = jsonDecode(detalhes);
  if (d is! Map || d['apps'] is! List) throw const FormatException('Catálogo inválido');
  return {for (final j in d['apps'] as List) ?_repoDe(j)};
}

/// Lista as Releases prontas de um texto da API: (título, versão, arquivos).
Iterable<(String, String, List<dynamic>)> _prontas(String releases) sync* {
  final r = jsonDecode(releases);
  if (r is! List) throw const FormatException('Catálogo inválido');
  for (final j in r) {
    if (j is! Map || j['draft'] == true || j['prerelease'] == true || j['assets'] is! List) continue;
    // Sem título, vale a tag: my-streaming-1.2.1
    final titulo = '${j['name'] ?? ''}'.trim(), tag = '${j['tag_name'] ?? ''}'.trim();
    final m = _titulo.firstMatch(titulo) ?? _titulo.firstMatch(tag);
    if (m != null) {
      yield (m.group(1)!, m.group(2)!, j['assets'] as List);
      continue;
    }
    // Só o número, como v1.3.0: serve no repositório de um app só.
    final n = RegExp(r'^v?(\d+(?:\.\d+){0,3})$').firstMatch(titulo.isEmpty ? tag : titulo);
    if (n != null) yield ('', n.group(1)!, j['assets'] as List);
  }
}

/// Junta as Releases com o loja/apps.json. App com "repositorio" vem das
/// Releases de lá ([dosApps]); os outros, das Releases do launcher, pelo nome
/// no título. Lança FormatException se algum texto não for o esperado.
List<AppInfo> montarCatalogo(String releases, String detalhes, {Map<String, String> dosApps = const {}}) {
  final d = jsonDecode(detalhes);
  if (d is! Map || d['apps'] is! List) throw const FormatException('Catálogo inválido');

  final achados = <String, _Achado>{};
  for (final (nome, versao, arquivos) in _prontas(releases)) {
    final id = idDoNome(nome);
    if (_id.hasMatch(id)) achados.putIfAbsent(id, () => _Achado(nome)).somar(arquivos, versao, repositorio);
  }

  final lista = <AppInfo>[];
  for (final j in d['apps'] as List) {
    if (j is! Map || j['nome'] is! String) continue;
    final id = idDoNome(j['nome'] as String);
    if (!_id.hasMatch(id) || lista.any((a) => a.id == id)) continue;
    final a = achados.remove(id) ?? _Achado(id);
    final repo = _repoDe(j), doApp = dosApps[repo];
    if (repo != null && doApp != null) {
      for (final (_, versao, arquivos) in _prontas(doApp)) {
        a.somar(arquivos, versao, repo);
      }
    }
    final cor = '${j['cor'] ?? ''}', icone = '${j['icone'] ?? ''}', exe = '${j['executavel'] ?? ''}', pacote = '${j['pacote'] ?? ''}';
    lista.add(AppInfo(
      id: id,
      nome: j['nome'] as String,
      descricao: '${j['descricao'] ?? ''}',
      icone: caminhoSeguro(icone) ? 'https://raw.githubusercontent.com/$repositorio/main/loja/$icone' : '',
      cor: RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(cor) ? 0xFF000000 | int.parse(cor.substring(1), radix: 16) : 0xFF5B6B7C,
      emBreve: j['emBreve'] == true,
      executavel: caminhoSeguro(exe) ? exe : '',
      pacote: _pacote.hasMatch(pacote) ? pacote : '',
      windows: a.windows,
      linux: a.linux,
      android: a.android,
    ));
  }
  // App publicado que ainda não está no apps.json aparece mesmo assim.
  for (final MapEntry(key: id, value: a) in achados.entries) {
    if (a.windows != null || a.linux != null || a.android != null) {
      lista.add(AppInfo(id: id, nome: a.nome, windows: a.windows, linux: a.linux, android: a.android));
    }
  }
  return lista;
}
