import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';
import '../providers/cinecut_provider.dart';
import 'video_preview_screen.dart';

class CutStudioScreen extends ConsumerStatefulWidget {
  const CutStudioScreen({super.key});

  @override
  ConsumerState<CutStudioScreen> createState() => _CutStudioScreenState();
}

class _CutStudioScreenState extends ConsumerState<CutStudioScreen> {
  final TextEditingController _briefCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _subCtrl = TextEditingController();
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _subFocus = FocusNode();

  @override
  void dispose() {
    _briefCtrl.dispose();
    _titleCtrl.dispose();
    _subCtrl.dispose();
    _titleFocus.dispose();
    _subFocus.dispose();
    super.dispose();
  }

  Future<void> _renderAndOpenPreview({required bool saveToPhotos}) async {
    final s = AppStrings.of(context);
    final notifier = ref.read(cineCutProvider.notifier);
    final path = await notifier.renderCurrentTimeline(
      saveToPhotos: saveToPhotos,
      isId: s.isId,
    );
    if (!mounted || path == null) return;
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => VideoPreviewScreen(
          videoPath: path,
          alreadySavedToPhotos: saveToPhotos,
        ),
      ),
    );
  }

  void _openClipInspector(int index, TimelineClip clip) {
    final s = AppStrings.of(context);
    final notifier = ref.read(cineCutProvider.notifier);
    final total = ref.read(cineCutProvider).timeline.length;

    var start = clip.sourceStart;
    var end = clip.sourceEnd;
    var speed = clip.speed;
    var transition = clip.transition;
    var volume = clip.volume;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${index + 1}. ${clip.name}',
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: index > 0
                          ? () {
                              notifier.moveTimelineClip(index, index - 1);
                              Navigator.pop(ctx);
                            }
                          : null,
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                    ),
                    IconButton(
                      onPressed: index < total - 1
                          ? () {
                              notifier.moveTimelineClip(index, index + 1);
                              Navigator.pop(ctx);
                            }
                          : null,
                      icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                    ),
                    IconButton(
                      onPressed: () {
                        notifier.removeTimelineClip(clip.id);
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: AppTheme.cinemaRed, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'TRIM  ${start.toStringAsFixed(2)}s — ${end.toStringAsFixed(2)}s  (Durasi ${(end - start) / speed < 0.1 ? '0.1' : ((end - start) / speed).toStringAsFixed(2)}s)',
                  style: AppTheme.monoStyle(color: AppTheme.cinemaAmber, fontSize: 10.5),
                ),
                RangeSlider(
                  values: RangeValues(
                    start.clamp(0.0, clip.sourceDuration < 0.5 ? 0.5 : clip.sourceDuration),
                    end.clamp(
                      start.clamp(0.0, clip.sourceDuration < 0.5 ? 0.5 : clip.sourceDuration),
                      clip.sourceDuration < 0.5 ? 0.5 : clip.sourceDuration,
                    ),
                  ),
                  min: 0.0,
                  max: clip.sourceDuration < 0.5 ? 0.5 : clip.sourceDuration,
                  activeColor: AppTheme.cinemaAmber,
                  onChanged: (v) {
                    if (v.end - v.start < 0.35) return;
                    setModal(() {
                      start = v.start;
                      end = v.end;
                    });
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      s.isId ? 'KECEPATAN' : 'SPEED',
                      style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 10),
                    ),
                    const Spacer(),
                    for (final sp in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                      Padding(
                        padding: const EdgeInsets.only(left: 5),
                        child: GestureDetector(
                          onTap: () => setModal(() => speed = sp),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: (speed - sp).abs() < 0.05
                                  ? AppTheme.cinemaAmber
                                  : AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              '$sp×',
                              style: AppTheme.monoStyle(
                                color: (speed - sp).abs() < 0.05
                                    ? Colors.black
                                    : AppTheme.textPrimary,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      s.isId ? 'TRANSISI' : 'TRANSITION',
                      style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 10),
                    ),
                    const Spacer(),
                    for (final tr in const [
                      ('hard_cut', 'CUT'),
                      ('dissolve', 'DISSOLVE'),
                      ('dip_black', 'DIP BLK'),
                      ('flash', 'FLASH'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 5),
                        child: GestureDetector(
                          onTap: () => setModal(() => transition = tr.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: transition == tr.$1
                                  ? AppTheme.cinemaCyan
                                  : AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              tr.$2,
                              style: AppTheme.monoStyle(
                                color: transition == tr.$1
                                    ? Colors.black
                                    : AppTheme.textPrimary,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'CLIP AUDIO ${(volume * 100).round()}%',
                      style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 10),
                    ),
                    Expanded(
                      child: Slider(
                        value: volume.clamp(0.0, 1.5),
                        min: 0.0,
                        max: 1.5,
                        onChanged: (v) => setModal(() => volume = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      notifier.updateTimelineClip(clip.copyWith(
                        sourceStart: start,
                        sourceEnd: end,
                        speed: speed,
                        transition: transition,
                        volume: volume,
                      ));
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.cinemaAmber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    child: Text(
                      s.save.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);
    final engine = ref.watch(nativeEngineProvider);

    // Keep title controllers synced when AI suggests a title (only when unfocused)
    if (!_titleFocus.hasFocus && _titleCtrl.text != st.polish.titleText) {
      _titleCtrl.text = st.polish.titleText;
    }
    if (!_subFocus.hasFocus && _subCtrl.text != st.polish.titleSubtitle) {
      _subCtrl.text = st.polish.titleSubtitle;
    }

    return ListView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      children: [
        // 1. Footage Bin Header & Import Button
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.video_collection_outlined,
                      color: AppTheme.cinemaAmber, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    s.isId ? '1. FOOTAGE MENTAH' : '1. RAW FOOTAGE BIN',
                    style: AppTheme.monoStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    s.clipsCount(st.clips.length),
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (st.clips.isEmpty)
                Text(
                  s.cutEmptyHint,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    height: 1.45,
                  ),
                )
              else
                SizedBox(
                  height: 82,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: st.clips.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final c = st.clips[idx];
                      return _ClipBinTile(
                        clip: c,
                        onDelete: () => notifier.removeSourceClip(c.id),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: st.busyImportingClips
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          notifier.importFootageClips(isId: s.isId);
                        },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.cinemaAmber,
                    side: BorderSide(
                      color: AppTheme.cinemaAmber.withValues(alpha: 0.65),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: st.busyImportingClips
                      ? const CupertinoActivityIndicator(color: AppTheme.cinemaAmber)
                      : const Icon(Icons.add_photo_alternate_outlined, size: 17),
                  label: Text(
                    '+ ${s.importClips}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),

        // 2. Second Brain AI Director Controls
        if (st.clips.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppTheme.cinemaAmber.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.psychology_alt_rounded,
                        color: AppTheme.cinemaAmber, size: 18),
                    const SizedBox(width: 7),
                    Text(
                      s.isId ? '2. SECOND BRAIN AI DIRECTOR' : '2. SECOND BRAIN AI DIRECTOR',
                      style: AppTheme.monoStyle(
                        color: AppTheme.cinemaAmber,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (st.music != null)
                      Text(
                        '♪ ${st.music!.bpm.round()} BPM',
                        style: AppTheme.monoStyle(
                          color: AppTheme.cinemaCyan,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      for (final v in [
                        ('auto', s.isId ? 'Ikuti Lagu' : 'Auto Music'),
                        ('moody', 'Moody Cinema'),
                        ('drop', 'Beat Drop'),
                        ('street', 'Night Street'),
                        ('coffee', 'Coffee Diary'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            selected: st.selectedVibe == v.$1,
                            label: Text(v.$2),
                            labelStyle: TextStyle(
                              color: st.selectedVibe == v.$1
                                  ? Colors.black
                                  : AppTheme.textPrimary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                            selectedColor: AppTheme.cinemaAmber,
                            backgroundColor: AppTheme.surfaceDark,
                            side: const BorderSide(color: AppTheme.hairline),
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              notifier.setSelectedVibe(v.$1);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _briefCtrl,
                  onChanged: notifier.setCreativeBrief,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: s.isId
                        ? 'Arahan opsional (mis. "fokus ke riding malam & slow-mo di drop")...'
                        : 'Optional direction (e.g. "focus on night ride & slow-mo on drop")...',
                    hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 11.5),
                    filled: true,
                    fillColor: AppTheme.surfaceDark,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.hairline),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.hairline),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AppTheme.cinemaAmber),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: st.busyDirecting
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            notifier.directMyCut(isId: s.isId);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.cinemaAmber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: st.busyDirecting
                        ? const CupertinoActivityIndicator(color: Colors.black)
                        : const Icon(Icons.auto_fix_high_rounded, size: 18),
                    label: Text(
                      st.music != null ? s.redirectToSong : s.directMyCut,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ),
                if (st.directorRationale.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceDark,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.hairline),
                    ),
                    child: Text(
                      st.directorRationale,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        // 3. Visual Multi-Track Magnetic Timeline
        if (st.timeline.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      s.isId ? '3. TIMELINE (KETUK KLIP UNTUK EDIT)' : '3. TIMELINE (TAP CLIP TO EDIT)',
                      style: AppTheme.monoStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${st.totalTimelineDuration.toStringAsFixed(1)}s',
                      style: AppTheme.monoStyle(
                        color: AppTheme.cinemaAmber,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 98,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: st.timeline.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final seg = st.timeline[i];
                      return _TimelineSegmentTile(
                        index: i,
                        clip: seg,
                        onTap: () => _openClipInspector(i, seg),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                // Track 2: Music bar indicator
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceDark,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: st.music != null
                          ? AppTheme.cinemaCyan.withValues(alpha: 0.45)
                          : AppTheme.hairline,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.music_note_rounded,
                        size: 14,
                        color: st.music != null
                            ? AppTheme.cinemaCyan
                            : AppTheme.textMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          st.music != null
                              ? '${st.music!.name} · ${st.polish.autoDucking ? 'AUTO-DUCK' : 'FLAT'} · ${st.polish.enableSfx ? 'SFX ON' : 'SFX OFF'}'
                              : (s.isId
                                  ? 'Tanpa lagu (tambahkan lagu di tab Musik & Konsep)'
                                  : 'No music track (add one in Music Lab)'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.monoStyle(
                            color: st.music != null
                                ? AppTheme.cinemaCyan
                                : AppTheme.textMuted,
                            fontSize: 9.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 4. Global Film Polish & Delivery Settings
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.isId ? '4. FINISHING & EXPORT MASTER' : '4. FINISHING & MASTER DELIVERY',
                  style: AppTheme.monoStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                // Aspect Ratio + Resolution + Color
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final ar in const ['9:16', '16:9', '2.39:1', '4:5'])
                      _SmallToggleChip(
                        label: ar,
                        selected: st.polish.aspectRatio == ar,
                        onTap: () => notifier.updatePolish(
                          st.polish.copyWith(aspectRatio: ar),
                        ),
                      ),
                    _SmallToggleChip(
                      label: st.polish.resolution.toUpperCase(),
                      selected: st.polish.resolution == '4k',
                      accent: AppTheme.cinemaCyan,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(
                          resolution: st.polish.resolution == '4k' ? '1080p' : '4k',
                        ),
                      ),
                    ),
                    _SmallToggleChip(
                      label: st.polish.colorProfile == 'srgb' ? 'SAFE sRGB' : 'DISPLAY P3',
                      selected: st.polish.colorProfile == 'srgb',
                      accent: AppTheme.cinemaGreen,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(
                          colorProfile: st.polish.colorProfile == 'srgb' ? 'p3' : 'srgb',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SmallToggleChip(
                      label: 'LETTERBOX 2.39',
                      selected: st.polish.letterbox,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(letterbox: !st.polish.letterbox),
                      ),
                    ),
                    _SmallToggleChip(
                      label: 'AUTO-DUCKING',
                      selected: st.polish.autoDucking,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(autoDucking: !st.polish.autoDucking),
                      ),
                    ),
                    _SmallToggleChip(
                      label: 'CINEMA SFX',
                      selected: st.polish.enableSfx,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(enableSfx: !st.polish.enableSfx),
                      ),
                    ),
                    _SmallToggleChip(
                      label: st.polish.filmGrain > 0.05 ? 'GRAIN ON' : 'GRAIN OFF',
                      selected: st.polish.filmGrain > 0.05,
                      onTap: () => notifier.updatePolish(
                        st.polish.copyWith(
                          filmGrain: st.polish.filmGrain > 0.05 ? 0.0 : 0.24,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Opening Title Card controls
                Row(
                  children: [
                    Text(
                      s.isId ? 'JUDUL FILM' : 'TITLE CARD',
                      style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 10),
                    ),
                    const Spacer(),
                    for (final ts in const [
                      ('none', 'OFF'),
                      ('a24', 'A24'),
                      ('mono', 'MONO'),
                      ('neon', 'NEON'),
                      ('slate', 'SLATE'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: _SmallToggleChip(
                          label: ts.$2,
                          selected: st.polish.titleStyle == ts.$1,
                          onTap: () => notifier.updatePolish(
                            st.polish.copyWith(titleStyle: ts.$1),
                          ),
                        ),
                      ),
                  ],
                ),
                if (st.polish.titleStyle != 'none') ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _titleCtrl,
                          focusNode: _titleFocus,
                          onChanged: (v) => notifier.updatePolish(
                            st.polish.copyWith(titleText: v),
                          ),
                          style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: s.isId ? 'Judul pembuka...' : 'Opening title...',
                            hintStyle: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                            filled: true,
                            fillColor: AppTheme.surfaceDark,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: AppTheme.hairline),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _subCtrl,
                          focusNode: _subFocus,
                          onChanged: (v) => notifier.updatePolish(
                            st.polish.copyWith(titleSubtitle: v),
                          ),
                          style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: 'Subtitle (24FPS · LUT)',
                            hintStyle: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                            filled: true,
                            fillColor: AppTheme.surfaceDark,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(color: AppTheme.hairline),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                if (st.busyRendering)
                  ValueListenableBuilder<double>(
                    valueListenable: engine.renderProgress,
                    builder: (_, progress, __) => Column(
                      children: [
                        LinearProgressIndicator(
                          value: progress > 0.02 ? progress : null,
                          backgroundColor: AppTheme.surfaceDark,
                          color: AppTheme.cinemaAmber,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'RENDERING ${(progress * 100).round()}%',
                              style: AppTheme.monoStyle(
                                color: AppTheme.cinemaAmber,
                                fontSize: 11,
                              ),
                            ),
                            TextButton(
                              onPressed: notifier.cancelRender,
                              child: Text(
                                s.cancel,
                                style: const TextStyle(color: AppTheme.cinemaRed, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            HapticFeedback.mediumImpact();
                            _renderAndOpenPreview(saveToPhotos: false);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.cinemaAmber,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: Text(
                            s.renderAndPreview,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          _renderAndOpenPreview(saveToPhotos: true);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.cinemaGreen,
                          side: const BorderSide(color: AppTheme.cinemaGreen),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.save_alt_rounded, size: 17),
                        label: const Text(
                          '+ PHOTOS',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ClipBinTile extends StatelessWidget {
  final AnalyzedClip clip;
  final VoidCallback onDelete;
  const _ClipBinTile({required this.clip, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(
          width: 78,
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (clip.thumbPath.isNotEmpty && File(clip.thumbPath).existsSync())
                Image.file(File(clip.thumbPath), fit: BoxFit.cover)
              else
                const Icon(Icons.movie_outlined, color: AppTheme.textMuted),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  color: Colors.black.withValues(alpha: 0.72),
                  child: Text(
                    '${clip.duration.toStringAsFixed(1)}s${clip.hasDialogue ? ' · 🎙' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(fontSize: 8.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 3,
          right: 3,
          child: GestureDetector(
            onTap: onDelete,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 12, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineSegmentTile extends StatelessWidget {
  final int index;
  final TimelineClip clip;
  final VoidCallback onTap;

  const _TimelineSegmentTile({
    required this.index,
    required this.clip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final width = (clip.timelineDuration * 36.0).clamp(84.0, 180.0);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: AppTheme.surfaceDark,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: clip.isDropCue ? AppTheme.cinemaAmber : AppTheme.hairline,
            width: clip.isDropCue ? 1.6 : 0.9,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (clip.thumbPath.isNotEmpty && File(clip.thumbPath).existsSync())
              Opacity(
                opacity: 0.72,
                child: Image.file(File(clip.thumbPath), fit: BoxFit.cover),
              ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withValues(alpha: 0.72),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '#${index + 1}',
                        style: AppTheme.monoStyle(
                          color: clip.isDropCue
                              ? AppTheme.cinemaAmber
                              : AppTheme.textPrimary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      if (clip.isDropCue)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: AppTheme.cinemaAmber,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'DROP',
                            style: AppTheme.monoStyle(
                              color: Colors.black,
                              fontSize: 7.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    '${clip.timelineDuration.toStringAsFixed(1)}s · ${clip.speed.toStringAsFixed(1)}×',
                    style: AppTheme.monoStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    clip.transition.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaCyan,
                      fontSize: 8.5,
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

class _SmallToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _SmallToggleChip({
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.18) : AppTheme.surfaceDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? accent : AppTheme.hairline,
            width: 0.9,
          ),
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
