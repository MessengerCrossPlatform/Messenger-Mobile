import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

import '../core/theme.dart';

enum MediaPickerResultKind { gallery, cameraImage, cameraVideo, music }

class MediaPickerResult {
  final MediaPickerResultKind kind;
  final List<AssetEntity> assets;
  const MediaPickerResult._(this.kind, [this.assets = const []]);
  const MediaPickerResult.gallery(List<AssetEntity> assets) : this._(MediaPickerResultKind.gallery, assets);
  const MediaPickerResult.cameraImage() : this._(MediaPickerResultKind.cameraImage);
  const MediaPickerResult.cameraVideo() : this._(MediaPickerResultKind.cameraVideo);
  const MediaPickerResult.music() : this._(MediaPickerResultKind.music);
}

class MediaPickerSheet extends StatefulWidget {
  const MediaPickerSheet({super.key});
  @override
  State<MediaPickerSheet> createState() => _MediaPickerSheetState();
}

class _MediaPickerSheetState extends State<MediaPickerSheet> with WidgetsBindingObserver {
  List<AssetEntity> _assets = [];
  final List<AssetEntity> _selected = [];
  bool _loading = true;
  bool _permissionDenied = false;

  static const MethodChannel _cameraChannel = MethodChannel('messenger/system_camera');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAssets();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadAssets();
  }

  Future<void> _loadAssets() async {
    try {
      final permission = await PhotoManager.requestPermissionExtend();
      if (!permission.hasAccess) {
        if (mounted) setState(() { _permissionDenied = true; _loading = false; });
        return;
      }
      final paths = await PhotoManager.getAssetPathList(type: RequestType.common, hasAll: true);
      if (paths.isEmpty) { if (mounted) setState(() => _loading = false); return; }
      final assets = await paths.first.getAssetListPaged(page: 0, size: 120);
      if (mounted) setState(() { _assets = assets; _loading = false; });
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _openCamera() async {
    try {
      await _cameraChannel.invokeMethod<bool>('openSystemCamera');
      if (mounted) await _loadAssets();
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message ?? 'Не удалось открыть камеру')),
      );
    }
  }

  void _toggle(AssetEntity asset) {
    setState(() {
      if (_selected.contains(asset)) {
        _selected.remove(asset);
      } else if (_selected.length < 10) {
        _selected.add(asset);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Можно выбрать не больше 10 файлов')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.62;
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: SafeArea(
        top: false,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(children: [
              Container(width: 36, height: 4, decoration: BoxDecoration(color: scheme.onSurface.withValues(alpha: .25), borderRadius: BorderRadius.circular(4))),
              const Spacer(),
              Text('Галерея', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              const SizedBox(width: 36),
            ]),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _permissionDenied
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text('Разрешите доступ к фото и видео'),
                        TextButton(onPressed: PhotoManager.openSetting, child: const Text('Открыть настройки')),
                      ]))
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, crossAxisSpacing: 4, mainAxisSpacing: 4),
                        itemCount: _assets.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) return _CameraTile(onTap: _openCamera);
                          final asset = _assets[index - 1];
                          final selectedIndex = _selected.indexOf(asset);
                          return GestureDetector(
                            onTap: () => _toggle(asset),
                            child: Stack(fit: StackFit.expand, children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(7),
                                child: FutureBuilder<Uint8List?>(
                                  future: asset.thumbnailDataWithSize(const ThumbnailSize(220, 220)),
                                  builder: (context, snapshot) => snapshot.data == null
                                      ? const ColoredBox(color: Color(0xFF30343D))
                                      : Image.memory(snapshot.data!, fit: BoxFit.cover),
                                ),
                              ),
                              if (asset.type == AssetType.video)
                                const Positioned(left: 5, bottom: 5, child: Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 20)),
                              Positioned(right: 5, top: 5, child: Container(
                                width: 23, height: 23,
                                decoration: BoxDecoration(
                                  color: selectedIndex >= 0 ? scheme.primary : Colors.black.withValues(alpha: .28),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.4),
                                ),
                                alignment: Alignment.center,
                                child: selectedIndex >= 0 ? Text('${selectedIndex + 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)) : null,
                              )),
                            ]),
                          );
                        },
                      ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () => Navigator.pop(context, const MediaPickerResult.music()),
                icon: const Icon(Icons.music_note_rounded),
                label: const Text('Музыка'),
              )),
              const SizedBox(width: 10),
              Expanded(child: FilledButton(
                onPressed: _selected.isEmpty ? null : () => Navigator.pop(context, MediaPickerResult.gallery(List<AssetEntity>.from(_selected))),
                child: Text(_selected.isEmpty ? 'Добавить' : 'Добавить (${_selected.length})'),
              )),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CameraTile extends StatelessWidget {
  final VoidCallback onTap;
  const _CameraTile({required this.onTap});
  @override
  Widget build(BuildContext context) => Material(
    color: AppTheme.styleOf(context).chatBackground,
    borderRadius: BorderRadius.circular(7),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.camera_alt_rounded, size: 30),
        SizedBox(height: 5),
        Text('Камера', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
      ]),
    ),
  );
}
