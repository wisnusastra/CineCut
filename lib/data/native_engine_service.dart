import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/models/cinecut_models.dart';

class NativeEngineService {
  static const MethodChannel _channel = MethodChannel('com.cinecut.ios/engine');

  final ValueNotifier<double> renderProgress = ValueNotifier<double>(0.0);
  bool _handlerBound = false;

  void ensureBound() {
    if (_handlerBound) return;
    _handlerBound = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'renderProgress') {
        final v = (call.arguments as num?)?.toDouble() ?? 0.0;
        renderProgress.value = v.clamp(0.0, 1.0);
      }
      return null;
    });
  }

  Future<List<String>> pickVideosFromPhotos({int limit = 20}) async {
    ensureBound();
    final raw = await _channel.invokeListMethod<dynamic>(
      'pickVideosFromPhotos',
      <String, dynamic>{'limit': limit},
    );
    return (raw ?? const []).whereType<String>().toList();
  }

  Future<String> extractAudioFromVideo(String videoPath) async {
    ensureBound();
    final out = await _channel.invokeMethod<String>(
      'extractAudioFromVideo',
      <String, dynamic>{'videoPath': videoPath},
    );
    if (out == null || out.isEmpty) {
      throw Exception('Gagal mengekstrak audio dari video.');
    }
    return out;
  }

  Future<MusicAnalysis> analyzeMusicTrack({
    required String audioPath,
    required String name,
  }) async {
    ensureBound();
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'analyzeMusicTrack',
      <String, dynamic>{'audioPath': audioPath},
    );
    if (raw == null) {
      throw Exception('Analisis DSP lagu tidak mengembalikan data.');
    }
    return MusicAnalysis.fromNative(path: audioPath, name: name, raw: raw);
  }

  Future<({String base64, String mimeType, double duration})> prepareAudioForAI({
    required String audioPath,
    double startSec = 0.0,
    double maxSeconds = 45.0,
  }) async {
    ensureBound();
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'prepareAudioForAI',
      <String, dynamic>{
        'audioPath': audioPath,
        'startSec': startSec,
        'maxSeconds': maxSeconds,
      },
    );
    if (raw == null || raw['base64'] is! String) {
      throw Exception('Audio snippet AI tidak tersedia.');
    }
    return (
      base64: raw['base64'] as String,
      mimeType: (raw['mimeType'] as String?) ?? 'audio/mp4',
      duration: ((raw['duration'] as num?) ?? maxSeconds).toDouble(),
    );
  }

  Future<AnalyzedClip> analyzeClip({
    required String id,
    required String videoPath,
    required String name,
  }) async {
    ensureBound();
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'analyzeClip',
      <String, dynamic>{'videoPath': videoPath},
    );
    if (raw == null) {
      throw Exception('Analisis klip video gagal.');
    }
    return AnalyzedClip.fromNative(id: id, name: name, raw: raw);
  }

  Future<({String path, double duration, int width, int height})> renderTimeline({
    required List<TimelineClip> clips,
    required GlobalPolish polish,
    String? musicPath,
    bool saveToPhotos = false,
  }) async {
    ensureBound();
    renderProgress.value = 0.01;
    final raw = await _channel.invokeMapMethod<Object?, Object?>(
      'renderTimeline',
      <String, dynamic>{
        'clips': clips.map((c) => c.toNativeMap()).toList(),
        'aspectRatio': polish.aspectRatio,
        'resolution': polish.resolution,
        'fps': polish.fps,
        'colorProfile': polish.colorProfile,
        'letterbox': polish.letterbox,
        'filmGrain': polish.filmGrain,
        'vignette': polish.vignette,
        'cinemaContrast': polish.cinemaContrast,
        'titleText': polish.titleText,
        'titleSubtitle': polish.titleSubtitle,
        'titleStyle': polish.titleStyle,
        'musicPath': musicPath,
        'musicStartSec': polish.musicStartSec,
        'musicVolume': polish.musicVolume,
        'autoDucking': polish.autoDucking,
        'enableSfx': polish.enableSfx,
        'saveToPhotos': saveToPhotos,
      },
    );
    if (raw == null || raw['path'] is! String) {
      throw Exception('Render timeline gagal.');
    }
    return (
      path: raw['path'] as String,
      duration: ((raw['duration'] as num?) ?? 0.0).toDouble(),
      width: ((raw['width'] as num?) ?? 1080).toInt(),
      height: ((raw['height'] as num?) ?? 1920).toInt(),
    );
  }

  Future<void> cancelRender() async {
    await _channel.invokeMethod<dynamic>('cancelRender');
  }

  Future<void> saveVideoToPhotos(String videoPath) async {
    await _channel.invokeMethod<dynamic>(
      'saveVideoToPhotos',
      <String, dynamic>{'videoPath': videoPath},
    );
  }

  Future<List<ExportedMaster>> listExports() async {
    final raw = await _channel.invokeListMethod<dynamic>('listExports');
    return (raw ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(ExportedMaster.fromMap)
        .toList();
  }

  Future<void> deleteFile(String path) async {
    await _channel.invokeMethod<dynamic>(
      'deleteFile',
      <String, dynamic>{'path': path},
    );
  }
}
