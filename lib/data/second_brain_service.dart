import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../domain/models/cinecut_models.dart';

/// Hybrid Second Brain Engine:
/// - Tier 1 (Cloud BYOK): Gemini 2.5 Flash Multimodal Audio + Vision REST API
///   that literally listens to the music track & watches clip keyframes to
///   design story-driven Shot Lists and Cinema EDLs.
/// - Tier 2 (100% Offline Fallback): Deterministic Cinema Pacing Engine driven
///   by Swift Accelerate/vDSP beat grids, drop detection, and clip telemetry.
class SecondBrainService {
  const SecondBrainService();

  // --------------------------------------------------------------------------
  // MODE 1: MUSIC -> CONCEPT & SHOT LIST BLUEPRINT
  // --------------------------------------------------------------------------

  Future<MusicBlueprint> generateMusicBlueprint({
    required MusicAnalysis music,
    required String themeHint,
    required bool isId,
    double musicStartSec = 0.0,
    String? geminiApiKey,
    String geminiModel = 'gemini-2.5-flash',
    ({String base64, String mimeType, double duration})? audioSnippet,
  }) async {
    final key = (geminiApiKey ?? '').trim();
    String? fallbackReason;
    if (key.isNotEmpty && audioSnippet != null && audioSnippet.base64.isNotEmpty) {
      try {
        final aiOutcome = await _callGeminiBlueprint(
          apiKey: key,
          model: geminiModel,
          music: music,
          musicStartSec: musicStartSec,
          themeHint: themeHint,
          audioSnippet: audioSnippet,
          isId: isId,
        );
        if (aiOutcome.blueprint != null && aiOutcome.blueprint!.shots.isNotEmpty) {
          return aiOutcome.blueprint!;
        }
        fallbackReason = aiOutcome.error ??
            (isId
                ? 'Respons Gemini kosong — memakai Offline DSP.'
                : 'Empty Gemini response — using Offline DSP.');
      } catch (e) {
        fallbackReason = isId
            ? 'Gemini gagal ($e) — memakai Offline DSP.'
            : 'Gemini failed ($e) — using Offline DSP.';
      }
    }
    final offline = buildOfflineBlueprint(
      music: music,
      musicStartSec: musicStartSec,
      themeHint: themeHint,
      isId: isId,
    );
    if (fallbackReason == null) return offline;
    return MusicBlueprint(
      conceptTitle: offline.conceptTitle,
      moodSummary: offline.moodSummary,
      lyricsOrVibeInsight: offline.lyricsOrVibeInsight,
      recommendedCineLensTone: offline.recommendedCineLensTone,
      recommendedFps: offline.recommendedFps,
      editingStyleSummary: offline.editingStyleSummary,
      shots: offline.shots,
      generatedByAi: false,
      aiFallbackReason: fallbackReason,
    );
  }

