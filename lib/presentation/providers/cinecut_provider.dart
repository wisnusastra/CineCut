import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/native_engine_service.dart';
import '../../data/second_brain_service.dart';
import '../../domain/models/cinecut_models.dart';

class CineCutState {
  final MusicAnalysis? music;
  final MusicBlueprint? blueprint;
  final List<AnalyzedClip> clips;
  final List<TimelineClip> timeline;
  final String directorRationale;
  final bool lastCutByAi;
  final String selectedVibe; // auto, moody, street, coffee, drop
  final String creativeBrief;
  final String conceptThemeHint;
  final GlobalPolish polish;
  final List<ExportedMaster> exports;

  final bool busyMusic;
  final bool busyBlueprint;
  final bool busyImportingClips;
  final bool busyDirecting;
  final bool busyRendering;
  final String? statusMessage;
  final String? errorMessage;

  // Settings (persisted)
  final bool hydrated;
  final String geminiApiKey;
  final String geminiModel;

  const CineCutState({
    this.music,
    this.blueprint,
    this.clips = const [],
    this.timeline = const [],
    this.directorRationale = '',
    this.lastCutByAi = false,
    this.selectedVibe = 'auto',
    this.creativeBrief = '',
    this.conceptThemeHint = '',
    this.polish = const GlobalPolish(),
    this.exports = const [],
    this.busyMusic = false,
    this.busyBlueprint = false,
    this.busyImportingClips = false,
    this.busyDirecting = false,
    this.busyRendering = false,
    this.statusMessage,
    this.errorMessage,
    this.hydrated = false,
    this.geminiApiKey = '',
    this.geminiModel = 'gemini-2.5-flash',
  });

  bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;

  double get totalTimelineDuration =>
      timeline.fold<double>(0.0, (sum, c) => sum + c.timelineDuration);

  CineCutState copyWith({
    MusicAnalysis? music,
    bool clearMusic = false,
    MusicBlueprint? blueprint,
    bool clearBlueprint = false,
    List<AnalyzedClip>? clips,
    List<TimelineClip>? timeline,
    String? directorRationale,
    bool? lastCutByAi,
    String? selectedVibe,
    String? creativeBrief,
    String? conceptThemeHint,
    GlobalPolish? polish,
    List<ExportedMaster>? exports,
    bool? busyMusic,
    bool? busyBlueprint,
    bool? busyImportingClips,
    bool? busyDirecting,
    bool? busyRendering,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
    bool? hydrated,
    String? geminiApiKey,
    String? geminiModel,
  }) {
    return CineCutState(
      music: clearMusic ? null : (music ?? this.music),
      blueprint: clearBlueprint ? null : (blueprint ?? this.blueprint),
      clips: clips ?? this.clips,
      timeline: timeline ?? this.timeline,
      directorRationale: directorRationale ?? this.directorRationale,
      lastCutByAi: lastCutByAi ?? this.lastCutByAi,
      selectedVibe: selectedVibe ?? this.selectedVibe,
      creativeBrief: creativeBrief ?? this.creativeBrief,
      conceptThemeHint: conceptThemeHint ?? this.conceptThemeHint,
      polish: polish ?? this.polish,
      exports: exports ?? this.exports,
      busyMusic: busyMusic ?? this.busyMusic,
      busyBlueprint: busyBlueprint ?? this.busyBlueprint,
      busyImportingClips: busyImportingClips ?? this.busyImportingClips,
      busyDirecting: busyDirecting ?? this.busyDirecting,
      busyRendering: busyRendering ?? this.busyRendering,
      statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      hydrated: hydrated ?? this.hydrated,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      geminiModel: geminiModel ?? this.geminiModel,
    );
  }
}

final nativeEngineProvider = Provider<NativeEngineService>((ref) {
  final svc = NativeEngineService()..ensureBound();
  return svc;
});

final secondBrainProvider = Provider<SecondBrainService>(
  (ref) => const SecondBrainService(),
);

final cineCutProvider =
    StateNotifierProvider<CineCutNotifier, CineCutState>((ref) {
  return CineCutNotifier(
    engine: ref.watch(nativeEngineProvider),
    brain: ref.watch(secondBrainProvider),
  );
});

class CineCutNotifier extends StateNotifier<CineCutState> {
  static const _kApiKey = 'cinecut_gemini_api_key';
  static const _kModel = 'cinecut_gemini_model';
  static const _kAspect = 'cinecut_default_aspect';
  static const _kColor = 'cinecut_default_color';
  static const _kDucking = 'cinecut_default_ducking';
  static const _kSfx = 'cinecut_default_sfx';

