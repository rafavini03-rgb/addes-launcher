import 'dart:convert';
import 'dart:io';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador.dart';
import 'servidor_linux.dart';

/// Aviso que o launcher recebe ao ser aberto pela cópia que o instalou.
const jaInstalado = '--instalado';

/// O que Windows e Linux têm em comum. Cada app fica em <raiz>/apps/<id>. A
/// versão nova é montada ao lado e trocada de uma vez; se algo falhar, a
/// antiga volta.
abstract class InstaladorPc extends Instalador {
  final Directory raiz;
  final bool atalhos;
  InstaladorPc(this.raiz, this.atalhos);

  /// Nome do executável do próprio launcher.
  String get _nomeExe;
  Future<int> _abrirPacote(File pacote, Directory destino);
  Future<bool> _ehPrograma(File f);
  Future<bool> _emUso(Directory d) async => false;
  Future<void> _atalho(String id, String nome, String exe, {required bool area, String icone = ''});
  Future<void> _tirarAtalho(String id, String nome);
  Future<void> iniciarComSistema(bool ligar);

  /// Troca a pasta e reabre. Depois disso o launcher precisa fechar.
  Future<void> trocarLauncher();

  @override
  Directory get dados => raiz;

  String get _s => Platform.pathSeparator;
  Directory pasta(String id) => Directory('${raiz.path}${_s}apps$_s$id');
  File _registro(String id) => File('${raiz.path}${_s}apps$_s$id.json');
  Directory get pastaDoLauncher => Directory('${raiz.path}${_s}launcher');
  Directory get _launcherNovo => Directory('${raiz.path}${_s}launcher.novo');
  File get _launcherPronto => File('${raiz.path}${_s}launcher.pronto.json');

  @override
  Future<void> preparar() async {
    await Directory('${raiz.path}${_s}apps').create(recursive: true);
  }

