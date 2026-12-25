import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'animacao.dart';
import 'catalogo.dart';
import 'cidade.dart';
import 'config.dart';
import 'estilo.dart';
import 'instalador.dart';
import 'instalador_pc.dart';
import 'loja.dart';
import 'quadros.dart';

ThemeData temaDe(Estilo e) {
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(e.modo == Modo.lista ? 8 : 6));
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: e.destaque, brightness: Brightness.dark)
        .copyWith(primary: e.destaque, onPrimary: e.sobreDestaque, surface: e.modo == Modo.lista ? e.fundo : e.painel, onSurface: e.texto),
    scaffoldBackgroundColor: e.fundo,
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            shape: forma, minimumSize: Size(e.modo == Modo.lista ? 112 : 96, 44), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            shape: forma, minimumSize: const Size(112, 44), foregroundColor: e.texto, side: BorderSide(color: e.apagado.withValues(alpha: .45)))),
    dialogTheme: DialogThemeData(backgroundColor: e.painel, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: e.painel, surfaceTintColor: Colors.transparent, showDragHandle: true),
    popupMenuTheme: PopupMenuThemeData(color: e.painelAlto, surfaceTintColor: Colors.transparent),
  );
}

class AddesLauncher extends StatelessWidget {
  final Loja loja;
  const AddesLauncher(this.loja, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: loja,
        builder: (_, _) => MaterialApp(title: 'Addes Launcher', debugShowCheckedModeBanner: false, theme: temaDe(loja.estilo), home: Inicio(loja)),
      );
}

/// Aviso no alto da tela, com o que fazer.
typedef Recado = ({String texto, String botao, VoidCallback acao});

class Inicio extends StatefulWidget {
  final Loja loja;
  const Inicio(this.loja, {super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  Loja get loja => widget.loja;
  String _aba = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Ao voltar das telas do Android (permissão, desinstalar), confere de novo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && loja.apps.isNotEmpty) loja.conferirInstaladas();
  }

