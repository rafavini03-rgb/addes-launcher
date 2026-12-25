import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'animacao.dart';
import 'catalogo.dart';
import 'cidade.dart';
import 'estilo.dart';
import 'loja.dart';
import 'telas.dart';

// As peças que os designs combinam: fundo, letreiro, abas, quadros e ícones.
//
// Degradês com várias cores saem com cortes em algumas placas de vídeo; por
// isso, os grandes são feitos em trechos de duas cores.

class CeuPintor extends CustomPainter {
  final List<Color> cores;
  const CeuPintor(this.cores);
  @override
  void paint(Canvas canvas, Size t) {
    final passo = t.height / (cores.length - 1);
    for (var i = 0; i < cores.length - 1; i++) {
      final a = passo * i, b = a + passo;
      canvas.drawRect(Rect.fromLTRB(0, a, t.width, b + .5), Paint()..shader = ui.Gradient.linear(Offset(0, a), Offset(0, b), [cores[i], cores[i + 1]]));
    }
  }

  @override
  bool shouldRepaint(CeuPintor o) => o.cores != cores;
}

class Fundo extends StatelessWidget {
  final Loja loja;
  final Estilo e;
  const Fundo(this.loja, this.e, {super.key});
  @override
  Widget build(BuildContext context) {
    final animar = loja.animado && !MediaQuery.disableAnimationsOf(context);
    if (e.cena == 'cidade') return Cidade(animada: animar);
    final f = loja.arquivoDe(e.imagem), c = animar ? e.cenario : null, folha = loja.arquivoDe(c?.folha);
    return RepaintBoundary(
      child: Stack(fit: StackFit.expand, children: [
        if (e.ceu.length > 1) CustomPaint(painter: CeuPintor(e.ceu)) else ColoredBox(color: e.fundo),
        if (f != null) Image.file(f, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox()),
        if (folha != null) CenarioAnimado(c!, folha, key: ValueKey(folha.path)),
      ]),
    );
  }
}

class Letreiro extends StatelessWidget {
  final Loja loja;
  final Estilo e;
  const Letreiro(this.loja, this.e, {super.key});
  @override
  Widget build(BuildContext context) {
    const texto = 'Addes Launcher';
    final estilo = TextStyle(
        fontFamily: loja.fontePronta(e) ? e.familia : 'Bebas',
        fontSize: e.titulo,
        height: e.fonte == null ? 1 : 1.2,
        letterSpacing: e.espacoDoTitulo,
        color: e.texto,
        shadows: e.efeito == Efeito.brilho ? const [Shadow(color: Color(0xB3001226), offset: Offset(0, 2), blurRadius: 3)] : null);
    if (e.corDoTitulo.length < 2) return Text(texto, style: estilo);
    final brilho = e.brilhoDoTitulo;
    return Stack(children: [
      ExcludeSemantics(
        child: Text(texto,
            style: estilo.copyWith(
                color: Colors.transparent,
                shadows: brilho == null ? null : [Shadow(color: brilho, blurRadius: 22), Shadow(color: brilho.withValues(alpha: .67), blurRadius: 6)])),
      ),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) =>
            LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: e.corDoTitulo, stops: e.paradasDoTitulo).createShader(r),
        child: Text(texto, style: estilo.copyWith(shadows: const [])),
      ),
    ]);
  }
}

const _iconesDasAbas = {
  'apps': Icons.apps,
  'jogos': Icons.sports_esports,
  'musica': Icons.music_note,
  'video': Icons.movie,
  'ferramentas': Icons.build,
  'livros': Icons.menu_book,
  'trabalho': Icons.work,
};

/// Fica no alto em telas largas e embaixo no celular.
class BarraDeAbas extends StatelessWidget {
  final Estilo estilo;
  final List<Aba> abas;
  final String atual;
  final bool embaixo;
  final Set<String> novidades;
  final ValueChanged<String> mudar;
  const BarraDeAbas(
      {super.key, required this.estilo, required this.abas, required this.atual, required this.embaixo, required this.novidades, required this.mudar});

