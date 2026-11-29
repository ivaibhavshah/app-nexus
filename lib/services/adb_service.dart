import 'dart:io';
import 'dart:typed_data';
import '../models/app_models.dart';
import '../utils/process_runner.dart';

class AdbService {
  String? _cachedAdbPath;
  HttpServer? _streamServer;

  Future<String> resolveAdbPath() async {
    if (_cachedAdbPath != null) return _cachedAdbPath!;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final localAppData = Platform.environment['LOCALAPPDATA'] ?? '';

    final candidates = [
      '$exeDir\\adb_tools\\adb.exe',
      '${Directory.current.path}\\adb_tools\\adb.exe',
      if (localAppData.isNotEmpty) '$localAppData\\Android\\Sdk\\platform-tools\\adb.exe',
      'C:\\Android\\platform-tools\\adb.exe',
      'adb',
    ];

    for (final c in candidates) {
      if (c == 'adb' || File(c).existsSync()) {
        final check = await runProcess(c, ['version'], timeout: const Duration(seconds: 5));
        if (check.code == 0) {
          _cachedAdbPath = c;
          return c;
        }
      }
    }
    return 'adb';
  }

  Future<ExecOutput> runAdb(List<String> args, {Duration timeout = const Duration(seconds: 30)}) async {
    final adb = await resolveAdbPath();
    return runProcess(adb, args, timeout: timeout);
  }

  Future<({bool available, String version})> getStatus() async {
    final res = await runAdb(['version'], timeout: const Duration(seconds: 5));
    return (
      available: res.code == 0,
      version: res.stdout.split('\n').first.trim().isNotEmpty
          ? res.stdout.split('\n').first.trim()
          : 'Not found',
    );
  }

  Future<List<AndroidDevice>> listDevices() async {
    final res = await runAdb(['devices', '-l'], timeout: const Duration(seconds: 8));
    if (res.code != 0) return [];

    final lines = res.stdout
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('List of devices'));

    final devices = <AndroidDevice>[];
    for (final line in lines) {
      final match = RegExp(r'^(\S+)\s+(device|offline|unauthorized|recovery|sideload)(.*)$')
          .firstMatch(line);
      if (match == null) continue;

      final id = match.group(1)!;
      final state = match.group(2)!;
      final rest = match.group(3) ?? '';
      final modelMatch = RegExp(r'model:(\S+)').firstMatch(rest);
      var model = modelMatch != null ? modelMatch.group(1)!.replaceAll('_', ' ') : id;
      var manufacturer = '';
      var androidVersion = '';
      int? batteryLevel;
      int? storageTotal;
      int? storageUsed;
      int? ramTotal;
      int? ramUsed;

      if (state == 'device') {
        final results = await Future.wait([
          runAdb(['-s', id, 'shell', 'getprop ro.product.manufacturer; getprop ro.product.model; getprop ro.build.version.release'], timeout: const Duration(seconds: 6)),
          runAdb(['-s', id, 'shell', 'dumpsys battery | grep level'], timeout: const Duration(seconds: 6)),
          runAdb(['-s', id, 'shell', 'df -k /data'], timeout: const Duration(seconds: 6)),
          runAdb(['-s', id, 'shell', 'cat /proc/meminfo | head -n 3'], timeout: const Duration(seconds: 6)),
        ]);

        if (results[0].code == 0) {
          final p = results[0].stdout.split(RegExp(r'\r?\n')).map((e) => e.trim()).toList();
          if (p.isNotEmpty && p[0].isNotEmpty) manufacturer = p[0];
          if (p.length > 1 && p[1].isNotEmpty) model = p[1];
          if (p.length > 2 && p[2].isNotEmpty) androidVersion = p[2];
        }

        if (results[1].code == 0) {
          final b = RegExp(r'level:\s*(\d+)').firstMatch(results[1].stdout);
          if (b != null) batteryLevel = int.tryParse(b.group(1)!);
        }

        if (results[2].code == 0) {
          final dfLines = results[2].stdout.trim().split(RegExp(r'\r?\n'));
          final cols = dfLines.last.trim().split(RegExp(r'\s+'));
          if (cols.length >= 4 && int.tryParse(cols[1]) != null && int.tryParse(cols[2]) != null) {
            storageTotal = int.parse(cols[1]) * 1024;
            storageUsed = int.parse(cols[2]) * 1024;
          }
        }

        if (results[3].code == 0) {
          final tM = RegExp(r'MemTotal:\s*(\d+)\s*kB', caseSensitive: false).firstMatch(results[3].stdout);
          final aM = RegExp(r'MemAvailable:\s*(\d+)\s*kB', caseSensitive: false).firstMatch(results[3].stdout);
          if (tM != null) {
            ramTotal = int.parse(tM.group(1)!) * 1024;
            if (aM != null) {
              ramUsed = (ramTotal - int.parse(aM.group(1)!) * 1024).clamp(0, ramTotal);
            }
          }
        }
      }

      devices.add(AndroidDevice(
        id: id,
        state: state,
        model: model,
        manufacturer: manufacturer,
        androidVersion: androidVersion,
        batteryLevel: batteryLevel,
        storageTotalBytes: storageTotal,
        storageUsedBytes: storageUsed,
        ramTotalBytes: ramTotal,
        ramUsedBytes: ramUsed,
        isWireless: id.contains(':'),
      ));
    }

