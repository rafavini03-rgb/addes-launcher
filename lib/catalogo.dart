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
  final Versao? windows, android;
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
    this.android,
  });
}

class _Achado {
  final String nome;
  Versao? windows, android;
  _Achado(this.nome);
}

Versao? _arquivo(List<dynamic> arquivos, String versao, String final_) {
  Versao? melhor;
  for (final a in arquivos) {
    if (a is! Map || a['state'] == 'starter') continue; // envio ainda incompleto
    final nome = '${a['name']}'.toLowerCase(), url = '${a['browser_download_url']}', tamanho = a['size'];
    if (!nome.endsWith(final_) || RegExp('linux|macos').hasMatch(nome)) continue;
    if (!url.startsWith('https://github.com/$repositorio/releases/download/') || tamanho is! int || tamanho <= 0) continue;
    final v = Versao(versao: versao, url: url, tamanho: tamanho, sha256: _sha.firstMatch('${a['digest']}')?.group(1) ?? '');
    if (melhor == null || nome.contains('windows')) melhor = v;
  }
  return melhor;
}

/// Junta as Releases (nome e versão no título) com o loja/apps.json, que só
/// acrescenta descrição, cor, ícone, ordem e "em breve".
/// Lança FormatException se algum dos textos não for o esperado.
List<AppInfo> montarCatalogo(String releases, String detalhes) {
  final r = jsonDecode(releases), d = jsonDecode(detalhes);
  if (r is! List || d is! Map || d['apps'] is! List) throw const FormatException('Catálogo inválido');

  final achados = <String, _Achado>{};
  for (final j in r) {
    if (j is! Map || j['draft'] == true || j['prerelease'] == true || j['assets'] is! List) continue;
    // Sem título, vale a tag: my-streaming-1.2.1
    final m = _titulo.firstMatch('${j['name'] ?? ''}'.trim()) ?? _titulo.firstMatch('${j['tag_name'] ?? ''}'.trim());
    if (m == null) continue;
    final nome = m.group(1)!, versao = m.group(2)!, id = idDoNome(nome);
    if (!_id.hasMatch(id)) continue;
    final a = achados.putIfAbsent(id, () => _Achado(nome));
    // Cada sistema tem a sua maior versão: o APK pode sair depois do zip.
    final w = _arquivo(j['assets'] as List, versao, '.zip'), p = _arquivo(j['assets'] as List, versao, '.apk');
    if (w != null && (a.windows == null || comparar(versao, a.windows!.versao) > 0)) a.windows = w;
    if (p != null && (a.android == null || comparar(versao, a.android!.versao) > 0)) a.android = p;
  }

  final lista = <AppInfo>[];
  for (final j in d['apps'] as List) {
    if (j is! Map || j['nome'] is! String) continue;
    final id = idDoNome(j['nome'] as String);
    if (!_id.hasMatch(id) || lista.any((a) => a.id == id)) continue;
    final a = achados.remove(id);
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
      windows: a?.windows,
      android: a?.android,
    ));
  }
  // App publicado que ainda não está no apps.json aparece mesmo assim.
  for (final e in achados.entries) {
    if (e.value.windows != null || e.value.android != null) {
      lista.add(AppInfo(id: e.key, nome: e.value.nome, windows: e.value.windows, android: e.value.android));
    }
  }
  return lista;
}
