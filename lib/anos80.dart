import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'catalogo.dart';
import 'loja.dart';
import 'telas.dart';

// Design 80's: uma cidade futurista à noite. O neon em volta de cada app diz o
// estado dele: aceso, instalado; apagado, não instalado; acendendo, baixando.

const _noite = Color(0xFF07051A);
const _violeta = Color(0xFF2A0F45);
const _poluicao = Color(0xFFE8703A);
const _magenta = Color(0xFFFF3D9A);
const _ciano = Color(0xFF3DF0FF);
const _claro = Color(0xFFF3E9FF);
const _lilas = Color(0xFFC9B8E8);
const _placa = Color(0xFF120A28);

ThemeData temaAnos80() {
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(6));
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _magenta, brightness: Brightness.dark)
        .copyWith(primary: _magenta, onPrimary: _noite, secondary: _ciano, surface: _placa, onSurface: _claro),
    scaffoldBackgroundColor: _noite,
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: forma, minimumSize: const Size(96, 44), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
    dialogTheme: const DialogThemeData(backgroundColor: _placa, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: _placa, surfaceTintColor: Colors.transparent, showDragHandle: true),
    popupMenuTheme: const PopupMenuThemeData(color: Color(0xFF23133F), surfaceTintColor: Colors.transparent),
  );
}

class TelaAnos80 extends StatelessWidget {
  final Loja loja;
  final List<AppInfo> apps;
  final List<Recado> recados;
  final VoidCallback ajustes;
  const TelaAnos80({super.key, required this.loja, required this.apps, required this.recados, required this.ajustes});

  static const _vao = 20.0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          const Cidade(),
          SafeArea(
            child: RefreshIndicator(
              onRefresh: loja.atualizarCatalogo,
              child: LayoutBuilder(builder: (context, c) {
                final margem = c.maxWidth < 600 ? 16.0 : 36.0;
                final largura = math.min(c.maxWidth - margem * 2, 1160.0);
                final colunas = math.max(2, ((largura + _vao) / (190 + _vao)).floor());
                final lado = (largura - _vao * (colunas - 1)) / colunas;
                return ListView(
                  padding: EdgeInsets.fromLTRB(margem, 24, margem, 40),
                  children: [
                    Row(children: [
                      const Expanded(child: _Letreiro()),
                      if (loja.carregando)
                        const Padding(
                            padding: EdgeInsets.all(12), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: _ciano)))
                      else
                        IconButton(
                            tooltip: 'Procurar atualizações', color: _ciano, onPressed: loja.atualizarCatalogo, icon: const Icon(Icons.refresh)),
                      IconButton(tooltip: 'Ajustes', color: _ciano, onPressed: ajustes, icon: const Icon(Icons.settings_outlined)),
                    ]),
                    const SizedBox(height: 24),
                    for (final r in recados)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                        decoration: BoxDecoration(
                            color: _placa.withValues(alpha: .92), borderRadius: BorderRadius.circular(6), border: Border.all(color: _ciano.withValues(alpha: .6))),
                        child: Row(children: [
                          Expanded(child: Text(r.texto, style: const TextStyle(color: _claro))),
                          TextButton(onPressed: r.acao, style: TextButton.styleFrom(foregroundColor: _ciano), child: Text(r.botao)),
                        ]),
                      ),
                    if (apps.isEmpty && !loja.carregando && loja.aviso == null)
                      const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Text('Nenhum app publicado ainda.', style: TextStyle(color: _claro))),
                    for (var i = 0; i < apps.length; i += colunas)
                      Padding(
                        padding: const EdgeInsets.only(bottom: _vao + 4),
                        // Todos os quadros da fileira com a mesma altura.
                        child: IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: _vao, children: [
                            for (final a in apps.skip(i).take(colunas)) SizedBox(width: lado - .01, child: _Neon(loja, a, key: ValueKey(a.id))),
                          ]),
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        ]),
      );
}

class _Letreiro extends StatelessWidget {
  const _Letreiro();
  @override
  Widget build(BuildContext context) {
    const estilo = TextStyle(fontFamily: 'Bebas', fontSize: 52, height: 1, letterSpacing: 2);
    return Stack(children: [
      ExcludeSemantics(
        child: Text('Addes Launcher',
            style: estilo.copyWith(color: Colors.transparent, shadows: const [
              Shadow(color: _magenta, blurRadius: 22),
              Shadow(color: Color(0xAAFF3D9A), blurRadius: 6),
            ])),
      ),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        // Metal cromado: céu em cima, linha do horizonte, chão embaixo.
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF8FEFFF), Colors.white, Color(0xFF7A2C8F), Color(0xFFFF9BC8), Color(0xFFFFE3C2)],
          stops: [0, .47, .53, .78, 1],
        ).createShader(r),
        child: const Text('Addes Launcher', style: estilo),
      ),
    ]);
  }
}

/// Cor do app, clara e viva o bastante para parecer um tubo aceso.
Color _tubo(AppInfo a) {
  final h = HSLColor.fromColor(Color(a.cor));
  if (h.saturation < .3) return _ciano;
  return h.withSaturation(math.max(h.saturation, .9)).withLightness(h.lightness.clamp(.58, .72)).toColor();
}

class _Neon extends StatefulWidget {
  final Loja loja;
  final AppInfo app;
  const _Neon(this.loja, this.app, {super.key});
  @override
  State<_Neon> createState() => _NeonState();
}

class _NeonState extends State<_Neon> with SingleTickerProviderStateMixin {
  late final _giro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  bool _perto = false;

