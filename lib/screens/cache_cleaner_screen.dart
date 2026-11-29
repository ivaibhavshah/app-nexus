import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/adb_service.dart';
import '../services/windows_service.dart';

class CacheCleanerScreen extends StatefulWidget {
  final AndroidDevice? device;
  final AdbService adb;
  final WindowsService win;
  final void Function(String msg, {bool error}) onToast;

  const CacheCleanerScreen({
    super.key,
    required this.device,
    required this.adb,
    required this.win,
    required this.onToast,
  });

  @override
  State<CacheCleanerScreen> createState() => _CacheCleanerScreenState();
}

class _CacheCleanerScreenState extends State<CacheCleanerScreen> {
  List<CacheTarget> _targets = [];
  final Set<String> _selected = {};
  bool _scanning = false;
  bool _cleaning = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final list = await widget.win.scanCaches();
    if (mounted) {
      setState(() {
        _targets = list;
        _selected.clear();
        _selected.addAll(list.where((t) => t.sizeBytes > 0).map((t) => t.id));
        _scanning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalBytes = _targets.where((t) => _selected.contains(t.id)).fold<int>(0, (s, t) => s + t.sizeBytes);
    final dev = widget.device;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Cache Cleaner & Device Utilities', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(onPressed: _scanning ? null : _scan, icon: const Icon(Icons.refresh, size: 15), label: const Text('Re-scan')),
                  FilledButton.icon(
                    onPressed: _cleaning || _selected.isEmpty
                        ? null
                        : () async {
                            setState(() => _cleaning = true);
                            final res = await widget.win.cleanCaches(_selected.toList());
                            setState(() => _cleaning = false);
                            widget.onToast('Cleaned ${res.removedFiles} files (${formatBytes(res.freedBytes)} freed).');
                            _scan();
                          },
                    icon: const Icon(Icons.delete_sweep, size: 16),
                    label: Text('Clean Selected (${formatBytes(totalBytes)})'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Card(
              child: ListView.separated(
                itemCount: _targets.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final t = _targets[i];
                  return CheckboxListTile(
                    value: _selected.contains(t.id),
                    onChanged: (_) => setState(() => _selected.contains(t.id) ? _selected.remove(t.id) : _selected.add(t.id)),
                    title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${t.description} (${t.fileCount} files)', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    secondary: Text(formatBytes(t.sizeBytes), style: const TextStyle(color: Color(0xFF22D3EE), fontWeight: FontWeight.bold)),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (dev != null && dev.state == 'device')
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () async {
                        final res = await widget.adb.trimAllCaches(dev.id);
                        widget.onToast(res.message, error: !res.ok);
                      },
                      child: const Text('Trim All Android Caches'),
                    ),
                    OutlinedButton(onPressed: () => widget.adb.powerAction(dev.id, 'wake'), child: const Text('Wake Screen')),
                    OutlinedButton(onPressed: () => widget.adb.powerAction(dev.id, 'sleep'), child: const Text('Sleep Screen')),
                    OutlinedButton(onPressed: () => widget.adb.powerAction(dev.id, 'reboot'), child: const Text('Reboot Phone')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
