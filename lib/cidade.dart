import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'animacao.dart';

// Cena do Design 80's: uma cidade futurista à noite, na chuva.

const _noite = Color(0xFF07051A);
const _violeta = Color(0xFF2A0F45);
const _poluicao = Color(0xFFE8703A);
const _magenta = Color(0xFFFF3D9A);
const _ciano = Color(0xFF3DF0FF);

Offset _centroDoSol(Size t, double chao, double u) => Offset(t.width * .72, chao - 150 * u);

/// Halo do sol, desenhado uma vez. São polígonos somados: círculos grandes e
/// degradês redondos saem quadrados ou com borda sem placa de vídeo.
final ui.Image _halo = () {
  const lado = 384.0, voltas = 48;
  final g = ui.PictureRecorder(), c = Canvas(g), tinta = Paint()..color = _magenta.withValues(alpha: .036);
  for (var i = 1; i <= voltas; i++) {
    final r = lado / 2 * (.34 + .66 * i / voltas);
    c.drawPath(
        Path()..addPolygon([for (var k = 0; k < 90; k++) Offset(lado / 2 + r * math.cos(k * math.pi / 45), lado / 2 + r * math.sin(k * math.pi / 45))], true), tinta);
  }
  final p = g.endRecording(), imagem = p.toImageSync(lado.toInt(), lado.toInt());
  p.dispose();
  return imagem;
}();

/// Sol cortado em faixas. [pulso] vai de 0 a 1.
void _pintarSol(Canvas canvas, Offset sol, double r, double pulso) {
  final alcance = r * (2.0 + .5 * pulso);
  canvas.drawImageRect(
      _halo,
      Offset.zero & Size(_halo.width.toDouble(), _halo.height.toDouble()),
      Rect.fromCircle(center: sol, radius: alcance),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, .6 + .4 * pulso));
  final luz = Paint()
    ..shader = ui.Gradient.linear(sol - Offset(0, r), sol + Offset(0, r),
        [Color.lerp(const Color(0xFFFFD27A), const Color(0xFFFFF3CF), pulso)!, Color.lerp(_magenta, const Color(0xFFFF7FB4), pulso)!]);
  final u = r / 150;
  var y = sol.dy - r, faixa = r * .95, corte = 3 * u;
  while (y < sol.dy + r) {
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(sol.dx - r, y, r * 2, faixa));
    canvas.drawCircle(sol, r, luz);
    canvas.restore();
    y += faixa + corte;
    faixa = math.max(faixa * (faixa > r * .5 ? .2 : .86), 5 * u);
    corte += 1.6 * u;
  }
}

/// A cidade inteira, sem movimento.
class CidadeParada extends CustomPainter {
  const CidadeParada();
  @override
  void paint(Canvas canvas, Size size) => _pintarCidade(size, canvas, canvas, canvas);
  @override
  bool shouldRepaint(CidadeParada o) => false;
}

/// O cenário é desenhado uma vez por tamanho e guardado como imagem, para não
/// pesar em computadores antigos. Animado, são três camadas, que a câmera move
/// em medidas diferentes para dar profundidade.
class Cidade extends StatefulWidget {
  final bool animada;
  const Cidade({super.key, required this.animada});
  @override
  State<Cidade> createState() => _CidadeState();
}

class _CidadeState extends State<Cidade> {
  List<ui.Image> _camadas = const [];
  (Size, bool)? _feita;

  void _soltar() {
    for (final i in _camadas) {
      i.dispose();
    }
    _camadas = const [];
  }

  @override
  void dispose() {
    _soltar();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final tela = c.biggest;
        if (tela.isEmpty || !tela.isFinite) return const ColoredBox(color: _noite);
        // A sobra em volta é por onde a câmera anda.
        final tamanho = widget.animada ? tela * _CidadeViva.sobra : tela;
        final escala = math.min(MediaQuery.devicePixelRatioOf(context), 2400 / tamanho.longestSide).clamp(.5, 2.0);
        if (_feita != (tamanho * escala, widget.animada)) {
          _soltar();
          final n = widget.animada ? 3 : 1;
          final gravadores = [for (var i = 0; i < n; i++) ui.PictureRecorder()];
          final telas = [for (final g in gravadores) Canvas(g)..scale(escala)];
          _pintarCidade(tamanho, telas.first, telas[n ~/ 2], telas.last);
          _camadas = [
            for (final g in gravadores)
              () {
                final p = g.endRecording(), i = p.toImageSync((tamanho.width * escala).ceil(), (tamanho.height * escala).ceil());
                p.dispose();
                return i;
              }(),
          ];
          _feita = (tamanho * escala, widget.animada);
        }
        if (!widget.animada) return RawImage(image: _camadas.single, fit: BoxFit.fill, width: tela.width, height: tela.height);
        return Relogio(
          fps: 30,
          builder: (_, tempo) => RepaintBoundary(child: CustomPaint(size: tela, painter: _CidadeViva(_camadas, tempo))),
        );
      });
}