  @override
  Widget build(BuildContext context) {
    final e = estilo, brilho = e.efeito == Efeito.brilho;
    final itens = [
      for (final a in abas)
        _ItemDaAba(
            e: e, aba: a, escolhida: a.nome == atual, embaixo: embaixo, novidade: novidades.contains(a.nome), acao: () => mudar(a.nome)),
    ];
    if (embaixo) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: e.painel,
          border: Border(top: BorderSide(color: e.efeito == Efeito.neon ? e.destaque : (brilho ? const Color(0xFF6E7F92) : e.painelAlto))),
        ),
        child: CustomPaint(
          painter: brilho ? const _VidroPretoPintor() : null,
          child: SafeArea(top: false, child: Row(children: [for (final i in itens) Expanded(child: i)])),
        ),
      );
    }
    final barra = Row(mainAxisSize: MainAxisSize.min, spacing: brilho ? 0 : 8, children: itens);
    if (!brilho) return Align(alignment: Alignment.centerLeft, child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: barra));
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(10),
          boxShadow: const [BoxShadow(color: Color(0x80001226), blurRadius: 8, offset: Offset(0, 3))],
        ),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF8FA3B8))),
        child: CustomPaint(painter: const _VidroPretoPintor(), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: barra)),
      ),
    );
  }
}

/// O preto lustroso das barras de 2010: metade de cima clara, corte no meio.
class _VidroPretoPintor extends CustomPainter {
  const _VidroPretoPintor();
  @override
  void paint(Canvas canvas, Size t) {
    final m = t.height / 2;
    canvas.drawRect(Rect.fromLTRB(0, 0, t.width, m),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, m), const [Color(0xFF66717E), Color(0xFF2B323B)]));
    canvas.drawRect(Rect.fromLTRB(0, m, t.width, t.height),
        Paint()..shader = ui.Gradient.linear(Offset(0, m), Offset(0, t.height), const [Color(0xFF0D1116), Color(0xFF1C222A)]));
  }

  @override
  bool shouldRepaint(_VidroPretoPintor o) => false;
}

class _ItemDaAba extends StatelessWidget {
  final Estilo e;
  final Aba aba;
  final bool escolhida, embaixo, novidade;
  final VoidCallback acao;
  const _ItemDaAba({required this.e, required this.aba, required this.escolhida, required this.embaixo, required this.novidade, required this.acao});

