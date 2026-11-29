import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/windows_service.dart';

class WindowsAppsScreen extends StatefulWidget {
  final WindowsService win;
  final void Function(String msg, {bool error}) onToast;

  const WindowsAppsScreen({super.key, required this.win, required this.onToast});

  @override
  State<WindowsAppsScreen> createState() => _WindowsAppsScreenState();
}

class _WindowsAppsScreenState extends State<WindowsAppsScreen> {
  int _subTab = 0;
  List<WindowsAppInfo> _apps = [];
  List<WindowsProcessUsage> _procs = [];
  List<WindowsStartupItem> _startup = [];
  List<WingetSearchResult> _winget = [];
  final _wingetCtrl = TextEditingController();
  String _search = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await Future.wait([
      widget.win.listInstalledApps(),
      widget.win.listProcessUsage(),
      widget.win.listStartupItems(),
    ]);
    if (mounted) {
      setState(() {
        _apps = res[0] as List<WindowsAppInfo>;
        _procs = res[1] as List<WindowsProcessUsage>;
        _startup = res[2] as List<WindowsStartupItem>;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.trim().toLowerCase();
    final filteredApps = _apps.where((a) => q.isEmpty || a.name.toLowerCase().contains(q)).toList();
    final filteredProcs = _procs.where((p) => q.isEmpty || p.name.toLowerCase().contains(q)).toList();

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Windows App Manager (${_apps.length} installed)', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              OutlinedButton.icon(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh, size: 15), label: const Text('Refresh')),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Installed Apps')),
              ButtonSegment(value: 1, label: Text('Live Usage')),
              ButtonSegment(value: 2, label: Text('Install (WinGet)')),
              ButtonSegment(value: 3, label: Text('Startup')),
            ],
            selected: {_subTab},
            onSelectionChanged: (s) => setState(() => _subTab = s.first),
          ),
          const SizedBox(height: 12),
          if (_subTab == 0 || _subTab == 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 18), hintText: 'Filter...', isDense: true),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
          if (_subTab == 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(child: TextField(controller: _wingetCtrl, decoration: const InputDecoration(hintText: 'Search WinGet (e.g. VLC, Discord, 7zip)...', isDense: true))),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      setState(() => _loading = true);
                      final r = await widget.win.searchWinget(_wingetCtrl.text);
                      setState(() {
                        _winget = r;
                        _loading = false;
                      });
                    },
                    child: const Text('Search'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : Card(
                    child: _subTab == 0
                        ? ListView.separated(
                            itemCount: filteredApps.length.clamp(0, 200),
                            separatorBuilder: (_, _) => const Divider(height: 1),
                            itemBuilder: (_, i) {
                              final a = filteredApps[i];
                              return ListTile(
                                title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text('${a.publisher} • ${a.category.label} • ${a.isRunning ? '${a.memoryMb} MB RAM' : 'Idle'}',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444)),
                                  onPressed: () async {
                                    final res = await widget.win.uninstallApp(a);
                                    widget.onToast(res.message, error: !res.ok);
                                    if (res.ok) _load();
                                  },
                                ),
                              );
                            },
                          )
                        : _subTab == 1
                            ? ListView.separated(
                                itemCount: filteredProcs.length.clamp(0, 150),
                                separatorBuilder: (_, _) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final p = filteredProcs[i];
                                  return ListTile(
                                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                    subtitle: Text('${p.category.label} • ${p.processCount} proc(s)'),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('${p.memoryMb} MB', style: const TextStyle(color: Color(0xFF22D3EE))),
                                        const SizedBox(width: 8),
                                        IconButton(
                                          icon: const Icon(Icons.stop_circle_outlined, color: Color(0xFFEF4444)),
                                          onPressed: () async {
                                            final res = await widget.win.killProcess(p.name);
                                            widget.onToast(res.message, error: !res.ok);
                                            if (res.ok) _load();
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              )
                            : _subTab == 2
                                ? ListView.separated(
                                    itemCount: _winget.length,
                                    separatorBuilder: (_, _) => const Divider(height: 1),
                                    itemBuilder: (_, i) {
                                      final w = _winget[i];
                                      return ListTile(
                                        title: Text(w.name),
                                        subtitle: Text('${w.id} • ${w.version}'),
                                        trailing: FilledButton(
                                          onPressed: () async {
                                            widget.onToast('Installing ${w.name}...');
                                            final res = await widget.win.installWinget(w.id);
                                            widget.onToast(res.message, error: !res.ok);
                                          },
                                          child: const Text('Install'),
                                        ),
                                      );
                                    },
                                  )
                                : ListView.separated(
                                    itemCount: _startup.length,
                                    separatorBuilder: (_, _) => const Divider(height: 1),
                                    itemBuilder: (_, i) {
                                      final s = _startup[i];
                                      return SwitchListTile(
                                        value: s.enabled,
                                        title: Text(s.name),
                                        subtitle: Text(s.command, maxLines: 1, overflow: TextOverflow.ellipsis),
                                        onChanged: (v) async {
                                          final res = await widget.win.toggleStartup(s.name, v);
                                          widget.onToast(res.message, error: !res.ok);
                                          _load();
                                        },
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
