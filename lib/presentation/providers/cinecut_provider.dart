import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/native_engine_service.dart';
import '../../data/second_brain_service.dart';
import '../../domain/models/cinecut_models.dart';

class _HistorySnapshot {
  final List<TimelineClip> timeline;
  final GlobalPolish polish;
  const _HistorySnapshot(this.timeline, this.polish);
}

class CineCutState {
  final MusicAnalysis? music;
  final MusicBlueprint? blueprint;
  final List<AnalyzedClip> clips;
  final List<TimelineClip> timeline;
  final String? selectedClipId;
  final String directorRationale;
  final bool lastCutByAi;
  final String selectedVibe;
  final String creativeBrief;
  final String conceptThemeHint;
  final GlobalPolish polish;
  final List<ExportedMaster> exports;

  // NLE UI State
  final bool showLiveScope;
  final bool showSafeZones;
  final double timelineZoom; // 0.6 .. 3.0 (pixels/sec multiplier)
  final bool canUndo;
  final bool canRedo;

  final bool busyMusic;
  final bool busyBlueprint;
  final bool busyImportingClips;
  final String? busyAttachingShotId;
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
    this.selectedClipId,
    this.directorRationale = '',
    this.lastCutByAi = false,
    this.selectedVibe = 'auto',
    this.creativeBrief = '',
    this.conceptThemeHint = '',
    this.polish = const GlobalPolish(),
    this.exports = const [],
    this.showLiveScope = false,
    this.showSafeZones = false,
    this.timelineZoom = 1.0,
    this.canUndo = false,
    this.canRedo = false,
    this.busyMusic = false,
    this.busyBlueprint = false,
    this.busyImportingClips = false,
    this.busyAttachingShotId,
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

  TimelineClip? get selectedClip {
    if (selectedClipId == null) return null;
    for (final c in timeline) {
      if (c.id == selectedClipId) return c;
    }
    return null;
  }

  int get selectedClipIndex {
    if (selectedClipId == null) return -1;
    return timeline.indexWhere((c) => c.id == selectedClipId);
  }

