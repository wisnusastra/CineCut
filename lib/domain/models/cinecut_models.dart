class MusicSection {
  final String label;
  final double start;
  final double end;
  final double energy;

  const MusicSection({
    required this.label,
    required this.start,
    required this.end,
    required this.energy,
  });

  double get duration => (end - start).clamp(0.1, 600.0);

  factory MusicSection.fromMap(Map<Object?, Object?> map) {
    return MusicSection(
      label: (map['label'] as String?) ?? 'Section',
      start: ((map['start'] as num?) ?? 0.0).toDouble(),
      end: ((map['end'] as num?) ?? 0.0).toDouble(),
      energy: ((map['energy'] as num?) ?? 0.5).toDouble(),
    );
  }
}

class MusicAnalysis {
  final String path;
  final String name;
  final double duration;
  final double bpm;
  final List<double> beats;
  final double dropSec;
  final List<double> waveform;
  final List<double> energyCurve;
  final double avgEnergy;
  final String paceProfile; // chill_lofi, mid_cinematic, dynamic_upbeat, high_energy_drop
  final List<MusicSection> sections;

  const MusicAnalysis({
    required this.path,
    required this.name,
    required this.duration,
    required this.bpm,
    required this.beats,
    required this.dropSec,
    required this.waveform,
    required this.energyCurve,
    required this.avgEnergy,
    required this.paceProfile,
    required this.sections,
  });

  String paceLabel({required bool isId}) {
    switch (paceProfile) {
      case 'chill_lofi':
        return isId ? 'Santai / Moody' : 'Chill / Moody';
      case 'high_energy_drop':
        return isId ? 'Beat Drop Cepat' : 'High-Energy Drop';
      case 'dynamic_upbeat':
        return isId ? 'Dinamis / Upbeat' : 'Dynamic / Upbeat';
      default:
        return isId ? 'Sinematik Sedang' : 'Mid Cinematic';
    }
  }

  factory MusicAnalysis.fromNative({
    required String path,
    required String name,
    required Map<Object?, Object?> raw,
  }) {
    final beatsRaw = (raw['beats'] as List?) ?? const [];
    final waveRaw = (raw['waveform'] as List?) ?? const [];
    final energyRaw = (raw['energyCurve'] as List?) ?? const [];
    final secRaw = (raw['sections'] as List?) ?? const [];

    return MusicAnalysis(
      path: path,
      name: name,
      duration: ((raw['duration'] as num?) ?? 30.0).toDouble(),
      bpm: ((raw['bpm'] as num?) ?? 105.0).toDouble(),
      beats: beatsRaw.whereType<num>().map((e) => e.toDouble()).toList(),
      dropSec: ((raw['dropSec'] as num?) ?? 8.0).toDouble(),
      waveform: waveRaw.whereType<num>().map((e) => e.toDouble()).toList(),
      energyCurve: energyRaw.whereType<num>().map((e) => e.toDouble()).toList(),
      avgEnergy: ((raw['avgEnergy'] as num?) ?? 0.5).toDouble(),
      paceProfile: (raw['paceProfile'] as String?) ?? 'mid_cinematic',
      sections: secRaw
          .whereType<Map<Object?, Object?>>()
          .map(MusicSection.fromMap)
          .toList(),
    );
  }
}

class ShotItem {
  final String id;
  final int index;
  final double startSec;
  final double endSec;
  final String sectionLabel;
  final String shotType; // WIDE, MEDIUM, CLOSE-UP, TRACKING, DETAIL
  final String title;
  final String direction;
  final String cameraMove;
  final int recommendedFps;
  final double recommendedSpeed;
  final bool isDropMoment;
  final bool completed;
  final String? attachedClipPath;

  const ShotItem({
    required this.id,
    required this.index,
    required this.startSec,
    required this.endSec,
    required this.sectionLabel,
    required this.shotType,
    required this.title,
    required this.direction,
    required this.cameraMove,
    this.recommendedFps = 24,
    this.recommendedSpeed = 1.0,
    this.isDropMoment = false,
    this.completed = false,
    this.attachedClipPath,
  });

  double get duration => (endSec - startSec).clamp(0.4, 60.0);

  ShotItem copyWith({
    bool? completed,
    String? attachedClipPath,
    bool clearAttachment = false,
  }) {
    return ShotItem(
      id: id,
      index: index,
      startSec: startSec,
      endSec: endSec,
      sectionLabel: sectionLabel,
      shotType: shotType,
      title: title,
      direction: direction,
      cameraMove: cameraMove,
      recommendedFps: recommendedFps,
      recommendedSpeed: recommendedSpeed,
      isDropMoment: isDropMoment,
      completed: completed ?? this.completed,
      attachedClipPath:
          clearAttachment ? null : (attachedClipPath ?? this.attachedClipPath),
    );
  }
}