  Future<Map<String, dynamic>?> _ler(File f) async {
    try {
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  String _exe(Directory d, String relativo) => '${d.path}$_s${relativo.replaceAll('/', _s)}';

  @override
  Future<String?> instalada(AppInfo a) async {
    if (a.id == idDoLauncher) return versaoDoLauncher;
    final r = await _ler(_registro(a.id));
    final exe = r?['executavel'], v = r?['versao'];
    if (exe is! String || v is! String || !caminhoSeguro(exe)) return null;
    return await File(_exe(pasta(a.id), exe)).exists() ? v : null;
  }

  /// Extrai e devolve o caminho do executável, relativo e com /.
  Future<String> _extrair(File zip, Directory destino, AppInfo a) async {
    if (await destino.exists()) await destino.delete(recursive: true);
    await destino.create(recursive: true);
    final codigo = await _abrirPacote(zip, destino);
    final exe = codigo == 0 ? await _acharExecutavel(destino, a) : null;
    if (exe == null) {
      await destino.delete(recursive: true);
      throw Aviso(codigo == 0
          ? 'O pacote do ${a.nome} não tem um programa.'
          : 'Não consegui extrair o app. Confira o espaço livre e tente de novo.');
    }
    return exe;
  }

  Future<String?> _acharExecutavel(Directory d, AppInfo a) async {
    if (a.executavel.isNotEmpty && await File(_exe(d, a.executavel)).exists()) return a.executavel;
    final auxiliar = RegExp(r'crash|unins|setup|redist|\.console\.exe$', caseSensitive: false);
    final achados = <(String, int)>[];
    await for (final e in d.list(recursive: true, followLinks: false)) {
      if (e is! File || !await _ehPrograma(e)) continue;
      final rel = e.path.substring(d.path.length + 1).replaceAll(_s, '/');
      if (!auxiliar.hasMatch(rel.split('/').last)) achados.add((rel, await e.length()));
    }
    if (achados.isEmpty) return null;
    // Primeiro o que tem o nome do app, depois o mais raso, depois o maior.
    final nome = a.id.replaceAll('-', '');
    int nota((String, int) x) => idDoNome(x.$1.split('/').last.replaceAll(RegExp(r'\.(exe|x86_64|sh)$', caseSensitive: false), '')).replaceAll('-', '') == nome ? 0 : 1;
    achados.sort((x, y) {
      final n = nota(x).compareTo(nota(y));
      if (n != 0) return n;
      final p = x.$1.split('/').length.compareTo(y.$1.split('/').length);
      return p != 0 ? p : y.$2.compareTo(x.$2);
    });
    return achados.first.$1;
  }

  @override
  Future<void> instalar(AppInfo a, File arquivo) async {
    final v = versaoDe(a)!;
    if (a.id == idDoLauncher) {
      if (await _launcherPronto.exists()) await _launcherPronto.delete();
      final exe = await _extrair(arquivo, _launcherNovo, a);
      await _launcherPronto.writeAsString(jsonEncode({'versao': v.versao, 'executavel': exe}));
      return;
    }
    final atual = pasta(a.id);
    final nova = Directory('${atual.path}.novo'), velha = Directory('${atual.path}.velho');
    final exe = await _extrair(arquivo, nova, a);
    if (await velha.exists()) await velha.delete(recursive: true);
    final tinha = await atual.exists();
    if (tinha) {
      try {
        if (await _emUso(atual)) throw const FileSystemException('em uso');
        await atual.rename(velha.path);
      } on FileSystemException {
        await nova.delete(recursive: true);
        throw Aviso('Feche o ${a.nome} para eu atualizar.');
      }
    }
    try {
      await nova.rename(atual.path);
      await _registro(a.id).writeAsString(jsonEncode({'versao': v.versao, 'executavel': exe}), flush: true);
    } on FileSystemException {
      if (await atual.exists()) await atual.delete(recursive: true);
      if (tinha) await velha.rename(atual.path);
      throw Aviso(tinha ? 'Não consegui atualizar o ${a.nome}. A versão anterior foi mantida.' : 'Não consegui instalar o ${a.nome}.');
    }
    if (tinha) await velha.delete(recursive: true).catchError((Object _) => velha);
    if (atalhos) await _atalho(a.id, a.nome, _exe(atual, exe), area: !tinha, icone: a.icone);
  }

  @override
  Future<void> abrir(AppInfo a) async {
    final r = await _ler(_registro(a.id));
    final exe = r?['executavel'];
    if (exe is! String || !caminhoSeguro(exe)) throw Aviso('Instale o ${a.nome} de novo.');
    final f = File(_exe(pasta(a.id), exe));
    try {
      await Process.start(f.path, const [], workingDirectory: f.parent.path, mode: ProcessStartMode.detached);
    } on ProcessException {
      throw Aviso('Não consegui abrir o ${a.nome}.');
    }
  }

  @override
  Future<void> desinstalar(AppInfo a) async {
    final d = pasta(a.id), fora = Directory('${d.path}.velho');
    try {
      if (await _emUso(d)) throw const FileSystemException('em uso');
      if (await fora.exists()) await fora.delete(recursive: true);
      // Renomear primeiro: se o app estiver aberto, nada é apagado pela metade.
      if (await d.exists()) await d.rename(fora.path);
    } on FileSystemException {
      throw Aviso('Feche o ${a.nome} para desinstalar.');
    }
    if (await _registro(a.id).exists()) await _registro(a.id).delete();
    if (await fora.exists()) await fora.delete(recursive: true);
    if (atalhos) await _tirarAtalho(a.id, a.nome);
  }

  // ---- O próprio launcher ----

  /// Versão do launcher já baixada, esperando reabrir.
  Future<String?> launcherPronto() async {
    final r = await _ler(_launcherPronto);
    final v = r?['versao'], exe = r?['executavel'];
    if (v is! String || exe is! String || !caminhoSeguro(exe) || comparar(v, versaoDoLauncher) <= 0) return null;
    return await File(_exe(_launcherNovo, exe)).exists() ? v : null;
  }

  /// Na primeira vez, aberto de uma pasta qualquer (Downloads), copia a si
  /// mesmo para o lugar definitivo e abre de lá. Devolve true se deve fechar.
  Future<bool> instalarASiMesmo(File exe) async {
    // Pacote: <pasta>\AddesLauncher\AddesLauncher.exe, igual ao caminho no pacote.
    final destino = Directory('${pastaDoLauncher.path}${_s}AddesLauncher');
    final alvo = File('${destino.path}${_s}$_nomeExe');
    if (await _mesmaPasta(exe.parent, destino)) return false;
    try {
      // Abrir um pacote antigo não volta a versão; um mais novo substitui.
      final tem = (await _ler(_versaoInstalada))?['versao'];
      if (!await alvo.exists() || tem is! String || comparar(versaoDoLauncher, tem) > 0) {
        final velha = Directory('${pastaDoLauncher.path}.velho');
        if (await velha.exists()) await velha.delete(recursive: true);
        final tinha = await pastaDoLauncher.exists();
        if (tinha) await pastaDoLauncher.rename(velha.path);
        try {
          await _copiar(exe.parent, destino);
          if (exe.path.split(_s).last != _nomeExe) await exe.copy(alvo.path);
        } on IOException {
          if (await pastaDoLauncher.exists()) await pastaDoLauncher.delete(recursive: true);
          if (tinha) await velha.rename(pastaDoLauncher.path);
          rethrow;
        }
        await _versaoInstalada.writeAsString(jsonEncode({'versao': versaoDoLauncher}));
        if (tinha) await velha.delete(recursive: true).catchError((Object _) => velha);
        if (atalhos) await _atalho(idDoLauncher, 'Addes Launcher', alvo.path, area: true);
      }
      await Process.start(alvo.path, const [jaInstalado], workingDirectory: destino.path, mode: ProcessStartMode.detached);
      return true;
    } on IOException {
      return false; // continua rodando de onde está
    }
  }

  File get _versaoInstalada => File('${raiz.path}${_s}launcher.versao.json');

  /// Guarda a versão quando quem está aberto é a cópia instalada.
  Future<void> anotarVersao(File exe) async {
    try {
      if (await _mesmaPasta(exe.parent, Directory('${pastaDoLauncher.path}${_s}AddesLauncher'))) {
        await _versaoInstalada.writeAsString(jsonEncode({'versao': versaoDoLauncher}));
      }
    } on IOException {
      // Só serve para comparar versões depois.
    }
  }

  /// Compara os endereços reais: no Puppy, /mnt/home é um atalho para o disco.
  static Future<bool> _mesmaPasta(Directory a, Directory b) async {
    if (!await a.exists() || !await b.exists()) return false;
    return await FileSystemEntity.identical(a.path, b.path) ||
        (await a.resolveSymbolicLinks()).toLowerCase() == (await b.resolveSymbolicLinks()).toLowerCase();
  }

  static Future<void> _copiar(Directory de, Directory para) async {
    await para.create(recursive: true);
    await for (final e in de.list(followLinks: false)) {
      final nome = e.path.split(Platform.pathSeparator).last;
      final alvo = '${para.path}${Platform.pathSeparator}$nome';
      if (e is File) await e.copy(alvo);
      if (e is Directory) await _copiar(e, Directory(alvo));
    }
  }
}

class InstaladorWindows extends InstaladorPc {
  InstaladorWindows({Directory? raiz, bool atalhos = true})
      : super(raiz ?? Directory('${Platform.environment['LOCALAPPDATA']}\\AddesLauncher'), atalhos);

  @override
  Sistema get tipo => Sistema.windows;
  @override
  String get _nomeExe => 'AddesLauncher.exe';

  @override
  Future<int> _abrirPacote(File pacote, Directory destino) async {
    // tar.exe vem no Windows 10 e 11 e abre .zip.
    final tar = '${Platform.environment['SystemRoot']}\\System32\\tar.exe';
    return (await Process.run(tar, ['-xf', pacote.path, '-C', destino.path])).exitCode;
  }

  @override
  Future<bool> _ehPrograma(File f) async => f.path.toLowerCase().endsWith('.exe');

  // ---- Atalhos. Os valores vão por variáveis de ambiente, nunca no script. ----

  static String _nomeDeArquivo(String n) => n.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), ' ').trim();