  /// 100% Offline Musical Shot List Generator aligned to real DSP sections & drop.
  MusicBlueprint buildOfflineBlueprint({
    required MusicAnalysis music,
    double musicStartSec = 0.0,
    String themeHint = '',
    bool isId = true,
  }) {
    final cleanTheme = themeHint.trim();
    final isSlow = music.paceProfile == 'chill_lofi';
    final isDrop = music.paceProfile == 'high_energy_drop';
    final isDynamic = music.paceProfile == 'dynamic_upbeat';

    final effDur = math.max(3.0, music.duration - math.max(0.0, musicStartSec));
    final targetTotal = math.min(effDur, isDrop ? 28.0 : 34.0);
    final rawDrop = music.dropSec - math.max(0.0, musicStartSec);
    final shiftedDrop = (rawDrop > 1.2 && rawDrop < targetTotal - 1.0)
        ? rawDrop
        : targetTotal * 0.42;
    final dropAt = safeClampDouble(
      shiftedDrop,
      math.min(4.0, targetTotal * 0.35),
      math.max(targetTotal * 0.45, targetTotal - 5.0),
    );

    final String tone;
    final int fps;
    final String mood;
    final String editStyle;

    if (isSlow) {
      tone = 'Blue Hour Rooftop / Kodak Portra 400';
      fps = 24;
      mood = isId
          ? 'Atmosferik, tenang, puitis (${music.bpm.round()} BPM). Cocok untuk visual malam/senja, kafe, atau refleksi pelan.'
          : 'Atmospheric, calm, poetic (${music.bpm.round()} BPM). Ideal for twilight, cafes, or slow storytelling.';
      editStyle = isId
          ? 'Potongan panjang (3–4 dtk), Slow-Mo 0.5×, Cross Dissolve halus, suara ambience tetap terasa.'
          : 'Long breathing cuts (3–4s), 0.5× slow-mo, soft cross dissolves, ambient room tone kept subtle.';
    } else if (isDrop) {
      tone = 'Metro Teal Night / CineStill 800T';
      fps = 60;
      mood = isId
          ? 'Tegang di awal lalu meledak di Beat Drop (${music.bpm.round()} BPM, Drop @ ${dropAt.toStringAsFixed(1)}s). Cocok untuk night ride, street, atau showcase dinamis.'
          : 'Suspenseful intro exploding on the Beat Drop (${music.bpm.round()} BPM, Drop @ ${dropAt.toStringAsFixed(1)}s). Built for night rides, street & action.';
      editStyle = isId
          ? 'Potongan tajam pas di beat (0.8–1.5 dtk), Speed Ramp pas Drop, transisi Hard Cut + Film Flash + Sub-Bass Riser.'
          : 'Razor beat-snapped cuts (0.8–1.5s), speed ramp on Drop, hard cuts + film flash + sub-bass riser.';
    } else if (isDynamic) {
      tone = 'Orange & Teal / Tokyo Petrol 500T';
      fps = 60;
      mood = isId
          ? 'Ritmis & hidup (${music.bpm.round()} BPM). Energi mengalir konsisten dengan transisi pergerakan kamera.'
          : 'Rhythmic & kinetic (${music.bpm.round()} BPM). Steady upbeat momentum driven by camera motion.';
      editStyle = isId
          ? 'Potongan sedang-cepat (1.3–2.2 dtk) sinkron tiap 4 ketukan, J-Cut audio halus & tracking shot.'
          : 'Crisp 1.3–2.2s bar-aligned cuts, smooth J-cuts and kinetic tracking shots.';
    } else {
      tone = 'Nordic Slate / Kodak 2383 Cinema';
      fps = 24;
      mood = isId
          ? 'Sinematik seimbang (${music.bpm.round()} BPM). Punya ruang membangun emosi sebelum puncak adegan.'
          : 'Balanced cinema pacing (${music.bpm.round()} BPM). Room to build emotion before the peak sequence.';
      editStyle = isId
          ? 'Potongan naratif (2–3 dtk) mengikuti bar lagu, J/L-Cut alami, & film grain tipis.'
          : 'Narrative cuts (2–3s) aligned to musical bars, natural J/L-cuts & subtle film grain.';
    }

    final introEnd = safeClampDouble(dropAt * 0.45, math.min(1.0, dropAt * 0.4), math.min(5.5, dropAt * 0.65));
    final buildMid = safeClampDouble((introEnd + dropAt) * 0.5, introEnd + 0.4, math.max(introEnd + 0.5, dropAt - 0.4));
    final dropPeakEnd = safeClampDouble(
      dropAt + (isDrop ? 4.5 : 6.0),
      dropAt + 0.6,
      math.max(dropAt + 0.8, targetTotal - 2.0),
    );
    final secondDropEnd = safeClampDouble(
      dropPeakEnd + (isDrop ? 4.0 : 5.0),
      dropPeakEnd,
      math.max(dropPeakEnd, targetTotal - 1.5),
    );

    final themePrefix = cleanTheme.isNotEmpty ? '[$cleanTheme] ' : '';

    final shots = <ShotItem>[
      ShotItem(
        id: 'shot_1',
        index: 1,
        startSec: 0.0,
        endSec: _round2(introEnd),
        sectionLabel: 'INTRO',
        shotType: 'WIDE',
        title: isId ? 'Establishing Hook (Suasana Awal)' : 'Establishing Hook',
        direction: isId
            ? '${themePrefix}Rekam pemandangan luas / lokasi utama dengan cahaya paling estetik untuk langsung membangun mood penonton di 3 detik pertama.'
            : '${themePrefix}Capture a wide establishing frame of the setting with rich lighting to set the mood in the first 3 seconds.',
        cameraMove: isId ? 'Diam stabil / Slow pan pelan' : 'Locked steady / Slow pan',
        recommendedFps: 24,
        recommendedSpeed: 1.0,
      ),
      ShotItem(
        id: 'shot_2',
        index: 2,
        startSec: _round2(introEnd),
        endSec: _round2(buildMid),
        sectionLabel: 'BUILD-UP',
        shotType: 'MEDIUM',
        title: isId ? 'Masuk ke Subjek Utama' : 'Subject Introduction',
        direction: isId
            ? 'Perkenalkan subjek utama sedang bersiap atau beraktivitas alami (jangan menatap kamera langsung agar terasa seperti film).'
            : 'Introduce your main subject naturally in motion or preparing (candid, unposed film feel).',
        cameraMove: isId ? 'Push-in pelan mendekat' : 'Gentle push-in',
        recommendedFps: fps,
        recommendedSpeed: isSlow ? 0.75 : 1.0,
      ),
      ShotItem(
        id: 'shot_3',
        index: 3,
        startSec: _round2(buildMid),
        endSec: _round2(dropAt),
        sectionLabel: 'PRE-DROP',
        shotType: 'CLOSE-UP',
        title: isId ? 'Detail Tekstur & Ketegangan' : 'Tactile Close-Up Details',
        direction: isId
            ? 'Ambil 2–3 detail dekat (tangan, objek, lampu, refleksi) untuk menaikkan ketegangan tepat sebelum beat drop masuk.'
            : 'Capture 2–3 tight tactile details (hands, objects, lights, reflections) to build tension right before the beat drop.',
        cameraMove: isId ? 'Handheld tipis / Rack Focus' : 'Subtle handheld / Rack focus',
        recommendedFps: 60,
        recommendedSpeed: isDrop ? 1.25 : 1.0,
      ),
      ShotItem(
        id: 'shot_4',
        index: 4,
        startSec: _round2(dropAt),
        endSec: _round2(dropPeakEnd),
        sectionLabel: 'BEAT DROP',
        shotType: 'TRACKING',
        title: isId ? 'Hero Shot — Puncak Energi Lagu!' : 'Hero Shot — Beat Drop Peak!',
        direction: isId
            ? 'Adegan paling keren & dinamis! Subjek bergerak menyusuri ruang atau momen klimaks — CineCut akan menaruh klip ini tepat di titik Drop + SFX Sub-Bass.'
            : 'Your strongest, most dynamic hero shot! Subject moving through space — CineCut locks this frame directly onto the Drop + Sub-Bass SFX.',
        cameraMove: isId ? 'Tracking cepat / Orbit mengelilingi subjek' : 'Dynamic tracking / Orbit',
        recommendedFps: 60,
        recommendedSpeed: isDrop ? 0.5 : 0.75,
        isDropMoment: true,
      ),
      if (secondDropEnd > dropPeakEnd + 1.0)
        ShotItem(
          id: 'shot_5',
          index: 5,
          startSec: _round2(dropPeakEnd),
          endSec: _round2(secondDropEnd),
          sectionLabel: 'PEAK FLOW',
          shotType: 'MEDIUM',
          title: isId ? 'Rangkaian Aksi & Reaksi' : 'Action & Reaction Flow',
          direction: isId
              ? 'Variasikan sudut kamera (low angle / over-the-shoulder) agar energi video tetap terjaga sampai akhir chorus.'
              : 'Vary your camera angle (low angle / over-the-shoulder) to sustain momentum through the chorus.',
          cameraMove: isId ? 'Follow shot mengikuti arah gerak' : 'Follow shot matching motion',
          recommendedFps: fps,
          recommendedSpeed: isDrop ? 1.2 : 1.0,
        ),
      ShotItem(
        id: 'shot_6',
        index: secondDropEnd > dropPeakEnd + 1.0 ? 6 : 5,
        startSec: _round2(secondDropEnd > dropPeakEnd + 1.0 ? secondDropEnd : dropPeakEnd),
        endSec: _round2(targetTotal),
        sectionLabel: 'OUTRO',
        shotType: 'WIDE',
        title: isId ? 'Closing Frame (Ruang Napas)' : 'Closing Breathing Frame',
        direction: isId
            ? 'Biarkan subjek menjauh atau tahan gambar tenang 3 detik terakhir untuk tempat fade-out & judul penutup.'
            : 'Let the subject drift away or hold a calm final frame for the smooth fade-out.',
        cameraMove: isId ? 'Pull-back pelan / Statis' : 'Slow pull-back / Static',
        recommendedFps: 24,
        recommendedSpeed: 0.85,
      ),
    ];

    final title = cleanTheme.isNotEmpty
        ? cleanTheme.toUpperCase()
        : (isDrop
            ? (isId ? 'MIDNIGHT PULSE' : 'MIDNIGHT PULSE')
            : isSlow
                ? (isId ? 'QUIET HOURS' : 'QUIET HOURS')
                : (isId ? 'CINEMA DIARY' : 'CINEMA DIARY'));

    return MusicBlueprint(
      conceptTitle: title,
      moodSummary: mood,
      lyricsOrVibeInsight: isId
          ? 'Dianalisis lokal oleh Swift DSP (${music.bpm.round()} BPM, Drop di ${dropAt.toStringAsFixed(1)}s). Tambahkan Gemini API Key di tab Otak AI agar AI juga mendengarkan lirik & instrumen lagu.'
          : 'Analyzed offline by Swift DSP (${music.bpm.round()} BPM, Drop at ${dropAt.toStringAsFixed(1)}s). Add a Gemini API Key in the Brain tab for full lyrics & musical listening.',
      recommendedCineLensTone: tone,
      recommendedFps: fps,
      editingStyleSummary: editStyle,
      shots: shots,
      generatedByAi: false,
    );
  }

