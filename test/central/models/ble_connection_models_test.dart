import 'package:flutter_splendid_ble/central/models/ble_connection_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_failure.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_failure_category.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_parameters.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_priority.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_phy.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the connection state, failure, event, parameter, priority, and PHY models.
void main() {
  group('BleConnectionState.fromIdentifier', () {
    /// Every declared state resolves from its own identifier.
    test('resolves every declared identifier', () {
      for (final BleConnectionState state in BleConnectionState.values) {
        expect(BleConnectionState.fromIdentifier(state.identifier), state);
      }
    });

    /// Native layers may differ in letter case.
    test('is case-insensitive', () {
      expect(
        BleConnectionState.fromIdentifier('Connected'),
        BleConnectionState.connected,
      );
    });

    /// Missing or unrecognized identifiers must not throw.
    test('returns unknown for null and unrecognized identifiers', () {
      expect(
        BleConnectionState.fromIdentifier(null),
        BleConnectionState.unknown,
      );
      expect(
        BleConnectionState.fromIdentifier('nope'),
        BleConnectionState.unknown,
      );
    });
  });

  group('BleConnectionFailureCategory.fromIdentifier', () {
    /// Every declared category resolves from its own identifier.
    test('resolves every declared identifier', () {
      for (final BleConnectionFailureCategory category
          in BleConnectionFailureCategory.values) {
        expect(
          BleConnectionFailureCategory.fromIdentifier(category.identifier),
          category,
        );
      }
    });

    /// Native layers may differ in letter case.
    test('is case-insensitive', () {
      expect(
        BleConnectionFailureCategory.fromIdentifier('TIMEOUT'),
        BleConnectionFailureCategory.timeout,
      );
    });

    /// Missing or unrecognized identifiers must not throw.
    test('returns unknown for null and unrecognized identifiers', () {
      expect(
        BleConnectionFailureCategory.fromIdentifier(null),
        BleConnectionFailureCategory.unknown,
      );
      expect(
        BleConnectionFailureCategory.fromIdentifier('nope'),
        BleConnectionFailureCategory.unknown,
      );
    });
  });

  group('BleConnectionFailure', () {
    /// All fields are read from the native payload keys.
    test('fromMap reads every field', () {
      final BleConnectionFailure failure =
          BleConnectionFailure.fromMap(<Object?, Object?>{
        'category': 'peerTerminated',
        'platform': 'android',
        'errorCode': 19,
        'errorDomain': 'gatt',
        'errorDescription': 'peer hung up',
      });

      expect(failure.category, BleConnectionFailureCategory.peerTerminated);
      expect(failure.platform, 'android');
      expect(failure.rawCode, 19);
      expect(failure.domain, 'gatt');
      expect(failure.description, 'peer hung up');
    });

    /// An empty payload yields an unknown category and null details.
    test('fromMap tolerates an empty payload', () {
      final BleConnectionFailure failure =
          BleConnectionFailure.fromMap(<Object?, Object?>{});

      expect(failure.category, BleConnectionFailureCategory.unknown);
      expect(failure.rawCode, isNull);
    });

    /// toString includes every field for logging.
    test('toString describes the failure', () {
      const BleConnectionFailure failure = BleConnectionFailure(
        category: BleConnectionFailureCategory.unreachable,
        platform: 'ios',
        rawCode: 6,
        domain: 'CBError',
        description: 'gone',
      );

      expect(
        failure.toString(),
        'BleConnectionFailure(category: unreachable, platform: ios, '
        'rawCode: 6, domain: CBError, description: gone)',
      );
    });
  });

  group('BleConnectionEvent.fromMap', () {
    /// A failed state always carries a parsed failure.
    test('parses a failure for the failed state', () {
      final BleConnectionEvent event =
          BleConnectionEvent.fromMap(<Object?, Object?>{
        'state': 'failed',
        'category': 'timeout',
      });

      expect(event.state, BleConnectionState.failed);
      expect(event.isFailure, isTrue);
      expect(event.failure?.category, BleConnectionFailureCategory.timeout);
    });

    /// A disconnect that reports error details is treated as a failure.
    test('parses a failure for a disconnect with error details', () {
      for (final String key in <String>[
        'category',
        'errorCode',
        'errorDomain',
        'errorDescription',
      ]) {
        final Object value = key == 'errorCode' ? 8 : 'timeout';
        final BleConnectionEvent event =
            BleConnectionEvent.fromMap(<Object?, Object?>{
          'state': 'disconnected',
          key: value,
        });

        expect(event.isFailure, isTrue, reason: key);
      }
    });

    /// A clean disconnect has no failure.
    test('omits the failure for a clean disconnect', () {
      final BleConnectionEvent event =
          BleConnectionEvent.fromMap(<Object?, Object?>{
        'state': 'disconnected',
      });

      expect(event.state, BleConnectionState.disconnected);
      expect(event.isFailure, isFalse);
    });

    /// Other states ignore error details.
    test('omits the failure for connected even with error keys', () {
      final BleConnectionEvent event =
          BleConnectionEvent.fromMap(<Object?, Object?>{
        'state': 'connected',
        'errorCode': 1,
      });

      expect(event.failure, isNull);
    });

    /// toString names the state and failure.
    test('toString describes the event', () {
      const BleConnectionEvent event =
          BleConnectionEvent(state: BleConnectionState.connecting);

      expect(
        event.toString(),
        'BleConnectionEvent(state: connecting, failure: null)',
      );
    });
  });

  group('BleConnectionParameters.fromMap', () {
    /// All fields are read, and the interval accepts an int or a double.
    test('reads every field', () {
      final BleConnectionParameters parameters =
          BleConnectionParameters.fromMap(<dynamic, dynamic>{
        'txPhy': 2,
        'rxPhy': 3,
        'connectionIntervalMs': 30,
        'slaveLatency': 4,
        'supervisionTimeoutMs': 5000,
      });

      expect(parameters.txPhy, BlePhy.le2m);
      expect(parameters.rxPhy, BlePhy.leCoded);
      expect(parameters.connectionIntervalMs, 30.0);
      expect(parameters.slaveLatency, 4);
      expect(parameters.supervisionTimeoutMs, 5000);
    });

    /// Optional fields may be absent.
    test('leaves optional fields null when absent', () {
      final BleConnectionParameters parameters =
          BleConnectionParameters.fromMap(<dynamic, dynamic>{
        'txPhy': 1,
        'rxPhy': 1,
        'connectionIntervalMs': 7.5,
      });

      expect(parameters.connectionIntervalMs, 7.5);
      expect(parameters.slaveLatency, isNull);
      expect(parameters.supervisionTimeoutMs, isNull);
    });

    /// Without an interval, the value stays null.
    test('leaves the interval null when absent', () {
      final BleConnectionParameters parameters =
          BleConnectionParameters.fromMap(<dynamic, dynamic>{
        'txPhy': 1,
        'rxPhy': 1,
      });

      expect(parameters.connectionIntervalMs, isNull);
    });
  });

  group('BleConnectionPriority.identifier', () {
    /// Identifiers match the native values.
    test('maps each priority to its native value', () {
      expect(BleConnectionPriority.balanced.identifier, 0);
      expect(BleConnectionPriority.high.identifier, 1);
      expect(BleConnectionPriority.lowPower.identifier, 2);
    });
  });

  group('BlePhy', () {
    /// Identifiers match the native values.
    test('maps each PHY to its native value', () {
      expect(BlePhy.le1m.identifier, 1);
      expect(BlePhy.le2m.identifier, 2);
      expect(BlePhy.leCoded.identifier, 3);
    });

    /// Known identifiers round-trip, and unknown ones fall back to 1M.
    test('fromIdentifier round-trips and defaults to le1m', () {
      for (final BlePhy phy in BlePhy.values) {
        expect(BlePhy.fromIdentifier(phy.identifier), phy);
      }
      expect(BlePhy.fromIdentifier(99), BlePhy.le1m);
    });
  });
}