  static const _criaAtalho = r'''
$w = New-Object -ComObject WScript.Shell
$pastas = @([Environment]::GetFolderPath('Programs'))
if ($env:MA_AREA -eq '1') { $pastas += [Environment]::GetFolderPath('Desktop') }
foreach ($p in $pastas) {
  $s = $w.CreateShortcut((Join-Path $p ($env:MA_NOME + '.lnk')))
  $s.TargetPath = $env:MA_EXE
  $s.WorkingDirectory = Split-Path $env:MA_EXE
  $s.Save()
}''';
  static const _tiraAtalho = r'''
$w = New-Object -ComObject WScript.Shell
foreach ($p in 'Programs','Desktop') {
  $l = Join-Path ([Environment]::GetFolderPath($p)) ($env:MA_NOME + '.lnk')
  if ((Test-Path -LiteralPath $l) -and $w.CreateShortcut($l).TargetPath -like '*\AddesLauncher\*') { Remove-Item -LiteralPath $l }
}''';

  static List<String> _ps(String script) {
    final b = <int>[];
    for (final u in script.codeUnits) {
      b..add(u & 0xff)..add(u >> 8);
    }
    return ['-NoProfile', '-NonInteractive', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', base64Encode(b)];
  }

  static String get _powershellExe => '${Platform.environment['SystemRoot']}\\System32\\WindowsPowerShell\\v1.0\\powershell.exe';

  Future<void> _powershell(String script, Map<String, String> env) async {
    try {
      await Process.run(_powershellExe, _ps(script), environment: env);
    } on ProcessException {
      // Sem atalho, mas o app continua abrindo pelo launcher.
    }
  }

  @override
  Future<void> _tirarAtalho(String id, String nome) => _powershell(_tiraAtalho, {'MA_NOME': _nomeDeArquivo(nome)});

  @override
  Future<void> _atalho(String id, String nome, String exe, {required bool area, String icone = ''}) =>
      _powershell(_criaAtalho, {'MA_NOME': _nomeDeArquivo(nome), 'MA_EXE': exe, 'MA_AREA': area ? '1' : '0'});

  // ---- Troca do próprio launcher ----

  static const _troca = r'''
$ErrorActionPreference = 'Stop'
function Anotar($t) { Add-Content -LiteralPath $env:MA_LOG -Value ((Get-Date -Format s) + ' ' + $t) }
Set-Content -LiteralPath $env:MA_LOG -Value 'troca do launcher'
Wait-Process -Id $env:MA_PID -Timeout 60 -ErrorAction SilentlyContinue
$atual = $env:MA_ATUAL; $nova = $env:MA_NOVA; $velha = "$atual.velho"
if (Test-Path -LiteralPath $velha) { Remove-Item -LiteralPath $velha -Recurse -Force }
$ok = $false
foreach ($i in 1..40) {
  try {
    if (Test-Path -LiteralPath $atual) { Move-Item -LiteralPath $atual -Destination $velha }
    Move-Item -LiteralPath $nova -Destination $atual
    $ok = $true; break
  } catch {
    Anotar $_
    if (-not (Test-Path -LiteralPath $atual) -and (Test-Path -LiteralPath $velha)) { Move-Item -LiteralPath $velha -Destination $atual }
    Start-Sleep -Milliseconds 500
  }
}
Anotar "ok=$ok"
Remove-Item -LiteralPath $env:MA_PRONTO -Force -ErrorAction SilentlyContinue
Start-Process -FilePath $env:MA_EXE -WorkingDirectory (Split-Path $env:MA_EXE)
if ($ok -and (Test-Path -LiteralPath $velha)) { Remove-Item -LiteralPath $velha -Recurse -Force -ErrorAction SilentlyContinue }
''';

  @override
  Future<void> trocarLauncher({int? esperarPid}) async {
    final exe = (await _ler(_launcherPronto))!['executavel'] as String;
    // Sem "detached": nesse modo o PowerShell não tem console e nem começa.
    // O processo comum continua vivo depois que o launcher fecha.
    await Process.start(_powershellExe, _ps(_troca),
        workingDirectory: raiz.path,
        environment: {
          'MA_PID': '${esperarPid ?? pid}',
          'MA_ATUAL': pastaDoLauncher.path,
          'MA_NOVA': _launcherNovo.path,
          'MA_PRONTO': _launcherPronto.path,
          'MA_EXE': _exe(pastaDoLauncher, exe),
          'MA_LOG': '${raiz.path}${_s}troca.log',
        });
  }

  // ---- Abrir junto com o Windows ----

  static const _run = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  @override
  Future<void> iniciarComSistema(bool ligar) => Process.run('reg', ligar
      ? ['add', _run, '/v', 'AddesLauncher', '/t', 'REG_SZ', '/f', '/d', '"${pastaDoLauncher.path}\\AddesLauncher\\AddesLauncher.exe"']
      : ['delete', _run, '/v', 'AddesLauncher', '/f']);
}

/// Feito para o BookwormPup64 (Puppy Linux), mas vale para outros Linux.
class InstaladorLinux extends InstaladorPc {
  final String casa;
  late final ServidorLinux servidor;
  InstaladorLinux._(this.casa, Directory? raiz, bool atalhos, ServidorLinux? servidor) : super(raiz ?? _raiz(casa), atalhos) {
    this.servidor = servidor ?? ServidorLinux();
  }
  factory InstaladorLinux({Directory? raiz, bool atalhos = true, String? casa, ServidorLinux? servidor}) =>
      InstaladorLinux._(casa ?? Platform.environment['HOME'] ?? '/root', raiz, atalhos, servidor);

