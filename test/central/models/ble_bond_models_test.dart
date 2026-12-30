import 'package:flutter_splendid_ble/central/models/ble_bond_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_failure.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_failure_category.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_state.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the bond state, bond failure category, bond failure, and bond event models.
void main() {
  group('BleBondState.fromIdentifier', () {
    /// Every declared state resolves from its own identifier.
    test('resolves every declared identifier', () {
      for (final BleBondState state in BleBondState.values) {
        expect(BleBondState.fromIdentifier(state.identifier), state);
      }
    });

    /// Native layers may differ in letter case.
    test('is case-insensitive', () {
      expect(BleBondState.fromIdentifier('BONDED'), BleBondState.bonded);
    });

    /// Missing or unrecognized identifiers must not throw.
    test('returns unknown for null and unrecognized identifiers', () {
      expect(BleBondState.fromIdentifier(null), BleBondState.unknown);
      expect(BleBondState.fromIdentifier('nope'), BleBondState.unknown);
    });
  });

  group('BleBondFailureCategory.fromIdentifier', () {
    /// Every declared category resolves from its own identifier.
    test('resolves every declared identifier', () {
      for (final BleBondFailureCategory category
          in BleBondFailureCategory.values) {
        expect(
          BleBondFailureCategory.fromIdentifier(category.identifier),
          category,
        );
      }
    });

    /// Native layers may differ in letter case.
    test('is case-insensitive', () {
      expect(
        BleBondFailureCategory.fromIdentifier('REMOTEDEVICEDOWN'),
        BleBondFailureCategory.remoteDeviceDown,
      );
    });

    /// Missing or unrecognized identifiers must not throw.
    test('returns unknown for null and unrecognized identifiers', () {
      expect(
        BleBondFailureCategory.fromIdentifier(null),
        BleBondFailureCategory.unknown,
      );
      expect(
        BleBondFailureCategory.fromIdentifier('nope'),
        BleBondFailureCategory.unknown,
      );
    });
  });

  group('BleBondFailure', () {
    /// All fields are read from the native payload keys.
    test('fromMap reads every field', () {
      final BleBondFailure failure = BleBondFailure.fromMap(<Object?, Object?>{
        'category': 'authenticationTimeout',
        'platform': 'android',
        'errorCode': 8,
        'errorDomain': 'bluetooth',
        'errorDescription': 'timed out',
      });

      expect(failure.category, BleBondFailureCategory.authenticationTimeout);
      expect(failure.platform, 'android');
      expect(failure.rawCode, 8);
      expect(failure.domain, 'bluetooth');
      expect(failure.description, 'timed out');
    });

    /// An empty payload yields an unknown category and null details.
    test('fromMap tolerates an empty payload', () {
      final BleBondFailure failure =
          BleBondFailure.fromMap(<Object?, Object?>{});

      expect(failure.category, BleBondFailureCategory.unknown);
      expect(failure.platform, isNull);
      expect(failure.rawCode, isNull);
      expect(failure.domain, isNull);
      expect(failure.description, isNull);
    });

    /// toString includes every field for logging.
    test('toString describes the failure', () {
      const BleBondFailure failure = BleBondFailure(
        category: BleBondFailureCategory.removed,
        platform: 'ios',
        rawCode: 1,
        domain: 'CBError',
        description: 'gone',
      );

      expect(
        failure.toString(),
        'BleBondFailure(category: removed, platform: ios, rawCode: 1, '
        'domain: CBError, description: gone)',
      );
    });
  });

  group('BleBondEvent', () {
    /// A failed state carries a parsed failure.
    test('fromMap parses a failure when the state is failed', () {
      final BleBondEvent event = BleBondEvent.fromMap(<Object?, Object?>{
        'state': 'failed',
        'category': 'authenticationFailure',
      });

      expect(event.state, BleBondState.failed);
      expect(event.isFailure, isTrue);
      expect(
        event.failure?.category,
        BleBondFailureCategory.authenticationFailure,
      );
    });

    /// Non-failed states never carry a failure, even if error keys are present.
    test('fromMap omits the failure for non-failed states', () {
      final BleBondEvent event = BleBondEvent.fromMap(<Object?, Object?>{
        'state': 'bonded',
        'category': 'authenticationFailure',
      });

      expect(event.state, BleBondState.bonded);
      expect(event.isFailure, isFalse);
      expect(event.failure, isNull);
    });

    /// A missing state resolves to unknown.
    test('fromMap defaults to unknown when state is missing', () {
      final BleBondEvent event = BleBondEvent.fromMap(<Object?, Object?>{});

      expect(event.state, BleBondState.unknown);
    });

    /// toString names the state and failure.
    test('toString describes the event', () {
      const BleBondEvent event = BleBondEvent(state: BleBondState.bonding);

      expect(event.toString(), 'BleBondEvent(state: bonding, failure: null)');
    });
  });
}
