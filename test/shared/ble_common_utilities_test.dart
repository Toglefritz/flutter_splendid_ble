import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_splendid_ble/shared/ble_common_utilities.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_permission_status.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_status.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the status and permission helpers shared by the central and peripheral channels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Dedicated channel so these tests do not share router state with other suites.
  const MethodChannel channel = MethodChannel('ble_common_utilities_test');

  /// Replies the mock platform gives for each method name.
  late Map<String, Object?> replies;

  setUp(() {
    replies = <String, Object?>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      channel,
      (MethodCall call) async => replies[call.method],
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// Delivers a native-to-Dart callback on [channel].
  Future<void> emit(String method, Object? arguments) {
    return TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (ByteData? _) {},
    );
  }

  group('checkBluetoothAdapterStatus', () {
    /// Known identifiers map to their enum value.
    test('maps known statuses', () async {
      for (final BluetoothStatus status in BluetoothStatus.values) {
        replies['checkBluetoothAdapterStatus'] = status.identifier;

        expect(
          await BleCommonUtilities.checkBluetoothAdapterStatus(channel),
          status,
        );
      }
    });

    /// Unknown identifiers fall back to notAvailable.
    test('maps unknown statuses to notAvailable', () async {
      replies['checkBluetoothAdapterStatus'] = 'weird';

      expect(
        await BleCommonUtilities.checkBluetoothAdapterStatus(channel),
        BluetoothStatus.notAvailable,
      );
    });
  });

  group('emitCurrentBluetoothStatus', () {
    /// Updates are mapped, unknown values fall back, and the native emit is requested.
    test('streams adapter updates', () async {
      final List<String> invoked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        invoked.add(call.method);
        return null;
      });
      final List<BluetoothStatus> received = <BluetoothStatus>[];
      final Stream<BluetoothStatus> stream =
          await BleCommonUtilities.emitCurrentBluetoothStatus(channel);
      final StreamSubscription<BluetoothStatus> subscription =
          stream.listen(received.add);

      await emit('adapterStateUpdated', 'enabled');
      await emit('adapterStateUpdated', 'bogus');
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(received, <BluetoothStatus>[
        BluetoothStatus.enabled,
        BluetoothStatus.notAvailable,
      ]);
      expect(invoked, contains('emitCurrentBluetoothStatus'));
    });
  });

  group('requestBluetoothPermissions', () {
    /// Known identifiers map to their enum value.
    test('maps known statuses', () async {
      for (final BluetoothPermissionStatus status
          in BluetoothPermissionStatus.values) {
        replies['requestBluetoothPermissions'] = status.identifier;

        expect(
          await BleCommonUtilities.requestBluetoothPermissions(channel),
          status,
        );
      }
    });

    /// Unknown identifiers fall back to unknown.
    test('maps unknown statuses to unknown', () async {
      replies['requestBluetoothPermissions'] = 'weird';

      expect(
        await BleCommonUtilities.requestBluetoothPermissions(channel),
        BluetoothPermissionStatus.unknown,
      );
    });
  });

  group('emitCurrentPermissionStatus', () {
    /// An unrecognized native value must not break the stream with a StateError.
    test('maps unknown values to unknown instead of erroring', () async {
      final List<BluetoothPermissionStatus> received =
          <BluetoothPermissionStatus>[];
      final List<Object> errors = <Object>[];
      final Stream<BluetoothPermissionStatus> stream =
          await BleCommonUtilities.emitCurrentPermissionStatus(channel);
      final StreamSubscription<BluetoothPermissionStatus> subscription =
          stream.listen(received.add, onError: errors.add);

      await emit('permissionStatusUpdated', 'granted');
      await emit('permissionStatusUpdated', 'limited');
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(errors, isEmpty);
      expect(received, <BluetoothPermissionStatus>[
        BluetoothPermissionStatus.granted,
        BluetoothPermissionStatus.unknown,
      ]);
    });
  });
}
