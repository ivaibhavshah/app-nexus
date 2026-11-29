import 'dart:convert';
import 'dart:io';
import '../models/app_models.dart';
import '../utils/process_runner.dart';

class WindowsService {
  Future<WindowsSystemOverview> getSystemOverview() async {
    const ps = r'''
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName Microsoft.VisualBasic
$ci = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
$totalMem = [math]::Round($ci.TotalPhysicalMemory / 1GB, 1)
$freeMem = [math]::Round($ci.AvailablePhysicalMemory / 1GB, 1)
$nt = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$osName = if ($nt.ProductName) {
  $build = [int]$nt.CurrentBuildNumber
  $name = if ($build -ge 22000) { $nt.ProductName -replace 'Windows 10', 'Windows 11' } else { $nt.ProductName }
  if ($nt.DisplayVersion) { "$name ($($nt.DisplayVersion))" } else { $name }
} else {
  [System.Environment]::OSVersion.VersionString
}
$drives = @([System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object {
  @{
    letter = $_.Name.TrimEnd('\')
    label = if ($_.VolumeLabel) { $_.VolumeLabel } else { 'Local Disk' }
    totalBytes = [int64]$_.TotalSize
    freeBytes = [int64]$_.AvailableFreeSpace
  }
})
$uptimeHours = [math]::Round([Environment]::TickCount64 / 3600000.0, 1)
@{
  hostname = $env:COMPUTERNAME
  osName = $osName
  uptimeHours = $uptimeHours
  totalMemoryGb = $totalMem
  freeMemoryGb = $freeMem
  drives = @($drives)
} | ConvertTo-Json -Depth 4 -Compress
''';
    final res = await runPowerShell(ps, timeout: const Duration(seconds: 20));
    try {
      final map = jsonDecode(res.stdout.trim()) as Map<String, dynamic>;
      final drivesRaw = (map['drives'] as List?) ?? [];
      return WindowsSystemOverview(
        hostname: (map['hostname'] ?? Platform.localHostname).toString(),
        osName: (map['osName'] ?? 'Windows').toString(),
        uptimeHours: ((map['uptimeHours'] ?? 0) as num).toDouble(),
        totalMemoryGb: ((map['totalMemoryGb'] ?? 0) as num).toDouble(),
        freeMemoryGb: ((map['freeMemoryGb'] ?? 0) as num).toDouble(),
        drives: drivesRaw.map((d) {
          final dm = d as Map<String, dynamic>;
          return WindowsDriveInfo(
            letter: (dm['letter'] ?? '').toString(),
            label: (dm['label'] ?? 'Local Disk').toString(),
            totalBytes: ((dm['totalBytes'] ?? 0) as num).toInt(),
            freeBytes: ((dm['freeBytes'] ?? 0) as num).toInt(),
          );
        }).toList(),
      );
    } catch (_) {
      return WindowsSystemOverview(
        hostname: Platform.localHostname,
        osName: 'Windows',
        uptimeHours: 0,
        totalMemoryGb: 0,
        freeMemoryGb: 0,
        drives: const [],
      );
    }
  }

