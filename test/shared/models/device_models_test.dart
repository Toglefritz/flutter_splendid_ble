import 'package:flutter_splendid_ble/central/models/connected_ble_device.dart';
import 'package:flutter_splendid_ble/shared/models/ble_device.dart';
import 'package:flutter_splendid_ble/shared/models/manufacturer_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for manufacturer data parsing, scanned devices, and connected devices.
void main() {
  group('ManufacturerData.fromString', () {
    /// The first two bytes are the id and the rest is the payload.
    test('splits id and payload', () {
      final ManufacturerData data = ManufacturerData.fromString('4c000215ab');

      expect(data.manufacturerId, <int>[0x4c, 0x00]);
      expect(data.payload, <int>[0x02, 0x15, 0xab]);
      expect(data.completeData, <int>[0x4c, 0x00, 0x02, 0x15, 0xab]);
    });

    /// An empty string yields empty data.
    test('returns empty data for an empty string', () {
      final ManufacturerData data = ManufacturerData.fromString('');

      expect(data.manufacturerId, isEmpty);
      expect(data.payload, isEmpty);
    });

    /// Data shorter than two bytes becomes an id with no payload.
    test('handles data shorter than an id', () {
      final ManufacturerData data = ManufacturerData.fromString('4c');

      expect(data.manufacturerId, <int>[0x4c]);
      expect(data.payload, isEmpty);
    });

    /// A trailing half byte is ignored.
    test('ignores a trailing odd nibble', () {
      final ManufacturerData data = ManufacturerData.fromString('4c0001f');

      expect(data.completeData, <int>[0x4c, 0x00, 0x01]);
    });

    /// Non-hex input fails loudly.
    test('throws FormatException for non-hex input', () {
      expect(
        () => ManufacturerData.fromString('zzzz'),
        throwsA(isA<FormatException>()),
      );
    });

    /// toFormattedString shows the id in brackets and the payload in spaced uppercase hex.
    test('toFormattedString formats id and payload', () {
      final ManufacturerData data = ManufacturerData.fromString('4c000215ab');

      expect(data.toFormattedString(), '<4C00> 02 15 AB');
    });

    /// An empty payload leaves just the id.
    test('toFormattedString handles an empty payload', () {
      expect(
        ManufacturerData.fromString('4c00').toFormattedString(),
        '<4C00> ',
      );
    });

    /// toString renders the raw bytes as characters.
    test('toString renders bytes as characters', () {
      final ManufacturerData data = ManufacturerData(
        manufacturerId: <int>[72],
        payload: <int>[105],
      );

      expect(data.toString(), 'Hi');
    });
  });

  group('BleDevice.fromMap', () {
    /// All fields are parsed, including manufacturer data.
    test('parses every field', () {
      final BleDevice device = BleDevice.fromMap(<dynamic, dynamic>{
        'name': 'Thing',
        'address': 'AA:BB',
        'advertisedServiceUuids': <dynamic>['180D', '180F'],
        'rssi': -60,
        'manufacturerData': '4c0001',
      });

      expect(device.name, 'Thing');
      expect(device.address, 'AA:BB');
      expect(device.advertisedServiceUuids, <String>['180D', '180F']);
      expect(device.rssi, -60);
      expect(device.manufacturerData?.payload, <int>[1]);
    });

    /// Missing optional fields use defaults.
    test('defaults optional fields', () {
      final BleDevice device = BleDevice.fromMap(<dynamic, dynamic>{
        'address': 'AA:BB',
        'rssi': -1,
      });

      expect(device.name, isNull);
      expect(device.advertisedServiceUuids, isEmpty);
      expect(device.manufacturerData, isNull);
    });

    /// An empty manufacturer data string is treated as absent.
    test('treats empty manufacturer data as null', () {
      final BleDevice device = BleDevice.fromMap(<dynamic, dynamic>{
        'address': 'AA:BB',
        'rssi': -1,
        'manufacturerData': '',
      });

      expect(device.manufacturerData, isNull);
    });
  });

  group('ConnectedBleDevice', () {
    /// The constructor fills in the values connected devices do not report.
    test('constructor defaults rssi and manufacturer data', () {
      final ConnectedBleDevice device = ConnectedBleDevice(
        name: 'Thing',
        address: 'AA:BB',
        advertisedServiceUuids: <String>['180D'],
      );

      expect(device.rssi, 0);
      expect(device.manufacturerData, isNull);
    });

    /// A channel-decoded map holds a List<Object?>, not a List<String>.
    test('fromMap accepts a platform-decoded service list', () {
      final ConnectedBleDevice device =
          ConnectedBleDevice.fromMap(<dynamic, dynamic>{
        'name': 'Thing',
        'identifier': 'AA:BB',
        'advertisedServiceUuids': <Object?>['180D'],
      });

      expect(device.name, 'Thing');
      expect(device.address, 'AA:BB');
      expect(device.advertisedServiceUuids, <String>['180D']);
    });
  });
}
