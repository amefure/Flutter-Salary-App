import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:salary/core/auth/auth_state_notifier.dart';
import 'package:salary/core/common/overlay/app_dialog.dart';
import 'package:salary/core/config/app_string.dart';
import 'package:salary/core/providers/app_version_provider.dart';
import 'package:salary/core/providers/theme_mode_notifier.dart';
import 'package:salary/feature/annual_target/domain/annual_target_labels.dart';
import 'package:salary/feature/auth/presentation/account_benefits_screen.dart';
import 'package:salary/feature/auth/presentation/change_email_screen.dart';
import 'package:salary/feature/auth/presentation/login_screen.dart';
import 'package:salary/feature/auth/presentation/user_info_screen.dart';
import 'package:salary/feature/payment_source/list/list_payment_source_screen.dart';
import 'package:salary/feature/public_salary/policy_page/public_policy_modal.dart';
import 'package:salary/feature/reminder/reminder_settings_screen.dart';
import 'package:salary/feature/settings/export/application/salary_export_view_model.dart';
import 'package:salary/feature/settings/export/domain/salary_export_labels.dart';
import 'package:salary/feature/settings/setting_view_model.dart';
import 'package:salary/feature/annual_target/annual_target_screen.dart';
import 'package:salary/feature/annual_withholding/annual_withholding_screen.dart';
import 'package:salary/feature/annual_withholding/domain/annual_withholding_labels.dart';
import 'package:salary/core/utils/custom_colors.dart';
import 'package:salary/core/common/components/custom/custom_text_view.dart';
import 'package:salary/feature/app_lock/app_lock_setting_screen.dart';
import 'package:salary/feature/in_app_purchase/in_app_purchase_screen.dart';
import 'package:salary/feature/public_salary/public_salary_screen.dart';
import 'package:salary/feature/webview/web_view_screen.dart';
import 'package:url_launcher/url_launcher.dart';

/// abstractでインスタンス化できないクラスとして定義する
abstract class _StaticUrl {
  static const String termsOfService =
      'https://appdev-room.com/app-terms-of-service';
  static const String storeRequestReview =
      'https://apps.apple.com/jp/app/%E3%82%B7%E3%83%B3%E3%83%97%E3%83%AB%E7%B5%A6%E6%96%99%E8%A8%98%E9%8C%B2/id6744486398?action=write-review';
  static const String playStoreListing =
      'https://play.google.com/store/apps/details?id=com.ame.Salary';
  static const String contact = 'https://appdev-room.com/contact';
}

