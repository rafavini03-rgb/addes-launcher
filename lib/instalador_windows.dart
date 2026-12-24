import 'dart:convert';
import 'dart:io';

import 'baixar.dart';
import 'catalogo.dart';
import 'config.dart';
import 'instalador.dart';

/// Cada app fica em %LOCALAPPDATA%\AddesLauncher\apps\<id>. A versão nova é
/// montada ao lado e trocada de uma vez; se algo falhar, a antiga volta.
class InstaladorWindows extends Instalador {
  final Directory raiz;
  final bool atalhos;
  InstaladorWindows({Directory? raiz, this.atalhos = true})
      : raiz = raiz ?? Directory('${Platform.environment['LOCALAPPDATA']}\\AddesLauncher');

  @override
  bool get windows => true;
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
    // tar.exe vem no Windows 10 e 11 e abre .zip.
    final tar = '${Platform.environment['SystemRoot']}\\System32\\tar.exe';
    final r = await Process.run(tar, ['-xf', zip.path, '-C', destino.path]);
    final exe = r.exitCode == 0 ? await _acharExecutavel(destino, a) : null;
    if (exe == null) {
      await destino.delete(recursive: true);
      throw Aviso(r.exitCode == 0
          ? 'O zip do ${a.nome} não tem um programa .exe.'
          : 'Não consegui extrair o app. Confira o espaço livre e tente de novo.');
    }
    return exe;
  }

  Future<String?> _acharExecutavel(Directory d, AppInfo a) async {
    if (a.executavel.isNotEmpty && await File(_exe(d, a.executavel)).exists()) return a.executavel;
    final auxiliar = RegExp(r'crash|unins|setup|redist|\.console\.exe$', caseSensitive: false);
    final achados = <(String, int)>[];
    await for (final e in d.list(recursive: true, followLinks: false)) {
      if (e is! File || !e.path.toLowerCase().endsWith('.exe')) continue;
      final rel = e.path.substring(d.path.length + 1).replaceAll(_s, '/');
      if (!auxiliar.hasMatch(rel.split('/').last)) achados.add((rel, await e.length()));
    }
    if (achados.isEmpty) return null;
    // Primeiro o que tem o nome do app, depois o mais raso, depois o maior.
    final nome = a.id.replaceAll('-', '');
    int nota((String, int) x) => idDoNome(x.$1.split('/').last.replaceAll(RegExp(r'\.exe$', caseSensitive: false), '')).replaceAll('-', '') == nome ? 0 : 1;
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
    final v = a.windows!;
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
    if (atalhos) await _atalho(a.nome, _exe(atual, exe), area: !tinha);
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
      if (await fora.exists()) await fora.delete(recursive: true);
      // Renomear primeiro: se o app estiver aberto, nada é apagado pela metade.
      if (await d.exists()) await d.rename(fora.path);
    } on FileSystemException {
      throw Aviso('Feche o ${a.nome} para desinstalar.');
    }
    if (await _registro(a.id).exists()) await _registro(a.id).delete();
    if (await fora.exists()) await fora.delete(recursive: true);
    if (atalhos) await _powershell(_tiraAtalho, {'MA_NOME': _nomeDeArquivo(a.nome)});
  }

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

  Future<void> _atalho(String nome, String exe, {required bool area}) =>
      _powershell(_criaAtalho, {'MA_NOME': _nomeDeArquivo(nome), 'MA_EXE': exe, 'MA_AREA': area ? '1' : '0'});

  // ---- O próprio launcher ----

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

  /// Versão do launcher já baixada, esperando reabrir.
  Future<String?> launcherPronto() async {
    final r = await _ler(_launcherPronto);
    final v = r?['versao'], exe = r?['executavel'];
    if (v is! String || exe is! String || !caminhoSeguro(exe) || comparar(v, versaoDoLauncher) <= 0) return null;
    return await File(_exe(_launcherNovo, exe)).exists() ? v : null;
  }

  /// Chama quem troca a pasta e reabre. Depois disso o launcher precisa fechar.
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

  /// Na primeira vez, aberto de uma pasta qualquer (Downloads), copia a si
  /// mesmo para o lugar definitivo e abre de lá. Devolve true se deve fechar.
  Future<bool> instalarASiMesmo(File exe) async {
    // Pacote: <pasta>\AddesLauncher\AddesLauncher.exe, igual ao caminho no zip.
    final origem = exe.parent;
    final destino = Directory('${pastaDoLauncher.path}${_s}AddesLauncher');
    if (origem.path.toLowerCase() == destino.path.toLowerCase()) return false;
    final alvo = File('${destino.path}${_s}AddesLauncher.exe');
    try {
      // Já instalado: abrir o zip antigo de novo não pode voltar a versão.
      if (!await alvo.exists()) {
        await _copiar(origem, destino);
        if (exe.path.split(_s).last != 'AddesLauncher.exe') await exe.copy(alvo.path);
        if (atalhos) await _atalho('Addes Launcher', alvo.path, area: true);
      }
      await Process.start(alvo.path, const [], workingDirectory: destino.path, mode: ProcessStartMode.detached);
      return true;
    } on IOException {
      return false; // continua rodando de onde está
    }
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

  // ---- Abrir junto com o Windows ----

  static const _run = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  Future<void> iniciarComWindows(bool ligar) => Process.run('reg', ligar
      ? ['add', _run, '/v', 'AddesLauncher', '/t', 'REG_SZ', '/f', '/d', '"${pastaDoLauncher.path}\\AddesLauncher\\AddesLauncher.exe"']
      : ['delete', _run, '/v', 'AddesLauncher', '/f']);
}