  List<Recado> _recados() {
    final eu = loja.apps.where((a) => a.id == idDoLauncher).firstOrNull;
    return [
      if (loja.aviso != null) (texto: loja.aviso!, botao: 'Tentar de novo', acao: loja.atualizarCatalogo),
      if (loja.faltaPermissao)
        (texto: 'Permita que o Addes Launcher instale aplicativos neste aparelho.', botao: 'Permitir', acao: loja.sistema.pedirPermissao),
      if (loja.launcherPronto != null)
        (texto: 'A versão ${loja.launcherPronto} do Addes Launcher está pronta.', botao: 'Reabrir', acao: _reabrir)
      else if (eu != null && loja.situacao(eu) == Situacao.atualizar)
        (texto: loja.erros[eu.id] ?? 'Há uma versão nova do Addes Launcher.', botao: 'Atualizar', acao: () => loja.pedir(eu)),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: loja,
        builder: (context, _) {
          final e = loja.estilo, visiveis = loja.visiveis, abas = loja.abas;
          final aba = abas.where((a) => a.nome == _aba).firstOrNull ?? abas.firstOrNull;
          final apps = [for (final a in visiveis) if (a.categoria == aba?.nome) a];
          final celular = MediaQuery.sizeOf(context).width < 600;
          final barra = abas.length < 2
              ? null
              : BarraDeAbas(
                  estilo: e,
                  abas: abas,
                  atual: aba!.nome,
                  embaixo: celular,
                  novidades: {for (final a in visiveis) if (loja.situacao(a) == Situacao.atualizar) a.categoria},
                  mudar: (n) => setState(() => _aba = n),
                );
          return Scaffold(
            bottomNavigationBar: celular ? barra : null,
            body: Stack(fit: StackFit.expand, children: [
              Fundo(loja, e),
              SafeArea(
                child: RefreshIndicator(
                  onRefresh: loja.atualizarCatalogo,
                  child: LayoutBuilder(builder: (context, c) {
                    final margem = c.maxWidth < 600 ? 16.0 : (e.modo == Modo.lista ? 16.0 : 36.0);
                    final largura = math.min(c.maxWidth, e.larguraMaxima) - margem * 2;
                    return ListView(
                      // Uma lista por aba, para cada uma começar do alto.
                      key: PageStorageKey(aba?.nome),
                      padding: EdgeInsets.symmetric(vertical: e.modo == Modo.lista ? 20 : 24, horizontal: _lateral(c.maxWidth, largura, margem, e)),
                      children: [
                        Row(children: [
                          Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Letreiro(loja, e))),
                          if (loja.carregando)
                            Padding(
                                padding: const EdgeInsets.all(12),
                                child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: e.modo == Modo.lista ? null : e.icones)))
                          else
                            IconButton(tooltip: 'Procurar atualizações', color: e.icones, onPressed: loja.atualizarCatalogo, icon: const Icon(Icons.refresh)),
                          IconButton(tooltip: 'Ajustes', color: e.icones, onPressed: () => _ajustes(context), icon: const Icon(Icons.settings_outlined)),
                        ]),
                        const SizedBox(height: 16),
                        if (!celular && barra != null) Padding(padding: const EdgeInsets.only(bottom: 20), child: barra),
                        for (final r in _recados()) Faixa(e, r),
                        if (apps.isEmpty && !loja.carregando && loja.aviso == null)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 48),
                              child: Text('Nenhum app publicado ainda.', textAlign: TextAlign.center, style: TextStyle(color: e.apagado))),
                        ...switch (e.modo) {
                          Modo.lista => [for (final a in apps) LinhaDoApp(loja, a, e)],
                          Modo.grade => fileiras(apps, largura, e.lado, 20, (a) => Quadro(loja, a, e, key: ValueKey(a.id))),
                          Modo.icones => prateleiras(loja, apps, largura, e),
                        },
                      ],
                    );
                  }),
                ),
              ),
            ]),
          );
        },
      );

  /// A lista fica no centro; grade e ícones começam na esquerda.
  static double _lateral(double total, double largura, double margem, Estilo e) => e.modo == Modo.lista ? (total - largura) / 2 : margem;

  Future<void> _reabrir() async {
    final s = loja.sistema;
    if (s is! InstaladorPc) return;
    await s.trocarLauncher();
    exit(0);
  }

  void _ajustes(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => ListenableBuilder(
          listenable: Listenable.merge([loja, Relogio.pesado]),
          builder: (_, _) {
            final apagado = loja.estilo.apagado;
            return SafeArea(
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Center(child: Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text('Design', style: TextStyle(fontSize: 16)))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Center(
                      child: Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 16, children: [
                        for (final d in loja.estilos) Amostra(loja, d, escolhido: loja.estilo.id == d.id, acao: () => loja.definirDesign(d.id)),
                      ]),
                    ),
                  ),
                  SwitchListTile(
                    title: const Text('Animações'),
                    subtitle: Text(
                        !loja.estilo.temAnimacao
                            ? 'Este design não tem animação.'
                            : loja.animado && Relogio.pesado.value
                                ? 'Parei o cenário porque ele deixaria este aparelho lento.'
                                : 'O cenário ganha vida enquanto o launcher está em uso.',
                        style: TextStyle(color: apagado)),
                    value: loja.animado,
                    onChanged: loja.definirAnimacao,
                  ),
                  SwitchListTile(
                    title: const Text('Atualizar sozinho'),
                    subtitle: Text('Com o Addes Launcher aberto, versões novas são baixadas e instaladas.', style: TextStyle(color: apagado)),
                    value: loja.automatico,
                    onChanged: loja.definirAutomatico,
                  ),
                  if (loja.sistema.tipo != Sistema.android)
                    SwitchListTile(
                      title: const Text('Abrir ao ligar o computador'),
                      value: loja.comSistema,
                      onChanged: loja.definirComSistema,
                    ),
                  Padding(padding: const EdgeInsets.all(16), child: Text('Addes Launcher $versaoDoLauncher', style: TextStyle(color: apagado))),
                ]),
              ),
            );
          },
        ),
      );
}

