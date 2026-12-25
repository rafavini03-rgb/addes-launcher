import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'estilo.dart';

/// Conta os segundos de uma animação. Só anda com o launcher em uso: atrás de
/// um jogo ou com a tela apagada, para, e não gasta processador nem bateria.
///
/// Usa um Timer, e não um Ticker, porque o Ticker redesenha a tela inteira 60
/// vezes por segundo mesmo quando nada mudou.
class Relogio extends StatefulWidget {
  final double fps;
  final Widget Function(BuildContext, ValueListenable<double>) builder;
  const Relogio({super.key, required this.fps, required this.builder});

  /// Este aparelho não dá conta: sem placa de vídeo, cada quadro sai do
  /// processador. O cenário fica parado até o launcher ser aberto de novo.
  static final pesado = ValueNotifier(false);

  /// Quanto um quadro pode demorar para ser desenhado, em média.
  static const limite = Duration(milliseconds: 20);

  @override
  State<Relogio> createState() => _RelogioState();
}

class _RelogioState extends State<Relogio> with WidgetsBindingObserver {
  final _tempo = ValueNotifier<double>(0);
  final _cronometro = Stopwatch();
  Timer? _timer;
  double _antes = 0;
  int _quadros = 0;
  Duration _gasto = Duration.zero;
  Timer? _vigia;
  double? _cpu;
  int _abusos = 0;

  void _andar() {
    // Depois de um engasgo, continua de onde estava em vez de saltar.
    final agora = _cronometro.elapsedMicroseconds / 1e6;
    _tempo.value += math.min(agora - _antes, .25);
    _antes = agora;
  }

  /// Segundos de processador que o launcher já usou, no Linux e no Android.
  static double? _processador() {
    if (!Platform.isLinux && !Platform.isAndroid) return null;
    try {
      final s = File('/proc/self/stat').readAsStringSync(), c = s.substring(s.lastIndexOf(')') + 2).split(' ');
      return (int.parse(c[11]) + int.parse(c[12])) / 100;
    } catch (_) {
      return null;
    }
  }

  /// Sem placa de vídeo, o tempo de cada quadro engana: o desenho termina
  /// depois, em outros núcleos. O uso do processador não engana.
  void _vigiar() {
    final antes = _cpu, agora = _cpu = _processador();
    if (antes == null || agora == null) return;
    final uso = (agora - antes) / _intervalo.inSeconds; // 1 = um núcleo inteiro
    _abusos = uso > (Platform.isAndroid ? 1 : .6) ? _abusos + 1 : 0;
    // Duas vezes seguidas, para um download não contar como abuso.
    if (_abusos >= 2) _desistir();
  }

  static const _intervalo = Duration(seconds: 3);

  void _desistir() {
    Relogio.pesado.value = true;
    _parar();
  }

  void _medir(List<FrameTiming> lista) {
    if (_timer == null) return;
    for (final f in lista) {
      // Os primeiros quadros montam a tela e não servem de medida.
      if (++_quadros > 12) _gasto += f.rasterDuration + f.buildDuration;
    }
    if (_quadros < 42) return;
    if (_gasto > Relogio.limite * (_quadros - 12)) _desistir();
    _quadros = 12;
    _gasto = Duration.zero;
  }

  void _parar() {
    _timer?.cancel();
    _vigia?.cancel();
    _timer = _vigia = null;
    _cronometro.stop();
  }

  void _conferir(AppLifecycleState? s) {
    if ((s == null || s == AppLifecycleState.resumed) && !Relogio.pesado.value) {
      if (_timer != null) return;
      _cronometro.start();
      _cpu = null; // a primeira medida só marca o começo
      _abusos = 0;
      _vigia = Timer.periodic(_intervalo, (_) => _vigiar());
      _timer = Timer.periodic(Duration(microseconds: (1e6 / widget.fps).round()), (_) => _andar());
    } else {
      _parar();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SchedulerBinding.instance.addTimingsCallback(_medir);
    _conferir(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _conferir(state);

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_medir);
    WidgetsBinding.instance.removeObserver(this);
    _parar();
    _tempo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _tempo);
}

class CenarioAnimado extends StatefulWidget {
  final Cenario cenario;
  final File folha;
  const CenarioAnimado(this.cenario, this.folha, {super.key});
  @override
  State<CenarioAnimado> createState() => _CenarioAnimadoState();
}

class _CenarioAnimadoState extends State<CenarioAnimado> {
  ui.Image? _imagem;

