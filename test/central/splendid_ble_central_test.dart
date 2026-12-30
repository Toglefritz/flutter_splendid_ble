import 'package:flutter_splendid_ble/central/central_platform_interface.dart';
import 'package:flutter_splendid_ble/central/fake_central_method_channel.dart';
import 'package:flutter_splendid_ble/central/models/ble_bond_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_event.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_parameters.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_priority.dart';
import 'package:flutter_splendid_ble/central/models/ble_connection_state.dart';
import 'package:flutter_splendid_ble/central/models/ble_phy.dart';
import 'package:flutter_splendid_ble/central/models/ble_service.dart';
import 'package:flutter_splendid_ble/central/models/connected_ble_device.dart';
import 'package:flutter_splendid_ble/central/models/scan_filter.dart';
import 'package:flutter_splendid_ble/central/models/scan_settings.dart';
import 'package:flutter_splendid_ble/central/splendid_ble_central.dart';
import 'package:flutter_splendid_ble/shared/models/ble_device.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_permission_status.dart';
import 'package:flutter_splendid_ble/shared/models/bluetooth_status.dart';
import 'package:flutter_test/flutter_test.dart';

/// A platform that records the arguments of the calls [SplendidBleCentral] forwards to it.
class _RecordingPlatform extends CentralPlatformInterface {
  /// Human-readable log of every forwarded call.
  final List<String> calls = <String>[];

  /// Parameters returned from [readConnectionParameters].
  BleConnectionParameters? parameters;

  @override
  Future<BluetoothStatus> checkBluetoothAdapterStatus() async {
    calls.add('checkBluetoothAdapterStatus');
    return BluetoothStatus.disabled;
  }

  @override
  Future<Stream<BluetoothStatus>> emitCurrentBluetoothStatus() async {
    calls.add('emitCurrentBluetoothStatus');
    return const Stream<BluetoothStatus>.empty();
  }

  @override
  Future<List<ConnectedBleDevice>> getConnectedDevices(
    List<String> serviceUUIDs,
  ) async {
    calls.add('getConnectedDevices $serviceUUIDs');
    return <ConnectedBleDevice>[];
  }

  @override
  Future<BluetoothPermissionStatus> requestBluetoothPermissions() async {
    calls.add('requestBluetoothPermissions');
    return BluetoothPermissionStatus.denied;
  }

  @override
  Future<Stream<BluetoothPermissionStatus>>
      emitCurrentPermissionStatus() async {
    calls.add('emitCurrentPermissionStatus');
    return const Stream<BluetoothPermissionStatus>.empty();
  }

  @override
  Future<void> stopScan() async {
    calls.add('stopScan');
  }

  @override
  Future<Stream<BleDevice>> startScan({
    List<ScanFilter>? filters,
    ScanSettings? settings,
  }) async {
    calls.add('startScan ${filters?.length} ${settings?.scanMode}');
    return const Stream<BleDevice>.empty();
  }

  @override
  Future<Stream<BleConnectionEvent>> connect({
    required String deviceAddress,
  }) async {
    calls.add('connect $deviceAddress');
    return const Stream<BleConnectionEvent>.empty();
  }

  @override
  Future<Stream<List<BleService>>> discoverServices(
    String deviceAddress,
  ) async {
    calls.add('discoverServices $deviceAddress');
    return const Stream<List<BleService>>.empty();
  }

  @override
  Future<void> disconnect(String deviceAddress) async {
    calls.add('disconnect $deviceAddress');
  }

  @override
  Future<BleConnectionState> getCurrentConnectionState(
    String deviceAddress,
  ) async {
    calls.add('getCurrentConnectionState $deviceAddress');
    return BleConnectionState.connecting;
  }

  @override
  Future<Stream<BleConnectionEvent>> observeConnectionState({
    required String deviceAddress,
  }) async {
    calls.add('observeConnectionState $deviceAddress');
    return const Stream<BleConnectionEvent>.empty();
  }

  @override
  Future<Stream<BleBondEvent>> observeBondState({
    required String deviceAddress,
  }) async {
    calls.add('observeBondState $deviceAddress');
    return const Stream<BleBondEvent>.empty();
  }