  @override
  Widget build(BuildContext context) {
    final neon = e.efeito == Efeito.neon, brilho = e.efeito == Efeito.brilho;
    final cor = escolhida ? (brilho ? Colors.white : (neon ? e.icones : e.destaque)) : e.apagado;
    final sombras = neon && escolhida ? [Shadow(color: e.icones, blurRadius: 14)] : null;
    final icone = Badge(
      isLabelVisible: novidade,
      smallSize: 9,
      backgroundColor: e.destaque,
      child: Icon(_iconesDasAbas[aba.icone] ?? Icons.folder_outlined, size: 24, color: cor, shadows: sombras),
    );
    final texto = Text(aba.nome,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: embaixo ? 13 : 16, fontWeight: escolhida ? FontWeight.w700 : FontWeight.w500, color: cor, shadows: sombras));
    final BoxDecoration fundo = switch (e.efeito) {
      Efeito.brilho when escolhida =>
        const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE65CB8FF), Color(0xE60A5DB8)])),
      Efeito.neon when !embaixo => BoxDecoration(
          color: e.painel.withValues(alpha: .85),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: escolhida ? e.icones : e.apagado.withValues(alpha: .35), width: escolhida ? 2 : 1),
          boxShadow: escolhida ? [BoxShadow(color: e.icones.withValues(alpha: .45), blurRadius: 14)] : null),
      Efeito.plano when !embaixo && escolhida => BoxDecoration(color: e.painelAlto, borderRadius: BorderRadius.circular(8)),
      _ => const BoxDecoration(),
    };
    return Semantics(
      selected: escolhida,
      button: true,
      child: DecoratedBox(
        decoration: fundo,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: acao,
            borderRadius: BorderRadius.circular(brilho || embaixo ? 0 : 8),
            child: Padding(
              padding: embaixo ? const EdgeInsets.symmetric(vertical: 9) : const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              child: embaixo
                  ? Column(mainAxisSize: MainAxisSize.min, spacing: 3, children: [icone, texto])
                  : Row(mainAxisSize: MainAxisSize.min, spacing: 9, children: [icone, texto]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Divide os apps em fileiras com quadros da mesma largura e altura.
List<Widget> fileiras(List<AppInfo> apps, double largura, double alvo, double vao, Widget Function(AppInfo) quadro) {
  final colunas = math.max(2, ((largura + vao) / (alvo + vao)).floor());
  final lado = (largura - vao * (colunas - 1)) / colunas - .01;
  return [
    for (var i = 0; i < apps.length; i += colunas)
      Padding(
        padding: EdgeInsets.only(bottom: vao + 4),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: vao, children: [
            for (final a in apps.skip(i).take(colunas)) SizedBox(width: lado, child: quadro(a)),
          ]),
        ),
      ),
  ];
}

/// Cor do app, clara e viva o bastante para parecer um tubo aceso.
Color _tubo(AppInfo a, Estilo e) {
  final h = HSLColor.fromColor(Color(a.cor));
  if (h.saturation < .3) return e.icones;
  return h.withSaturation(math.max(h.saturation, .9)).withLightness(h.lightness.clamp(.58, .72)).toColor();
}

/// O que acontece ao tocar no app, e o texto embaixo do nome.
(VoidCallback?, String) _toque(Loja loja, AppInfo app) {
  final s = loja.situacao(app);
  final VoidCallback? acao = switch (s) {
    Situacao.abrir || Situacao.atualizar => () => loja.abrir(app),
    Situacao.instalar => () => pedirApp(loja, app),
    _ => null,
  };
  return (
    acao,
    switch (s) {
      Situacao.instalar => 'Toque para instalar',
      Situacao.abrir when app.ehServidor => 'Toque para ver a situação',
      Situacao.atualizar => 'Versão ${loja.instaladas[app.id]}',
      _ => estadoDoApp(loja, app),
    }
  );
}

class Quadro extends StatefulWidget {
  final Loja loja;
  final AppInfo app;
  final Estilo e;
  const Quadro(this.loja, this.app, this.e, {super.key});
  @override
  State<Quadro> createState() => _QuadroState();
}

class _QuadroState extends State<Quadro> with SingleTickerProviderStateMixin {
  late final _giro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  bool _perto = false;

  @override
  void dispose() {
    _giro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loja = widget.loja, app = widget.app, e = widget.e, s = loja.situacao(app);
    final tem = loja.instaladas[app.id], erro = loja.erros[app.id], cor = _tubo(app, e);
    final pronto = s == Situacao.abrir || s == Situacao.atualizar;
    final parado = s == Situacao.emBreve || s == Situacao.semVersao;
    final (tocar, texto) = _toque(loja, app);

    final girar = s == Situacao.instalando && !MediaQuery.disableAnimationsOf(context);
    if (girar && !_giro.isAnimating) _giro.repeat();
    if (!girar && _giro.isAnimating) _giro.stop();

    return Semantics(
      button: tocar != null,
      child: AnimatedBuilder(
        animation: _giro,
        builder: (context, filho) => CustomPaint(
          foregroundPainter: _TuboPintor(
            cor: cor,
            apagado: e.painelAlto,
            raio: e.raio,
            neon: e.efeito == Efeito.neon,
            aceso: pronto ? 1 : (s == Situacao.baixando ? loja.progresso(app) : 0),
            giro: girar ? _giro.value : null,
            forte: _perto,
          ),
          child: filho,
        ),
        child: Material(
          color: e.painel.withValues(alpha: e.opacidade),
          borderRadius: BorderRadius.circular(e.raio),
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
                  Opacity(opacity: pronto ? 1 : (parado ? .35 : .6), child: _Arte(app, cor, e)),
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
                        style: FilledButton.styleFrom(backgroundColor: e.icones, foregroundColor: e.fundo),
                        onPressed: () => pedirApp(loja, app),
                        child: const Text('Atualizar'),
                      ),
                    ),
                  if (tem != null && pronto)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Material(color: e.fundo.withValues(alpha: .72), shape: const CircleBorder(), child: MaisOpcoes(loja, app, cor: e.texto)),
                    ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.nome,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: loja.fontePronta(e) ? e.familia : 'Bebas',
                          fontSize: e.fonte == null ? 24 : 17,
                          height: e.fonte == null ? 1.05 : 1.2,
                          letterSpacing: e.fonte == null ? .8 : 0,
                          color: parado ? e.apagado : e.texto)),
                  const SizedBox(height: 4),
                  Text(erro ?? texto, style: TextStyle(fontSize: 13, height: 1.3, color: erro != null ? e.alerta : e.apagado)),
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
  final Estilo e;
  const _Arte(this.app, this.cor, this.e);
  @override
  Widget build(BuildContext context) {
    final brilho = e.efeito == Efeito.brilho;
    final base = Color(app.cor);
    final letra = LayoutBuilder(
      builder: (_, c) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: brilho ? [Color.lerp(base, Colors.white, .28)!, Color.lerp(base, Colors.black, .35)!] : [e.fundo, Color.lerp(e.painelAlto, cor, .45)!]),
        ),
        child: Center(
          child: Text(inicial(app),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                  fontFamily: 'Bebas',
                  fontSize: c.maxWidth * .58,
                  height: 1.1,
                  color: brilho ? Colors.white : Color.lerp(cor, Colors.white, .75),
                  shadows: switch (e.efeito) {
                    Efeito.neon => [Shadow(color: cor, blurRadius: 26), Shadow(color: cor, blurRadius: 8)],
                    Efeito.brilho => const [Shadow(color: Color(0x99000000), offset: Offset(0, -1.5), blurRadius: 1.5)],
                    Efeito.plano => null,
                  })),
        ),
      ),
    );
    return app.icone.isEmpty ? letra : Image.network(app.icone, fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => letra);
  }
}