class MusicBlueprint {
  final String conceptTitle;
  final String moodSummary;
  final String lyricsOrVibeInsight;
  final String recommendedCineLensTone;
  final int recommendedFps;
  final String editingStyleSummary;
  final List<ShotItem> shots;
  final bool generatedByAi;

  const MusicBlueprint({
    required this.conceptTitle,
    required this.moodSummary,
    required this.lyricsOrVibeInsight,
    required this.recommendedCineLensTone,
    required this.recommendedFps,
    required this.editingStyleSummary,
    required this.shots,
    required this.generatedByAi,
  });

  MusicBlueprint copyWith({List<ShotItem>? shots}) {
    return MusicBlueprint(
      conceptTitle: conceptTitle,
      moodSummary: moodSummary,
      lyricsOrVibeInsight: lyricsOrVibeInsight,
      recommendedCineLensTone: recommendedCineLensTone,
      recommendedFps: recommendedFps,
      editingStyleSummary: editingStyleSummary,
      shots: shots ?? this.shots,
      generatedByAi: generatedByAi,
    );
  }
}

class AnalyzedClip {
  final String id;
  final String path;
  final String name;
  final double duration;
  final int width;
  final int height;
  final double fps;
  final bool isPortrait;
  final bool hasAudio;
  final bool hasDialogue;
  final double audioRms;
  final double brightness;
  final double sharpness;
  final double motionScore;
  final double bestStartSec;
  final double bestEndSec;
  final String thumbPath;
  final List<String> keyframesBase64;

  const AnalyzedClip({
    required this.id,
    required this.path,
    required this.name,
    required this.duration,
    required this.width,
    required this.height,
    required this.fps,
    required this.isPortrait,
    required this.hasAudio,
    required this.hasDialogue,
    required this.audioRms,
    required this.brightness,
    required this.sharpness,
    required this.motionScore,
    required this.bestStartSec,
    required this.bestEndSec,
    required this.thumbPath,
    required this.keyframesBase64,
  });

  double get qualityScore =>
      (sharpness * 0.55 + (1.0 - (brightness - 0.52).abs()) * 0.45)
          .clamp(0.0, 1.0);

  factory AnalyzedClip.fromNative({
    required String id,
    required String name,
    required Map<Object?, Object?> raw,
  }) {
    final kfRaw = (raw['keyframesBase64'] as List?) ?? const [];
    return AnalyzedClip(
      id: id,
      path: (raw['path'] as String?) ?? '',
      name: name,
      duration: ((raw['duration'] as num?) ?? 3.0).toDouble(),
      width: ((raw['width'] as num?) ?? 1080).toInt(),
      height: ((raw['height'] as num?) ?? 1920).toInt(),
      fps: ((raw['fps'] as num?) ?? 24.0).toDouble(),
      isPortrait: (raw['isPortrait'] as bool?) ?? true,
      hasAudio: (raw['hasAudio'] as bool?) ?? false,
      hasDialogue: (raw['hasDialogue'] as bool?) ?? false,
      audioRms: ((raw['audioRms'] as num?) ?? 0.0).toDouble(),
      brightness: ((raw['brightness'] as num?) ?? 0.5).toDouble(),
      sharpness: ((raw['sharpness'] as num?) ?? 0.5).toDouble(),
      motionScore: ((raw['motionScore'] as num?) ?? 0.35).toDouble(),
      bestStartSec: ((raw['bestStartSec'] as num?) ?? 0.0).toDouble(),
      bestEndSec: ((raw['bestEndSec'] as num?) ?? 3.0).toDouble(),
      thumbPath: (raw['thumbPath'] as String?) ?? '',
      keyframesBase64: kfRaw.whereType<String>().toList(),
    );
  }
}

class TimelineClip {
  final String id;
  final String sourceClipId;
  final String path;
  final String name;
  final String thumbPath;
  final double sourceStart;
  final double sourceEnd;
  final double sourceDuration;
  final double speed; // 0.5 .. 2.0
  final String transition; // hard_cut, dissolve, dip_black, flash
  final double volume; // 0.0 .. 1.5
  final bool hasDialogue;
  final bool isDropCue;
  final String directorNote;

  const TimelineClip({
    required this.id,
    required this.sourceClipId,
    required this.path,
    required this.name,
    required this.thumbPath,
    required this.sourceStart,
    required this.sourceEnd,
    required this.sourceDuration,
    this.speed = 1.0,
    this.transition = 'hard_cut',
    this.volume = 0.55,
    this.hasDialogue = false,
    this.isDropCue = false,
    this.directorNote = '',
  });

  double get timelineDuration =>
      ((sourceEnd - sourceStart).clamp(0.15, sourceDuration) /
              speed.clamp(0.35, 2.5))
          .clamp(0.15, 300.0);

