import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';
import '../providers/cinecut_provider.dart';
import '../widgets/live_scope_overlay.dart';
import '../widgets/nle_timeline.dart';
import '../widgets/nle_tool_drawers.dart';
import 'brain_settings_screen.dart';
import 'exports_screen.dart';
import 'music_lab_screen.dart';
import 'video_preview_screen.dart';

enum _ActivePanel {
  none,
  aiDirector,
  title,
  globalLook,
  ratio,
  audioMixer,
  clipColor,
  clipTransform,
  clipSpeed,
  clipTransition,
  clipAudio,
}

class NleWorkspaceScreen extends ConsumerStatefulWidget {
  const NleWorkspaceScreen({super.key});

  @override
  ConsumerState<NleWorkspaceScreen> createState() => _NleWorkspaceScreenState();
}

class _NleWorkspaceScreenState extends ConsumerState<NleWorkspaceScreen> {
  _ActivePanel _panel = _ActivePanel.none;
  String? _transitionTargetClipId;

  String _fmtTime(double sec, int fps) {
    final safe = sec.isFinite && sec > 0 ? sec : 0.0;
    final safeFps = fps >= 24 ? fps : 24;
    final m = (safe ~/ 60).toString().padLeft(2, '0');
    final s = (safe.floor() % 60).toString().padLeft(2, '0');
    final f = ((safe - safe.floor()) * safeFps).floor().clamp(0, safeFps - 1).toString().padLeft(2, '0');
    return '$m:$s:$f';
  }

  void _openMusicLabPage() {
    HapticFeedback.selectionClick();
    ref.read(nativeEngineProvider).playerPause();
    final s = AppStrings.of(context);
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: AppTheme.backgroundBlack,
          appBar: AppBar(
            backgroundColor: AppTheme.backgroundBlack,
            leading: IconButton(
              icon: const Icon(CupertinoIcons.back, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            title: Text(
              s.tabMusic,
              style: AppTheme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
          body: MusicLabScreen(onJumpToCutTab: () => Navigator.of(ctx).pop()),
        ),
      ),
    );
  }

  void _openExportsPage() {
    HapticFeedback.selectionClick();
    ref.read(nativeEngineProvider).playerPause();
    final s = AppStrings.of(context);
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: AppTheme.backgroundBlack,
          appBar: AppBar(
            backgroundColor: AppTheme.backgroundBlack,
            leading: IconButton(
              icon: const Icon(CupertinoIcons.back, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            title: Text(
              s.tabExports,
              style: AppTheme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
          body: const ExportsScreen(),
        ),
      ),
    );
  }

  void _openBrainPage() {
    HapticFeedback.selectionClick();
    ref.read(nativeEngineProvider).playerPause();
    final s = AppStrings.of(context);
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: AppTheme.backgroundBlack,
          appBar: AppBar(
            backgroundColor: AppTheme.backgroundBlack,
            leading: IconButton(
              icon: const Icon(CupertinoIcons.back, color: Colors.white),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            title: Text(
              s.tabBrain,
              style: AppTheme.monoStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
            ),
          ),
          body: const BrainSettingsScreen(),
        ),
      ),
    );
  }