  /// Sem sessão salva, o Puppy esquece ao desligar tudo o que não está em
  /// /mnt/home, que é o disco de verdade.
  static Directory _raiz(String casa) => _puppy && Directory('/mnt/home').existsSync()
      ? Directory('/mnt/home/addes-launcher')
      : Directory('${Platform.environment['XDG_DATA_HOME'] ?? '$casa/.local/share'}/addes-launcher');

  @override
  Future<void> preparar() async {
    await super.preparar();
    // O menu do Puppy também pode ter sido esquecido.
    final exe = File('${pastaDoLauncher.path}/AddesLauncher/$_nomeExe');
    if (_puppy && atalhos && await exe.exists() && !await File('${_menu.path}/addes-$idDoLauncher.desktop').exists()) {
      await _atalho(idDoLauncher, 'Addes Launcher', exe.path, area: true);
    }
  }

  // O servidor tem instalador próprio e não fica na pasta dos apps.
  @override
  Future<String?> instalada(AppInfo a) => a.ehServidor ? servidor.versao() : super.instalada(a);
  @override
  Future<bool> podeSozinho(AppInfo a) async => !a.ehServidor || await servidor.dispensaPessoa();
  @override
  Future<void> instalar(AppInfo a, File arquivo) => a.ehServidor ? servidor.instalar(arquivo) : super.instalar(a, arquivo);
  @override
  Future<void> abrir(AppInfo a) => a.ehServidor ? servidor.situacao() : super.abrir(a);
  @override
  Future<void> desinstalar(AppInfo a) => a.ehServidor ? servidor.sair() : super.desinstalar(a);

