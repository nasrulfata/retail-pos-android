import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/features/printer/domain/entities/printer_entities.dart';

abstract class ThermalPrinterTransport {
  Future<void> sendBytes(PrinterDeviceEntity printer, List<int> bytes);
  Future<void> testConnection(PrinterDeviceEntity printer);
}

class LanPrinterTransport implements ThermalPrinterTransport {
  const LanPrinterTransport({
    this.timeout = const Duration(seconds: 5),
  });

  final Duration timeout;

  @override
  Future<void> testConnection(PrinterDeviceEntity printer) async {
    try {
      final socket = await Socket.connect(
        printer.address,
        printer.port,
        timeout: timeout,
      );
      await socket.close();
    } on SocketException catch (e) {
      throw DatabaseFailure(
        'Printer LAN tidak dapat dijangkau (${printer.address}:${printer.port}): ${e.message}',
        code: 'PRINTER_OFFLINE',
      );
    } on TimeoutException {
      throw DatabaseFailure(
        'Koneksi printer LAN timeout (${printer.address}:${printer.port}).',
        code: 'PRINTER_TIMEOUT',
      );
    }
  }

  @override
  Future<void> sendBytes(PrinterDeviceEntity printer, List<int> bytes) async {
    Socket? socket;
    try {
      socket = await Socket.connect(
        printer.address,
        printer.port,
        timeout: timeout,
      );
      socket.add(bytes);
      await socket.flush().timeout(timeout);
    } on SocketException catch (e) {
      throw DatabaseFailure(
        'Gagal mencetak ke printer LAN: ${e.message}',
        code: 'PRINTER_OFFLINE',
      );
    } on TimeoutException {
      throw const DatabaseFailure(
        'Timeout saat mengirim data ke printer LAN.',
        code: 'PRINTER_TIMEOUT',
      );
    } finally {
      await socket?.close();
    }
  }
}

class AndroidChannelPrinterBridge {
  static const MethodChannel _channel = MethodChannel('com.retailpos/printer');

  Future<List<DiscoveredPrinterDevice>> getPairedBluetoothDevices() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'getPairedBluetoothDevices',
      );
      if (raw == null) return [];
      return raw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return DiscoveredPrinterDevice(
          name: (map['name'] as String?) ?? 'Bluetooth Printer',
          address: (map['address'] as String?) ?? '',
          connectionType: PrinterConnectionType.bluetooth,
        );
      }).toList();
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal memindai Bluetooth.',
        code: e.code,
      );
    }
  }

  Future<List<DiscoveredPrinterDevice>> listUsbPrinters() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('listUsbPrinters');
      if (raw == null) return [];
      return raw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return DiscoveredPrinterDevice(
          name: (map['name'] as String?) ?? 'USB Printer',
          address: (map['deviceName'] as String?) ?? '',
          connectionType: PrinterConnectionType.usb,
        );
      }).toList();
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal mendeteksi USB printer.',
        code: e.code,
      );
    }
  }

  Future<void> connectBluetooth(String address) async {
    try {
      await _channel.invokeMethod('connectBluetooth', {'address': address});
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal koneksi printer Bluetooth.',
        code: e.code,
      );
    }
  }

  Future<void> writeBluetooth(List<int> bytes) async {
    try {
      await _channel.invokeMethod(
        'writeBluetooth',
        {'bytes': Uint8List.fromList(bytes)},
      );
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal mencetak via Bluetooth.',
        code: e.code,
      );
    }
  }

  Future<void> disconnectBluetooth() async {
    try {
      await _channel.invokeMethod('disconnectBluetooth');
    } catch (_) {}
  }

  Future<void> connectUsb(String deviceName) async {
    try {
      await _channel.invokeMethod('connectUsb', {'deviceName': deviceName});
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal koneksi printer USB.',
        code: e.code,
      );
    }
  }

  Future<void> writeUsb(List<int> bytes) async {
    try {
      await _channel.invokeMethod(
        'writeUsb',
        {'bytes': Uint8List.fromList(bytes)},
      );
    } on PlatformException catch (e) {
      throw DatabaseFailure(
        e.message ?? 'Gagal mencetak via USB.',
        code: e.code,
      );
    }
  }

  Future<void> disconnectUsb() async {
    try {
      await _channel.invokeMethod('disconnectUsb');
    } catch (_) {}
  }
}

class BluetoothPrinterTransport implements ThermalPrinterTransport {
  BluetoothPrinterTransport(this._bridge);

  final AndroidChannelPrinterBridge _bridge;

  @override
  Future<void> testConnection(PrinterDeviceEntity printer) async {
    await _bridge.connectBluetooth(printer.address);
    await _bridge.disconnectBluetooth();
  }

  @override
  Future<void> sendBytes(PrinterDeviceEntity printer, List<int> bytes) async {
    await _bridge.connectBluetooth(printer.address);
    try {
      await _bridge.writeBluetooth(bytes);
    } finally {
      await _bridge.disconnectBluetooth();
    }
  }
}

class UsbPrinterTransport implements ThermalPrinterTransport {
  UsbPrinterTransport(this._bridge);

  final AndroidChannelPrinterBridge _bridge;

  @override
  Future<void> testConnection(PrinterDeviceEntity printer) async {
    await _bridge.connectUsb(printer.address);
    await _bridge.disconnectUsb();
  }

  @override
  Future<void> sendBytes(PrinterDeviceEntity printer, List<int> bytes) async {
    await _bridge.connectUsb(printer.address);
    try {
      await _bridge.writeUsb(bytes);
    } finally {
      await _bridge.disconnectUsb();
    }
  }
}
