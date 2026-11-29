import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/app_models.dart';
import '../services/adb_service.dart';
import '../services/windows_service.dart';
import '../utils/process_runner.dart';
import '../widgets/nexus_ui.dart';

class PhoneMediaScreen extends StatefulWidget {
  final AndroidDevice? device;
  final AdbService adb;
  final WindowsService win;
  final void Function(String msg, {bool error}) onToast;

  const PhoneMediaScreen({
    super.key,
    required this.device,
    required this.adb,
    required this.win,
    required this.onToast,
  });

  @override
  State<PhoneMediaScreen> createState() => _PhoneMediaScreenState();
}

class _PhoneMediaScreenState extends State<PhoneMediaScreen> {
  List<AndroidMediaItem> _items = [];
  List<String> _driveLetters = [];
  final _destCtrl = TextEditingController();
  bool _loading = false;
  bool _busy = false;
  int _transferDone = 0;
  int _transferTotal = 0;
  String _transferFile = '';
  String _progressAction = 'Transferring';
  AndroidMediaCategory? _selectedCat = AndroidMediaCategory.images;
  bool _galleryView = true;
  String _search = '';
  String _sortBy = 'newest';
  final Set<String> _selected = {};
  final Map<String, Uint8List> _thumbs = {};
  final Map<String, String> _videoThumbPaths = {};
  final Set<String> _thumbPending = {};
  int _activeThumbLoads = 0;

  @override
  void initState() {
    super.initState();
    final userProfile = Platform.environment['USERPROFILE'] ?? 'C:\\Users\\Public';
    _destCtrl.text = '$userProfile\\Downloads\\AppNexus_Backup';
    _loadDrives();
    _loadMedia();
  }

  Future<void> _loadDrives() async {
    final ov = await widget.win.getSystemOverview();
    if (mounted) {
      setState(() => _driveLetters = ov.drives.map((d) => d.letter).toList());
    }
  }