  Future<List<WindowsProcessUsage>> listProcessUsage() async {
    const ps = r'''
$procs = Get-Process | Group-Object -Property ProcessName | ForEach-Object {
  $mem = ($_.Group | Measure-Object -Property WorkingSet64 -Sum).Sum
  $cpu = ($_.Group | Measure-Object -Property CPU -Sum).Sum
  @{
    name = $_.Name
    processCount = $_.Count
    memoryMb = [math]::Round($mem / 1MB, 1)
    cpuSeconds = [math]::Round($(if ($cpu) { $cpu } else { 0 }), 1)
  }
} | Sort-Object -Property memoryMb -Descending
@($procs) | ConvertTo-Json -Depth 3 -Compress
''';
    final res = await runPowerShell(ps, timeout: const Duration(seconds: 15));
    try {
      final list = jsonDecode(res.stdout.trim()) as List;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        final name = (m['name'] ?? '').toString();
        return WindowsProcessUsage(
          name: name,
          category: categorizeApp(name),
          processCount: ((m['processCount'] ?? 1) as num).toInt(),
          memoryMb: ((m['memoryMb'] ?? 0) as num).toDouble(),
          cpuSeconds: ((m['cpuSeconds'] ?? 0) as num).toDouble(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<ActionResult<void>> killProcess(String name) async {
    final safe = name.replaceAll(RegExp(r"['`$]"), '');
    final res = await runPowerShell("Stop-Process -Name '$safe' -Force -ErrorAction Stop");
    return ActionResult(
      ok: res.code == 0,
      message: res.code == 0 ? 'Stopped $safe' : res.stderr.trim(),
    );
  }

  Future<List<WindowsAppInfo>> listInstalledApps() async {
    const ps = r'''
$paths = @(
  'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
  'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$apps = Get-ItemProperty $paths -ErrorAction SilentlyContinue | Where-Object {
  $_.DisplayName -and $_.SystemComponent -ne 1
} | ForEach-Object {
  @{
    id = $_.PSChildName
    name = $_.DisplayName
    version = if ($_.DisplayVersion) { $_.DisplayVersion } else { '' }
    publisher = if ($_.Publisher) { $_.Publisher } else { '' }
    uninstallString = if ($_.UninstallString) { $_.UninstallString } else { '' }
    quietUninstallString = if ($_.QuietUninstallString) { $_.QuietUninstallString } else { '' }
  }
} | Sort-Object -Property name -Unique
@($apps) | ConvertTo-Json -Depth 3 -Compress
''';
    final results = await Future.wait([
      runPowerShell(ps, timeout: const Duration(seconds: 20)),
      listProcessUsage(),
    ]);

    final procs = results[1] as List<WindowsProcessUsage>;
    try {
      final raw = jsonDecode((results[0] as ExecOutput).stdout.trim()) as List;
      return raw.map((e) {
        final m = e as Map<String, dynamic>;
        final name = (m['name'] ?? '').toString();
        final pub = (m['publisher'] ?? '').toString();
        final lower = name.toLowerCase();
        final matched = procs.where((p) =>
            lower.contains(p.name.toLowerCase()) ||
            p.name.toLowerCase().contains(lower.split(' ').first));
        final memMb = matched.fold<double>(0, (s, p) => s + p.memoryMb);

        return WindowsAppInfo(
          id: (m['id'] ?? '').toString(),
          name: name,
          version: (m['version'] ?? '').toString(),
          publisher: pub,
          category: categorizeApp(name, pub),
          uninstallString: (m['uninstallString'] as String?)?.isNotEmpty == true ? m['uninstallString'] as String : null,
          quietUninstallString: (m['quietUninstallString'] as String?)?.isNotEmpty == true ? m['quietUninstallString'] as String : null,
          isRunning: matched.isNotEmpty,
          memoryMb: (memMb * 10).round() / 10.0,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<WingetSearchResult>> searchWinget(String query) async {
    if (query.trim().isEmpty) return [];
    final res = await runProcess(
      'winget',
      ['search', query.trim(), '--accept-source-agreements', '-n', '20'],
      timeout: const Duration(seconds: 25),
    );
    final lines = res.stdout.split(RegExp(r'\r?\n'));
    final sep = lines.indexWhere((l) => RegExp(r'^-{5,}').hasMatch(l.trim()));
    if (sep == -1) return [];

    final out = <WingetSearchResult>[];
    for (var i = sep + 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cols = line.split(RegExp(r'\s{2,}'));
      if (cols.length >= 3) {
        out.add(WingetSearchResult(name: cols[0], id: cols[1], version: cols[2]));
      }
    }
    return out;
  }

  Future<ActionResult<void>> installWinget(String id) async {
    final res = await runProcess(
      'winget',
      ['install', '--id', id.trim(), '-e', '--accept-package-agreements', '--accept-source-agreements'],
      timeout: const Duration(minutes: 3),
    );
    final out = '${res.stdout}\n${res.stderr}'.trim();
    return ActionResult(
      ok: res.code == 0 || out.toLowerCase().contains('successfully installed'),
      message: out,
    );
  }

  Future<ActionResult<void>> uninstallApp(WindowsAppInfo app) async {
    final wg = await runProcess(
      'winget',
      ['uninstall', '--name', app.name, '--silent', '--accept-source-agreements'],
      timeout: const Duration(minutes: 1),
    );
    if (wg.code == 0) {
      return ActionResult(ok: true, message: 'Uninstalled ${app.name}');
    }
    final cmd = app.quietUninstallString ?? app.uninstallString;
    if (cmd == null || cmd.isEmpty) {
      return ActionResult(ok: false, message: wg.stderr.trim().isEmpty ? 'No uninstaller found' : wg.stderr.trim());
    }
    final res = await runProcess('cmd.exe', ['/c', cmd], timeout: const Duration(minutes: 2));
    return ActionResult(ok: res.code == 0, message: res.code == 0 ? 'Uninstalled ${app.name}' : res.stderr.trim());
  }

  Future<List<WindowsStartupItem>> listStartupItems() async {
    const ps = r'''
$runPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$approvedPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
$items = @()
if (Test-Path $runPath) {
  $props = Get-ItemProperty $runPath
  $approved = if (Test-Path $approvedPath) { Get-ItemProperty $approvedPath } else { $null }
  $props.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' } | ForEach-Object {
    $name = $_.Name
    $enabled = $true
    if ($approved -and $approved.PSObject.Properties[$name]) {
      $bytes = $approved.$name
      if ($bytes -is [byte[]] -and $bytes.Length -ge 1 -and $bytes[0] -eq 3) {
        $enabled = $false
      }
    }
    $items += @{ name = $name; command = [string]$_.Value; enabled = $enabled }
  }
}
@($items) | ConvertTo-Json -Depth 3 -Compress
''';
    final res = await runPowerShell(ps);
    try {
      final list = jsonDecode(res.stdout.trim()) as List;
      return list
          .map((e) {
            final m = e as Map<String, dynamic>;
            return WindowsStartupItem(
              name: (m['name'] ?? '').toString(),
              command: (m['command'] ?? '').toString(),
              enabled: m['enabled'] == true,
            );
          })
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<ActionResult<void>> toggleStartup(String name, bool enable) async {
    final safe = name.replaceAll(RegExp(r"['`$]"), '');
    final b = enable ? 2 : 3;
    final res = await runPowerShell('''
\$approvedPath = 'HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\StartupApproved\\Run'
if (-not (Test-Path \$approvedPath)) { New-Item -Path \$approvedPath -Force | Out-Null }
\$bytes = [byte[]]($b,0,0,0,0,0,0,0,0,0,0,0)
Set-ItemProperty -Path \$approvedPath -Name '$safe' -Value \$bytes -Type Binary
''');
    return ActionResult(
      ok: res.code == 0,
      message: res.code == 0 ? '${enable ? 'Enabled' : 'Disabled'} $safe' : res.stderr.trim(),
    );
  }

  List<({String id, String name, String desc, String path})> _cacheDefs() {
    final local = Platform.environment['LOCALAPPDATA'] ?? '';
    final temp = Platform.environment['TEMP'] ?? Directory.systemTemp.path;
    final win = Platform.environment['WINDIR'] ?? 'C:\\Windows';
    return [
      (id: 'user-temp', name: 'User Temp Files', desc: 'Temporary files created by apps and installers.', path: temp),
      (id: 'win-temp', name: 'Windows System Temp', desc: 'System-level temporary files in C:\\Windows\\Temp.', path: '$win\\Temp'),
      (id: 'chrome-cache', name: 'Google Chrome Cache', desc: 'Cached web assets for Chrome.', path: '$local\\Google\\Chrome\\User Data\\Default\\Cache'),
      (id: 'edge-cache', name: 'Microsoft Edge Cache', desc: 'Cached web assets for Edge.', path: '$local\\Microsoft\\Edge\\User Data\\Default\\Cache'),
      (id: 'brave-cache', name: 'Brave Browser Cache', desc: 'Cached web assets for Brave.', path: '$local\\BraveSoftware\\Brave-Browser\\User Data\\Default\\Cache'),
      (id: 'thumb-cache', name: 'Explorer Thumbnails', desc: 'Windows Explorer thumbnail cache databases.', path: '$local\\Microsoft\\Windows\\Explorer'),
      (id: 'npm-cache', name: 'npm Package Cache', desc: 'Cached Node.js packages.', path: '$local\\npm-cache'),
    ];
  }

  Future<List<CacheTarget>> scanCaches() async {
    final defs = _cacheDefs();
    return Future.wait(defs.map((d) async {
      var size = 0;
      var count = 0;
      final dir = Directory(d.path);
      if (await dir.exists()) {
        try {
          await for (final entity in dir.list(recursive: true, followLinks: false)) {
            if (entity is File) {
              if (d.id == 'thumb-cache' && !entity.path.toLowerCase().contains('thumbcache')) continue;
              try {
                size += await entity.length();
                count++;
              } catch (_) {}
            }
          }
        } catch (_) {}
      }
      return CacheTarget(
        id: d.id,
        name: d.name,
        description: d.desc,
        path: d.path,
        sizeBytes: size,
        fileCount: count,
      );
    }));
  }

  Future<({int freedBytes, int removedFiles})> cleanCaches(List<String> ids) async {
    var freed = 0;
    var removed = 0;
    for (final d in _cacheDefs().where((e) => ids.contains(e.id))) {
      final dir = Directory(d.path);
      if (!await dir.exists()) continue;
      try {
        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            if (d.id == 'thumb-cache' && !entity.path.toLowerCase().contains('thumbcache')) continue;
            try {
              final len = await entity.length();
              await entity.delete();
              freed += len;
              removed++;
            } catch (_) {}
          }
        }
      } catch (_) {}
    }
    return (freedBytes: freed, removedFiles: removed);
  }
}