  @override
  void dispose() {
    _giro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loja = widget.loja, app = widget.app, s = loja.situacao(app);
    final tem = loja.instaladas[app.id], erro = loja.erros[app.id], cor = _tubo(app);
    final pronto = s == Situacao.abrir || s == Situacao.atualizar;
    final parado = s == Situacao.emBreve || s == Situacao.semVersao;

    final girar = s == Situacao.instalando && !MediaQuery.disableAnimationsOf(context);
    if (girar && !_giro.isAnimating) _giro.repeat();
    if (!girar && _giro.isAnimating) _giro.stop();

    final VoidCallback? tocar = pronto
        ? () => loja.abrir(app)
        : s == Situacao.instalar
            ? () => pedirApp(loja, app)
            : null;
    final texto = switch (s) {
      Situacao.instalar => 'Toque para instalar',
      Situacao.abrir when app.ehServidor => 'Toque para ver a situação',
      Situacao.atualizar => 'Versão $tem',
      _ => estadoDoApp(loja, app),
    };

    return Semantics(
      button: tocar != null,
      child: AnimatedBuilder(
        animation: _giro,
        builder: (context, filho) => CustomPaint(
          foregroundPainter: _TuboPintor(
            cor: cor,
            aceso: pronto ? 1 : (s == Situacao.baixando ? loja.progresso(app) : 0),
            giro: girar ? _giro.value : null,
            forte: _perto,
          ),
          child: filho,
        ),
        child: Material(
          color: _placa.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(_TuboPintor.raio),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: tocar,
            onHover: (v) => setState(() => _perto = v),
            onFocusChange: (v) => setState(() => _perto = v),
            splashColor: cor.withValues(alpha: .25),
            hoverColor: cor.withValues(alpha: .08),
            focusColor: cor.withValues(alpha: .16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(fit: StackFit.expand, children: [
                  Opacity(opacity: pronto ? 1 : (parado ? .35 : .6), child: _Arte(app, cor)),
                  if (s == Situacao.baixando)
                    Center(
                      child: Text('${(loja.progresso(app) * 100).round()}%',
                          style: TextStyle(fontFamily: 'Bebas', fontSize: 56, height: 1, color: Colors.white, shadows: [Shadow(color: cor, blurRadius: 18)])),
                    ),
                  if (s == Situacao.atualizar)
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: _ciano, foregroundColor: _noite),
                        onPressed: () => pedirApp(loja, app),
                        child: const Text('Atualizar'),
                      ),
                    ),
                  if (tem != null && pronto)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Material(
                        color: _noite.withValues(alpha: .72),
                        shape: const CircleBorder(),
                        child: PopupMenuButton<void>(
                          tooltip: 'Mais opções',
                          iconColor: _claro,
                          itemBuilder: (_) => [
                            PopupMenuItem(onTap: () => desinstalarApp(context, loja, app), child: Text(app.ehServidor ? 'Tirar do acervo' : 'Desinstalar')),
                          ],
                        ),
                      ),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.nome,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'Bebas', fontSize: 24, height: 1.05, letterSpacing: .8, color: parado ? _lilas : _claro)),
                  const SizedBox(height: 4),
                  Text(erro ?? texto, style: TextStyle(fontSize: 13, height: 1.3, color: erro != null ? alerta : _lilas)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Arte extends StatelessWidget {
  final AppInfo app;
  final Color cor;
  const _Arte(this.app, this.cor);
  @override
  Widget build(BuildContext context) {
    final letra = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_noite, Color.lerp(_violeta, cor, .45)!]),
      ),
      child: Center(
        child: Text(app.nome.isEmpty ? '?' : app.nome.characters.first.toUpperCase(),
            style: TextStyle(
                fontFamily: 'Bebas', fontSize: 110, height: 1.1, color: Color.lerp(cor, Colors.white, .75), shadows: [Shadow(color: cor, blurRadius: 26), Shadow(color: cor, blurRadius: 8)])),
      ),
    );
    return app.icone.isEmpty ? letra : Image.network(app.icone, fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => letra);
  }
}

class _TuboPintor extends CustomPainter {
  static const raio = 12.0;
  final Color cor;
  final double aceso; // 0 apagado, 1 inteiro
  final double? giro; // instalando: um trecho aceso percorre o tubo
  final bool forte;
  const _TuboPintor({required this.cor, required this.aceso, required this.giro, required this.forte});

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(raio));
    final traco = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
        r,
        traco
          ..strokeWidth = 2
          ..color = Color.lerp(cor, _violeta, .45)!.withValues(alpha: forte ? 1 : .7));

    void acender(Path p) {
      canvas.drawPath(
          p,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = forte ? 12 : 8
            ..color = cor.withValues(alpha: forte ? .95 : .7)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, forte ? 13 : 9));
      canvas.drawPath(
          p,
          traco
            ..strokeWidth = 4
            ..color = cor);
      canvas.drawPath(
          p,
          traco
            ..strokeWidth = 1.6
            ..color = Color.lerp(cor, Colors.white, .8)!);
    }

    final caminho = Path()..addRRect(r);
    if (aceso >= 1) return acender(caminho);
    final m = caminho.computeMetrics().first;
    if (giro != null) {
      final a = giro! * m.length, b = a + m.length * .3;
      acender(m.extractPath(a, math.min(b, m.length)));
      if (b > m.length) acender(m.extractPath(0, b - m.length));
    } else if (aceso > 0) {
      acender(m.extractPath(0, m.length * aceso));
    }
  }

  @override
  bool shouldRepaint(_TuboPintor o) => o.cor != cor || o.aceso != aceso || o.giro != giro || o.forte != forte;
}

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