  // --------------------------------------------------------------------------
  // MODE 2: SECOND BRAIN AUTO-DIRECTOR (FOOTAGE + MUSIC -> TIMELINE EDL)
  // --------------------------------------------------------------------------

  Future<DirectedCutResult> directTimelineCut({
    required List<AnalyzedClip> clips,
    MusicAnalysis? music,
    double musicStartSec = 0.0,
    required String vibe,
    required String brief,
    required bool isId,
    String? geminiApiKey,
    String geminiModel = 'gemini-2.5-flash',
    ({String base64, String mimeType, double duration})? audioSnippet,
  }) async {
    if (clips.isEmpty) {
      return DirectedCutResult(
        clips: const [],
        rationale: isId ? 'Belum ada klip untuk diedit.' : 'No clips to edit.',
        suggestedTitle: '',
        suggestedSubtitle: '',
        suggestedTitleStyle: 'none',
        generatedByAi: false,
      );
    }

    final key = (geminiApiKey ?? '').trim();
    String? fallbackReason;
    if (key.isNotEmpty) {
      try {
        final aiOutcome = await _callGeminiDirector(
          apiKey: key,
          model: geminiModel,
          clips: clips,
          music: music,
          musicStartSec: musicStartSec,
          audioSnippet: audioSnippet,
          vibe: vibe,
          brief: brief,
          isId: isId,
        );
        if (aiOutcome.result != null && aiOutcome.result!.clips.isNotEmpty) {
          return aiOutcome.result!;
        }
        fallbackReason = aiOutcome.error ??
            (isId
                ? 'Respons Gemini kosong — memakai Offline DSP.'
                : 'Empty Gemini response — using Offline DSP.');
      } catch (e) {
        fallbackReason = isId
            ? 'Gemini gagal ($e) — memakai Offline DSP.'
            : 'Gemini failed ($e) — using Offline DSP.';
      }
    }

    final offline = buildOfflineDirectedCut(
      clips: clips,
      music: music,
      musicStartSec: musicStartSec,
      vibe: vibe,
      brief: brief,
      isId: isId,
    );
    if (fallbackReason == null) return offline;
    return DirectedCutResult(
      clips: offline.clips,
      rationale: offline.rationale,
      suggestedTitle: offline.suggestedTitle,
      suggestedSubtitle: offline.suggestedSubtitle,
      suggestedTitleStyle: offline.suggestedTitleStyle,
      generatedByAi: false,
      aiFallbackReason: fallbackReason,
    );
  }

