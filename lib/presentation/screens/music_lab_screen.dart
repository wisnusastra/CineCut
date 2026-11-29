import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/cinecut_models.dart';
import '../providers/cinecut_provider.dart';
import '../widgets/waveform_visualizer.dart';

class MusicLabScreen extends ConsumerStatefulWidget {
  final VoidCallback onJumpToCutTab;
  const MusicLabScreen({super.key, required this.onJumpToCutTab});

  @override
  ConsumerState<MusicLabScreen> createState() => _MusicLabScreenState();
}

class _MusicLabScreenState extends ConsumerState<MusicLabScreen> {
  final TextEditingController _themeCtrl = TextEditingController();
  final FocusNode _themeFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _themeCtrl.text = ref.read(cineCutProvider).conceptThemeHint;
  }

  @override
  void dispose() {
    _themeCtrl.dispose();
    _themeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);
    final music = st.music;
    final bp = st.blueprint;
    if (!_themeFocus.hasFocus && _themeCtrl.text != st.conceptThemeHint) {
      _themeCtrl.text = st.conceptThemeHint;
    }

    return ListView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        if (st.statusMessage != null) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.cinemaAmber.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.cinemaAmber.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                const CupertinoActivityIndicator(radius: 7, color: AppTheme.cinemaAmber),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    st.statusMessage!,
                    style: const TextStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (st.errorMessage != null) ...[
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.cinemaRed.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.cinemaRed.withValues(alpha: 0.55)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, size: 15, color: AppTheme.cinemaRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    st.errorMessage!,
                    style: const TextStyle(color: Colors.white, fontSize: 11.5),
                  ),
                ),
                GestureDetector(
                  onTap: notifier.clearError,
                  child: const Icon(Icons.close, size: 16, color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
        // Top Mode Banner
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: (st.hasGeminiKey ? AppTheme.cinemaAmber : AppTheme.cinemaCyan)
                    .withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: st.hasGeminiKey ? AppTheme.cinemaAmber : AppTheme.cinemaCyan,
                  width: 0.8,
                ),
              ),
              child: Text(
                st.hasGeminiKey ? s.aiModeCloud : s.aiModeOffline,
                style: AppTheme.monoStyle(
                  color: st.hasGeminiKey ? AppTheme.cinemaAmber : AppTheme.cinemaCyan,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const Spacer(),
            if (music != null)
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  notifier.clearMusic();
                },
                child: Text(
                  s.isId ? 'Ganti Lagu' : 'Clear Song',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // Audio Source Card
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
                  const Icon(Icons.graphic_eq_rounded,
                      color: AppTheme.cinemaAmber, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      music?.name ??
                          (s.isId
                              ? '1. PILIH LAGU REFERENSI'
                              : '1. LOAD REFERENCE MUSIC'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (music == null)
                Text(
                  s.musicLabHint,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    height: 1.45,
                  ),
                )
              else ...[
                WaveformVisualizer(music: music, height: 86),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MetricPill(
                      label: '${music.bpm.round()} BPM',
                      color: AppTheme.cinemaAmber,
                    ),
                    _MetricPill(
                      label: 'DROP ${music.dropSec.toStringAsFixed(1)}s',
                      color: AppTheme.cinemaCyan,
                    ),
                    _MetricPill(
                      label: '${music.duration.toStringAsFixed(0)}s',
                      color: AppTheme.textSecondary,
                    ),
                    _MetricPill(
                      label: music.paceLabel(isId: s.isId),
                      color: AppTheme.cinemaGreen,
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: st.busyMusic
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              notifier.importAudioFile(isId: s.isId);
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textPrimary,
                        side: const BorderSide(color: AppTheme.hairline),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: const Icon(Icons.audio_file_outlined, size: 16),
                      label: Text(
                        s.importAudio,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: st.busyMusic
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              notifier.extractAudioFromReferenceVideo(isId: s.isId);
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.cinemaAmber,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      icon: st.busyMusic
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(Icons.video_library_outlined, size: 16),
                      label: Text(
                        s.extractFromVideo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (music != null) ...[
          const SizedBox(height: 14),
          // Concept Theme Prompt + Generate Shot List Trigger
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
                  s.isId
                      ? '2. KONSEP FOOTAGE BERDASARKAN LAGU'
                      : '2. SONG-DRIVEN FOOTAGE CONCEPT',
                  style: AppTheme.monoStyle(
                    color: AppTheme.cinemaAmber,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _themeCtrl,
                  focusNode: _themeFocus,
                  onChanged: notifier.setConceptThemeHint,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: s.isId
                        ? 'Tema opsional (mis. Night Ride, Ngopi Sore, Solo Travel)...'
                        : 'Optional theme (e.g. Night Ride, Coffee Diary, Travel)...',
                    hintStyle: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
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
                    onPressed: st.busyBlueprint
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            notifier.generateShotListBlueprint(isId: s.isId);
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.cinemaAmber,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: st.busyBlueprint
                        ? const CupertinoActivityIndicator(color: Colors.black)
                        : const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: Text(
                      bp == null ? s.generateShotList : s.regenerateShotList,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Generated Shooting Blueprint & Interactive Shot List
        if (bp != null) ...[
          const SizedBox(height: 14),
          _BlueprintOverviewCard(blueprint: bp, isId: s.isId),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                s.shotsProgress(
                  bp.shots.where((x) => x.completed).length,
                  bp.shots.length,
                ),
                style: AppTheme.monoStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              if (bp.shots.any((x) => x.attachedClipPath != null))
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.mediumImpact();
                    notifier.assembleFromShotList(isId: s.isId);
                    widget.onJumpToCutTab();
                  },
                  icon: const Icon(Icons.movie_creation_outlined,
                      size: 16, color: AppTheme.cinemaAmber),
                  label: Text(
                    s.isId ? 'Rakit ke Timeline →' : 'Assemble Timeline →',
                    style: const TextStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final shot in bp.shots)
            _ShotBlueprintCard(
              shot: shot,
              isId: s.isId,
              isAttaching: st.busyAttachingShotId == shot.id,
              onToggle: () {
                HapticFeedback.selectionClick();
                notifier.toggleShotCompleted(shot.id);
              },
              onAttachClip: () {
                HapticFeedback.lightImpact();
                notifier.attachClipToShot(shot.id, isId: s.isId);
              },
            ),
        ],
      ],
    );
  }
}

class _BlueprintOverviewCard extends StatelessWidget {
  final MusicBlueprint blueprint;
  final bool isId;

  const _BlueprintOverviewCard({
    required this.blueprint,
    required this.isId,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.cinemaAmber.withValues(alpha: 0.14),
            AppTheme.cardDark,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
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
              Expanded(
                child: Text(
                  blueprint.conceptTitle.toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.backgroundBlack.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  blueprint.generatedByAi ? 'GEMINI AUDIO' : 'DSP ENGINE',
                  style: AppTheme.monoStyle(
                    color: AppTheme.cinemaAmber,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            blueprint.moodSummary,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
          if (blueprint.lyricsOrVibeInsight.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              blueprint.lyricsOrVibeInsight,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.backgroundBlack.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isId ? 'REKOMENDASI SETTING CINELENS' : 'RECOMMENDED CINELENS SETUP',
                  style: AppTheme.monoStyle(
                    color: AppTheme.cinemaCyan,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tone: ${blueprint.recommendedCineLensTone}  ·  ${blueprint.recommendedFps} FPS',
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  blueprint.editingStyleSummary,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11.5,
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

class _ShotBlueprintCard extends StatelessWidget {
  final ShotItem shot;
  final bool isId;
  final bool isAttaching;
  final VoidCallback onToggle;
  final VoidCallback onAttachClip;

  const _ShotBlueprintCard({
    required this.shot,
    required this.isId,
    this.isAttaching = false,
    required this.onToggle,
    required this.onAttachClip,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = shot.isDropMoment
        ? AppTheme.cinemaAmber.withValues(alpha: 0.7)
        : shot.completed
            ? AppTheme.cinemaGreen.withValues(alpha: 0.6)
            : AppTheme.hairline;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: shot.isDropMoment ? 1.2 : 0.9),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: onToggle,
                child: Icon(
                  shot.completed
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: shot.completed
                      ? AppTheme.cinemaGreen
                      : AppTheme.textMuted,
                  size: 21,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: (shot.isDropMoment
                            ? AppTheme.cinemaAmber
                            : AppTheme.cinemaCyan)
                        .withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '${shot.startSec.toStringAsFixed(1)}s–${shot.endSec.toStringAsFixed(1)}s · ${shot.sectionLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.monoStyle(
                      color: shot.isDropMoment
                          ? AppTheme.cinemaAmber
                          : AppTheme.cinemaCyan,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                shot.shotType,
                style: AppTheme.monoStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 9.5,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${shot.recommendedFps}fps',
                style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 9.5),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${shot.index}. ${shot.title}',
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            shot.direction,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.videocam_outlined, size: 14, color: AppTheme.textMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${shot.cameraMove} · ${shot.recommendedSpeed.toStringAsFixed(2)}×',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ),
              GestureDetector(
                onTap: isAttaching ? null : onAttachClip,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: shot.attachedClipPath != null
                        ? AppTheme.cinemaGreen.withValues(alpha: 0.16)
                        : AppTheme.surfaceDark,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: shot.attachedClipPath != null
                          ? AppTheme.cinemaGreen
                          : AppTheme.hairline,
                    ),
                  ),
                  child: isAttaching
                      ? const CupertinoActivityIndicator(radius: 7, color: AppTheme.cinemaAmber)
                      : Text(
                          shot.attachedClipPath != null
                              ? (isId ? '✓ Klip Terpasang' : '✓ Clip Linked')
                              : (isId ? '+ Pasang Klip' : '+ Attach Clip'),
                          style: TextStyle(
                            color: shot.attachedClipPath != null
                                ? AppTheme.cinemaGreen
                                : AppTheme.cinemaAmber,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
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

class _MetricPill extends StatelessWidget {
  final String label;
  final Color color;
  const _MetricPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Text(
        label,
        style: AppTheme.monoStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
