import 'package:flutter_test/flutter_test.dart';
import 'package:salary/core/update/forced_update_service.dart';

void main() {
  group('ForcedUpdateService.isBuildBelowMinimum', () {
    test(
      'requires an update when the installed build is below the minimum',
      () {
        expect(ForcedUpdateService.isBuildBelowMinimum(52, 53), isTrue);
      },
    );

    test('allows the minimum build and newer builds', () {
      expect(ForcedUpdateService.isBuildBelowMinimum(53, 53), isFalse);
      expect(ForcedUpdateService.isBuildBelowMinimum(54, 53), isFalse);
    });

    test('does not require an update when no minimum is configured', () {
      expect(ForcedUpdateService.isBuildBelowMinimum(52, 0), isFalse);
    });
  });
}
