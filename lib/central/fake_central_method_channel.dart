import 'dart:async';
import 'dart:convert';

import '../shared/models/ble_device.dart';
import '../shared/models/bluetooth_permission_status.dart';
import '../shared/models/bluetooth_status.dart';
import 'central_platform_interface.dart';
import 'extensions/scan_filter_list_extensions.dart';
import 'models/ble_bond_event.dart';
import 'models/ble_bond_failure.dart';
import 'models/ble_bond_state.dart';
import 'models/ble_characteristic.dart';
import 'models/ble_characteristic_value.dart';
import 'models/ble_connection_event.dart';
import 'models/ble_connection_failure.dart';
import 'models/ble_connection_parameters.dart';
import 'models/ble_connection_priority.dart';
import 'models/ble_connection_state.dart';
import 'models/ble_phy.dart';
import 'models/ble_service.dart';
import 'models/connected_ble_device.dart';
import 'models/scan_filter.dart';
import 'models/scan_settings.dart';

/// A fake implementation of [CentralPlatformInterface] designed for use in unit and widget tests.
///
/// This class simulates Bluetooth interactions without requiring actual hardware or platform channels. It allows
/// developers to run tests on Flutter apps that use Bluetooth features without depending on physical BLE devices or
/// native platform code.
///
/// ### Usage
///
/// To use in a test, override the singleton instance of [CentralPlatformInterface]:
///
/// ```dart
/// setUp(() {
/// CentralPlatformInterface.instance = FakeCentralMethodChannel();
/// });
/// ```
///
/// You can then add fake devices and services to simulate Bluetooth interactions:
///
/// ```dart
/// // Set the fake implementation before running tests
/// final FakeCentralMethodChannel fake = CentralPlatformInterface.instance as FakeCentralMethodChannel;
///
/// // Add a fake device to the scan results
/// fake.addFakeDevice(BleDevice(name: 'Test Device', address: '00:11:22:33:44:55', rssi: -60));
///
/// // Set fake services for the fake device
/// fake.setServices('00:11:22:33:44:55', [
/// BleService(
/// serviceUuid: '180D',
/// characteristics: [
/// BleCharacteristic(uuid: '2A37', address: '00:11:22:33:44:55'),
/// ],
/// ),
/// ]);
///
/// // Set a mock read value for a specific characteristic
/// fake.setMockReadValue('2A37', utf8.encode('42'));
/// ```
class FakeCentralMethodChannel extends CentralPlatformInterface {
  /// A stream controller used to emit the current Bluetooth adapter status to listeners.
  final StreamController<BluetoothStatus> _bluetoothStatusController =
      StreamController<BluetoothStatus>.broadcast();

  /// A stream controller used to emit the current Bluetooth permission status to listeners.
  final StreamController<BluetoothPermissionStatus>
      _permissionStatusController =
      StreamController<BluetoothPermissionStatus>.broadcast();

  /// The stream controller for the scan in progress, or null when no scan is active.
  ///
  /// Each call to [startScan] creates a new controller, so a scan can be started again after [stopScan] closed the
  /// previous one.
  StreamController<BleDevice>? _scanResultsController;

  /// A map of device addresses to their associated BLE connection event stream controllers. Used to simulate and emit
  /// connection state updates (including failures) for individual devices.
  final Map<String, StreamController<BleConnectionEvent>>
      _connectionControllers = {};

  /// A map of device addresses to their associated BLE services stream controllers. Used to simulate the result of
  /// service discovery.
  final Map<String, StreamController<List<BleService>>> _serviceControllers =
      {};

  /// A map of characteristic UUIDs to their associated stream controllers for subscribed values. Used to simulate
  /// characteristic notifications and indications.
  final Map<String, StreamController<BleCharacteristicValue>>
      _characteristicStreams = {};

  /// A list of fake BLE devices that will be returned during scanning or queries for connected devices.
  final List<BleDevice> _fakeDevices = [];

  /// A map of device addresses to a list of their simulated BLE services. Used to simulate the service discovery
  /// response.
  final Map<String, List<BleService>> _servicesByDevice = {};

  /// A map of device addresses to their current simulated BLE connection states.
  final Map<String, BleConnectionState> _connectionStates = {};

  /// A map of device addresses to their associated BLE bond event stream controllers. Used to simulate and emit
  /// bonding state updates (including failures) for individual devices.
  final Map<String, StreamController<BleBondEvent>> _bondControllers = {};

  /// A map of device addresses to their current simulated BLE bond states.
  final Map<String, BleBondState> _bondStates = {};

  /// A map storing mock read values for specific characteristics.
  final Map<String, List<int>> _mockReadValues = {};

  /// Adds a mock BLE device to the scan result pool.
  void addFakeDevice(BleDevice device) {
    _fakeDevices.add(device);
  }

