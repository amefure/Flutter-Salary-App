import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:salary/core/utils/logger.dart';

class ForcedUpdateService {
  static const minimumSupportedBuildKey = 'minimum_supported_build';
  static const _fetchTimeout = Duration(seconds: 5);

  Future<bool> isUpdateRequired() async {
    try {
      final remoteConfig = FirebaseRemoteConfig.instance;
      await remoteConfig.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: _fetchTimeout,
          minimumFetchInterval:
              kDebugMode ? Duration.zero : const Duration(hours: 1),
        ),
      );
      await remoteConfig.setDefaults({minimumSupportedBuildKey: 0});

      try {
        await remoteConfig.fetchAndActivate().timeout(_fetchTimeout);
      } on FirebaseException catch (error) {
        logger('強制アップデート設定の取得に失敗: ${error.code}');
      } on PlatformException catch (error) {
        logger('強制アップデート設定の取得に失敗: ${error.code}');
      } on TimeoutException {
        logger('強制アップデート設定の取得がタイムアウトしました');
      }

      final minimumBuild = remoteConfig.getInt(minimumSupportedBuildKey);
      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(packageInfo.buildNumber);
      if (currentBuild == null) {
        logger('強制アップデート判定をスキップ: build番号を数値として取得できません');
        return false;
      }

      return isBuildBelowMinimum(currentBuild, minimumBuild);
    } on FirebaseException catch (error) {
      logger('強制アップデート判定をスキップ: Firebaseエラー=${error.code}');
      return false;
    } on PlatformException catch (error) {
      logger('強制アップデート判定をスキップ: Platformエラー=${error.code}');
      return false;
    } on MissingPluginException catch (error) {
      logger('強制アップデート判定をスキップ: プラグイン未登録=${error.message}');
      return false;
    }
  }

  @visibleForTesting
  static bool isBuildBelowMinimum(int currentBuild, int minimumBuild) {
    return minimumBuild > 0 && currentBuild < minimumBuild;
  }
}
