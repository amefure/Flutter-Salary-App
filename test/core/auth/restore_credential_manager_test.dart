import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salary/core/api/api_client.dart';
import 'package:salary/core/api/token_storage.dart';
import 'package:salary/core/auth/restore_credential_manager.dart';
import 'package:salary/feature/auth/data/data_source/auth_api.dart';

class InMemoryTokenStorage extends TokenStorage {
  InMemoryTokenStorage() : super(const FlutterSecureStorage());

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> save(String value) async {
    token = value;
  }
}

class FakeRestoreCredentialPlatform implements RestoreCredentialPlatform {
  bool supported = true;
  Map<String, dynamic>? restoredCredential;
  String? markedCredentialId;

  @override
  Future<void> clearCredentialState() async {}

  @override
  Future<Map<String, dynamic>?> createCredential(String requestJson) async =>
      null;

  @override
  Future<Map<String, dynamic>?> getCredential(String requestJson) async =>
      restoredCredential;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<void> markRegistered(String credentialId) async {
    markedCredentialId = credentialId;
  }

  @override
  Future<String?> registeredCredentialId() async => markedCredentialId;
}

class FakeAuthApi extends AuthApi {
  FakeAuthApi()
    : super(
        ApiClient(
          baseUrl: 'https://example.test',
          tokenStorage: InMemoryTokenStorage(),
        ),
      );

  bool credentialAvailable = true;

  @override
  Future<Map<String, dynamic>> restoreAuthenticationOptions() async => {
    'data': {
      'challenge_id': 'challenge-id',
      'options': {'challenge': 'challenge'},
    },
  };

  @override
  Future<Map<String, dynamic>> restoreAuthentication(
    Map<String, dynamic> body,
  ) async {
    if (!credentialAvailable) {
      throw StateError('No credential expected in this test.');
    }
    return {
      'data': {'access_token': 'restored-token'},
    };
  }
}

void main() {
  group('RestoreCredentialManager', () {
    test('restores a session and stores the access token', () async {
      // Arrange
      final tokenStorage = InMemoryTokenStorage();
      final platform =
          FakeRestoreCredentialPlatform()
            ..restoredCredential = {
              'credentialId': 'credential-id',
              'credential': jsonEncode({'id': 'credential-id'}),
            };
      final manager = RestoreCredentialManager(
        FakeAuthApi(),
        tokenStorage,
        platform,
        isAndroid: true,
      );

      // Act
      final restored = await manager.initialize();

      // Assert
      expect(restored, isTrue);
      expect(tokenStorage.token, 'restored-token');
      expect(platform.markedCredentialId, 'credential-id');
    });

    test(
      'does not save a token when no restore credential is available',
      () async {
        // Arrange
        final tokenStorage = InMemoryTokenStorage();
        final platform = FakeRestoreCredentialPlatform();
        final manager = RestoreCredentialManager(
          FakeAuthApi(),
          tokenStorage,
          platform,
          isAndroid: true,
        );

        // Act
        final restored = await manager.initialize();

        // Assert
        expect(restored, isFalse);
        expect(tokenStorage.token, isNull);
        expect(platform.markedCredentialId, isNull);
      },
    );
  });
}
