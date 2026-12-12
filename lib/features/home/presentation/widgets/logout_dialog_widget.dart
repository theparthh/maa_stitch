import 'package:flutter/material.dart';
import 'package:maa_design_stitch_viewer/app/core/core.dart';

/// Confirmation dialog for logging out, styled like the app's cards.
/// Pops `true` when the user confirms.
class LogoutDialogWidget extends StatelessWidget {
  const LogoutDialogWidget({super.key});

  /// Shows the dialog; resolves to true only when the user confirms.
  static Future<bool> show(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: AppColors.primaryDark.withValues(alpha: 0.45),
      builder: (_) => const LogoutDialogWidget(),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: AppColors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSize.size24),
      shape: const RoundedRectangleBorder(
        borderRadius: AppBorderRadius.borderRadius24,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSize.size24,
          AppSize.size28,
          AppSize.size24,
          AppSize.size20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSize.size16),
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: AppColors.primary,
                size: AppSize.size32,
              ),
            ),
            AppGaps.gap20,
            Text(
              'Log out?',
              style: AppTextStyles.h2.copyWith(color: AppColors.textPrimary),
              textAlign: TextAlign.center,
            ),
            AppGaps.gap8,
            Text(
              'You will need to verify your mobile number again to sign back in.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textMuted,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            AppGaps.gap24,
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: AppSize.size48,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: const BorderSide(color: AppColors.border),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppBorderRadius.borderRadius14,
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: AppTextStyles.labelLarge.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                AppGaps.gap12,
                Expanded(
                  child: SizedBox(
                    height: AppSize.size48,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.white,
                        elevation: 0,
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppBorderRadius.borderRadius14,
                        ),
                      ),
                      child: Text(
                        'Log out',
                        style: AppTextStyles.labelLarge.copyWith(
                          color: AppColors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
