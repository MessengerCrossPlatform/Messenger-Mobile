import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../widgets/empty_state.dart';

class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});
  @override
  State<StatisticsScreen> createState() => StatisticsScreenState();
}

class StatisticsScreenState extends State<StatisticsScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  int _topUsersLimit = 5;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  Future<void> refresh() async {
    if (!mounted) return;
    setState(() { _loading = _data == null; _error = null; });
    try {
      final result = await context.read<ApiClient>().getStats();
      if (!mounted) return;
      setState(() { _data = result; _loading = false; });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() { _error = error.message; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _error = 'Не удалось загрузить статистику'; _loading = false; });
    }
  }

  String _size(dynamic value) {
    final bytes = (value as num?)?.toDouble() ?? 0;
    if (bytes >= 1073741824) return '${(bytes / 1073741824).toStringAsFixed(2)} ГБ';
    return '${(bytes / 1048576).toStringAsFixed(1)} МБ';
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_loading && data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null && data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Статистика'), centerTitle: true),
        body: ListView(
          children: [
            const SizedBox(height: 60),
            EmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'Не удалось загрузить статистику',
              message: _error,
              action: FilledButton.icon(
                onPressed: refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Повторить'),
              ),
            ),
          ],
        ),
      );
    }
    final users = (data?['top_users'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final disk = data?['disk'] is Map
        ? Map<String, dynamic>.from(data!['disk'] as Map)
        : <String, dynamic>{};
    final total = (disk['total_bytes'] as num?)?.toInt() ?? 0;
    final used = (disk['used_bytes'] as num?)?.toInt() ?? 0;
    final free = (disk['free_bytes'] as num?)?.toInt() ?? 0;
    final percent = ((disk['used_percent'] as num?)?.toDouble() ?? 0).clamp(0, 100).toDouble();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Статистика'),
        centerTitle: true,
        actions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text('Топ пользователей по количеству сообщений', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _topUsers(users),
            if (users.length > 3) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _topUsersLimit = _topUsersLimit == 10 ? 3 : 10;
                  }),
                  icon: Icon(_topUsersLimit == 10 ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                  label: Text(_topUsersLimit == 10 ? 'Свернуть до 3' : 'Показать до 10'),
                ),
              ),
            ],
            const SizedBox(height: 24),
            Text('Мессенджер', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _metric('Всего аккаунтов', '${data?['users_count'] ?? 0}', Icons.people_alt_outlined)),
              const SizedBox(width: 10),
              Expanded(child: _metric('Уникальных устройств', '${data?['devices_count'] ?? 0}', Icons.devices_outlined)),
            ]),
            const SizedBox(height: 24),
            Text('Хранилище сервера', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppTheme.surfaceCard(context), borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('${percent.toStringAsFixed(1)}%', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const Spacer(),
                  Text('занято', style: TextStyle(color: AppTheme.subtleText(context))),
                ]),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(value: total == 0 ? 0 : percent / 100, minHeight: 10),
                ),
                const SizedBox(height: 16),
                _storageLine('Занято', _size(used)),
                _storageLine('Свободно', _size(free)),
                _storageLine('Всего', _size(total)),
              ]),
            ),
            if (_error != null) Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Не удалось обновить данные: $_error', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topUsers(List<Map<String, dynamic>> users) {
    final visibleUsers = users.take(_topUsersLimit).toList();
    if (users.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppTheme.surfaceCard(context), borderRadius: BorderRadius.circular(16)),
        child: Text('Пока нет отправленных сообщений', style: TextStyle(color: AppTheme.subtleText(context))),
      );
    }
    return Container(
      decoration: BoxDecoration(color: AppTheme.surfaceCard(context), borderRadius: BorderRadius.circular(16)),
      child: Column(children: [
        for (var i = 0; i < visibleUsers.length; i++) ...[
          if (i > 0) Divider(height: 1, indent: 64, color: AppTheme.styleOf(context).divider),
          _userTile(visibleUsers[i], i + 1),
        ],
      ]),
    );
  }

  Widget _userTile(Map<String, dynamic> user, int rank) {
    final avatar = context.read<ApiClient>().mediaUrl(user['avatar_url'] as String?);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        SizedBox(width: 26, child: Text('$rank', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: rank == 1 ? Theme.of(context).colorScheme.primary : AppTheme.subtleText(context)))),
        const SizedBox(width: 10),
        CircleAvatar(radius: 22, backgroundImage: avatar == null ? null : NetworkImage(avatar), child: avatar == null ? const Icon(Icons.person_outline_rounded) : null),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(user['nickname']?.toString() ?? 'Пользователь', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text(user['username']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.subtleText(context))),
        ])),
        const SizedBox(width: 8),
        Text('${user['message_count'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Widget _metric(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppTheme.surfaceCard(context), borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 12, color: AppTheme.subtleText(context))),
      ]),
    );
  }

  Widget _storageLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(child: Text(label, style: TextStyle(color: AppTheme.subtleText(context)))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ]),
    );
  }
}
