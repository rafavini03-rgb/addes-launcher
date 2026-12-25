import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'anos80.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador.dart';
import 'instalador_pc.dart';
import 'loja.dart';

const fundo = Color(0xFF12181F);
const painel = Color(0xFF1B232C);
const painelAlto = Color(0xFF26313D);
const destaque = Color(0xFFF2B33D);
const apagado = Color(0xFFA7B4C2);
const alerta = Color(0xFFFF9B8A);

ThemeData tema() {
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: destaque, brightness: Brightness.dark)
        .copyWith(primary: destaque, onPrimary: fundo, surface: fundo, onSurface: Colors.white),
    scaffoldBackgroundColor: fundo,
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: forma, minimumSize: const Size(112, 44), textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(shape: forma, minimumSize: const Size(112, 44), foregroundColor: Colors.white, side: const BorderSide(color: Color(0xFF4A5968)))),
    dialogTheme: const DialogThemeData(backgroundColor: painel, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: painel, surfaceTintColor: Colors.transparent, showDragHandle: true),
    popupMenuTheme: const PopupMenuThemeData(color: painelAlto, surfaceTintColor: Colors.transparent),
  );
}

/// Aviso no alto da tela, com o que fazer.
typedef Recado = ({String texto, String botao, VoidCallback acao});

class AddesLauncher extends StatelessWidget {
  final Loja loja;
  const AddesLauncher(this.loja, {super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: loja.design,
        builder: (_, design, _) => MaterialApp(
          title: 'Addes Launcher',
          debugShowCheckedModeBanner: false,
          theme: switch (design) { Design.padrao => tema(), Design.anos80 => temaAnos80() },
          home: Inicio(loja),
        ),
      );
}

class Inicio extends StatefulWidget {
  final Loja loja;
  const Inicio(this.loja, {super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  Loja get loja => widget.loja;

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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([loja, loja.design]),
        builder: (context, _) {
          final apps = loja.apps.where((a) => a.id != idDoLauncher && (!a.ehServidor || loja.sistema.tipo == Sistema.linux)).toList();
          final eu = loja.apps.where((a) => a.id == idDoLauncher).firstOrNull;
          final recados = <Recado>[
            if (loja.aviso != null) (texto: loja.aviso!, botao: 'Tentar de novo', acao: loja.atualizarCatalogo),
            if (loja.faltaPermissao)
              (texto: 'Permita que o Addes Launcher instale aplicativos neste aparelho.', botao: 'Permitir', acao: loja.sistema.pedirPermissao),
            if (loja.launcherPronto != null)
              (texto: 'A versão ${loja.launcherPronto} do Addes Launcher está pronta.', botao: 'Reabrir', acao: _reabrir)
            else if (eu != null && loja.situacao(eu) == Situacao.atualizar)
              (texto: loja.erros[eu.id] ?? 'Há uma versão nova do Addes Launcher.', botao: 'Atualizar', acao: () => loja.pedir(eu)),
          ];
          if (loja.design.value == Design.anos80) {
            return TelaAnos80(loja: loja, apps: apps, recados: recados, ajustes: () => _ajustes(context));
          }
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: RefreshIndicator(
                    onRefresh: loja.atualizarCatalogo,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                      children: [
                        Row(children: [
                          const Expanded(child: Text('Addes Launcher', style: TextStyle(fontFamily: 'Bebas', fontSize: 38, height: 1, letterSpacing: .5))),
                          if (loja.carregando)
                            const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)))
                          else
                            IconButton(tooltip: 'Procurar atualizações', onPressed: loja.atualizarCatalogo, icon: const Icon(Icons.refresh)),
                          IconButton(tooltip: 'Ajustes', onPressed: () => _ajustes(context), icon: const Icon(Icons.settings_outlined)),
                        ]),
                        const SizedBox(height: 16),
                        for (final r in recados) Faixa(texto: r.texto, botao: r.botao, acao: r.acao),
                        if (apps.isEmpty && !loja.carregando && loja.aviso == null)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Text('Nenhum app publicado ainda.', textAlign: TextAlign.center, style: TextStyle(color: apagado))),
                        for (final a in apps) LinhaDoApp(loja, a),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );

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
          listenable: Listenable.merge([loja, loja.design]),
          builder: (_, _) => SafeArea(
            child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text('Design', style: TextStyle(fontSize: 16))),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final d in Design.values) Amostra(d, escolhido: loja.design.value == d, acao: () => loja.definirDesign(d)),
                ]),
              ),
              SwitchListTile(
                title: const Text('Atualizar sozinho'),
                subtitle: const Text('Com o Addes Launcher aberto, versões novas são baixadas e instaladas.', style: TextStyle(color: apagado)),
                value: loja.automatico,
                onChanged: loja.definirAutomatico,
              ),
              if (loja.sistema.tipo != Sistema.android)
                SwitchListTile(
                  title: const Text('Abrir ao ligar o computador'),
                  value: loja.comSistema,
                  onChanged: loja.definirComSistema,
                ),
              const Padding(padding: EdgeInsets.all(16), child: Text('Addes Launcher $versaoDoLauncher', style: TextStyle(color: apagado))),
            ])),
          ),
        ),
      );
}

