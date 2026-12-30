import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_connection_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_permission_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_read_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_scan_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_subscription_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_write_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/gatt_cache_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/service_discovery_exception.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests that each plugin exception keeps its message and names itself in toString.
void main() {
  /// Pairs each exception instance with its expected type name.
  final Map<String, Exception> exceptions = <String, Exception>{
    'BluetoothConnectionException': BluetoothConnectionException('boom'),
    'BluetoothPermissionException': BluetoothPermissionException('boom'),
    'BluetoothReadException': BluetoothReadException('boom'),
    'BluetoothScanException': BluetoothScanException('boom'),
    'BluetoothSubscriptionException': BluetoothSubscriptionException('boom'),
    'BluetoothWriteException': BluetoothWriteException('boom'),
    'GattCacheException': GattCacheException('boom'),
    'ServiceDiscoveryException': ServiceDiscoveryException('boom'),
  };

  /// toString is "<TypeName>: <message>" for every exception.
  test('toString includes the type name and message', () {
    exceptions.forEach((String name, Exception exception) {
      expect(exception.toString(), '$name: boom');
    });
  });

  /// The message field is exposed.
  test('message is preserved', () {
    expect(BluetoothConnectionException('m').message, 'm');
    expect(BluetoothPermissionException('m').message, 'm');
    expect(BluetoothReadException('m').message, 'm');
    expect(BluetoothScanException('m').message, 'm');
    expect(BluetoothSubscriptionException('m').message, 'm');
    expect(BluetoothWriteException('m').message, 'm');
    expect(GattCacheException('m').message, 'm');
    expect(ServiceDiscoveryException('m').message, 'm');
  });
}