  final NativeEngineService engine;
  final SecondBrainService brain;

  CineCutNotifier({
    required this.engine,
    required this.brain,
  }) : super(const CineCutState()) {
    _hydrate();
  }

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = prefs.getString(_kApiKey) ?? '';
      final model = prefs.getString(_kModel) ?? 'gemini-2.5-flash';
      final aspect = prefs.getString(_kAspect) ?? '9:16';
      final color = prefs.getString(_kColor) ?? 'srgb';
      final ducking = prefs.getBool(_kDucking) ?? true;
      final sfx = prefs.getBool(_kSfx) ?? true;
      state = state.copyWith(
        hydrated: true,
        geminiApiKey: key,
        geminiModel: model,
        polish: state.polish.copyWith(
          aspectRatio: aspect,
          colorProfile: color,
          autoDucking: ducking,
          enableSfx: sfx,
        ),
      );
    } catch (_) {
      state = state.copyWith(hydrated: true);
    }
    await refreshExports();
  }

  Future<void> saveAiSettings({
    required String apiKey,
    required String model,
  }) async {
    final cleanKey = apiKey.trim();
    state = state.copyWith(geminiApiKey: cleanKey, geminiModel: model);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kApiKey, cleanKey);
    await prefs.setString(_kModel, model);
  }

  Future<void> saveDefaultDelivery({
    String? aspectRatio,
    String? colorProfile,
    bool? autoDucking,
    bool? enableSfx,
  }) async {
    final next = state.polish.copyWith(
      aspectRatio: aspectRatio,
      colorProfile: colorProfile,
      autoDucking: autoDucking,
      enableSfx: enableSfx,
    );
    state = state.copyWith(polish: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAspect, next.aspectRatio);
    await prefs.setString(_kColor, next.colorProfile);
    await prefs.setBool(_kDucking, next.autoDucking);
    await prefs.setBool(_kSfx, next.enableSfx);
  }

  void clearError() => state = state.copyWith(clearError: true);

  void setConceptThemeHint(String text) =>
      state = state.copyWith(conceptThemeHint: text);

  void setCreativeBrief(String text) =>
      state = state.copyWith(creativeBrief: text);

  void setSelectedVibe(String vibe) =>
      state = state.copyWith(selectedVibe: vibe);

  void updatePolish(GlobalPolish polish) =>
      state = state.copyWith(polish: polish);

  // --------------------------------------------------------------------------
  // MUSIC LAB: IMPORT AUDIO / EXTRACT AUDIO FROM VIDEO + DSP + SHOT LIST
  // --------------------------------------------------------------------------

  Future<void> importAudioFile({required bool isId}) async {
    if (state.busyMusic) return;
    state = state.copyWith(busyMusic: true, clearError: true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['mp3', 'm4a', 'wav', 'aac', 'aiff'],
      );
      if (picked == null || picked.files.isEmpty || picked.files.first.path == null) {
        state = state.copyWith(busyMusic: false);
        return;
      }
      final file = picked.files.first;
      // Copy picked audio out of iOS tmp/ inbox into persistent Documents/cinecut_audio
      // so iOS sandbox cleanup never invalidates the music track before rendering!
      var persistedPath = file.path!;
      try {
        final docs = await getApplicationDocumentsDirectory();
        final audioDir = Directory('${docs.path}/cinecut_audio');
        await audioDir.create(recursive: true);
        final ext = file.name.contains('.') ? file.name.split('.').last : 'm4a';
        final dst = '${audioDir.path}/MUSIC_${DateTime.now().millisecondsSinceEpoch}.$ext';
        await File(persistedPath).copy(dst);
        persistedPath = dst;
      } catch (_) {}
      await _loadAndAnalyzeMusic(
        audioPath: persistedPath,
        displayName: file.name,
        isId: isId,
      );
    } catch (e) {
      state = state.copyWith(
        busyMusic: false,
        errorMessage: _cleanError(e),
      );
    }
  }

  Future<void> extractAudioFromReferenceVideo({required bool isId}) async {
    if (state.busyMusic) return;
    state = state.copyWith(busyMusic: true, clearError: true);
    String? tempRefVideo;
    try {
      final paths = await engine.pickVideosFromPhotos(limit: 1);
      if (paths.isEmpty) {
        state = state.copyWith(busyMusic: false);
        return;
      }
      tempRefVideo = paths.first;
      state = state.copyWith(
        statusMessage: isId
            ? 'Mengekstrak audio dari video referensi...'
            : 'Extracting audio from reference video...',
      );
      final extractedPath = await engine.extractAudioFromVideo(tempRefVideo);
      final fileName = extractedPath.split('/').last;
      await _loadAndAnalyzeMusic(
        audioPath: extractedPath,
        displayName: isId ? 'Audio Referensi ($fileName)' : 'Ref Audio ($fileName)',
        isId: isId,
      );
    } catch (e) {
      state = state.copyWith(
        busyMusic: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    } finally {
      // Remove the copied reference video immediately so it never leaks storage!
      if (tempRefVideo != null) {
        try {
          await engine.deleteFile(tempRefVideo);
        } catch (_) {}
      }
    }
  }

  Future<void> _loadAndAnalyzeMusic({
    required String audioPath,
    required String displayName,
    required bool isId,
  }) async {
    state = state.copyWith(
      statusMessage: isId
          ? 'Menganalisis BPM, beat & titik Drop...'
          : 'Analyzing BPM, beats & Drop...',
    );
    final analysis = await engine.analyzeMusicTrack(
      audioPath: audioPath,
      name: displayName,
    );
    state = state.copyWith(
      music: analysis,
      clearBlueprint: true,
      busyMusic: false,
      clearStatus: true,
      polish: state.polish.copyWith(musicStartSec: 0.0),
    );
    // Auto-generate initial shooting concept right after loading music!
    await generateShotListBlueprint(isId: isId);
  }

  void clearMusic() {
    state = state.copyWith(clearMusic: true, clearBlueprint: true);
  }

  Future<void> generateShotListBlueprint({required bool isId}) async {
    final music = state.music;
    if (music == null || state.busyBlueprint) return;
    state = state.copyWith(
      busyBlueprint: true,
      clearError: true,
      statusMessage: state.hasGeminiKey
          ? (isId
              ? 'AI mendengarkan lagu & menyusun konsep footage...'
              : 'AI listening to song & designing shot list...')
          : (isId
              ? 'Menyusun shot list berdasarkan beat & Drop lagu...'
              : 'Building shot list from song beats & Drop...'),
    );
    try {
      ({String base64, String mimeType, double duration})? snippet;
      if (state.hasGeminiKey) {
        try {
          snippet = await engine.prepareAudioForAI(
            audioPath: music.path,
            startSec: state.polish.musicStartSec,
            maxSeconds: 45.0,
          );
        } catch (_) {}
      }
      final blueprint = await brain.generateMusicBlueprint(
        music: music,
        themeHint: state.conceptThemeHint,
        isId: isId,
        geminiApiKey: state.geminiApiKey,
        geminiModel: state.geminiModel,
        audioSnippet: snippet,
      );
      state = state.copyWith(
        blueprint: blueprint,
        busyBlueprint: false,
        clearStatus: true,
      );
    } catch (e) {
      state = state.copyWith(
        busyBlueprint: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  void toggleShotCompleted(String shotId) {
    final bp = state.blueprint;
    if (bp == null) return;
    final nextShots = bp.shots
        .map((s) => s.id == shotId ? s.copyWith(completed: !s.completed) : s)
        .toList();
    state = state.copyWith(blueprint: bp.copyWith(shots: nextShots));
  }

  Future<void> attachClipToShot(String shotId, {required bool isId}) async {
    final bp = state.blueprint;
    if (bp == null) return;
    try {
      final paths = await engine.pickVideosFromPhotos(limit: 1);
      if (paths.isEmpty) return;
      final path = paths.first;
      final clip = await engine.analyzeClip(
        id: 'clip_${DateTime.now().microsecondsSinceEpoch}',
        videoPath: path,
        name: path.split('/').last,
      );
      final updatedClips = [...state.clips, clip];
      final updatedShots = bp.shots
          .map((s) => s.id == shotId
              ? s.copyWith(completed: true, attachedClipPath: path)
              : s)
          .toList();
      state = state.copyWith(
        clips: updatedClips,
        blueprint: bp.copyWith(shots: updatedShots),
      );
    } catch (e) {
      state = state.copyWith(errorMessage: _cleanError(e));
    }
  }

  /// Assembles timeline directly in the exact order of filmed Shot List slots!
  void assembleFromShotList({required bool isId}) {
    final bp = state.blueprint;
    if (bp == null) return;
    final byPath = {for (final c in state.clips) c.path: c};
    final built = <TimelineClip>[];
    for (final shot in bp.shots) {
      final path = shot.attachedClipPath;
      if (path == null) continue;
      final analyzed = byPath[path];
      if (analyzed == null) continue;
      final speed = shot.recommendedSpeed.clamp(0.5, 2.0);
      final neededSrc = (shot.duration * speed).clamp(0.5, analyzed.duration);
      final start = analyzed.bestStartSec
          .clamp(0.0, (analyzed.duration - neededSrc).clamp(0.0, analyzed.duration));
      final end = (start + neededSrc).clamp(start + 0.4, analyzed.duration);
      built.add(TimelineClip(
        id: 'shot_tl_${shot.id}',
        sourceClipId: analyzed.id,
        path: analyzed.path,
        name: shot.title,
        thumbPath: analyzed.thumbPath,
        sourceStart: start,
        sourceEnd: end,
        sourceDuration: analyzed.duration,
        speed: speed,
        transition: shot.isDropMoment ? 'flash' : 'hard_cut',
        volume: analyzed.hasDialogue ? 1.0 : 0.2,
        hasDialogue: analyzed.hasDialogue,
        isDropCue: shot.isDropMoment,
        directorNote: '${shot.sectionLabel} · ${shot.shotType}',
      ));
    }
    if (built.isEmpty) return;
    state = state.copyWith(
      timeline: built,
      directorRationale: isId
          ? 'Timeline dirakit persis mengikuti urutan Shot List (${built.length} adegan) & ritme lagu.'
          : 'Timeline assembled directly from your filmed Shot List (${built.length} shots).',
      polish: state.polish.copyWith(
        titleText: bp.conceptTitle,
        titleSubtitle: bp.recommendedCineLensTone.split('/').first.trim(),
        titleStyle: 'a24',
      ),
    );
  }

  // --------------------------------------------------------------------------
  // CUT STUDIO: FOOTAGE BIN, SECOND BRAIN DIRECTING, MANUAL TIMELINE EDITS
  // --------------------------------------------------------------------------

  Future<void> importFootageClips({required bool isId}) async {
    if (state.busyImportingClips) return;
    state = state.copyWith(
      busyImportingClips: true,
      clearError: true,
      statusMessage: isId
          ? 'Memilih & menganalisis kualitas klip video...'
          : 'Importing & analyzing footage quality...',
    );
    try {
      final paths = await engine.pickVideosFromPhotos(limit: 20);
      if (paths.isEmpty) {
        state = state.copyWith(busyImportingClips: false, clearStatus: true);
        return;
      }
      final analyzed = <AnalyzedClip>[];
      for (var i = 0; i < paths.length; i++) {
        state = state.copyWith(
          statusMessage: isId
              ? 'Menganalisis klip ${i + 1}/${paths.length} (gerak, ketajaman, golden segment)...'
              : 'Analyzing clip ${i + 1}/${paths.length} (motion, sharpness, golden trim)...',
        );
        final p = paths[i];
        try {
          final item = await engine.analyzeClip(
            id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
            videoPath: p,
            name: 'CLIP ${state.clips.length + analyzed.length + 1}',
          );
          analyzed.add(item);
        } catch (_) {}
      }
      final nextClips = [...state.clips, ...analyzed];
      // If timeline is still empty, seed it immediately with golden segments
      final nextTimeline = state.timeline.isEmpty
          ? analyzed
              .map((c) => TimelineClip(
                    id: 'init_${c.id}',
                    sourceClipId: c.id,
                    path: c.path,
                    name: c.name,
                    thumbPath: c.thumbPath,
                    sourceStart: c.bestStartSec,
                    sourceEnd: c.bestEndSec,
                    sourceDuration: c.duration,
                    hasDialogue: c.hasDialogue,
                  ))
              .toList()
          : state.timeline;

      state = state.copyWith(
        clips: nextClips,
        timeline: nextTimeline,
        busyImportingClips: false,
        clearStatus: true,
      );
    } catch (e) {
      state = state.copyWith(
        busyImportingClips: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  void removeSourceClip(String clipId) {
    final removed = state.clips.where((c) => c.id == clipId).toList();
    final removedPaths = removed.map((c) => c.path).toSet();
    final bp = state.blueprint;
    final nextBp = (bp == null || removedPaths.isEmpty)
        ? bp
        : bp.copyWith(
            shots: bp.shots
                .map((s) => (s.attachedClipPath != null &&
                        removedPaths.contains(s.attachedClipPath))
                    ? s.copyWith(clearAttachment: true)
                    : s)
                .toList(),
          );
    state = state.copyWith(
      clips: state.clips.where((c) => c.id != clipId).toList(),
      timeline: state.timeline.where((t) => t.sourceClipId != clipId).toList(),
      blueprint: nextBp,
    );
  }

  Future<void> directMyCut({required bool isId}) async {
    if (state.clips.isEmpty || state.busyDirecting) return;
    state = state.copyWith(
      busyDirecting: true,
      clearError: true,
      statusMessage: state.hasGeminiKey
          ? (isId
              ? 'Second Brain AI menonton klip & mendengarkan lagu untuk menyusun edit...'
              : 'Second Brain AI watching clips & listening to music to direct cut...')
          : (isId
              ? 'Menyusun urutan cerita, beat-sync & Beat Drop otomatis...'
              : 'Auto-directing story order, beat-sync & Beat Drop...'),
    );
    try {
      ({String base64, String mimeType, double duration})? snippet;
      if (state.hasGeminiKey && state.music != null) {
        try {
          snippet = await engine.prepareAudioForAI(
            audioPath: state.music!.path,
            startSec: state.polish.musicStartSec,
            maxSeconds: 45.0,
          );
        } catch (_) {}
      }

      final directed = await brain.directTimelineCut(
        clips: state.clips,
        music: state.music,
        vibe: state.selectedVibe,
        brief: state.creativeBrief,
        isId: isId,
        geminiApiKey: state.geminiApiKey,
        geminiModel: state.geminiModel,
        audioSnippet: snippet,
      );

      state = state.copyWith(
        timeline: directed.clips,
        directorRationale: directed.rationale,
        lastCutByAi: directed.generatedByAi,
        polish: state.polish.copyWith(
          titleText: state.polish.titleText.isEmpty
              ? directed.suggestedTitle
              : state.polish.titleText,
          titleSubtitle: state.polish.titleSubtitle.isEmpty
              ? directed.suggestedSubtitle
              : state.polish.titleSubtitle,
          titleStyle: state.polish.titleStyle == 'none'
              ? directed.suggestedTitleStyle
              : state.polish.titleStyle,
        ),
        busyDirecting: false,
        clearStatus: true,
      );
    } catch (e) {
      state = state.copyWith(
        busyDirecting: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  void updateTimelineClip(TimelineClip updated) {
    state = state.copyWith(
      timeline: state.timeline
          .map((c) => c.id == updated.id ? updated : c)
          .toList(),
    );
  }

  void moveTimelineClip(int fromIndex, int toIndex) {
    if (fromIndex < 0 ||
        fromIndex >= state.timeline.length ||
        toIndex < 0 ||
        toIndex >= state.timeline.length) {
      return;
    }
    final list = List<TimelineClip>.from(state.timeline);
    final item = list.removeAt(fromIndex);
    list.insert(toIndex, item);
    state = state.copyWith(timeline: list);
  }

  void removeTimelineClip(String id) {
    state = state.copyWith(
      timeline: state.timeline.where((c) => c.id != id).toList(),
    );
  }

  // --------------------------------------------------------------------------
  // RENDER MASTER & EXPORTS LIBRARY
  // --------------------------------------------------------------------------

  Future<String?> renderCurrentTimeline({
    bool saveToPhotos = false,
    required bool isId,
  }) async {
    if (state.timeline.isEmpty || state.busyRendering) return null;
    state = state.copyWith(
      busyRendering: true,
      clearError: true,
      statusMessage: isId
          ? 'Merender master video GPU (Metal)...'
          : 'Rendering master video on Metal GPU...',
    );
    try {
      final out = await engine.renderTimeline(
        clips: state.timeline,
        polish: state.polish,
        musicPath: state.music?.path,
        saveToPhotos: saveToPhotos,
      );
      await refreshExports();
      state = state.copyWith(busyRendering: false, clearStatus: true);
      return out.path;
    } catch (e) {
      state = state.copyWith(
        busyRendering: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
      return null;
    }
  }

  Future<void> cancelRender() async {
    await engine.cancelRender();
    state = state.copyWith(busyRendering: false, clearStatus: true);
  }

  Future<void> refreshExports() async {
    try {
      final list = await engine.listExports();
      state = state.copyWith(exports: list);
    } catch (_) {}
  }

  Future<void> deleteExport(String path) async {
    await engine.deleteFile(path);
    await refreshExports();
  }

  Future<void> saveExportToPhotos(String path) async {
    await engine.saveVideoToPhotos(path);
  }

  String _cleanError(Object error) {
    final s = error.toString();
    if (s.startsWith('Exception: ')) return s.substring(11);
    return s;
  }
}