class _CidadeViva extends CustomPainter {
  static const sobra = 1.10;
  final List<ui.Image> camadas;
  final ValueListenable<double> tempo;
  _CidadeViva(this.camadas, this.tempo) : super(repaint: tempo);

  static final _gotas = () {
    final s = math.Random(2049);
    return [for (var i = 0; i < 210; i++) (s.nextDouble(), s.nextDouble(), s.nextDouble())];
  }();

  static double _onda(double t, double periodo, [double fase = 0]) => math.sin(t * 2 * math.pi / periodo + fase);

  @override
  void paint(Canvas canvas, Size t) {
    final s = tempo.value, grande = t * sobra;
    canvas.save();
    canvas.clipRect(Offset.zero & t);

    // Alguém segurando a câmera, bem devagar: ondas longas que não se repetem
    // juntas, um respiro e uma inclinação que mal se nota.
    final alcance = t.shortestSide * .016;
    final camera = Offset(_onda(s, 17) + .55 * _onda(s, 9.3, 1.1) + .18 * _onda(s, 4.1, 2), .8 * _onda(s, 13, .7) + .45 * _onda(s, 7.1, 2.4) + .2 * _onda(s, 3.7)) * alcance;
    final meio = t.center(Offset.zero);
    canvas.translate(meio.dx, meio.dy);
    canvas.rotate(.0032 * _onda(s, 19, .4) + .0016 * _onda(s, 8.3));
    canvas.translate(-meio.dx, -meio.dy);

    final canto = Offset(t.width - grande.width, t.height - grande.height) / 2;
    final tinta = Paint()..filterQuality = FilterQuality.low;
    void camada(ui.Image i, double forca) =>
        canvas.drawImageRect(i, Offset.zero & Size(i.width.toDouble(), i.height.toDouble()), (canto + camera * forca) & grande, tinta);

    camada(camadas[0], .35);
    final chao = grande.height * .76, u = _unidade(grande);
    // O brilho enche e esvazia sem pressa, com uma variação para não parecer máquina.
    final pulso = (.5 + .42 * _onda(s, 5.2) + .08 * _onda(s, 1.9)).clamp(0.0, 1.0);
    _pintarSol(canvas, canto + camera * .4 + _centroDoSol(grande, chao, u), 150 * u * (1 + .012 * pulso), pulso);
    camada(camadas[1], .65);
    camada(camadas[2], 1);

    // Chuva em duas distâncias: a de perto é maior e cai mais rápido.
    for (final (perto, inicio, fim) in [(false, 0, 140), (true, 140, 210)]) {
      final pontos = Float32List((fim - inicio) * 4);
      var k = 0;
      for (final (x, y, r) in _gotas.getRange(inicio, fim)) {
        final c = (perto ? 34 + 26 * r : 14 + 16 * r) * u, vel = (perto ? 1.25 : .8) * (.85 + .3 * r);
        final py = ((y + s * vel) % 1) * (t.height + c * 2) - c * 2, px = ((x + r) % 1) * t.width * 1.2 - (py + c) * .16 + camera.dx * (perto ? 1.4 : .8);
        pontos[k++] = px;
        pontos[k++] = py;
        pontos[k++] = px - c * .16;
        pontos[k++] = py + c;
      }
      canvas.drawRawPoints(
          ui.PointMode.lines,
          pontos,
          Paint()
            ..strokeWidth = math.max((perto ? 1.3 : .8) * u, .6)
            ..color = const Color(0xFFBFE9FF).withValues(alpha: perto ? .30 : .20));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CidadeViva o) => o.camadas != camadas || o.tempo != tempo;
}

/// Uma unidade que acompanha a tela, para a miniatura ficar igual.
double _unidade(Size t) => math.max(t.height, t.width * .55) / 720;

/// Desenha o céu, os prédios de longe e os de perto com a rua. Com a mesma tela
/// nas três partes, sai a cena completa, com sol e chuva parados.
void _pintarCidade(Size t, Canvas ceu, Canvas fundo, Canvas frente) {
  final sozinho = identical(ceu, frente);
  final w = t.width, h = t.height, chao = h * .76, sorte = math.Random(1984);
  final u = _unidade(t);
  for (final c in {ceu, fundo, frente}) {
    c.save();
    c.clipRect(Offset.zero & t);
  }

  // Degradês de várias cores saem com cortes em algumas placas de vídeo;
  // em trechos de duas cores, saem certos em todas.
  void degrade(double y0, double y1, List<Color> cores) {
    final passo = (y1 - y0) / (cores.length - 1);
    for (var i = 0; i < cores.length - 1; i++) {
      final a = y0 + passo * i, b = a + passo;
      (y0 == 0 ? ceu : frente).drawRect(Rect.fromLTRB(0, a, w, b + .5), Paint()..shader = ui.Gradient.linear(Offset(0, a), Offset(0, b), [cores[i], cores[i + 1]]));
    }
  }

  degrade(0, chao, const [_noite, Color(0xFF170A33), _violeta, Color(0xFF6B2150), Color(0xFFB8454C), _poluicao]);

  if (!sozinho) ceu.drawRect(Rect.fromLTRB(0, chao, w, h), Paint()..color = _poluicao);
  final sol = _centroDoSol(t, chao, u);
  if (sozinho) _pintarSol(ceu, sol, 150 * u, .5);

  // Holofotes na poluição.
  for (final (x, inclina) in [(.16, .10), (.42, -.07)]) {
    final base = Offset(w * x, chao), ponta = Offset(w * x + h * inclina * 3, 0);
    fundo.drawPath(
        Path()
          ..moveTo(base.dx, base.dy)
          ..lineTo(ponta.dx - 60 * u, 0)
          ..lineTo(ponta.dx + 60 * u, 0)
          ..close(),
        Paint()..shader = ui.Gradient.linear(base, ponta, [_ciano.withValues(alpha: .2), _ciano.withValues(alpha: 0)]));
  }

  // Três fileiras de prédios, da mais longe para a mais perto.
  final reflexos = <(double, Color)>[];
  for (final (camada, cor, baixo, alto, largo) in [
    (0, const Color(0xFF6B2548), 60.0, 170.0, 46.0),
    (1, const Color(0xFF35133F), 90.0, 270.0, 64.0),
    (2, const Color(0xFF0E0820), 60.0, 330.0, 92.0),
  ]) {
    final canvas = camada == 2 ? frente : fundo;
    var x = -20 * u * sorte.nextDouble();
    while (x < w) {
      final l = (largo * (.6 + sorte.nextDouble() * .8)) * u;
      // Os prédios da frente abrem espaço no meio, onde está o sol.
      final perto = camada == 2 ? (((x + l / 2) / w - .66).abs() * 2.1).clamp(.12, 1.0) : 1.0;
      final a = (baixo + (alto - baixo) * sorte.nextDouble() * perto) * u;
      final topo = chao - a;
      final p = Paint()..color = cor;
      // Animado, a base passa por baixo da rua: a câmera não abre fresta.
      canvas.drawRect(Rect.fromLTRB(x, topo, x + l, sozinho || camada == 2 ? chao : chao + 40 * u), p);
      final tipo = sorte.nextInt(4);
      if (tipo == 0) {
        canvas.drawRect(Rect.fromLTRB(x + l * .2, topo - 22 * u, x + l * .8, topo), p);
        canvas.drawRect(Rect.fromLTRB(x + l * .36, topo - 40 * u, x + l * .64, topo), p);
      } else if (tipo == 1) {
        canvas.drawRect(Rect.fromLTRB(x + l * .48, topo - 60 * u, x + l * .52, topo), p);
        canvas.drawCircle(Offset(x + l * .5, topo - 60 * u), 2 * u, Paint()..color = const Color(0xFFFF5A5A));
      } else if (tipo == 2) {
        canvas.drawPath(
            Path()
              ..moveTo(x, topo)
              ..lineTo(x + l, topo - 34 * u)
              ..lineTo(x + l, topo)
              ..close(),
            p);
      }
      if (camada > 0) {
        final janela = camada == 1 ? 3.0 * u : 4.0 * u, passo = janela * 2.6;
        for (var jy = topo + passo; jy < chao - passo; jy += passo) {
          for (var jx = x + passo * .7; jx < x + l - passo; jx += passo) {
            final n = sorte.nextDouble();
            if (n > (camada == 1 ? .2 : .26)) continue;
            canvas.drawRect(
                Rect.fromLTWH(jx, jy, janela, janela * 1.1), Paint()..color = (n < .05 ? _ciano : const Color(0xFFFFC36B)).withValues(alpha: camada == 1 ? .5 : .8));
          }
        }
      }
      if (camada == 2 && a > 110 * u && sorte.nextDouble() < .75) {
        final neon = [_magenta, _ciano, const Color(0xFFFFB03D)][sorte.nextInt(3)];
        final placa = RRect.fromRectAndRadius(Rect.fromLTWH(x + l * .72, topo + 18 * u, 9 * u, math.min(a * .55, 120 * u)), Radius.circular(3 * u));
        canvas.drawRRect(
            placa.inflate(4 * u),
            Paint()
              ..color = neon.withValues(alpha: .8)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 * u));
        canvas.drawRRect(placa, Paint()..color = Color.lerp(neon, Colors.white, .55)!);
        reflexos.add((placa.center.dx, neon));
      }
      x += l + (camada == 2 ? 6 * u * sorte.nextDouble() : 0);
    }
  }