  @override
  void initState() {
    super.initState();
    _abrir();
  }

  Future<void> _abrir() async {
    try {
      final codec = await ui.instantiateImageCodec(await widget.folha.readAsBytes());
      final i = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) return i.dispose();
      setState(() => _imagem = i);
    } catch (_) {
      // Fica a imagem parada, que está por baixo.
    }
  }

  @override
  void dispose() {
    _imagem?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final i = _imagem;
    if (i == null) return const SizedBox();
    return Relogio(
      fps: 12,
      builder: (context, tempo) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _CenarioPintor(widget.cenario, i, tempo, MediaQuery.devicePixelRatioOf(context))),
      ),
    );
  }
}

class _CenarioPintor extends CustomPainter {
  final Cenario c;
  final ui.Image folha;
  final ValueListenable<double> tempo;
  final double dpr;
  _CenarioPintor(this.c, this.folha, this.tempo, this.dpr) : super(repaint: tempo);

  @override
  void paint(Canvas canvas, Size t) {
    if (t.isEmpty) return;
    final s = tempo.value, tinta = Paint()..isAntiAlias = false;
    // Cada pixel do desenho ocupa um número inteiro de pixels da tela.
    final escala = math.max(t.width / c.largura, t.height / c.altura), e = math.max((escala * dpr).ceil(), 1) / dpr;
    double encaixar(double v) => (v * dpr).round() / dpr;
    canvas.save();
    canvas.clipRect(Offset.zero & t);
    canvas.translate(encaixar((t.width - c.largura * e) / 2), encaixar((t.height - c.altura * e) / 2));
    canvas.scale(e);

    final l = c.largura.toDouble(), a = c.altura.toDouble(), q = (s * c.fps).floor() % c.quadros;
    canvas.drawImageRect(folha, Rect.fromLTWH(q % c.colunas * l, q ~/ c.colunas * a, l, a), Rect.fromLTWH(0, 0, l, a), tinta);
    for (final i in c.itens) {
      _item(canvas, i, s);
    }
    canvas.restore();
  }

  void _item(Canvas canvas, Item i, double s) {
    final fim = i.caminho.last.$1, t = fim > 0 ? (s + i.fase) % fim : 0.0;
    var de = i.caminho.first, ate = de;
    for (var k = 1; k < i.caminho.length; k++) {
      de = i.caminho[k - 1];
      ate = i.caminho[k];
      if (t <= ate.$1) break;
    }
    final passo = ate.$1 - de.$1, p = passo > 0 ? ((t - de.$1) / passo).clamp(0.0, 1.0) : 0.0;
    final emPausa = de.$2 == ate.$2 && de.$3 == ate.$3;
    var x = de.$2 + (ate.$2 - de.$2) * p, y = de.$3 + (ate.$3 - de.$3) * p;
    if (i.balanco case (final altura, final periodo)) y += altura * math.sin(2 * math.pi * (s + i.fase) / periodo);

    final andando = [for (var k = 0; k < i.quadros.length; k++) if (k != i.parado) i.quadros[k]];
    final r = emPausa && !i.sempre ? i.quadros[math.max(i.parado, 0)] : andando[((s + i.fase) * i.fps).floor() % andando.length];
    // Na pausa, continua virado para onde vinha.
    var esquerda = ate.$2 < de.$2;
    if (emPausa) {
      for (final (_, px, _) in i.caminho.reversed.skipWhile((c) => c.$1 > de.$1)) {
        if (px == de.$2) continue;
        esquerda = px > de.$2;
        break;
      }
    }
    final tinta = Paint()..isAntiAlias = false;
    if (i.luz case (final min, final max, final periodo)) {
      tinta.color = Color.fromRGBO(255, 255, 255, min + (max - min) * (.5 + .5 * math.sin(2 * math.pi * s / periodo)));
    }
    x = x.roundToDouble();
    y = y.roundToDouble();
    if (i.vira && esquerda) {
      canvas.save();
      canvas.translate(x + r.width, y);
      canvas.scale(-1, 1);
      canvas.drawImageRect(folha, r, Rect.fromLTWH(0, 0, r.width, r.height), tinta);
      canvas.restore();
    } else {
      canvas.drawImageRect(folha, r, Rect.fromLTWH(x, y, r.width, r.height), tinta);
    }
  }

  @override
  bool shouldRepaint(_CenarioPintor o) => o.folha != folha || o.c != c || o.dpr != dpr || o.tempo != tempo;
}
