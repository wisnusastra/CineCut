import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../providers/cinecut_provider.dart';

class BrainSettingsScreen extends ConsumerStatefulWidget {
  const BrainSettingsScreen({super.key});

  @override
  ConsumerState<BrainSettingsScreen> createState() =>
      _BrainSettingsScreenState();
}

class _BrainSettingsScreenState extends ConsumerState<BrainSettingsScreen> {
  final TextEditingController _keyCtrl = TextEditingController();
  bool _obscure = true;
  bool _initialized = false;
  String _selectedModel = 'gemini-2.5-flash';

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);

    if (!_initialized && st.hydrated) {
      _keyCtrl.text = st.geminiApiKey;
      _selectedModel = st.geminiModel;
      _initialized = true;
    }

    return ListView(
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // Second Brain AI Key Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.cardDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: st.hasGeminiKey
                  ? AppTheme.cinemaAmber.withValues(alpha: 0.6)
                  : AppTheme.hairline,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.psychology_rounded,
                      color: AppTheme.cinemaAmber, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'GEMINI MULTIMODAL BRAIN (BYOK)',
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                s.isId
                    ? 'Opsional: masukkan Gemini API Key pribadi (dari aistudio.google.com) agar CineCut bisa mendengarkan lirik & instrumen lagu sekaligus melihat isi klip saat membuat Shot List & Auto-Edit. Tanpa API Key, CineCut tetap berjalan 100% offline dengan Swift DSP Beat & Drop Engine.'
                    : 'Optional: add your personal Gemini API Key (from aistudio.google.com) so CineCut listens to song vocals/instruments and watches clip keyframes when creating Shot Lists & Auto-Edits. Without a key, CineCut runs 100% offline via its Swift DSP Beat & Drop Engine.',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _keyCtrl,
                obscureText: _obscure,
                style: AppTheme.monoStyle(fontSize: 12),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'AIzaSy...',
                  hintStyle: const TextStyle(color: AppTheme.textMuted),
                  filled: true,
                  fillColor: AppTheme.surfaceDark,
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 18,
                      color: AppTheme.textSecondary,
                    ),
                  ),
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
              Row(
                children: [
                  for (final m in const [
                    ('gemini-2.5-flash', '2.5 FLASH (FAST)'),
                    ('gemini-2.5-pro', '2.5 PRO (DEEP)'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: m.$1 == 'gemini-2.5-flash' ? 6 : 0),
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedModel = m.$1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _selectedModel == m.$1
                                  ? AppTheme.cinemaAmber.withValues(alpha: 0.16)
                                  : AppTheme.surfaceDark,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(
                                color: _selectedModel == m.$1
                                    ? AppTheme.cinemaAmber
                                    : AppTheme.hairline,
                              ),
                            ),
                            child: Text(
                              m.$2,
                              style: AppTheme.monoStyle(
                                color: _selectedModel == m.$1
                                    ? AppTheme.cinemaAmber
                                    : AppTheme.textSecondary,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    HapticFeedback.mediumImpact();
                    await notifier.saveAiSettings(
                      apiKey: _keyCtrl.text,
                      model: _selectedModel,
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          s.isId
                              ? 'Pengaturan Otak AI tersimpan.'
                              : 'AI Brain settings saved.',
                        ),
                      ),
                    );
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

        const SizedBox(height: 14),
        // Default Audio & Export Preferences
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
                s.isId ? 'PREFERENSI AUDIO & EXPORT DEFAULT' : 'DEFAULT AUDIO & DELIVERY',
                style: AppTheme.monoStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppTheme.cinemaAmber,
                title: Text(
                  s.isId ? 'Auto-Ducking Musik (-10 dB)' : 'Music Auto-Ducking (-10 dB)',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  s.isId
                      ? 'Otomatis mengecilkan musik saat ada suara bicara di klip'
                      : 'Automatically lowers music whenever speech is detected',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                ),
                value: st.polish.autoDucking,
                onChanged: (v) => notifier.saveDefaultDelivery(autoDucking: v),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppTheme.cinemaAmber,
                title: Text(
                  s.isId ? 'Cinema SFX Otomatis (Riser & Whoosh)' : 'Auto Cinema SFX (Riser & Whoosh)',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  s.isId
                      ? 'Pasang Sub-Bass Riser di Beat Drop & transisi halus offline'
                      : 'Injects offline Sub-Bass Riser on Beat Drop & subtle transitions',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11.5),
                ),
                value: st.polish.enableSfx,
                onChanged: (v) => notifier.saveDefaultDelivery(enableSfx: v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),
        // About CineCut
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'CINECUT iOS',
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaAmber,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'v1.0.1 PRO',
                    style: AppTheme.monoStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                s.isId
                    ? 'Aplikasi pendamping resmi CineLens iOS — Music Intelligence, Shot List Blueprint, Second Brain AI Director, & GPU Cinema Renderer.'
                    : 'Official companion studio for CineLens iOS — Music Intelligence, Shot List Blueprint, Second Brain AI Director & GPU Cinema Renderer.',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Wisnu Sastra Wijaya · com.wisnusastra.cinecut',
                style: AppTheme.monoStyle(
                  color: AppTheme.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
