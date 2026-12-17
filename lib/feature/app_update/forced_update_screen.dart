import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:salary/core/utils/custom_colors.dart';
import 'package:salary/core/utils/logger.dart';
import 'package:url_launcher/url_launcher.dart';

class ForcedUpdateScreen extends StatelessWidget {
  const ForcedUpdateScreen({super.key});

  static const _androidStoreUrl =
      'https://play.google.com/store/apps/details?id=com.ame.Salary';
  static const _iosStoreUrl = 'https://apps.apple.com/jp/app/id6744486398';
  static const _iosAppStoreId = '6744486398';

  Future<void> _openStore(BuildContext context) async {
    try {
      if (Platform.isIOS) {
        await InAppReview.instance.openStoreListing(appStoreId: _iosAppStoreId);
      } else {
        await InAppReview.instance.openStoreListing();
      }
    } on PlatformException catch (error) {
      logger('ストアを開けませんでした: ${error.code}');
      final storeUrl = Platform.isIOS ? _iosStoreUrl : _androidStoreUrl;
      var launched = false;
      try {
        launched = await launchUrl(
          Uri.parse(storeUrl),
          mode: LaunchMode.externalApplication,
        );
      } on PlatformException catch (launchError) {
        logger('ストアURLを開けませんでした: ${launchError.code}');
      }

      if (!launched && context.mounted) {
        await showCupertinoDialog<void>(
          context: context,
          builder:
              (context) => CupertinoAlertDialog(
                title: const Text('ストアを開けませんでした'),
                content: const Text('ストアを開ける環境でアプリを更新してから、もう一度起動してください。'),
                actions: [
                  CupertinoDialogAction(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('閉じる'),
                  ),
                ],
              ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CustomColors.foundation(context),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
                decoration: BoxDecoration(
                  color: CustomColors.background(context),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: CupertinoColors.black.withAlpha(18),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: CustomColors.thema.withAlpha(24),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        CupertinoIcons.arrow_down_circle_fill,
                        size: 34,
                        color: CustomColors.thema,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'アップデートが必要です',
                      textAlign: TextAlign.center,
                      style: CupertinoTheme.of(
                        context,
                      ).textTheme.navLargeTitleTextStyle.copyWith(fontSize: 23),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '快適にご利用いただくため、'
                      '最新版へアップデートしてください。',
                      textAlign: TextAlign.center,
                      style: CupertinoTheme.of(
                        context,
                      ).textTheme.textStyle.copyWith(
                        color: CustomColors.text(context),
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: CupertinoButton.filled(
                        onPressed: () => _openStore(context),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        borderRadius: BorderRadius.circular(16),
                        child: const Text(
                          'ストアでアップデート',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '更新後、アプリをもう一度起動してください。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: CupertinoColors.secondaryLabel,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
