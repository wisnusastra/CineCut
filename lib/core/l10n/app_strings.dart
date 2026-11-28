import 'package:flutter/material.dart';

class AppStrings {
  final bool isId;
  const AppStrings._(this.isId);

  factory AppStrings.of(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final code = (locale?.languageCode ?? 'id').toLowerCase();
    return AppStrings._(code == 'id' || code == 'in');
  }

  String _t(String en, String id) => isId ? id : en;

  String get tabMusic => _t('MUSIC LAB', 'MUSIK & KONSEP');
  String get tabCut => _t('CUT', 'AI DIRECTOR');
  String get tabExports => _t('EXPORTS', 'HASIL');
  String get tabBrain => _t('BRAIN', 'OTAK AI');

  String get importAudio => _t('Import Audio', 'Pilih Lagu (.mp3/.m4a)');
  String get extractFromVideo =>
      _t('Extract from Video', 'Ambil Audio dari Video');
  String get generateShotList =>
      _t('GENERATE SHOT LIST', 'BUAT KONSEP & SHOT LIST');
  String get regenerateShotList => _t('RE-GENERATE', 'BUAT ULANG');
  String get importClips => _t('Import Clips', 'Impor Klip Video');
  String get directMyCut => _t('DIRECT MY CUT', 'EDIT OTOMATIS (AI)');
  String get redirectToSong => _t('RE-DIRECT TO SONG', 'SESUAIKAN KE LAGU');
  String get renderAndPreview =>
      _t('RENDER & PREVIEW', 'RENDER & PRATINJAU');
  String get saveToPhotos => _t('Save to Photos', 'Simpan ke Photos');
  String get share => _t('Share', 'Bagikan');
  String get delete => _t('Delete', 'Hapus');
  String get cancel => _t('Cancel', 'Batal');
  String get done => _t('Done', 'Selesai');
  String get save => _t('Save', 'Simpan');
  String get saved => _t('Saved', 'Tersimpan');

  String get musicLabHint => _t(
        'Load any song or extract audio from a Reels/TikTok reference. CineCut detects BPM, beats & drops to design your exact shooting blueprint or guide your automatic edit.',
        'Masukkan lagu (.mp3/.m4a) atau ekstrak audio dari video referensi Reels/TikTok. CineCut menganalisis BPM, ketukan beat, & drop untuk membuat konsep shot list syuting sekaligus mengatur gaya edit otomatis.',
      );

  String get cutEmptyHint => _t(
        'Import footage from CineLens or Apple Photos, optionally pick a song in Music Lab, then tap DIRECT MY CUT to let Second Brain assemble your film.',
        'Impor klip mentah dari CineLens atau Apple Photos, opsional pilih lagu di tab Musik & Konsep, lalu tekan EDIT OTOMATIS (AI) agar Second Brain merangkai film Anda.',
      );

  String get exportsEmpty => _t(
        'No rendered films yet. Render your first cut from the AI Director tab.',
        'Belum ada video hasil render. Render karya pertama Anda dari tab AI Director.',
      );

  String get aiModeCloud => _t('HYBRID GEMINI AI', 'GEMINI AI + DSP');
  String get aiModeOffline => _t('OFFLINE DSP BRAIN', 'OFFLINE DSP BRAIN');

  String clipsCount(int n) => isId ? '$n Klip' : '$n Clips';
  String shotsProgress(int done, int total) =>
      isId ? '$done/$total Shot Direkam' : '$done/$total Shots Filmed';
}
