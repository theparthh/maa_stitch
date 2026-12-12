import 'dart:io';

import 'package:flutter/material.dart';
import 'package:maa_design_stitch_viewer/app/core/core.dart';
import 'package:maa_design_stitch_viewer/app/di/injection.dart';
import 'package:maa_design_stitch_viewer/app/models/models.dart';
import 'package:maa_design_stitch_viewer/app/services/services.dart';
import 'package:maa_design_stitch_viewer/features/viewer/presentation/widgets/stitch_playback_controls_widget.dart';

/// What the app can honestly show for a Wilcom EMB: its stitches are
/// encrypted per file, so no drawing — only the real facts read from the
/// file, why the stitches are not shown, and how to get a full view.
class EmbInfoWidget extends StatelessWidget {
  const EmbInfoWidget({super.key, required this.design});

  final EmbroideryDesign design;

  Future<void> _openWith(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok =
        await getIt<NativeFileService>().openWithOtherApp(design.filePath);
    if (!ok) {
      messenger.showSnackBar(const SnackBar(
          content: Text('No other app on this phone can open EMB files.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final facts = <(String, String)>[
      (
        'Size',
        '${design.widthMm.toStringAsFixed(1)} × '
            '${design.heightMm.toStringAsFixed(1)} mm'
      ),
      ('Stitches', formatCount(design.totalStitches)),
      ('Colour changes', formatCount(design.colorChangeCount)),
      ('Trims', formatCount(design.trimCount)),
      if (design.sequinCount > 0) ('Sequins', formatCount(design.sequinCount)),
    ];

    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSize.size20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSize.size20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppBorderRadius.borderRadius24,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: AppSize.size48,
                            height: AppSize.size48,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryLight,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.lock_outline_rounded,
                                color: AppColors.primary),
                          ),
                          AppGaps.gap12,
                          Expanded(
                            child: Text('Stitches are locked in EMB',
                                style: AppTextStyles.h3
                                    .copyWith(color: AppColors.textPrimary)),
                          ),
                        ],
                      ),
                      AppGaps.gap12,
                      Text(
                        'Wilcom encrypts the stitch paths inside every EMB '
                        'file with its own key, so only Wilcom software can '
                        'draw them. The details below are read directly '
                        'from this file.',
                        style: AppTextStyles.bodyMedium
                            .copyWith(color: AppColors.textSecondary),
                      ),
                      AppGaps.gap16,
                      for (final (label, value) in facts)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSize.size6),
                          child: Row(
                            children: [
                              Text(label,
                                  style: AppTextStyles.bodyMedium
                                      .copyWith(color: AppColors.textMuted)),
                              const Spacer(),
                              Text(value,
                                  style: AppTextStyles.bodyMedium.copyWith(
                                      color: AppColors.textPrimary,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                AppGaps.gap16,
                Container(
                  padding: const EdgeInsets.all(AppSize.size16),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: AppBorderRadius.borderRadius16,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.tips_and_updates_outlined,
                          color: AppColors.secondary, size: AppSize.size20),
                      AppGaps.gap10,
                      Expanded(
                        child: Text(
                          'For the full stitch view, open the design in '
                          'Wilcom and use File → Export Machine File → DST '
                          '(or DHP). That file opens here with every stitch, '
                          'zoom and thread colours.',
                          style: AppTextStyles.bodySmall
                              .copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
                if (Platform.isAndroid) ...[
                  AppGaps.gap16,
                  OutlinedButton.icon(
                    onPressed: () => _openWith(context),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Open with another app'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
