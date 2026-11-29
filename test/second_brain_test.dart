import 'package:cinecut_ios/data/second_brain_service.dart';
import 'package:cinecut_ios/domain/models/cinecut_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const brain = SecondBrainService();

  MusicAnalysis makeSong({
    required double bpm,
    required double dropSec,
    required String paceProfile,
  }) {
    final beats = List<double>.generate(40, (i) => i * (60.0 / bpm));
    return MusicAnalysis(
      path: '/tmp/song.m4a',
      name: 'Test Song',
      duration: 32.0,
      bpm: bpm,
      beats: beats,
      dropSec: dropSec,
      waveform: List<double>.filled(64, 0.5),
      energyCurve: List<double>.filled(40, 0.5),
      avgEnergy: paceProfile == 'chill_lofi' ? 0.35 : 0.72,
      paceProfile: paceProfile,
      sections: [
        const MusicSection(label: 'Intro', start: 0, end: 4, energy: 0.3),
        MusicSection(label: 'Build-Up', start: 4, end: dropSec, energy: 0.5),
        MusicSection(label: 'Drop / Peak', start: dropSec, end: 26, energy: 0.9),
        const MusicSection(label: 'Outro', start: 26, end: 32, energy: 0.35),
      ],
    );
  }

  List<AnalyzedClip> makeClips() {
    return const [
      AnalyzedClip(
        id: 'calm_wide',
        path: '/tmp/c1.mov',
        name: 'CLIP 1',
        duration: 8.0,
        width: 1080,
        height: 1920,
        fps: 24,
        isPortrait: true,
        hasAudio: true,
        hasDialogue: false,
        audioRms: 0.01,
        brightness: 0.52,
        sharpness: 0.90,
        motionScore: 0.12,
        bestStartSec: 0.9,
        bestEndSec: 7.0,
        thumbPath: '',
        keyframesBase64: [],
      ),
      AnalyzedClip(
        id: 'action_hero',
        path: '/tmp/c2.mov',
        name: 'CLIP 2',
        duration: 9.0,
        width: 1080,
        height: 1920,
        fps: 60,
        isPortrait: true,
        hasAudio: true,
        hasDialogue: false,
        audioRms: 0.02,
        brightness: 0.48,
        sharpness: 0.85,
        motionScore: 0.92,
        bestStartSec: 1.0,
        bestEndSec: 8.0,
        thumbPath: '',
        keyframesBase64: [],
      ),
      AnalyzedClip(
        id: 'dialogue_mid',
        path: '/tmp/c3.mov',
        name: 'CLIP 3',
        duration: 7.0,
        width: 1080,
        height: 1920,
        fps: 24,
        isPortrait: true,
        hasAudio: true,
        hasDialogue: true,
        audioRms: 0.08,
        brightness: 0.55,
        sharpness: 0.78,
        motionScore: 0.34,
        bestStartSec: 0.8,
        bestEndSec: 6.2,
        thumbPath: '',
        keyframesBase64: [],
      ),
    ];
  }

  test('Offline Music Blueprint adapts tone & shots to slow vs drop songs', () {
    final slow = makeSong(bpm: 82, dropSec: 10.0, paceProfile: 'chill_lofi');
    final fast = makeSong(bpm: 132, dropSec: 8.5, paceProfile: 'high_energy_drop');

    final bpSlow = brain.buildOfflineBlueprint(music: slow, themeHint: 'Coffee');
    final bpFast = brain.buildOfflineBlueprint(music: fast, themeHint: 'Night Ride');

    expect(bpSlow.shots.length, greaterThanOrEqualTo(5));
    expect(bpFast.shots.length, greaterThanOrEqualTo(5));
    expect(bpSlow.recommendedFps, equals(24));
    expect(bpFast.recommendedFps, equals(60));
    expect(bpFast.shots.any((s) => s.isDropMoment), isTrue);
    expect(bpSlow.recommendedCineLensTone, isNot(equals(bpFast.recommendedCineLensTone)));
  });

  test('Offline Second Brain places highest-motion hero clip on Beat Drop', () {
    final fast = makeSong(bpm: 130, dropSec: 7.5, paceProfile: 'high_energy_drop');
    final slow = makeSong(bpm: 80, dropSec: 9.0, paceProfile: 'chill_lofi');
    final clips = makeClips();

    final fastCut = brain.buildOfflineDirectedCut(clips: clips, music: fast);
    final slowCut = brain.buildOfflineDirectedCut(clips: clips, music: slow);

    expect(fastCut.clips.length, equals(clips.length));
    final dropSeg = fastCut.clips.firstWhere((c) => c.isDropCue);
    expect(dropSeg.sourceClipId, equals('action_hero'));
    expect(dropSeg.transition, equals('flash'));
    expect(dropSeg.speed, lessThan(1.0)); // 60fps hero slowed down smoothly!

    // Slow chill song should produce longer average shot duration than fast drop song
    final avgFast = fastCut.clips.fold<double>(0, (s, c) => s + c.timelineDuration) / fastCut.clips.length;
    final avgSlow = slowCut.clips.fold<double>(0, (s, c) => s + c.timelineDuration) / slowCut.clips.length;
    expect(avgSlow, greaterThan(avgFast));

    // All trim bounds must stay strictly inside clip durations
    for (final seg in [...fastCut.clips, ...slowCut.clips]) {
      expect(seg.sourceStart, greaterThanOrEqualTo(0.0));
      expect(seg.sourceEnd, lessThanOrEqualTo(seg.sourceDuration));
      expect(seg.sourceEnd, greaterThan(seg.sourceStart));
    }
  });

  test('parseJsonObject cleanly handles markdown fences', () {
    const raw = '```json\n{"conceptTitle": "NIGHT RUN", "recommendedFps": 24}\n```';
    final map = SecondBrainService.parseJsonObject(raw);
    expect(map, isNotNull);
    expect(map!['conceptTitle'], equals('NIGHT RUN'));
    expect(map['recommendedFps'], equals(24));
  });

  test('TimelineClip DaVinci Color & Premiere Transform flags and resets work', () {
    const base = TimelineClip(
      id: 't1',
      sourceClipId: 'c1',
      path: '/tmp/a.mov',
      name: 'CLIP 1',
      thumbPath: '',
      sourceStart: 0.5,
      sourceEnd: 4.5,
      sourceDuration: 6.0,
    );
    expect(base.hasColorGrade, isFalse);
    expect(base.hasTransform, isFalse);

    final graded = base.copyWith(
      exposure: 0.45,
      lift: -0.05,
      lutPreset: 'metro_teal',
      scale: 1.35,
      rotationDeg: 90.0,
      flipH: true,
    );
    expect(graded.hasColorGrade, isTrue);
    expect(graded.hasTransform, isTrue);
    expect(graded.toNativeMap()['lutPreset'], equals('metro_teal'));
    expect(graded.toNativeMap()['scale'], equals(1.35));

    final resetC = graded.resetColor();
    expect(resetC.hasColorGrade, isFalse);
    expect(resetC.hasTransform, isTrue);

    final resetT = resetC.resetTransform();
    expect(resetT.hasTransform, isFalse);
  });

  test('safeClampDouble and short clips/songs never throw ArgumentError', () {
    expect(safeClampDouble(5.0, 2.0, 1.0), equals(1.0));
    expect(safeClampDouble(double.nan, 0.0, 10.0), equals(0.0));

    // Ultra-short 0.12s clip must not throw on timelineDuration or toNativeMap
    const tinyClip = TimelineClip(
      id: 'tiny',
      sourceClipId: 'c_tiny',
      path: '/tmp/tiny.mov',
      name: 'TINY',
      thumbPath: '',
      sourceStart: 0.0,
      sourceEnd: 0.12,
      sourceDuration: 0.12,
      volume: 1.8, // must clamp to 1.0 for AVAudioMix
    );
    expect(tinyClip.timelineDuration, greaterThan(0.0));
    expect(tinyClip.toNativeMap()['volume'], lessThanOrEqualTo(1.0));

    // Ultra-short 3.5s song must build monotonic blueprint without throwing
    final shortSong = MusicAnalysis(
      path: '/tmp/short.m4a',
      name: 'Short Loop',
      duration: 3.5,
      bpm: 120.0,
      beats: const [0.5, 1.0, 1.5, 2.0, 2.5, 3.0],
      dropSec: 2.0,
      waveform: List<double>.filled(64, 0.5),
      energyCurve: List<double>.filled(40, 0.5),
      avgEnergy: 0.6,
      paceProfile: 'high_energy_drop',
      sections: const [
        MusicSection(label: 'Intro', start: 0.0, end: 1.0, energy: 0.4),
        MusicSection(label: 'Drop', start: 1.0, end: 3.5, energy: 0.9),
      ],
    );
    final bp = brain.buildOfflineBlueprint(music: shortSong, musicStartSec: 1.0);
    expect(bp.shots, isNotEmpty);
    for (final s in bp.shots) {
      expect(s.endSec, greaterThanOrEqualTo(s.startSec));
    }

    // Ultra-short 0.25s analyzed clips must not throw in Offline Director
    const tinyAnalyzed = [
      AnalyzedClip(
        id: 't1',
        path: '/tmp/t1.mov',
        name: 'T1',
        duration: 0.25,
        width: 1080,
        height: 1920,
        fps: 30,
        isPortrait: true,
        hasAudio: false,
        hasDialogue: false,
        audioRms: 0.0,
        brightness: 0.5,
        sharpness: 0.8,
        motionScore: 0.2,
        bestStartSec: 0.0,
        bestEndSec: 0.25,
        thumbPath: '',
        keyframesBase64: [],
      ),
      AnalyzedClip(
        id: 't2',
        path: '/tmp/t2.mov',
        name: 'T2',
        duration: 0.30,
        width: 1080,
        height: 1920,
        fps: 60,
        isPortrait: true,
        hasAudio: false,
        hasDialogue: false,
        audioRms: 0.0,
        brightness: 0.5,
        sharpness: 0.9,
        motionScore: 0.8,
        bestStartSec: 0.0,
        bestEndSec: 0.30,
        thumbPath: '',
        keyframesBase64: [],
      ),
    ];
    final cut = brain.buildOfflineDirectedCut(
      clips: tinyAnalyzed,
      music: shortSong,
      musicStartSec: 0.5,
    );
    expect(cut.clips.length, equals(2));
    for (final seg in cut.clips) {
      expect(seg.sourceEnd, lessThanOrEqualTo(seg.sourceDuration));
      expect(seg.sourceEnd, greaterThan(seg.sourceStart));
    }
  });
}