class SettingScreen extends StatelessWidget {
  const SettingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      backgroundColor: CustomColors.foundation(context),
      navigationBar: const CupertinoNavigationBar(
        middle: CustomText(text: '設定', fontWeight: FontWeight.bold),
      ),
      child: SafeArea(
        child: ListView(
          children: [
            _appFunction(context),
            _appSection(context),
            _myMenuSection(context),
            _linkSection(context),
            _creditSection(context),
          ],
        ),
      ),
    );
  }

  Widget _appFunction(BuildContext context) {
    return CupertinoListSection.insetGrouped(
      header: const CustomText(text: 'アプリ機能'),
      backgroundColor: CustomColors.foundation(context),
      children: [
        _settingListTile(context, '支払い元管理', CupertinoIcons.building_2_fill, () {
          Navigator.of(context).push(
            CupertinoPageRoute(
              builder: (context) => const ListPaymentSourceScreen(),
            ),
          );
        }),

        _settingListTile(
          context,
          AnnualTargetLabels.menuTitle,
          CupertinoIcons.chart_bar_fill,
          () {
            Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (context) => const AnnualTargetScreen(),
              ),
            );
          },
        ),

        _settingListTile(
          context,
          AnnualWithholdingLabels.menuTitle,
          CupertinoIcons.doc_text_fill,
          () {
            Navigator.of(context).push(
              CupertinoPageRoute(
                builder: (context) => const AnnualWithholdingScreen(),
              ),
            );
          },
        ),

        Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(authStateProvider);

            if (!state.isLogin) {
              return const SizedBox.shrink();
            }
            return _settingListTile(
              context,
              '給料公開設定',
              CupertinoIcons.globe,
              () {
                Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (context) => const PublicSalaryScreen(),
                  ),
                );
              },
            );
          },
        ),

        _settingListTile(context, '広告削除 & プレミアム機能解放', CupertinoIcons.gift, () {
          Navigator.of(context).push(
            CupertinoPageRoute(
              builder: (context) => const InAppPurchaseScreen(),
            ),
          );
        }),

        Consumer(
          builder: (context, ref, _) {
            return _settingListTile(
              context,
              '給料情報エクスポート(CSV)',
              CupertinoIcons.share,
              () {
                _actionExportCsv(context, ref);
              },
            );
          },
        ),
      ],
    );
  }

  Widget _appSection(BuildContext context) {
    return CupertinoListSection.insetGrouped(
      header: const CustomText(text: 'アプリ設定'),
      backgroundColor: CustomColors.foundation(context),
      children: [
        _settingListTile(context, '給料日リマインダー設定', CupertinoIcons.app_badge, () {
          Navigator.of(context).push(
            CupertinoPageRoute(
              builder: (context) => const ReminderSettingsScreen(),
            ),
          );
        }),

        _settingListTile(
          context,
          'ダークモード',
          CupertinoIcons.moon_fill,
          null,
          Consumer(
            builder: (context, ref, child) {
              return CupertinoSwitch(
                activeTrackColor: CustomColors.thema,
                value: ref.watch(themeModeProvider) == AppThemeMode.dark,
                onChanged: (value) {
                  ref.read(themeModeProvider.notifier).toggle(value);
                },
              );
            },
          ),
        ),

        _settingListTile(
          context,
          'アプリロック',
          CupertinoIcons.lock_fill,
          null,
          Consumer(
            builder: (context, ref, child) {
              final isAppLockEnabled = ref.watch(
                settingProvider.select((s) => s.isAppLockEnabled),
              );
              return CupertinoSwitch(
                activeTrackColor: CustomColors.thema,
                value: isAppLockEnabled,
                onChanged: (bool value) async {
                  final viewModel = ref.read(settingProvider.notifier);
                  if (value) {
                    // 結果を受け取りハンドリング
                    final result = await showCupertinoModalPopup<bool>(
                      context: context,
                      builder: (_) => const AppLockSettingScreen(),
                    );

                    if (result == true) {
                      viewModel.setAppLockEnabled(true);
                    }
                  } else {
                    // 状態を更新
                    viewModel.setAppLockEnabled(value);
                    // OFFにされたらパスワードをリセット
                    viewModel.resetPassword();
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _myMenuSection(BuildContext context) {
    return CupertinoListSection.insetGrouped(
      header: const CustomText(text: 'マイメニュー'),
      backgroundColor: CustomColors.foundation(context),
      children: [
        Consumer(
          builder: (context, ref, child) {
            final state = ref.watch(authStateProvider);
            if (state.isLogin) {
              return Column(
                children: [
                  _settingListTile(
                    context,
                    'アカウント情報',
                    CupertinoIcons.person_crop_rectangle,
                    () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (context) => const UserInfoScreen(),
                        ),
                      );
                    },
                  ),

                  _settingListTile(
                    context,
                    'メールアドレス変更',
                    CupertinoIcons.mail_solid,
                    () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (context) => const ChangeEmailScreen(),
                        ),
                      );
                    },
                  ),

                  _settingListTile(
                    context,
                    '公開規約ポリシー',
                    CupertinoIcons.person_crop_circle_badge_checkmark,
                    () {
                      showPublicPolicyModal(context);
                    },
                  ),

                  _settingListTile(
                    context,
                    'ログアウト',
                    CupertinoIcons.person_badge_minus_fill,
                    () async {
                      final result = await AppDialog.show(
                        context: context,
                        message: '本当にログアウトしますか？',
                        type: DialogType.confirm,
                        positiveTitle: 'ログアウト',
                        isPositiveNegativeType: true,
                      );
                      if (result ?? false) {
                        final viewModel = ref.read(settingProvider.notifier);
                        final result = await viewModel.logout();
                        if (result) {
                          final _ = await AppDialog.show(
                            context: context,
                            message: 'ログアウトしました。',
                            type: DialogType.success,
                          );
                        }
                      }
                    },
                  ),
                  _settingListTile(
                    context,
                    'アカウントを削除する',
                    CupertinoIcons.delete_right_fill,
                    () async {
                      final result = await AppDialog.show(
                        context: context,
                        message:
                            'アカウントを削除しても、アプリ内のデータは消失しませんが、バックアップ機能は無効になります。\n本当にアカウント削除しますか？',
                        type: DialogType.confirm,
                        positiveTitle: '削除する',
                        isPositiveNegativeType: true,
                      );
                      if (result ?? false) {
                        final viewModel = ref.read(settingProvider.notifier);
                        viewModel.withdrawal();
                        final result = await viewModel.withdrawal();
                        if (result) {
                          final _ = await AppDialog.show(
                            context: context,
                            message: 'アカウントを削除しました。',
                            type: DialogType.success,
                          );
                        }
                      }
                    },
                  ),
                ],
              );
            } else {
              return Column(
                children: [
                  _settingListTile(
                    context,
                    'ログイン・アカウント作成',
                    CupertinoIcons.person_add_solid,
                    () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (context) => const LoginScreen(),
                        ),
                      );
                    },
                  ),

                  _settingListTile(
                    context,
                    'アカウント作成のメリット',
                    CupertinoIcons.gift_alt_fill,
                    () {
                      Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (context) => const AccountBenefitsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              );
            }
          },
        ),
      ],
    );
  }

  Widget _linkSection(BuildContext context) {
    return CupertinoListSection.insetGrouped(
      header: const CustomText(text: 'LINK'),
      backgroundColor: CustomColors.foundation(context),
      footer: const Padding(
        padding: EdgeInsets.all(8.0),
        child: CustomText(
          text: '・アプリに不具合がございましたら「アプリの不具合 & ご要望はこちら」よりお問い合わせください。',
          textSize: TextSize.SS,
          fontWeight: FontWeight.bold,
          maxLines: 2,
        ),
      ),
      children: [
        if (Platform.isIOS)
          _settingListTile(
            context,
            'アプリをレビューする',
            CupertinoIcons.hand_thumbsup,
            () {
              _launchURL(_StaticUrl.storeRequestReview);
            },
          ),
        if (Platform.isAndroid)
          _settingListTile(
            context,
            'アプリをレビューする',
            CupertinoIcons.hand_thumbsup,
            () async {
              try {
                await InAppReview.instance.openStoreListing();
              } on PlatformException {
                final launched = await launchUrl(
                  Uri.parse(_StaticUrl.playStoreListing),
                  mode: LaunchMode.externalApplication,
                );
                if (!launched) {
                  throw StateError('Google Playストアを開けませんでした。');
                }
              }
            },
          ),

        _settingListTile(
          context,
          'アプリの不具合 & ご要望はこちら',
          CupertinoIcons.paperplane,
          () {
            _openWebView(context, _StaticUrl.contact);
          },
        ),

        _settingListTile(
          context,
          '利用規約とプライバシーポリシー',
          CupertinoIcons.calendar,
          () {
            _openWebView(context, _StaticUrl.termsOfService);
          },
        ),
      ],
    );
  }

  /// クレジット・バージョン情報セクション
  Widget _creditSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24.0, horizontal: 16.0),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // アプリアイコン画像（ダークモード対応 ＆ 影付き）
            Consumer(
              builder: (context, ref, _) {
                final themeMode = ref.watch(themeModeProvider);
                final isDark = themeMode == AppThemeMode.dark;

                // モードに応じた画像パス
                final assetPath =
                    isDark
                        ? 'assets/images/app_icon_dark.png'
                        : 'assets/images/app_icon.png';

                return Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: CustomColors.textWhite,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: CustomColors.text(context).withAlpha(60),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(25),
                    child: Image.asset(
                      assetPath,
                      fit: BoxFit.cover,
                      // 画像が見つからない場合のフォールバック（アイコン表示）
                      errorBuilder: (context, error, stackTrace) {
                        return const Icon(
                          CupertinoIcons.money_dollar_circle_fill,
                          color: CupertinoColors.white,
                          size: 30,
                        );
                      },
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            const CustomText(
              text: '『シンプルに給料を管理・記録するためのアプリ』',
              textSize: TextSize.SS,
              fontWeight: FontWeight.bold,
            ),
            const SizedBox(height: 4),
            // バージョン情報を非同期で取得して表示
            Consumer(
              builder: (context, ref, _) {
                final versionAsync = ref.watch(appVersionProvider);
                return versionAsync.when(
                  data:
                      (version) => CustomText(
                        text: 'シンプル給料記録 Ver $version',
                        textSize: TextSize.SS,
                      ),
                  loading:
                      () => const CustomText(
                        text: 'シンプル給料記録 Ver ...',
                        textSize: TextSize.SS,
                      ),
                  error:
                      (_, __) => const CustomText(
                        text: 'シンプル給料記録',
                        textSize: TextSize.SS,
                      ),
                );
              },
            ),
            const SizedBox(height: 4),
            const CustomText(text: 'Created by ame', textSize: TextSize.SS),
          ],
        ),
      ),
    );
  }

  /// 設定リスト行UI
  Widget _settingListTile(
    BuildContext context,
    String title,
    IconData icon,
    VoidCallback? action, [
    Widget trailing = const CupertinoListTileChevron(),
  ]) {
    return CupertinoListTile(
      padding: const EdgeInsets.all(15),
      backgroundColor: CustomColors.background(context),
      title: CustomText(
        text: title,
        textSize: TextSize.MS,
        fontWeight: FontWeight.bold,
      ),
      leading: Icon(icon, color: CustomColors.thema),
      trailing: trailing,
      onTap: () {
        if (action != null) action();
      },
    );
  }

  /// ブラウザでURLを起動する
  void _launchURL(String url) async {
    final Uri uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      throw 'Could not launch $url';
    }
  }

  /// WebViewで対象URLを起動する
  void _openWebView(BuildContext context, String url) {
    Navigator.push(
      context,
      CupertinoPageRoute(builder: (context) => WebViewScreen(url: url)),
    );
  }

  void _actionExportCsv(BuildContext context, WidgetRef ref) async {
    try {
      final renderBox = context.findRenderObject() as RenderBox?;
      final sharePositionOrigin =
          renderBox == null
              ? null
              : renderBox.localToGlobal(Offset.zero) & renderBox.size;
      final result = await ref
          .read(salaryExportProvider)
          .export(sharePositionOrigin: sharePositionOrigin);
      if (!context.mounted) return;

      if (result == SalaryExportResult.locked) {
        _showIsNotPremiumErrorAlert(context);
        return;
      }
    } catch (_) {
      if (!context.mounted) return;
      await AppDialog.show(
        context: context,
        message: SalaryExportLabels.errorMessage,
        type: DialogType.error,
      );
    }
  }

  void _showIsNotPremiumErrorAlert(BuildContext context) {
    final _ = AppDialog.show(
      context: context,
      message: AppString.errorPremiumLockMessage,
      type: DialogType.notify,
    );
  }
}
