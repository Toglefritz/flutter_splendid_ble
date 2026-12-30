import 'package:flutter_splendid_ble/flutter_splendid_ble.dart';
import 'package:flutter_test/flutter_test.dart';

/// Verifies that the public library exports every type that appears in the public API.
///
/// The test only compiles when each referenced type is reachable through the single public import, so a missing
/// export fails the build instead of surprising package consumers.
void main() {
  /// Referencing each type through the public library proves it is exported.
  test('public library exports the types used by its API', () {
    final List<Type> types = <Type>[
      SplendidBleCentral,
      BleConnectionParameters,
      ManufacturerData,
      BluetoothScanException,
      BluetoothPermissionException,
      BluetoothConnectionException,
      BluetoothReadException,
      BluetoothWriteException,
      BluetoothSubscriptionException,
      GattCacheException,
      ServiceDiscoveryException,
      BleDevice,
      ScanFilter,
      ScanSettings,
    ];

    expect(types, everyElement(isA<Type>()));
  });
}