class Faixa extends StatelessWidget {
  final Estilo e;
  final Recado r;
  const Faixa(this.e, this.r, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: e.modo == Modo.lista ? e.painelAlto : e.painel.withValues(alpha: .92),
          borderRadius: BorderRadius.circular(10),
          border: e.modo == Modo.lista ? null : Border.all(color: e.icones.withValues(alpha: .5)),
        ),
        child: Row(children: [
          Expanded(child: Text(r.texto, style: TextStyle(color: e.texto))),
          TextButton(onPressed: r.acao, style: e.modo == Modo.lista ? null : TextButton.styleFrom(foregroundColor: e.icones), child: Text(r.botao)),
        ]),
      );
}

class LinhaDoApp extends StatelessWidget {
  final Loja loja;
  final AppInfo app;
  final Estilo e;
  const LinhaDoApp(this.loja, this.app, this.e, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = loja.situacao(app), tem = loja.instaladas[app.id];
    final erro = loja.erros[app.id];
    final abrir = app.ehServidor ? 'Ver situação' : 'Abrir';
    final parado = s == Situacao.emBreve || s == Situacao.semVersao;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: e.painel.withValues(alpha: e.opacidade), borderRadius: BorderRadius.circular(e.raio)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 14,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Opacity(opacity: parado ? .5 : 1, child: Icone(app)),
                    const SizedBox(width: 16),
                    Flexible(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(app.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        if (app.descricao.isNotEmpty) Text(app.descricao, style: TextStyle(color: e.apagado)),
                        const SizedBox(height: 4),
                        Text(erro ?? estadoDoApp(loja, app),
                            style: TextStyle(fontSize: 13, color: erro != null ? e.alerta : (s == Situacao.atualizar ? e.destaque : e.apagado))),
                      ]),
                    ),
                  ]),
                ),
                if (!parado)
                  Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (s == Situacao.atualizar) OutlinedButton(onPressed: () => loja.abrir(app), child: Text(abrir)),
                    switch (s) {
                      Situacao.instalar => FilledButton(onPressed: () => pedirApp(loja, app), child: const Text('Instalar')),
                      Situacao.atualizar => FilledButton(onPressed: () => pedirApp(loja, app), child: const Text('Atualizar')),
                      Situacao.abrir => FilledButton(onPressed: () => loja.abrir(app), child: Text(abrir)),
                      _ => const FilledButton(onPressed: null, child: Text('Aguarde')),
                    },
                    if (tem != null && (s == Situacao.abrir || s == Situacao.atualizar)) MaisOpcoes(loja, app),
                  ]),
              ],
            ),
          ),
        ),
        if (s == Situacao.baixando || s == Situacao.instalando)
          LinearProgressIndicator(value: s == Situacao.baixando ? loja.progresso(app) : null, minHeight: 4, color: e.destaque, backgroundColor: e.painelAlto),
      ]),
    );
  }
}

class Icone extends StatelessWidget {
  final AppInfo app;
  const Icone(this.app, {super.key});
  @override
  Widget build(BuildContext context) {
    final letra = Container(
      color: Color(app.cor),
      alignment: Alignment.center,
      child: Text(inicial(app), style: const TextStyle(fontFamily: 'Bebas', fontSize: 36, height: 1.1, color: Colors.white)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 64,
        height: 64,
        child: app.icone.isEmpty ? letra : Image.network(app.icone, fit: BoxFit.cover, errorBuilder: (_, _, _) => letra),
      ),
    );
  }
}

// ---- O que todos os designs usam ----

String inicial(AppInfo app) => app.nome.isEmpty ? '?' : app.nome.characters.first.toUpperCase();

String estadoDoApp(Loja loja, AppInfo app) {
  final s = loja.situacao(app), tem = loja.instaladas[app.id], nova = loja.sistema.versaoDe(app)?.versao;
  return switch (s) {
    Situacao.emBreve => 'Em breve',
    Situacao.semVersao when app.windows == null && app.linux == null && app.android == null => 'Ainda não publicado',
    Situacao.semVersao => 'Ainda não disponível para ${loja.sistema.tipo.nome}',
    Situacao.instalar => 'Versão $nova',
    Situacao.atualizar => 'Versão $tem, a $nova está disponível',
    Situacao.abrir => 'Versão $tem',
    Situacao.naFila => 'Na fila',
    Situacao.baixando => 'Baixando ${(loja.progresso(app) * 100).round()}%',
    Situacao.instalando when app.ehServidor => 'Instalando. Se abrir uma janela de texto, siga os passos nela.',
    Situacao.instalando => 'Instalando',
  };
}

