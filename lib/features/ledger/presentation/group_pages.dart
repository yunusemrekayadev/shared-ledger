import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/preferences.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/ledger.dart';
import 'controller.dart';
import 'widgets.dart';

class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({required this.create, super.key});
  final bool create;

  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _members = TextEditingController();
  final _code = TextEditingController();
  String _currency = 'TRY';

  List<String> get _names => _members.text
      .split('\n')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  @override
  void dispose() {
    _name.dispose();
    _members.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final controller = ref.read(ledgerProvider.notifier);
    final success = widget.create
        ? await controller.create(
            NewGroup(_name.text.trim(), _currency, _names),
          )
        : await controller.join(_code.text.trim());
    if (mounted &&
        (success || ref.read(ledgerProvider).session?.pending != null)) {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = AppLocalizations.of(context)!;
    final state = ref.watch(ledgerProvider);
    final action = widget.create ? text.createGroup : text.joinGroup;
    return Scaffold(
      appBar: AppBar(title: Text(action), leading: _back(context)),
      body: Form(
        key: _form,
        child: PageBody(
          children: [
            if (state.issue case final issue?)
              StatusCard(issueText(text, issue)),
            if (widget.create) ...[
              SectionCard(
                icon: Icons.groups_outlined,
                title: text.groupDetails,
                children: [
                  TextFormField(
                    key: const Key('group-name'),
                    controller: _name,
                    maxLength: 60,
                    decoration: InputDecoration(
                      labelText: text.groupName,
                      counterText: '',
                    ),
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? text.invalidName : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('group-members'),
                    controller: _members,
                    maxLength: 272,
                    minLines: 4,
                    maxLines: 8,
                    decoration: InputDecoration(
                      labelText: text.members,
                      helperText: text.membersHint,
                      alignLabelWithHint: true,
                      counterText: '',
                    ),
                    validator: (value) {
                      final names = _names;
                      return names.length < 2 ||
                              names.length > 8 ||
                              names.any((name) => name.length > 32) ||
                              names
                                      .map((name) => name.toLowerCase())
                                      .toSet()
                                      .length !=
                                  names.length
                          ? text.invalidMembers
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: InputDecoration(
                      labelText: text.currency,
                      prefixIcon: const Icon(Icons.currency_exchange_rounded),
                    ),
                    borderRadius: BorderRadius.circular(16),
                    items: [
                      for (final currency in currencies)
                        DropdownMenuItem(
                          value: currency,
                          child: Text(currency),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _currency = value);
                    },
                  ),
                ],
              ),
            ] else ...[
              SectionCard(
                icon: Icons.key_rounded,
                title: text.joinCode,
                children: [
                  Text(text.pasteHint),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('join-code'),
                    controller: _code,
                    autocorrect: false,
                    enableSuggestions: false,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: text.joinCode,
                      prefixIcon: const Icon(Icons.vpn_key_outlined),
                    ),
                    validator: (value) =>
                        validKey((value ?? '').trim()) ? null : text.auth,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            if (state.busy)
              LinearProgressIndicator(semanticsLabel: text.loading),
            FilledButton(
              key: const Key('group-submit'),
              style: FilledButton.styleFrom(minimumSize: const Size(64, 54)),
              onPressed: state.busy || !state.protected ? null : _submit,
              child: Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = AppLocalizations.of(context)!;
    final appearance = ref.watch(appearanceProvider);
    final settings = ref.read(appearanceProvider.notifier);
    final state = ref.watch(ledgerProvider);
    final controller = ref.read(ledgerProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: Text(text.settings), leading: _back(context)),
      body: PageBody(
        children: [
          SectionCard(
            icon: Icons.tune_rounded,
            title: text.preferences,
            children: [
              DropdownButtonFormField<ThemeMode>(
                initialValue: appearance.theme,
                decoration: InputDecoration(
                  labelText: text.appearance,
                  prefixIcon: const Icon(Icons.palette_outlined),
                ),
                borderRadius: BorderRadius.circular(16),
                items: [
                  DropdownMenuItem(
                    value: ThemeMode.system,
                    child: Text(text.system),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.light,
                    child: Text(text.light),
                  ),
                  DropdownMenuItem(
                    value: ThemeMode.dark,
                    child: Text(text.dark),
                  ),
                ],
                onChanged: (value) async {
                  if (value != null &&
                      !await settings.setTheme(value) &&
                      context.mounted) {
                    _toast(context, text.storage);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: appearance.language,
                decoration: InputDecoration(
                  labelText: text.language,
                  prefixIcon: const Icon(Icons.translate_rounded),
                ),
                borderRadius: BorderRadius.circular(16),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'tr', child: Text('Türkçe')),
                ],
                onChanged: (value) async {
                  if (value != null &&
                      !await settings.setLanguage(value) &&
                      context.mounted) {
                    _toast(context, text.storage);
                  }
                },
              ),
            ],
          ),
          if (controller.demo)
            SectionCard(
              icon: Icons.science_outlined,
              title: text.demoTools,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.wifi_off_rounded),
                  title: Text(text.simulateOffline),
                  value: !state.fresh && state.issue == LedgerIssue.unavailable,
                  onChanged: state.busy ? null : controller.offline,
                ),
              ],
            )
          else if (state.session case final session?) ...[
            if (session.ledger != null) ...[
              SectionTitle(text.joinCode),
              Text(text.codeExplainer),
              const SizedBox(height: 9),
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_outlined),
                label: Text(text.copyCode),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: session.token));
                  if (context.mounted) _toast(context, text.codeCopied);
                },
              ),
            ],
            const SizedBox(height: 12),
            TextButton(
              onPressed: state.busy || session.pending != null
                  ? null
                  : () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text(text.leaveGroup),
                          content: Text(text.leaveExplainer),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text(text.cancel),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(text.disconnect),
                            ),
                          ],
                        ),
                      );
                      if (confirmed != true || !context.mounted) return;
                      final left = await controller.leave();
                      if (context.mounted) {
                        if (left) {
                          context.go('/');
                        } else {
                          _toast(context, text.storage);
                        }
                      }
                    },
              child: Text(text.leaveGroup),
            ),
          ],
        ],
      ),
    );
  }
}

BackButton _back(BuildContext context) => BackButton(
  onPressed: () {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  },
);

void _toast(BuildContext context, String label) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
}