  /// 100% Offline Music-Aware Auto-Director:
  /// Adapts shot order, trim duration, speed, transitions, and Beat Drop placement
  /// dynamically to the loaded song's BPM, beat grid, and energy profile!
  DirectedCutResult buildOfflineDirectedCut({
    required List<AnalyzedClip> clips,
    MusicAnalysis? music,
    double musicStartSec = 0.0,
    String vibe = 'auto',
    String brief = '',
    bool isId = true,
  }) {
    final pace = _resolveEffectivePace(music: music, vibe: vibe);
    final bpm = music?.bpm ?? (pace == 'chill_lofi' ? 84.0 : pace == 'high_energy_drop' ? 128.0 : 106.0);
    final beatSec = 60.0 / safeClampDouble(bpm, 68.0, 172.0);
    final rawDrop = music != null ? (music.dropSec - math.max(0.0, musicStartSec)) : 7.5;
    final dropSec = rawDrop >= 1.2 ? rawDrop : 6.0;

    // 1. Score & Story-Sort clips:
    //    - Opener / Hook: sharp, moderate-to-calm, decent exposure
    //    - Hero Drop Clip: highest motionScore + good sharpness!
    //    - Outro: calmest remaining clip
    final pool = List<AnalyzedClip>.from(clips);
    AnalyzedClip? heroDropClip;
    if (pool.length >= 2) {
      pool.sort((a, b) =>
          (b.motionScore * 0.7 + b.sharpness * 0.3)
              .compareTo(a.motionScore * 0.7 + a.sharpness * 0.3));
      heroDropClip = pool.removeAt(0);
    }

    // Order remaining clips: calm/establishing -> rising motion -> calm closer
    pool.sort((a, b) => a.motionScore.compareTo(b.motionScore));
    final ordered = <AnalyzedClip>[];
    if (pool.isNotEmpty) {
      // Pick sharpest calm shot as Hook/Intro
      final introCandidates = pool.take(math.max(1, (pool.length / 2).ceil())).toList()
        ..sort((a, b) => b.qualityScore.compareTo(a.qualityScore));
      final opener = introCandidates.first;
      pool.remove(opener);
      ordered.add(opener);
    }
    ordered.addAll(pool);

    // 2. Determine musical bar duration per shot based on song pace!
    double targetSlotDuration(bool inDropZone, bool isOpener) {
      switch (pace) {
        case 'chill_lofi':
          return (beatSec * (isOpener ? 6.0 : 4.0)).clamp(2.4, 4.4);
        case 'high_energy_drop':
          return (beatSec * (inDropZone ? 2.0 : 3.0)).clamp(0.85, 2.2);
        case 'dynamic_upbeat':
          return (beatSec * (inDropZone ? 3.0 : 4.0)).clamp(1.3, 2.6);
        default:
          return (beatSec * (isOpener ? 5.0 : 4.0)).clamp(1.8, 3.2);
      }
    }

    // 3. Assemble timeline placing heroDropClip cleanly at the song's Beat Drop!
    final result = <TimelineClip>[];
    var timelineCursor = 0.0;
    var dropPlaced = false;
    var seqIndex = 0;

    TimelineClip makeSegment(
      AnalyzedClip c, {
      required double desiredDur,
      required bool isDropCue,
      required bool isOpener,
    }) {
      // Speed intelligence: slow-mo 60fps clips on Drop or Chill pace; ramp fast on high-energy build
      double speed = 1.0;
      if (isDropCue && c.fps >= 48.0) {
        speed = 0.55;
      } else if (pace == 'chill_lofi' && c.fps >= 48.0 && !c.hasDialogue) {
        speed = 0.65;
      } else if (pace == 'high_energy_drop' && !isDropCue && !c.hasDialogue && c.duration > 4.0) {
        speed = 1.25;
      }

      // Snap to golden segment (skip camera shake at start/end!) safely even for short clips
      final safeDur = math.max(0.15, c.duration);
      final minClipSpan = math.min(0.4, safeDur);
      final usableStart = safeClampDouble(c.bestStartSec, 0.0, math.max(0.0, safeDur - minClipSpan));
      final usableEnd = safeClampDouble(c.bestEndSec, math.min(safeDur, usableStart + minClipSpan), safeDur);
      final usableSpan = math.max(minClipSpan, usableEnd - usableStart);
      final minNeeded = math.min(0.5, usableSpan);
      final neededSourceDur = safeClampDouble(desiredDur * speed, minNeeded, usableSpan);

      // Center inside golden segment unless dialogue clip (keep from bestStart)
      final start = c.hasDialogue
          ? usableStart
          : safeClampDouble(
              usableStart + math.max(0.0, (usableSpan - neededSourceDur) * 0.35),
              0.0,
              math.max(0.0, safeDur - minClipSpan),
            );
      final end = safeClampDouble(
        start + neededSourceDur,
        math.min(safeDur, start + math.min(0.35, safeDur)),
        safeDur,
      );

      final String transition;
      if (isOpener) {
        transition = 'hard_cut';
      } else if (isDropCue) {
        transition = pace == 'chill_lofi' ? 'dissolve' : 'flash';
      } else if (pace == 'chill_lofi') {
        transition = (seqIndex % 2 == 0) ? 'dissolve' : 'dip_black';
      } else if (pace == 'high_energy_drop') {
        transition = 'hard_cut';
      } else {
        transition = (seqIndex % 3 == 0) ? 'dissolve' : 'hard_cut';
      }

      final double vol = c.hasDialogue
          ? 1.0
          : (music != null ? (pace == 'chill_lofi' ? 0.32 : 0.14) : 0.85);

      final note = isDropCue
          ? (isId ? 'Hero Shot dikunci pas Beat Drop!' : 'Hero shot locked to Beat Drop!')
          : isOpener
              ? (isId ? 'Opening Hook paling stabil & tajam' : 'Sharpest calm opening hook')
              : c.hasDialogue
                  ? (isId ? 'Suara bicara terdeteksi (Auto-Ducking aktif)' : 'Speech detected (Auto-Ducking active)')
                  : (isId ? 'Sinkron ritme ${bpm.round()} BPM' : 'Beat-synced at ${bpm.round()} BPM');

      seqIndex++;
      return TimelineClip(
        id: 'tl_${c.id}_$seqIndex',
        sourceClipId: c.id,
        path: c.path,
        name: c.name,
        thumbPath: c.thumbPath,
        filmstripPaths: c.filmstripPaths,
        sourceStart: _round2(start),
        sourceEnd: _round2(end),
        sourceDuration: c.duration,
        speed: speed,
        transition: transition,
        volume: vol,
        hasDialogue: c.hasDialogue,
        isDropCue: isDropCue,
        directorNote: note,
      );
    }

    for (var i = 0; i < ordered.length; i++) {
      // Check if it's time to unleash the Hero Drop Clip!
      if (!dropPlaced && heroDropClip != null && (timelineCursor >= dropSec - 1.0 || i == math.max(1, ordered.length ~/ 2))) {
        final dropDur = targetSlotDuration(true, false) * (pace == 'chill_lofi' ? 1.15 : 1.35);
        final seg = makeSegment(
          heroDropClip,
          desiredDur: dropDur,
          isDropCue: true,
          isOpener: false,
        );
        result.add(seg);
        timelineCursor += seg.timelineDuration;
        dropPlaced = true;
      }

      final c = ordered[i];
      final isOpener = result.isEmpty;
      final inDropZone = timelineCursor >= dropSec;
      var desired = targetSlotDuration(inDropZone, isOpener);

      // If next clip is right before Drop, trim cleanly so Hero lands ON the exact Drop timestamp!
      if (!dropPlaced && heroDropClip != null && timelineCursor + desired > dropSec && dropSec - timelineCursor >= 0.8) {
        desired = dropSec - timelineCursor;
      }

      final seg = makeSegment(
        c,
        desiredDur: desired,
        isDropCue: false,
        isOpener: isOpener,
      );
      result.add(seg);
      timelineCursor += seg.timelineDuration;
    }

    if (!dropPlaced && heroDropClip != null) {
      final seg = makeSegment(
        heroDropClip,
        desiredDur: targetSlotDuration(true, false),
        isDropCue: true,
        isOpener: result.isEmpty,
      );
      result.add(seg);
    }

    final cleanBrief = brief.trim();
    final suggestedTitle = cleanBrief.isNotEmpty
        ? cleanBrief.split(' ').take(3).join(' ').toUpperCase()
        : (pace == 'high_energy_drop'
            ? 'AFTER DARK'
            : pace == 'chill_lofi'
                ? 'QUIET FRAMES'
                : 'CINECUT REEL');
    final suggestedSub = music != null
        ? '${bpm.round()} BPM · 24FPS CINEMA CUT'
        : 'SHOT ON CINELENS · 24FPS';
    final titleStyle = pace == 'high_energy_drop'
        ? 'neon'
        : pace == 'chill_lofi'
            ? 'a24'
            : 'mono';

    final rationale = isId
        ? 'Dirangkai otomatis mengikuti lagu (${bpm.round()} BPM · ${_paceName(pace, true)}): klip paling stabil dipasang sebagai Hook pembuka, klip gerak tertinggi dikunci tepat di Beat Drop (${dropSec.toStringAsFixed(1)}s) dengan transisi ${pace == 'chill_lofi' ? 'Dissolve lembut' : 'Film Flash + Sub-Bass'}, dan tiap klip dipotong ke golden segment bebas goyang.'
        : 'Auto-directed to your track (${bpm.round()} BPM · ${_paceName(pace, false)}): sharpest calm shot opens as Hook, highest-motion hero locks onto the Beat Drop (${dropSec.toStringAsFixed(1)}s), and every clip trims to its shake-free golden segment.';

    return DirectedCutResult(
      clips: result,
      rationale: rationale,
      suggestedTitle: suggestedTitle,
      suggestedSubtitle: suggestedSub,
      suggestedTitleStyle: titleStyle,
      generatedByAi: false,
    );
  }