  @override
  Sistema get tipo => Sistema.linux;
  @override
  String get _nomeExe => 'AddesLauncher';

  @override
  Future<int> _abrirPacote(File pacote, Directory destino) async =>
      (await Process.run('tar', ['--no-same-owner', '-xzf', pacote.path, '-C', destino.path])).exitCode;

  @override
  Future<bool> _ehPrograma(File f) async =>
      !RegExp(r'\.so(\.|$)').hasMatch(f.path) && (await f.stat()).mode & 0x49 != 0; // 0x49 = permissão de executar

  /// O Linux deixa trocar a pasta de um app aberto, e ele quebraria no meio.
  @override
  Future<bool> _emUso(Directory d) async {
    if (!await d.exists()) return false;
    final real = await d.resolveSymbolicLinks(); // /proc mostra o endereço real
    await for (final p in Directory('/proc').list(followLinks: false)) {
      if (int.tryParse(p.path.split('/').last) == null) continue;
      try {
        if ((await Link('${p.path}/exe').target()).startsWith('$real/')) return true;
      } on FileSystemException {
        // Processo do sistema ou que acabou de fechar.
      }
    }
    return false;
  }

  // ---- Menu e área de trabalho ----

  static bool get _puppy => File('/etc/rc.d/PUPSTATE').existsSync();

  /// O menu do Puppy lê a pasta do sistema, e lá a pessoa já é root.
  Directory get _menu => Directory(_puppy ? '/usr/share/applications' : '$casa/.local/share/applications');
  Directory get _area => Directory('$casa/Desktop');

