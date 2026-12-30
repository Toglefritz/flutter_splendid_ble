import 'package:flutter_splendid_ble/central/models/scan_filter.dart';
import 'package:flutter_splendid_ble/central/models/scan_settings.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the scan filter and scan settings serialization sent to the native layer.
void main() {
  group('ScanFilter.toMap', () {
    /// Every filter field is serialized, and the Dart-only matcher is never sent.
    test('serializes every field', () {
      final ScanFilter filter = ScanFilter(
        deviceName: 'Thing',
        serviceUuids: <String>['180D'],
        manufacturerId: 0x004C,
        manufacturerData: <int, List<int>>{
          0x004C: <int>[1, 2],
        },
        customVendorIdMatcher: (_) => true,
      );

      expect(filter.toMap(), <String, dynamic>{
        'deviceName': 'Thing',
        'serviceUuids': <String>['180D'],
        'manufacturerId': 0x004C,
        'manufacturerData': <int, List<int>>{
          0x004C: <int>[1, 2],
        },
        'customVendorIdMatcher': null,
      });
    });

    /// An empty filter serializes to null fields.
    test('serializes an empty filter', () {
      final Map<String, dynamic> map = ScanFilter().toMap();

      expect(map.values.every((dynamic v) => v == null), isTrue);
    });
  });

  group('ScanSettings.toMap', () {
    /// Every setting is serialized, using the scan mode identifier.
    test('serializes every field', () {
      final ScanSettings settings = ScanSettings(
        scanMode: ScanMode.lowLatency,
        reportDelayMillis: 100,
        allowDuplicates: true,
        legacyMode: false,
      );

      expect(settings.toMap(), <String, dynamic>{
        'scanMode': 2,
        'reportDelayMillis': 100,
        'allowDuplicates': true,
        'legacy': false,
      });
    });

    /// The legacy key is omitted when unset.
    test('omits legacy when null', () {
      final Map<String, dynamic> map = ScanSettings().toMap();

      expect(map.containsKey('legacy'), isFalse);
      expect(map['scanMode'], isNull);
    });

    /// Scan mode identifiers match the Android constants.
    test('ScanMode identifiers', () {
      expect(ScanMode.lowPower.identifier, 0);
      expect(ScanMode.balanced.identifier, 1);
      expect(ScanMode.lowLatency.identifier, 2);
    });
  });
}