  /// Sets mock services for a given device address.
  void setServices(String deviceAddress, List<BleService> services) {
    _servicesByDevice[deviceAddress] = services;
  }

  /// Sets the simulated connection state for a given BLE device.
  ///
  /// This method allows tests to control the connection state of a device directly, without waiting for asynchronous
  /// connection streams to emit values. It is useful for simulating connection and disconnection events in tests that
  /// depend on the device's current state.
  void setConnectionState(String deviceAddress, BleConnectionState state) {
    _connectionStates[deviceAddress] = state;
    _connectionControllers[deviceAddress]
        ?.add(BleConnectionEvent(state: state));
  }

  /// Simulates a connection state update by emitting a new value on the connection stream.
  ///
  /// This method can be used in tests to simulate real-time changes in connection state after a device has been
  /// connected or disconnected.
  ///
  /// Example usage:
  /// ```dart
  /// fakeCentral.simulateConnectionStateUpdate('00:11:22:33:44:55', BleConnectionState.disconnected);
  /// ```
  void simulateConnectionStateUpdate(
    String deviceAddress,
    BleConnectionState state,
  ) {
    _connectionStates[deviceAddress] = state;
    _connectionControllers[deviceAddress]
        ?.add(BleConnectionEvent(state: state));
  }

  /// Simulates a connection failure by emitting a failure event on the connection stream.
  ///
  /// This lets tests exercise the failure-handling path introduced with [BleConnectionEvent]. The emitted event uses
  /// the given [state] (defaulting to [BleConnectionState.failed]) and carries the provided [failure] detail. The
  /// device's snapshot state (as returned by [getCurrentConnectionState]) is also updated to [state].
  ///
  /// Example usage:
  /// ```dart
  /// fakeCentral.simulateConnectionFailure(
  ///   '00:11:22:33:44:55',
  ///   const BleConnectionFailure(category: BleConnectionFailureCategory.timeout),
  /// );
  /// ```
  ///
  /// - Parameter [deviceAddress]: The device whose connection stream should emit the failure.
  /// - Parameter [failure]: The failure detail to attach to the emitted event.
  /// - Parameter [state]: The connection state to report with the failure. Defaults to [BleConnectionState.failed].
  void simulateConnectionFailure(
    String deviceAddress,
    BleConnectionFailure failure, {
    BleConnectionState state = BleConnectionState.failed,
  }) {
    _connectionStates[deviceAddress] = state;
    _connectionControllers[deviceAddress]?.add(
      BleConnectionEvent(state: state, failure: failure),
    );
  }

  /// Sets a mock read value for a specific characteristic UUID.
  void setMockReadValue(String characteristicUuid, List<int> value) {
    _mockReadValues[characteristicUuid] = value;
  }

  @override
  Future<BluetoothStatus> checkBluetoothAdapterStatus() async {
    return BluetoothStatus.enabled;
  }

  @override
  Future<Stream<BluetoothStatus>> emitCurrentBluetoothStatus() async {
    return _bluetoothStatusController.stream;
  }

  @override
  Future<BluetoothPermissionStatus> requestBluetoothPermissions() async {
    return BluetoothPermissionStatus.granted;
  }

  @override
  Future<Stream<BluetoothPermissionStatus>>
      emitCurrentPermissionStatus() async {
    return _permissionStatusController.stream;
  }

  @override
  Future<List<ConnectedBleDevice>> getConnectedDevices(
    List<String> serviceUUIDs,
  ) async {
    final List<ConnectedBleDevice> fakeConnectedDevices = _fakeDevices
        .map(
          (BleDevice device) => ConnectedBleDevice(
            name: device.name ?? '',
            address: device.address,
            advertisedServiceUuids: device.advertisedServiceUuids,
          ),
        )
        .toList();

    return fakeConnectedDevices;
  }

  @override
  Future<Stream<BleDevice>> startScan({
    List<ScanFilter>? filters,
    ScanSettings? settings,
  }) async {
    // Each scan gets its own controller. A previous scan is ended first so its listeners are not left hanging.
    await _scanResultsController?.close();
    final StreamController<BleDevice> controller =
        StreamController<BleDevice>.broadcast();
    _scanResultsController = controller;

    // Simulate a scan by adding fake devices after a short delay.
    Future.delayed(const Duration(milliseconds: 100), () {
      for (final BleDevice device in _fakeDevices) {
        // Check that the device matches the filters. The filtering logic is the same as the logic used in
        // `CentralMethodChannel`. However, note that the filtering applied by the native side is not used here so it is
        // not a perfect match.
        if (controller.isClosed) return;
        if (filters.deviceMatchesFilters(device)) {
          controller.add(device);
        }
        // If the device does not match the filters, it is ignored.
      }
    });

    return controller.stream;
  }