class _TuboPintor extends CustomPainter {
  final Color cor, apagado;
  final double raio;
  final bool neon;
  final double aceso; // 0 apagado, 1 inteiro
  final double? giro; // instalando: um trecho aceso percorre o tubo
  final bool forte;
  const _TuboPintor(
      {required this.cor, required this.apagado, required this.raio, required this.neon, required this.aceso, required this.giro, required this.forte});

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(raio));
    final traco = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawRRect(
        r,
        traco
          ..strokeWidth = 2
          ..color = Color.lerp(cor, apagado, neon ? .45 : .85)!.withValues(alpha: forte ? 1 : .7));

    void acender(Path p) {
      if (neon) {
        canvas.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = forte ? 12 : 8
              ..color = cor.withValues(alpha: forte ? .95 : .7)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, forte ? 13 : 9));
      }
      canvas.drawPath(
          p,
          traco
            ..strokeWidth = neon ? 4 : 2.5
            ..color = cor);
      if (neon) {
        canvas.drawPath(
            p,
            traco
              ..strokeWidth = 1.6
              ..color = Color.lerp(cor, Colors.white, .8)!);
      }
    }

    final caminho = Path()..addRRect(r);
    if (aceso >= 1) {
      if (neon) acender(caminho);
      return;
    }
    final m = caminho.computeMetrics().firstOrNull;
    if (m == null) return;
    if (giro != null) {
      final a = giro! * m.length, b = a + m.length * .3;
      acender(m.extractPath(a, math.min(b, m.length)));
      if (b > m.length) acender(m.extractPath(0, b - m.length));
    } else if (aceso > 0) {
      acender(m.extractPath(0, m.length * aceso));
    }
  }

  @override
  bool shouldRepaint(_TuboPintor o) =>
      o.cor != cor || o.aceso != aceso || o.giro != giro || o.forte != forte || o.neon != neon || o.raio != raio || o.apagado != apagado;
}