  TimelineClip copyWith({
    double? sourceStart,
    double? sourceEnd,
    double? speed,
    String? transition,
    double? volume,
    bool? hasDialogue,
    bool? isDropCue,
    String? directorNote,
  }) {
    return TimelineClip(
      id: id,
      sourceClipId: sourceClipId,
      path: path,
      name: name,
      thumbPath: thumbPath,
      sourceStart: sourceStart ?? this.sourceStart,
      sourceEnd: sourceEnd ?? this.sourceEnd,
      sourceDuration: sourceDuration,
      speed: speed ?? this.speed,
      transition: transition ?? this.transition,
      volume: volume ?? this.volume,
      hasDialogue: hasDialogue ?? this.hasDialogue,
      isDropCue: isDropCue ?? this.isDropCue,
      directorNote: directorNote ?? this.directorNote,
    );
  }

  Map<String, dynamic> toNativeMap() => <String, dynamic>{
        'path': path,
        'sourceStart': sourceStart,
        'sourceEnd': sourceEnd,
        'speed': speed,
        'transition': transition,
        'volume': volume,
        'hasDialogue': hasDialogue,
        'isDropCue': isDropCue,
      };
}

class GlobalPolish {
  final String aspectRatio; // 9:16, 16:9, 2.39:1, 4:5
  final String resolution; // 1080p, 4k
  final int fps; // 24, 30
  final String colorProfile; // srgb, p3
  final bool letterbox;
  final double filmGrain;
  final double vignette;
  final double cinemaContrast;
  final String titleText;
  final String titleSubtitle;
  final String titleStyle; // none, a24, mono, neon, slate
  final double musicStartSec;
  final double musicVolume;
  final bool autoDucking;
  final bool enableSfx;

  const GlobalPolish({
    this.aspectRatio = '9:16',
    this.resolution = '1080p',
    this.fps = 24,
    this.colorProfile = 'srgb',
    this.letterbox = false,
    this.filmGrain = 0.22,
    this.vignette = 0.24,
    this.cinemaContrast = 0.18,
    this.titleText = '',
    this.titleSubtitle = '',
    this.titleStyle = 'none',
    this.musicStartSec = 0.0,
    this.musicVolume = 0.80,
    this.autoDucking = true,
    this.enableSfx = true,
  });

  GlobalPolish copyWith({
    String? aspectRatio,
    String? resolution,
    int? fps,
    String? colorProfile,
    bool? letterbox,
    double? filmGrain,
    double? vignette,
    double? cinemaContrast,
    String? titleText,
    String? titleSubtitle,
    String? titleStyle,
    double? musicStartSec,
    double? musicVolume,
    bool? autoDucking,
    bool? enableSfx,
  }) {
    return GlobalPolish(
      aspectRatio: aspectRatio ?? this.aspectRatio,
      resolution: resolution ?? this.resolution,
      fps: fps ?? this.fps,
      colorProfile: colorProfile ?? this.colorProfile,
      letterbox: letterbox ?? this.letterbox,
      filmGrain: filmGrain ?? this.filmGrain,
      vignette: vignette ?? this.vignette,
      cinemaContrast: cinemaContrast ?? this.cinemaContrast,
      titleText: titleText ?? this.titleText,
      titleSubtitle: titleSubtitle ?? this.titleSubtitle,
      titleStyle: titleStyle ?? this.titleStyle,
      musicStartSec: musicStartSec ?? this.musicStartSec,
      musicVolume: musicVolume ?? this.musicVolume,
      autoDucking: autoDucking ?? this.autoDucking,
      enableSfx: enableSfx ?? this.enableSfx,
    );
  }
}

class DirectedCutResult {
  final List<TimelineClip> clips;
  final String rationale;
  final String suggestedTitle;
  final String suggestedSubtitle;
  final String suggestedTitleStyle;
  final bool generatedByAi;

  const DirectedCutResult({
    required this.clips,
    required this.rationale,
    required this.suggestedTitle,
    required this.suggestedSubtitle,
    required this.suggestedTitleStyle,
    required this.generatedByAi,
  });
}

class ExportedMaster {
  final String path;
  final String name;
  final double duration;
  final int sizeBytes;
  final int createdAtMs;
  final String thumbPath;

  const ExportedMaster({
    required this.path,
    required this.name,
    required this.duration,
    required this.sizeBytes,
    required this.createdAtMs,
    required this.thumbPath,
  });

  String get formattedSize {
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  factory ExportedMaster.fromMap(Map<Object?, Object?> raw) {
    return ExportedMaster(
      path: (raw['path'] as String?) ?? '',
      name: (raw['name'] as String?) ?? 'CINECUT.mp4',
      duration: ((raw['duration'] as num?) ?? 0.0).toDouble(),
      sizeBytes: ((raw['sizeBytes'] as num?) ?? 0).toInt(),
      createdAtMs: ((raw['createdAtMs'] as num?) ?? 0).toInt(),
      thumbPath: (raw['thumbPath'] as String?) ?? '',
    );
  }
}