  @override
  Future<void> stopScan() async {
    final StreamController<BleDevice>? controller = _scanResultsController;
    _scanResultsController = null;
    await controller?.close();
  }

  @override
  Future<Stream<BleConnectionEvent>> connect({
    required String deviceAddress,
  }) async {
    // Reuse existing controller if one exists, or create a new one This ensures that both connect() and
    // observeConnectionState() can share the same stream
    final StreamController<BleConnectionEvent> controller =
        _connectionControllers.putIfAbsent(
      deviceAddress,
      StreamController<BleConnectionEvent>.broadcast,
    );

    // Simulate the connection process with state changes
    final BleConnectionState initialState =
        _connectionStates[deviceAddress] ?? BleConnectionState.disconnected;

    // Emit the initial state
    // The event is deferred so the caller can attach a listener to the returned broadcast stream first. Events added
    // to a broadcast stream with no listener are dropped.
    Future<void>.delayed(Duration.zero, () {
      if (!controller.isClosed) {
        controller.add(BleConnectionEvent(state: initialState));
      }
    });

    // Simulate connection after a short delay
    Future<void>.delayed(const Duration(milliseconds: 50), () {
      if (!controller.isClosed) {
        _connectionStates[deviceAddress] = BleConnectionState.connected;
        controller.add(
          const BleConnectionEvent(state: BleConnectionState.connected),
        );
      }
    });

    return controller.stream;
  }

  @override
  Future<void> disconnect(String deviceAddress) async {
    _connectionControllers[deviceAddress]?.add(
      const BleConnectionEvent(state: BleConnectionState.disconnected),
    );
    _connectionStates[deviceAddress] = BleConnectionState.disconnected;
  }

  @override
  Future<BleConnectionState> getCurrentConnectionState(
    String deviceAddress,
  ) async {
    return _connectionStates[deviceAddress] ?? BleConnectionState.disconnected;
  }

  @override
  Future<Stream<BleConnectionEvent>> observeConnectionState({
    required String deviceAddress,
  }) async {
    // For the fake implementation, create or reuse a stream controller but don't initiate a connection
    final StreamController<BleConnectionEvent> controller =
        _connectionControllers.putIfAbsent(
      deviceAddress,
      StreamController<BleConnectionEvent>.broadcast,
    );

    // Emit the current state after a microtask delay to allow listeners to be set up This simulates the async nature of
    // the platform channel
    final BleConnectionState currentState =
        _connectionStates[deviceAddress] ?? BleConnectionState.disconnected;

    Future<void>.delayed(const Duration(milliseconds: 1), () {
      if (!controller.isClosed) {
        controller.add(BleConnectionEvent(state: currentState));
      }
    });

    return controller.stream;
  }

  @override
  Future<Stream<BleBondEvent>> observeBondState({
    required String deviceAddress,
  }) async {
    // For the fake implementation, create or reuse a stream controller. No real bonding occurs.
    final StreamController<BleBondEvent> controller =
        _bondControllers.putIfAbsent(
      deviceAddress,
      StreamController<BleBondEvent>.broadcast,
    );

    // Emit the current state after a microtask delay to allow listeners to be set up. This simulates the async nature
    // of the platform channel.
    final BleBondState currentState =
        _bondStates[deviceAddress] ?? BleBondState.unknown;

    Future<void>.delayed(const Duration(milliseconds: 1), () {
      if (!controller.isClosed) {
        controller.add(BleBondEvent(state: currentState));
      }
    });

    return controller.stream;
  }

  @override
  Future<Stream<List<BleService>>> discoverServices(
    String deviceAddress,
  ) async {
    final StreamController<List<BleService>> controller =
        StreamController<List<BleService>>.broadcast();
    _serviceControllers[deviceAddress] = controller;

    Future.delayed(const Duration(milliseconds: 30), () {
      controller.add(_servicesByDevice[deviceAddress] ?? []);
    });

    return controller.stream;
  }

  @override
  Future<void> writeCharacteristic({
    required BleCharacteristic characteristic,
    required List<int> value,
    int? writeType,
  }) async {
    // No-op for mock. Could add logging or tracking.
  }

  @override
  Future<BleCharacteristicValue> readCharacteristic({
    required BleCharacteristic characteristic,
    required Duration timeout,
  }) async {
    final List<int> value =
        _mockReadValues[characteristic.uuid] ?? utf8.encode('mock_value');

    return BleCharacteristicValue(
      deviceAddress: characteristic.address,
      characteristicUuid: characteristic.uuid,
      value: value,
    );
  }