  // --------------------------------------------------------------------------
  // GEMINI 2.5 FLASH MULTIMODAL REST CALLS (AUDIO + VISION + STRUCTURED JSON)
  // --------------------------------------------------------------------------

  Future<({MusicBlueprint? blueprint, String? error})> _callGeminiBlueprint({
    required String apiKey,
    required String model,
    required MusicAnalysis music,
    required double musicStartSec,
    required String themeHint,
    required ({String base64, String mimeType, double duration}) audioSnippet,
    required bool isId,
  }) async {
    final lang = isId ? 'Indonesian' : 'English';
    final offset = math.max(0.0, musicStartSec);
    final effDur = math.max(1.0, music.duration - offset);
    final shiftedDrop = (music.dropSec - offset) > 0.5
        ? (music.dropSec - offset)
        : math.min(effDur * 0.42, 10.0);
    final sectionsSummary = music.sections
        .map((s) {
          final st = math.max(0.0, s.start - offset);
          final en = math.max(st, s.end - offset);
          return '${s.label}: ${st.toStringAsFixed(1)}s-${en.toStringAsFixed(1)}s (energy ${s.energy.toStringAsFixed(2)})';
        })
        .join(', ');

    final prompt = '''
You are an elite Cinema Director & Music Video Editor partnering with CineLens iOS (which has real film LUTs: Metro Teal Night, Blue Hour Rooftop, Orange & Teal, Nordic Slate, Tokyo Petrol 500T, Cool Chrome 100, CineStill 800T, Kodak Portra 400, Kodak 2383, Leica Chiaroscuro, Fuji Classic Chrome).

Listen carefully to the attached music track (tempo, instruments, mood, vocals/lyrics, build-up, and beat drop).
On-device DSP telemetry (timestamps relative to the attached audio snippet starting at 0.0s):
- Effective duration: ${effDur.toStringAsFixed(1)}s (snippet: ${audioSnippet.duration.toStringAsFixed(1)}s)
- Measured BPM: ${music.bpm.toStringAsFixed(1)}
- Main Beat Drop timestamp: ${shiftedDrop.toStringAsFixed(2)}s
- Sections: $sectionsSummary
- User creative theme (optional): ${themeHint.isEmpty ? 'Auto-invent from the song mood & lyrics!' : themeHint}

Create a practical, inspiring second-by-second shooting blueprint & shot list (5 to 7 shots covering 0s up to ~${math.min(effDur, 35.0).toStringAsFixed(1)}s, placing a hero shot right at the Beat Drop ${shiftedDrop.toStringAsFixed(1)}s).
Write all user-facing text in crisp, evocative $lang.

Return ONLY valid JSON matching this exact schema:
{
  "conceptTitle": "Short cinematic 2-4 word film title",
  "moodSummary": "1-2 sentences describing the song vibe & visual world",
  "lyricsOrVibeInsight": "What you heard in the song (instruments/vocals/lyrics/drop energy) and why this visual concept fits",
  "recommendedCineLensTone": "Best 1-2 CineLens LUT names from the list above",
  "recommendedFps": 24,
  "editingStyleSummary": "How CineCut should edit this song (cut length, speed ramp, transitions)",
  "shots": [
    {
      "startSec": 0.0,
      "endSec": 4.2,
      "sectionLabel": "INTRO",
      "shotType": "WIDE",
      "title": "Short shot title",
      "direction": "Concrete visual & acting/framing direction easy to shoot on iPhone",
      "cameraMove": "Slow pan / Handheld / Tracking / Static",
      "recommendedFps": 24,
      "recommendedSpeed": 1.0,
      "isDropMoment": false
    }
  ]
}
''';

    final res = await _postGeminiJson(
      apiKey: apiKey,
      model: model,
      parts: [
        {
          'inlineData': {
            'mimeType': audioSnippet.mimeType,
            'data': audioSnippet.base64,
          },
        },
        {'text': prompt},
      ],
    );
    final jsonMap = res.json;
    if (jsonMap == null) return (blueprint: null, error: res.error);

    final rawShots = (jsonMap['shots'] as List?) ?? const [];
    final shots = <ShotItem>[];
    final maxShotDur = math.max(1.0, effDur);
    for (var i = 0; i < rawShots.length; i++) {
      final m = rawShots[i];
      if (m is! Map) continue;
      final start = safeClampDouble(
        ((m['startSec'] as num?) ?? (i * 4.0)).toDouble(),
        0.0,
        math.max(0.0, maxShotDur - 0.5),
      );
      final end = safeClampDouble(
        ((m['endSec'] as num?) ?? (start + 4.0)).toDouble(),
        math.min(maxShotDur, start + 0.5),
        maxShotDur,
      );
      shots.add(ShotItem(
        id: 'ai_shot_${i + 1}',
        index: i + 1,
        startSec: _round2(start),
        endSec: _round2(end),
        sectionLabel: (m['sectionLabel'] as String?) ?? 'SCENE',
        shotType: ((m['shotType'] as String?) ?? 'MEDIUM').toUpperCase(),
        title: (m['title'] as String?) ?? 'Shot ${i + 1}',
        direction: (m['direction'] as String?) ?? '',
        cameraMove: (m['cameraMove'] as String?) ?? 'Steady',
        recommendedFps: ((m['recommendedFps'] as num?) ?? 24).toInt(),
        recommendedSpeed: safeClampDouble(((m['recommendedSpeed'] as num?) ?? 1.0).toDouble(), 0.4, 2.0),
        isDropMoment: (m['isDropMoment'] as bool?) ?? false,
      ));
    }
    if (shots.isEmpty) {
      return (blueprint: null, error: 'Gemini returned 0 shots.');
    }

    return (
      blueprint: MusicBlueprint(
        conceptTitle: (jsonMap['conceptTitle'] as String?) ?? 'CINECUT CONCEPT',
        moodSummary: (jsonMap['moodSummary'] as String?) ?? '',
        lyricsOrVibeInsight: (jsonMap['lyricsOrVibeInsight'] as String?) ?? '',
        recommendedCineLensTone: (jsonMap['recommendedCineLensTone'] as String?) ?? 'Metro Teal Night',
        recommendedFps: ((jsonMap['recommendedFps'] as num?) ?? 24).toInt(),
        editingStyleSummary: (jsonMap['editingStyleSummary'] as String?) ?? '',
        shots: shots,
        generatedByAi: true,
      ),
      error: null,
    );
  }

