import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';
import '../providers/cinecut_provider.dart';

const kDaVinciLooks = <(String id, String label, Color dot)>[
  ('none', 'RAW / OFF', AppTheme.textMuted),
  ('teal_orange', 'TEAL & ORNG', Color(0xFFE58E3C)),
  ('blue_hour', 'BLUE HOUR', Color(0xFF4BA3FF)),
  ('metro_teal', 'METRO TEAL', Color(0xFF28B5B5)),
  ('kodak_2383', 'KODAK 2383', Color(0xFFD9A05B)),
  ('fuji_chrome', 'FUJI CHROME', Color(0xFF56C296)),
  ('noir_bw', 'NOIR B&W', Color(0xFFD0D0D5)),
  ('vintage_warm', 'VINTAGE', Color(0xFFE3B778)),
];

/// Compact NLE Bottom Panel Container — sits over the timeline while keeping
/// the Live AVPlayer Video Monitor visible above!
class NleInspectorFrame extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final VoidCallback onClose;
  final double height;
  final Widget child;

  const NleInspectorFrame({
    super.key,
    required this.title,
    this.trailing,
    required this.onClose,
    this.height = 256,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: AppTheme.surfaceDark,
        border: Border(top: BorderSide(color: AppTheme.cinemaAmber, width: 1.0)),
      ),
      child: Column(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTheme.hairline, width: 0.7)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (trailing != null) ...[
                  trailing!,
                  const SizedBox(width: 8),
                ],
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onClose();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(Icons.check_rounded,
                        size: 15, color: AppTheme.cinemaAmber),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 1. DAVINCI RESOLVE PER-CLIP COLOR GRADING PANEL (PRIMARY | LIFT-GAMMA-GAIN | LUT)
// ----------------------------------------------------------------------------

class DaVinciColorPanel extends ConsumerStatefulWidget {
  final TimelineClip clip;
  final VoidCallback onClose;
  const DaVinciColorPanel({
    super.key,
    required this.clip,
    required this.onClose,
  });

  @override
  ConsumerState<DaVinciColorPanel> createState() => _DaVinciColorPanelState();
}

class _DaVinciColorPanelState extends ConsumerState<DaVinciColorPanel> {
  int _subTab = 0; // 0: Primary, 1: Lift/Gamma/Gain, 2: Cinema LUT

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final notifier = ref.read(cineCutProvider.notifier);
    final c = widget.clip;

    return NleInspectorFrame(
      title: s.isId ? 'DaVinci Color · ${c.name}' : 'DaVinci Color · ${c.name}',
      onClose: widget.onClose,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () {
              HapticFeedback.mediumImpact();
              notifier.applyColorToAllClips(c);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    s.isId
                        ? 'Color grade diterapkan ke semua klip!'
                        : 'Color grade applied to all clips!',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.cinemaCyan.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.cinemaCyan, width: 0.7),
              ),
              child: Text(
                s.isId ? 'APPLY ALL' : 'APPLY ALL',
                style: AppTheme.monoStyle(
                  color: AppTheme.cinemaCyan,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              notifier.updateTimelineClip(c.resetColor(), recordHistory: true, immediatePreview: true);
            },
            child: Text(
              'RESET',
              style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9),
            ),
          ),
        ],
      ),
      child: Column(
        children: [
          // DaVinci Sub-Tabs
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                for (final t in const [(0, 'PRIMARY'), (1, 'LIFT / GAMMA / GAIN'), (2, 'CINEMA LUT')])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _MiniPill(
                      label: t.$2,
                      selected: _subTab == t.$1,
                      onTap: () => setState(() => _subTab = t.$1),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _subTab == 0
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    children: [
                      _GradeSlider(
                        label: 'EXPOSURE',
                        value: c.exposure,
                        min: -2.0,
                        max: 2.0,
                        display: '${c.exposure >= 0 ? '+' : ''}${c.exposure.toStringAsFixed(2)} EV',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(exposure: v)),
                      ),
                      _GradeSlider(
                        label: 'CONTRAST',
                        value: c.contrast,
                        min: -0.5,
                        max: 0.5,
                        display: '${(c.contrast * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(contrast: v)),
                      ),
                      _GradeSlider(
                        label: 'SATURATION',
                        value: c.saturation,
                        min: -1.0,
                        max: 1.0,
                        display: '${(c.saturation * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(saturation: v)),
                      ),
                      _GradeSlider(
                        label: 'TEMP (K)',
                        value: c.temperature,
                        min: -1.0,
                        max: 1.0,
                        display: '${(c.temperature * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(temperature: v)),
                      ),
                      _GradeSlider(
                        label: 'TINT',
                        value: c.tint,
                        min: -1.0,
                        max: 1.0,
                        display: '${(c.tint * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(tint: v)),
                      ),
                      _GradeSlider(
                        label: 'HIGHLIGHTS',
                        value: c.highlights,
                        min: -1.0,
                        max: 1.0,
                        display: '${(c.highlights * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(highlights: v)),
                      ),
                      _GradeSlider(
                        label: 'SHADOWS',
                        value: c.shadows,
                        min: -1.0,
                        max: 1.0,
                        display: '${(c.shadows * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(shadows: v)),
                      ),
                      _GradeSlider(
                        label: 'SHARPEN',
                        value: c.sharpen,
                        min: 0.0,
                        max: 1.0,
                        display: '${(c.sharpen * 100).round()}',
                        onChangeStart: notifier.pushHistoryCheckpoint,
                        onChanged: (v) => notifier.updateTimelineClip(c.copyWith(sharpen: v)),
                      ),
                    ],
                  )
                : _subTab == 1
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                        children: [
                          _GradeSlider(
                            label: 'LIFT (SHADOWS)',
                            value: c.lift,
                            min: -0.25,
                            max: 0.25,
                            display: c.lift.toStringAsFixed(2),
                            onChangeStart: notifier.pushHistoryCheckpoint,
                            onChanged: (v) => notifier.updateTimelineClip(c.copyWith(lift: v)),
                          ),
                          _GradeSlider(
                            label: 'GAMMA (MIDS)',
                            value: c.gamma,
                            min: -0.4,
                            max: 0.4,
                            display: c.gamma.toStringAsFixed(2),
                            onChangeStart: notifier.pushHistoryCheckpoint,
                            onChanged: (v) => notifier.updateTimelineClip(c.copyWith(gamma: v)),
                          ),
                          _GradeSlider(
                            label: 'GAIN (HIGHS)',
                            value: c.gain,
                            min: -0.4,
                            max: 0.4,
                            display: c.gain.toStringAsFixed(2),
                            onChangeStart: notifier.pushHistoryCheckpoint,
                            onChanged: (v) => notifier.updateTimelineClip(c.copyWith(gain: v)),
                          ),
                        ],
                      )
                    : ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                        children: [
                          for (final look in kDaVinciLooks)
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                notifier.updateTimelineClip(
                                  c.copyWith(lutPreset: look.$1),
                                  recordHistory: true,
                                  immediatePreview: true,
                                );
                              },
                              child: Container(
                                width: 92,
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: c.lutPreset == look.$1
                                      ? AppTheme.cinemaAmber.withValues(alpha: 0.16)
                                      : AppTheme.cardDark,
                                  borderRadius: BorderRadius.circular(11),
                                  border: Border.all(
                                    color: c.lutPreset == look.$1
                                        ? AppTheme.cinemaAmber
                                        : AppTheme.hairline,
                                  ),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: look.$3,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      look.$2,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      style: AppTheme.monoStyle(
                                        color: c.lutPreset == look.$1
                                            ? AppTheme.cinemaAmber
                                            : AppTheme.textPrimary,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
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

// ----------------------------------------------------------------------------
// 2. PREMIERE PRO TRANSFORM & MOTION PANEL
// ----------------------------------------------------------------------------

class PremiereTransformPanel extends ConsumerWidget {
  final TimelineClip clip;
  final VoidCallback onClose;
  const PremiereTransformPanel({
    super.key,
    required this.clip,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cineCutProvider.notifier);
    return NleInspectorFrame(
      title: 'Transform & Motion · ${clip.name}',
      onClose: onClose,
      trailing: GestureDetector(
        onTap: () => notifier.updateTimelineClip(
          clip.resetTransform(),
          recordHistory: true,
          immediatePreview: true,
        ),
        child: Text('RESET', style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        children: [
          _GradeSlider(
            label: 'SCALE / ZOOM',
            value: clip.scale,
            min: 1.0,
            max: 2.5,
            display: '${(clip.scale * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updateTimelineClip(clip.copyWith(scale: v)),
          ),
          _GradeSlider(
            label: 'ROTATION',
            value: clip.rotationDeg,
            min: -180.0,
            max: 180.0,
            display: '${clip.rotationDeg.round()}°',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updateTimelineClip(clip.copyWith(rotationDeg: v)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MiniPill(
                label: 'ROTATE +90°',
                selected: false,
                onTap: () {
                  var next = clip.rotationDeg + 90.0;
                  if (next > 180.0) next -= 360.0;
                  notifier.updateTimelineClip(clip.copyWith(rotationDeg: next), recordHistory: true, immediatePreview: true);
                },
              ),
              const SizedBox(width: 8),
              _MiniPill(
                label: 'FLIP HORIZONTAL',
                selected: clip.flipH,
                onTap: () => notifier.updateTimelineClip(
                  clip.copyWith(flipH: !clip.flipH),
                  recordHistory: true,
                  immediatePreview: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 3. SPEED & BEAT-DROP PANEL
// ----------------------------------------------------------------------------

class SpeedControlPanel extends ConsumerWidget {
  final TimelineClip clip;
  final VoidCallback onClose;
  const SpeedControlPanel({super.key, required this.clip, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cineCutProvider.notifier);
    return NleInspectorFrame(
      title: 'Speed & Time Remap · ${clip.name}',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sp in const [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 4.0])
                _MiniPill(
                  label: '$sp×',
                  selected: (clip.speed - sp).abs() < 0.04,
                  onTap: () => notifier.updateTimelineClip(
                    clip.copyWith(speed: sp),
                    recordHistory: true,
                    immediatePreview: true,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _GradeSlider(
            label: 'SPEED',
            value: clip.speed,
            min: 0.25,
            max: 4.0,
            display: '${clip.speed.toStringAsFixed(2)}× (${clip.timelineDuration.toStringAsFixed(1)}s)',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updateTimelineClip(clip.copyWith(speed: v)),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaAmber,
            title: Text(
              '⚡ BEAT DROP HERO (SUB-BASS RISER)',
              style: AppTheme.monoStyle(color: AppTheme.cinemaAmber, fontSize: 10),
            ),
            value: clip.isDropCue,
            onChanged: (v) => notifier.updateTimelineClip(
              clip.copyWith(isDropCue: v),
              recordHistory: true,
              immediatePreview: true,
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 4. TRANSITION PICKER PANEL (BETWEEN CLIPS ◇)
// ----------------------------------------------------------------------------

class TransitionPickerPanel extends ConsumerWidget {
  final TimelineClip clip;
  final VoidCallback onClose;
  const TransitionPickerPanel({super.key, required this.clip, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cineCutProvider.notifier);
    const items = <(String id, String label, IconData icon)>[
      ('hard_cut', 'HARD CUT', Icons.content_cut_rounded),
      ('dissolve', 'DISSOLVE', Icons.blur_on_rounded),
      ('dip_black', 'DIP BLACK', Icons.brightness_2_rounded),
      ('flash', 'FILM FLASH', Icons.flash_on_rounded),
      ('zoom_in', 'ZOOM IN', Icons.zoom_in_rounded),
    ];

    return NleInspectorFrame(
      title: 'Transition Into · ${clip.name}',
      onClose: onClose,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          children: [
            SizedBox(
              height: 88,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final it in items)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        notifier.updateTimelineClip(
                          clip.copyWith(transition: it.$1),
                          recordHistory: true,
                          immediatePreview: true,
                        );
                      },
                      child: Container(
                        width: 92,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: clip.transition == it.$1
                              ? AppTheme.cinemaCyan.withValues(alpha: 0.18)
                              : AppTheme.cardDark,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: clip.transition == it.$1
                                ? AppTheme.cinemaCyan
                                : AppTheme.hairline,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              it.$3,
                              size: 22,
                              color: clip.transition == it.$1
                                  ? AppTheme.cinemaCyan
                                  : AppTheme.textSecondary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              it.$2,
                              style: AppTheme.monoStyle(
                                color: clip.transition == it.$1
                                    ? AppTheme.cinemaCyan
                                    : AppTheme.textPrimary,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (clip.transition != 'hard_cut')
              _GradeSlider(
                label: 'DURATION',
                value: clip.transitionDuration,
                min: 0.12,
                max: 0.80,
                display: '${clip.transitionDuration.toStringAsFixed(2)}s',
                onChangeStart: notifier.pushHistoryCheckpoint,
                onChanged: (v) =>
                    notifier.updateTimelineClip(clip.copyWith(transitionDuration: v)),
              ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 5. CLIP AUDIO PANEL
// ----------------------------------------------------------------------------

class ClipAudioPanel extends ConsumerWidget {
  final TimelineClip clip;
  final VoidCallback onClose;
  const ClipAudioPanel({super.key, required this.clip, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cineCutProvider.notifier);
    return NleInspectorFrame(
      title: 'Clip Audio · ${clip.name}',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        children: [
          _GradeSlider(
            label: 'GAIN / VOL',
            value: safeClampDouble(clip.volume, 0.0, 1.0),
            min: 0.0,
            max: 1.0,
            display: '${(safeClampDouble(clip.volume, 0.0, 1.0) * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updateTimelineClip(clip.copyWith(volume: v)),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaRed,
            title: Text('MUTE CLIP AUDIO', style: AppTheme.monoStyle(fontSize: 10.5)),
            value: clip.muted,
            onChanged: (v) => notifier.updateTimelineClip(
              clip.copyWith(muted: v),
              recordHistory: true,
              immediatePreview: true,
            ),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaCyan,
            title: Text('DIALOGUE CLIP (AUTO-DUCK MUSIC -10 dB)',
                style: AppTheme.monoStyle(color: AppTheme.cinemaCyan, fontSize: 10)),
            value: clip.hasDialogue,
            onChanged: (v) => notifier.updateTimelineClip(
              clip.copyWith(hasDialogue: v),
              recordHistory: true,
              immediatePreview: true,
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 6. TEXT / TITLE & LOWER THIRD PANEL (TRACK T1)
// ----------------------------------------------------------------------------

class TitleTrackPanel extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final double height;
  const TitleTrackPanel({
    super.key,
    required this.onClose,
    this.height = 256,
  });

  @override
  ConsumerState<TitleTrackPanel> createState() => _TitleTrackPanelState();
}

class _TitleTrackPanelState extends ConsumerState<TitleTrackPanel> {
  final _titleCtrl = TextEditingController();
  final _subCtrl = TextEditingController();
  final _titleFocus = FocusNode();
  final _subFocus = FocusNode();

  @override
  void dispose() {
    _titleCtrl.dispose();
    _subCtrl.dispose();
    _titleFocus.dispose();
    _subFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);
    final p = st.polish;
    if (!_titleFocus.hasFocus && _titleCtrl.text != p.titleText) {
      _titleCtrl.text = p.titleText;
    }
    if (!_subFocus.hasFocus && _subCtrl.text != p.titleSubtitle) {
      _subCtrl.text = p.titleSubtitle;
    }
    final maxDur = st.totalTimelineDuration < 1.5 ? 10.0 : st.totalTimelineDuration;
    final tStart = safeClampDouble(p.titleStartSec, 0.0, maxDur - 0.5);
    final tEnd = safeClampDouble(p.titleEndSec, tStart + 0.5, maxDur);

    return NleInspectorFrame(
      title: 'Track T1 · Cinema Title & Lower Third',
      height: widget.height,
      onClose: widget.onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final ts in const [
                  ('none', 'OFF'),
                  ('a24', 'A24 SERIF'),
                  ('mono', 'MINIMAL'),
                  ('neon', 'NEON'),
                  ('slate', 'SLATE'),
                  ('lower_third', 'LOWER 3RD'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _MiniPill(
                      label: ts.$2,
                      selected: p.titleStyle == ts.$1,
                      onTap: () => notifier.updatePolish(
                        p.copyWith(titleStyle: ts.$1),
                        recordHistory: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _titleCtrl,
                  focusNode: _titleFocus,
                  onChanged: (v) => notifier.updatePolish(p.copyWith(titleText: v)),
                  style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Main Title...',
                    filled: true,
                    fillColor: AppTheme.cardDark,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _subCtrl,
                  focusNode: _subFocus,
                  onChanged: (v) => notifier.updatePolish(p.copyWith(titleSubtitle: v)),
                  style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'Subtitle / EXIF...',
                    filled: true,
                    fillColor: AppTheme.cardDark,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'TIMING  ${tStart.toStringAsFixed(1)}s — ${tEnd.toStringAsFixed(1)}s',
            style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9.5),
          ),
          RangeSlider(
            values: RangeValues(tStart, tEnd),
            min: 0.0,
            max: maxDur,
            activeColor: AppTheme.cinemaAmber,
            onChangeStart: (_) => notifier.pushHistoryCheckpoint(),
            onChanged: (v) {
              if (v.end - v.start < 0.5) return;
              notifier.updatePolish(p.copyWith(titleStartSec: v.start, titleEndSec: v.end));
            },
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 7. GLOBAL FILM LOOK & RATIO PANEL
// ----------------------------------------------------------------------------

class GlobalLookPanel extends ConsumerWidget {
  final VoidCallback onClose;
  const GlobalLookPanel({super.key, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(cineCutProvider).polish;
    final notifier = ref.read(cineCutProvider.notifier);
    return NleInspectorFrame(
      title: 'Master Film Look & Texture',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        children: [
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final look in kDaVinciLooks)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _MiniPill(
                      label: look.$2,
                      selected: p.globalLut == look.$1,
                      onTap: () => notifier.updatePolish(
                        p.copyWith(globalLut: look.$1),
                        recordHistory: true,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          _GradeSlider(
            label: 'FILM GRAIN',
            value: p.filmGrain,
            min: 0.0,
            max: 1.0,
            display: '${(p.filmGrain * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updatePolish(p.copyWith(filmGrain: v)),
          ),
          _GradeSlider(
            label: 'VIGNETTE',
            value: p.vignette,
            min: 0.0,
            max: 1.0,
            display: '${(p.vignette * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updatePolish(p.copyWith(vignette: v)),
          ),
          _GradeSlider(
            label: 'CONTRAST',
            value: p.cinemaContrast,
            min: 0.0,
            max: 1.0,
            display: '${(p.cinemaContrast * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updatePolish(p.copyWith(cinemaContrast: v)),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaAmber,
            title: Text('2.39:1 ANAMORPHIC LETTERBOX BARS',
                style: AppTheme.monoStyle(fontSize: 10)),
            value: p.letterbox,
            onChanged: (v) => notifier.updatePolish(
              p.copyWith(letterbox: v),
              recordHistory: true,
            ),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaAmber,
            title: Text('OPENING / CLOSING MASTER FADE',
                style: AppTheme.monoStyle(fontSize: 10)),
            value: p.masterFade,
            onChanged: (v) => notifier.updatePolish(
              p.copyWith(masterFade: v),
              recordHistory: true,
            ),
          ),
        ],
      ),
    );
  }
}

class RatioFormatPanel extends ConsumerWidget {
  final VoidCallback onClose;
  const RatioFormatPanel({super.key, required this.onClose});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(cineCutProvider).polish;
    final notifier = ref.read(cineCutProvider.notifier);
    return NleInspectorFrame(
      title: 'Sequence Format · Ratio · FPS · Color',
      onClose: onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        children: [
          Text('ASPECT RATIO', style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in const ['9:16', '16:9', '2.39:1', '4:5'])
                _MiniPill(
                  label: r,
                  selected: p.aspectRatio == r,
                  onTap: () => notifier.updatePolish(p.copyWith(aspectRatio: r), recordHistory: true),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text('TIMELINE FPS & COLOR SPACE',
              style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9.5)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in const [24, 30, 60])
                _MiniPill(
                  label: '${f}FPS',
                  selected: p.fps == f,
                  onTap: () => notifier.updatePolish(p.copyWith(fps: f), recordHistory: true),
                ),
              _MiniPill(
                label: 'SAFE sRGB',
                selected: p.colorProfile == 'srgb',
                onTap: () => notifier.updatePolish(
                  p.copyWith(colorProfile: 'srgb'),
                  recordHistory: true,
                ),
              ),
              _MiniPill(
                label: 'DISPLAY P3',
                selected: p.colorProfile == 'p3',
                onTap: () => notifier.updatePolish(
                  p.copyWith(colorProfile: 'p3'),
                  recordHistory: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 8. PREMIERE PRO AUDIO MIXER PANEL
// ----------------------------------------------------------------------------

class PremiereAudioMixerPanel extends ConsumerWidget {
  final VoidCallback onClose;
  final VoidCallback onOpenMusicLab;
  const PremiereAudioMixerPanel({
    super.key,
    required this.onClose,
    required this.onOpenMusicLab,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(cineCutProvider);
    final p = st.polish;
    final notifier = ref.read(cineCutProvider.notifier);
    final musicDur = st.music?.duration ?? 0.0;
    final maxMusicOffset = musicDur > 2.0 ? (musicDur - 2.0) : 1.0;

    return NleInspectorFrame(
      title: 'Premiere Audio Mixer',
      onClose: onClose,
      trailing: GestureDetector(
        onTap: onOpenMusicLab,
        child: Text(
          'MUSIC LAB →',
          style: AppTheme.monoStyle(color: AppTheme.cinemaCyan, fontSize: 9.5, fontWeight: FontWeight.w800),
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        children: [
          _GradeSlider(
            label: 'MUSIC VOL',
            value: p.musicVolume,
            min: 0.0,
            max: 1.0,
            display: '${(p.musicVolume * 100).round()}%',
            onChangeStart: notifier.pushHistoryCheckpoint,
            onChanged: (v) => notifier.updatePolish(p.copyWith(musicVolume: v)),
          ),
          if (st.music != null)
            _GradeSlider(
              label: 'SONG START',
              value: safeClampDouble(p.musicStartSec, 0.0, maxMusicOffset),
              min: 0.0,
              max: maxMusicOffset,
              display: '${p.musicStartSec.toStringAsFixed(1)}s',
              onChangeStart: notifier.pushHistoryCheckpoint,
              onChanged: (v) => notifier.updatePolish(p.copyWith(musicStartSec: v)),
            ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaCyan,
            title: Text('AUTO-DUCKING ON DIALOGUE (-10 dB)',
                style: AppTheme.monoStyle(fontSize: 10)),
            value: p.autoDucking,
            onChanged: (v) => notifier.updatePolish(
              p.copyWith(autoDucking: v),
              recordHistory: true,
            ),
          ),
          SwitchListTile.adaptive(
            dense: true,
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppTheme.cinemaGreen,
            title: Text('AUTO CINEMA SFX (RISER & WHOOSH)',
                style: AppTheme.monoStyle(fontSize: 10)),
            value: p.enableSfx,
            onChanged: (v) => notifier.updatePolish(
              p.copyWith(enableSfx: v),
              recordHistory: true,
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// 9. SECOND BRAIN AI DIRECTOR DRAWER
// ----------------------------------------------------------------------------

class AiDirectorPanel extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final double height;
  const AiDirectorPanel({
    super.key,
    required this.onClose,
    this.height = 256,
  });

  @override
  ConsumerState<AiDirectorPanel> createState() => _AiDirectorPanelState();
}

class _AiDirectorPanelState extends ConsumerState<AiDirectorPanel> {
  final _briefCtrl = TextEditingController();
  final _briefFocus = FocusNode();

  @override
  void dispose() {
    _briefCtrl.dispose();
    _briefFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);
    if (!_briefFocus.hasFocus && _briefCtrl.text != st.creativeBrief) {
      _briefCtrl.text = st.creativeBrief;
    }

    return NleInspectorFrame(
      title: st.hasGeminiKey ? 'Second Brain · Gemini AI' : 'Second Brain · Offline DSP',
      height: widget.height,
      onClose: widget.onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final v in [
                  ('auto', s.isId ? 'IKUTI LAGU' : 'AUTO MUSIC'),
                  ('moody', 'MOODY'),
                  ('drop', 'BEAT DROP'),
                  ('street', 'STREET'),
                  ('coffee', 'COFFEE'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _MiniPill(
                      label: v.$2,
                      selected: st.selectedVibe == v.$1,
                      onTap: () => notifier.setSelectedVibe(v.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _briefCtrl,
            focusNode: _briefFocus,
            onChanged: notifier.setCreativeBrief,
            style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              hintText: s.isId
                  ? 'Arahan bebas (mis. slow-mo pas drop, vibes malam)...'
                  : 'Optional creative direction...',
              hintStyle: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
              filled: true,
              fillColor: AppTheme.cardDark,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: st.clips.isEmpty || st.busyDirecting
                  ? null
                  : () async {
                      HapticFeedback.mediumImpact();
                      await notifier.directMyCut(isId: s.isId);
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.cinemaAmber,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: st.busyDirecting
                  ? const CupertinoActivityIndicator(color: Colors.black)
                  : const Icon(Icons.auto_fix_high_rounded, size: 17),
              label: Text(
                st.music != null ? s.redirectToSong : s.directMyCut,
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
              ),
            ),
          ),
          if (st.directorRationale.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              st.directorRationale,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------------
// SHARED COMPACT WIDGETS
// ----------------------------------------------------------------------------

class _GradeSlider extends StatelessWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final String display;
  final VoidCallback? onChangeStart;
  final ValueChanged<double> onChanged;

  const _GradeSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.display,
    this.onChangeStart,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(
            label,
            style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 9.5),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              trackHeight: 2.2,
            ),
            child: Slider(
              value: safeClampDouble(value, min, max),
              min: min,
              max: max,
              onChangeStart: onChangeStart == null ? null : (_) => onChangeStart!(),
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            display,
            textAlign: TextAlign.right,
            style: AppTheme.monoStyle(color: AppTheme.cinemaAmber, fontSize: 9.5),
          ),
        ),
      ],
    );
  }
}

class _MiniPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _MiniPill({
    required this.label,
    required this.selected,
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
          color: selected
              ? AppTheme.cinemaAmber.withValues(alpha: 0.2)
              : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppTheme.cinemaAmber : AppTheme.hairline,
          ),
        ),
        child: Text(
          label,
          style: AppTheme.monoStyle(
            color: selected ? AppTheme.cinemaAmber : AppTheme.textSecondary,
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
