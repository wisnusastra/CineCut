import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../providers/cinecut_provider.dart';
import 'video_preview_screen.dart';

class ExportsScreen extends ConsumerWidget {
  const ExportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = AppStrings.of(context);
    final st = ref.watch(cineCutProvider);
    final notifier = ref.read(cineCutProvider.notifier);

    if (st.exports.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.movie_filter_outlined,
                  size: 46, color: AppTheme.textMuted),
              const SizedBox(height: 12),
              Text(
                s.exportsEmpty,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppTheme.cinemaAmber,
      onRefresh: notifier.refreshExports,
      child: ListView.separated(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: st.exports.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, idx) {
          final item = st.exports[idx];
          return GestureDetector(
            onTap: () => Navigator.of(context).push(
              CupertinoPageRoute<void>(
                builder: (_) => VideoPreviewScreen(videoPath: item.path),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.hairline),
              ),
              child: Row(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceDark,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: item.thumbPath.isNotEmpty
                        ? Image.file(
                            File(item.thumbPath),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.play_circle_outline_rounded,
                              color: AppTheme.cinemaAmber,
                              size: 28,
                            ),
                          )
                        : const Icon(Icons.play_circle_outline_rounded,
                            color: AppTheme.cinemaAmber, size: 28),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.duration.toStringAsFixed(1)}s  ·  ${item.formattedSize}',
                          style: AppTheme.monoStyle(
                            color: AppTheme.cinemaAmber,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      try {
                        final box = context.findRenderObject() as RenderBox?;
                        final origin = box != null
                            ? box.localToGlobal(Offset.zero) & box.size
                            : const Rect.fromLTWH(0, 0, 1, 1);
                        await Share.shareXFiles(
                          [XFile(item.path)],
                          sharePositionOrigin: origin,
                        );
                      } catch (_) {}
                    },
                    icon: const Icon(CupertinoIcons.share,
                        size: 19, color: AppTheme.textPrimary),
                  ),
                  IconButton(
                    onPressed: () async {
                      final confirmed = await showCupertinoDialog<bool>(
                        context: context,
                        builder: (dCtx) => CupertinoAlertDialog(
                          title: Text(s.isId ? 'Hapus Video Master?' : 'Delete Master Video?'),
                          content: Text(
                            s.isId
                                ? 'File "${item.name}" akan dihapus permanen dari CineCut.'
                                : '"${item.name}" will be permanently deleted from CineCut.',
                          ),
                          actions: [
                            CupertinoDialogAction(
                              onPressed: () => Navigator.of(dCtx).pop(false),
                              child: Text(s.cancel),
                            ),
                            CupertinoDialogAction(
                              isDestructiveAction: true,
                              onPressed: () => Navigator.of(dCtx).pop(true),
                              child: Text(s.delete),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await notifier.deleteExport(item.path);
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 19, color: AppTheme.cinemaRed),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
