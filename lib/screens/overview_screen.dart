import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/adb_service.dart';
import '../utils/process_runner.dart';
import '../widgets/nexus_ui.dart';

class OverviewScreen extends StatefulWidget {
  final WindowsSystemOverview? winOverview;
  final List<AndroidDevice> devices;
  final String selectedDeviceId;
  final ValueChanged<String> onSelectDevice;
  final bool adbAvailable;
  final String adbVersion;
  final VoidCallback onRefresh;
  final ValueChanged<int> onNavigate;
  final void Function(String msg, {bool error}) onToast;
  final AdbService adb;

  const OverviewScreen({
    super.key,
    required this.winOverview,
    required this.devices,
    required this.selectedDeviceId,
    required this.onSelectDevice,
    required this.adbAvailable,
    required this.adbVersion,
    required this.onRefresh,
    required this.onNavigate,
    required this.onToast,
    required this.adb,
  });

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  final _ipController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ipController.dispose();
    super.dispose();
  }

  AndroidDevice? get _activeDevice =>
      widget.devices.where((d) => d.id == widget.selectedDeviceId).firstOrNull ??
      widget.devices.firstOrNull;

  Future<void> _connectWireless() async {
    if (_ipController.text.trim().isEmpty) return;
    setState(() => _busy = true);
    final res = await widget.adb.connectWireless(_ipController.text);
    setState(() => _busy = false);
    widget.onToast(res.message, error: !res.ok);
    if (res.ok) {
      _ipController.clear();
      widget.onRefresh();
    }
  }

  Future<void> _enableTcpip() async {
    final dev = _activeDevice;
    if (dev == null) return;
    setState(() => _busy = true);
    final res = await widget.adb.enableTcpip(dev.id);
    setState(() => _busy = false);
    widget.onToast(res.message, error: !res.ok);
  }

  Future<void> _screenshot() async {
    final dev = _activeDevice;
    if (dev == null) return;
    final dest = await WinDialogs.pickSaveFile('phone_${DateTime.now().millisecondsSinceEpoch}.png', 'png');
    if (dest == null) return;
    setState(() => _busy = true);
    final res = await widget.adb.captureScreenshot(dev.id, dest);
    setState(() => _busy = false);
    widget.onToast(res.message, error: !res.ok);
  }

  Future<void> _trimCache() async {
    final dev = _activeDevice;
    if (dev == null) return;
    setState(() => _busy = true);
    final res = await widget.adb.trimAllCaches(dev.id);
    setState(() => _busy = false);
    widget.onToast(res.message, error: !res.ok);
  }

  @override
  Widget build(BuildContext context) {
    final win = widget.winOverview;
    final dev = _activeDevice;
    final ramUsed = win != null ? (win.totalMemoryGb - win.freeMemoryGb).clamp(0, win.totalMemoryGb) : 0.0;
    final ramPct = win != null && win.totalMemoryGb > 0 ? ramUsed / win.totalMemoryGb : 0.0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('System & Device Overview', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  SizedBox(height: 4),
                  Text('Manage your connected Android phone and Windows PC from one place.',
                      style: TextStyle(color: NexusColors.textSecondary, fontSize: 13)),
                ],
              ),
              NexusButton(label: 'Refresh All', icon: Icons.refresh, onPressed: widget.onRefresh),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: NexusCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.laptop, color: NexusColors.cyan, size: 20),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(win?.hostname ?? 'Windows PC', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                                  Text('${win?.osName ?? 'Loading...'} • Uptime ${win?.uptimeHours ?? 0}h',
                                      style: const TextStyle(fontSize: 12, color: NexusColors.textMuted)),
                                ],
                              ),
                            ],
                          ),
                          NexusButton(label: 'Manage Apps', small: true, onPressed: () => widget.onNavigate(4)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      NexusProgressBar(
                        label: 'Memory Usage',
                        valueText: '${ramUsed.toStringAsFixed(1)} / ${win?.totalMemoryGb ?? 0} GB',
                        progress: ramPct,
                      ),
                      const SizedBox(height: 12),
                      if (win != null)
                        ...win.drives.map((d) {
                          final used = d.totalBytes - d.freeBytes;
                          final pct = d.totalBytes > 0 ? used / d.totalBytes : 0.0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: NexusProgressBar(
                              label: '${d.letter} (${d.label})',
                              valueText: '${formatBytes(d.freeBytes)} free of ${formatBytes(d.totalBytes)}',
                              progress: pct,
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: NexusCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.smartphone, color: NexusColors.green, size: 20),
                              const SizedBox(width: 10),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    dev != null ? '${dev.manufacturer} ${dev.model}'.trim() : 'No Android Device',
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                                  ),
                                  Text(widget.adbAvailable ? widget.adbVersion : 'ADB not detected',
                                      style: const TextStyle(fontSize: 12, color: NexusColors.textMuted)),
                                ],
                              ),
                            ],
                          ),
                          if (dev != null)
                            NexusButton(label: 'Manage Phone', small: true, onPressed: () => widget.onNavigate(1)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (widget.devices.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.devices.map((d) {
                            return NexusCatChip(
                              label: '${d.model} (${d.state})',
                              active: d.id == dev?.id,
                              onTap: () => widget.onSelectDevice(d.id),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        if (dev != null && dev.state == 'device') ...[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              NexusPill(text: 'Android ${dev.androidVersion}'),
                              if (dev.batteryLevel != null)
                                NexusPill(text: 'Battery ${dev.batteryLevel}%', dotColor: NexusColors.green),
                              NexusPill(text: dev.isWireless ? 'Wireless ADB' : 'USB Connected'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (dev.ramTotalBytes != null && dev.ramUsedBytes != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: NexusProgressBar(
                                label: 'Phone Memory (RAM)',
                                valueText: '${formatBytes(dev.ramUsedBytes)} / ${formatBytes(dev.ramTotalBytes)}',
                                progress: dev.ramUsedBytes! / dev.ramTotalBytes!,
                              ),
                            ),
                          if (dev.storageTotalBytes != null && dev.storageUsedBytes != null)
                            NexusProgressBar(
                              label: 'Phone Storage (/data)',
                              valueText: '${formatBytes(dev.storageUsedBytes)} / ${formatBytes(dev.storageTotalBytes)}',
                              progress: dev.storageUsedBytes! / dev.storageTotalBytes!,
                            ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              NexusButton(label: 'Trim Phone Cache', icon: Icons.auto_awesome, small: true, onPressed: _busy ? null : _trimCache),
                              NexusButton(label: 'Screenshot', icon: Icons.camera_alt, small: true, onPressed: _busy ? null : _screenshot),
                              if (!dev.isWireless)
                                NexusButton(label: 'Enable Wireless (5555)', icon: Icons.wifi, small: true, onPressed: _busy ? null : _enableTcpip),
                            ],
                          ),
                        ],
                      ] else
                        const Text(
                          'Plug in your phone with USB Debugging enabled, or use Wireless ADB / Direct Connect.',
                          style: TextStyle(color: NexusColors.textSecondary, fontSize: 13),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _ipController,
                              decoration: const InputDecoration(
                                hintText: 'Wireless ADB IP (e.g. 192.168.1.42:5555)',
                                isDense: true,
                              ),
                              onSubmitted: (_) => _connectWireless(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NexusButton(label: 'Connect', icon: Icons.wifi, primary: true, small: true, onPressed: _busy ? null : _connectWireless),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 4 Quick Shortcut Cards matching web UI
          Row(
            children: [
              Expanded(
                child: NexusCard(
                  onTap: () => widget.onNavigate(1),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Android Usage & Apps', style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 4),
                      Text('Segregate by category, install APKs, uninstall bloatware.',
                          style: TextStyle(fontSize: 12, color: NexusColors.textSecondary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: NexusCard(
                  onTap: () => widget.onNavigate(2),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Phone Gallery & Transfer', style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 4),
                      Text('Browse photos/videos, 1-click Copy or Move to PC by type.',
                          style: TextStyle(fontSize: 12, color: NexusColors.textSecondary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: NexusCard(
                  onTap: () => widget.onNavigate(3),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Direct Wi-Fi & MTP', style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 4),
                      Text('Transfer via QR code or USB MTP without USB Debugging.',
                          style: TextStyle(fontSize: 12, color: NexusColors.textSecondary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: NexusCard(
                  onTap: () => widget.onNavigate(5),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cache & Storage Cleaner', style: TextStyle(fontWeight: FontWeight.w600)),
                      SizedBox(height: 4),
                      Text('Wipe Windows Temp, browser caches & trim Android caches.',
                          style: TextStyle(fontSize: 12, color: NexusColors.textSecondary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