    return devices;
  }

  Future<ActionResult<void>> connectWireless(String ipPort) async {
    final target = ipPort.contains(':') ? ipPort.trim() : '${ipPort.trim()}:5555';
    final res = await runAdb(['connect', target], timeout: const Duration(seconds: 12));
    final out = '${res.stdout} ${res.stderr}'.trim();
    return ActionResult(ok: res.code == 0 && out.toLowerCase().contains('connected to'), message: out);
  }

  Future<ActionResult<void>> enableTcpip(String deviceId) async {
    final res = await runAdb(['-s', deviceId, 'tcpip', '5555'], timeout: const Duration(seconds: 10));
    final ipRes = await runAdb(['-s', deviceId, 'shell', 'ip route'], timeout: const Duration(seconds: 6));
    final ipMatch = RegExp(r'src\s+(\d+\.\d+\.\d+\.\d+)').firstMatch(ipRes.stdout);
    final hint = ipMatch != null ? ' Device IP: ${ipMatch.group(1)}:5555' : '';
    return ActionResult(ok: res.code == 0, message: '${res.stdout.trim()}$hint');
  }

  String _humanizePkg(String pkg) {
    const ignore = {'com', 'org', 'net', 'io', 'app', 'android', 'google', 'sec', 'miui'};
    final parts = pkg.split('.');
    final meaningful = parts.where((p) => p.isNotEmpty && !ignore.contains(p.toLowerCase())).toList();
    final raw = meaningful.isNotEmpty ? meaningful.last : parts.last;
    return raw
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  int _parseDurationToMs(String val) {
    final t = val.replaceAll('"', '').trim();
    final direct = int.tryParse(t);
    if (direct != null) return direct;
    if (t.contains(':')) {
      final segs = t.split(':').map((e) => double.tryParse(e) ?? 0).toList();
      if (segs.length == 3) return ((segs[0] * 3600 + segs[1] * 60 + segs[2]) * 1000).round();
      if (segs.length == 2) return ((segs[0] * 60 + segs[1]) * 1000).round();
    }
    return 0;
  }

  Future<List<AndroidAppInfo>> listApps(String deviceId) async {
    final results = await Future.wait([
      runAdb(['-s', deviceId, 'shell', 'pm list packages -f'], timeout: const Duration(seconds: 15)),
      runAdb(['-s', deviceId, 'shell', 'pm list packages -3'], timeout: const Duration(seconds: 10)),
      runAdb(['-s', deviceId, 'shell', 'pm list packages -d'], timeout: const Duration(seconds: 10)),
      runAdb(['-s', deviceId, 'shell', 'dumpsys usagestats'], timeout: const Duration(seconds: 20)),
      runAdb(['-s', deviceId, 'shell', "dumpsys meminfo | sed -n '/Total PSS by process:/,/Total PSS by OOM/p'"], timeout: const Duration(seconds: 15)),
      runAdb(['-s', deviceId, 'shell', 'dumpsys diskstats'], timeout: const Duration(seconds: 10)),
    ]);

    if (results[0].code != 0) return [];

    final thirdParty = results[1].stdout
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceFirst('package:', '').trim())
        .where((l) => l.isNotEmpty)
        .toSet();

    final disabled = results[2].stdout
        .split(RegExp(r'\r?\n'))
        .map((l) => l.replaceFirst('package:', '').trim())
        .where((l) => l.isNotEmpty)
        .toSet();

    final memMap = <String, double>{};
    for (final line in results[4].stdout.split(RegExp(r'\r?\n'))) {
      final m = RegExp(r'([\d,]+)K:\s+([a-zA-Z0-9._:]+)').firstMatch(line);
      if (m == null) continue;
      final kb = int.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0;
      final pkg = m.group(2)!.split(':').first;
      memMap[pkg] = (memMap[pkg] ?? 0) + kb / 1024.0;
    }

    final usageMap = <String, ({int totalMs, int launches})>{};
    for (final line in results[3].stdout.split(RegExp(r'\r?\n'))) {
      final pM = RegExp(r'package=([a-zA-Z0-9._]+)').firstMatch(line);
      if (pM == null) continue;
      final pkg = pM.group(1)!;
      final tM = RegExp(r'totalTime(?:Used)?="?([^"\s]+)"?').firstMatch(line);
      final lM = RegExp(r'appLaunchCount=(\d+)').firstMatch(line);
      final prev = usageMap[pkg] ?? (totalMs: 0, launches: 0);
      final tMs = tM != null ? _parseDurationToMs(tM.group(1)!) : 0;
      final lCnt = lM != null ? (int.tryParse(lM.group(1)!) ?? 0) : 0;
      usageMap[pkg] = (
        totalMs: tMs > prev.totalMs ? tMs : prev.totalMs,
        launches: lCnt > prev.launches ? lCnt : prev.launches,
      );
    }

    final storageMap = _parseDiskStats(results[5].stdout);

    final apps = <AndroidAppInfo>[];
    for (final line in results[0].stdout.split(RegExp(r'\r?\n'))) {
      final clean = line.trim();
      if (!clean.startsWith('package:')) continue;
      final body = clean.substring('package:'.length);
      final eq = body.lastIndexOf('=');
      if (eq == -1) continue;
      final apkPath = body.substring(0, eq);
      final pkg = body.substring(eq + 1).trim();
      if (pkg.isEmpty) continue;

      final label = _humanizePkg(pkg);
      final usage = usageMap[pkg];
      apps.add(AndroidAppInfo(
        packageName: pkg,
        label: label,
        category: categorizeApp(pkg, label),
        isSystem: !thirdParty.contains(pkg),
        isEnabled: !disabled.contains(pkg),
        totalTimeForegroundMs: usage?.totalMs ?? 0,
        launchCount: usage?.launches ?? 0,
        memoryMb: ((memMap[pkg] ?? 0) * 10).round() / 10.0,
        storageBytes: storageMap[pkg] ?? 0,
        apkPath: apkPath,
      ));
    }

    apps.sort((a, b) {
      if (b.totalTimeForegroundMs != a.totalTimeForegroundMs) {
        return b.totalTimeForegroundMs.compareTo(a.totalTimeForegroundMs);
      }
      if (a.isSystem != b.isSystem) return a.isSystem ? 1 : -1;
      return a.label.compareTo(b.label);
    });
    return apps;
  }

  Map<String, int> _parseDiskStats(String stdout) {
    final pkgMatch = RegExp(r'Package Names:\s*\[([^\]]+)\]').firstMatch(stdout);
    final appMatch = RegExp(r'App Sizes:\s*\[([^\]]+)\]').firstMatch(stdout);
    final dataMatch = RegExp(r'App Data Sizes:\s*\[([^\]]+)\]').firstMatch(stdout);
    final cacheMatch = RegExp(r'Cache Sizes:\s*\[([^\]]+)\]').firstMatch(stdout);
    if (pkgMatch == null || appMatch == null) return {};

    final pkgs = pkgMatch
        .group(1)!
        .split(',')
        .map((s) => s.trim().replaceAll('"', ''))
        .toList();
    List<int> parseInts(RegExpMatch? m) {
      if (m == null) return const [];
      return m.group(1)!.split(',').map((s) => int.tryParse(s.trim()) ?? 0).toList();
    }

    final appSizes = parseInts(appMatch);
    final dataSizes = parseInts(dataMatch);
    final cacheSizes = parseInts(cacheMatch);

    final out = <String, int>{};
    for (var i = 0; i < pkgs.length; i++) {
      final pkg = pkgs[i];
      if (pkg.isEmpty) continue;
      final a = i < appSizes.length ? appSizes[i] : 0;
      final d = i < dataSizes.length ? dataSizes[i] : 0;
      final c = i < cacheSizes.length ? cacheSizes[i] : 0;
      out[pkg] = a + d + c;
    }
    return out;
  }

  Future<ActionResult<void>> installApk(String deviceId, String apkPath) async {
    final res = await runAdb(['-s', deviceId, 'install', '-r', '-d', apkPath], timeout: const Duration(minutes: 2));
    final out = '${res.stdout} ${res.stderr}'.trim();
    return ActionResult(ok: res.code == 0 && out.toLowerCase().contains('success'), message: out);
  }

  Future<ActionResult<void>> uninstallApp(String deviceId, String pkg, bool isSystem) async {
    final args = isSystem
        ? ['-s', deviceId, 'shell', 'pm', 'uninstall', '-k', '--user', '0', pkg]
        : ['-s', deviceId, 'uninstall', pkg];
    final res = await runAdb(args);
    final out = '${res.stdout} ${res.stderr}'.trim();
    if (res.code == 0 && out.toLowerCase().contains('success')) {
      return ActionResult(ok: true, message: out);
    }

    if (out.contains('DELETE_FAILED_USER_RESTRICTED') || out.contains('DELETE_FAILED_INTERNAL_ERROR')) {
      final dis = await runAdb(['-s', deviceId, 'shell', 'pm', 'disable-user', '--user', '0', pkg]);
      final disOut = '${dis.stdout} ${dis.stderr}'.trim();
      if (dis.code == 0 && !disOut.contains('Exception') && !disOut.contains('SecurityException')) {
        return ActionResult(ok: true, message: 'OEM restricted uninstall — disabled $pkg instead.');
      }
      return ActionResult(
        ok: false,
        message: 'OEM protected ($pkg). Enable "USB debugging (Security settings)" in Developer Options.',
      );
    }
    return ActionResult(ok: false, message: out.isEmpty ? 'Uninstall failed' : out);
  }

  Future<ActionResult<void>> toggleEnabled(String deviceId, String pkg, bool enable) async {
    final cmd = enable ? 'enable' : 'disable-user --user 0';
    final res = await runAdb(['-s', deviceId, 'shell', 'pm $cmd $pkg']);
    return ActionResult(ok: res.code == 0, message: '${res.stdout} ${res.stderr}'.trim());
  }

  Future<ActionResult<void>> forceStop(String deviceId, String pkg) async {
    final res = await runAdb(['-s', deviceId, 'shell', 'am', 'force-stop', pkg]);
    return ActionResult(ok: res.code == 0, message: res.stderr.trim().isEmpty ? 'Stopped $pkg' : res.stderr.trim());
  }

  Future<ActionResult<void>> trimAllCaches(String deviceId) async {
    final res = await runAdb(['-s', deviceId, 'shell', 'pm', 'trim-caches', '999G']);
    return ActionResult(ok: res.code == 0, message: 'Trimmed all Android app caches.');
  }

  Future<ActionResult<void>> clearAppData(String deviceId, String pkg) async {
    final res = await runAdb(['-s', deviceId, 'shell', 'pm', 'clear', pkg]);
    final out = '${res.stdout} ${res.stderr}'.trim();
    return ActionResult(ok: res.code == 0 && out.toLowerCase().contains('success'), message: out);
  }

  Future<ActionResult<void>> pullFile(String deviceId, String remotePath, String destPath) async {
    final res = await runAdb(['-s', deviceId, 'pull', remotePath, destPath], timeout: const Duration(minutes: 3));
    return ActionResult(ok: res.code == 0, message: '${res.stdout} ${res.stderr}'.trim());
  }

  Future<ActionResult<void>> pushFile(String deviceId, String localPath, [String remoteDir = '/sdcard/Download/']) async {
    final res = await runAdb(['-s', deviceId, 'push', localPath, remoteDir], timeout: const Duration(minutes: 3));
    return ActionResult(ok: res.code == 0, message: '${res.stdout} ${res.stderr}'.trim());
  }

  Future<ActionResult<void>> pushMultipleToPhone(
    String deviceId,
    List<String> localPaths, {
    String remoteDir = '/sdcard/Download/',
    void Function(int done, int total, String currentFile)? onProgress,
  }) async {
    var succeeded = 0;
    var failed = 0;
    var completed = 0;
    const concurrency = 4;

    for (var i = 0; i < localPaths.length; i += concurrency) {
      final batch = localPaths.sublist(i, (i + concurrency).clamp(0, localPaths.length));
      await Future.wait(batch.map((localPath) async {
        final name = localPath.split(RegExp(r'[/\\]')).last;
        final res = await runAdb(['-s', deviceId, 'push', localPath, remoteDir], timeout: const Duration(minutes: 5));
        if (res.code == 0) {
          succeeded++;
        } else {
          failed++;
        }
        completed++;
        onProgress?.call(completed, localPaths.length, name);
      }));
    }

    return ActionResult(
      ok: succeeded > 0,
      message: 'Sent $succeeded file(s) to $remoteDir${failed > 0 ? ' ($failed failed)' : ''}.',
    );
  }

  Future<ActionResult<void>> pushFolderToPhone(
    String deviceId,
    String localFolderPath, {
    String remoteBaseDir = '/sdcard/Download',
    void Function(int done, int total, String currentFile)? onProgress,
  }) async {
    final dir = Directory(localFolderPath);
    if (!await dir.exists()) {
      return const ActionResult(ok: false, message: 'Selected folder does not exist.');
    }
    final folderName = localFolderPath.split(RegExp(r'[/\\]')).where((e) => e.isNotEmpty).last;
    final files = <File>[];
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) files.add(entity);
    }
    if (files.isEmpty) {
      return const ActionResult(ok: false, message: 'Selected folder is empty.');
    }

    var succeeded = 0;
    var failed = 0;
    var completed = 0;
    const concurrency = 4;

    for (var i = 0; i < files.length; i += concurrency) {
      final batch = files.sublist(i, (i + concurrency).clamp(0, files.length));
      await Future.wait(batch.map((f) async {
        final rel = f.path.substring(dir.path.length).replaceAll('\\', '/').replaceFirst(RegExp(r'^/'), '');
        final remoteDest = '$remoteBaseDir/$folderName/$rel';
        final remoteParent = remoteDest.substring(0, remoteDest.lastIndexOf('/'));
        await runAdb(['-s', deviceId, 'shell', 'mkdir -p "$remoteParent"']);
        final res = await runAdb(['-s', deviceId, 'push', f.path, remoteDest], timeout: const Duration(minutes: 5));
        if (res.code == 0) {
          succeeded++;
        } else {
          failed++;
        }
        completed++;
        onProgress?.call(completed, files.length, rel);
      }));
    }

    return ActionResult(
      ok: succeeded > 0,
      message: 'Sent folder "$folderName" ($succeeded/${files.length} files) to $remoteBaseDir/$folderName${failed > 0 ? ' ($failed failed)' : ''}.',
    );
  }

  Future<ActionResult<void>> deleteFile(String deviceId, String remotePath) async {
    final safe = remotePath.replaceAll('"', '\\"');
    final res = await runAdb(['-s', deviceId, 'shell', 'rm -f "$safe"']);
    return ActionResult(ok: res.code == 0, message: res.code == 0 ? 'Deleted ${remotePath.split('/').last}' : res.stderr.trim());
  }

  Future<ActionResult<void>> captureScreenshot(String deviceId, String destPath) async {
    final adb = await resolveAdbPath();
    final p = await Process.run(adb, ['-s', deviceId, 'exec-out', 'screencap', '-p'], stdoutEncoding: null);
    if (p.exitCode == 0 && p.stdout is List<int> && (p.stdout as List<int>).isNotEmpty) {
      await File(destPath).writeAsBytes(p.stdout as List<int>);
      return ActionResult(ok: true, message: 'Screenshot saved to $destPath');
    }
    return const ActionResult(ok: false, message: 'Failed to capture screenshot');
  }

  Future<ActionResult<void>> powerAction(String deviceId, String action) async {
    final args = switch (action) {
      'wake' => ['-s', deviceId, 'shell', 'input', 'keyevent', 'KEYCODE_WAKEUP'],
      'sleep' => ['-s', deviceId, 'shell', 'input', 'keyevent', 'KEYCODE_SLEEP'],
      'reboot' => ['-s', deviceId, 'reboot'],
      'recovery' => ['-s', deviceId, 'reboot', 'recovery'],
      'bootloader' => ['-s', deviceId, 'reboot', 'bootloader'],
      _ => ['-s', deviceId, 'reboot'],
    };
    final res = await runAdb(args);
    return ActionResult(ok: res.code == 0, message: res.stderr.trim().isEmpty ? 'Executed $action' : res.stderr.trim());
  }

  static const _imgExts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp'};
  static const _vidExts = {'mp4', 'mkv', 'mov', 'avi', 'webm', '3gp', 'm4v'};
  static const _audExts = {'mp3', 'm4a', 'aac', 'flac', 'wav', 'ogg', 'opus'};
  static const _docExts = {'pdf', 'doc', 'docx', 'txt', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'zip', 'rar'};

  AndroidMediaCategory _classifyMedia(String path, String ext) {
    if (_imgExts.contains(ext)) return AndroidMediaCategory.images;
    if (_vidExts.contains(ext)) return AndroidMediaCategory.videos;
    if (_audExts.contains(ext)) return AndroidMediaCategory.audio;
    if (ext == 'apk') return AndroidMediaCategory.apks;
    if (_docExts.contains(ext)) return AndroidMediaCategory.documents;
    if (path.toLowerCase().contains('/download/')) return AndroidMediaCategory.downloads;
    return AndroidMediaCategory.documents;
  }

  String _fileTypeFolder(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot != -1 ? fileName.substring(dot + 1).toLowerCase() : '';
    if (_imgExts.contains(ext)) return 'Images';
    if (_vidExts.contains(ext)) return 'Videos';
    if (_audExts.contains(ext)) return 'Audio';
    if (ext == 'apk') return 'APKs';
    if (_docExts.contains(ext)) return 'Documents';
    return 'Other';
  }

  Future<List<AndroidMediaItem>> listMedia(String deviceId) async {
    const dirs =
        '/storage/emulated/0/DCIM /storage/emulated/0/Pictures /storage/emulated/0/Movies /storage/emulated/0/Music /storage/emulated/0/Download /storage/emulated/0/Documents';
    const cmd =
        'for d in $dirs; do [ -d "\$d" ] && find "\$d" -maxdepth 5 -type f ! -name ".*" -exec stat -c "%s|%Y|%n" {} + 2>/dev/null; done';
    final res = await runAdb(['-s', deviceId, 'shell', cmd], timeout: const Duration(seconds: 60));

    final items = _parseStatMediaLines(res.stdout);

    // Fallback to Android MediaStore if find/stat returned nothing (e.g. Samsung FUSE/timeout).
    if (items.isEmpty) {
      final msRes = await runAdb([
        '-s',
        deviceId,
        'shell',
        'content query --uri content://media/external/file --projection _data:_size:date_modified',
      ], timeout: const Duration(seconds: 30));
      items.addAll(_parseMediaStoreLines(msRes.stdout));
    }

    items.sort((a, b) => b.modifiedEpochSec.compareTo(a.modifiedEpochSec));
    return items;
  }

  List<AndroidMediaItem> _parseStatMediaLines(String stdout) {
    final items = <AndroidMediaItem>[];
    for (final line in stdout.split(RegExp(r'\r?\n'))) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final s1 = t.indexOf('|');
      final s2 = t.indexOf('|', s1 + 1);
      if (s1 == -1 || s2 == -1) continue;

      final size = int.tryParse(t.substring(0, s1)) ?? 0;
      final mtime = int.tryParse(t.substring(s1 + 1, s2)) ?? 0;
      final fPath = t.substring(s2 + 1).trim();
      if (fPath.isEmpty || fPath.contains('/.thumbnails/')) continue;

      items.add(_buildMediaItem(fPath, size, mtime));
    }
    return items;
  }

  List<AndroidMediaItem> _parseMediaStoreLines(String stdout) {
    final items = <AndroidMediaItem>[];
    final rowRe = RegExp(r'_data=([^,]+),\s*_size=(\d+|NULL),\s*date_modified=(\d+|NULL)');
    for (final line in stdout.split(RegExp(r'\r?\n'))) {
      final m = rowRe.firstMatch(line);
      if (m == null) continue;
      final fPath = m.group(1)!.trim();
      if (fPath.isEmpty || fPath.contains('/.thumbnails/') || fPath.split('/').last.startsWith('.')) {
        continue;
      }
      final size = int.tryParse(m.group(2) ?? '') ?? 0;
      final mtime = int.tryParse(m.group(3) ?? '') ?? 0;
      items.add(_buildMediaItem(fPath, size, mtime));
    }
    return items;
  }

  AndroidMediaItem _buildMediaItem(String fPath, int size, int mtime) {
    final name = fPath.split('/').last;
    final dot = name.lastIndexOf('.');
    final ext = dot != -1 ? name.substring(dot + 1).toLowerCase() : '';
    return AndroidMediaItem(
      path: fPath,
      name: name,
      category: _classifyMedia(fPath, ext),
      sizeBytes: size,
      modifiedEpochSec: mtime,
      ext: ext,
    );
  }

  Future<Map<String, String>> listVideoThumbnails(String deviceId) async {
    const cmd =
        'content query --uri content://media/external/video/media --projection _id:_data; echo "---THUMBS---"; content query --uri content://media/external/video/thumbnails --projection video_id:_data';
    final res = await runAdb(['-s', deviceId, 'shell', cmd], timeout: const Duration(seconds: 15));
    if (res.stdout.trim().isEmpty) return {};

    final parts = res.stdout.split('---THUMBS---');
    if (parts.length < 2) return {};

    final idToVideo = <String, String>{};
    final mediaRe = RegExp(r'_id=(\d+),\s*_data=([^\r\n]+)');
    for (final m in mediaRe.allMatches(parts[0])) {
      idToVideo[m.group(1)!] = m.group(2)!.trim();
    }

    final videoToThumb = <String, String>{};
    final thumbRe = RegExp(r'video_id=(\d+),\s*_data=([^\r\n]+)');
    for (final m in thumbRe.allMatches(parts[1])) {
      final vidPath = idToVideo[m.group(1)!];
      final thumbPath = m.group(2)!.trim();
      if (vidPath != null && thumbPath.isNotEmpty && thumbPath != 'NULL') {
        videoToThumb[vidPath] = thumbPath;
      }
    }
    return videoToThumb;
  }

  Future<Uint8List?> previewImageBytes(String deviceId, String remotePath) async {
    final adb = await resolveAdbPath();
    final safe = remotePath.replaceAll('"', '\\"');
    final p = await Process.run(adb, ['-s', deviceId, 'exec-out', 'cat "$safe"'], stdoutEncoding: null);
    if (p.exitCode == 0 && p.stdout is List<int> && (p.stdout as List<int>).isNotEmpty) {
      return Uint8List.fromList(p.stdout as List<int>);
    }
    return null;
  }

  Future<String> startVideoStreamUrl(String deviceId, AndroidMediaItem item) async {
    await _streamServer?.close(force: true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _streamServer = server;
    final adb = await resolveAdbPath();
    final safe = item.path.replaceAll('"', '\\"');
    final total = item.sizeBytes;

    server.listen((HttpRequest req) async {
      try {
        final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
        int start = 0;
        int end = total > 0 ? total - 1 : 0;
        bool isRange = false;

        if (rangeHeader != null && rangeHeader.startsWith('bytes=') && total > 0) {
          isRange = true;
          final parts = rangeHeader.substring(6).split('-');
          start = int.tryParse(parts[0]) ?? 0;
          if (parts.length > 1 && parts[1].isNotEmpty) {
            end = (int.tryParse(parts[1]) ?? end).clamp(start, total - 1);
          }
        }

        final mime = switch (item.ext) {
          'webm' => 'video/webm',
          'mkv' => 'video/x-matroska',
          'mov' => 'video/quicktime',
          'avi' => 'video/x-msvideo',
          _ => 'video/mp4',
        };

        req.response.headers.set(HttpHeaders.contentTypeHeader, mime);
        req.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
        if (total > 0) {
          final len = end - start + 1;
          req.response.headers.contentLength = len;
          if (isRange) {
            req.response.statusCode = HttpStatus.partialContent;
            req.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$total');
          }
        }

        if (req.method == 'HEAD') {
          await req.response.close();
          return;
        }

        final remoteCmd = start > 0 ? 'tail -c +${start + 1} "$safe"' : 'cat "$safe"';
        final proc = await Process.start(adb, ['-s', deviceId, 'exec-out', remoteCmd]);
        final maxBytes = total > 0 ? (end - start + 1) : -1;
        int sent = 0;
        try {
          await for (final chunk in proc.stdout) {
            if (maxBytes >= 0 && sent + chunk.length > maxBytes) {
              final remain = maxBytes - sent;
              if (remain > 0) req.response.add(chunk.sublist(0, remain));
              break;
            }
            req.response.add(chunk);
            sent += chunk.length;
          }
          await req.response.flush();
        } catch (_) {
          // Client closed connection early (e.g. seek/stop).
        } finally {
          proc.kill();
          try {
            await req.response.close();
          } catch (_) {}
        }
      } catch (_) {
        try {
          await req.response.close();
        } catch (_) {}
      }
    });

    final encodedName = Uri.encodeComponent(item.name);
    return 'http://127.0.0.1:${server.port}/$encodedName';
  }

  Future<String> _uniqueDestPath(String baseDir, String fileName) async {
    final folder = Directory('$baseDir\\${_fileTypeFolder(fileName)}');
    await folder.create(recursive: true);

    final dot = fileName.lastIndexOf('.');
    final stem = dot != -1 ? fileName.substring(0, dot) : fileName;
    final ext = dot != -1 ? fileName.substring(dot) : '';

    var candidate = '${folder.path}\\$fileName';
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = '${folder.path}\\${stem}_$counter$ext';
      counter++;
    }
    return candidate;
  }

  Future<ActionResult<void>> transferMultiple(
    String deviceId,
    List<String> remotePaths,
    String destFolder, {
    bool moveFiles = false,
    void Function(int done, int total, String currentFile)? onProgress,
  }) async {
    await Directory(destFolder).create(recursive: true);
    var succeeded = 0;
    var failed = 0;
    var completed = 0;
    const concurrency = 4;

    for (var i = 0; i < remotePaths.length; i += concurrency) {
      final batch = remotePaths.sublist(i, (i + concurrency).clamp(0, remotePaths.length));
      await Future.wait(batch.map((remotePath) async {
        final name = remotePath.split('/').last;
        final localDest = await _uniqueDestPath(destFolder, name);
        final res = await runAdb(['-s', deviceId, 'pull', remotePath, localDest], timeout: const Duration(minutes: 3));
        final ok = res.code == 0 || (await File(localDest).exists() && await File(localDest).length() > 0);
        if (ok) {
          succeeded++;
          if (moveFiles) {
            final safe = remotePath.replaceAll('"', '\\"');
            await runAdb(['-s', deviceId, 'shell', 'rm -f "$safe"']);
          }
        } else {
          failed++;
        }
        completed++;
        onProgress?.call(completed, remotePaths.length, name);
      }));
    }

    if (succeeded > 0) {
      Process.start('explorer.exe', [destFolder], mode: ProcessStartMode.detached);
    }

    return ActionResult(
      ok: succeeded > 0,
      message: '${moveFiles ? 'Moved' : 'Saved'} $succeeded file(s) by file type to $destFolder${failed > 0 ? ' ($failed failed)' : ''}.',
    );
  }

  Future<ActionResult<void>> backupAllToPc(
    String deviceId,
    String destFolder, {
    bool moveFiles = false,
    void Function(int done, int total, String currentFile)? onProgress,
  }) async {
    final items = await listMedia(deviceId);
    if (items.isEmpty) {
      return const ActionResult(ok: false, message: 'No media or document files found on phone.');
    }
    final stamp = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-').substring(0, 19);
    final targetRoot = '$destFolder\\PhoneBackup_$stamp';
    return transferMultiple(
      deviceId,
      items.map((e) => e.path).toList(),
      targetRoot,
      moveFiles: moveFiles,
      onProgress: onProgress,
    );
  }

  Future<ActionResult<List<String>>> deleteMultiple(
    String deviceId,
    List<String> remotePaths, {
    void Function(int done, int total, String currentFile)? onProgress,
  }) async {
    final deletedPaths = <String>[];
    for (var i = 0; i < remotePaths.length; i++) {
      final p = remotePaths[i];
      final name = p.split('/').last;
      onProgress?.call(i, remotePaths.length, name);
      final res = await deleteFile(deviceId, p);
      if (res.ok) deletedPaths.add(p);
      onProgress?.call(i + 1, remotePaths.length, name);
    }
    return ActionResult(
      ok: deletedPaths.isNotEmpty,
      message: 'Deleted ${deletedPaths.length} of ${remotePaths.length} file(s).',
      data: deletedPaths,
    );
  }
}