// ---- Ícones em prateleiras de vidro ----

List<Widget> prateleiras(Loja loja, List<AppInfo> apps, double largura, Estilo e) {
  const vao = 12.0;
  final colunas = math.max(2, ((largura + vao) / (e.lado + 24 + vao)).floor());
  final casa = (largura - vao * (colunas - 1)) / colunas - .01;
  final lado = math.min(casa - 20, e.lado);
  return [
    for (var i = 0; i < apps.length; i += colunas)
      Padding(
        padding: const EdgeInsets.only(bottom: 26),
        child: Stack(children: [
          // A prateleira começa onde os ícones pousam e guarda os nomes.
          Positioned.fill(
            top: lado + 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [BoxShadow(color: Color(0x66001226), blurRadius: 14, offset: Offset(0, 6))],
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: CustomPaint(painter: _PrateleiraPintor(e.painel))),
            ),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: vao, children: [
            for (final a in apps.skip(i).take(colunas)) SizedBox(width: casa, child: _IconeBrilhante(loja, a, e, lado, key: ValueKey(a.id))),
          ]),
        ]),
      ),
  ];
}

class _PrateleiraPintor extends CustomPainter {
  final Color cor;
  const _PrateleiraPintor(this.cor);
  @override
  void paint(Canvas canvas, Size t) {
    canvas.drawRect(Offset.zero & t, Paint()..color = cor.withValues(alpha: .74));
    canvas.drawRect(Rect.fromLTWH(0, 0, t.width, 30), Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 30), const [Color(0x73FFFFFF), Color(0x0DFFFFFF)]));
    canvas.drawRect(Rect.fromLTWH(0, 0, t.width, 1.5), Paint()..color = const Color(0xD9FFFFFF));
  }

  @override
  bool shouldRepaint(_PrateleiraPintor o) => o.cor != cor;
}

class _IconeBrilhante extends StatefulWidget {
  final Loja loja;
  final AppInfo app;
  final Estilo e;
  final double lado;
  const _IconeBrilhante(this.loja, this.app, this.e, this.lado, {super.key});
  @override
  State<_IconeBrilhante> createState() => _IconeBrilhanteState();
}

class _IconeBrilhanteState extends State<_IconeBrilhante> {
  bool _perto = false, _apertado = false;

  @override
  Widget build(BuildContext context) {
    final loja = widget.loja, app = widget.app, e = widget.e, lado = widget.lado, s = loja.situacao(app);
    final erro = loja.erros[app.id], tem = loja.instaladas[app.id];
    final pronto = s == Situacao.abrir || s == Situacao.atualizar;
    final parado = s == Situacao.emBreve || s == Situacao.semVersao;
    final trabalhando = s == Situacao.baixando || s == Situacao.instalando || s == Situacao.naFila;
    final (tocar, texto) = _toque(loja, app);
    final raio = lado * e.raio / 150;

    final arte = SizedBox.square(
      dimension: lado,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(raio),
        child: Stack(fit: StackFit.expand, children: [
          _Arte(app, _tubo(app, e), e),
          // Quem não está instalado fica apagado, embaixo do vidro.
          if (!pronto) ColoredBox(color: Color.fromRGBO(0, 12, 30, parado ? .62 : .42)),
          CustomPaint(painter: e.efeito == Efeito.brilho ? _LustroPintor(raio) : null),
          if (_apertado) const ColoredBox(color: Color(0x55000000)),
        ]),
      ),
    );

