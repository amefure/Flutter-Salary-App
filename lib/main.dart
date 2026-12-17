import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:salary/core/auth/auth_state_notifier.dart';
import 'package:salary/core/auth/restore_credential_manager.dart';
import 'package:salary/core/common/overlay/global_error_overlay.dart';
import 'package:salary/core/common/overlay/global_loading_overlay.dart';
import 'package:salary/core/data_source/shared_preferences_data_source.dart';
import 'package:salary/core/deeplink/deep_link_destination.dart';
import 'package:salary/core/deeplink/deep_link_initializer.dart';
import 'package:salary/core/deeplink/deep_link_notifier.dart';
import 'package:salary/core/notify/notify_reminder_service.dart';
import 'package:salary/core/providers/global_error_provider.dart';
import 'package:salary/core/providers/global_loading_provider.dart';
import 'package:salary/core/providers/premium_function_state_notifier.dart';
import 'package:salary/core/providers/theme_mode_notifier.dart';
import 'package:salary/core/repository/biometrics_service.dart';
import 'package:salary/core/repository/password_repository.dart';
import 'package:salary/core/update/forced_update_service.dart';
import 'package:salary/core/utils/custom_colors.dart';
import 'package:salary/core/utils/logger.dart';
import 'package:salary/feature/app_update/forced_update_screen.dart';
import 'package:salary/feature/root/root_tab_view.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:salary/feature/app_lock/app_lock_setting_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'package:firebase_analytics/firebase_analytics.dart';

/// ⌘ + option + L => フォーマット
/// アプリのエントリーポイント
void main() async {
  /// ===== イニシャライズ =====
  WidgetsFlutterBinding.ensureInitialized();
  // 生体認証有効チェック
  BiometricsService().checkAvailability();
  // 通知パーミッション
  try {
    await NotifyReminderService().init();
  } catch (error) {
    // 通知初期化に失敗しても、通知以外のアプリ機能は利用できるようにする。
    logger('通知の初期化に失敗しました: $error');
  }
  // Firebase初期化
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  final updateRequired = await ForcedUpdateService().isUpdateRequired();
  if (!updateRequired) {
    // AdMob初期化
    MobileAds.instance.initialize();
  }
  // FirebaseAnalyticsのインスタンスを作成
  FirebaseAnalytics _ = FirebaseAnalytics.instance;

  /// ===== イニシャライズ =====

  /// ===== プロバイダーイニシャライズ =====
  // SharedPreferencesの初期化
  final prefs = await SharedPreferences.getInstance();

  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  // エントリーポイントでreadを使いたいため先にProviderContainerを構築しておく
  final passwordRepo = container.read(passwordRepositoryProvider);
  final didRestoreSession =
      updateRequired
          ? false
          : await container.read(restoreCredentialManagerProvider).initialize();
  final isLockEnabled =
      updateRequired ? false : await passwordRepo.isLockEnabled();

  /// ===== プロバイダーイニシャライズ =====

  /// ===== ディープリンクイニシャライズ =====
  final deepLinkInitializer = DeepLinkInitializer();

  deepLinkInitializer.init((DeepLinkDestination destination) {
    logger('ディープリンクから遷移: $destination');
    container.read(deepLinkProvider.notifier).navigateTo(destination);
  });

  /// ===== ディープリンクイニシャライズ =====

  runApp(
    // すでに作成済みのcontainerを渡すためのScope
    UncontrolledProviderScope(
      container: container,
      child: MyApp(
        updateRequired: updateRequired,
        startScreen:
            updateRequired
                ? const ForcedUpdateScreen()
                : didRestoreSession && !isLockEnabled
                ? const AppLockSettingScreen(
                  isEntry: true,
                  isStartupSetup: true,
                )
                : isLockEnabled
                ? const AppLockSettingScreen(isEntry: false)
                : const RootTabView(),
      ),
    ),
  );

  // Androidの権限ダイアログはActivityが表示された後でないと要求できない。
  if (!updateRequired) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await NotifyReminderService().requestPermissions();
      } catch (error) {
        logger('通知権限の要求に失敗しました: $error');
      }
    });
  }
}

/// アプリのルートWidget
/// テーマ用
class MyApp extends ConsumerWidget {
  final Widget startScreen;
  final bool updateRequired;

  const MyApp({
    super.key,
    required this.startScreen,
    required this.updateRequired,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // ユーザー変更を検知したら全体をリフレッシュする
    final mode = ref.watch(themeModeProvider);
    if (!updateRequired) {
      // アプリ起動時にインスタンス化しておく(初回ユーザー取得処理)
      ref.read(authStateProvider);
      // アプリ起動時にプレミアム解放チェックAPIを実行しておく
      ref.read(premiumFunctionStateProvider);
    }
    final brightness = switch (mode) {
      AppThemeMode.light => Brightness.light,
      AppThemeMode.dark => Brightness.dark,
    };

    final loadingState = ref.watch(globalLoadingProvider);
    final errorMessage = ref.watch(globalErrorProvider);

    // IOS デザインアプリ
    return CupertinoApp(
      title: 'シンプル給料記録',
      // デバッグタグを非表示
      debugShowCheckedModeBanner: false,
      localizationsDelegates: [
        // マテリアル Widget(Android)
        GlobalMaterialLocalizations.delegate,
        // 共通 Widget
        GlobalWidgetsLocalizations.delegate,
        // クパチーノ Widget(iOS)
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: [
        const Locale('ja', 'JP'), // 日本語
      ],
      theme: CupertinoThemeData(
        // ユーザー設定モードを反映
        brightness: brightness,
        // プライマリーカラー
        primaryColor: CustomColors.thema,
        // Scaffoldの背景色を白に設定
        scaffoldBackgroundColor: CustomColors.background(context),
        // タブバー
        // CustomColors.background(context)で指定すると色が変化しない
        // 未指定にするとMyData画面がバグる
        // => Barが不透明扱いでUIに高さが認識されなくなりスクロールに食われる
        barBackgroundColor: CupertinoColors.systemBackground,
      ),
      home: startScreen,
      builder: (context, child) {
        return Stack(
          children: [
            if (child != null) child,

            if (loadingState.isLoading) const GlobalLoadingOverlay(),

            if (errorMessage != null)
              GlobalErrorOverlay(
                message: errorMessage,
                onDismissed: () {
                  ref.read(globalErrorProvider.notifier).clear();
                },
              ),
          ],
        );
      },
    );
  }
}
