import 'package:flutter/material.dart';

enum AppCategory {
  social('Social & Messaging', Color(0xFFEC4899)),
  productivity('Productivity & Work', Color(0xFF3B82F6)),
  media('Media & Entertainment', Color(0xFFA855F7)),
  games('Games', Color(0xFFF59E0B)),
  browsers('Browsers & Web', Color(0xFF06B6D4)),
  devTools('Dev & Tools', Color(0xFF10B981)),
  system('System & Utilities', Color(0xFF64748B)),
  other('Other', Color(0xFF8B5CF6));

  final String label;
  final Color color;
  const AppCategory(this.label, this.color);
}

AppCategory categorizeApp(String nameOrPkg, [String hint = '']) {
  final h = '$nameOrPkg $hint'.toLowerCase();
  const rules = <AppCategory, List<String>>{
    AppCategory.social: [
      'whatsapp', 'telegram', 'instagram', 'facebook', 'messenger', 'snapchat',
      'discord', 'slack', 'teams', 'signal', 'viber', 'line', 'wechat', 'twitter',
      'x.com', 'reddit', 'linkedin', 'threads', 'skype', 'zoom', 'meet',
    ],
    AppCategory.browsers: [
      'chrome', 'firefox', 'edge', 'msedge', 'brave', 'opera', 'vivaldi',
      'safari', 'arc', 'tor', 'browser', 'webview', 'duckduckgo',
    ],
    AppCategory.media: [
      'spotify', 'youtube', 'netflix', 'vlc', 'plex', 'primevideo', 'disney',
      'hotstar', 'jio', 'music', 'video', 'player', 'gallery', 'photos',
      'camera', 'podcast', 'twitch', 'tiktok', 'audible', 'kindle', 'obs',
      'adobe', 'photoshop', 'premiere', 'gimp', 'audacity',
    ],
    AppCategory.games: [
      'steam', 'epicgames', 'riot', 'valorant', 'minecraft', 'roblox', 'pubg',
      'bgmi', 'freefire', 'cod', 'callofduty', 'genshin', 'clash', 'chess',
      'game', 'xbox', 'playstation', 'nvidia', 'geforce', 'ea', 'ubisoft',
    ],
    AppCategory.devTools: [
      'vscode', 'code', 'git', 'node', 'python', 'docker', 'postman',
      'jetbrains', 'intellij', 'pycharm', 'android', 'studio', 'terminal',
      'powershell', 'wsl', 'adb', 'sdk', 'jdk', 'dotnet', 'rust', 'go',
      'notepad++', 'sublime', 'cursor', 'antigravity', 'vim', 'neovim',
      'wireshark', 'fiddler', 'github', 'termux', 'flutter',
    ],
    AppCategory.productivity: [
      'office', 'word', 'excel', 'powerpoint', 'outlook', 'onenote', 'notion',
      'obsidian', 'evernote', 'todo', 'calendar', 'docs', 'sheets', 'slides',
      'drive', 'dropbox', 'onedrive', 'acrobat', 'pdf', '7zip', 'winrar',
      'calculator', 'clock', 'notes', 'files', 'explorer', 'keep', 'trello',
    ],
    AppCategory.system: [
      'com.android.', 'com.google.android.gms', 'systemui', 'settings',
      'launcher', 'packageinstaller', 'security', 'defender', 'windows',
      'microsoft.vclibs', 'microsoft.net', 'runtime', 'redistributable',
      'driver', 'realtek', 'intel', 'amd', 'bluetooth', 'wifi', 'update',
      'antivirus', 'cleaner', 'battery', 'keyboard', 'inputmethod', 'gboard',
    ],
  };

  for (final entry in rules.entries) {
    if (entry.value.any((kw) => h.contains(kw))) return entry.key;
  }
  return AppCategory.other;
}

String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var val = bytes.toDouble();
  var idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx++;
  }
  return '${val >= 100 ? val.round() : val.toStringAsFixed(1)} ${units[idx]}';
}

String formatDurationMs(int ms) {
  if (ms < 1000) return '—';
  final totalSec = ms ~/ 1000;
  final h = totalSec ~/ 3600;
  final m = (totalSec % 3600) ~/ 60;
  final s = totalSec % 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m ${s}s';
  return '${s}s';
}

class ActionResult<T> {
  final bool ok;
  final String message;
  final T? data;
  const ActionResult({required this.ok, required this.message, this.data});
}

