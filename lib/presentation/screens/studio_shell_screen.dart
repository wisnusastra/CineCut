import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../providers/cinecut_provider.dart';
import 'brain_settings_screen.dart';
import 'cut_studio_screen.dart';
import 'exports_screen.dart';
import 'music_lab_screen.dart';

class StudioShellScreen extends ConsumerStatefulWidget {
  const StudioShellScreen({super.key});

  @override
  ConsumerState<StudioShellScreen> createState() => _StudioShellScreenState();
}

class _StudioShellScreenState extends ConsumerState<StudioShellScreen> {
  int _tabIndex = 0;

  void _switchTab(int index) {
    if (_tabIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _tabIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);

    return Scaffold(
      backgroundColor: AppTheme.backgroundBlack,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundBlack,
        title: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppTheme.cinemaAmber,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            const Text('CINECUT'),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.cinemaAmber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                'PRO',
                style: AppTheme.monoStyle(
                  color: AppTheme.cinemaAmber,
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (st.music != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceDark,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.cinemaCyan.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '♪ ${st.music!.bpm.round()} BPM',
                    style: AppTheme.monoStyle(
                      color: AppTheme.cinemaCyan,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (st.statusMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.cinemaAmber.withValues(alpha: 0.14),
              child: Row(
                children: [
                  const CupertinoActivityIndicator(
                    radius: 7,
                    color: AppTheme.cinemaAmber,
                  ),
                  const SizedBox(width: 10),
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
          if (st.errorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: AppTheme.cinemaRed.withValues(alpha: 0.18),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 16, color: AppTheme.cinemaRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      st.errorMessage!,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: notifier.clearError,
                    child: const Icon(Icons.close,
                        size: 16, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                MusicLabScreen(onJumpToCutTab: () => _switchTab(1)),
                const CutStudioScreen(),
                const ExportsScreen(),
                const BrainSettingsScreen(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceDark,
          border: Border(top: BorderSide(color: AppTheme.hairline, width: 0.8)),
        ),
        child: BottomNavigationBar(
          currentIndex: _tabIndex,
          onTap: _switchTab,
          type: BottomNavigationBarType.fixed,
          backgroundColor: AppTheme.surfaceDark,
          selectedItemColor: AppTheme.cinemaAmber,
          unselectedItemColor: AppTheme.textMuted,
          selectedLabelStyle: AppTheme.monoStyle(
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
          unselectedLabelStyle: AppTheme.monoStyle(fontSize: 9),
          items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.graphic_eq_rounded, size: 21),
              label: s.tabMusic,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.auto_fix_high_rounded, size: 21),
              label: s.tabCut,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.video_library_outlined, size: 21),
              label: s.tabExports,
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.psychology_alt_rounded, size: 21),
              label: s.tabBrain,
            ),
          ],
        ),
      ),
    );
  }
}