void pedirApp(Loja loja, AppInfo app) {
  if (loja.faltaPermissao) {
    loja.sistema.pedirPermissao();
  } else {
    loja.pedir(app);
  }
}

Future<void> desinstalarApp(BuildContext context, Loja loja, AppInfo app) async {
  // O Android já faz a própria pergunta.
  if (loja.sistema.tipo != Sistema.android) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(app.ehServidor ? 'Tirar este computador do acervo?' : 'Desinstalar ${app.nome}?'),
        content: Text(app.ehServidor
            ? 'Os filmes daqui deixam de aparecer no app, e a conta sai deste computador. Os arquivos continuam no disco.'
            : 'Dá para instalar de novo quando quiser.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(app.ehServidor ? 'Tirar' : 'Desinstalar')),
        ],
      ),
    );
    if (ok != true) return;
  }
  await loja.desinstalar(app);
}

class MaisOpcoes extends StatelessWidget {
  final Loja loja;
  final AppInfo app;
  final Color? cor;
  const MaisOpcoes(this.loja, this.app, {super.key, this.cor});
  @override
  Widget build(BuildContext context) => PopupMenuButton<void>(
        tooltip: 'Mais opções',
        iconColor: cor,
        itemBuilder: (_) => [
          PopupMenuItem(onTap: () => desinstalarApp(context, loja, app), child: Text(app.ehServidor ? 'Tirar do acervo' : 'Desinstalar')),
        ],
      );
}

/// Miniatura de um design, para escolher nos Ajustes. Usa só as cores dele: a
/// imagem é baixada quando a pessoa escolhe.
class Amostra extends StatelessWidget {
  final Loja loja;
  final Estilo e;
  final bool escolhido;
  final VoidCallback acao;
  const Amostra(this.loja, this.e, {super.key, required this.escolhido, required this.acao});

  @override
  Widget build(BuildContext context) {
    final atual = loja.estilo, cor = atual.destaque;
    final Widget miolo = switch (e.modo) {
      Modo.lista => Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            for (var i = 0; i < 3; i++)
              Container(
                height: 17,
                margin: const EdgeInsets.only(bottom: 5),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: e.painelAlto, borderRadius: BorderRadius.circular(4)),
                child: Row(children: [Container(width: 11, color: e.apagado), const Spacer(), Container(width: 26, color: e.destaque)]),
              ),
          ]),
        ),
      _ when e.cena.isNotEmpty => const SizedBox(),
      _ => Center(
          child: Row(mainAxisSize: MainAxisSize.min, spacing: 9, children: [
            for (final c in [e.destaque, e.apagado, e.painelAlto])
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white54),
                  gradient: e.efeito == Efeito.brilho
                      ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(c, Colors.white, .6)!, c])
                      : null,
                  color: c,
                ),
              ),
          ]),
        ),
    };
    return Semantics(
      selected: escolhido,
      button: true,
      child: InkWell(
        onTap: acao,
        borderRadius: BorderRadius.circular(10),
        child: Column(children: [
          Container(
            width: 152,
            height: 92,
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: escolhido ? cor : atual.apagado.withValues(alpha: .4), width: escolhido ? 3 : 1)),
            decoration: BoxDecoration(color: e.fundo, borderRadius: BorderRadius.circular(10)),
            child: Stack(fit: StackFit.expand, children: [
              if (e.cena == 'cidade') const CustomPaint(painter: CidadeParada()) else if (e.ceu.length > 1) CustomPaint(painter: CeuPintor(e.ceu)),
              miolo,
            ]),
          ),
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(escolhido ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18, color: escolhido ? cor : atual.apagado),
            const SizedBox(width: 6),
            Text(e.nome),
          ]),
        ]),
      ),
    );
  }
}
