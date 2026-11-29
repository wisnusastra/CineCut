import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';

/// Real Premiere Pro × CapCut Multi-Track Magnetic Timeline:
/// - Fixed Center Cinema Amber Playhead
/// - Moving Time Ruler + Beat Grid + Amber DROP flag
/// - Track T1 (Text/Title), Track V1 (6-frame Filmstrip + Direct Edge Trim Handles + ◇ Transitions),
///   Track A1 (Stretched Cyan Music Waveform + Beats), Track A2 (Cinema SFX markers)
/// - Left Track Mute Headers (Premiere Pro style)
class NleTimeline extends StatefulWidget {
  final List<TimelineClip> timeline;
  final String? selectedClipId;
  final MusicAnalysis? music;
  final GlobalPolish polish;
  final double zoom;
  final ValueNotifier<double> playheadSec;
  final ValueNotifier<bool> isPlaying;
  final void Function(double seconds, {required bool exact}) onScrub;
  final void Function(String? clipId) onSelectClip;
  final VoidCallback onTrimStart;
  final void Function(TimelineClip clip) onTrimClipLive;
  final void Function(TimelineClip clip) onTrimClipCommit;
  final void Function(String clipId) onTapTransition;
  final VoidCallback onTapAddMedia;
  final VoidCallback onTapTitleTrack;
  final VoidCallback onTapMusicTrack;
  final VoidCallback onToggleClipAudioMute;
  final VoidCallback onToggleMusicMute;
  final VoidCallback onToggleSfxMute;

  const NleTimeline({
    super.key,
    required this.timeline,
    required this.selectedClipId,
    required this.music,
    required this.polish,
    required this.zoom,
    required this.playheadSec,
    required this.isPlaying,
    required this.onScrub,
    required this.onSelectClip,
    required this.onTrimStart,
    required this.onTrimClipLive,
    required this.onTrimClipCommit,
    required this.onTapTransition,
    required this.onTapAddMedia,
    required this.onTapTitleTrack,
    required this.onTapMusicTrack,
    required this.onToggleClipAudioMute,
    required this.onToggleMusicMute,
    required this.onToggleSfxMute,
  });

  @override
  State<NleTimeline> createState() => _NleTimelineState();
}

class _NleTimelineState extends State<NleTimeline> {
  final ScrollController _scroll = ScrollController();
  bool _userDragging = false;
  bool _isTrimming = false;
  bool _syncingFromPlayer = false;

  double get _pxPerSec => 52.0 * widget.zoom;

