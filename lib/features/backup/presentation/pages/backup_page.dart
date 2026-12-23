import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:retail_pos/core/errors/app_failure.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/auth/presentation/providers/auth_provider.dart';
import 'package:retail_pos/features/backup/domain/entities/backup_entities.dart';
import 'package:retail_pos/features/backup/presentation/providers/backup_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class BackupPage extends ConsumerWidget {
  const BackupPage({super.key});

  Future<void> _createManualBackup(
    BuildContext context,
    WidgetRef ref, {
    bool pickFolder = false,
  }) async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    String? customDir;
    if (pickFolder) {
      customDir = await FilePicker.platform.getDirectoryPath();
      if (customDir == null) return;
    }

    try {
      final record = await ref.read(backupServiceProvider).createBackup(
            actor: actor,
            customDirectory: customDir,
          );
      ref.invalidate(localBackupsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup berhasil: ${record.filePath}')),
        );
      }
    } on AppFailure catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat backup: $e')),
        );
      }
    }
  }

  Future<void> _exportBackup(
    BuildContext context,
    BackupRecord record,
  ) async {
    final destDir = await FilePicker.platform.getDirectoryPath();
    if (destDir == null) return;
    try {
      final outPath = p.join(destDir, record.fileName);
      await File(record.filePath).copy(outPath);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup di-export ke: $outPath')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal export backup: $e')),
        );
      }
    }
  }

  Future<void> _pickAndRestore(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.any);
    if (picked == null || picked.files.isEmpty || picked.files.first.path == null) {
      return;
    }
    if (!context.mounted) return;
    await _restoreFromPath(context, ref, picked.files.first.path!);
  }

  Future<void> _restoreFromPath(
    BuildContext context,
    WidgetRef ref,
    String filePath,
  ) async {
    final actor = ref.read(authProvider).currentUser;
    if (actor == null) return;

    try {
      final svc = ref.read(backupServiceProvider);
      final meta = await svc.validateBackupFile(filePath);
      if (!context.mounted) return;

      final confirmed = await showConfirmDialog(
        context: context,
        title: 'Konfirmasi Restore Database',
        message:
            'Restore backup tanggal ${DateTimeHelper.formatDateTime(meta.createdAt)} '
            '(Schema v${meta.schemaVersion})?\n\n'
            'Backup pengaman dari database saat ini akan dibuat otomatis sebelum menimpa data.',
        confirmLabel: 'Ya, Restore Sekarang',
        isDestructive: true,
      );
      if (!confirmed) return;

      final safety = await svc.restoreBackup(
        actor: actor,
        backupFilePath: filePath,
      );
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Restore Berhasil'),
            content: Text(
              'Database berhasil dipulihkan.\n'
              'Backup pengaman disimpan di: ${safety.fileName}\n\n'
              'Silakan tutup dan buka ulang aplikasi agar sesi database baru dimuat.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } on AppFailure catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore gagal: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backupsAsync = ref.watch(localBackupsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore Lokal')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Cadangan Database Offline',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Backup menyertakan checksum SHA-256 dan schema version untuk menjamin integritas data.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => _createManualBackup(context, ref),
                        icon: const Icon(Icons.backup_outlined),
                        label: const Text('Backup Sekarang'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _createManualBackup(
                          context,
                          ref,
                          pickFolder: true,
                        ),
                        icon: const Icon(Icons.folder_open_outlined),
                        label: const Text('Simpan ke Folder'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _pickAndRestore(context, ref),
                        icon: const Icon(Icons.restore),
                        label: const Text('Restore dari File'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Riwayat Backup Lokal',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          backupsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => ErrorStateView(message: err.toString()),
            data: (backups) {
              if (backups.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.cloud_off_outlined,
                  title: 'Belum ada file backup lokal',
                );
              }
              return Column(
                children: backups.map((b) {
                  final kb = (b.metadata.dbSizeBytes / 1024).toStringAsFixed(1);
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.archive_outlined),
                      title: Text(b.fileName),
                      subtitle: Text(
                        '${DateTimeHelper.formatDateTime(b.metadata.createdAt)} • '
                        'v${b.metadata.schemaVersion} • $kb KB',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (val) {
                          if (val == 'export') {
                            _exportBackup(context, b);
                          } else if (val == 'restore') {
                            _restoreFromPath(context, ref, b.filePath);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'export',
                            child: Text('Export ke Folder'),
                          ),
                          PopupMenuItem(
                            value: 'restore',
                            child: Text('Restore Backup Ini'),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
