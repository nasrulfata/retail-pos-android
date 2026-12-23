import 'package:equatable/equatable.dart';

class BackupMetadata extends Equatable {
  const BackupMetadata({
    required this.appVersion,
    required this.schemaVersion,
    required this.createdAt,
    required this.deviceId,
    required this.sha256Checksum,
    required this.dbSizeBytes,
  });

  final String appVersion;
  final int schemaVersion;
  final DateTime createdAt;
  final String deviceId;
  final String sha256Checksum;
  final int dbSizeBytes;

  Map<String, dynamic> toJson() => {
        'app_version': appVersion,
        'schema_version': schemaVersion,
        'created_at': createdAt.millisecondsSinceEpoch,
        'device_id': deviceId,
        'sha256_checksum': sha256Checksum,
        'db_size_bytes': dbSizeBytes,
      };

  factory BackupMetadata.fromJson(Map<String, dynamic> json) {
    return BackupMetadata(
      appVersion: json['app_version'] as String? ?? '1.0.0',
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (json['created_at'] as num?)?.toInt() ?? 0,
      ),
      deviceId: json['device_id'] as String? ?? '',
      sha256Checksum: json['sha256_checksum'] as String? ?? '',
      dbSizeBytes: (json['db_size_bytes'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  List<Object?> get props => [
        appVersion,
        schemaVersion,
        createdAt,
        deviceId,
        sha256Checksum,
        dbSizeBytes,
      ];
}

class BackupRecord extends Equatable {
  const BackupRecord({
    required this.filePath,
    required this.fileName,
    required this.metadata,
  });

  final String filePath;
  final String fileName;
  final BackupMetadata metadata;

  @override
  List<Object?> get props => [filePath, fileName, metadata];
}