  @override
  void initState() {
    super.initState();
    widget.playheadSec.addListener(_onPlayerTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = safeClampDouble(
        widget.playheadSec.value * _pxPerSec,
        0.0,
        _scroll.position.maxScrollExtent,
      );
      _syncingFromPlayer = true;
      _scroll.jumpTo(target);
      _syncingFromPlayer = false;
    });
  }

  @override
  void didUpdateWidget(covariant NleTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playheadSec != widget.playheadSec) {
      oldWidget.playheadSec.removeListener(_onPlayerTick);
      widget.playheadSec.addListener(_onPlayerTick);
    }
    if (oldWidget.zoom != widget.zoom && _scroll.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final target = safeClampDouble(
          widget.playheadSec.value * _pxPerSec,
          0.0,
          _scroll.position.maxScrollExtent,
        );
        _syncingFromPlayer = true;
        _scroll.jumpTo(target);
        _syncingFromPlayer = false;
      });
    }
  }

  @override
  void dispose() {
    widget.playheadSec.removeListener(_onPlayerTick);
    _scroll.dispose();
    super.dispose();
  }

  void _onPlayerTick() {
    if (_userDragging || _isTrimming || !_scroll.hasClients) return;
    final target = safeClampDouble(
      widget.playheadSec.value * _pxPerSec,
      0.0,
      _scroll.position.maxScrollExtent,
    );
    if ((_scroll.offset - target).abs() > 1.0) {
      _syncingFromPlayer = true;
      _scroll.jumpTo(target);
      _syncingFromPlayer = false;
    }
  }

  bool _handleScrollNotification(ScrollNotification n) {
    if (_syncingFromPlayer || _isTrimming) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _userDragging = true;
    } else if (n is ScrollUpdateNotification && _userDragging) {
      final sec = safeClampDouble(_scroll.offset / _pxPerSec, 0.0, _totalDur);
      widget.onScrub(sec, exact: false);
    } else if (n is ScrollEndNotification && _userDragging) {
      _userDragging = false;
      final sec = safeClampDouble(_scroll.offset / _pxPerSec, 0.0, _totalDur);
      widget.onScrub(sec, exact: true);
    }
    return false;
  }

  double get _totalDur =>
      widget.timeline.fold<double>(0.0, (s, c) => s + c.timelineDuration);

  @override
  Widget build(BuildContext context) {
    const headerW = 38.0;
    final totalDur = math.max(_totalDur, 1.0);

    return Container(
      color: const Color(0xFF0C0C10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportW = math.max(120.0, constraints.maxWidth - headerW);
          final halfLead = viewportW * 0.5;
          final timelineContentW = math.max(totalDur * _pxPerSec, 120.0);

          return Row(
            children: [
              // Left Premiere Pro Track Headers (Mute / Track labels)
              Container(
                width: headerW,
                decoration: const BoxDecoration(
                  color: AppTheme.surfaceDark,
                  border: Border(right: BorderSide(color: AppTheme.hairline, width: 0.8)),
                ),
                child: Column(
                  children: [
                    // Ruler corner
                    const SizedBox(height: 24),
                    // T1 Text Track header
                    const _TrackHeaderCell(
                      label: 'T1',
                      height: 26,
                      color: AppTheme.cinemaAmber,
                    ),
                    // V1 Video Track header (with Clip Audio mute toggle)
                    _TrackHeaderCell(
                      label: 'V1',
                      height: 62,
                      color: AppTheme.textPrimary,
                      muted: widget.polish.clipAudioMuted,
                      onTapMute: widget.onToggleClipAudioMute,
                    ),
                    // A1 Music Track header
                    _TrackHeaderCell(
                      label: 'A1',
                      height: 38,
                      color: AppTheme.cinemaCyan,
                      muted: widget.polish.musicMuted,
                      onTapMute: widget.onToggleMusicMute,
                    ),
                    // A2 SFX Track header
                    _TrackHeaderCell(
                      label: 'A2',
                      height: 24,
                      color: AppTheme.cinemaGreen,
                      muted: widget.polish.sfxMuted || !widget.polish.enableSfx,
                      compactHorizontal: true,
                      onTapMute: widget.onToggleSfxMute,
                    ),
                  ],
                ),
              ),

              // Main Scrollable Multi-Track Canvas with Fixed Center Playhead!
              Expanded(
                child: GestureDetector(
                  onTap: () => widget.onSelectClip(null),
                  child: Stack(
                    children: [
                      NotificationListener<ScrollNotification>(
                        onNotification: _handleScrollNotification,
                        child: SingleChildScrollView(
                          controller: _scroll,
                          scrollDirection: Axis.horizontal,
                          physics: _isTrimming
                              ? const NeverScrollableScrollPhysics()
                              : const ClampingScrollPhysics(),
                          child: SizedBox(
                            width: halfLead + timelineContentW + 68 + halfLead,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 1. Time Ruler + Beat Grid + DROP Flag
                                SizedBox(
                                  height: 24,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: halfLead),
                                    child: CustomPaint(
                                      size: Size(timelineContentW + 40, 24),
                                      painter: _TimeRulerPainter(
                                        totalSec: totalDur,
                                        pxPerSec: _pxPerSec,
                                        music: widget.music,
                                        musicStartSec: widget.polish.musicStartSec,
                                      ),
                                    ),
                                  ),
                                ),

                                // 2. Track T1 — Title / Text Bar
                                SizedBox(
                                  height: 26,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: halfLead),
                                    child: _buildTitleTrack(timelineContentW, totalDur),
                                  ),
                                ),

                                // 3. Track V1 — Main Video Filmstrip + Edge Trim Handles + ◇ Transitions
                                SizedBox(
                                  height: 62,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: halfLead),
                                    child: _buildVideoTrack(timelineContentW),
                                  ),
                                ),

                                // 4. Track A1 — Stretched Music Waveform + Beat Ticks
                                SizedBox(
                                  height: 38,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: halfLead),
                                    child: _buildMusicTrack(timelineContentW, totalDur),
                                  ),
                                ),

                                // 5. Track A2 — Cinema SFX Cues (Sub-Bass Riser + Whoosh)
                                SizedBox(
                                  height: 24,
                                  child: Padding(
                                    padding: EdgeInsets.only(left: halfLead),
                                    child: _buildSfxTrack(timelineContentW),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // Fixed Center Cinema Amber Vertical Playhead Line + Diamond Handle!
                      Positioned(
                        left: halfLead - 6,
                        top: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          child: SizedBox(
                            width: 12,
                            child: Column(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.cinemaAmber,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    width: 1.8,
                                    color: AppTheme.cinemaAmber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTitleTrack(double width, double totalDur) {
    final p = widget.polish;
    final active = p.titleStyle != 'none' &&
        (p.titleText.trim().isNotEmpty || p.titleSubtitle.trim().isNotEmpty);
    if (!active) {
      return GestureDetector(
        onTap: widget.onTapTitleTrack,
        child: Container(
          width: width,
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppTheme.hairline.withValues(alpha: 0.5)),
          ),
          child: Text(
            '+ T1 TITLE / LOWER THIRD',
            style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 8),
          ),
        ),
      );
    }

    final safeStart = safeClampDouble(p.titleStartSec, 0.0, math.max(0.0, totalDur - 0.1));
    final safeEnd = safeClampDouble(p.titleEndSec, math.min(totalDur, safeStart + 0.1), totalDur);
    final startX = safeStart * _pxPerSec;
    final barW = math.max(
      36.0,
      math.min(width - startX, math.max(0.1, safeEnd - safeStart) * _pxPerSec),
    );
    return SizedBox(
      width: width,
      child: Stack(
        children: [
          Positioned(
            left: startX,
            top: 2,
            bottom: 2,
            width: barW,
            child: GestureDetector(
              onTap: widget.onTapTitleTrack,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: AppTheme.cinemaAmber.withValues(alpha: 0.24),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: AppTheme.cinemaAmber, width: 0.9),
                ),
                child: Text(
                  'T · ${p.titleText.isNotEmpty ? p.titleText : p.titleStyle.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.monoStyle(
                    color: AppTheme.cinemaAmber,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoTrack(double timelineContentW) {
    if (widget.timeline.isEmpty) {
      return GestureDetector(
        onTap: widget.onTapAddMedia,
        child: Container(
          width: 150,
          margin: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.cardDark,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.cinemaAmber.withValues(alpha: 0.6)),
          ),
          child: Text(
            '+ ADD CLIPS',
            style: AppTheme.monoStyle(
              color: AppTheme.cinemaAmber,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      );
    }

    // Build exact time-proportional clip blocks (0px horizontal gap so V1 matches Ruler, T1, A1, A2, & Playhead!)
    final clipWidgets = <Widget>[];
    final transitionOverlays = <Widget>[];
    var cursorX = 0.0;

    for (var i = 0; i < widget.timeline.length; i++) {
      final clip = widget.timeline[i];
      final selected = clip.id == widget.selectedClipId;
      final clipW = math.max(4.0, clip.timelineDuration * _pxPerSec);

      clipWidgets.add(
        _FilmstripClipBlock(
          key: ValueKey<String>(clip.id),
          clip: clip,
          width: clipW,
          pxPerSec: _pxPerSec,
          selected: selected,
          onTap: () {
            HapticFeedback.selectionClick();
            widget.onSelectClip(selected ? null : clip.id);
          },
          onTrimStart: () {
            if (mounted) setState(() => _isTrimming = true);
            widget.onTrimStart();
          },
          onTrimLive: widget.onTrimClipLive,
          onTrimCommit: (updated) {
            if (mounted) setState(() => _isTrimming = false);
            widget.onTrimClipCommit(updated);
          },
          onTrimCancel: () {
            if (mounted) setState(() => _isTrimming = false);
          },
        ),
      );

      cursorX += clipW;

      // Transition Diamond Button ◇ overlaid centered on clip boundary (zero horizontal shift!)
      if (i < widget.timeline.length - 1) {
        final nextClip = widget.timeline[i + 1];
        final hasTrans = nextClip.transition != 'hard_cut';
        final boundaryX = cursorX;
        transitionOverlays.add(
          Positioned(
            left: boundaryX - 11,
            top: 19,
            width: 22,
            height: 24,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onTapTransition(nextClip.id);
              },
              child: Center(
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: hasTrans ? AppTheme.cinemaCyan : AppTheme.cardDark,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: hasTrans ? Colors.white : AppTheme.hairline,
                      width: 1.0,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black54,
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Icon(
                    hasTrans ? Icons.auto_awesome_rounded : Icons.compare_arrows_rounded,
                    size: 11,
                    color: hasTrans ? Colors.black : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    final trackW = math.max(timelineContentW, cursorX) + 56.0;
    return SizedBox(
      width: trackW,
      height: 62,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 4,
            height: 54,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ...clipWidgets,
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.onTapAddMedia();
                    },
                    child: Container(
                      width: 44,
                      height: 52,
                      decoration: BoxDecoration(
                        color: AppTheme.cardDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.hairline),
                      ),
                      child: const Icon(Icons.add_rounded, color: AppTheme.cinemaAmber, size: 22),
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...transitionOverlays,
        ],
      ),
    );
  }

  Widget _buildMusicTrack(double width, double totalDur) {
    final m = widget.music;
    if (m == null) {
      return GestureDetector(
        onTap: widget.onTapMusicTrack,
        child: Container(
          width: width,
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppTheme.hairline.withValues(alpha: 0.5)),
          ),
          child: Text(
            '+ A1 ADD MUSIC / EXTRACT FROM VIDEO',
            style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 8.5),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: widget.onTapMusicTrack,
      child: Opacity(
        opacity: widget.polish.musicMuted ? 0.35 : 1.0,
        child: Container(
          width: width,
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: AppTheme.cinemaCyan.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: AppTheme.cinemaCyan.withValues(alpha: 0.5),
              width: 0.8,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              CustomPaint(
                size: Size(width, 32),
                painter: _TimelineWaveformPainter(
                  music: m,
                  totalDur: totalDur,
                  musicStartSec: widget.polish.musicStartSec,
                ),
              ),
              Positioned(
                left: 6,
                top: 2,
                child: Text(
                  '♪ ${m.name} (${m.bpm.round()} BPM)',
                  style: AppTheme.monoStyle(
                    color: AppTheme.cinemaCyan,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSfxTrack(double width) {
    final active = widget.polish.enableSfx && !widget.polish.sfxMuted;
    final cues = <Widget>[];
    var cursor = 0.0;
    for (final c in widget.timeline) {
      if (c.isDropCue && cursor >= 1.2) {
        final x = math.max(0.0, (cursor - 1.45) * _pxPerSec);
        cues.add(Positioned(
          left: x,
          top: 3,
          bottom: 3,
          width: math.max(46.0, 1.45 * _pxPerSec),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: AppTheme.cinemaAmber.withValues(alpha: active ? 0.25 : 0.08),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: AppTheme.cinemaAmber.withValues(alpha: active ? 0.85 : 0.25),
              ),
            ),
            child: Text(
              'SUB RISER',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.monoStyle(
                color: AppTheme.cinemaAmber,
                fontSize: 7.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ));
      } else if ((c.transition == 'flash' || c.transition == 'dissolve' || c.transition == 'zoom_in') &&
          cursor > 0.4) {
        final x = math.max(0.0, (cursor - 0.25) * _pxPerSec);
        cues.add(Positioned(
          left: x,
          top: 4,
          bottom: 4,
          width: math.max(32.0, 0.5 * _pxPerSec),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.cinemaGreen.withValues(alpha: active ? 0.24 : 0.08),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: AppTheme.cinemaGreen.withValues(alpha: active ? 0.8 : 0.25),
              ),
            ),
            child: Text(
              'SFX',
              style: AppTheme.monoStyle(color: AppTheme.cinemaGreen, fontSize: 7),
            ),
          ),
        ));
      }
      cursor += c.timelineDuration;
    }

    return SizedBox(
      width: width,
      child: Stack(
        children: cues.isEmpty
            ? [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    active ? 'A2 · AUTO CINEMA SFX READY' : 'A2 · SFX MUTED',
                    style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 7.5),
                  ),
                ),
              ]
            : cues,
      ),
    );
  }
}

class _TrackHeaderCell extends StatelessWidget {
  final String label;
  final double height;
  final Color color;
  final bool muted;
  final bool compactHorizontal;
  final VoidCallback? onTapMute;

  const _TrackHeaderCell({
    required this.label,
    required this.height,
    required this.color,
    this.muted = false,
    this.compactHorizontal = false,
    this.onTapMute,
  });

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      maxLines: 1,
      style: AppTheme.monoStyle(
        color: muted ? AppTheme.textMuted : color,
        fontSize: 8.5,
        fontWeight: FontWeight.w800,
      ),
    );
    final muteIcon = onTapMute != null
        ? Icon(
            muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            size: 11,
            color: muted ? AppTheme.cinemaRed : AppTheme.textMuted,
          )
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapMute == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTapMute!();
            },
      child: SizedBox(
        height: height,
        child: compactHorizontal
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  labelText,
                  if (muteIcon != null) ...[
                    const SizedBox(width: 2),
                    muteIcon,
                  ],
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  labelText,
                  if (muteIcon != null) muteIcon,
                ],
              ),
      ),
    );
  }
}

class _FilmstripClipBlock extends StatefulWidget {
  final TimelineClip clip;
  final double width;
  final double pxPerSec;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onTrimStart;
  final void Function(TimelineClip updated) onTrimLive;
  final void Function(TimelineClip updated) onTrimCommit;
  final VoidCallback onTrimCancel;

  const _FilmstripClipBlock({
    super.key,
    required this.clip,
    required this.width,
    required this.pxPerSec,
    required this.selected,
    required this.onTap,
    required this.onTrimStart,
    required this.onTrimLive,
    required this.onTrimCommit,
    required this.onTrimCancel,
  });

  @override
  State<_FilmstripClipBlock> createState() => _FilmstripClipBlockState();
}

class _FilmstripClipBlockState extends State<_FilmstripClipBlock> {
  TimelineClip? _trimDraft;

  @override
  Widget build(BuildContext context) {
    final c = _trimDraft ?? widget.clip;
    final frames = c.filmstripPaths.isNotEmpty
        ? c.filmstripPaths
        : (c.thumbPath.isNotEmpty ? [c.thumbPath] : const <String>[]);
    final tileCount = math.max(1, (widget.width / 38.0).ceil());

    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: widget.width,
        height: 54,
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: widget.selected
                ? AppTheme.cinemaAmber
                : c.isDropCue
                    ? AppTheme.cinemaAmber.withValues(alpha: 0.65)
                    : AppTheme.hairline,
            width: widget.selected ? 2.0 : 0.9,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Multi-thumbnail continuous Filmstrip!
            if (frames.isNotEmpty)
              Row(
                children: [
                  for (var i = 0; i < tileCount; i++)
                    Expanded(
                      child: _SafeThumb(
                        path: frames[(i * frames.length ~/ tileCount)
                            .clamp(0, frames.length - 1)],
                      ),
                    ),
                ],
              ),
            // Dark gradient for readable metadata
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.68),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.72),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            // Top badges (Name, Color Grade dot, Drop badge)
            Positioned(
              left: widget.selected ? 16 : 5,
              right: widget.selected ? 16 : 5,
              top: 3,
              child: Row(
                children: [
                  if (c.hasColorGrade)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: const BoxDecoration(
                        color: AppTheme.cinemaCyan,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Expanded(
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.monoStyle(
                        color: Colors.white,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (c.isDropCue)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppTheme.cinemaAmber,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        'DROP',
                        style: AppTheme.monoStyle(
                          color: Colors.black,
                          fontSize: 7,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Bottom duration + speed badge
            Positioned(
              left: widget.selected ? 16 : 5,
              right: widget.selected ? 16 : 5,
              bottom: 3,
              child: Text(
                '${c.timelineDuration.toStringAsFixed(1)}s${(c.speed - 1.0).abs() > 0.04 ? ' · ${c.speed.toStringAsFixed(1)}×' : ''}${c.hasTransform ? ' · Z' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.monoStyle(
                  color: AppTheme.cinemaAmber,
                  fontSize: 8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            // Direct Draggable Left & Right Trim Handles (when selected — CapCut/Premiere!)
            if (widget.selected && widget.width >= 26.0) ...[
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: math.min(18.0, math.max(10.0, widget.width * 0.25)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    HapticFeedback.selectionClick();
                    _trimDraft = widget.clip;
                    widget.onTrimStart();
                  },
                  onHorizontalDragUpdate: (d) {
                    final cur = _trimDraft ?? widget.clip;
                    final dtSrc = (d.delta.dx / widget.pxPerSec) * cur.speed;
                    final maxStart = math.max(0.0, cur.sourceEnd - 0.20);
                    final nextStart = safeClampDouble(
                      cur.sourceStart + dtSrc,
                      0.0,
                      maxStart,
                    );
                    final next = cur.copyWith(sourceStart: nextStart);
                    setState(() => _trimDraft = next);
                    widget.onTrimLive(next);
                  },
                  onHorizontalDragEnd: (_) {
                    final committed = _trimDraft;
                    setState(() => _trimDraft = null);
                    if (committed != null) {
                      widget.onTrimCommit(committed);
                    } else {
                      widget.onTrimCancel();
                    }
                  },
                  onHorizontalDragCancel: () {
                    setState(() => _trimDraft = null);
                    widget.onTrimCancel();
                  },
                  child: Container(
                    color: AppTheme.cinemaAmber,
                    alignment: Alignment.center,
                    child: Container(
                      width: 2.2,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: math.min(18.0, math.max(10.0, widget.width * 0.25)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) {
                    HapticFeedback.selectionClick();
                    _trimDraft = widget.clip;
                    widget.onTrimStart();
                  },
                  onHorizontalDragUpdate: (d) {
                    final cur = _trimDraft ?? widget.clip;
                    final dtSrc = (d.delta.dx / widget.pxPerSec) * cur.speed;
                    final minEnd = math.min(cur.sourceDuration, cur.sourceStart + 0.20);
                    final nextEnd = safeClampDouble(
                      cur.sourceEnd + dtSrc,
                      minEnd,
                      cur.sourceDuration,
                    );
                    final next = cur.copyWith(sourceEnd: nextEnd);
                    setState(() => _trimDraft = next);
                    widget.onTrimLive(next);
                  },
                  onHorizontalDragEnd: (_) {
                    final committed = _trimDraft;
                    setState(() => _trimDraft = null);
                    if (committed != null) {
                      widget.onTrimCommit(committed);
                    } else {
                      widget.onTrimCancel();
                    }
                  },
                  onHorizontalDragCancel: () {
                    setState(() => _trimDraft = null);
                    widget.onTrimCancel();
                  },
                  child: Container(
                    color: AppTheme.cinemaAmber,
                    alignment: Alignment.center,
                    child: Container(
                      width: 2.2,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SafeThumb extends StatelessWidget {
  final String path;
  const _SafeThumb({required this.path});

  @override
  Widget build(BuildContext context) {
    if (path.isEmpty) return const SizedBox.shrink();
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}

class _TimeRulerPainter extends CustomPainter {
  final double totalSec;
  final double pxPerSec;
  final MusicAnalysis? music;
  final double musicStartSec;

  const _TimeRulerPainter({
    required this.totalSec,
    required this.pxPerSec,
    required this.music,
    required this.musicStartSec,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final tickPaint = Paint()
      ..color = AppTheme.hairline
      ..strokeWidth = 0.8;

    final step = pxPerSec < 36 ? 5 : (pxPerSec > 85 ? 1 : 2);
    final maxSec = totalSec.ceil() + 2;
    for (var s = 0; s <= maxSec; s++) {
      final x = s * pxPerSec;
      if (x > size.width) break;
      final isMajor = s % step == 0;
      canvas.drawLine(
        Offset(x, isMajor ? 12 : 17),
        Offset(x, size.height),
        tickPaint,
      );
      if (isMajor) {
        final mins = (s ~/ 60).toString().padLeft(2, '0');
        final secs = (s % 60).toString().padLeft(2, '0');
        final tp = TextPainter(
          text: TextSpan(
            text: '$mins:$secs',
            style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 8),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 2, 1));
      }
    }

    // Music Beat Dots & DROP diamond shifted accurately by musicStartSec!
    final m = music;
    if (m != null) {
      final beatDot = Paint()..color = AppTheme.cinemaCyan.withValues(alpha: 0.75);
      for (final b in m.beats) {
        final shifted = b - musicStartSec;
        if (shifted < 0.0) continue;
        final bx = shifted * pxPerSec;
        if (bx > size.width) break;
        canvas.drawCircle(Offset(bx, size.height - 3), 1.6, beatDot);
      }
      final dropShifted = m.dropSec - musicStartSec;
      final dropX = dropShifted * pxPerSec;
      if (dropShifted >= 0.0 && dropX <= size.width) {
        final flag = Path()
          ..moveTo(dropX, 11)
          ..lineTo(dropX + 5, 16)
          ..lineTo(dropX, 21)
          ..lineTo(dropX - 5, 16)
          ..close();
        canvas.drawPath(flag, Paint()..color = AppTheme.cinemaAmber);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TimeRulerPainter oldDelegate) =>
      oldDelegate.totalSec != totalSec ||
      oldDelegate.pxPerSec != pxPerSec ||
      oldDelegate.music != music ||
      oldDelegate.musicStartSec != musicStartSec;
}

class _TimelineWaveformPainter extends CustomPainter {
  final MusicAnalysis music;
  final double totalDur;
  final double musicStartSec;

  const _TimelineWaveformPainter({
    required this.music,
    required this.totalDur,
    required this.musicStartSec,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final wave = music.waveform;
    if (wave.isEmpty || size.width <= 4) return;
    final barPaint = Paint()..color = AppTheme.cinemaCyan.withValues(alpha: 0.52);
    final mDur = math.max(0.5, music.duration);
    final barCount = math.max(16, (size.width / 4.0).floor());
    final stepW = size.width / barCount;

    for (var i = 0; i < barCount; i++) {
      final sec = musicStartSec + (i / barCount) * totalDur;
      if (sec > mDur) break;
      final idx = ((sec / mDur) * (wave.length - 1)).round().clamp(0, wave.length - 1);
      final h = (wave[idx].clamp(0.1, 1.0)) * (size.height * 0.72);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(i * stepW + stepW * 0.5, size.height * 0.58),
            width: math.max(1.5, stepW * 0.55),
            height: h,
          ),
          const Radius.circular(1.5),
        ),
        barPaint,
      );
    }

    // Highlight Beat Drop line on A1 track
    final dropLocal = music.dropSec - musicStartSec;
    if (dropLocal >= 0 && dropLocal <= totalDur) {
      final dx = (dropLocal / math.max(0.1, totalDur)) * size.width;
      canvas.drawLine(
        Offset(dx, 0),
        Offset(dx, size.height),
        Paint()
          ..color = AppTheme.cinemaAmber
          ..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineWaveformPainter oldDelegate) =>
      oldDelegate.music != music ||
      oldDelegate.totalDur != totalDur ||
      oldDelegate.musicStartSec != musicStartSec;
}
