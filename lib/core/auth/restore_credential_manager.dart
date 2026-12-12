import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  final AuthApi _api;
  final TokenStorage _tokenStorage;
  final RestoreCredentialPlatform _platform;
  final bool _isAndroid;
  Future<bool>? _initialization;

  Future<bool> initialize() {
    if (!_isAndroid) return Future.value(false);
    return _initialization ??= _initialize();
  }

  Future<bool> _initialize() async {
    try {
      final isSupported = await _platform.isSupported();
      if (!isSupported) return false;

      final token = await _tokenStorage.read();
      if (token == null) {
        return await _restoreSession();
      } else {
        unawaited(ensureRegistered());
        return false;
      }
    } catch (error, stackTrace) {
      _logFailure('startup', error, stackTrace);
      return false;
    }
  }

  Future<void> ensureRegistered() async {
    if (!_isAndroid) return;

    var creationAttempted = false;
    try {
      if (!await _platform.isSupported()) return;
      if (await _tokenStorage.read() == null) return;
      if (await _platform.registeredCredentialId() != null) {
        return;
      }

      final optionsResponse = await _api.restoreRegistrationOptions().timeout(
        _networkTimeout,
      );
      final optionsData = _responseData(optionsResponse);
      final challengeId = optionsData[RestoreCredentialJsonKeys.challengeId];
      final options = optionsData[RestoreCredentialJsonKeys.options];
      if (challengeId is! String || options is! Map<String, dynamic>) {
        throw const FormatException('Invalid registration options response.');
      }

      creationAttempted = true;
      final created = await _platform.createCredential(jsonEncode(options));
      if (created == null) return;

      final credentialId = created['credentialId'];
      final credential = _decodeCredential(created['credential']);
      if (credentialId is! String || credentialId.isEmpty) {
        throw const FormatException('Invalid credential ID response.');
      }

      await _api
          .registerRestoreCredential({
            RestoreCredentialJsonKeys.challengeId: challengeId,
            RestoreCredentialJsonKeys.credential: credential,
          })
          .timeout(_networkTimeout);
      await _platform.markRegistered(credentialId);
    } catch (error, stackTrace) {
      if (creationAttempted) {
        await clearLocalCredentialState();
      }
      _logFailure('registration', error, stackTrace);
    }
  }

  Future<void> revokeCurrentCredentialBestEffort() async {
    if (!_isAndroid) return;

    try {
      final credentialId = await _platform.registeredCredentialId();
      if (credentialId == null) return;
      await _api.revokeRestoreCredential(credentialId).timeout(_networkTimeout);
    } catch (error, stackTrace) {
      _logFailure('revocation', error, stackTrace);
    }
  }

  Future<void> clearLocalCredentialState() async {
    if (!_isAndroid) return;

    try {
      await _platform.clearCredentialState().timeout(_platformTimeout);
    } catch (error, stackTrace) {
      _logFailure('local clear', error, stackTrace);
    }
  }

  Future<bool> _restoreSession() async {
    final optionsResponse = await _api.restoreAuthenticationOptions().timeout(
      _networkTimeout,
    );
    final optionsData = _responseData(optionsResponse);
    final challengeId = optionsData[RestoreCredentialJsonKeys.challengeId];
    final options = optionsData[RestoreCredentialJsonKeys.options];
    if (challengeId is! String || options is! Map<String, dynamic>) {
      throw const FormatException('Invalid authentication options response.');
    }

    final restored = await _platform.getCredential(jsonEncode(options));
    if (restored == null) return false;

    final credentialId = restored['credentialId'];
    final credential = _decodeCredential(restored['credential']);
    if (credentialId is! String || credentialId.isEmpty) {
      throw const FormatException('Invalid credential ID response.');
    }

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
    try {
      await _platform.markRegistered(credentialId);
    } catch (error, stackTrace) {
      _logFailure('mark restored credential', error, stackTrace);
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

  void _logFailure(String operation, Object error, StackTrace stackTrace) {
    logger('Restore credential $operation failed: ${error.runtimeType}');
    logger(stackTrace);
  }
}
