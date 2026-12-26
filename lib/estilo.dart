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

/// Cenário em pixels com quadros prontos e itens que passeiam por cima. Tudo
/// vem em uma imagem só ([folha]), então um design animado também chega pelo
/// GitHub, sem atualizar o launcher.
class Cenario {
  final Arquivo folha;
  final int largura, altura, quadros, colunas;
  final double fps;
  final List<Item> itens;

  /// "ambiente" no json: movimento contínuo e imagem lisa, no lugar de pixels
  /// inteiros. Tem outro nome para as versões antigas do launcher o ignorarem.
  final bool suave;
  final Size quadro; // tamanho do fundo na folha; pode ser menor que o cenário
  final List<Onda> ondas;
  const Cenario(this.folha, this.largura, this.altura, this.quadros, this.colunas, this.fps, this.itens,
      {this.suave = false, required this.quadro, this.ondas = const []});

  static int? _inteiro(Object? v, int min, int max) => v is int && v >= min && v <= max ? v : null;

  static Cenario? ler(Object? j, {bool suave = false}) {
    if (j is! Map) return null;
    final folha = Estilo.arquivo(j['folha'], const {'png', 'webp'}, 6 << 20);
    final l = _inteiro(j['largura'], 16, 2048), a = _inteiro(j['altura'], 16, 2048);
    final q = _inteiro(j['quadros'], 1, 256), c = _inteiro(j['colunas'], 1, 64);
    if (folha == null || l == null || a == null || q == null || c == null) return null;
    return Cenario(folha, l, a, q, c, Estilo.numero(j['fps'], 6, .1, 30),
        [if (j['itens'] is List) for (final i in (j['itens'] as List).take(200)) ?Item.ler(i)],
        suave: suave,
        quadro: switch (suave ? Item._nums(j['quadro'], 2) : null) {
          [final x, final y] when x > 0 && y > 0 => Size(x, y),
          _ => Size(l.toDouble(), a.toDouble()),
        },
        ondas: [if (j['ondas'] is List) for (final o in (j['ondas'] as List).take(40)) ?Onda.ler(o)]);
  }
}

/// Faixa de luz com crista ondulada e cauda macia. As medidas são frações do
/// cenário. No segundo zero ela está na posição original, e sempre volta a ela.
class Onda {
  final double base, altura, voltas, fase, cauda, fio, corpo, linha, pontas;
  final (double, double, double) segunda; // altura, voltas e fase de outra onda somada
  final (double, double) mexe, sobe, respira; // quanto e em quantos segundos
  final Color cor;
  const Onda(this.base, this.altura, this.voltas, this.fase, this.cauda, this.fio, this.corpo, this.linha, this.pontas, this.segunda, this.mexe, this.sobe,
      this.respira, this.cor);

  static Onda? ler(Object? j) {
    if (j is! Map) return null;
    double n(String k, double padrao, double min, double max) => Estilo.numero(j[k], padrao, min, max);
    (double, double) par(String k) => switch (Item._nums(j[k], 2)) { [final a, final b] when b > 0 => (a, b), _ => (0, 1) };
    return Onda(n('base', .5, -1, 2), n('altura', .1, 0, 1), n('voltas', 1, 0, 20), n('fase', 0, -100, 100), n('cauda', 0, 0, 1), n('fio', .002, 0, .1),
        n('corpo', 0, 0, 1), n('linha', 0, 0, 1), n('pontas', 1, 0, 1),
        switch (Item._nums(j['segunda'], 3)) { [final a, final b, final c] => (a, b, c), _ => (0, 0, 0) },
        par('mexe'), par('sobe'), par('respira'), Estilo._cor(j['cor']) ?? const Color(0xFFFFFFFF));
  }
}

/// Algo que se mexe: bicho, nuvem, sol, bolha.
class Item {
  /// Recortes da folha, um por quadro.
  final List<Rect> quadros;
  final double fps, fase;

  /// Pontos (segundo, x, y). Dois pontos no mesmo lugar são uma pausa; no fim,
  /// volta ao começo.
  final List<(double, double, double)> caminho;

