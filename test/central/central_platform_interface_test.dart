import 'package:flutter_splendid_ble/central/central_method_channel.dart';
import 'package:flutter_splendid_ble/central/central_platform_interface.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_priority.dart';
import 'package:flutter_splendid_ble/central/models/ble_phy.dart';
import 'package:flutter_test/flutter_test.dart';

/// A platform that implements nothing, so every call reaches the interface defaults.
class _EmptyPlatform extends CentralPlatformInterface {}

/// Tests for the default behavior and instance management of [CentralPlatformInterface].
void main() {
  late CentralPlatformInterface originalInstance;

  setUp(() {
    originalInstance = CentralPlatformInterface.instance;
  });

  tearDown(() {
    CentralPlatformInterface.instance = originalInstance;
  });

  /// Characteristic used by the characteristic-related defaults.
  final BleCharacteristic characteristic = BleCharacteristic(
    address: 'A',
    uuid: 'U',
    properties: const [],
    permissions: null,
  );

  group('instance', () {
    /// The method channel implementation is the default.
    test('defaults to CentralMethodChannel', () {
      expect(CentralPlatformInterface.instance, isA<CentralMethodChannel>());
    });

    /// A registered platform is returned by the getter.
    test('can be replaced with an implementation that extends the interface',
        () {
      final _EmptyPlatform platform = _EmptyPlatform();

      CentralPlatformInterface.instance = platform;

      expect(CentralPlatformInterface.instance, same(platform));
    });
  });

  group('default implementations', () {
    /// Every async method must report that it is not implemented.
    test('async methods throw UnimplementedError', () async {
      final _EmptyPlatform platform = _EmptyPlatform();
      final List<Future<Object?> Function()> calls =
          <Future<Object?> Function()>[
        platform.checkBluetoothAdapterStatus,
        platform.emitCurrentBluetoothStatus,
        () => platform.getConnectedDevices(<String>[]),
        platform.requestBluetoothPermissions,
        platform.emitCurrentPermissionStatus,
        platform.startScan,
        platform.stopScan,
        () => platform.connect(deviceAddress: 'A'),
        () => platform.discoverServices('A'),
        () => platform.disconnect('A'),
        () => platform.getCurrentConnectionState('A'),
        () => platform.observeConnectionState(deviceAddress: 'A'),
        () => platform.observeBondState(deviceAddress: 'A'),
        () => platform.writeCharacteristic(
              characteristic: characteristic,
              value: <int>[1],
            ),
        () => platform.readCharacteristic(
              characteristic: characteristic,
              timeout: const Duration(seconds: 1),
            ),
        () => platform.subscribeToCharacteristic(characteristic),
        () => platform.requestPreferredPhy(
              deviceAddress: 'A',
              txPhy: BlePhy.le1m,
              rxPhy: BlePhy.le1m,
            ),
        () => platform.requestConnectionPriority(
              deviceAddress: 'A',
              priority: BleConnectionPriority.high,
            ),
        () => platform.readConnectionParameters(deviceAddress: 'A'),
        () => platform.refreshGattCache(deviceAddress: 'A'),
      ];

      for (final Future<Object?> Function() call in calls) {
        await expectLater(call(), throwsA(isA<UnimplementedError>()));
      }
    });

    /// The synchronous unsubscribe default throws too.
    test('unsubscribeFromCharacteristic throws UnimplementedError', () {
      expect(
        () => _EmptyPlatform().unsubscribeFromCharacteristic(characteristic),
        throwsA(isA<UnimplementedError>()),
      );
    });
  });
}
