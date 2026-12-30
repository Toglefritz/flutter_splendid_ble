import 'package:flutter_splendid_ble/central/extensions/scan_filter_list_extensions.dart';
import 'package:flutter_splendid_ble/central/models/scan_filter.dart';
import 'package:flutter_splendid_ble/shared/models/ble_device.dart';
import 'package:flutter_splendid_ble/shared/models/manufacturer_data.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the Dart-side scan filter matching in [ScanFilterListExtensions].
void main() {
  /// Builds a device with overridable attributes.
  BleDevice device({
    String? name = 'Thing',
    String address = '11:22:33:44:55:66',
    List<String> services = const <String>['180D'],
    ManufacturerData? manufacturerData,
  }) {
    return BleDevice(
      name: name,
      address: address,
      advertisedServiceUuids: services,
      rssi: -50,
      manufacturerData: manufacturerData,
    );
  }

  /// Manufacturer data for company id 0x004C (little endian bytes 4C 00).
  ManufacturerData apple([List<int> payload = const <int>[1, 2]]) {
    return ManufacturerData(
      manufacturerId: <int>[0x4C, 0x00],
      payload: payload,
    );
  }

  group('no filters', () {
    /// A null or empty filter list accepts every device.
    test('null and empty lists match everything', () {
      const List<ScanFilter>? none = null;

      expect(none.deviceMatchesFilters(device()), isTrue);
      expect(<ScanFilter>[].deviceMatchesFilters(device()), isTrue);
    });

    /// A filter with no criteria accepts every device.
    test('an empty filter matches everything', () {
      expect(<ScanFilter>[ScanFilter()].deviceMatchesFilters(device()), isTrue);
    });
  });

  group('device name', () {
    /// Names must match exactly.
    test('matches equal names only', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(deviceName: 'Thing'),
      ];

      expect(filters.deviceMatchesFilters(device()), isTrue);
      expect(filters.deviceMatchesFilters(device(name: 'Other')), isFalse);
      expect(filters.deviceMatchesFilters(device(name: null)), isFalse);
    });
  });

  group('service UUIDs', () {
    /// Any overlapping UUID matches, ignoring case.
    test('matches any overlapping UUID case-insensitively', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(serviceUuids: <String>['abcd', '180d']),
      ];

      expect(filters.deviceMatchesFilters(device()), isTrue);
      expect(
        filters.deviceMatchesFilters(
          device(services: <String>['0000']),
        ),
        isFalse,
      );
      expect(
        filters.deviceMatchesFilters(device(services: <String>[])),
        isFalse,
      );
    });
  });

  group('manufacturer id', () {
    /// The id is read little endian from the first two bytes.
    test('matches the advertised manufacturer id', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(manufacturerId: 0x004C),
      ];

      expect(
        filters.deviceMatchesFilters(device(manufacturerData: apple())),
        isTrue,
      );
      expect(
        filters.deviceMatchesFilters(
          device(
            manufacturerData: ManufacturerData(
              manufacturerId: <int>[0x06, 0x00],
              payload: <int>[],
            ),
          ),
        ),
        isFalse,
      );
    });

    /// The low 16 bits of the MAC prefix are also compared.
    test('matches the MAC address prefix', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(manufacturerId: 0x2233),
      ];

      expect(filters.deviceMatchesFilters(device()), isTrue);
      expect(
        filters.deviceMatchesFilters(device(address: 'ZZ:ZZ:ZZ:ZZ:ZZ:ZZ')),
        isFalse,
      );
      expect(filters.deviceMatchesFilters(device(address: 'AB')), isFalse);
    });

    /// A custom matcher can accept devices the built-in rules reject.
    test('falls back to the custom vendor matcher', () {
      final List<ScanFilter> accepting = <ScanFilter>[
        ScanFilter(
          manufacturerId: 0x9999,
          customVendorIdMatcher: (BleDevice d) => d.name == 'Thing',
        ),
      ];
      final List<ScanFilter> rejecting = <ScanFilter>[
        ScanFilter(
          manufacturerId: 0x9999,
          customVendorIdMatcher: (BleDevice d) => false,
        ),
      ];

      expect(accepting.deviceMatchesFilters(device()), isTrue);
      expect(rejecting.deviceMatchesFilters(device()), isFalse);
    });

    /// Empty manufacturer data must not crash the matcher.
    test('tolerates manufacturer data without an id', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(manufacturerId: 0x9999),
      ];

      expect(
        filters.deviceMatchesFilters(
          device(
            manufacturerData: ManufacturerData(
              manufacturerId: <int>[],
              payload: <int>[],
            ),
          ),
        ),
        isFalse,
      );
    });
  });

  group('manufacturer data', () {
    /// Id and payload must both match exactly.
    test('matches an exact id and payload', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(
          manufacturerData: <int, List<int>>{
            0x004C: <int>[1, 2],
          },
        ),
      ];

      expect(
        filters.deviceMatchesFilters(device(manufacturerData: apple())),
        isTrue,
      );
      expect(
        filters.deviceMatchesFilters(
          device(manufacturerData: apple(<int>[1, 3])),
        ),
        isFalse,
      );
      expect(
        filters.deviceMatchesFilters(
          device(manufacturerData: apple(<int>[1])),
        ),
        isFalse,
      );
    });

    /// A filter that wants more than one company never matches a single-company advertisement.
    test('requires the same set of company ids', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(
          manufacturerData: <int, List<int>>{
            0x004C: <int>[1, 2],
            0x0006: <int>[],
          },
        ),
      ];

      expect(
        filters.deviceMatchesFilters(device(manufacturerData: apple())),
        isFalse,
      );
    });

    /// A device without manufacturer data cannot satisfy a data filter.
    test('rejects devices with no manufacturer data', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(
          manufacturerData: <int, List<int>>{
            0x004C: <int>[1],
          },
        ),
      ];

      expect(filters.deviceMatchesFilters(device()), isFalse);
    });

    /// An empty data filter acts as no constraint.
    test('an empty data filter matches', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(manufacturerData: <int, List<int>>{}),
      ];

      expect(filters.deviceMatchesFilters(device()), isTrue);
    });

    /// An empty data filter must not reject devices that do advertise data.
    test('an empty data filter matches devices with manufacturer data', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(manufacturerData: <int, List<int>>{}),
      ];

      expect(
        filters.deviceMatchesFilters(device(manufacturerData: apple())),
        isTrue,
      );
    });

    /// Empty manufacturer data must not crash the data comparison.
    test('tolerates manufacturer data without an id', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(
          manufacturerData: <int, List<int>>{
            0x004C: <int>[1],
          },
        ),
      ];

      expect(
        filters.deviceMatchesFilters(
          device(
            manufacturerData: ManufacturerData(
              manufacturerId: <int>[],
              payload: <int>[],
            ),
          ),
        ),
        isFalse,
      );
    });
  });

  group('multiple filters', () {
    /// Filters combine with OR, and criteria within a filter combine with AND.
    test('matches when any one filter matches fully', () {
      final List<ScanFilter> filters = <ScanFilter>[
        ScanFilter(deviceName: 'Nope'),
        ScanFilter(deviceName: 'Thing', serviceUuids: <String>['180D']),
      ];

      expect(filters.deviceMatchesFilters(device()), isTrue);
      expect(
        filters.deviceMatchesFilters(device(services: <String>['0000'])),
        isFalse,
      );
    });
  });
}