  /// Quadro usado na pausa, que não entra no movimento. -1: o primeiro.
  final int parado;
  final bool vira; // espelha quando vai para a esquerda
  final bool sempre; // continua mexendo na pausa
  final (double, double)? balanco; // altura e período do sobe e desce
  final (double, double, double)? luz; // brilho mínimo, máximo e período
  final (double, double)? vaivem; // largura e período do balanço para os lados
  final List<(double, double)> opacidade; // pontos (segundo, 0 a 1), em ciclo
  final bool soma; // clareia o que está atrás, como luz
  const Item(this.quadros, this.fps, this.fase, this.caminho, this.parado, this.vira, this.sempre, this.balanco, this.luz,
      {this.vaivem, this.opacidade = const [], this.soma = false});

  static List<double>? _nums(Object? v, int n) {
    if (v is! List || v.length != n || v.any((x) => x is! num || !x.isFinite)) return null;
    return [for (final x in v) (x as num).toDouble()];
  }

  static Item? ler(Object? j) {
    if (j is! Map || j['quadros'] is! List || j['caminho'] is! List) return null;
    final quadros = <Rect>[], caminho = <(double, double, double)>[];
    for (final q in (j['quadros'] as List).take(64)) {
      final n = _nums(q, 4);
      if (n == null || n[2] <= 0 || n[3] <= 0) return null;
      quadros.add(Rect.fromLTWH(n[0], n[1], n[2], n[3]));
    }
    for (final p in (j['caminho'] as List).take(64)) {
      final n = _nums(p, 3);
      if (n == null || (caminho.isEmpty ? n[0] != 0 : n[0] < caminho.last.$1)) return null;
      caminho.add((n[0], n[1], n[2]));
    }
    if (quadros.isEmpty || caminho.isEmpty) return null;
    final opacidade = <(double, double)>[];
    if (j['opacidade'] is List) {
      for (final p in (j['opacidade'] as List).take(64)) {
        final n = _nums(p, 2);
        if (n == null || (opacidade.isEmpty ? n[0] != 0 : n[0] < opacidade.last.$1)) return null;
        opacidade.add((n[0], n[1].clamp(0.0, 1.0)));
      }
    }
    final v = _nums(j['vaivem'], 2);
    final b = _nums(j['balanco'], 2), l = _nums(j['luz'], 3), parado = j['parado'];
    return Item(
      quadros,
      Estilo.numero(j['fps'], 0, 0, 30),
      Estilo.numero(j['fase'], 0, 0, 1e5),
      caminho,
      parado is int && parado > 0 && parado < quadros.length ? parado : -1,
      j['vira'] == true,
      j['sempre'] == true,
      b != null && b[1] > 0 ? (b[0], b[1]) : null,
      l != null && l[2] > 0 ? (l[0].clamp(0.0, 1.0), l[1].clamp(0.0, 1.0), l[2]) : null,
      vaivem: v != null && v[1] > 0 ? (v[0], v[1]) : null,
      opacidade: opacidade,
      soma: j['soma'] == true,
    );
  }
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

  /// Versão animada da [imagem].
  final Cenario? cenario;
  bool get temAnimacao => cenario != null || cena.isNotEmpty;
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
    this.cenario,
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
  static double numero(Object? v, double padrao, double min, double max) => v is num && v.isFinite ? v.toDouble().clamp(min, max) : padrao;

  static Arquivo? arquivo(Object? j, Set<String> extensoes, int maximo) {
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
    final paradas = t['paradas'] is List ? [for (final p in t['paradas'] as List) numero(p, 0, 0, 1)] : null, corTitulo = _cores(t['cores']);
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
      imagem: arquivo(j['imagem'], const {'jpg', 'jpeg', 'png', 'webp'}, 6 << 20),
      fonte: arquivo(j['fonte'], const {'ttf', 'otf'}, 2 << 20),
      cenario: Cenario.ler(j['ambiente'], suave: true) ?? Cenario.ler(j['cenario']),
      raio: numero(j['raio'], base.raio, 0, 60),
      lado: numero(j['lado'], base.lado, 90, 400),
      opacidade: numero(j['opacidade'], base.opacidade, 0, 1),
      larguraMaxima: numero(j['larguraMaxima'], base.larguraMaxima, 400, 2400),
      titulo: numero(t['tamanho'], base.titulo, 16, 80),
      espacoDoTitulo: numero(t['espaco'], base.espacoDoTitulo, -3, 12),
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
    nome: "Retrowave 80's",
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