class Faixa extends StatelessWidget {
  final String texto, botao;
  final VoidCallback acao;
  const Faixa({super.key, required this.texto, required this.botao, required this.acao});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(color: painelAlto, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Expanded(child: Text(texto)),
          TextButton(onPressed: acao, child: Text(botao)),
        ]),
      );
}

class LinhaDoApp extends StatelessWidget {
  final Loja loja;
  final AppInfo app;
  const LinhaDoApp(this.loja, this.app, {super.key});

  @override
  Widget build(BuildContext context) {
    final s = loja.situacao(app), tem = loja.instaladas[app.id];
    final erro = loja.erros[app.id];
    final abrir = app.ehServidor ? 'Ver situação' : 'Abrir';
    final parado = s == Situacao.emBreve || s == Situacao.semVersao;
    final estado = estadoDoApp(loja, app);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: painel, borderRadius: BorderRadius.circular(12)),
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
                      if (app.descricao.isNotEmpty) Text(app.descricao, style: const TextStyle(color: apagado)),
                      const SizedBox(height: 4),
                      Text(erro ?? estado, style: TextStyle(fontSize: 13, color: erro != null ? alerta : (s == Situacao.atualizar ? destaque : apagado))),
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
                  if (tem != null && (s == Situacao.abrir || s == Situacao.atualizar))
                    PopupMenuButton<void>(
                      tooltip: 'Mais opções',
                      itemBuilder: (_) => [PopupMenuItem(onTap: () => desinstalarApp(context, loja, app), child: Text(app.ehServidor ? 'Tirar do acervo' : 'Desinstalar'))],
                    ),
                ]),
            ],
          )),
        ),
        if (s == Situacao.baixando || s == Situacao.instalando)
          LinearProgressIndicator(value: s == Situacao.baixando ? loja.progresso(app) : null, minHeight: 4, color: destaque, backgroundColor: painelAlto),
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
      child: Text(app.nome.isEmpty ? '?' : app.nome.characters.first.toUpperCase(),
          style: const TextStyle(fontFamily: 'Bebas', fontSize: 36, height: 1.1, color: Colors.white)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 64,
        height: 64,
        child: app.icone.isEmpty
            ? letra
            : Image.network(app.icone, fit: BoxFit.cover, errorBuilder: (_, _, _) => letra),
      ),
    );
  }
}

// ---- O que todos os designs usam ----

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

/// Miniatura de um design, para escolher nos Ajustes.
class Amostra extends StatelessWidget {
  final Design design;
  final bool escolhido;
  final VoidCallback acao;
  const Amostra(this.design, {super.key, required this.escolhido, required this.acao});
  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primary;
    return Semantics(
      selected: escolhido,
      button: true,
      child: InkWell(
        onTap: acao,
        borderRadius: BorderRadius.circular(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 152,
            height: 92,
            clipBehavior: Clip.antiAlias,
            foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10), border: Border.all(color: escolhido ? cor : const Color(0xFF4A5968), width: escolhido ? 3 : 1)),
            decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(10)),
            child: switch (design) {
              Design.anos80 => const CustomPaint(painter: CidadePintor()),
              Design.padrao => Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        height: 17,
                        margin: const EdgeInsets.only(bottom: 5),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: painelAlto, borderRadius: BorderRadius.circular(4)),
                        child: Row(children: [
                          Container(width: 11, color: apagado),
                          const Spacer(),
                          Container(width: 26, color: destaque),
                        ]),
                      ),
                  ]),
                ),
            },
          ),
          const SizedBox(height: 6),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(escolhido ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 18, color: escolhido ? cor : apagado),
            const SizedBox(width: 6),
            Text(design.nome),
          ]),
        ]),
      ),
    );
  }
}
