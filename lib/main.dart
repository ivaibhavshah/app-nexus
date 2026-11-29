import 'package:flutter/material.dart';
import 'models/app_models.dart';
import 'screens/android_apps_screen.dart';
import 'screens/cache_cleaner_screen.dart';
import 'screens/direct_connect_screen.dart';
import 'screens/overview_screen.dart';
import 'screens/phone_media_screen.dart';
import 'screens/windows_apps_screen.dart';
import 'services/adb_service.dart';
import 'services/direct_transfer_service.dart';
import 'services/windows_service.dart';
import 'widgets/nexus_ui.dart';

void main() {
  runApp(const AppNexusApp());
}

class AppNexusApp extends StatelessWidget {
  const AppNexusApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AppNexus — Phone & Windows App Manager',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: NexusColors.bgRoot,
        cardColor: NexusColors.bgCard,
        dividerColor: NexusColors.border,
        colorScheme: const ColorScheme.dark(
          primary: NexusColors.accent,
          secondary: NexusColors.cyan,
          surface: NexusColors.bgCard,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: NexusColors.bgInput,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: NexusColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: NexusColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: const BorderSide(color: NexusColors.accent),
          ),
        ),
      ),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _adb = AdbService();
  final _win = WindowsService();
  final _direct = DirectTransferService();

  int _tab = 0;
  WindowsSystemOverview? _winOverview;
  List<AndroidDevice> _devices = [];
  String _selectedDeviceId = '';
  bool _adbAvailable = false;
  String _adbVersion = 'Checking...';

  static const _navItems = [
    (section: null, icon: Icons.dashboard_outlined, label: 'Overview', title: 'Overview'),
    (section: 'MOBILE', icon: Icons.smartphone, label: 'Android Apps', title: 'Android Phone — Usage, Install & Uninstall'),
    (section: null, icon: Icons.photo_library_outlined, label: 'Phone Gallery & Files', title: 'Phone Gallery, Videos, Audio & Files'),
    (section: null, icon: Icons.qr_code_2, label: 'Direct Connect', title: 'Direct Connect — Wi-Fi QR & USB MTP (No USB Debugging)'),
    (section: 'PC & TOOLS', icon: Icons.laptop, label: 'Windows PC', title: 'Windows PC — Usage, WinGet & Startup'),
    (section: null, icon: Icons.auto_awesome, label: 'Cache & Tools', title: 'Cache Cleaner & Device Utilities'),
  ];

  @override
  void initState() {
    super.initState();
    _refreshOverview();
  }

  Future<void> _refreshOverview() async {
    final results = await Future.wait([
      _adb.getStatus(),
      _adb.listDevices(),
      _win.getSystemOverview(),
    ]);
    if (!mounted) return;
    final adbSt = results[0] as ({bool available, String version});
    final devs = results[1] as List<AndroidDevice>;
    final winOv = results[2] as WindowsSystemOverview;
    setState(() {
      _adbAvailable = adbSt.available;
      _adbVersion = adbSt.version;
      _devices = devs;
      _winOverview = winOv;
      if (devs.isNotEmpty && !devs.any((d) => d.id == _selectedDeviceId)) {
        _selectedDeviceId = devs.first.id;
      } else if (devs.isEmpty) {
        _selectedDeviceId = '';
      }
    });
  }

  void _showToast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: NexusColors.textPrimary)),
        backgroundColor: error ? const Color(0xFF7F1D1D) : const Color(0xFF172033),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: error ? NexusColors.red : NexusColors.accent),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeDevice = _devices.where((d) => d.id == _selectedDeviceId).firstOrNull ?? _devices.firstOrNull;

    return Scaffold(
      body: Row(
        children: [
          // Custom 240px Sidebar matching web UI
          Container(
            width: 240,
            decoration: const BoxDecoration(
              color: NexusColors.bgSidebar,
              border: Border(right: BorderSide(color: NexusColors.border)),
            ),
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Brand
                Container(
                  padding: const EdgeInsets.only(left: 8, right: 8, bottom: 18),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: NexusColors.border)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: const LinearGradient(colors: [NexusColors.accent, Color(0xFF06B6D4)]),
                        ),
                        child: const Icon(Icons.memory, color: Colors.white, size: 18),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AppNexus', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          Text('Phone & PC Manager', style: TextStyle(fontSize: 11, color: NexusColors.textMuted)),
                        ],
                      ),
                    ],
                  ),
                ),
                // Nav items
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: List.generate(_navItems.length, (i) {
                        final item = _navItems[i];
                        final active = _tab == i;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (item.section != null)
                              Padding(
                                padding: const EdgeInsets.only(left: 12, top: 12, bottom: 6),
                                child: Text(
                                  item.section!,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.1,
                                    color: NexusColors.textMuted,
                                  ),
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: InkWell(
                                onTap: () => setState(() => _tab = i),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: active ? NexusColors.accent.withValues(alpha: 0.16) : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: active ? NexusColors.accent.withValues(alpha: 0.35) : Colors.transparent,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(item.icon, size: 17, color: active ? const Color(0xFFC7D2FE) : NexusColors.textSecondary),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          item.label,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w500,
                                            color: active ? const Color(0xFFC7D2FE) : NexusColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
                // Footer status
                Container(
                  padding: const EdgeInsets.only(top: 14),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: NexusColors.border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ADB: ${_adbAvailable ? 'Ready' : 'Not Found'}',
                          style: const TextStyle(fontSize: 12, color: NexusColors.textMuted)),
                      const SizedBox(height: 4),
                      Text('Phone: ${activeDevice?.model ?? 'Disconnected'}',
                          style: const TextStyle(fontSize: 12, color: NexusColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Main Content Area with 60px Topbar
          Expanded(
            child: Column(
              children: [
                Container(
                  height: 60,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: NexusColors.bgSidebar.withValues(alpha: 0.7),
                    border: const Border(bottom: BorderSide(color: NexusColors.border)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_navItems[_tab].title,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      Row(
                        children: [
                          NexusPill(
                            dotColor: activeDevice?.state == 'device' ? NexusColors.green : NexusColors.amber,
                            text: activeDevice != null
                                ? '${activeDevice.model} (${activeDevice.state})'
                                : 'No Phone Connected',
                          ),
                          const SizedBox(width: 10),
                          NexusPill(text: _winOverview?.hostname ?? 'Windows'),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: _tab,
                    children: [
                      OverviewScreen(
                        winOverview: _winOverview,
                        devices: _devices,
                        selectedDeviceId: _selectedDeviceId,
                        onSelectDevice: (id) => setState(() => _selectedDeviceId = id),
                        adbAvailable: _adbAvailable,
                        adbVersion: _adbVersion,
                        onRefresh: _refreshOverview,
                        onNavigate: (i) => setState(() => _tab = i),
                        onToast: _showToast,
                        adb: _adb,
                      ),
                      AndroidAppsScreen(device: activeDevice, adb: _adb, onToast: _showToast),
                      PhoneMediaScreen(device: activeDevice, adb: _adb, win: _win, onToast: _showToast),
                      DirectConnectScreen(direct: _direct, onToast: _showToast),
                      WindowsAppsScreen(win: _win, onToast: _showToast),
                      CacheCleanerScreen(device: activeDevice, adb: _adb, win: _win, onToast: _showToast),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