class AndroidDevice {
  final String id;
  final String state;
  final String model;
  final String manufacturer;
  final String androidVersion;
  final int? batteryLevel;
  final int? storageTotalBytes;
  final int? storageUsedBytes;
  final int? ramTotalBytes;
  final int? ramUsedBytes;
  final bool isWireless;

  const AndroidDevice({
    required this.id,
    required this.state,
    required this.model,
    required this.manufacturer,
    required this.androidVersion,
    this.batteryLevel,
    this.storageTotalBytes,
    this.storageUsedBytes,
    this.ramTotalBytes,
    this.ramUsedBytes,
    required this.isWireless,
  });
}

class AndroidAppInfo {
  final String packageName;
  final String label;
  final AppCategory category;
  final bool isSystem;
  final bool isEnabled;
  final int totalTimeForegroundMs;
  final int launchCount;
  final double memoryMb;
  final int storageBytes;
  final String? apkPath;

  const AndroidAppInfo({
    required this.packageName,
    required this.label,
    required this.category,
    required this.isSystem,
    required this.isEnabled,
    required this.totalTimeForegroundMs,
    required this.launchCount,
    required this.memoryMb,
    this.storageBytes = 0,
    this.apkPath,
  });
}

enum AndroidMediaCategory {
  images('Images'),
  videos('Videos'),
  audio('Audio'),
  documents('Documents'),
  downloads('Downloads'),
  apks('APKs');

  final String label;
  const AndroidMediaCategory(this.label);
}

class AndroidMediaItem {
  final String path;
  final String name;
  final AndroidMediaCategory category;
  final int sizeBytes;
  final int modifiedEpochSec;
  final String ext;

  const AndroidMediaItem({
    required this.path,
    required this.name,
    required this.category,
    required this.sizeBytes,
    required this.modifiedEpochSec,
    required this.ext,
  });
}

class WindowsDriveInfo {
  final String letter;
  final String label;
  final int totalBytes;
  final int freeBytes;

  const WindowsDriveInfo({
    required this.letter,
    required this.label,
    required this.totalBytes,
    required this.freeBytes,
  });
}

class WindowsSystemOverview {
  final String hostname;
  final String osName;
  final double uptimeHours;
  final double totalMemoryGb;
  final double freeMemoryGb;
  final List<WindowsDriveInfo> drives;

  const WindowsSystemOverview({
    required this.hostname,
    required this.osName,
    required this.uptimeHours,
    required this.totalMemoryGb,
    required this.freeMemoryGb,
    required this.drives,
  });
}

class WindowsProcessUsage {
  final String name;
  final AppCategory category;
  final int processCount;
  final double memoryMb;
  final double cpuSeconds;

  const WindowsProcessUsage({
    required this.name,
    required this.category,
    required this.processCount,
    required this.memoryMb,
    required this.cpuSeconds,
  });
}

class WindowsAppInfo {
  final String id;
  final String name;
  final String version;
  final String publisher;
  final AppCategory category;
  final String? uninstallString;
  final String? quietUninstallString;
  final bool isRunning;
  final double memoryMb;

  const WindowsAppInfo({
    required this.id,
    required this.name,
    required this.version,
    required this.publisher,
    required this.category,
    this.uninstallString,
    this.quietUninstallString,
    required this.isRunning,
    required this.memoryMb,
  });
}

class WingetSearchResult {
  final String name;
  final String id;
  final String version;
  const WingetSearchResult({required this.name, required this.id, required this.version});
}

class WindowsStartupItem {
  final String name;
  final String command;
  final bool enabled;
  const WindowsStartupItem({required this.name, required this.command, required this.enabled});
}

class CacheTarget {
  final String id;
  final String name;
  final String description;
  final String path;
  final int sizeBytes;
  final int fileCount;

  const CacheTarget({
    required this.id,
    required this.name,
    required this.description,
    required this.path,
    required this.sizeBytes,
    required this.fileCount,
  });
}

class DirectTransferFile {
  final String id;
  final String name;
  final int sizeBytes;
  final String path;
  final DateTime timestamp;

  const DirectTransferFile({
    required this.id,
    required this.name,
    required this.sizeBytes,
    required this.path,
    required this.timestamp,
  });
}

class MtpDeviceInfo {
  final String name;
  final List<String> storageFolders;
  const MtpDeviceInfo({required this.name, required this.storageFolders});
}
