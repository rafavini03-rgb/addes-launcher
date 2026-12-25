import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

// Cena do Design 80's: uma cidade futurista à noite, na chuva.

const _noite = Color(0xFF07051A);
const _violeta = Color(0xFF2A0F45);
const _poluicao = Color(0xFFE8703A);
const _magenta = Color(0xFFFF3D9A);
const _ciano = Color(0xFF3DF0FF);

/// O cenário é desenhado uma vez por tamanho e guardado como imagem, para não
/// pesar em computadores antigos.
class Cidade extends StatefulWidget {
  const Cidade({super.key});
  @override
  State<Cidade> createState() => _CidadeState();
}

class _CidadeState extends State<Cidade> {
  ui.Image? _imagem;
  Size _feita = Size.zero;

  @override
  void dispose() {
    _imagem?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final tamanho = c.biggest, escala = math.min(MediaQuery.devicePixelRatioOf(context), 2.0), pedida = tamanho * escala;
        if (tamanho.isEmpty || !tamanho.isFinite) return const ColoredBox(color: _noite);
        if (pedida != _feita) {
          final gravador = ui.PictureRecorder();
          final tela = Canvas(gravador)..scale(escala);
          const CidadePintor().paint(tela, tamanho);
          final desenho = gravador.endRecording();
          _imagem?.dispose();
          _imagem = desenho.toImageSync(pedida.width.ceil(), pedida.height.ceil());
          desenho.dispose();
          _feita = pedida;
        }
        return RawImage(image: _imagem, fit: BoxFit.fill, width: tamanho.width, height: tamanho.height);
      });
}

class CidadePintor extends CustomPainter {
  const CidadePintor();

  @override
  void paint(Canvas canvas, Size t) {
    final w = t.width, h = t.height, chao = h * .76, sorte = math.Random(1984);
    // Uma unidade que acompanha a tela, para a miniatura ficar igual.
    final u = math.max(h, w * .55) / 720;
    canvas.save();
    canvas.clipRect(Offset.zero & t);

    // Degradês de várias cores saem com cortes em algumas placas de vídeo;
    // em trechos de duas cores, saem certos em todas.
    void degrade(double y0, double y1, List<Color> cores) {
      final passo = (y1 - y0) / (cores.length - 1);
      for (var i = 0; i < cores.length - 1; i++) {
        final a = y0 + passo * i, b = a + passo;
        canvas.drawRect(Rect.fromLTRB(0, a, w, b + .5), Paint()..shader = ui.Gradient.linear(Offset(0, a), Offset(0, b), [cores[i], cores[i + 1]]));
      }
    }

    degrade(0, chao, const [_noite, Color(0xFF170A33), _violeta, Color(0xFF6B2150), Color(0xFFB8454C), _poluicao]);

    // Sol cortado em faixas.
    final sol = Offset(w * .72, chao - 150 * u), r = 150 * u;
    // Degradê no lugar de desfoque: fica igual em qualquer placa de vídeo.
    canvas.drawCircle(sol, r * 2,
        Paint()..shader = ui.Gradient.radial(sol, r * 2, [_magenta.withValues(alpha: .75), _magenta.withValues(alpha: 0)]));
    final luz = Paint()..shader = ui.Gradient.linear(sol - Offset(0, r), sol + Offset(0, r), const [Color(0xFFFFDE94), _magenta]);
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

    // Holofotes na poluição.
    for (final (x, inclina) in [(.16, .10), (.42, -.07)]) {
      final base = Offset(w * x, chao), ponta = Offset(w * x + h * inclina * 3, 0);
      canvas.drawPath(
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
      var x = -20 * u * sorte.nextDouble();
      while (x < w) {
        final l = (largo * (.6 + sorte.nextDouble() * .8)) * u;
        // Os prédios da frente abrem espaço no meio, onde está o sol.
        final perto = camada == 2 ? (((x + l / 2) / w - .66).abs() * 2.1).clamp(.12, 1.0) : 1.0;
        final a = (baixo + (alto - baixo) * sorte.nextDouble() * perto) * u;
        final topo = chao - a;
        final p = Paint()..color = cor;
        canvas.drawRect(Rect.fromLTRB(x, topo, x + l, chao), p);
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
      canvas.drawLine(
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
    canvas.save();
    canvas.clipRect(rua);
    for (final (x, cor) in [...reflexos, (sol.dx, _poluicao)]) {
      final larga = x == sol.dx ? 120 * u : 16 * u;
      // Camadas cada vez mais estreitas deixam a borda macia.
      for (var i = 1; i <= 10; i++) {
        final l = larga * 1.5 * i / 10;
        canvas.drawRect(Rect.fromLTRB(x - l, chao, x + l, h),
            Paint()..shader = ui.Gradient.linear(Offset(0, chao), Offset(0, h), [cor.withValues(alpha: .085), cor.withValues(alpha: 0)]));
      }
    }
    final malha = Paint()
      ..strokeWidth = 1.3 * u
      ..color = _magenta.withValues(alpha: .55);
    final centro = w * .5;
    for (var i = -24; i <= 24; i++) {
      canvas.drawLine(Offset(centro + i * w * .045, chao), Offset(centro + i * w * .2, h), malha);
    }
    for (var i = 0; i < 10; i++) {
      final yy = chao + (h - chao) * math.pow(i / 9, 2.2);
      canvas.drawLine(Offset(0, yy), Offset(w, yy), malha);
    }
    canvas.restore();
    canvas.drawRect(
        Rect.fromLTWH(0, chao - 1.5 * u, w, 3 * u),
        Paint()
          ..color = const Color(0xFFFFC7DE)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 * u));

    final chuva = Paint()
      ..strokeWidth = math.max(.8 * u, .4)
      ..color = const Color(0xFFBFE9FF).withValues(alpha: .16);
    for (var i = 0; i < 170; i++) {
      final a = Offset(sorte.nextDouble() * w * 1.05, sorte.nextDouble() * h), c = (14 + sorte.nextDouble() * 30) * u;
      canvas.drawLine(a, a + Offset(-c * .16, c), chuva);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CidadePintor o) => false;
}