  CineCutState copyWith({
    MusicAnalysis? music,
    bool clearMusic = false,
    MusicBlueprint? blueprint,
    bool clearBlueprint = false,
    List<AnalyzedClip>? clips,
    List<TimelineClip>? timeline,
    String? selectedClipId,
    bool clearSelection = false,
    String? directorRationale,
    bool? lastCutByAi,
    String? selectedVibe,
    String? creativeBrief,
    String? conceptThemeHint,
    GlobalPolish? polish,
    List<ExportedMaster>? exports,
    bool? showLiveScope,
    bool? showSafeZones,
    double? timelineZoom,
    bool? canUndo,
    bool? canRedo,
    bool? busyMusic,
    bool? busyBlueprint,
    bool? busyImportingClips,
    String? busyAttachingShotId,
    bool clearBusyAttachingShot = false,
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
      selectedClipId:
          clearSelection ? null : (selectedClipId ?? this.selectedClipId),
      directorRationale: directorRationale ?? this.directorRationale,
      lastCutByAi: lastCutByAi ?? this.lastCutByAi,
      selectedVibe: selectedVibe ?? this.selectedVibe,
      creativeBrief: creativeBrief ?? this.creativeBrief,
      conceptThemeHint: conceptThemeHint ?? this.conceptThemeHint,
      polish: polish ?? this.polish,
      exports: exports ?? this.exports,
      showLiveScope: showLiveScope ?? this.showLiveScope,
      showSafeZones: showSafeZones ?? this.showSafeZones,
      timelineZoom: timelineZoom ?? this.timelineZoom,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      busyMusic: busyMusic ?? this.busyMusic,
      busyBlueprint: busyBlueprint ?? this.busyBlueprint,
      busyImportingClips: busyImportingClips ?? this.busyImportingClips,
      busyAttachingShotId: clearBusyAttachingShot
          ? null
          : (busyAttachingShotId ?? this.busyAttachingShotId),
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
  static const _maxHistory = 30;

  final NativeEngineService engine;
  final SecondBrainService brain;

  final List<_HistorySnapshot> _undoStack = [];
  final List<_HistorySnapshot> _redoStack = [];
  Timer? _previewDebounce;
  bool _userModifiedPolishBeforeHydrate = false;

  CineCutNotifier({
    required this.engine,
    required this.brain,
  }) : super(const CineCutState()) {
    _hydrate();
  }

  @override
  void dispose() {
    _previewDebounce?.cancel();
    super.dispose();
  }

  void _pushHistory() {
    _undoStack.add(_HistorySnapshot(
      List<TimelineClip>.from(state.timeline),
      state.polish,
    ));
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  /// Captures the pre-edit snapshot once before a continuous drag (trim handle or slider).
  void pushHistoryCheckpoint() {
    _pushHistory();
    state = state.copyWith(
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_HistorySnapshot(
      List<TimelineClip>.from(state.timeline),
      state.polish,
    ));
    final prev = _undoStack.removeLast();
    state = state.copyWith(
      timeline: prev.timeline,
      polish: prev.polish,
      clearSelection: !prev.timeline.any((c) => c.id == state.selectedClipId),
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_HistorySnapshot(
      List<TimelineClip>.from(state.timeline),
      state.polish,
    ));
    final next = _redoStack.removeLast();
    state = state.copyWith(
      timeline: next.timeline,
      polish: next.polish,
      clearSelection: !next.timeline.any((c) => c.id == state.selectedClipId),
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  void schedulePreviewSync({bool immediate = false, double? seekTo}) {
    _previewDebounce?.cancel();
    if (immediate) {
      _syncPreviewNow(seekTo: seekTo);
      return;
    }
    _previewDebounce = Timer(const Duration(milliseconds: 110), () {
      _syncPreviewNow(seekTo: seekTo);
    });
  }

  Future<void> _syncPreviewNow({double? seekTo}) async {
    await engine.updatePreview(
      clips: state.timeline,
      polish: state.polish,
      musicPath: state.music?.path,
      seekTo: seekTo,
    );
    if (state.showLiveScope && state.timeline.isNotEmpty) {
      await engine.refreshLiveScope(seekTo ?? engine.playheadSec.value);
    }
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
        geminiApiKey: state.geminiApiKey.isEmpty ? key : state.geminiApiKey,
        geminiModel: model,
        polish: _userModifiedPolishBeforeHydrate
            ? state.polish
            : state.polish.copyWith(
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
    schedulePreviewSync();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kAspect, next.aspectRatio);
    await prefs.setString(_kColor, next.colorProfile);
    await prefs.setBool(_kDucking, next.autoDucking);
    await prefs.setBool(_kSfx, next.enableSfx);
  }

  void clearError() => state = state.copyWith(clearError: true);

  void selectClip(String? id) {
    state = id == null
        ? state.copyWith(clearSelection: true)
        : state.copyWith(selectedClipId: id);
  }

  void setTimelineZoom(double zoom) {
    state = state.copyWith(timelineZoom: zoom.clamp(0.55, 3.2));
  }

  void toggleSafeZones() {
    state = state.copyWith(showSafeZones: !state.showSafeZones);
  }

  Future<void> toggleLiveScope() async {
    final next = !state.showLiveScope;
    state = state.copyWith(showLiveScope: next);
    if (next && state.timeline.isNotEmpty) {
      await engine.refreshLiveScope(engine.playheadSec.value);
    }
  }

  void setConceptThemeHint(String text) =>
      state = state.copyWith(conceptThemeHint: text);

  void setCreativeBrief(String text) =>
      state = state.copyWith(creativeBrief: text);

  void setSelectedVibe(String vibe) =>
      state = state.copyWith(selectedVibe: vibe);

  void updatePolish(
    GlobalPolish polish, {
    bool recordHistory = false,
    bool syncPreview = true,
  }) {
    _userModifiedPolishBeforeHydrate = true;
    if (recordHistory) _pushHistory();
    state = state.copyWith(
      polish: polish,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    if (syncPreview) {
      schedulePreviewSync();
    }
  }

  // --------------------------------------------------------------------------
  // PREMIERE PRO & DAVINCI RESOLVE NLE TIMELINE OPERATIONS
  // --------------------------------------------------------------------------

  /// Razor Split (`✂`): splits the clip sitting under [playheadSec] into 2 clips!
  /// If [requiredClipId] is provided, only splits when the playhead lies inside that clip.
  bool splitAtPlayhead(double playheadSec, {String? requiredClipId}) {
    if (state.timeline.isEmpty) return false;
    var cursor = 0.0;
    for (var i = 0; i < state.timeline.length; i++) {
      final clip = state.timeline[i];
      final dur = clip.timelineDuration;
      final end = cursor + dur;
      if (playheadSec > cursor + 0.18 && playheadSec < end - 0.18) {
        if (requiredClipId != null && clip.id != requiredClipId) {
          return false;
        }
        final srcSpan = clip.sourceEnd - clip.sourceStart;
        if (srcSpan < 0.36) {
          return false;
        }
        final offsetTimeline = playheadSec - cursor;
        final splitSource = safeClampDouble(
          clip.sourceStart + offsetTimeline * clip.speed,
          clip.sourceStart + 0.18,
          clip.sourceEnd - 0.18,
        );
        if (splitSource <= clip.sourceStart + 0.15 ||
            splitSource >= clip.sourceEnd - 0.15) {
          return false;
        }
        _pushHistory();
        final left = clip.copyWith(sourceEnd: splitSource);
        final right = clip.copyWith(
          id: 'split_${DateTime.now().microsecondsSinceEpoch}',
          name: '${clip.name} B',
          sourceStart: splitSource,
          transition: 'hard_cut',
          isDropCue: false,
        );
        final next = List<TimelineClip>.from(state.timeline);
        next[i] = left;
        next.insert(i + 1, right);
        state = state.copyWith(
          timeline: next,
          selectedClipId: right.id,
          canUndo: _undoStack.isNotEmpty,
          canRedo: _redoStack.isNotEmpty,
        );
        schedulePreviewSync(immediate: true, seekTo: playheadSec);
        return true;
      }
      cursor = end;
    }
    return false;
  }

  void duplicateSelectedClip() {
    final idx = state.selectedClipIndex;
    if (idx < 0) return;
    _pushHistory();
    final orig = state.timeline[idx];
    final copy = orig.copyWith(
      id: 'dup_${DateTime.now().microsecondsSinceEpoch}',
      name: '${orig.name} Copy',
      isDropCue: false,
    );
    final next = List<TimelineClip>.from(state.timeline)..insert(idx + 1, copy);
    state = state.copyWith(
      timeline: next,
      selectedClipId: copy.id,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  /// DaVinci Resolve "Apply Grade to All Clips" — copies Primary Color + LUT to every clip!
  void applyColorToAllClips(TimelineClip source) {
    if (state.timeline.isEmpty) return;
    _pushHistory();
    final next = state.timeline
        .map((c) => c.copyWith(
              exposure: source.exposure,
              contrast: source.contrast,
              saturation: source.saturation,
              temperature: source.temperature,
              tint: source.tint,
              highlights: source.highlights,
              shadows: source.shadows,
              lift: source.lift,
              gamma: source.gamma,
              gain: source.gain,
              sharpen: source.sharpen,
              lutPreset: source.lutPreset,
            ))
        .toList();
    state = state.copyWith(
      timeline: next,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  void updateTimelineClip(
    TimelineClip updated, {
    bool recordHistory = false,
    bool immediatePreview = false,
  }) {
    if (recordHistory) _pushHistory();
    state = state.copyWith(
      timeline: state.timeline
          .map((c) => c.id == updated.id ? updated : c)
          .toList(),
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: immediatePreview);
  }

  void moveTimelineClip(int fromIndex, int toIndex) {
    if (fromIndex < 0 ||
        fromIndex >= state.timeline.length ||
        toIndex < 0 ||
        toIndex >= state.timeline.length ||
        fromIndex == toIndex) {
      return;
    }
    _pushHistory();
    final list = List<TimelineClip>.from(state.timeline);
    final item = list.removeAt(fromIndex);
    list.insert(toIndex, item);
    state = state.copyWith(
      timeline: list,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  void removeTimelineClip(String id) {
    _pushHistory();
    final next = state.timeline.where((c) => c.id != id).toList();
    state = state.copyWith(
      timeline: next,
      clearSelection: state.selectedClipId == id,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
    );
    schedulePreviewSync(immediate: true);
  }

  /// Computes timeline start time in seconds for clip at [index].
  double clipStartTime(int index) {
    var t = 0.0;
    for (var i = 0; i < index && i < state.timeline.length; i++) {
      t += state.timeline[i].timelineDuration;
    }
    return t;
  }

  // --------------------------------------------------------------------------
  // MUSIC LAB: IMPORT AUDIO / EXTRACT AUDIO + DSP + SHOT LIST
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
      state = state.copyWith(busyMusic: false, errorMessage: _cleanError(e));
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
      polish: state.polish.copyWith(musicStartSec: 0.0, musicMuted: false),
    );
    schedulePreviewSync(immediate: true);
    await generateShotListBlueprint(isId: isId);
  }

  void clearMusic() {
    state = state.copyWith(clearMusic: true, clearBlueprint: true);
    schedulePreviewSync(immediate: true);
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
        musicStartSec: state.polish.musicStartSec,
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
        errorMessage: blueprint.aiFallbackReason,
        clearError: blueprint.aiFallbackReason == null,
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
    if (state.blueprint == null || state.busyAttachingShotId != null) return;
    state = state.copyWith(
      busyAttachingShotId: shotId,
      clearError: true,
      statusMessage: isId
          ? 'Menganalisis klip untuk shot...'
          : 'Analyzing clip for shot...',
    );
    try {
      final paths = await engine.pickVideosFromPhotos(limit: 1);
      if (paths.isEmpty) {
        state = state.copyWith(clearBusyAttachingShot: true, clearStatus: true);
        return;
      }
      final path = paths.first;
      final clip = await engine.analyzeClip(
        id: 'clip_${DateTime.now().microsecondsSinceEpoch}',
        videoPath: path,
        name: 'SHOT ${state.clips.length + 1}',
      );
      // Re-read latest blueprint after await to prevent overwriting newer state
      final latestBp = state.blueprint;
      final updatedClips = [...state.clips, clip];
      final updatedShots = latestBp?.shots
          .map((s) => s.id == shotId
              ? s.copyWith(completed: true, attachedClipPath: path)
              : s)
          .toList();
      state = state.copyWith(
        clips: updatedClips,
        blueprint: (latestBp != null && updatedShots != null)
            ? latestBp.copyWith(shots: updatedShots)
            : latestBp,
        clearBusyAttachingShot: true,
        clearStatus: true,
      );
    } catch (e) {
      state = state.copyWith(
        clearBusyAttachingShot: true,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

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
      final safeDur = analyzed.duration > 0.15 ? analyzed.duration : 0.15;
      final minSpan = safeDur < 0.4 ? safeDur : 0.4;
      final speed = safeClampDouble(shot.recommendedSpeed, 0.5, 2.0);
      final neededSrc = safeClampDouble(shot.duration * speed, minSpan, safeDur);
      final maxStart = (safeDur - neededSrc) > 0.0 ? (safeDur - neededSrc) : 0.0;
      final start = safeClampDouble(analyzed.bestStartSec, 0.0, maxStart);
      final end = safeClampDouble(start + neededSrc, start + minSpan, safeDur);
      built.add(TimelineClip(
        id: 'shot_tl_${shot.id}',
        sourceClipId: analyzed.id,
        path: analyzed.path,
        name: shot.title,
        thumbPath: analyzed.thumbPath,
        filmstripPaths: analyzed.filmstripPaths,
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
    _pushHistory();
    state = state.copyWith(
      timeline: built,
      clearSelection: true,
      canUndo: _undoStack.isNotEmpty,
      canRedo: _redoStack.isNotEmpty,
      directorRationale: isId
          ? 'Timeline dirakit persis mengikuti urutan Shot List (${built.length} adegan) & ritme lagu.'
          : 'Timeline assembled directly from your filmed Shot List (${built.length} shots).',
      polish: state.polish.copyWith(
        titleText: bp.conceptTitle,
        titleSubtitle: bp.recommendedCineLensTone.split('/').first.trim(),
        titleStyle: 'a24',
      ),
    );
    schedulePreviewSync(immediate: true, seekTo: 0.0);
  }

  // --------------------------------------------------------------------------
  // MEDIA IMPORT & SECOND BRAIN DIRECTING
  // --------------------------------------------------------------------------

  Future<void> importFootageClips({required bool isId}) async {
    if (state.busyImportingClips) return;
    state = state.copyWith(
      busyImportingClips: true,
      clearError: true,
      statusMessage: isId
          ? 'Mengimpor & membuat filmstrip klip...'
          : 'Importing & building clip filmstrips...',
    );
    try {
      final paths = await engine.pickVideosFromPhotos(limit: 20);
      if (paths.isEmpty) {
        state = state.copyWith(busyImportingClips: false, clearStatus: true);
        return;
      }
      final analyzed = <AnalyzedClip>[];
      String? lastFail;
      for (var i = 0; i < paths.length; i++) {
        state = state.copyWith(
          statusMessage: isId
              ? 'Menganalisis klip ${i + 1}/${paths.length}...'
              : 'Analyzing clip ${i + 1}/${paths.length}...',
        );
        final p = paths[i];
        try {
          final item = await engine.analyzeClip(
            id: 'clip_${DateTime.now().microsecondsSinceEpoch}_$i',
            videoPath: p,
            name: 'CLIP ${state.clips.length + analyzed.length + 1}',
          );
          analyzed.add(item);
        } catch (e) {
          lastFail = _cleanError(e);
        }
      }
      if (analyzed.isEmpty) {
        state = state.copyWith(
          busyImportingClips: false,
          clearStatus: true,
          errorMessage: lastFail ??
              (isId
                  ? 'Gagal memuat klip video yang dipilih.'
                  : 'Failed to analyze selected video clips.'),
        );
        return;
      }
      _pushHistory();
      final appended = analyzed
          .map((c) => TimelineClip(
                id: 'tl_${c.id}',
                sourceClipId: c.id,
                path: c.path,
                name: c.name,
                thumbPath: c.thumbPath,
                filmstripPaths: c.filmstripPaths,
                sourceStart: c.bestStartSec,
                sourceEnd: c.bestEndSec,
                sourceDuration: c.duration,
                hasDialogue: c.hasDialogue,
              ))
          .toList();

      state = state.copyWith(
        clips: [...state.clips, ...analyzed],
        timeline: [...state.timeline, ...appended],
        canUndo: _undoStack.isNotEmpty,
        canRedo: _redoStack.isNotEmpty,
        busyImportingClips: false,
        clearStatus: true,
      );
      schedulePreviewSync(immediate: true);
    } catch (e) {
      state = state.copyWith(
        busyImportingClips: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  Future<void> directMyCut({required bool isId}) async {
    if (state.clips.isEmpty || state.busyDirecting) return;
    state = state.copyWith(
      busyDirecting: true,
      clearError: true,
      statusMessage: state.hasGeminiKey
          ? (isId
              ? 'Second Brain AI menonton klip & mendengarkan lagu...'
              : 'Second Brain AI watching clips & listening to song...')
          : (isId
              ? 'Merangkai timeline otomatis sesuai BPM & Beat Drop...'
              : 'Auto-directing timeline to BPM & Beat Drop...'),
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
        musicStartSec: state.polish.musicStartSec,
        vibe: state.selectedVibe,
        brief: state.creativeBrief,
        isId: isId,
        geminiApiKey: state.geminiApiKey,
        geminiModel: state.geminiModel,
        audioSnippet: snippet,
      );

      _pushHistory();
      state = state.copyWith(
        timeline: directed.clips,
        clearSelection: true,
        canUndo: _undoStack.isNotEmpty,
        canRedo: _redoStack.isNotEmpty,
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
        errorMessage: directed.aiFallbackReason,
        clearError: directed.aiFallbackReason == null,
      );
      schedulePreviewSync(immediate: true, seekTo: 0.0);
    } catch (e) {
      state = state.copyWith(
        busyDirecting: false,
        clearStatus: true,
        errorMessage: _cleanError(e),
      );
    }
  }

  // --------------------------------------------------------------------------
  // MASTER EXPORT & EXPORTS LIBRARY
  // --------------------------------------------------------------------------

  Future<({String path, bool savedToPhotos, String? saveError})?> renderCurrentTimeline({
    bool saveToPhotos = false,
    required bool isId,
  }) async {
    if (state.timeline.isEmpty || state.busyRendering) return null;
    state = state.copyWith(
      busyRendering: true,
      clearError: true,
      statusMessage: isId
          ? 'Merender master video di Metal GPU...'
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
      return (
        path: out.path,
        savedToPhotos: out.savedToPhotos,
        saveError: out.saveError,
      );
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
    try {
      await engine.cancelRender();
    } catch (_) {}
    state = state.copyWith(busyRendering: false, clearStatus: true);
  }

  Future<void> refreshExports() async {
    try {
      final list = await engine.listExports();
      state = state.copyWith(exports: list);
    } catch (_) {}
  }

  Future<void> deleteExport(String path) async {
    try {
      await engine.deleteFile(path);
      await refreshExports();
    } catch (e) {
      state = state.copyWith(errorMessage: _cleanError(e));
    }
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
