import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:salary/core/api/api_exception.dart';
import 'package:salary/core/api/token_storage.dart';
import 'package:salary/core/config/json_keys.dart';
import 'package:salary/core/utils/logger.dart';
import 'package:salary/feature/auth/data/data_source/auth_api.dart';

final restoreCredentialPlatformProvider = Provider<RestoreCredentialPlatform>((
  ref,
) {
  return MethodChannelRestoreCredentialPlatform();
});

final restoreCredentialManagerProvider = Provider<RestoreCredentialManager>((
  ref,
) {
  return RestoreCredentialManager(
    ref.read(authApiProvider),
    ref.read(tokenStorageProvider),
    ref.read(restoreCredentialPlatformProvider),
  );
});

abstract interface class RestoreCredentialPlatform {
  Future<bool> isSupported();
  Future<String?> registeredCredentialId();
  Future<Map<String, dynamic>?> createCredential(String requestJson);
  Future<Map<String, dynamic>?> getCredential(String requestJson);
  Future<void> markRegistered(String credentialId);
  Future<void> clearCredentialState();
}

class MethodChannelRestoreCredentialPlatform
    implements RestoreCredentialPlatform {
  static const MethodChannel _channel = MethodChannel(
    'salary/restore_credentials',
  );

  @override
  Future<bool> isSupported() async {
    return await _channel.invokeMethod<bool>('isSupported') ?? false;
  }

  @override
  Future<String?> registeredCredentialId() {
    return _channel.invokeMethod<String>('registeredCredentialId');
  }

  @override
  Future<Map<String, dynamic>?> createCredential(String requestJson) {
    return _channel.invokeMapMethod<String, dynamic>(
      'createRestoreCredential',
      {'requestJson': requestJson},
    );
  }

  @override
  Future<Map<String, dynamic>?> getCredential(String requestJson) {
    return _channel.invokeMapMethod<String, dynamic>('getRestoreCredential', {
      'requestJson': requestJson,
    });
  }

  @override
  Future<void> markRegistered(String credentialId) {
    return _channel.invokeMethod<void>('markRegistered', {
      'credentialId': credentialId,
    });
  }

  @override
  Future<void> clearCredentialState() {
    return _channel.invokeMethod<void>('clearRestoreCredential');
  }
}

class RestoreCredentialManager {
  RestoreCredentialManager(
    this._api,
    this._tokenStorage,
    this._platform, {
    bool? isAndroid,
  }) : _isAndroid = isAndroid ?? Platform.isAndroid;

  static const Duration _networkTimeout = Duration(seconds: 15);
  static const Duration _platformTimeout = Duration(seconds: 5);
  static const String _logPrefix = '[ZERO_TAP]';

  final AuthApi _api;
  final TokenStorage _tokenStorage;
  final RestoreCredentialPlatform _platform;
  final bool _isAndroid;
  Future<bool>? _initialization;

  Future<bool> initialize() {
    if (!_isAndroid) {
      _log('起動時処理をスキップ: Android以外のプラットフォーム');
      return Future.value(false);
    }
    return _initialization ??= _initialize();
  }

  Future<bool> _initialize() async {
    _log('起動時の初期化を開始');
    try {
      final isSupported = await _platform.isSupported();
      _log('Android API対応=$isSupported');
      if (!isSupported) {
        _log('起動時処理をスキップ: Restore Credential非対応');
        return false;
      }

      final token = await _tokenStorage.read();
      _log('ローカルアクセストークンあり=${token != null}');
      if (token == null) {
        _log('セッション復元を開始');
        final restored = await _restoreSession();
        _log('セッション復元完了: 復元済み=$restored');
        return restored;
      } else {
        _log('既存セッションあり: credential登録状態を確認');
        unawaited(ensureRegistered());
        return false;
      }
    } catch (error, stackTrace) {
      _logFailure('起動時の初期化', error, stackTrace);
      return false;
    }
  }

  Future<void> ensureRegistered() async {
    if (!_isAndroid) {
      _log('credential登録をスキップ: Android以外のプラットフォーム');
      return;
    }

    _log('credential登録を開始');
    var creationAttempted = false;
    try {
      final isSupported = await _platform.isSupported();
      _log('登録時のAndroid API対応=$isSupported');
      if (!isSupported) {
        _log('credential登録をスキップ: Android API非対応');
        return;
      }

      final token = await _tokenStorage.read();
      _log('登録時のローカルアクセストークンあり=${token != null}');
      if (token == null) {
        _log('credential登録をスキップ: ログインセッションなし');
        return;
      }

      final registeredCredentialId = await _platform.registeredCredentialId();
      _log('端末内のcredential登録マーカーあり=${registeredCredentialId != null}');
      if (registeredCredentialId != null) {
        _log('credential登録をスキップ: 端末に登録済み');
        return;
      }

      _log('登録オプションをAPIへ要求');
      final optionsResponse = await _api.restoreRegistrationOptions().timeout(
        _networkTimeout,
      );
      _log('登録オプションを受信');
      final optionsData = _responseData(optionsResponse);
      final challengeId = optionsData[RestoreCredentialJsonKeys.challengeId];
      final options = optionsData[RestoreCredentialJsonKeys.options];
      if (challengeId is! String || options is! Map<String, dynamic>) {
        throw const FormatException('Invalid registration options response.');
      }

      creationAttempted = true;
      _log('端末でcredential作成を要求');
      final created = await _platform.createCredential(jsonEncode(options));
      if (created == null) {
        _log('credential登録を中断: 端末からcredentialが返されませんでした');
        return;
      }

      final credentialId = created['credentialId'];
      final credential = _decodeCredential(created['credential']);
      if (credentialId is! String || credentialId.isEmpty) {
        throw const FormatException('Invalid credential ID response.');
      }

      _log('端末credential作成成功: 登録リクエストを送信');
      await _api
          .registerRestoreCredential({
            RestoreCredentialJsonKeys.challengeId: challengeId,
            RestoreCredentialJsonKeys.credential: credential,
          })
          .timeout(_networkTimeout);
      _log('サーバーへのcredential登録成功');
      await _platform.markRegistered(credentialId);
      _log('端末内の登録マーカー保存成功: credential登録完了');
    } catch (error, stackTrace) {
      if (creationAttempted) {
        await clearLocalCredentialState();
      }
      _logFailure('credential登録', error, stackTrace);
    }
  }

