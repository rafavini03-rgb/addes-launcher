import 'dart:convert';
import 'dart:ui';

import 'catalogo.dart' show caminhoSeguro;
import 'config.dart';

/// Um design descrito só por dados. Os que vêm no loja/designs.json aparecem
/// nos Ajustes sem precisar atualizar o launcher.
enum Modo { lista, grade, icones }

enum Efeito { plano, neon, brilho }

/// Suba quando um design novo depender de algo que versões antigas do launcher
/// não sabem desenhar; elas simplesmente não o mostram.
const formatoDosDesigns = 1;

/// Arquivo de um design (imagem ou fonte). Só é baixado quando ele é escolhido.
class Arquivo {
  final Uri url;
  final int tamanho;
  final String sha256, extensao;
  const Arquivo(this.url, this.tamanho, this.sha256, this.extensao);
  String get nome => '$sha256.$extensao';
}

class Estilo {
  final String id, nome;
  final Modo modo;
  final Efeito efeito;
  final Color fundo, painel, painelAlto, texto, apagado, destaque, sobreDestaque, icones, alerta;

  /// Cores do fundo, de cima para baixo. Com menos de duas, vale [fundo].
  final List<Color> ceu;
  final String cena; // desenho que já vem no launcher: 'cidade'
  final Arquivo? imagem, fonte;
  final double raio, lado, opacidade, larguraMaxima;
  final double titulo, espacoDoTitulo;
  final List<Color> corDoTitulo;
  final List<double>? paradasDoTitulo;
  final Color? brilhoDoTitulo;

  const Estilo({
    required this.id,
    required this.nome,
    this.modo = Modo.grade,
    this.efeito = Efeito.plano,
    this.fundo = const Color(0xFF12181F),
    this.painel = const Color(0xFF1B232C),
    this.painelAlto = const Color(0xFF26313D),
    this.texto = const Color(0xFFFFFFFF),
    this.apagado = const Color(0xFFA7B4C2),
    this.destaque = const Color(0xFFF2B33D),
    this.sobreDestaque = const Color(0xFF12181F),
    this.icones = const Color(0xFFFFFFFF),
    this.alerta = const Color(0xFFFF9B8A),
    this.ceu = const [],
    this.cena = '',
    this.imagem,
    this.fonte,
    this.raio = 12,
    this.lado = 190,
    this.opacidade = 1,
    this.larguraMaxima = 1160,
    this.titulo = 38,
    this.espacoDoTitulo = .5,
    this.corDoTitulo = const [],
    this.paradasDoTitulo,
    this.brilhoDoTitulo,
  });

  /// Nome da fonte carregada; sem arquivo próprio, a do launcher.
  String get familia => fonte == null ? 'Bebas' : 'design-${fonte!.sha256}';

  static final _id = RegExp(r'^[a-z0-9][a-z0-9-]{0,40}$');
  static final _hex = RegExp(r'^#([0-9A-Fa-f]{6})$');
  static final _sha = RegExp(r'^[0-9a-f]{64}$');

  static Color? _cor(Object? v) {
    final m = _hex.firstMatch('$v');
    return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }

  static List<Color> _cores(Object? v) => v is List ? [for (final c in v.take(12)) ?_cor(c)] : const [];
  static double _num(Object? v, double padrao, double min, double max) => v is num && v.isFinite ? v.toDouble().clamp(min, max) : padrao;

  static Arquivo? _arquivo(Object? j, Set<String> extensoes, int maximo) {
    if (j is! Map) return null;
    final caminho = '${j['arquivo']}', sha = '${j['sha256']}', tamanho = j['tamanho'];
    final ext = caminho.split('.').last.toLowerCase();
    if (!caminhoSeguro(caminho) || !extensoes.contains(ext) || !_sha.hasMatch(sha)) return null;
    if (tamanho is! int || tamanho <= 0 || tamanho > maximo) return null;
    return Arquivo(Uri.https('raw.githubusercontent.com', '/$repositorio/main/loja/designs/$caminho'), tamanho, sha, ext);
  }

