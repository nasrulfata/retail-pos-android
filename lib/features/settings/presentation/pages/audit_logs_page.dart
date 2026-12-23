import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:retail_pos/core/utils/formatters.dart';
import 'package:retail_pos/features/settings/presentation/providers/settings_provider.dart';
import 'package:retail_pos/shared/widgets/state_views.dart';

class AuditLogsPage extends ConsumerWidget {
  const AuditLogsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(auditLogsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Audit Log Aktivitas')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Filter aksi (misal: LOGIN, SALE, VOID, BACKUP)...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) =>
                  ref.read(auditLogActionFilterProvider.notifier).state = v,
            ),
          ),
          Expanded(
            child: logsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => ErrorStateView(message: err.toString()),
              data: (logs) {
                if (logs.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.history,
                    title: 'Belum ada catatan audit',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: logs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, idx) {
                    final log = logs[idx];
                    return Card(
                      child: ListTile(
                        dense: true,
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text('${log.action} • ${log.userName}'),
                        subtitle: Text(
                          '${log.entityType} (${log.entityId})\n${log.detailsJson}',
                        ),
                        isThreeLine: true,
                        trailing: Text(
                          DateTimeHelper.formatDateTime(log.createdAt),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