  Future<({DirectedCutResult? result, String? error})> _callGeminiDirector({
    required String apiKey,
    required String model,
    required List<AnalyzedClip> clips,
    MusicAnalysis? music,
    required double musicStartSec,
    ({String base64, String mimeType, double duration})? audioSnippet,
    required String vibe,
    required String brief,
    required bool isId,
  }) async {
    final lang = isId ? 'Indonesian' : 'English';
    final parts = <Map<String, dynamic>>[];

    if (audioSnippet != null && audioSnippet.base64.isNotEmpty) {
      parts.add({
        'inlineData': {
          'mimeType': audioSnippet.mimeType,
          'data': audioSnippet.base64,
        },
      });
    }

    // Send 1 representative middle keyframe per clip (max 14 clips) to keep request lightning-fast!
    final capped = clips.take(14).toList();
    final clipSpecs = StringBuffer();
    for (var i = 0; i < capped.length; i++) {
      final c = capped[i];
      clipSpecs.writeln(
        'Clip $i: duration=${c.duration.toStringAsFixed(2)}s, golden=[${c.bestStartSec.toStringAsFixed(2)}..${c.bestEndSec.toStringAsFixed(2)}], fps=${c.fps.round()}, motion=${c.motionScore.toStringAsFixed(2)}, brightness=${c.brightness.toStringAsFixed(2)}, hasDialogue=${c.hasDialogue}',
      );
      if (c.keyframesBase64.isNotEmpty) {
        final midKf = c.keyframesBase64[c.keyframesBase64.length ~/ 2];
        parts.add({
          'inlineData': {
            'mimeType': 'image/jpeg',
            'data': midKf,
          },
        });
      }
    }

    final offset = math.max(0.0, musicStartSec);
    final shiftedDrop = music == null
        ? 0.0
        : ((music.dropSec - offset) > 0.5 ? (music.dropSec - offset) : 6.0);
    final shiftedBeats = music == null
        ? const <double>[]
        : music.beats
            .map((b) => b - offset)
            .where((b) => b >= 0.0)
            .take(36)
            .toList();

    final musicInfo = music == null
        ? 'No music track attached (focus on natural narrative storytelling & J/L cuts).'
        : 'Music track attached (timestamps aligned to timeline 0.0s): BPM=${music.bpm.toStringAsFixed(1)}, pace=${music.paceProfile}, Main Beat Drop=${shiftedDrop.toStringAsFixed(2)}s, key beats=${shiftedBeats.map((b) => b.toStringAsFixed(2)).join(", ")}';

    final prompt = '''
You are the "Second Brain" AI Cinema Director inside CineCut iOS.
You have listened to the music track (if attached) and inspected the keyframe images of ${capped.length} raw clips (indexed 0 to ${capped.length - 1}, in order of the attached JPEG images).

$musicInfo
User vibe preference: $vibe
User creative brief: ${brief.isEmpty ? 'Infer the best cinematic story arc automatically from the footage & music!' : brief}

Clip technical telemetry:
$clipSpecs

Assemble the BEST cinematic edit (story-ordered, NOT blindly chronological!):
- Start with the most compelling Hook / Establishing shot.
- Build momentum toward the Beat Drop (if music attached), placing the strongest dynamic clip right on the drop (`"isDropCue": true`).
- Match cut durations, speed (`0.5` slow-mo for 60fps hero/moody shots, `1.0` normal, `1.25-1.5` energetic ramp), and transitions (`"hard_cut"`, `"dissolve"`, `"dip_black"`, `"flash"`, `"zoom_in"`) strictly to the song's emotion and tempo.
- Stay strictly inside each clip's `[0, duration]` bounds (`sourceEnd - sourceStart >= 0.6`).
- Write `rationale` and `directorNote` in crisp $lang.

Return ONLY valid JSON:
{
  "rationale": "2-sentence director explanation of the story arc & why this cut fits the music",
  "suggestedTitle": "2-3 word cinema opening title",
  "suggestedSubtitle": "Short mono subtitle (e.g. JAKARTA · 24FPS)",
  "suggestedTitleStyle": "a24 | mono | neon | slate | lower_third | none",
  "edl": [
    {
      "clipIndex": 0,
      "sourceStart": 0.4,
      "sourceEnd": 2.8,
      "speed": 1.0,
      "transition": "hard_cut",
      "isDropCue": false,
      "directorNote": "Why this shot goes here"
    }
  ]
}
''';

    parts.add({'text': prompt});

    final res = await _postGeminiJson(
      apiKey: apiKey,
      model: model,
      parts: parts,
    );
    final jsonMap = res.json;
    if (jsonMap == null) return (result: null, error: res.error);

    final rawEdl = (jsonMap['edl'] as List?) ?? const [];
    final segments = <TimelineClip>[];
    for (var i = 0; i < rawEdl.length; i++) {
      final m = rawEdl[i];
      if (m is! Map) continue;
      final idx = ((m['clipIndex'] as num?) ?? -1).toInt();
      if (idx < 0 || idx >= capped.length) continue;
      final c = capped[idx];
      final safeDur = math.max(0.15, c.duration);
      final minSpan = math.min(0.45, safeDur);
      final start = safeClampDouble(
        ((m['sourceStart'] as num?) ?? c.bestStartSec).toDouble(),
        0.0,
        math.max(0.0, safeDur - minSpan),
      );
      final end = safeClampDouble(
        ((m['sourceEnd'] as num?) ?? c.bestEndSec).toDouble(),
        math.min(safeDur, start + minSpan),
        safeDur,
      );
      final speed = safeClampDouble(((m['speed'] as num?) ?? 1.0).toDouble(), 0.45, 2.0);
      final rawTrans = (m['transition'] as String?) ?? 'hard_cut';
      final transition = const {'hard_cut', 'dissolve', 'dip_black', 'flash', 'zoom_in'}
              .contains(rawTrans)
          ? rawTrans
          : 'hard_cut';
      final isDropCue = (m['isDropCue'] as bool?) ?? false;
      final vol = c.hasDialogue ? 1.0 : (music != null ? 0.22 : 0.85);

      segments.add(TimelineClip(
        id: 'ai_tl_${c.id}_$i',
        sourceClipId: c.id,
        path: c.path,
        name: c.name,
        thumbPath: c.thumbPath,
        filmstripPaths: c.filmstripPaths,
        sourceStart: _round2(start),
        sourceEnd: _round2(end),
        sourceDuration: c.duration,
        speed: speed,
        transition: transition,
        volume: vol,
        hasDialogue: c.hasDialogue,
        isDropCue: isDropCue,
        directorNote: (m['directorNote'] as String?) ?? '',
      ));
    }

    if (segments.isEmpty) {
      return (result: null, error: 'Gemini returned an empty EDL.');
    }

    final rawStyle = (jsonMap['suggestedTitleStyle'] as String?) ?? 'mono';
    final style = const {'a24', 'mono', 'neon', 'slate', 'lower_third', 'none'}.contains(rawStyle)
        ? rawStyle
        : 'mono';

    return (
      result: DirectedCutResult(
        clips: segments,
        rationale: (jsonMap['rationale'] as String?) ?? '',
        suggestedTitle: (jsonMap['suggestedTitle'] as String?) ?? '',
        suggestedSubtitle: (jsonMap['suggestedSubtitle'] as String?) ?? '',
        suggestedTitleStyle: style,
        generatedByAi: true,
      ),
      error: null,
    );
  }

