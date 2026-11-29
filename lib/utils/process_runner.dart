import 'dart:convert';
import 'dart:io';

class ExecOutput {
  final int code;
  final String stdout;
  final String stderr;
  const ExecOutput({required this.code, required this.stdout, required this.stderr});
}

Future<ExecOutput> runProcess(
  String executable,
  List<String> args, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  try {
    final result = await Process.run(
      executable,
      args,
      runInShell: false,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(timeout);
    return ExecOutput(
      code: result.exitCode,
      stdout: (result.stdout ?? '').toString(),
      stderr: (result.stderr ?? '').toString(),
    );
  } catch (e) {
    return ExecOutput(code: 1, stdout: '', stderr: e.toString());
  }
}

String _resolvePowerShell() {
  const sysPs = r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe';
  if (File(sysPs).existsSync()) return sysPs;
  return 'powershell.exe';
}

Future<ExecOutput> runPowerShell(
  String script, {
  Duration timeout = const Duration(seconds: 30),
}) {
  final units = script.codeUnits;
  final bytes = <int>[];
  for (final u in units) {
    bytes.add(u & 0xFF);
    bytes.add((u >> 8) & 0xFF);
  }
  final encoded = base64Encode(bytes);
  return runProcess(
    _resolvePowerShell(),
    ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoded],
    timeout: timeout,
  );
}

class WinDialogs {
  static Future<String?> _runDialogPs(String script) async {
    final units = script.codeUnits;
    final bytes = <int>[];
    for (final u in units) {
      bytes.add(u & 0xFF);
      bytes.add((u >> 8) & 0xFF);
    }
    final encoded = base64Encode(bytes);
    final res = await Process.run(
      'powershell.exe',
      ['-NoProfile', '-WindowStyle', 'Hidden', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', encoded],
      stdoutEncoding: utf8,
    );
    final out = (res.stdout ?? '').toString().trim();
    return out.isEmpty ? null : out;
  }

  static Future<String?> pickOpenFile({String filter = 'All Files (*.*)|*.*'}) {
    return _runDialogPs('''
Add-Type -AssemblyName System.Windows.Forms
\$d = New-Object System.Windows.Forms.OpenFileDialog
\$d.Filter = "$filter"
if (\$d.ShowDialog() -eq 'OK') { \$d.FileName }
''');
  }

  static Future<List<String>> pickMultipleFiles({String filter = 'All Files (*.*)|*.*'}) async {
    final res = await _runDialogPs('''
Add-Type -AssemblyName System.Windows.Forms
\$d = New-Object System.Windows.Forms.OpenFileDialog
\$d.Filter = "$filter"
\$d.Multiselect = \$true
if (\$d.ShowDialog() -eq 'OK') { \$d.FileNames -join "`n" }
''');
    if (res == null || res.isEmpty) return [];
    return res.split(RegExp(r'\r?\n')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  static Future<String?> pickSaveFile(String defaultName, String ext) {
    final safeName = defaultName.replaceAll("'", '');
    return _runDialogPs('''
Add-Type -AssemblyName System.Windows.Forms
\$d = New-Object System.Windows.Forms.SaveFileDialog
\$d.FileName = '$safeName'
\$d.Filter = "${ext.toUpperCase()} (*.$ext)|*.$ext|All Files (*.*)|*.*"
if (\$d.ShowDialog() -eq 'OK') { \$d.FileName }
''');
  }

  static Future<String?> pickFolder() {
    return _runDialogPs('''
Add-Type -AssemblyName System.Windows.Forms
\$d = New-Object System.Windows.Forms.OpenFileDialog
\$d.Title = "Select Destination Folder on PC"
\$d.ValidateNames = \$false
\$d.CheckFileExists = \$false
\$d.CheckPathExists = \$true
\$d.FileName = "Select Folder"
if (\$d.ShowDialog() -eq 'OK') {
  Split-Path -Parent \$d.FileName
}
''');
  }
}