  Future<void> revokeCurrentCredentialBestEffort() async {
    if (!_isAndroid) {
      _log('credential失効をスキップ: Android以外のプラットフォーム');
      return;
    }

    _log('credential失効を開始');
    try {
      final credentialId = await _platform.registeredCredentialId();
      if (credentialId == null) {
        _log('credential失効をスキップ: 端末内の登録マーカーなし');
        return;
      }
      await _api.revokeRestoreCredential(credentialId).timeout(_networkTimeout);
      _log('サーバーcredential失効完了');
    } catch (error, stackTrace) {
      _logFailure('credential失効', error, stackTrace);
    }
  }

  Future<void> clearLocalCredentialState() async {
    if (!_isAndroid) {
      _log('端末内状態の消去をスキップ: Android以外のプラットフォーム');
      return;
    }

    _log('端末内credential状態の消去を開始');
    try {
      await _platform.clearCredentialState().timeout(_platformTimeout);
      _log('端末内credential状態の消去完了');
    } catch (error, stackTrace) {
      _logFailure('端末内credential状態の消去', error, stackTrace);
    }
  }

  Future<bool> _restoreSession() async {
    _log('認証オプションをAPIへ要求');
    final optionsResponse = await _api.restoreAuthenticationOptions().timeout(
      _networkTimeout,
    );
    _log('認証オプションを受信');
    final optionsData = _responseData(optionsResponse);
    final challengeId = optionsData[RestoreCredentialJsonKeys.challengeId];
    final options = optionsData[RestoreCredentialJsonKeys.options];
    if (challengeId is! String || options is! Map<String, dynamic>) {
      throw const FormatException('Invalid authentication options response.');
    }

    _log('端末に復元credentialを要求');
    final restored = await _platform.getCredential(jsonEncode(options));
    if (restored == null) {
      _log('セッション復元を中断: 端末からcredentialが返されませんでした');
      return false;
    }

    final credentialId = restored['credentialId'];
    final credential = _decodeCredential(restored['credential']);
    if (credentialId is! String || credentialId.isEmpty) {
      throw const FormatException('Invalid credential ID response.');
    }

    _log('端末credential取得成功: 認証リクエストを送信');
    final authResponse = await _api
        .restoreAuthentication({
          RestoreCredentialJsonKeys.challengeId: challengeId,
          RestoreCredentialJsonKeys.credential: credential,
        })
        .timeout(_networkTimeout);
    final token = _responseData(authResponse)[CommonJsonKeys.accessToken];
    if (token is! String || token.isEmpty) {
      throw const FormatException('Invalid restore authentication response.');
    }

    await _tokenStorage.save(token);
    _log('アクセストークンを保存');
    try {
      await _platform.markRegistered(credentialId);
      _log('端末内の登録マーカーを保存');
    } catch (error, stackTrace) {
      _logFailure('復元credentialの登録マーカー保存', error, stackTrace);
    }
    return true;
  }

  Map<String, dynamic> _responseData(Map<String, dynamic> response) {
    final data = response[CommonJsonKeys.data];
    if (data is! Map) {
      throw const FormatException('Missing response data.');
    }
    return Map<String, dynamic>.from(data);
  }

  Map<String, dynamic> _decodeCredential(Object? credentialJson) {
    if (credentialJson is! String) {
      throw const FormatException('Missing credential response.');
    }
    final decoded = jsonDecode(credentialJson);
    if (decoded is! Map) {
      throw const FormatException('Invalid credential response.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  void _log(String message) {
    logger('$_logPrefix $message');
  }

  void _logFailure(String operation, Object error, StackTrace stackTrace) {
    var summary = '予期しないエラー (${error.runtimeType})';
    if (error is ApiException) {
      final typeLabel = switch (error.type) {
        ApiErrorType.offline => 'オフライン',
        ApiErrorType.validation => '入力エラー',
        ApiErrorType.unauthorized => '認証エラー',
        ApiErrorType.forbidden => '権限エラー',
        ApiErrorType.notFound => '未検出',
        ApiErrorType.server => 'サーバーエラー',
        ApiErrorType.unknown => '不明',
      };
      summary =
          'APIエラー: HTTPステータス=${error.statusCode}, APIコード=${error.code ?? '不明'}, 種別=$typeLabel';
    } else if (error is PlatformException) {
      summary = 'OS連携エラー (PlatformException): code=${error.code}';
    } else if (error is SocketException) {
      summary =
          'ネットワーク接続エラー: OSエラーコード=${error.osError?.errorCode ?? '不明'}, OSメッセージ=${error.osError?.message ?? error.message}';
    }

    _log('$operationに失敗: $summary');
    for (final line in stackTrace.toString().trimRight().split('\n')) {
      _log('$operation スタックトレース: $line');
    }
  }
}