    return Column(children: [
      const SizedBox(height: 10),
      Semantics(
        button: tocar != null,
        label: app.nome,
        child: Stack(clipBehavior: Clip.none, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(raio),
              boxShadow: [
                const BoxShadow(color: Color(0x99001226), blurRadius: 10, offset: Offset(0, 4)),
                if (_perto && tocar != null) const BoxShadow(color: Color(0xCC9BE0FF), blurRadius: 22, spreadRadius: 2),
              ],
            ),
            child: arte,
          ),
          if (trabalhando)
            Positioned(left: lado * .12, right: lado * .12, bottom: lado * .14, child: _BarraDeProgresso(s == Situacao.baixando ? loja.progresso(app) : null, e)),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: tocar,
                onHover: (v) => setState(() => _perto = v),
                onFocusChange: (v) => setState(() => _perto = v),
                onHighlightChanged: (v) => setState(() => _apertado = v),
                splashFactory: NoSplash.splashFactory,
                highlightColor: Colors.transparent,
                hoverColor: Colors.transparent,
                focusColor: Colors.transparent,
                borderRadius: BorderRadius.circular(raio),
              ),
            ),
          ),
        ]),
      ),
      // O reflexo do ícone no vidro da prateleira.
      ExcludeSemantics(
        child: SizedBox(
          height: 20,
          width: lado,
          child: Opacity(
            opacity: .22,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                maxHeight: lado,
                child: Transform.flip(flipY: true, child: arte),
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
        child: Column(children: [
          Text(app.nome,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontFamily: loja.fontePronta(e) ? (e.fonte == null ? null : e.familia) : null,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  height: 1.25,
                  color: e.texto,
                  shadows: const [Shadow(color: Color(0xCC000000), offset: Offset(0, 1), blurRadius: 2)])),
          const SizedBox(height: 2),
          Text(erro ?? texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, height: 1.3, color: erro != null ? e.alerta : e.apagado)),
          if (tem != null && pronto)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (s == Situacao.atualizar) Flexible(child: _BotaoLustroso('Atualizar', e, () => pedirApp(loja, app))),
              MaisOpcoes(loja, app, cor: e.apagado),
            ]),
        ]),
      ),
    ]);
  }
}

/// A mancha de luz curva em cima do ícone e o fio claro na borda.
class _LustroPintor extends CustomPainter {
  final double raio;
  const _LustroPintor(this.raio);
  @override
  void paint(Canvas canvas, Size t) {
    final w = t.width, h = t.height;
    final luz = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * .40)
      ..quadraticBezierTo(w * .5, h * .60, 0, h * .40)
      ..close();
    canvas.drawPath(luz, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h * .52), const [Color(0x99FFFFFF), Color(0x24FFFFFF)]));
    canvas.drawRRect(
        RRect.fromRectAndRadius((Offset.zero & t).deflate(1), Radius.circular(math.max(raio - 1, 0))),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0x66FFFFFF));
  }

  @override
  bool shouldRepaint(_LustroPintor o) => o.raio != raio;
}

class _BarraDeProgresso extends StatelessWidget {
  final double? valor;
  final Estilo e;
  const _BarraDeProgresso(this.valor, this.e);
  @override
  Widget build(BuildContext context) => Container(
        height: 12,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(6)),
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: Colors.white, width: 1.5)),
        child: LinearProgressIndicator(value: valor, minHeight: 12, color: e.destaque, backgroundColor: Colors.transparent),
      );
}

class _BotaoLustroso extends StatelessWidget {
  final String texto;
  final Estilo e;
  final VoidCallback acao;
  const _BotaoLustroso(this.texto, this.e, this.acao);
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF0A3A6B)),
            gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(e.destaque, Colors.white, .35)!, Color.lerp(e.destaque, Colors.black, .4)!]),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: acao,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                child: Text(texto,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: e.sobreDestaque, fontWeight: FontWeight.w700, fontSize: 14, shadows: const [Shadow(color: Color(0x99000000), offset: Offset(0, -1))])),
              ),
            ),
          ),
        ),
      );
}