  void _openExportSheet() {
    final s = AppStrings.of(context);
    final st = ref.read(cineCutProvider);
    ref.read(nativeEngineProvider).playerPause();
    if (st.timeline.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.isId
                ? 'Impor minimal 1 klip video terlebih dulu sebelum export.'
                : 'Import at least 1 video clip before exporting.',
          ),
        ),
      );
      return;
    }

    var saveToPhotos = true;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Consumer(
        builder: (ctx, modalRef, _) {
          final liveSt = modalRef.watch(cineCutProvider);
          final notifier = modalRef.read(cineCutProvider.notifier);
          final engine = modalRef.watch(nativeEngineProvider);
          final p = liveSt.polish;

          return StatefulBuilder(
            builder: (ctx, setModal) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.movie_creation_outlined,
                            color: AppTheme.cinemaAmber, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          s.isId ? 'EXPORT MASTER VIDEO' : 'EXPORT MASTER VIDEO',
                          style: AppTheme.monoStyle(
                            color: AppTheme.cinemaAmber,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${p.aspectRatio} · ${liveSt.totalTimelineDuration.toStringAsFixed(1)}s',
                          style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 10),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _ExportChoice(
                          label: '1080P HD',
                          selected: p.resolution == '1080p',
                          onTap: () => notifier.updatePolish(
                            p.copyWith(resolution: '1080p'),
                            syncPreview: false,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ExportChoice(
                          label: '4K ULTRA',
                          selected: p.resolution == '4k',
                          onTap: () => notifier.updatePolish(
                            p.copyWith(resolution: '4k'),
                            syncPreview: false,
                          ),
                        ),
                        const Spacer(),
                        _ExportChoice(
                          label: 'SAFE sRGB',
                          selected: p.colorProfile == 'srgb',
                          accent: AppTheme.cinemaGreen,
                          onTap: () => notifier.updatePolish(
                            p.copyWith(colorProfile: 'srgb'),
                            syncPreview: false,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _ExportChoice(
                          label: 'DISPLAY P3',
                          selected: p.colorProfile == 'p3',
                          accent: AppTheme.cinemaCyan,
                          onTap: () => notifier.updatePolish(
                            p.copyWith(colorProfile: 'p3'),
                            syncPreview: false,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeTrackColor: AppTheme.cinemaAmber,
                      title: Text(
                        s.isId ? 'Simpan Otomatis ke Apple Photos' : 'Auto-Save to Apple Photos',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      value: saveToPhotos,
                      onChanged: (v) => setModal(() => saveToPhotos = v),
                    ),
                    if (liveSt.errorMessage != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.cinemaRed.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.cinemaRed.withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, size: 15, color: AppTheme.cinemaRed),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                liveSt.errorMessage!,
                                style: const TextStyle(color: Colors.white, fontSize: 11.5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (liveSt.busyRendering)
                      ValueListenableBuilder<double>(
                        valueListenable: engine.renderProgress,
                        builder: (_, prog, __) => Column(
                          children: [
                            LinearProgressIndicator(
                              value: prog > 0.02 ? prog : null,
                              backgroundColor: AppTheme.cardDark,
                              color: AppTheme.cinemaAmber,
                              minHeight: 7,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'RENDERING ${(prog * 100).round()}%',
                                  style: AppTheme.monoStyle(color: AppTheme.cinemaAmber, fontSize: 11),
                                ),
                                TextButton(
                                  onPressed: notifier.cancelRender,
                                  child: Text(s.cancel,
                                      style: const TextStyle(color: AppTheme.cinemaRed)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            HapticFeedback.mediumImpact();
                            final out = await notifier.renderCurrentTimeline(
                              saveToPhotos: saveToPhotos,
                              isId: s.isId,
                            );
                            if (!ctx.mounted || out == null) return;
                            Navigator.of(ctx).pop();
                            if (!mounted) return;
                            if (saveToPhotos && !out.savedToPhotos && out.saveError != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.isId
                                        ? 'Export sukses, tapi gagal simpan ke Photos: ${out.saveError}'
                                        : 'Export succeeded, but saving to Photos failed: ${out.saveError}',
                                  ),
                                ),
                              );
                            }
                            await Navigator.of(context).push(
                              CupertinoPageRoute<void>(
                                builder: (_) => VideoPreviewScreen(
                                  videoPath: out.path,
                                  alreadySavedToPhotos: out.savedToPhotos,
                                ),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.cinemaAmber,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.file_upload_outlined, size: 19),
                          label: Text(
                            'EXPORT ${p.resolution.toUpperCase()} · ${p.fps}FPS',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);
    final engine = ref.watch(nativeEngineProvider);
    final selectedClip = st.selectedClip;

    final hasTransitionTarget = _transitionTargetClipId != null &&
        st.timeline.any((c) => c.id == _transitionTargetClipId);

    // Auto-close clip panels if clip was deselected/deleted
    if ((selectedClip == null &&
            (_panel == _ActivePanel.clipColor ||
                _panel == _ActivePanel.clipTransform ||
                _panel == _ActivePanel.clipSpeed ||
                _panel == _ActivePanel.clipAudio)) ||
        (_panel == _ActivePanel.clipTransition && !hasTransitionTarget && selectedClip == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _panel = _ActivePanel.none);
      });
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compactInspectorH = math.min(
              256.0,
              math.max(152.0, constraints.maxHeight - 160.0),
            );
            return Column(
              children: [
            // -----------------------------------------------------------------
            // 1. TOP NLE HEADER BAR (Exports | Spec | Scope | SafeZone | Brain | EXPORT)
            // -----------------------------------------------------------------
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(
                color: AppTheme.backgroundBlack,
                border: Border(bottom: BorderSide(color: AppTheme.hairline, width: 0.7)),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: _openExportsPage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.hairline),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.folder_outlined,
                              size: 14, color: AppTheme.textPrimary),
                          const SizedBox(width: 4),
                          Text(
                            '${st.exports.length}',
                            style: AppTheme.monoStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => setState(() => _panel = _ActivePanel.ratio),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.hairline),
                      ),
                      child: Text(
                        '${st.polish.aspectRatio} · ${st.polish.fps}P',
                        style: AppTheme.monoStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  // DaVinci Resolve Live RGB Scope Toggle
                  _TopIconToggle(
                    icon: Icons.bar_chart_rounded,
                    active: st.showLiveScope,
                    onTap: notifier.toggleLiveScope,
                  ),
                  const SizedBox(width: 4),
                  // Reels / Cinema Safe-Zone Grid Toggle
                  _TopIconToggle(
                    icon: Icons.grid_on_rounded,
                    active: st.showSafeZones,
                    onTap: notifier.toggleSafeZones,
                  ),
                  const SizedBox(width: 4),
                  // AI Brain Settings
                  _TopIconToggle(
                    icon: Icons.psychology_alt_rounded,
                    active: st.hasGeminiKey,
                    onTap: _openBrainPage,
                  ),
                  const SizedBox(width: 8),
                  // Signature Amber EXPORT CTA (CapCut / Premiere Pro!)
                  GestureDetector(
                    onTap: _openExportSheet,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppTheme.cinemaAmber,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        'EXPORT',
                        style: AppTheme.monoStyle(
                          color: Colors.black,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Status / Error toast strip (non-intrusive)
            if (st.statusMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                color: AppTheme.cinemaAmber.withValues(alpha: 0.14),
                child: Row(
                  children: [
                    const CupertinoActivityIndicator(radius: 6, color: AppTheme.cinemaAmber),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        st.statusMessage!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppTheme.cinemaAmber,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (st.errorMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                color: AppTheme.cinemaRed.withValues(alpha: 0.2),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, size: 14, color: AppTheme.cinemaRed),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        st.errorMessage!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                    GestureDetector(
                      onTap: notifier.clearError,
                      child: const Icon(Icons.close, size: 15, color: Colors.white70),
                    ),
                  ],
                ),
              ),

            // -----------------------------------------------------------------
            // 2. LIVE NATIVE AVPLAYER MONITOR (Real-Time Multi-Clip Preview!)
            // -----------------------------------------------------------------
            Expanded(
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (st.timeline.isNotEmpty &&
                        defaultTargetPlatform == TargetPlatform.iOS)
                      const UiKitView(
                        viewType: 'com.cinecut.ios/player_view',
                        creationParamsCodec: StandardMessageCodec(),
                      )
                    else
                      _EmptyMonitorDropzone(
                        isId: s.isId,
                        hasClips: st.timeline.isNotEmpty,
                        onImportClips: () => notifier.importFootageClips(isId: s.isId),
                        onOpenMusicLab: _openMusicLabPage,
                      ),

                    // Reels/TikTok Safe-Zone Guide Overlay
                    if (st.showSafeZones)
                      IgnorePointer(
                        child: CustomPaint(painter: _SafeZonePainter()),
                      ),

                    // DaVinci Resolve Live RGB Parade / IRE Scope Overlay
                    if (st.showLiveScope)
                      Positioned(
                        left: 10,
                        top: 10,
                        child: ValueListenableBuilder<LiveScopeData?>(
                          valueListenable: engine.liveScope,
                          builder: (_, data, __) => LiveScopeOverlay(data: data),
                        ),
                      ),

                    // Live SMPTE Timecode Pill (zero screen rebuilds!)
                    if (st.timeline.isNotEmpty)
                      Positioned(
                        right: 10,
                        bottom: 8,
                        child: ValueListenableBuilder<double>(
                          valueListenable: engine.playheadSec,
                          builder: (_, cur, __) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppTheme.hairline, width: 0.7),
                            ),
                            child: Text(
                              '${_fmtTime(cur, st.polish.fps)} / ${_fmtTime(st.totalTimelineDuration, st.polish.fps)}',
                              style: AppTheme.monoStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // -----------------------------------------------------------------
            // 3. PREMIERE PRO TRANSPORT & RAZOR BAR (Undo/Redo | Play | Step | Split | Zoom)
            // -----------------------------------------------------------------
            Container(
              height: 42,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceDark,
                border: Border.symmetric(
                  horizontal: BorderSide(color: AppTheme.hairline, width: 0.7),
                ),
              ),
              child: Row(
                children: [
                  _TransportBtn(
                    icon: Icons.undo_rounded,
                    enabled: st.canUndo,
                    onTap: notifier.undo,
                  ),
                  _TransportBtn(
                    icon: Icons.redo_rounded,
                    enabled: st.canRedo,
                    onTap: notifier.redo,
                  ),
                  const Spacer(),
                  _TransportBtn(
                    icon: Icons.skip_previous_rounded,
                    enabled: st.timeline.isNotEmpty,
                    onTap: () async {
                      await engine.playerStepFrame(-1);
                      if (st.showLiveScope) {
                        await engine.refreshLiveScope(engine.playheadSec.value);
                      }
                    },
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: engine.isPlaying,
                    builder: (_, playing, __) => GestureDetector(
                      onTap: st.timeline.isEmpty
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              if (playing) {
                                engine.playerPause();
                              } else {
                                engine.playerPlay();
                              }
                            },
                      child: Container(
                        width: 36,
                        height: 30,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: st.timeline.isEmpty
                              ? AppTheme.cardDark
                              : AppTheme.cinemaAmber,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: st.timeline.isEmpty ? AppTheme.textMuted : Colors.black,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  _TransportBtn(
                    icon: Icons.skip_next_rounded,
                    enabled: st.timeline.isNotEmpty,
                    onTap: () async {
                      await engine.playerStepFrame(1);
                      if (st.showLiveScope) {
                        await engine.refreshLiveScope(engine.playheadSec.value);
                      }
                    },
                  ),
                  const Spacer(),
                  // Quick Razor Split at Playhead
                  GestureDetector(
                    onTap: st.timeline.isEmpty
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            final ok = notifier.splitAtPlayhead(engine.playheadSec.value);
                            if (!ok && mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    s.isId
                                        ? 'Geser playhead ke tengah klip untuk membelah (Split).'
                                        : 'Move playhead inside a clip to Split.',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.cardDark,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: AppTheme.hairline),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.content_cut_rounded,
                              size: 13, color: AppTheme.cinemaAmber),
                          const SizedBox(width: 4),
                          Text(
                            'SPLIT',
                            style: AppTheme.monoStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _TransportBtn(
                    icon: Icons.zoom_out_rounded,
                    enabled: st.timelineZoom > 0.6,
                    onTap: () => notifier.setTimelineZoom(st.timelineZoom - 0.3),
                  ),
                  _TransportBtn(
                    icon: Icons.zoom_in_rounded,
                    enabled: st.timelineZoom < 3.0,
                    onTap: () => notifier.setTimelineZoom(st.timelineZoom + 0.3),
                  ),
                ],
              ),
            ),

            // -----------------------------------------------------------------
            // 4. ACTIVE INSPECTOR DRAWER OR 4-TRACK FILMSTRIP MAGNETIC TIMELINE
            //    (Keep NleTimeline mounted via Offstage so scroll position never resets!)
            // -----------------------------------------------------------------
            if (_panel != _ActivePanel.none)
              _buildActivePanel(st, selectedClip, compactInspectorH),
            Offstage(
              offstage: _panel != _ActivePanel.none,
              child: SizedBox(
                height: 196,
                child: NleTimeline(
                  timeline: st.timeline,
                  selectedClipId: st.selectedClipId,
                  music: st.music,
                  polish: st.polish,
                  zoom: st.timelineZoom,
                  playheadSec: engine.playheadSec,
                  isPlaying: engine.isPlaying,
                  onScrub: (sec, {required bool exact}) {
                    engine.playerSeek(sec, exact: exact);
                    if (exact && st.showLiveScope) {
                      engine.refreshLiveScope(sec);
                    }
                  },
                  onSelectClip: notifier.selectClip,
                  onTrimStart: notifier.pushHistoryCheckpoint,
                  onTrimClipLive: (c) =>
                      notifier.updateTimelineClip(c, recordHistory: false),
                  onTrimClipCommit: (c) => notifier.updateTimelineClip(
                    c,
                    recordHistory: false,
                    immediatePreview: true,
                  ),
                  onTapTransition: (clipId) {
                    notifier.selectClip(clipId);
                    setState(() {
                      _transitionTargetClipId = clipId;
                      _panel = _ActivePanel.clipTransition;
                    });
                  },
                  onTapAddMedia: () => notifier.importFootageClips(isId: s.isId),
                  onTapTitleTrack: () => setState(() => _panel = _ActivePanel.title),
                  onTapMusicTrack: _openMusicLabPage,
                  onToggleClipAudioMute: () => notifier.updatePolish(
                    st.polish.copyWith(clipAudioMuted: !st.polish.clipAudioMuted),
                    recordHistory: true,
                  ),
                  onToggleMusicMute: () => notifier.updatePolish(
                    st.polish.copyWith(musicMuted: !st.polish.musicMuted),
                    recordHistory: true,
                  ),
                  onToggleSfxMute: () => notifier.updatePolish(
                    st.polish.copyWith(sfxMuted: !st.polish.sfxMuted),
                    recordHistory: true,
                  ),
                ),
              ),
            ),

            // -----------------------------------------------------------------
            // 5. CONTEXTUAL BOTTOM TOOL DOCK (CapCut × Premiere Pro × DaVinci)
            // -----------------------------------------------------------------
            Container(
              height: 60,
              decoration: const BoxDecoration(
                color: AppTheme.surfaceDark,
                border: Border(top: BorderSide(color: AppTheme.hairline, width: 0.8)),
              ),
              child: selectedClip != null
                  ? _buildClipContextualDock(st, selectedClip, notifier, engine, s)
                  : _buildProjectDock(st, notifier, s),
            ),
          ],
        );
          },
        ),
      ),
    );
  }

  Widget _buildActivePanel(
    CineCutState st,
    TimelineClip? selectedClip,
    double inspectorHeight,
  ) {
    void close() => setState(() => _panel = _ActivePanel.none);

    switch (_panel) {
      case _ActivePanel.aiDirector:
        return AiDirectorPanel(onClose: close, height: inspectorHeight);
      case _ActivePanel.title:
        return TitleTrackPanel(onClose: close, height: inspectorHeight);
      case _ActivePanel.globalLook:
        return GlobalLookPanel(onClose: close);
      case _ActivePanel.ratio:
        return RatioFormatPanel(onClose: close);
      case _ActivePanel.audioMixer:
        return PremiereAudioMixerPanel(
          onClose: close,
          onOpenMusicLab: () {
            close();
            _openMusicLabPage();
          },
        );
      case _ActivePanel.clipColor:
        if (selectedClip == null) return const SizedBox.shrink();
        return DaVinciColorPanel(clip: selectedClip, onClose: close);
      case _ActivePanel.clipTransform:
        if (selectedClip == null) return const SizedBox.shrink();
        return PremiereTransformPanel(clip: selectedClip, onClose: close);
      case _ActivePanel.clipSpeed:
        if (selectedClip == null) return const SizedBox.shrink();
        return SpeedControlPanel(clip: selectedClip, onClose: close);
      case _ActivePanel.clipTransition:
        final matches = st.timeline.where((c) => c.id == _transitionTargetClipId);
        final target = matches.isNotEmpty ? matches.first : selectedClip;
        if (target == null) return const SizedBox.shrink();
        return TransitionPickerPanel(clip: target, onClose: close);
      case _ActivePanel.clipAudio:
        if (selectedClip == null) return const SizedBox.shrink();
        return ClipAudioPanel(clip: selectedClip, onClose: close);
      case _ActivePanel.none:
        return const SizedBox.shrink();
    }
  }

  Widget _buildProjectDock(
    CineCutState st,
    CineCutNotifier notifier,
    AppStrings s,
  ) {
    return ListView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        _DockTool(
          icon: Icons.add_photo_alternate_outlined,
          label: s.isId ? 'Media' : 'Media',
          onTap: () => notifier.importFootageClips(isId: s.isId),
        ),
        _DockTool(
          icon: Icons.auto_fix_high_rounded,
          label: 'AI Cut',
          accent: AppTheme.cinemaAmber,
          active: _panel == _ActivePanel.aiDirector,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.aiDirector ? _ActivePanel.none : _ActivePanel.aiDirector),
        ),
        _DockTool(
          icon: Icons.graphic_eq_rounded,
          label: s.isId ? 'Musik' : 'Music',
          accent: AppTheme.cinemaCyan,
          onTap: _openMusicLabPage,
        ),
        _DockTool(
          icon: Icons.title_rounded,
          label: s.isId ? 'Teks' : 'Text',
          active: _panel == _ActivePanel.title,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.title ? _ActivePanel.none : _ActivePanel.title),
        ),
        _DockTool(
          icon: Icons.palette_outlined,
          label: 'Look',
          active: _panel == _ActivePanel.globalLook,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.globalLook ? _ActivePanel.none : _ActivePanel.globalLook),
        ),
        _DockTool(
          icon: Icons.aspect_ratio_rounded,
          label: 'Ratio',
          active: _panel == _ActivePanel.ratio,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.ratio ? _ActivePanel.none : _ActivePanel.ratio),
        ),
        _DockTool(
          icon: Icons.tune_rounded,
          label: 'Mixer',
          active: _panel == _ActivePanel.audioMixer,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.audioMixer ? _ActivePanel.none : _ActivePanel.audioMixer),
        ),
      ],
    );
  }

  Widget _buildClipContextualDock(
    CineCutState st,
    TimelineClip clip,
    CineCutNotifier notifier,
    dynamic engine,
    AppStrings s,
  ) {
    final idx = st.selectedClipIndex;
    return ListView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      children: [
        _DockTool(
          icon: Icons.keyboard_arrow_left_rounded,
          label: s.isId ? 'Tutup' : 'Back',
          onTap: () {
            notifier.selectClip(null);
            setState(() => _panel = _ActivePanel.none);
          },
        ),
        _DockTool(
          icon: Icons.content_cut_rounded,
          label: 'Split',
          accent: AppTheme.cinemaAmber,
          onTap: () {
            final ok = notifier.splitAtPlayhead(
              engine.playheadSec.value as double,
              requiredClipId: clip.id,
            );
            if (!ok && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    s.isId
                        ? 'Geser playhead ke dalam klip "${clip.name}" untuk Split.'
                        : 'Move playhead inside "${clip.name}" to Split.',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
        ),
        _DockTool(
          icon: Icons.color_lens_outlined,
          label: 'Color',
          accent: AppTheme.cinemaCyan,
          active: _panel == _ActivePanel.clipColor,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.clipColor ? _ActivePanel.none : _ActivePanel.clipColor),
        ),
        _DockTool(
          icon: Icons.speed_rounded,
          label: 'Speed',
          active: _panel == _ActivePanel.clipSpeed,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.clipSpeed ? _ActivePanel.none : _ActivePanel.clipSpeed),
        ),
        if (idx > 0)
          _DockTool(
            icon: Icons.auto_awesome_motion_rounded,
            label: 'Trans',
            active: _panel == _ActivePanel.clipTransition,
            onTap: () => setState(() {
              _transitionTargetClipId = clip.id;
              _panel = _panel == _ActivePanel.clipTransition
                  ? _ActivePanel.none
                  : _ActivePanel.clipTransition;
            }),
          ),
        _DockTool(
          icon: Icons.crop_rotate_rounded,
          label: 'Motion',
          active: _panel == _ActivePanel.clipTransform,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.clipTransform ? _ActivePanel.none : _ActivePanel.clipTransform),
        ),
        _DockTool(
          icon: Icons.volume_up_outlined,
          label: 'Audio',
          active: _panel == _ActivePanel.clipAudio,
          onTap: () => setState(() => _panel =
              _panel == _ActivePanel.clipAudio ? _ActivePanel.none : _ActivePanel.clipAudio),
        ),
        _DockTool(
          icon: Icons.copy_rounded,
          label: 'Dup',
          onTap: notifier.duplicateSelectedClip,
        ),
        if (idx > 0)
          _DockTool(
            icon: Icons.arrow_back_rounded,
            label: 'Left',
            onTap: () => notifier.moveTimelineClip(idx, idx - 1),
          ),
        if (idx >= 0 && idx < st.timeline.length - 1)
          _DockTool(
            icon: Icons.arrow_forward_rounded,
            label: 'Right',
            onTap: () => notifier.moveTimelineClip(idx, idx + 1),
          ),
        _DockTool(
          icon: Icons.delete_outline_rounded,
          label: 'Del',
          accent: AppTheme.cinemaRed,
          onTap: () {
            notifier.removeTimelineClip(clip.id);
            setState(() => _panel = _ActivePanel.none);
          },
        ),
      ],
    );
  }
}

class _EmptyMonitorDropzone extends StatelessWidget {
  final bool isId;
  final bool hasClips;
  final VoidCallback onImportClips;
  final VoidCallback onOpenMusicLab;

  const _EmptyMonitorDropzone({
    required this.isId,
    required this.hasClips,
    required this.onImportClips,
    required this.onOpenMusicLab,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppTheme.cinemaAmber.withValues(alpha: 0.45),
                ),
              ),
              child: const Icon(Icons.movie_edit, color: AppTheme.cinemaAmber, size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              'CINECUT PRO NLE',
              style: AppTheme.monoStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isId
                  ? 'Impor klip CineLens untuk mulai mengedit real-time, atau mulai dari lagu untuk membuat Shot List & Auto-Cut.'
                  : 'Import CineLens clips for real-time editing, or start from a song for Shot List & Auto-Cut.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: onImportClips,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.cinemaAmber,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    isId ? 'Impor Klip' : 'Import Clips',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: onOpenMusicLab,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.cinemaCyan,
                    side: const BorderSide(color: AppTheme.cinemaCyan),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.graphic_eq_rounded, size: 16),
                  label: Text(
                    isId ? 'Musik → Konsep' : 'Music → Concept',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TopIconToggle extends StatelessWidget {
  final IconData icon;
  final bool active;
  final VoidCallback onTap;
  const _TopIconToggle({
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: active
              ? AppTheme.cinemaAmber.withValues(alpha: 0.18)
              : AppTheme.surfaceDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? AppTheme.cinemaAmber : AppTheme.hairline,
            width: 0.8,
          ),
        ),
        child: Icon(
          icon,
          size: 16,
          color: active ? AppTheme.cinemaAmber : AppTheme.textSecondary,
        ),
      ),
    );
  }
}

class _TransportBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  const _TransportBtn({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: enabled
          ? () {
              HapticFeedback.selectionClick();
              onTap();
            }
          : null,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      icon: Icon(
        icon,
        size: 19,
        color: enabled ? AppTheme.textPrimary : AppTheme.textMuted.withValues(alpha: 0.4),
      ),
    );
  }
}

class _DockTool extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? accent;
  final bool active;
  final VoidCallback onTap;

  const _DockTool({
    required this.icon,
    required this.label,
    this.accent,
    this.active = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final col = active
        ? AppTheme.cinemaAmber
        : (accent ?? AppTheme.textPrimary);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 58,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.cinemaAmber.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: col),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.monoStyle(
                color: col,
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  const _ExportChoice({
    required this.label,
    required this.selected,
    this.accent = AppTheme.cinemaAmber,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.18) : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? accent : AppTheme.hairline),
        ),
        child: Text(
          label,
          style: AppTheme.monoStyle(
            color: selected ? accent : AppTheme.textSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _SafeZonePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppTheme.cinemaAmber.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    // Rule of thirds + social UI safe area rectangle
    canvas.drawRect(
      Rect.fromLTRB(
        size.width * 0.08,
        size.height * 0.12,
        size.width * 0.84,
        size.height * 0.80,
      ),
      p,
    );
    final third = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 0.6;
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), third);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), third);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), third);
    canvas.drawLine(Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), third);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
