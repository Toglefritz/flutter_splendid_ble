import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_splendid_ble/central/central_method_channel.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_failure_category.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic_value.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_parameters.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_priority.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_phy.dart';
import 'package:flutter_splendid_ble/central/models/ble_service.dart';
import 'package:flutter_splendid_ble/central/models/connected_ble_device.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_connection_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_permission_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_read_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_scan_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_subscription_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/bluetooth_write_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/gatt_cache_exception.dart';
import 'package:flutter_splendid_ble/central/models/exceptions/service_discovery_exception.dart';
import 'package:flutter_splendid_ble/central/models/scan_filter.dart';
import 'package:flutter_splendid_ble/central/models/scan_settings.dart';
import 'package:flutter_splendid_ble/shared/models/ble_device.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for the request and callback handling of [CentralMethodChannel] that the focused regression suites do not
/// reach: argument encoding, success results, typed exceptions for native errors, and callback parsing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The channel shared with the native layer.
  const MethodChannel channel = MethodChannel('flutter_splendid_ble_central');

  late CentralMethodChannel platform;

  /// Every call the mock native layer received, in order.
  late List<MethodCall> received;

  /// Optional per-method responses. A response may return a value or throw.
  late Map<String, Object? Function(MethodCall call)> responders;

  setUp(() {
    platform = CentralMethodChannel();
    received = <MethodCall>[];
    responders = <String, Object? Function(MethodCall call)>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      received.add(call);
      return responders[call.method]?.call(call);
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// Makes the native method [method] fail with [message].
  void fail(String method, String message) {
    responders[method] = (MethodCall call) =>
        throw PlatformException(code: 'ERR', message: message);
  }

  /// Delivers a native-to-Dart callback.
  Future<void> emit(String method, Object? arguments) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(MethodCall(method, arguments)),
      (ByteData? _) {},
    );
    await Future<void>.delayed(Duration.zero);
  }

  /// Builds a characteristic on device `A`.
  BleCharacteristic characteristic([String uuid = 'U']) {
    return BleCharacteristic(
      address: 'A',
      uuid: uuid,
      properties: const [],
      permissions: null,
    );
  }

  /// Builds a native scan-result payload.
  Map<String, Object?> scanPayload(String address, {String name = 'Thing'}) {
    return <String, Object?>{
      'name': name,
      'address': address,
      'rssi': -50,
      'advertisedServiceUuids': <String>['180D'],
    };
  }

  group('getConnectedDevices', () {
    /// The service UUIDs are sent and each result is parsed.
    test('sends UUIDs and parses devices', () async {
      responders['getConnectedDevices'] = (MethodCall call) => <Object?>[
            <String, Object?>{
              'name': 'Thing',
              'identifier': 'AA',
              'advertisedServiceUuids': <String>['180D'],
            },
          ];

      final List<ConnectedBleDevice> devices =
          await platform.getConnectedDevices(<String>['180D']);

      expect(received.single.arguments, <String, Object?>{
        'serviceUUIDs': <String>['180D'],
      });
      expect(devices.single.address, 'AA');
      expect(devices.single.advertisedServiceUuids, <String>['180D']);
    });

    /// Native failures surface with the native message.
    test('wraps platform errors', () async {
      fail('getConnectedDevices', 'nope');

      await expectLater(
        platform.getConnectedDevices(<String>[]),
        throwsA(
          isA<Exception>().having(
            (Exception e) => e.toString(),
            'text',
            contains('Failed to get connected devices: nope'),
          ),
        ),
      );
    });
  });

  group('startScan', () {
    /// Filters and settings are serialized into the start call.
    test('sends filters and settings', () async {
      await platform.startScan(
        filters: <ScanFilter>[ScanFilter(deviceName: 'Thing')],
        settings: ScanSettings(scanMode: ScanMode.lowLatency),
      );

      final Map<Object?, Object?> arguments =
          received.single.arguments as Map<Object?, Object?>;
      expect(
        (arguments['filters']! as List<Object?>).single,
        containsPair('deviceName', 'Thing'),
      );
      expect((arguments['settings']! as Map<Object?, Object?>)['scanMode'], 2);
    });

    /// Without filters or settings, both arguments are null.
    test('sends null filters and settings by default', () async {
      await platform.startScan();

      expect(received.single.arguments, <String, Object?>{
        'filters': null,
        'settings': null,
      });
    });

    /// Results arrive as maps or JSON strings, and Dart-side filters apply.
    test('parses map and JSON payloads and applies filters', () async {
      final List<BleDevice> devices = <BleDevice>[];
      final Stream<BleDevice> stream = await platform.startScan(
        filters: <ScanFilter>[ScanFilter(deviceName: 'Keep')],
      );
      final StreamSubscription<BleDevice> subscription =
          stream.listen(devices.add);

      await emit('bleDeviceScanned', scanPayload('1', name: 'Keep'));
      await emit(
        'bleDeviceScanned',
        jsonEncode(scanPayload('2', name: 'Keep')),
      );
      await emit('bleDeviceScanned', scanPayload('3', name: 'Drop'));
      await subscription.cancel();

      expect(devices.map((BleDevice d) => d.address), <String>['1', '2']);
    });

    /// A malformed result is reported as an error and the stream keeps working.
    test('reports malformed results as FormatException', () async {
      final List<Object> errors = <Object>[];
      final List<BleDevice> devices = <BleDevice>[];
      final Stream<BleDevice> stream = await platform.startScan();
      final StreamSubscription<BleDevice> subscription =
          stream.listen(devices.add, onError: errors.add);

      await emit('bleDeviceScanned', 42);
      await emit('bleDeviceScanned', scanPayload('1'));
      await subscription.cancel();

      expect(errors.single, isA<FormatException>());
      expect(devices, hasLength(1));
    });

    /// A native error callback reaches the scan stream.
    test('forwards native error callbacks', () async {
      final List<Object> errors = <Object>[];
      final Stream<BleDevice> stream = await platform.startScan();
      final StreamSubscription<BleDevice> subscription =
          stream.listen((_) {}, onError: errors.add);

      await emit('error', 'scan blew up');
      await subscription.cancel();

      expect(errors.single.toString(), contains('scan blew up'));
    });

    /// A permission-related native failure becomes a permission exception.
    test('throws BluetoothPermissionException for permission errors', () async {
      fail('startScan', 'missing permissions');

      await expectLater(
        platform.startScan(),
        throwsA(isA<BluetoothPermissionException>()),
      );
    });
  });

  group('stopScan', () {
    /// A successful stop invokes the native method.
    test('invokes stopScan', () async {
      await platform.stopScan();

      expect(received.single.method, 'stopScan');
    });

    /// Permission failures become permission exceptions.
    test('throws BluetoothPermissionException for permission errors', () async {
      fail('stopScan', 'no permissions');

      await expectLater(
        platform.stopScan(),
        throwsA(isA<BluetoothPermissionException>()),
      );
    });

    /// Other failures become scan exceptions.
    test('throws BluetoothScanException otherwise', () async {
      fail('stopScan', 'boom');

      await expectLater(
        platform.stopScan(),
        throwsA(isA<BluetoothScanException>()),
      );
    });
  });

  group('connect and observeConnectionState', () {
    /// The address is sent, and map payloads become events.
    test('delivers connection events for the device', () async {
      final List<BleConnectionEvent> events = <BleConnectionEvent>[];
      final Stream<BleConnectionEvent> stream =
          await platform.connect(deviceAddress: 'C1');
      final StreamSubscription<BleConnectionEvent> subscription =
          stream.listen(events.add);

      await emit('bleConnectionState_C1', <String, Object?>{
        'state': 'connected',
      });
      await emit('bleConnectionState_OTHER', <String, Object?>{
        'state': 'failed',
      });
      await subscription.cancel();

      expect(received.single.arguments, <String, Object?>{'address': 'C1'});
      expect(
        events.map((BleConnectionEvent e) => e.state),
        <BleConnectionState>[BleConnectionState.connected],
      );
    });

    /// An unexpected payload shape yields an unknown event instead of throwing.
    test('maps a non-map payload to the unknown state', () async {
      final List<BleConnectionEvent> events = <BleConnectionEvent>[];
      final Stream<BleConnectionEvent> stream =
          await platform.observeConnectionState(deviceAddress: 'C2');
      final StreamSubscription<BleConnectionEvent> subscription =
          stream.listen(events.add);

      await emit('bleConnectionState_C2', 'connected');
      await subscription.cancel();

      expect(events.single.state, BleConnectionState.unknown);
      expect(received, isEmpty, reason: 'observe must not call native connect');
    });

    /// A native error callback becomes a connection exception on the stream.
    test('reports native errors as BluetoothConnectionException', () async {
      final List<Object> errors = <Object>[];
      final Stream<BleConnectionEvent> stream =
          await platform.connect(deviceAddress: 'C3');
      final StreamSubscription<BleConnectionEvent> subscription =
          stream.listen((_) {}, onError: errors.add);

      await emit('error', 'link lost');
      await subscription.cancel();

      expect(errors.single, isA<BluetoothConnectionException>());
    });
  });

  group('disconnect', () {
    /// The address is sent to the native layer.
    test('sends the address', () async {
      await platform.disconnect('D1');

      expect(received.single.method, 'disconnect');
      expect(received.single.arguments, <String, Object?>{'address': 'D1'});
    });
  });

  group('getCurrentConnectionState', () {
    /// Known and unknown identifiers resolve to enum values.
    test('parses the reported state', () async {
      responders['getCurrentConnectionState'] =
          (MethodCall call) => 'connected';
      expect(
        await platform.getCurrentConnectionState('A'),
        BleConnectionState.connected,
      );

      responders['getCurrentConnectionState'] = (MethodCall call) => 'weird';
      expect(
        await platform.getCurrentConnectionState('A'),
        BleConnectionState.unknown,
      );
    });

    /// Permission failures become permission exceptions.
    test('throws BluetoothPermissionException for permission errors', () async {
      fail('getCurrentConnectionState', 'needs permissions');

      await expectLater(
        platform.getCurrentConnectionState('A'),
        throwsA(isA<BluetoothPermissionException>()),
      );
    });

    /// Other failures become connection exceptions.
    test('throws BluetoothConnectionException otherwise', () async {
      fail('getCurrentConnectionState', 'boom');

      await expectLater(
        platform.getCurrentConnectionState('A'),
        throwsA(isA<BluetoothConnectionException>()),
      );
    });
  });

  group('observeBondState', () {
    /// The native observer is registered, then events for the device arrive.
    test('registers the observer and delivers bond events', () async {
      final List<BleBondEvent> events = <BleBondEvent>[];
      final Stream<BleBondEvent> stream =
          await platform.observeBondState(deviceAddress: 'B1');
      final StreamSubscription<BleBondEvent> subscription =
          stream.listen(events.add, onError: (Object _) {});

      await emit('bleBondState_B1', <String, Object?>{'state': 'bonded'});
      await emit('bleBondState_B1', <String, Object?>{
        'state': 'failed',
        'category': 'removed',
      });
      await emit('bleBondState_B1', 'garbage');
      await subscription.cancel();

      expect(received.single.method, 'observeBondState');
      expect(events.map((BleBondEvent e) => e.state), <BleBondState>[
        BleBondState.bonded,
        BleBondState.failed,
        BleBondState.unknown,
      ]);
      expect(events[1].failure?.category, BleBondFailureCategory.removed);
    });

    /// A native error callback becomes a connection exception.
    test('reports native errors as BluetoothConnectionException', () async {
      final List<Object> errors = <Object>[];
      final Stream<BleBondEvent> stream =
          await platform.observeBondState(deviceAddress: 'B2');
      final StreamSubscription<BleBondEvent> subscription =
          stream.listen((_) {}, onError: errors.add);

      await emit('error', 'bond error');
      await subscription.cancel();

      expect(errors.single, isA<BluetoothConnectionException>());
    });
  });

  group('discoverServices', () {
    /// Services and characteristics are parsed, and malformed entries are skipped.
    test('parses services and skips entries that are not lists', () async {
      final List<List<BleService>> results = <List<BleService>>[];
      final Stream<List<BleService>> stream =
          await platform.discoverServices('S1');
      final StreamSubscription<List<BleService>> subscription =
          stream.listen(results.add);

      await emit('bleServicesDiscovered_S1', <String, Object?>{
        'SVC': <Object?>[
          <String, Object?>{'address': 'S1', 'uuid': 'U', 'properties': 2},
        ],
        'BAD': 'not a list',
      });
      await subscription.cancel();

      expect(results.single, hasLength(1));
      expect(results.single.single.serviceUuid, 'SVC');
      expect(results.single.single.characteristics.single.uuid, 'U');
    });

    /// A malformed characteristic is reported as a FormatException.
    test('reports malformed characteristics as FormatException', () async {
      final List<Object> errors = <Object>[];
      final Stream<List<BleService>> stream =
          await platform.discoverServices('S2');
      final StreamSubscription<List<BleService>> subscription =
          stream.listen((_) {}, onError: errors.add);

      await emit('bleServicesDiscovered_S2', <String, Object?>{
        'SVC': <Object?>[
          <String, Object?>{'uuid': 'U'},
        ],
      });
      await subscription.cancel();

      expect(errors.single, isA<FormatException>());
    });

    /// A native error callback becomes a service discovery exception.
    test('reports native errors as ServiceDiscoveryException', () async {
      final List<Object> errors = <Object>[];
      final Stream<List<BleService>> stream =
          await platform.discoverServices('S3');
      final StreamSubscription<List<BleService>> subscription =
          stream.listen((_) {}, onError: errors.add);

      await emit('error', 'discovery failed');
      await subscription.cancel();

      expect(errors.single, isA<ServiceDiscoveryException>());
    });
  });

  group('writeCharacteristic', () {
    /// The write is encoded with bytes and an optional write type.
    test('sends bytes and the write type', () async {
      await platform.writeCharacteristic(
        characteristic: characteristic(),
        value: <int>[1, 2],
        writeType: 2,
      );
      await platform.writeCharacteristic(
        characteristic: characteristic(),
        value: <int>[3],
      );

      final Map<Object?, Object?> first =
          received.first.arguments as Map<Object?, Object?>;
      final Map<Object?, Object?> second =
          received.last.arguments as Map<Object?, Object?>;
      expect(first['value'], Uint8List.fromList(<int>[1, 2]));
      expect(first['writeType'], 2);
      expect(second.containsKey('writeType'), isFalse);
    });

    /// Permission failures become permission exceptions.
    test('throws BluetoothPermissionException for permission errors', () async {
      fail('writeCharacteristic', 'permissions missing');

      await expectLater(
        platform.writeCharacteristic(
          characteristic: characteristic(),
          value: <int>[1],
        ),
        throwsA(isA<BluetoothPermissionException>()),
      );
    });
  });

  group('readCharacteristic', () {
    /// A matching callback completes the read.
    test('completes with the matching response', () async {
      final Future<BleCharacteristicValue> read = platform.readCharacteristic(
        characteristic: characteristic(),
        timeout: const Duration(seconds: 1),
      );
      await Future<void>.delayed(Duration.zero);

      await emit('onCharacteristicRead', <String, Object?>{
        'deviceAddress': 'a',
        'characteristicUuid': 'u',
        'value': <int>[5],
      });

      expect((await read).value, <int>[5]);
    });

    /// A read with no response times out.
    test('throws TimeoutException when no response arrives', () async {
      await expectLater(
        platform.readCharacteristic(
          characteristic: characteristic(),
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(isA<TimeoutException>()),
      );
    });

    /// A callback without a map fails the pending read.
    test('fails with FormatException for a non-map callback', () async {
      final Future<BleCharacteristicValue> read = platform.readCharacteristic(
        characteristic: characteristic(),
        timeout: const Duration(seconds: 1),
      );
      final Future<void> expectation =
          expectLater(read, throwsA(isA<FormatException>()));
      await Future<void>.delayed(Duration.zero);

      await emit('onCharacteristicRead', 'nope');

      await expectation;
    });

    /// A callback that does not identify its characteristic fails the pending read.
    test('fails with FormatException when the callback lacks identity',
        () async {
      final Future<BleCharacteristicValue> read = platform.readCharacteristic(
        characteristic: characteristic(),
        timeout: const Duration(seconds: 1),
      );
      final Future<void> expectation =
          expectLater(read, throwsA(isA<FormatException>()));
      await Future<void>.delayed(Duration.zero);

      await emit('onCharacteristicRead', <String, Object?>{'value': <int>[]});

      await expectation;
    });

    /// Native failures become permission or read exceptions.
    test('maps native failures to typed exceptions', () async {
      fail('readCharacteristic', 'needs permissions');
      await expectLater(
        platform.readCharacteristic(
          characteristic: characteristic(),
          timeout: const Duration(seconds: 1),
        ),
        throwsA(isA<BluetoothPermissionException>()),
      );

      fail('readCharacteristic', 'boom');
      await expectLater(
        platform.readCharacteristic(
          characteristic: characteristic(),
          timeout: const Duration(seconds: 1),
        ),
        throwsA(isA<BluetoothReadException>()),
      );
    });
  });

  group('subscribeToCharacteristic and unsubscribeFromCharacteristic', () {
    /// Values for the characteristic are delivered; others are ignored.
    test('streams values for the subscribed characteristic', () async {
      final List<BleCharacteristicValue> values = <BleCharacteristicValue>[];
      final Stream<BleCharacteristicValue> stream =
          await platform.subscribeToCharacteristic(characteristic('N'));
      final StreamSubscription<BleCharacteristicValue> subscription =
          stream.listen(values.add);

      await emit('onCharacteristicChanged', <String, Object?>{
        'deviceAddress': 'A',
        'characteristicUuid': 'N',
        'value': <int>[1],
      });
      await emit('onCharacteristicChanged', <String, Object?>{
        'deviceAddress': 'A',
        'characteristicUuid': 'OTHER',
        'value': <int>[2],
      });
      await subscription.cancel();

      expect(values.single.value, <int>[1]);
      expect(received.single.method, 'subscribeToCharacteristic');
    });

    /// Subscribe failures become typed exceptions.
    test('maps subscribe failures', () async {
      fail('subscribeToCharacteristic', 'needs permissions');
      await expectLater(
        platform.subscribeToCharacteristic(characteristic()),
        throwsA(isA<BluetoothPermissionException>()),
      );

      fail('subscribeToCharacteristic', 'boom');
      await expectLater(
        platform.subscribeToCharacteristic(characteristic()),
        throwsA(isA<BluetoothSubscriptionException>()),
      );
    });

    /// Unsubscribing invokes the native method.
    test('unsubscribe invokes the native method', () async {
      await platform.unsubscribeFromCharacteristic(characteristic());

      expect(received.single.method, 'unsubscribeFromCharacteristic');
    });

    /// Unsubscribe failures become typed exceptions.
    test('maps unsubscribe failures', () async {
      fail('unsubscribeFromCharacteristic', 'needs permissions');
      await expectLater(
        platform.unsubscribeFromCharacteristic(characteristic()),
        throwsA(isA<BluetoothPermissionException>()),
      );

      fail('unsubscribeFromCharacteristic', 'boom');
      await expectLater(
        platform.unsubscribeFromCharacteristic(characteristic()),
        throwsA(isA<BluetoothSubscriptionException>()),
      );
    });
  });

  group('write failures', () {
    /// Non-permission write failures become write exceptions.
    test('throws BluetoothWriteException otherwise', () async {
      fail('writeCharacteristic', 'boom');

      await expectLater(
        platform.writeCharacteristic(
          characteristic: characteristic(),
          value: <int>[1],
        ),
        throwsA(isA<BluetoothWriteException>()),
      );
    });
  });

  group('link tuning', () {
    /// PHY and priority are sent as native identifiers.
    test('sends PHY and priority identifiers', () async {
      await platform.requestPreferredPhy(
        deviceAddress: 'A',
        txPhy: BlePhy.le2m,
        rxPhy: BlePhy.leCoded,
      );
      await platform.requestConnectionPriority(
        deviceAddress: 'A',
        priority: BleConnectionPriority.lowPower,
      );

      expect(received.first.arguments, <String, Object?>{
        'address': 'A',
        'txPhy': 2,
        'rxPhy': 3,
      });
      expect(received.last.arguments, <String, Object?>{
        'address': 'A',
        'priority': 2,
      });
    });

    /// Native failures become connection exceptions.
    test('maps PHY and priority failures', () async {
      fail('requestPreferredPhy', 'boom');
      fail('requestConnectionPriority', 'boom');

      await expectLater(
        platform.requestPreferredPhy(
          deviceAddress: 'A',
          txPhy: BlePhy.le1m,
          rxPhy: BlePhy.le1m,
        ),
        throwsA(isA<BluetoothConnectionException>()),
      );
      await expectLater(
        platform.requestConnectionPriority(
          deviceAddress: 'A',
          priority: BleConnectionPriority.high,
        ),
        throwsA(isA<BluetoothConnectionException>()),
      );
    });

    /// Connection parameters are parsed, or null when unavailable.
    test('readConnectionParameters parses or returns null', () async {
      expect(
        await platform.readConnectionParameters(deviceAddress: 'A'),
        isNull,
      );

      responders['readConnectionParameters'] = (MethodCall call) =>
          <String, Object?>{'txPhy': 2, 'rxPhy': 1, 'slaveLatency': 3};
      final BleConnectionParameters? parameters =
          await platform.readConnectionParameters(deviceAddress: 'A');

      expect(parameters?.txPhy, BlePhy.le2m);
      expect(parameters?.slaveLatency, 3);
    });

    /// Native failures become connection exceptions.
    test('maps readConnectionParameters failures', () async {
      fail('readConnectionParameters', 'boom');

      await expectLater(
        platform.readConnectionParameters(deviceAddress: 'A'),
        throwsA(isA<BluetoothConnectionException>()),
      );
    });

    /// A GATT cache refresh sends the address, and failures mention the device.
    test('refreshGattCache sends the address and maps failures', () async {
      await platform.refreshGattCache(deviceAddress: 'G1');
      expect(received.single.arguments, <String, Object?>{'address': 'G1'});

      fail('refreshGattCache', 'boom');
      await expectLater(
        platform.refreshGattCache(deviceAddress: 'G1'),
        throwsA(
          isA<GattCacheException>().having(
            (GattCacheException e) => e.message,
            'message',
            contains('G1'),
          ),
        ),
      );
    });
  });
}