  static Estilo? ler(Object? j) {
    if (j is! Map || !_id.hasMatch('${j['id']}') || j['nome'] is! String) return null;
    if (j['formato'] is int && (j['formato'] as int) > formatoDosDesigns) return null;
    final id = '${j['id']}';
    const base = Estilo(id: '', nome: '');
    final cores = j['cores'] is Map ? j['cores'] as Map : const {}, t = j['titulo'] is Map ? j['titulo'] as Map : const {};
    final paradas = t['paradas'] is List ? [for (final p in t['paradas'] as List) _num(p, 0, 0, 1)] : null, corTitulo = _cores(t['cores']);
    return Estilo(
      id: id,
      nome: j['nome'] as String,
      modo: Modo.values.asNameMap()[j['modo']] ?? Modo.grade,
      efeito: Efeito.values.asNameMap()[j['efeito']] ?? Efeito.plano,
      fundo: _cor(cores['fundo']) ?? base.fundo,
      painel: _cor(cores['painel']) ?? base.painel,
      painelAlto: _cor(cores['painelAlto']) ?? base.painelAlto,
      texto: _cor(cores['texto']) ?? base.texto,
      apagado: _cor(cores['apagado']) ?? base.apagado,
      destaque: _cor(cores['destaque']) ?? base.destaque,
      sobreDestaque: _cor(cores['sobreDestaque']) ?? base.sobreDestaque,
      icones: _cor(cores['icones']) ?? base.icones,
      alerta: _cor(cores['alerta']) ?? base.alerta,
      ceu: _cores(j['ceu']),
      cena: '${j['cena'] ?? ''}',
      imagem: _arquivo(j['imagem'], const {'jpg', 'jpeg', 'png', 'webp'}, 6 << 20),
      fonte: _arquivo(j['fonte'], const {'ttf', 'otf'}, 2 << 20),
      raio: _num(j['raio'], base.raio, 0, 60),
      lado: _num(j['lado'], base.lado, 90, 400),
      opacidade: _num(j['opacidade'], base.opacidade, 0, 1),
      larguraMaxima: _num(j['larguraMaxima'], base.larguraMaxima, 400, 2400),
      titulo: _num(t['tamanho'], base.titulo, 16, 80),
      espacoDoTitulo: _num(t['espaco'], base.espacoDoTitulo, -3, 12),
      corDoTitulo: corTitulo,
      paradasDoTitulo: paradas != null && paradas.length == corTitulo.length ? paradas : null,
      brilhoDoTitulo: _cor(t['brilho']),
    );
  }

  /// O que vem no launcher, somado ao que veio do GitHub. Um design baixado
  /// pode corrigir um que já vinha, menos o padrão, que é o porto seguro.
  static List<Estilo> juntar(String? texto) {
    final mapa = {for (final e in deFabrica) e.id: e};
    if (texto != null) {
      final j = jsonDecode(texto);
      if (j is! Map || j['designs'] is! List) throw const FormatException('Designs inválidos');
      for (final d in j['designs'] as List) {
        final e = ler(d);
        if (e != null && e.id != padrao.id) mapa[e.id] = e;
      }
    }
    return mapa.values.toList();
  }

  static const padrao = Estilo(id: 'padrao', nome: 'Padrão', modo: Modo.lista, larguraMaxima: 860);

  static const anos80 = Estilo(
    id: 'anos80',
    nome: "Design 80's",
    efeito: Efeito.neon,
    cena: 'cidade',
    fundo: Color(0xFF07051A),
    painel: Color(0xFF120A28),
    painelAlto: Color(0xFF23133F),
    texto: Color(0xFFF3E9FF),
    apagado: Color(0xFFC9B8E8),
    destaque: Color(0xFFFF3D9A),
    sobreDestaque: Color(0xFF07051A),
    icones: Color(0xFF3DF0FF),
    opacidade: .94,
    titulo: 52,
    espacoDoTitulo: 2,
    // Metal cromado: céu em cima, linha do horizonte, chão embaixo.
    corDoTitulo: [Color(0xFF8FEFFF), Color(0xFFFFFFFF), Color(0xFF7A2C8F), Color(0xFFFF9BC8), Color(0xFFFFE3C2)],
    paradasDoTitulo: [0, .47, .53, .78, 1],
    brilhoDoTitulo: Color(0xFFFF3D9A),
  );

  static const deFabrica = [padrao, anos80];
}