  @override
  Future<Stream<BleCharacteristicValue>> subscribeToCharacteristic(
    BleCharacteristic characteristic,
  ) async {
    final controller = StreamController<BleCharacteristicValue>.broadcast();
    _characteristicStreams[characteristic.uuid] = controller;

    return controller.stream;
  }

  @override
  Future<void> unsubscribeFromCharacteristic(
    BleCharacteristic characteristic,
  ) async {
    await _characteristicStreams[characteristic.uuid]?.close();
    _characteristicStreams.remove(characteristic.uuid);
  }

  /// Simulates a connection state change for testing purposes.
  ///
  /// This method allows tests to simulate external connection state changes, such as a device connecting or
  /// disconnecting without the app initiating the connection. This is useful for testing the observeConnectionState()
  /// functionality.
  ///
  /// The [deviceAddress] specifies which device's state to change, and [state] specifies the new connection state.
  ///
  /// This method will:
  /// 1. Update the internal connection state tracking
  /// 2. Emit the new state to any active connection state streams
  void simulateConnectionStateChange(
    String deviceAddress,
    BleConnectionState state,
  ) {
    // Update internal state
    _connectionStates[deviceAddress] = state;

    // Emit to any listening streams
    final StreamController<BleConnectionEvent>? controller =
        _connectionControllers[deviceAddress];
    if (controller != null && !controller.isClosed) {
      controller.add(BleConnectionEvent(state: state));
    }
  }

  /// Sets the simulated bond state for a given BLE device.
  ///
  /// Allows tests to control a device's bond state directly, updating the snapshot used by [observeBondState] and
  /// emitting the new state on any active bond stream.
  ///
  /// The [deviceAddress] specifies which device's state to set, and [state] specifies the new bond state.
  void setBondState(String deviceAddress, BleBondState state) {
    _bondStates[deviceAddress] = state;
    _bondControllers[deviceAddress]?.add(BleBondEvent(state: state));
  }

  /// Simulates a bond state change for testing purposes.
  ///
  /// This method allows tests to simulate operating-system-driven bond state changes. It updates the internal bond
  /// state tracking and emits the new state to any active bond state streams created via [observeBondState].
  ///
  /// The [deviceAddress] specifies which device's state to change, and [state] specifies the new bond state.
  void simulateBondStateChange(
    String deviceAddress,
    BleBondState state,
  ) {
    _bondStates[deviceAddress] = state;

    final StreamController<BleBondEvent>? controller =
        _bondControllers[deviceAddress];
    if (controller != null && !controller.isClosed) {
      controller.add(BleBondEvent(state: state));
    }
  }

  /// Simulates a bonding failure by emitting a [BleBondState.failed] event carrying the given [failure] detail.
  ///
  /// This lets tests exercise the failure-handling path for [BleBondEvent]. The device's snapshot bond state is also
  /// updated to [BleBondState.failed].
  ///
  /// The [deviceAddress] specifies which device's stream to emit on, and [failure] is the detail attached to the
  /// emitted event.
  void simulateBondFailure(
    String deviceAddress,
    BleBondFailure failure,
  ) {
    _bondStates[deviceAddress] = BleBondState.failed;

    final StreamController<BleBondEvent>? controller =
        _bondControllers[deviceAddress];
    if (controller != null && !controller.isClosed) {
      controller.add(
        BleBondEvent(state: BleBondState.failed, failure: failure),
      );
    }
  }

  /// No-op implementation of [requestPreferredPhy] for use in tests.
  ///
  /// There is no hardware to negotiate with in a test context, so this method simply returns successfully without
  /// taking any action.
  @override
  Future<void> requestPreferredPhy({
    required String deviceAddress,
    required BlePhy txPhy,
    required BlePhy rxPhy,
  }) async {
    // No-op: PHY negotiation has no meaning in a fake test environment.
  }

  /// No-op implementation of [requestConnectionPriority] for use in tests.
  ///
  /// There is no BLE stack to negotiate with in a test context, so this method simply returns successfully without
  /// taking any action.
  @override
  Future<void> requestConnectionPriority({
    required String deviceAddress,
    required BleConnectionPriority priority,
  }) async {
    /// No-op: connection priority has no meaning in a fake test environment.
  }

  /// Stub implementation of [readConnectionParameters] for use in tests.
  ///
  /// There is no active BLE connection in a test context, so this method always returns null, which the UI treats as
  /// "parameters not available".
  @override
  Future<BleConnectionParameters?> readConnectionParameters({
    required String deviceAddress,
  }) async {
    return null;
  }

  /// No-op implementation of [refreshGattCache] for use in tests.
  ///
  /// There is no Android GATT stack in a test context, so this method returns successfully without taking any action.
  @override
  Future<void> refreshGattCache({required String deviceAddress}) async {
    // No-op: GATT cache management has no meaning in a fake test environment.
  }
}