  @override
  void didUpdateWidget(covariant PhoneMediaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.device?.id != widget.device?.id) {
      _thumbs.clear();
      _videoThumbPaths.clear();
      _thumbPending.clear();
      _loadMedia();
    }
  }

  Future<void> _loadMedia() async {
    final dev = widget.device;
    if (dev == null || dev.state != 'device') {
      setState(() => _items = []);
      return;
    }
    setState(() => _loading = true);
    final list = await widget.adb.listMedia(dev.id);
    if (mounted) {
      setState(() {
        _items = list;
        _selected.clear();
        _loading = false;
      });
      if (list.any((i) => i.category == AndroidMediaCategory.videos)) {
        widget.adb.listVideoThumbnails(dev.id).then((map) {
          if (mounted && map.isNotEmpty) {
            setState(() => _videoThumbPaths.addAll(map));
          }
        });
      }
    }
  }

  void _removeItemsLocally(Iterable<String> paths) {
    final removed = paths.toSet();
    if (removed.isEmpty || !mounted) return;
    setState(() {
      _items.removeWhere((i) => removed.contains(i.path));
      _selected.removeAll(removed);
      for (final p in removed) {
        _thumbs.remove(p);
        _thumbPending.remove(p);
      }
    });
  }

  void _requestThumb(String deviceId, AndroidMediaItem item) {
    final String? targetPath;
    if (item.category == AndroidMediaCategory.images) {
      if (item.sizeBytes >= 20 * 1024 * 1024) return;
      targetPath = item.path;
    } else if (item.category == AndroidMediaCategory.videos) {
      targetPath = _videoThumbPaths[item.path];
      if (targetPath == null) return;
    } else {
      return;
    }

    if (_thumbs.containsKey(item.path) || _thumbPending.contains(item.path)) return;
    if (_activeThumbLoads >= 4) return;

    _thumbPending.add(item.path);
    _activeThumbLoads++;
    widget.adb.previewImageBytes(deviceId, targetPath).then((bytes) {
      _activeThumbLoads--;
      _thumbPending.remove(item.path);
      if (bytes != null && mounted) {
        setState(() {
          if (_thumbs.length >= 200) {
            _thumbs.remove(_thumbs.keys.first);
          }
          _thumbs[item.path] = bytes;
        });
      }
    });
  }

  Future<void> _browseDest() async {
    final picked = await WinDialogs.pickFolder();
    if (picked != null) setState(() => _destCtrl.text = picked);
  }

  Future<void> _sendFilesToPhone() async {
    final dev = widget.device;
    if (dev == null) return;
    final files = await WinDialogs.pickMultipleFiles();
    if (files.isEmpty) return;
    setState(() {
      _busy = true;
      _transferDone = 0;
      _transferTotal = files.length;
      _transferFile = 'Starting...';
    });
    final res = await widget.adb.pushMultipleToPhone(
      dev.id,
      files,
      onProgress: (done, total, file) {
        if (mounted) {
          setState(() {
            _transferDone = done;
            _transferTotal = total;
            _transferFile = file;
          });
        }
      },
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _transferTotal = 0;
      });
    }
    widget.onToast(res.message, error: !res.ok);
    if (res.ok) _loadMedia();
  }

  Future<void> _sendFolderToPhone() async {
    final dev = widget.device;
    if (dev == null) return;
    final folder = await WinDialogs.pickFolder();
    if (folder == null) return;
    setState(() {
      _busy = true;
      _transferDone = 0;
      _transferTotal = 1;
      _transferFile = 'Scanning folder...';
    });
    final res = await widget.adb.pushFolderToPhone(
      dev.id,
      folder,
      onProgress: (done, total, file) {
        if (mounted) {
          setState(() {
            _transferDone = done;
            _transferTotal = total;
            _transferFile = file;
          });
        }
      },
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _transferTotal = 0;
      });
    }
    widget.onToast(res.message, error: !res.ok);
    if (res.ok) _loadMedia();
  }

  Future<void> _backupAll(bool moveFiles) async {
    final dev = widget.device;
    if (dev == null) return;
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) return;
    setState(() {
      _busy = true;
      _transferDone = 0;
      _transferTotal = _items.length;
      _transferFile = 'Starting...';
    });
    final res = await widget.adb.backupAllToPc(
      dev.id,
      dest,
      moveFiles: moveFiles,
      onProgress: (done, total, file) {
        if (mounted) {
          setState(() {
            _transferDone = done;
            _transferTotal = total;
            _transferFile = file;
          });
        }
      },
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _transferTotal = 0;
      });
    }
    widget.onToast(res.message, error: !res.ok);
    if (moveFiles && res.ok) _removeItemsLocally(_items.map((e) => e.path).toList());
  }

  Future<void> _bulkTransfer(bool moveFiles) async {
    final dev = widget.device;
    if (dev == null || _selected.isEmpty) return;
    final dest = _destCtrl.text.trim();
    if (dest.isEmpty) return;
    final targets = _selected.toList();
    setState(() {
      _busy = true;
      _transferDone = 0;
      _transferTotal = targets.length;
      _transferFile = 'Starting...';
    });
    final res = await widget.adb.transferMultiple(
      dev.id,
      targets,
      dest,
      moveFiles: moveFiles,
      onProgress: (done, total, file) {
        if (mounted) {
          setState(() {
            _transferDone = done;
            _transferTotal = total;
            _transferFile = file;
          });
        }
      },
    );
    if (mounted) {
      setState(() {
        _busy = false;
        _transferTotal = 0;
      });
    }
    widget.onToast(res.message, error: !res.ok);
    if (moveFiles && res.ok) _removeItemsLocally(targets);
  }

  Future<void> _previewVideo(AndroidMediaItem item) async {
    final dev = widget.device;
    if (dev == null) return;
    final url = await widget.adb.startVideoStreamUrl(dev.id, item);

    // Prefer VLC / mpv if installed so HEVC (H.265) phone videos play without Microsoft Store codecs.
    const players = [
      r'C:\Program Files\VideoLAN\VLC\vlc.exe',
      r'C:\Program Files (x86)\VideoLAN\VLC\vlc.exe',
      r'C:\Program Files\mpv\mpv.exe',
    ];
    for (final p in players) {
      if (await File(p).exists()) {
        await Process.start(p, [url], mode: ProcessStartMode.detached);
        return;
      }
    }

    // Fallback to Edge (supports hardware HEVC on Windows 11 without the Media Player store prompt).
    const edgePaths = [
      r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
      r'C:\Program Files\Microsoft\Edge\Application\msedge.exe',
    ];
    for (final e in edgePaths) {
      if (await File(e).exists()) {
        await Process.start(e, [url], mode: ProcessStartMode.detached);
        return;
      }
    }

    await Process.start('cmd', ['/c', 'start', '', url], mode: ProcessStartMode.detached);
  }

  Future<void> _previewImage(AndroidMediaItem item) async {
    final dev = widget.device;
    if (dev == null) return;
    var bytes = _thumbs[item.path];
    bytes ??= await widget.adb.previewImageBytes(dev.id, item.path);
    if (bytes == null || !mounted) return;
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: NexusColors.bgCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: NexusColors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                      Text('${formatBytes(item.sizeBytes)} • ${item.path}',
                          style: const TextStyle(fontSize: 12, color: NexusColors.textMuted)),
                    ],
                  ),
                  Row(
                    children: [
                      NexusButton(
                        label: 'Save to PC',
                        icon: Icons.download,
                        primary: true,
                        small: true,
                        onPressed: () async {
                          final dest = await WinDialogs.pickSaveFile(item.name, item.ext);
                          if (dest == null) return;
                          final res = await widget.adb.pullFile(dev.id, item.path, dest);
                          widget.onToast(res.message, error: !res.ok);
                        },
                      ),
                      const SizedBox(width: 8),
                      NexusButton(
                        label: 'Close',
                        small: true,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 540, maxWidth: 820),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(bytes!, fit: BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dev = widget.device;
    if (dev == null || dev.state != 'device') {
      return const Center(
        child: NexusCard(
          child: Text('Connect an authorized Android phone to browse Gallery & Files.',
              style: TextStyle(color: NexusColors.textSecondary)),
        ),
      );
    }

    final filtered = _items.where((i) {
      if (_selectedCat != null && i.category != _selectedCat) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return i.name.toLowerCase().contains(q) || i.path.toLowerCase().contains(q);
    }).toList();

    if (_sortBy == 'largest') {
      filtered.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
    }

    final visible = filtered;
    final totalBytes = _items.fold<int>(0, (s, i) => s + i.sizeBytes);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Phone Gallery, Videos & Files', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    Text('${dev.manufacturer} ${dev.model} • ${_items.length} files (${formatBytes(totalBytes)})',
                        style: const TextStyle(fontSize: 13, color: NexusColors.textSecondary)),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NexusButton(label: '1-Click Copy All to PC', icon: Icons.folder_copy, primary: true, onPressed: _busy ? null : () => _backupAll(false)),
                    NexusButton(label: '1-Click Move All to PC', icon: Icons.drive_file_move, danger: true, onPressed: _busy ? null : () => _backupAll(true)),
                    NexusButton(label: 'Send Files to Phone', icon: Icons.upload_file, onPressed: _busy ? null : _sendFilesToPhone),
                    NexusButton(label: 'Send Folder to Phone', icon: Icons.drive_folder_upload, onPressed: _busy ? null : _sendFolderToPhone),
                    NexusButton(label: _loading ? 'Scanning...' : 'Refresh', icon: Icons.refresh, onPressed: _loading ? null : _loadMedia),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Live Transfer Progress Bar
          if (_busy && _transferTotal > 0) ...[
            NexusCard(
              padding: const EdgeInsets.all(14),
              borderColor: NexusColors.cyan,
              child: NexusProgressBar(
                label: '$_progressAction $_transferDone / $_transferTotal: $_transferFile',
                valueText: '${((_transferDone / _transferTotal) * 100).round()}%',
                progress: _transferDone / _transferTotal,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Destination Path Bar
          NexusCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('PC Destination Path:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: NexusColors.textSecondary)),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: _destCtrl, decoration: const InputDecoration(isDense: true))),
                    const SizedBox(width: 8),
                    NexusButton(label: 'Browse Folder...', primary: true, small: true, onPressed: _browseDest),
                  ],
                ),
                if (_driveLetters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: _driveLetters.map((l) {
                      final p = '$l\\AppNexus_Backup';
                      return NexusCatChip(
                        label: p,
                        active: _destCtrl.text == p,
                        onTap: () => setState(() => _destCtrl.text = p),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Category Cards
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                NexusCatChip(
                  label: 'All Media (${_items.length})',
                  extra: formatBytes(totalBytes),
                  active: _selectedCat == null,
                  onTap: () => setState(() => _selectedCat = null),
                ),
                const SizedBox(width: 8),
                ...AndroidMediaCategory.values.map((c) {
                  final catItems = _items.where((i) => i.category == c);
                  final catBytes = catItems.fold<int>(0, (s, i) => s + i.sizeBytes);
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: NexusCatChip(
                      label: '${c.label} (${catItems.length})',
                      extra: formatBytes(catBytes),
                      active: _selectedCat == c,
                      onTap: () => setState(() => _selectedCat = c),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Search, Select All, Sort, Gallery/List Toggle
          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 17), hintText: 'Search filename or folder path...', isDense: true),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 8),
              NexusButton(
                label: _selected.length == visible.length && visible.isNotEmpty ? 'Deselect All' : 'Select All (${visible.length})',
                icon: _selected.length == visible.length && visible.isNotEmpty ? Icons.check_box : Icons.check_box_outline_blank,
                small: true,
                onPressed: () {
                  setState(() {
                    if (_selected.length == visible.length) {
                      _selected.clear();
                    } else {
                      _selected.addAll(visible.map((e) => e.path));
                    }
                  });
                },
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _sortBy,
                dropdownColor: NexusColors.bgCard,
                items: const [
                  DropdownMenuItem(value: 'newest', child: Text('Newest First')),
                  DropdownMenuItem(value: 'largest', child: Text('Largest First')),
                ],
                onChanged: (v) => setState(() => _sortBy = v ?? 'newest'),
              ),
              const SizedBox(width: 8),
              NexusButton(label: 'Gallery', icon: Icons.grid_view, primary: _galleryView, small: true, onPressed: () => setState(() => _galleryView = true)),
              const SizedBox(width: 4),
              NexusButton(label: 'List', icon: Icons.list, primary: !_galleryView, small: true, onPressed: () => setState(() => _galleryView = false)),
            ],
          ),

          if (_selected.isNotEmpty) ...[
            const SizedBox(height: 10),
            NexusCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderColor: NexusColors.accent,
              backgroundColor: NexusColors.accent.withValues(alpha: 0.12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('${_selected.length} selected', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Wrap(
                    spacing: 8,
                    children: [
                      NexusButton(label: 'Copy Selected to PC', icon: Icons.download, primary: true, small: true, onPressed: _busy ? null : () => _bulkTransfer(false)),
                      NexusButton(label: 'Move Selected to PC', icon: Icons.drive_file_move, small: true, onPressed: _busy ? null : () => _bulkTransfer(true)),
                      NexusButton(
                        label: 'Delete Selected',
                        icon: Icons.delete_outline,
                        danger: true,
                        small: true,
                        onPressed: _busy
                            ? null
                            : () async {
                                final targets = _selected.toList();
                                setState(() {
                                  _busy = true;
                                  _progressAction = 'Deleting';
                                  _transferDone = 0;
                                  _transferTotal = targets.length;
                                  _transferFile = 'Starting...';
                                });
                                final res = await widget.adb.deleteMultiple(
                                  dev.id,
                                  targets,
                                  onProgress: (done, total, file) {
                                    if (mounted) {
                                      setState(() {
                                        _transferDone = done;
                                        _transferTotal = total;
                                        _transferFile = file;
                                      });
                                    }
                                  },
                                );
                                if (mounted) {
                                  setState(() {
                                    _busy = false;
                                    _progressAction = 'Transferring';
                                    _transferTotal = 0;
                                  });
                                }
                                widget.onToast(res.message, error: !res.ok);
                                if (res.ok && res.data != null) _removeItemsLocally(res.data!);
                              },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _galleryView
                    ? GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 210,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.85,
                        ),
                        itemCount: visible.length,
                        itemBuilder: (context, idx) {
                          final item = visible[idx];
                          final isSel = _selected.contains(item.path);
                          final thumb = _thumbs[item.path];
                          if (thumb == null &&
                              (item.category == AndroidMediaCategory.images ||
                                  item.category == AndroidMediaCategory.videos)) {
                            _requestThumb(dev.id, item);
                          }
                          return NexusCard(
                            padding: const EdgeInsets.all(10),
                            borderColor: isSel ? NexusColors.cyan : NexusColors.border,
                            backgroundColor: isSel ? NexusColors.cyan.withValues(alpha: 0.08) : NexusColors.bgCard,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () {
                                      if (_selected.isNotEmpty) {
                                        setState(() => isSel ? _selected.remove(item.path) : _selected.add(item.path));
                                      } else if (item.category == AndroidMediaCategory.images) {
                                        _previewImage(item);
                                      } else if (item.category == AndroidMediaCategory.videos) {
                                        _previewVideo(item);
                                      } else {
                                        setState(() => isSel ? _selected.remove(item.path) : _selected.add(item.path));
                                      }
                                    },
                                    child: Stack(
                                      children: [
                                        Container(
                                          width: double.infinity,
                                          decoration: BoxDecoration(
                                            color: NexusColors.bgInput,
                                            borderRadius: BorderRadius.circular(9),
                                            border: Border.all(color: NexusColors.border),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: thumb != null
                                              ? Stack(
                                                  fit: StackFit.expand,
                                                  children: [
                                                    Image.memory(thumb, fit: BoxFit.cover, cacheWidth: 400),
                                                    if (item.category == AndroidMediaCategory.videos)
                                                      Center(
                                                        child: Container(
                                                          decoration: BoxDecoration(
                                                            color: Colors.black.withValues(alpha: 0.55),
                                                            shape: BoxShape.circle,
                                                          ),
                                                          padding: const EdgeInsets.all(6),
                                                          child: const Icon(Icons.play_arrow, size: 28, color: Colors.white),
                                                        ),
                                                      ),
                                                  ],
                                                )
                                              : Center(
                                                  child: item.category == AndroidMediaCategory.videos
                                                      ? Column(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Icon(Icons.play_circle_outline, size: 36, color: NexusColors.cyan),
                                                            const SizedBox(height: 4),
                                                            Text(item.ext.toUpperCase(), style: const TextStyle(color: NexusColors.textMuted, fontSize: 11)),
                                                          ],
                                                        )
                                                      : Text(item.ext.toUpperCase(), style: const TextStyle(color: NexusColors.textMuted)),
                                                ),
                                        ),
                                        Positioned(
                                          top: 4,
                                          left: 4,
                                          child: Checkbox(
                                            value: isSel,
                                            activeColor: NexusColors.cyan,
                                            onChanged: (_) => setState(() => isSel ? _selected.remove(item.path) : _selected.add(item.path)),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 6,
                                          right: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: NexusColors.bgRoot.withValues(alpha: 0.85),
                                              borderRadius: BorderRadius.circular(999),
                                              border: Border.all(color: NexusColors.border),
                                            ),
                                            child: Text(formatBytes(item.sizeBytes), style: const TextStyle(fontSize: 11, color: NexusColors.textSecondary)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                InkWell(
                                  onTap: () => setState(() => isSel ? _selected.remove(item.path) : _selected.add(item.path)),
                                  child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    if (item.category == AndroidMediaCategory.images) ...[
                                      NexusButton(label: '', icon: Icons.visibility, small: true, onPressed: () => _previewImage(item)),
                                      const SizedBox(width: 6),
                                    ] else if (item.category == AndroidMediaCategory.videos) ...[
                                      NexusButton(label: '', icon: Icons.play_arrow, small: true, onPressed: () => _previewVideo(item)),
                                      const SizedBox(width: 6),
                                    ],
                                    Expanded(
                                      child: NexusButton(
                                        label: 'Save',
                                        icon: Icons.download,
                                        primary: true,
                                        small: true,
                                        onPressed: () async {
                                          final dest = await WinDialogs.pickSaveFile(item.name, item.ext);
                                          if (dest == null) return;
                                          final res = await widget.adb.pullFile(dev.id, item.path, dest);
                                          widget.onToast(res.message, error: !res.ok);
                                        },
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    NexusButton(
                                      label: '',
                                      icon: Icons.delete_outline,
                                      danger: true,
                                      small: true,
                                      onPressed: () async {
                                        final res = await widget.adb.deleteFile(dev.id, item.path);
                                        widget.onToast(res.message, error: !res.ok);
                                        if (res.ok) _removeItemsLocally([item.path]);
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      )
                    : NexusCard(
                        padding: EdgeInsets.zero,
                        child: ListView.separated(
                          itemCount: visible.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, idx) {
                            final item = visible[idx];
                            final isSel = _selected.contains(item.path);
                            return CheckboxListTile(
                              value: isSel,
                              activeColor: NexusColors.cyan,
                              onChanged: (_) => setState(() => isSel ? _selected.remove(item.path) : _selected.add(item.path)),
                              title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('${item.path} • ${formatBytes(item.sizeBytes)}', style: const TextStyle(color: NexusColors.textMuted, fontSize: 12)),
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
