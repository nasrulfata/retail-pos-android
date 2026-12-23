import 'package:equatable/equatable.dart';

enum PrinterConnectionType {
  bluetooth('bluetooth', 'Bluetooth'),
  usb('usb', 'USB OTG'),
  lan('lan', 'LAN (TCP/IP)');

  const PrinterConnectionType(this.code, this.label);
  final String code;
  final String label;

  static PrinterConnectionType fromCode(String code) {
    return PrinterConnectionType.values.firstWhere(
      (e) => e.code == code,
      orElse: () => PrinterConnectionType.bluetooth,
    );
  }
}

class PrinterDeviceEntity extends Equatable {
  const PrinterDeviceEntity({
    required this.id,
    required this.name,
    required this.connectionType,
    required this.address,
    this.port = 9100,
    this.paperWidth = 58,
    this.isDefault = false,
    this.autoCut = true,
    this.encoding = 'CP437',
  });

  final String id;
  final String name;
  final PrinterConnectionType connectionType;
  final String address;
  final int port;
  final int paperWidth; // 58 or 80
  final bool isDefault;
  final bool autoCut;
  final String encoding;

  int get maxCharsPerLine => paperWidth >= 80 ? 48 : 32;

  @override
  List<Object?> get props => [
        id,
        name,
        connectionType,
        address,
        port,
        paperWidth,
        isDefault,
        autoCut,
        encoding,
      ];
}

class DiscoveredPrinterDevice extends Equatable {
  const DiscoveredPrinterDevice({
    required this.name,
    required this.address,
    required this.connectionType,
  });

  final String name;
  final String address;
  final PrinterConnectionType connectionType;

  @override
  List<Object?> get props => [name, address, connectionType];
}

class PrintJobEntity extends Equatable {
  const PrintJobEntity({
    required this.id,
    this.printerId,
    required this.referenceType,
    required this.referenceId,
    required this.payloadBase64,
    required this.status,
    this.errorMessage,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? printerId;
  final String referenceType; // sale, shift, test
  final String referenceId;
  final String payloadBase64;
  final String status; // pending, success, failed
  final String? errorMessage;
  final int attempts;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  List<Object?> get props => [
        id,
        printerId,
        referenceType,
        referenceId,
        payloadBase64,
        status,
        errorMessage,
        attempts,
        createdAt,
        updatedAt,
      ];
}