  String _desktop(String nome, String exe, String icone) => [
        '[Desktop Entry]',
        'Type=Application',
        'Name=${nome.replaceAll(RegExp(r'[\r\n]'), ' ')}',
        'Exec="${exe.replaceAllMapped(RegExp(r'[\\"`$]'), (m) => '\\\\${m[0]}').replaceAll('%', '%%')}"',
        if (icone.isNotEmpty) 'Icon=$icone',
        'Terminal=false',
        'Categories=Utility;',
        '',
      ].join('\n');

  Future<void> _atualizarMenu() async {
    if (_puppy) await Process.run('sh', ['-c', 'fixmenus; pidof jwm >/dev/null && jwm -reload']);
  }

  Future<String> _baixarIcone(String id, String endereco) async {
    if (id == idDoLauncher) return '${pastaDoLauncher.path}/AddesLauncher/data/flutter_assets/loja/icones/addes-launcher.png';
    if (endereco.isEmpty) return '';
    final f = File('${raiz.path}/apps/$id.png'), http = HttpClient();
    try {
      final r = await (await http.getUrl(Uri.parse(endereco))).close().timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return '';
      await r.timeout(const Duration(seconds: 15)).pipe(f.openWrite());
      return f.path;
    } catch (_) {
      return '';
    } finally {
      http.close(force: true);
    }
  }

  @override
  Future<void> _atalho(String id, String nome, String exe, {required bool area, String icone = ''}) async {
    try {
      final texto = _desktop(nome, exe, await _baixarIcone(id, icone));
      await _menu.create(recursive: true);
      for (final d in [_menu, if (area && await _area.exists()) _area]) {
        final f = File('${d.path}/addes-$id.desktop');
        await f.writeAsString(texto);
        await Process.run('chmod', ['755', f.path]);
      }
      await _atualizarMenu();
    } on IOException {
      // Sem atalho, mas o app continua abrindo pelo launcher.
    }
  }

  @override
  Future<void> _tirarAtalho(String id, String nome) async {
    try {
      for (final f in [File('${_menu.path}/addes-$id.desktop'), File('${_area.path}/addes-$id.desktop'), File('${raiz.path}/apps/$id.png')]) {
        if (await f.exists()) await f.delete();
      }
      await _atualizarMenu();
    } on IOException {
      // Sobra um atalho, sem outro efeito.
    }
  }

  // ---- Troca do próprio launcher ----

  /// Aqui dá para trocar com ele aberto, porque logo em seguida ele fecha.
  @override
  Future<void> trocarLauncher() async {
    final exe = (await _ler(_launcherPronto))!['executavel'] as String;
    final velha = Directory('${pastaDoLauncher.path}.velho');
    if (await velha.exists()) await velha.delete(recursive: true);
    final tinha = await pastaDoLauncher.exists();
    if (tinha) await pastaDoLauncher.rename(velha.path);
    try {
      await _launcherNovo.rename(pastaDoLauncher.path);
    } on FileSystemException {
      if (tinha) await velha.rename(pastaDoLauncher.path);
    }
    if (await _launcherPronto.exists()) await _launcherPronto.delete();
    final f = File(_exe(pastaDoLauncher, exe));
    await Process.start(f.path, const [], workingDirectory: f.parent.path, mode: ProcessStartMode.detached);
  }

  // ---- Abrir ao ligar ----

  @override
  Future<void> iniciarComSistema(bool ligar) async {
    final exe = '${pastaDoLauncher.path}/AddesLauncher/$_nomeExe';
    // O Puppy executa o que estiver em ~/Startup; os outros usam autostart.
    final startup = Directory('$casa/Startup');
    final f = await startup.exists() ? File('${startup.path}/addes-launcher') : File('$casa/.config/autostart/addes-launcher.desktop');
    if (!ligar) {
      if (await f.exists()) await f.delete();
      return;
    }
    await f.parent.create(recursive: true);
    await f.writeAsString(f.path.endsWith('.desktop') ? _desktop('Addes Launcher', exe, '') : "#!/bin/sh\nexec '${exe.replaceAll("'", r"'\''")}'\n");
    await Process.run('chmod', ['755', f.path]);
  }
}