  @override
  Future<void> requestPreferredPhy({
    required String deviceAddress,
    required BlePhy txPhy,
    required BlePhy rxPhy,
  }) async {
    calls.add('requestPreferredPhy $deviceAddress $txPhy $rxPhy');
  }

  @override
  Future<void> requestConnectionPriority({
    required String deviceAddress,
    required BleConnectionPriority priority,
  }) async {
    calls.add('requestConnectionPriority $deviceAddress $priority');
  }

  @override
  Future<BleConnectionParameters?> readConnectionParameters({
    required String deviceAddress,
  }) async {
    calls.add('readConnectionParameters $deviceAddress');
    return parameters;
  }

  @override
  Future<void> refreshGattCache({required String deviceAddress}) async {
    calls.add('refreshGattCache $deviceAddress');
  }
}

/// Tests that [SplendidBleCentral] forwards every call to its platform and returns the platform's result.
void main() {
  late _RecordingPlatform platform;
  late SplendidBleCentral central;

  setUp(() {
    platform = _RecordingPlatform();
    central = SplendidBleCentral(platform: platform);
  });

  /// Adapter and permission calls forward and return the platform value.
  test('forwards adapter and permission calls', () async {
    expect(
      await central.checkBluetoothAdapterStatus(),
      BluetoothStatus.disabled,
    );
    await central.emitCurrentBluetoothStatus();
    expect(
      await central.requestBluetoothPermissions(),
      BluetoothPermissionStatus.denied,
    );
    await central.emitCurrentPermissionStatus();
    expect(await central.getConnectedDevices(<String>['180D']), isEmpty);

    expect(platform.calls, <String>[
      'checkBluetoothAdapterStatus',
      'emitCurrentBluetoothStatus',
      'requestBluetoothPermissions',
      'emitCurrentPermissionStatus',
      'getConnectedDevices [180D]',
    ]);
  });

  /// Scan calls forward filters and settings.
  test('forwards scan calls', () async {
    await central.startScan(
      filters: <ScanFilter>[ScanFilter()],
      settings: ScanSettings(scanMode: ScanMode.balanced),
    );
    await central.stopScan();

    expect(platform.calls, <String>[
      'startScan 1 ScanMode.balanced',
      'stopScan',
    ]);
  });

  /// Connection calls forward the device address.
  test('forwards connection calls', () async {
    await central.connect(deviceAddress: 'A');
    await central.discoverServices('A');
    await central.disconnect('A');
    expect(
      await central.getCurrentConnectionState('A'),
      BleConnectionState.connecting,
    );
    await central.observeConnectionState(deviceAddress: 'A');
    await central.observeBondState(deviceAddress: 'A');

    expect(platform.calls, <String>[
      'connect A',
      'discoverServices A',
      'disconnect A',
      'getCurrentConnectionState A',
      'observeConnectionState A',
      'observeBondState A',
    ]);
  });

  /// Link tuning calls forward their arguments.
  test('forwards link tuning calls', () async {
    await central.requestPreferredPhy(
      deviceAddress: 'A',
      txPhy: BlePhy.le2m,
      rxPhy: BlePhy.leCoded,
    );
    await central.requestConnectionPriority(
      deviceAddress: 'A',
      priority: BleConnectionPriority.high,
    );
    platform.parameters = const BleConnectionParameters(
      txPhy: BlePhy.le1m,
      rxPhy: BlePhy.le1m,
    );
    final BleConnectionParameters? parameters =
        await central.readConnectionParameters(deviceAddress: 'A');
    await central.refreshGattCache(deviceAddress: 'A');

    expect(parameters, same(platform.parameters));
    expect(platform.calls, <String>[
      'requestPreferredPhy A BlePhy.le2m BlePhy.leCoded',
      'requestConnectionPriority A BleConnectionPriority.high',
      'readConnectionParameters A',
      'refreshGattCache A',
    ]);
  });

  /// Without an explicit platform, the registered instance is used.
  test('defaults to CentralPlatformInterface.instance', () async {
    final CentralPlatformInterface original = CentralPlatformInterface.instance;
    addTearDown(() => CentralPlatformInterface.instance = original);
    CentralPlatformInterface.instance = FakeCentralMethodChannel();

    expect(
      await SplendidBle().checkBluetoothAdapterStatus(),
      BluetoothStatus.enabled,
    );
  });
}
