import 'dart:convert';
import 'dart:io';
import '../models/app_models.dart';
import '../utils/process_runner.dart';

class DirectTransferService {
  HttpServer? _server;
  String? url;
  String saveDir = '${Platform.environment['USERPROFILE'] ?? 'C:\\Users\\Public'}\\Downloads\\AppNexus_Transfers';
  final List<DirectTransferFile> receivedFiles = [];
  final List<DirectTransferFile> sharedFiles = [];

  bool get isRunning => _server != null;

  Future<String> _getLanIp() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final iface in interfaces) {
      final low = iface.name.toLowerCase();
      if (low.contains('wsl') || low.contains('virtual') || low.contains('loopback')) continue;
      for (final addr in iface.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return '127.0.0.1';
  }

  String _mobileHtml() {
    final sharedHtml = sharedFiles.isEmpty
        ? '<p class="muted">No files shared from PC yet.</p>'
        : sharedFiles.map((f) {
            final safeName = const HtmlEscape().convert(f.name);
            return '<div class="row"><div><div class="name">$safeName</div><div class="sub">${formatBytes(f.sizeBytes)}</div></div><a class="btn" href="/download/${Uri.encodeComponent(f.id)}">Download</a></div>';
          }).join();

    return '''<!doctype html>
<html>
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>AppNexus Direct Transfer</title>
  <style>
    body { margin: 0; font-family: system-ui, sans-serif; background: #0b0f17; color: #f1f5f9; padding: 18px; }
    .card { background: #141c2c; border: 1px solid #232f46; border-radius: 14px; padding: 16px; margin-bottom: 16px; }
    .btn { display: inline-block; background: #6366f1; color: #fff; border: none; border-radius: 10px; padding: 11px 16px; font-size: 14px; font-weight: 600; text-decoration: none; cursor: pointer; }
    .muted { color: #94a3b8; font-size: 13px; }
    .row { display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid #232f46; }
    .name { font-weight: 600; font-size: 14px; }
    .sub { font-size: 12px; color: #94a3b8; }
    #status { margin-top: 10px; font-size: 13px; color: #22d3ee; }
  </style>
</head>
<body>
  <div class="card">
    <h2>Send to PC</h2>
    <p class="muted">Select photos, videos, or files to transfer in parallel over Wi-Fi.</p>
    <input id="picker" type="file" multiple style="display:none" />
    <button class="btn" onclick="document.getElementById('picker').click()">Select Photos / Videos / Files</button>
    <div id="status"></div>
  </div>
  <div class="card"><h2>Files from PC</h2>$sharedHtml</div>
  <script>
    const picker = document.getElementById('picker');
    const status = document.getElementById('status');
    picker.addEventListener('change', async () => {
      const files = Array.from(picker.files || []);
      if (!files.length) return;
      let done = 0;
      for (let i = 0; i < files.length; i += 4) {
        const batch = files.slice(i, i + 4);
        status.textContent = 'Uploading ' + Math.min(i + 4, files.length) + '/' + files.length + ' (parallel)...';
        await Promise.all(batch.map(f => fetch('/upload?name=' + encodeURIComponent(f.name), { method: 'POST', body: f })));
        done += batch.length;
      }
      status.textContent = 'Transferred ' + done + ' file(s) to PC!';
      picker.value = '';
    });
  </script>
</body>
</html>''';
  }

  Future<void> startWifi() async {
    await Directory(saveDir).create(recursive: true);
    if (_server != null) return;

    _server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    final ip = await _getLanIp();
    url = 'http://$ip:${_server!.port}';

    _server!.listen((req) async {
      final path = req.uri.path;
      if (req.method == 'GET' && path == '/') {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.html
          ..write(_mobileHtml());
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && path == '/upload') {
        final rawName = req.uri.queryParameters['name'] ?? 'file_${DateTime.now().millisecondsSinceEpoch}';
        final safeName = rawName.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
        final dest = '$saveDir\\$safeName';
        final sink = File(dest).openWrite();
        var size = 0;
        await for (final chunk in req) {
          size += chunk.length;
          sink.add(chunk);
        }
        await sink.close();
        receivedFiles.insert(
          0,
          DirectTransferFile(
            id: '${DateTime.now().millisecondsSinceEpoch}',
            name: safeName,
            sizeBytes: size,
            path: dest,
            timestamp: DateTime.now(),
          ),
        );
        req.response
          ..statusCode = 200
          ..write('{"ok":true}');
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && path.startsWith('/download/')) {
        final id = Uri.decodeComponent(path.substring('/download/'.length));
        final item = sharedFiles.where((f) => f.id == id).firstOrNull;
        if (item == null || !await File(item.path).exists()) {
          req.response.statusCode = 404;
          await req.response.close();
          return;
        }
        req.response.headers.contentType = ContentType.binary;
        req.response.headers.set('Content-Disposition', 'attachment; filename="${item.name}"');
        await File(item.path).openRead().pipe(req.response);
        return;
      }

      req.response.statusCode = 404;
      await req.response.close();
    });
  }

  Future<void> stopWifi() async {
    await _server?.close(force: true);
    _server = null;
    url = null;
  }

  Future<void> addSharedFile(String filePath) async {
    final f = File(filePath);
    if (!await f.exists()) return;
    final len = await f.length();
    sharedFiles.insert(
      0,
      DirectTransferFile(
        id: '${DateTime.now().millisecondsSinceEpoch}_${sharedFiles.length}',
        name: filePath.split(RegExp(r'[/\\]')).last,
        sizeBytes: len,
        path: filePath,
        timestamp: DateTime.now(),
      ),
    );
  }

  Future<int> addSharedFolder(String folderPath) async {
    final dir = Directory(folderPath);
    if (!await dir.exists()) return 0;
    var added = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        await addSharedFile(entity.path);
        added++;
      }
    }
    return added;
  }

  Future<List<MtpDeviceInfo>> listMtpDevices() async {
    const ps = r'''
$shell = New-Object -ComObject Shell.Application
$computer = $shell.NameSpace(17)
$out = @()
foreach ($item in $computer.Items()) {
  if ($item.Type -match 'Phone|Portable|MTP' -or ($item.Path -match '^::\{' -and $item.Name -notmatch 'Linux|Network|OneDrive')) {
    $folders = @()
    $sub = $item.GetFolder
    if ($sub) {
      foreach ($storage in $sub.Items()) {
        $sf = $storage.GetFolder
        if ($sf) {
          foreach ($f in $sf.Items()) {
            if ($f.IsFolder -and $f.Name -in @('DCIM','Pictures','Movies','Music','Download','Downloads','Documents')) {
              $folders += "$($storage.Name)\$($f.Name)"
            }
          }
        }
      }
    }
    $out += @{ name = $item.Name; storageFolders = @($folders) }
  }
}
@($out) | ConvertTo-Json -Depth 4 -Compress
''';
    final res = await runPowerShell(ps, timeout: const Duration(seconds: 15));
    try {
      final list = jsonDecode(res.stdout.trim()) as List;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        return MtpDeviceInfo(
          name: (m['name'] ?? '').toString(),
          storageFolders: ((m['storageFolders'] as List?) ?? []).map((x) => x.toString()).toList(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<ActionResult<void>> copyMtpFolder(String deviceName, String subPath, String destDir) async {
    final parts = subPath.split('\\');
    final storageName = parts[0];
    final folderName = parts.length > 1 ? parts[1] : '';
    final target = '$destDir\\${deviceName.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')}_$folderName';
    await Directory(target).create(recursive: true);

    final res = await runPowerShell('''
\$shell = New-Object -ComObject Shell.Application
\$computer = \$shell.NameSpace(17)
\$dev = \$computer.Items() | Where-Object { \$_.Name -eq '${deviceName.replaceAll("'", "''")}' } | Select-Object -First 1
\$storage = \$dev.GetFolder.Items() | Where-Object { \$_.Name -eq '${storageName.replaceAll("'", "''")}' } | Select-Object -First 1
\$src = \$storage.GetFolder.Items() | Where-Object { \$_.Name -eq '${folderName.replaceAll("'", "''")}' } | Select-Object -First 1
\$dst = \$shell.NameSpace('${target.replaceAll("'", "''")}')
\$dst.CopyHere(\$src, 16)
Write-Output "COPIED"
''', timeout: const Duration(minutes: 10));

    final ok = res.code == 0 && res.stdout.contains('COPIED');
    return ActionResult(ok: ok, message: ok ? 'Copied $folderName to $target' : res.stderr.trim());
  }
}
