import 'dart:async';
import 'dart:convert';

import 'package:flutter_splendid_ble/central/central_platform_interface.dart';
import 'package:flutter_splendid_ble/central/fake_central_method_channel.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic_permission.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic_property.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic_value.dart';
import 'package:flutter_splendid_ble/central/models/ble_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for characteristic properties, permissions, values, characteristics, and services.
void main() {
  group('BleCharacteristicProperty', () {
    /// Bit values match the Android GATT property constants.
    test('exposes the GATT bit value for each property', () {
      expect(BleCharacteristicProperty.broadcast.value, 0x01);
      expect(BleCharacteristicProperty.read.value, 0x02);
      expect(BleCharacteristicProperty.noResponse.value, 0x04);
      expect(BleCharacteristicProperty.write.value, 0x08);
      expect(BleCharacteristicProperty.notify.value, 0x10);
      expect(BleCharacteristicProperty.indicate.value, 0x20);
      expect(BleCharacteristicProperty.signedWrite.value, 0x40);
      expect(BleCharacteristicProperty.props.value, 0x80);
      expect(BleCharacteristicProperty.reliableWrite.value, 0x100);
      expect(BleCharacteristicProperty.writableAuxiliaries.value, 0x200);
    });

    /// A bit mask decodes into every property it contains.
    test('fromInt decodes a bit mask', () {
      expect(
        BleCharacteristicProperty.fromInt(0x02 | 0x10),
        <BleCharacteristicProperty>[
          BleCharacteristicProperty.read,
          BleCharacteristicProperty.notify,
        ],
      );
      expect(BleCharacteristicProperty.fromInt(0), isEmpty);
      expect(
        BleCharacteristicProperty.fromInt(0x3FF),
        BleCharacteristicProperty.values,
      );
    });
  });

  group('BleCharacteristicPermission', () {
    /// Bit values match the Android GATT permission constants.
    test('exposes the GATT bit value for each permission', () {
      expect(BleCharacteristicPermission.read.value, 0x01);
      expect(BleCharacteristicPermission.readEncrypted.value, 0x02);
      expect(BleCharacteristicPermission.readEncryptedMitm.value, 0x04);
      expect(BleCharacteristicPermission.write.value, 0x10);
      expect(BleCharacteristicPermission.writeEncrypted.value, 0x20);
      expect(BleCharacteristicPermission.writeEncryptedMitm.value, 0x40);
      expect(BleCharacteristicPermission.writeSigned.value, 0x80);
      expect(BleCharacteristicPermission.writeSignedMitm.value, 0x100);
    });

    /// A bit mask decodes into every permission it contains.
    test('fromInt decodes a bit mask', () {
      expect(
        BleCharacteristicPermission.fromInt(0x01 | 0x10),
        <BleCharacteristicPermission>[
          BleCharacteristicPermission.read,
          BleCharacteristicPermission.write,
        ],
      );
      expect(BleCharacteristicPermission.fromInt(0), isEmpty);
    });
  });

  group('BleCharacteristicValue', () {
    /// A well-formed payload is parsed and its text is decodable.
    test('fromMap parses a payload', () {
      final BleCharacteristicValue value =
          BleCharacteristicValue.fromMap(<dynamic, dynamic>{
        'characteristicUuid': 'U',
        'deviceAddress': 'A',
        'value': <dynamic>[104, 105],
      });

      expect(value.characteristicUuid, 'U');
      expect(value.deviceAddress, 'A');
      expect(value.value, <int>[104, 105]);
      expect(value.valueString, 'hi');
    });

    /// A malformed payload is reported as a FormatException naming the map.
    test('fromMap throws FormatException for a malformed payload', () {
      expect(
        () => BleCharacteristicValue.fromMap(<dynamic, dynamic>{'value': 1}),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('BleCharacteristic', () {
    late CentralPlatformInterface originalPlatform;
    late FakeCentralMethodChannel fake;

    setUp(() {
      originalPlatform = CentralPlatformInterface.instance;
      fake = FakeCentralMethodChannel();
      CentralPlatformInterface.instance = fake;
    });

    tearDown(() {
      CentralPlatformInterface.instance = originalPlatform;
    });

    /// Creates a characteristic with the given identity.
    BleCharacteristic make({List<BleCharacteristicPermission>? permissions}) {
      return BleCharacteristic(
        address: 'AA:BB',
        uuid: 'U1',
        properties: <BleCharacteristicProperty>[BleCharacteristicProperty.read],
        permissions: permissions,
      );
    }

    /// Properties and permissions are decoded from bit masks.
    test('fromMap decodes properties and permissions', () {
      final BleCharacteristic characteristic =
          BleCharacteristic.fromMap(<String, dynamic>{
        'address': 'AA:BB',
        'uuid': 'U1',
        'properties': 0x02 | 0x08,
        'permissions': 0x01,
      });

      expect(characteristic.address, 'AA:BB');
      expect(characteristic.uuid, 'U1');
      expect(characteristic.properties, <BleCharacteristicProperty>[
        BleCharacteristicProperty.read,
        BleCharacteristicProperty.write,
      ]);
      expect(characteristic.permissions, <BleCharacteristicPermission>[
        BleCharacteristicPermission.read,
      ]);
    });

    /// Platform maps arrive keyed by Object?, not String.
    test('fromMap accepts a map decoded by the platform channel', () {
      final Map<Object?, Object?> raw = <Object?, Object?>{
        'address': 'AA:BB',
        'uuid': 'U1',
        'properties': 2,
      };

      final BleCharacteristic characteristic = BleCharacteristic.fromMap(raw);

      expect(characteristic.uuid, 'U1');
      expect(characteristic.permissions, isNull);
    });

    /// Missing permissions (iOS) stay null.
    test('fromMap leaves permissions null when absent', () {
      final BleCharacteristic characteristic =
          BleCharacteristic.fromMap(<String, dynamic>{
        'address': 'A',
        'uuid': 'U',
        'properties': 2,
      });

      expect(characteristic.permissions, isNull);
    });

    /// readValue returns text by default conversion for String.
    test('readValue<String> decodes UTF-8', () async {
      fake.setMockReadValue('U1', utf8.encode('hello'));

      expect(await make().readValue<String>(), 'hello');
    });

    /// readValue<List<int>> returns raw bytes.
    test('readValue<List<int>> returns bytes', () async {
      fake.setMockReadValue('U1', <int>[1, 2, 3]);

      expect(await make().readValue<List<int>>(), <int>[1, 2, 3]);
    });

    /// readValue<BleCharacteristicValue> returns the full value object.
    test('readValue<BleCharacteristicValue> returns the value object',
        () async {
      fake.setMockReadValue('U1', <int>[9]);

      final BleCharacteristicValue value =
          await make().readValue<BleCharacteristicValue>();

      expect(value.value, <int>[9]);
      expect(value.deviceAddress, 'AA:BB');
    });

    /// Other types are rejected.
    test('readValue throws ArgumentError for unsupported types', () async {
      await expectLater(make().readValue<int>(), throwsArgumentError);
    });

    /// Write methods delegate to the platform without error.
    test('writeValue and writeBytes complete', () async {
      await make().writeValue(value: 'abc', writeType: 1);
      await make().writeBytes(bytes: <int>[1, 2]);
    });

    /// Subscribing delivers values; unsubscribing closes the stream.
    test('subscribe returns a stream that unsubscribe closes', () async {
      final Stream<BleCharacteristicValue> stream = await make().subscribe();
      final Completer<void> done = Completer<void>();
      stream.listen((_) {}, onDone: done.complete);

      make().unsubscribe();

      await done.future.timeout(const Duration(seconds: 1));
    });

    /// toString lists properties and permissions, or null permissions.
    test('toString describes the characteristic', () {
      expect(
        make().toString(),
        'BleCharacteristic(uuid: U1, properties: read, permissions: null)',
      );
      expect(
        make(
          permissions: <BleCharacteristicPermission>[
            BleCharacteristicPermission.read,
            BleCharacteristicPermission.write,
          ],
        ).toString(),
        'BleCharacteristic(uuid: U1, properties: read, '
        'permissions: read, write)',
      );
    });
  });

  group('BleService', () {
    /// Characteristics are parsed from nested maps.
    test('fromMap parses nested characteristics', () {
      final BleService service = BleService.fromMap(<String, dynamic>{
        'serviceUuid': 'S',
        'characteristics': <Map<String, dynamic>>[
          <String, dynamic>{'address': 'A', 'uuid': 'U', 'properties': 2},
        ],
      });

      expect(service.serviceUuid, 'S');
      expect(service.characteristics.single.uuid, 'U');
    });

    /// Nested maps decoded by the platform channel are keyed by Object?.
    test('fromMap accepts platform-decoded nested maps', () {
      final BleService service = BleService.fromMap(<Object?, Object?>{
        'serviceUuid': 'S',
        'characteristics': <Object?>[
          <Object?, Object?>{'address': 'A', 'uuid': 'U', 'properties': 2},
        ],
      });

      expect(service.characteristics.single.address, 'A');
    });

    /// toString names the service UUID.
    test('toString describes the service', () {
      final BleService service = BleService(
        serviceUuid: 'S',
        characteristics: <BleCharacteristic>[],
      );

      expect(
        service.toString(),
        'BleService(serviceUuid: S, characteristics: [])',
      );
    });
  });
}