  Future<({Map<String, dynamic>? json, String? error})> _postGeminiJson({
    required String apiKey,
    required String model,
    required List<Map<String, dynamic>> parts,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey',
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 25);
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      final body = jsonEncode({
        'contents': [
          {'parts': parts},
        ],
        'generationConfig': {
          'responseMimeType': 'application/json',
          'temperature': 0.65,
        },
      });
      req.add(utf8.encode(body));
      final res = await req.close().timeout(const Duration(seconds: 60));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        String apiMsg = 'HTTP ${res.statusCode}';
        try {
          final errJson = jsonDecode(text);
          if (errJson is Map && errJson['error'] is Map) {
            final m = (errJson['error'] as Map)['message'];
            if (m is String && m.isNotEmpty) {
              apiMsg = 'HTTP ${res.statusCode}: $m';
            }
          }
        } catch (_) {}
        return (json: null, error: apiMsg);
      }
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        return (json: null, error: 'Invalid Gemini JSON payload.');
      }
      final candidates = decoded['candidates'] as List?;
      if (candidates == null || candidates.isEmpty) {
        return (json: null, error: 'Gemini returned no candidates.');
      }
      final content = (candidates.first as Map)['content'] as Map?;
      final resParts = content?['parts'] as List?;
      if (resParts == null || resParts.isEmpty) {
        return (json: null, error: 'Gemini returned empty parts.');
      }
      // Gemini 2.5 Pro/Flash may emit thought parts (`"thought": true`) before the JSON answer.
      // Scan non-thought parts from last to first to reliably extract the structured JSON object.
      for (var i = resParts.length - 1; i >= 0; i--) {
        final part = resParts[i];
        if (part is! Map) continue;
        if (part['thought'] == true) continue;
        final rawText = part['text'] as String?;
        if (rawText == null || rawText.trim().isEmpty) continue;
        try {
          final parsed = parseJsonObject(rawText);
          if (parsed != null) return (json: parsed, error: null);
        } catch (_) {}
      }
      // Final fallback: try all parts in reverse order
      for (var i = resParts.length - 1; i >= 0; i--) {
        final part = resParts[i];
        if (part is! Map) continue;
        final rawText = part['text'] as String?;
        if (rawText == null || rawText.trim().isEmpty) continue;
        try {
          final parsed = parseJsonObject(rawText);
          if (parsed != null) return (json: parsed, error: null);
        } catch (_) {}
      }
      return (json: null, error: 'Could not parse JSON from Gemini response.');
    } finally {
      client.close(force: true);
    }
  }

  /// Exposed helper for safe JSON extraction (handles markdown code fences cleanly).
  static Map<String, dynamic>? parseJsonObject(String raw) {
    var s = raw.trim();
    if (s.startsWith('```')) {
      final firstNewline = s.indexOf('\n');
      if (firstNewline != -1) s = s.substring(firstNewline + 1);
      if (s.endsWith('```')) s = s.substring(0, s.length - 3);
      s = s.trim();
    }
    final start = s.indexOf('{');
    final end = s.lastIndexOf('}');
    if (start == -1 || end <= start) return null;
    final parsed = jsonDecode(s.substring(start, end + 1));
    return parsed is Map<String, dynamic> ? parsed : null;
  }

  static String _resolveEffectivePace({
    required MusicAnalysis? music,
    required String vibe,
  }) {
    if (vibe == 'moody' || vibe == 'coffee') return 'chill_lofi';
    if (vibe == 'drop' || vibe == 'street') return 'high_energy_drop';
    if (vibe == 'dynamic') return 'dynamic_upbeat';
    return music?.paceProfile ?? 'mid_cinematic';
  }

  static String _paceName(String pace, bool isId) {
    switch (pace) {
      case 'chill_lofi':
        return isId ? 'Moody / Santai' : 'Moody / Chill';
      case 'high_energy_drop':
        return isId ? 'Beat Drop Cepat' : 'High-Energy Drop';
      case 'dynamic_upbeat':
        return isId ? 'Dinamis / Upbeat' : 'Dynamic / Upbeat';
      default:
        return isId ? 'Sinematik Seimbang' : 'Balanced Cinema';
    }
  }

  static double _round2(num v) => (v.toDouble() * 100.0).round() / 100.0;
}
