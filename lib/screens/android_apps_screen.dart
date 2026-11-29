import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/adb_service.dart';
import '../utils/process_runner.dart';
import '../widgets/nexus_ui.dart';

class AndroidAppsScreen extends StatefulWidget {
  final AndroidDevice? device;
  final AdbService adb;
  final void Function(String msg, {bool error}) onToast;

  const AndroidAppsScreen({
    super.key,
    required this.device,
    required this.adb,
    required this.onToast,
  });

  @override
  State<AndroidAppsScreen> createState() => _AndroidAppsScreenState();
}

class _AndroidAppsScreenState extends State<AndroidAppsScreen> {
  List<AndroidAppInfo> _apps = [];
  bool _loading = false;
  String? _busyPkg;
  String _search = '';
  String _scope = 'user';
  String _sortBy = 'usage';
  AppCategory? _selectedCat;

  @override
  void initState() {
    super.initState();
    _loadApps();
  }

  @override
  void didUpdateWidget(covariant AndroidAppsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device?.id != widget.device?.id || oldWidget.device?.state != widget.device?.state) {
      _loadApps();
    }
  }

  Future<void> _loadApps() async {
    final dev = widget.device;
    if (dev == null || dev.state != 'device') {
      setState(() => _apps = []);
      return;
    }
    setState(() => _loading = true);
    final list = await widget.adb.listApps(dev.id);
    if (mounted) {
      setState(() {
        _apps = list;
        _loading = false;
      });
    }
  }

  Future<void> _installApk() async {
    final dev = widget.device;
    if (dev == null) return;
    final apk = await WinDialogs.pickOpenFile(filter: 'Android Package (*.apk)|*.apk');
    if (apk == null) return;
    setState(() => _busyPkg = '__install__');
    final res = await widget.adb.installApk(dev.id, apk);
    setState(() => _busyPkg = null);
    widget.onToast(res.message, error: !res.ok);
    if (res.ok) _loadApps();
  }

  @override
  Widget build(BuildContext context) {
    final dev = widget.device;
    if (dev == null || dev.state != 'device') {
      return const Center(
        child: NexusCard(
          child: Text('Connect an authorized Android phone to manage apps.', style: TextStyle(color: NexusColors.textSecondary)),
        ),
      );
    }

    final scoped = _apps.where((a) {
      if (_scope == 'user' && a.isSystem) return false;
      if (_scope == 'system' && !a.isSystem) return false;
      if (_scope == 'disabled' && a.isEnabled) return false;
      return true;
    }).toList();

    final filtered = scoped.where((a) {
      if (_selectedCat != null && a.category != _selectedCat) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return a.label.toLowerCase().contains(q) || a.packageName.toLowerCase().contains(q);
    }).toList();

    if (_sortBy == 'ram') {
      filtered.sort((a, b) => b.memoryMb.compareTo(a.memoryMb));
    } else if (_sortBy == 'name') {
      filtered.sort((a, b) => a.label.compareTo(b.label));
    } else if (_sortBy == 'storage') {
      filtered.sort((a, b) => b.storageBytes.compareTo(a.storageBytes));
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Android App Usage & Manager', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('${dev.manufacturer} ${dev.model} • ${_apps.length} packages detected',
                      style: const TextStyle(fontSize: 13, color: NexusColors.textSecondary)),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  NexusButton(
                    label: 'Trim All Caches',
                    icon: Icons.auto_awesome,
                    onPressed: () async {
                      final res = await widget.adb.trimAllCaches(dev.id);
                      widget.onToast(res.message, error: !res.ok);
                    },
                  ),
                  NexusButton(label: 'Install APK', icon: Icons.add, primary: true, onPressed: _busyPkg == '__install__' ? null : _installApk),
                  NexusButton(label: 'Refresh', icon: Icons.refresh, onPressed: _loading ? null : _loadApps),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                NexusCatChip(label: 'All (${scoped.length})', active: _selectedCat == null, onTap: () => setState(() => _selectedCat = null)),
                const SizedBox(width: 8),
                ...AppCategory.values.map((cat) {
                  final catApps = scoped.where((a) => a.category == cat).toList();
                  if (catApps.isEmpty) return const SizedBox.shrink();
                  final totalMs = catApps.fold<int>(0, (s, a) => s + a.totalTimeForegroundMs);
                  final totalRam = catApps.fold<double>(0, (s, a) => s + a.memoryMb);
                  final extra = '${totalMs > 1000 ? '• ${formatDurationMs(totalMs)} ' : ''}${totalRam >= 1 ? '• ${totalRam.round()} MB' : ''}';
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: NexusCatChip(
                      label: '${cat.label} (${catApps.length})',
                      dotColor: cat.color,
                      extra: extra.isEmpty ? null : extra,
                      active: _selectedCat == cat,
                      onTap: () => setState(() => _selectedCat = cat),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 17), hintText: 'Search app name or package ID...', isDense: true),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<String>(
                value: _scope,
                dropdownColor: NexusColors.bgCard,
                items: const [
                  DropdownMenuItem(value: 'user', child: Text('User Apps')),
                  DropdownMenuItem(value: 'system', child: Text('System Apps')),
                  DropdownMenuItem(value: 'disabled', child: Text('Disabled Apps')),
                  DropdownMenuItem(value: 'all', child: Text('All Packages')),
                ],
                onChanged: (v) => setState(() => _scope = v ?? 'user'),
              ),
              const SizedBox(width: 10),
              DropdownButton<String>(
                value: _sortBy,
                dropdownColor: NexusColors.bgCard,
                items: const [
                  DropdownMenuItem(value: 'usage', child: Text('Sort: Usage Time')),
                  DropdownMenuItem(value: 'storage', child: Text('Sort: Storage Usage')),
                  DropdownMenuItem(value: 'ram', child: Text('Sort: RAM Usage')),
                  DropdownMenuItem(value: 'name', child: Text('Sort: Name')),
                ],
                onChanged: (v) => setState(() => _sortBy = v ?? 'usage'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : NexusCard(
                    padding: EdgeInsets.zero,
                    child: ListView.separated(
                      itemCount: filtered.length.clamp(0, 200),
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, idx) {
                        final app = filtered[idx];
                        final busy = _busyPkg == app.packageName;
                        return ListTile(
                          title: Text(app.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Row(
                            children: [
                              Text(app.packageName, style: const TextStyle(fontSize: 11.5, color: NexusColors.textMuted)),
                              const SizedBox(width: 8),
                              NexusPill(text: app.category.label, dotColor: app.category.color),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${formatDurationMs(app.totalTimeForegroundMs)}${app.storageBytes > 0 ? ' • ${formatBytes(app.storageBytes)}' : ''}',
                                    style: const TextStyle(color: NexusColors.cyan, fontSize: 12),
                                  ),
                                  Text(app.memoryMb > 0 ? '${app.memoryMb} MB RAM' : 'Idle',
                                      style: TextStyle(
                                        color: app.memoryMb > 0 ? NexusColors.green : NexusColors.textMuted,
                                        fontSize: 11.5,
                                      )),
                                ],
                              ),
                              const SizedBox(width: 12),
                              NexusButton(
                                label: '',
                                icon: Icons.stop,
                                small: true,
                                onPressed: busy
                                    ? null
                                    : () async {
                                        final res = await widget.adb.forceStop(dev.id, app.packageName);
                                        widget.onToast(res.message, error: !res.ok);
                                      },
                              ),
                              const SizedBox(width: 6),
                              NexusButton(
                                label: '',
                                icon: app.isEnabled ? Icons.pause_circle_outline : Icons.play_circle_outline,
                                small: true,
                                onPressed: busy
                                    ? null
                                    : () async {
                                        final res = await widget.adb.toggleEnabled(dev.id, app.packageName, !app.isEnabled);
                                        widget.onToast(res.message, error: !res.ok);
                                        if (res.ok) _loadApps();
                                      },
                              ),
                              const SizedBox(width: 6),
                              NexusButton(
                                label: '',
                                icon: Icons.delete_outline,
                                danger: true,
                                small: true,
                                onPressed: busy
                                    ? null
                                    : () async {
                                        setState(() => _busyPkg = app.packageName);
                                        final res = await widget.adb.uninstallApp(dev.id, app.packageName, app.isSystem);
                                        setState(() => _busyPkg = null);
                                        widget.onToast(res.message, error: !res.ok);
                                        if (res.ok) _loadApps();
                                      },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
