import 'dart:io';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/app_models.dart';
import '../services/direct_transfer_service.dart';
import '../utils/process_runner.dart';

class DirectConnectScreen extends StatefulWidget {
  final DirectTransferService direct;
  final void Function(String msg, {bool error}) onToast;

  const DirectConnectScreen({super.key, required this.direct, required this.onToast});

  @override
  State<DirectConnectScreen> createState() => _DirectConnectScreenState();
}

class _DirectConnectScreenState extends State<DirectConnectScreen> {
  List<MtpDeviceInfo> _mtpDevices = [];
  bool _loadingMtp = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadMtp();
  }

  Future<void> _loadMtp() async {
    setState(() => _loadingMtp = true);
    final list = await widget.direct.listMtpDevices();
    if (mounted) {
      setState(() {
        _mtpDevices = list;
        _loadingMtp = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.direct;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Direct Connect (No USB Debugging Needed)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          const Text('Transfer files over Wi-Fi QR code or standard USB File Transfer (MTP).',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13)),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.qr_code_2, color: Color(0xFF22D3EE)),
                          SizedBox(width: 10),
                          Text('Wi-Fi QR Code Transfer', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          if (d.isRunning) {
                            await d.stopWifi();
                          } else {
                            await d.startWifi();
                          }
                          setState(() {});
                        },
                        icon: Icon(d.isRunning ? Icons.wifi_off : Icons.wifi, size: 16),
                        label: Text(d.isRunning ? 'Stop Wi-Fi Server' : 'Start Wi-Fi Transfer'),
                      ),
                    ],
                  ),
                  if (d.isRunning && d.url != null) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                          child: QrImageView(data: d.url!, size: 160),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Open on Phone Browser:', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                              Text(d.url!, style: const TextStyle(color: Color(0xFF22D3EE), fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 8),
                              Text('Saving to: ${d.saveDir}', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: () async {
                                      final dir = await WinDialogs.pickFolder();
                                      if (dir != null) setState(() => d.saveDir = dir);
                                    },
                                    child: const Text('Change Folder'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => Process.start('explorer.exe', [d.saveDir], mode: ProcessStartMode.detached),
                                    child: const Text('Open Folder'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () async {
                                      final files = await WinDialogs.pickMultipleFiles();
                                      if (files.isEmpty) return;
                                      for (final f in files) {
                                        await d.addSharedFile(f);
                                      }
                                      setState(() {});
                                      widget.onToast('Shared ${files.length} file(s) to phone browser.');
                                    },
                                    child: const Text('Share PC Files'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () async {
                                      final folder = await WinDialogs.pickFolder();
                                      if (folder == null) return;
                                      final count = await d.addSharedFolder(folder);
                                      setState(() {});
                                      widget.onToast('Shared $count file(s) from folder to phone browser.');
                                    },
                                    child: const Text('Share PC Folder'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.usb, color: Color(0xFF10B981)),
                          SizedBox(width: 10),
                          Text('USB File Transfer (MTP — No USB Debugging)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        ],
                      ),
                      OutlinedButton.icon(
                        onPressed: _loadingMtp ? null : _loadMtp,
                        icon: const Icon(Icons.refresh, size: 15),
                        label: const Text('Refresh MTP'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_mtpDevices.isEmpty)
                    const Text('No MTP portable devices detected.', style: TextStyle(color: Color(0xFF64748B)))
                  else
                    ..._mtpDevices.map((dev) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(dev.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: dev.storageFolders.map((f) {
                                  return OutlinedButton.icon(
                                    onPressed: _busy
                                        ? null
                                        : () async {
                                            final dest = await WinDialogs.pickFolder();
                                            if (dest == null) return;
                                            setState(() => _busy = true);
                                            final res = await d.copyMtpFolder(dev.name, f, dest);
                                            setState(() => _busy = false);
                                            widget.onToast(res.message, error: !res.ok);
                                          },
                                    icon: const Icon(Icons.folder_copy, size: 14),
                                    label: Text('Copy $f to PC'),
                                  );
                                }).toList(),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
