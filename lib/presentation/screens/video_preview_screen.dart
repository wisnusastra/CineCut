import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../providers/cinecut_provider.dart';

class VideoPreviewScreen extends ConsumerStatefulWidget {
  final String videoPath;
  final bool alreadySavedToPhotos;

  const VideoPreviewScreen({
    super.key,
    required this.videoPath,
    this.alreadySavedToPhotos = false,
  });

  @override
  ConsumerState<VideoPreviewScreen> createState() => _VideoPreviewScreenState();
}

class _VideoPreviewScreenState extends ConsumerState<VideoPreviewScreen> {
  VideoPlayerController? _controller;
  bool _muted = false;
  bool _saving = false;
  bool _savedToPhotos = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _savedToPhotos = widget.alreadySavedToPhotos;
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      final ctrl = VideoPlayerController.file(File(widget.videoPath));
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(1.0);
      await ctrl.play();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _controller = ctrl);
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.toString());
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _saveToPhotos() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(cineCutProvider.notifier).saveExportToPhotos(widget.videoPath);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _saving = false;
        _savedToPhotos = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).isId
                ? 'Tersimpan ke Apple Photos!'
                : 'Saved to Apple Photos!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final ctrl = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(CupertinoIcons.back, color: Colors.white),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          s.isId ? 'PRATINJAU MASTER' : 'MASTER PREVIEW',
          style: AppTheme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            onPressed: () {
              final next = !_muted;
              setState(() => _muted = next);
              ctrl?.setVolume(next ? 0.0 : 1.0);
            },
            icon: Icon(
              _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              color: Colors.white,
            ),
          ),
          IconButton(
            onPressed: () async {
              try {
                final box = context.findRenderObject() as RenderBox?;
                final origin = box != null
                    ? box.localToGlobal(Offset.zero) & box.size
                    : const Rect.fromLTWH(0, 0, 1, 1);
                await Share.shareXFiles(
                  [XFile(widget.videoPath)],
                  sharePositionOrigin: origin,
                );
              } catch (_) {}
            },
            icon: const Icon(CupertinoIcons.share, color: Colors.white),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _loadError != null
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _loadError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTheme.cinemaRed, fontSize: 13),
                        ),
                      )
                    : ctrl == null || !ctrl.value.isInitialized
                    ? const CupertinoActivityIndicator(color: AppTheme.cinemaAmber)
                    : GestureDetector(
                        onTap: () {
                          if (ctrl.value.isPlaying) {
                            ctrl.pause();
                          } else {
                            ctrl.play();
                          }
                          setState(() {});
                        },
                        child: AspectRatio(
                          aspectRatio: (ctrl.value.aspectRatio.isFinite &&
                                  ctrl.value.aspectRatio > 0.05)
                              ? ctrl.value.aspectRatio
                              : (9.0 / 16.0),
                          child: VideoPlayer(ctrl),
                        ),
                      ),
              ),
            ),
            if (ctrl != null && ctrl.value.isInitialized)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: VideoProgressIndicator(
                  ctrl,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: AppTheme.cinemaAmber,
                    bufferedColor: AppTheme.hairline,
                    backgroundColor: AppTheme.cardDark,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: (_saving || _savedToPhotos) ? null : _saveToPhotos,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _savedToPhotos
                            ? AppTheme.cinemaGreen
                            : AppTheme.cinemaAmber,
                        disabledBackgroundColor: _savedToPhotos
                            ? AppTheme.cinemaGreen
                            : AppTheme.cinemaAmber.withValues(alpha: 0.5),
                        foregroundColor: Colors.black,
                        disabledForegroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _saving
                          ? const CupertinoActivityIndicator(color: Colors.black)
                          : Icon(
                              _savedToPhotos
                                  ? Icons.check_rounded
                                  : Icons.save_alt_rounded,
                              size: 18,
                            ),
                      label: Text(
                        _savedToPhotos
                            ? s.saved.toUpperCase()
                            : s.saveToPhotos.toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
