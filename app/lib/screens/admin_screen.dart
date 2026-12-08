import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/design_tokens.dart';
import '../widgets/common.dart';

/// Administrator console: user account management + audit logs.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  List<Map<String, dynamic>> _users = [];
  List<AuditEntry> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<AppState>().api;
    try {
      final u = await api.adminUsers();
      final l = await api.logs();
      if (mounted) {
        setState(() {
          _users = u;
          _logs = l;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addUser() async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (_) => const _NewUserSheet(),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Administration'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          indicatorColor: AppColors.primary,
          tabs: const [Tab(text: 'Users'), Tab(text: 'Audit logs')],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: _addUser,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add user'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [_usersTab(), _logsTab()],
            ),
    );
  }

  Widget _usersTab() => RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.base),
          itemCount: _users.length,
          separatorBuilder: (_, i) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (_, i) {
            final u = _users[i];
            final active = u['active'] == 1 || u['active'] == true;
            return SoftCard(
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: (u['role'] == 'administrator'
                            ? AppColors.primary
                            : AppColors.riskLow)
                        .withValues(alpha: 0.12),
                    child: Icon(
                        u['role'] == 'administrator'
                            ? Icons.shield_outlined
                            : Icons.medical_services_outlined,
                        color: u['role'] == 'administrator'
                            ? AppColors.primary
                            : AppColors.riskLow,
                        size: 20),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u['full_name'] ?? u['username'],
                            style: Theme.of(context).textTheme.titleMedium),
                        Text('${u['username']} · ${u['role']}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (!active)
                    const Chip(
                        label: Text('Inactive'),
                        visualDensity: VisualDensity.compact)
                  else
                    TextButton(
                      onPressed: () async {
                        await context
                            .read<AppState>()
                            .api
                            .deactivateUser(u['id']);
                        _load();
                      },
                      child: const Text('Deactivate'),
                    ),
                ],
              ),
            );
          },
        ),
      );

  Widget _logsTab() => RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.base),
          itemCount: _logs.length,
          separatorBuilder: (_, i) => const SizedBox(height: AppSpacing.xs),
          itemBuilder: (_, i) {
            final l = _logs[i];
            return SoftCard(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.base, vertical: AppSpacing.md),
              child: Row(
                children: [
                  Icon(_iconFor(l.action), size: 18, color: AppColors.muted),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.action,
                            style: Theme.of(context).textTheme.titleSmall),
                        Text(
                            '${l.username ?? 'system'} · ${_fmt(l.createdAt)}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );

  IconData _iconFor(String action) {
    if (action.contains('login')) return Icons.login;
    if (action.contains('predict')) return Icons.analytics_outlined;
    if (action.contains('patient')) return Icons.person_outline;
    if (action.contains('user')) return Icons.manage_accounts_outlined;
    return Icons.circle_outlined;
  }

  String _fmt(String iso) {
    try {
      return DateFormat('d MMM, HH:mm:ss')
          .format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }
}

class _NewUserSheet extends StatefulWidget {
  const _NewUserSheet();
  @override
  State<_NewUserSheet> createState() => _NewUserSheetState();
}

class _NewUserSheetState extends State<_NewUserSheet> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _fullName = TextEditingController();
  final _password = TextEditingController();
  String _role = 'practitioner';
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _fullName.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AppState>().api.createUser({
        'username': _username.text.trim(),
        'full_name': _fullName.text.trim(),
        'password': _password.text,
        'role': _role,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg),
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New user', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.base),
            TextFormField(
              controller: _fullName,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _username,
              decoration: const InputDecoration(labelText: 'Username'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Temporary password'),
              validator: (v) =>
                  (v == null || v.length < 6) ? 'Min 6 characters' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'practitioner', label: Text('Practitioner')),
                ButtonSegment(
                    value: 'administrator', label: Text('Administrator')),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Create user'),
            ),
          ],
        ),
      ),
    );
  }
}
