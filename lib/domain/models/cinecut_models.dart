/// Safe clamp that never throws [ArgumentError] if [maxVal] < [minVal] or [value] is NaN/infinite.
double safeClampDouble(double value, double minVal, double maxVal) {
  if (!value.isFinite) return minVal;
  if (maxVal < minVal) return maxVal;
  if (value < minVal) return minVal;
  if (value > maxVal) return maxVal;
  return value;
}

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
  final String paceProfile;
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
  final String shotType;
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
  final String? aiFallbackReason;

  const MusicBlueprint({
    required this.conceptTitle,
    required this.moodSummary,
    required this.lyricsOrVibeInsight,
    required this.recommendedCineLensTone,
    required this.recommendedFps,
    required this.editingStyleSummary,
    required this.shots,
    required this.generatedByAi,
    this.aiFallbackReason,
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
      aiFallbackReason: aiFallbackReason,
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
  final List<String> filmstripPaths;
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
    this.filmstripPaths = const [],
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
    final fsRaw = (raw['filmstripPaths'] as List?) ?? const [];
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
      filmstripPaths: fsRaw.whereType<String>().toList(),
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
  final List<String> filmstripPaths;
  final double sourceStart;
  final double sourceEnd;
  final double sourceDuration;
  final double speed; // 0.25 .. 4.0
  final String transition; // hard_cut, dissolve, dip_black, flash, zoom_in
  final double transitionDuration; // 0.12 .. 0.80
  final double volume; // 0.0 .. 2.0
  final bool muted;
  final bool hasDialogue;
  final bool isDropCue;
  final String directorNote;

  // Premiere Pro Transform & Motion
  final double scale; // 1.0 .. 2.5
  final double rotationDeg; // -180 .. 180
  final bool flipH;

  // DaVinci Resolve Primary Color Grading + Lift / Gamma / Gain + Look
  final double exposure; // -2.0 .. 2.0
  final double contrast; // -0.5 .. 0.5
  final double saturation; // -1.0 .. 1.0
  final double temperature; // -1.0 .. 1.0
  final double tint; // -1.0 .. 1.0
  final double highlights; // -1.0 .. 1.0
  final double shadows; // -1.0 .. 1.0
  final double lift; // -0.25 .. 0.25
  final double gamma; // -0.4 .. 0.4
  final double gain; // -0.4 .. 0.4
  final double sharpen; // 0.0 .. 1.0
  final String lutPreset; // none, teal_orange, blue_hour, metro_teal, kodak_2383, fuji_chrome, noir_bw, vintage_warm

  const TimelineClip({
    required this.id,
    required this.sourceClipId,
    required this.path,
    required this.name,
    required this.thumbPath,
    this.filmstripPaths = const [],
    required this.sourceStart,
    required this.sourceEnd,
    required this.sourceDuration,
    this.speed = 1.0,
    this.transition = 'hard_cut',
    this.transitionDuration = 0.25,
    this.volume = 0.55,
    this.muted = false,
    this.hasDialogue = false,
    this.isDropCue = false,
    this.directorNote = '',
    this.scale = 1.0,
    this.rotationDeg = 0.0,
    this.flipH = false,
    this.exposure = 0.0,
    this.contrast = 0.0,
    this.saturation = 0.0,
    this.temperature = 0.0,
    this.tint = 0.0,
    this.highlights = 0.0,
    this.shadows = 0.0,
    this.lift = 0.0,
    this.gamma = 0.0,
    this.gain = 0.0,
    this.sharpen = 0.0,
    this.lutPreset = 'none',
  });

  double get timelineDuration {
    final safeSrcDur = sourceDuration > 0.05 ? sourceDuration : 0.15;
    final minSpan = safeSrcDur < 0.15 ? safeSrcDur : 0.15;
    final span = safeClampDouble(sourceEnd - sourceStart, minSpan, safeSrcDur);
    final sp = safeClampDouble(speed, 0.25, 4.0);
    return safeClampDouble(span / sp, 0.10, 600.0);
  }

  bool get hasColorGrade =>
      exposure.abs() > 0.01 ||
      contrast.abs() > 0.01 ||
      saturation.abs() > 0.01 ||
      temperature.abs() > 0.01 ||
      tint.abs() > 0.01 ||
      highlights.abs() > 0.01 ||
      shadows.abs() > 0.01 ||
      lift.abs() > 0.005 ||
      gamma.abs() > 0.01 ||
      gain.abs() > 0.01 ||
      sharpen > 0.01 ||
      lutPreset != 'none';

  bool get hasTransform =>
      (scale - 1.0).abs() > 0.01 || rotationDeg.abs() > 0.1 || flipH;

  TimelineClip copyWith({
    String? id,
    String? name,
    double? sourceStart,
    double? sourceEnd,
    double? speed,
    String? transition,
    double? transitionDuration,
    double? volume,
    bool? muted,
    bool? hasDialogue,
    bool? isDropCue,
    String? directorNote,
    double? scale,
    double? rotationDeg,
    bool? flipH,
    double? exposure,
    double? contrast,
    double? saturation,
    double? temperature,
    double? tint,
    double? highlights,
    double? shadows,
    double? lift,
    double? gamma,
    double? gain,
    double? sharpen,
    String? lutPreset,
  }) {
    return TimelineClip(
      id: id ?? this.id,
      sourceClipId: sourceClipId,
      path: path,
      name: name ?? this.name,
      thumbPath: thumbPath,
      filmstripPaths: filmstripPaths,
      sourceStart: sourceStart ?? this.sourceStart,
      sourceEnd: sourceEnd ?? this.sourceEnd,
      sourceDuration: sourceDuration,
      speed: speed ?? this.speed,
      transition: transition ?? this.transition,
      transitionDuration: transitionDuration ?? this.transitionDuration,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
      hasDialogue: hasDialogue ?? this.hasDialogue,
      isDropCue: isDropCue ?? this.isDropCue,
      directorNote: directorNote ?? this.directorNote,
      scale: scale ?? this.scale,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      flipH: flipH ?? this.flipH,
      exposure: exposure ?? this.exposure,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      temperature: temperature ?? this.temperature,
      tint: tint ?? this.tint,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      lift: lift ?? this.lift,
      gamma: gamma ?? this.gamma,
      gain: gain ?? this.gain,
      sharpen: sharpen ?? this.sharpen,
      lutPreset: lutPreset ?? this.lutPreset,
    );
  }

  TimelineClip resetColor() => copyWith(
        exposure: 0.0,
        contrast: 0.0,
        saturation: 0.0,
        temperature: 0.0,
        tint: 0.0,
        highlights: 0.0,
        shadows: 0.0,
        lift: 0.0,
        gamma: 0.0,
        gain: 0.0,
        sharpen: 0.0,
        lutPreset: 'none',
      );

  TimelineClip resetTransform() => copyWith(
        scale: 1.0,
        rotationDeg: 0.0,
        flipH: false,
      );

  Map<String, dynamic> toNativeMap() => <String, dynamic>{
        'path': path,
        'sourceStart': sourceStart,
        'sourceEnd': sourceEnd,
        'speed': speed,
        'transition': transition,
        'transitionDuration': transitionDuration,
        'volume': safeClampDouble(volume, 0.0, 1.0),
        'muted': muted,
        'hasDialogue': hasDialogue,
        'isDropCue': isDropCue,
        'scale': scale,
        'rotationDeg': rotationDeg,
        'flipH': flipH,
        'exposure': exposure,
        'contrast': contrast,
        'saturation': saturation,
        'temperature': temperature,
        'tint': tint,
        'highlights': highlights,
        'shadows': shadows,
        'lift': lift,
        'gamma': gamma,
        'gain': gain,
        'sharpen': sharpen,
        'lutPreset': lutPreset,
      };
}

class GlobalPolish {
  final String aspectRatio; // 9:16, 16:9, 2.39:1, 4:5
  final String resolution; // 1080p, 4k
  final int fps; // 24, 30, 60
  final String colorProfile; // srgb, p3
  final bool letterbox;
  final bool masterFade;
  final double filmGrain;
  final double vignette;
  final double cinemaContrast;
  final String globalLut; // none, teal_orange, blue_hour, ...
  final String titleText;
  final String titleSubtitle;
  final String titleStyle; // none, a24, mono, neon, slate, lower_third
  final double titleStartSec;
  final double titleEndSec;
  final double musicStartSec;
  final double musicVolume;
  final bool autoDucking;
  final bool enableSfx;
  final bool clipAudioMuted;
  final bool musicMuted;
  final bool sfxMuted;

  const GlobalPolish({
    this.aspectRatio = '9:16',
    this.resolution = '1080p',
    this.fps = 24,
    this.colorProfile = 'srgb',
    this.letterbox = false,
    this.masterFade = false,
    this.filmGrain = 0.16,
    this.vignette = 0.18,
    this.cinemaContrast = 0.12,
    this.globalLut = 'none',
    this.titleText = '',
    this.titleSubtitle = '',
    this.titleStyle = 'none',
    this.titleStartSec = 0.3,
    this.titleEndSec = 3.6,
    this.musicStartSec = 0.0,
    this.musicVolume = 0.80,
    this.autoDucking = true,
    this.enableSfx = true,
    this.clipAudioMuted = false,
    this.musicMuted = false,
    this.sfxMuted = false,
  });

  GlobalPolish copyWith({
    String? aspectRatio,
    String? resolution,
    int? fps,
    String? colorProfile,
    bool? letterbox,
    bool? masterFade,
    double? filmGrain,
    double? vignette,
    double? cinemaContrast,
    String? globalLut,
    String? titleText,
    String? titleSubtitle,
    String? titleStyle,
    double? titleStartSec,
    double? titleEndSec,
    double? musicStartSec,
    double? musicVolume,
    bool? autoDucking,
    bool? enableSfx,
    bool? clipAudioMuted,
    bool? musicMuted,
    bool? sfxMuted,
  }) {
    return GlobalPolish(
      aspectRatio: aspectRatio ?? this.aspectRatio,
      resolution: resolution ?? this.resolution,
      fps: fps ?? this.fps,
      colorProfile: colorProfile ?? this.colorProfile,
      letterbox: letterbox ?? this.letterbox,
      masterFade: masterFade ?? this.masterFade,
      filmGrain: filmGrain ?? this.filmGrain,
      vignette: vignette ?? this.vignette,
      cinemaContrast: cinemaContrast ?? this.cinemaContrast,
      globalLut: globalLut ?? this.globalLut,
      titleText: titleText ?? this.titleText,
      titleSubtitle: titleSubtitle ?? this.titleSubtitle,
      titleStyle: titleStyle ?? this.titleStyle,
      titleStartSec: titleStartSec ?? this.titleStartSec,
      titleEndSec: titleEndSec ?? this.titleEndSec,
      musicStartSec: musicStartSec ?? this.musicStartSec,
      musicVolume: musicVolume ?? this.musicVolume,
      autoDucking: autoDucking ?? this.autoDucking,
      enableSfx: enableSfx ?? this.enableSfx,
      clipAudioMuted: clipAudioMuted ?? this.clipAudioMuted,
      musicMuted: musicMuted ?? this.musicMuted,
      sfxMuted: sfxMuted ?? this.sfxMuted,
    );
  }
}

class LiveScopeData {
  final List<double> r;
  final List<double> g;
  final List<double> b;
  final List<double> luma;
  final double hiPct;
  final double loPct;
  final double avgIre;

  const LiveScopeData({
    required this.r,
    required this.g,
    required this.b,
    required this.luma,
    required this.hiPct,
    required this.loPct,
    required this.avgIre,
  });

  factory LiveScopeData.fromMap(Map<Object?, Object?> raw) {
    List<double> listOf(String k) =>
        ((raw[k] as List?) ?? const []).whereType<num>().map((e) => e.toDouble()).toList();
    return LiveScopeData(
      r: listOf('r'),
      g: listOf('g'),
      b: listOf('b'),
      luma: listOf('luma'),
      hiPct: ((raw['hiPct'] as num?) ?? 0.0).toDouble(),
      loPct: ((raw['loPct'] as num?) ?? 0.0).toDouble(),
      avgIre: ((raw['avgIre'] as num?) ?? 50.0).toDouble(),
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
  final String? aiFallbackReason;

  const DirectedCutResult({
    required this.clips,
    required this.rationale,
    required this.suggestedTitle,
    required this.suggestedSubtitle,
    required this.suggestedTitleStyle,
    required this.generatedByAi,
    this.aiFallbackReason,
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
