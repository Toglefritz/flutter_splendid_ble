import 'dart:async';
import 'dart:convert';

import 'package:flutter_splendid_ble/central/fake_central_method_channel.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_failure.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_failure_category.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic.dart';
import 'package:flutter_splendid_ble/central/models/ble_characteristic_value.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_failure.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_failure_category.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_priority.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_phy.dart';
import 'package:flutter_splendid_ble/central/models/ble_service.dart';
import 'package:flutter_splendid_ble/central/models/connected_ble_device.dart';
import 'package:flutter_splendid_ble/central/models/scan_filter.dart';
import 'package:flutter_splendid_ble/shared/models/ble_device.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_permission_status.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_status.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tests for [FakeCentralMethodChannel], the in-memory platform that app developers use in their own tests.
void main() {
  late FakeCentralMethodChannel fake;

  setUp(() {
    fake = FakeCentralMethodChannel();
  });

  /// Creates a scanned device.
  BleDevice device(String address, {String? name, List<String>? services}) {
    return BleDevice(
      name: name,
      address: address,
      advertisedServiceUuids: services ?? <String>[],
      rssi: -40,
      manufacturerData: null,
    );
  }

  /// Creates a characteristic on device `A`.
  BleCharacteristic characteristic([String uuid = 'U']) {
    return BleCharacteristic(
      address: 'A',
      uuid: uuid,
      properties: const [],
      permissions: null,
    );
  }

  /// Waits long enough for the fake's delayed emissions.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));

  group('adapter and permissions', () {
    /// The fake reports a ready adapter and granted permissions.
    test('reports enabled and granted', () async {
      expect(await fake.checkBluetoothAdapterStatus(), BluetoothStatus.enabled);
      expect(
        await fake.requestBluetoothPermissions(),
        BluetoothPermissionStatus.granted,
      );
    });

    /// Status streams are returned and are listenable.
    test('status streams are broadcast streams', () async {
      final Stream<BluetoothStatus> status =
          await fake.emitCurrentBluetoothStatus();
      final Stream<BluetoothPermissionStatus> permissions =
          await fake.emitCurrentPermissionStatus();

      expect(status.isBroadcast, isTrue);
      expect(permissions.isBroadcast, isTrue);
    });
  });

  group('connected devices', () {
    /// Fake devices appear as connected devices, with an empty name when null.
    test('maps fake devices to connected devices', () async {
      fake
        ..addFakeDevice(device('A', name: 'One', services: <String>['180D']))
        ..addFakeDevice(device('B'));

      final List<ConnectedBleDevice> devices =
          await fake.getConnectedDevices(<String>[]);

      expect(
        devices.map((ConnectedBleDevice d) => d.address),
        <String>['A', 'B'],
      );
      expect(devices.first.name, 'One');
      expect(devices.last.name, '');
    });
  });

  group('scanning', () {
    /// Matching devices are emitted after a short delay.
    test('emits fake devices that match the filters', () async {
      fake
        ..addFakeDevice(device('A', name: 'One'))
        ..addFakeDevice(device('B', name: 'Two'));
      final List<String> seen = <String>[];

      final Stream<BleDevice> stream = await fake.startScan(
        filters: <ScanFilter>[ScanFilter(deviceName: 'Two')],
      );
      stream.listen((BleDevice d) => seen.add(d.address));
      await settle();

      expect(seen, <String>['B']);
    });

    /// A scan can be started again after stopping one.
    test('startScan works after stopScan', () async {
      fake.addFakeDevice(device('A'));
      await fake.startScan();
      await fake.stopScan();
      final List<String> seen = <String>[];

      final Stream<BleDevice> stream = await fake.startScan();
      stream.listen((BleDevice d) => seen.add(d.address));
      await settle();

      expect(seen, <String>['A']);
    });

    /// Stopping a scan ends the stream for its listeners.
    test('stopScan completes the active stream', () async {
      final Stream<BleDevice> stream = await fake.startScan();
      final Completer<void> done = Completer<void>();
      stream.listen((_) {}, onDone: done.complete);

      await fake.stopScan();

      await done.future.timeout(const Duration(seconds: 1));
    });
  });

  group('connection', () {
    /// connect emits the initial state, then connected.
    test('connect emits disconnected then connected', () async {
      final List<BleConnectionState> states = <BleConnectionState>[];

      final Stream<BleConnectionEvent> stream =
          await fake.connect(deviceAddress: 'A');
      stream.listen((BleConnectionEvent e) => states.add(e.state));
      await settle();

      expect(states, <BleConnectionState>[
        BleConnectionState.disconnected,
        BleConnectionState.connected,
      ]);
      expect(
        await fake.getCurrentConnectionState('A'),
        BleConnectionState.connected,
      );
    });

    /// A preset state is used as the initial state.
    test('connect starts from a preset state', () async {
      fake.setConnectionState('A', BleConnectionState.connecting);
      final List<BleConnectionState> states = <BleConnectionState>[];

      final Stream<BleConnectionEvent> stream =
          await fake.connect(deviceAddress: 'A');
      stream.listen((BleConnectionEvent e) => states.add(e.state));
      await Future<void>.delayed(Duration.zero);

      expect(states.first, BleConnectionState.connecting);
    });

    /// disconnect emits a disconnected event and updates the stored state.
    test('disconnect updates state and notifies listeners', () async {
      final List<BleConnectionState> states = <BleConnectionState>[];
      (await fake.connect(deviceAddress: 'A'))
          .listen((BleConnectionEvent e) => states.add(e.state));
      await settle();

      await fake.disconnect('A');
      await Future<void>.delayed(Duration.zero);

      expect(states.last, BleConnectionState.disconnected);
      expect(
        await fake.getCurrentConnectionState('A'),
        BleConnectionState.disconnected,
      );
    });

    /// Unknown devices default to disconnected, and disconnect on them is harmless.
    test('unknown devices are disconnected', () async {
      await fake.disconnect('nobody');

      expect(
        await fake.getCurrentConnectionState('nobody'),
        BleConnectionState.disconnected,
      );
    });

    /// observeConnectionState emits the current state without connecting.
    test('observeConnectionState emits the current state only', () async {
      fake.setConnectionState('A', BleConnectionState.connected);
      final List<BleConnectionState> states = <BleConnectionState>[];

      (await fake.observeConnectionState(deviceAddress: 'A'))
          .listen((BleConnectionEvent e) => states.add(e.state));
      await settle();

      expect(states, <BleConnectionState>[BleConnectionState.connected]);
    });

    /// Simulation helpers update state and notify observers.
    test('simulation helpers emit events', () async {
      final List<BleConnectionEvent> events = <BleConnectionEvent>[];
      (await fake.observeConnectionState(deviceAddress: 'A'))
          .listen(events.add);
      await settle();
      events.clear();

      fake
        ..simulateConnectionStateUpdate('A', BleConnectionState.connecting)
        ..simulateConnectionStateChange('A', BleConnectionState.connected)
        ..simulateConnectionFailure(
          'A',
          const BleConnectionFailure(
            category: BleConnectionFailureCategory.timeout,
          ),
        );
      await Future<void>.delayed(Duration.zero);

      expect(
          events.map((BleConnectionEvent e) => e.state), <BleConnectionState>[
        BleConnectionState.connecting,
        BleConnectionState.connected,
        BleConnectionState.failed,
      ]);
      expect(
        events.last.failure?.category,
        BleConnectionFailureCategory.timeout,
      );
      expect(
        await fake.getCurrentConnectionState('A'),
        BleConnectionState.failed,
      );
    });

    /// Simulating a change for a device nobody observes only records state.
    test('simulateConnectionStateChange without listeners records state',
        () async {
      fake.simulateConnectionStateChange('Z', BleConnectionState.connected);

      expect(
        await fake.getCurrentConnectionState('Z'),
        BleConnectionState.connected,
      );
    });
  });

  group('bonding', () {
    /// observeBondState emits unknown until a state is set.
    test('emits unknown by default', () async {
      final List<BleBondState> states = <BleBondState>[];

      (await fake.observeBondState(deviceAddress: 'A'))
          .listen((BleBondEvent e) => states.add(e.state));
      await settle();

      expect(states, <BleBondState>[BleBondState.unknown]);
    });

    /// A preset state is emitted on observe.
    test('emits a preset state', () async {
      fake.setBondState('A', BleBondState.bonded);
      final List<BleBondState> states = <BleBondState>[];

      (await fake.observeBondState(deviceAddress: 'A'))
          .listen((BleBondEvent e) => states.add(e.state));
      await settle();

      expect(states, <BleBondState>[BleBondState.bonded]);
    });

    /// Simulation helpers emit changes and failures.
    test('simulation helpers emit events', () async {
      final List<BleBondEvent> events = <BleBondEvent>[];
      (await fake.observeBondState(deviceAddress: 'A')).listen(events.add);
      await settle();
      events.clear();

      fake
        ..setBondState('A', BleBondState.bonding)
        ..simulateBondStateChange('A', BleBondState.bonded)
        ..simulateBondFailure(
          'A',
          const BleBondFailure(category: BleBondFailureCategory.removed),
        );
      await Future<void>.delayed(Duration.zero);

      expect(events.map((BleBondEvent e) => e.state), <BleBondState>[
        BleBondState.bonding,
        BleBondState.bonded,
        BleBondState.failed,
      ]);
      expect(events.last.failure?.category, BleBondFailureCategory.removed);
    });

    /// Simulating on an unobserved device is harmless.
    test('simulation without listeners does not throw', () {
      fake
        ..simulateBondStateChange('Z', BleBondState.bonded)
        ..simulateBondFailure(
          'Z',
          const BleBondFailure(category: BleBondFailureCategory.unknown),
        )
        ..setBondState('Z', BleBondState.none);
    });
  });

  group('services and characteristics', () {
    /// discoverServices emits the configured services, or an empty list.
    test('discoverServices emits configured services', () async {
      final BleService service =
          BleService(serviceUuid: 'S', characteristics: <BleCharacteristic>[]);
      fake.setServices('A', <BleService>[service]);
      final List<List<BleService>> results = <List<BleService>>[];

      (await fake.discoverServices('A')).listen(results.add);
      (await fake.discoverServices('B')).listen(results.add);
      await settle();

      expect(results.first, <BleService>[service]);
      expect(results.last, isEmpty);
    });

    /// Writes are accepted.
    test('writeCharacteristic completes', () async {
      await fake.writeCharacteristic(
        characteristic: characteristic(),
        value: <int>[1],
      );
    });

    /// Reads return the configured value or a default.
    test('readCharacteristic returns configured or default values', () async {
      fake.setMockReadValue('U', <int>[7]);

      final BleCharacteristicValue configured = await fake.readCharacteristic(
        characteristic: characteristic(),
        timeout: const Duration(seconds: 1),
      );
      final BleCharacteristicValue defaulted = await fake.readCharacteristic(
        characteristic: characteristic('other'),
        timeout: const Duration(seconds: 1),
      );

      expect(configured.value, <int>[7]);
      expect(configured.deviceAddress, 'A');
      expect(defaulted.value, utf8.encode('mock_value'));
    });

    /// Unsubscribe closes the stream, and is harmless without a subscription.
    test('subscribe and unsubscribe', () async {
      final Stream<BleCharacteristicValue> stream =
          await fake.subscribeToCharacteristic(characteristic());
      final Completer<void> done = Completer<void>();
      stream.listen((_) {}, onDone: done.complete);

      await fake.unsubscribeFromCharacteristic(characteristic());
      await fake.unsubscribeFromCharacteristic(characteristic('never'));

      await done.future.timeout(const Duration(seconds: 1));
    });
  });

  group('link tuning', () {
    /// These operations have no effect in the fake.
    test('are accepted and report no parameters', () async {
      await fake.requestPreferredPhy(
        deviceAddress: 'A',
        txPhy: BlePhy.le2m,
        rxPhy: BlePhy.le2m,
      );
      await fake.requestConnectionPriority(
        deviceAddress: 'A',
        priority: BleConnectionPriority.high,
      );
      await fake.refreshGattCache(deviceAddress: 'A');

      expect(await fake.readConnectionParameters(deviceAddress: 'A'), isNull);
    });
  });
}