  // Rastros de veículos entre os prédios.
  for (final (x, alto, comprido, cor) in [(.08, 300.0, 150.0, _ciano), (.46, 372.0, 210.0, _magenta), (.83, 420.0, 120.0, const Color(0xFFFFD98A))]) {
    final a = Offset(w * x, chao - alto * u), b = a + Offset(comprido * u, -14 * u);
    fundo.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 2 * u
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(a, b, [cor.withValues(alpha: 0), Color.lerp(cor, Colors.white, .5)!]));
  }

  // Rua molhada: malha em perspectiva e reflexo dos letreiros.
  final rua = Rect.fromLTRB(0, chao, w, h);
  degrade(chao, h, const [Color(0xFF4A1846), Color(0xFF1B0C33), Color(0xFF0E0722), _noite]);
  frente.save();
  frente.clipRect(rua);
  for (final (x, cor) in [...reflexos, (sol.dx, _poluicao)]) {
    final larga = x == sol.dx ? 120 * u : 16 * u;
    // Camadas cada vez mais estreitas deixam a borda macia.
    for (var i = 1; i <= 10; i++) {
      final l = larga * 1.5 * i / 10;
      frente.drawRect(Rect.fromLTRB(x - l, chao, x + l, h),
          Paint()..shader = ui.Gradient.linear(Offset(0, chao), Offset(0, h), [cor.withValues(alpha: .085), cor.withValues(alpha: 0)]));
    }
  }
  final malha = Paint()
    ..strokeWidth = 1.3 * u
    ..color = _magenta.withValues(alpha: .55);
  final centro = w * .5;
  for (var i = -24; i <= 24; i++) {
    frente.drawLine(Offset(centro + i * w * .045, chao), Offset(centro + i * w * .2, h), malha);
  }
  for (var i = 0; i < 10; i++) {
    final yy = chao + (h - chao) * math.pow(i / 9, 2.2);
    frente.drawLine(Offset(0, yy), Offset(w, yy), malha);
  }
  frente.restore();
  frente.drawRect(
      Rect.fromLTWH(0, chao - 1.5 * u, w, 3 * u),
      Paint()
        ..color = const Color(0xFFFFC7DE)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * u));

  if (sozinho) {
    final chuva = Paint()
      ..strokeWidth = math.max(.8 * u, .4)
      ..color = const Color(0xFFBFE9FF).withValues(alpha: .16);
    for (var i = 0; i < 170; i++) {
      final a = Offset(sorte.nextDouble() * w * 1.05, sorte.nextDouble() * h), c = (14 + sorte.nextDouble() * 30) * u;
      frente.drawLine(a, a + Offset(-c * .16, c), chuva);
    }
  }
  for (final c in {ceu, fundo, frente}) {
    c.restore();
  }
}
