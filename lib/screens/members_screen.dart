import 'package:flutter/material.dart';
import '../data/database_helper.dart';
import '../data/repositories/chit_repository.dart';
import '../features/ledger/member_ledger_screen.dart';
import '../l10n/app_strings.dart';
import '../theme/design_tokens.dart';

class MembersScreen extends StatefulWidget {
  final bool isTelugu;
  const MembersScreen({super.key, required this.isTelugu});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  List<Map<String, dynamic>> _members = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final rows = await DatabaseHelper.instance.getMembers(_query);
    if (mounted) setState(() => _members = rows);
  }

  Future<void> _showAddMemberDialog() async {
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final villageCtrl = TextEditingController();
    final nomineeCtrl = TextEditingController();
    final isTelugu = widget.isTelugu;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppStrings.t('add_member', isTelugu),
                  style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                    labelText: AppStrings.t('member_name', isTelugu)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: mobileCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                    labelText: AppStrings.t('mobile', isTelugu)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: villageCtrl,
                decoration: InputDecoration(
                    labelText: AppStrings.t('village', isTelugu)),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nomineeCtrl,
                decoration: InputDecoration(
                    labelText: AppStrings.t('nominee', isTelugu)),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  if (nameCtrl.text.trim().isEmpty ||
                      mobileCtrl.text.trim().isEmpty) {
                    return;
                  }
                  final dups = await ChitRepository.instance
                      .findPotentialDuplicateMembers(
                    name: nameCtrl.text,
                    mobile: mobileCtrl.text,
                  );
                  if (dups.isNotEmpty && ctx.mounted) {
                    final proceed = await showDialog<bool>(
                      context: ctx,
                      builder: (dCtx) => AlertDialog(
                        title: Text(isTelugu
                            ? 'నకిలీ సభ్యుని హెచ్చరిక'
                            : 'Possible Duplicate Member'),
                        content: Text(
                          isTelugu
                              ? '${dups.first['name']} (${dups.first['mobile']}) పేరుతో ఇప్పటికే సభ్యుడు ఉన్నారు. అయినా కొత్త ప్రొఫైల్ చేయాలా?'
                              : 'A member "${dups.first['name']}" (${dups.first['mobile']}) already exists. Create a duplicate profile anyway?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: Text(AppStrings.t('cancel', isTelugu)),
                          ),
                          ElevatedButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: Text(isTelugu ? 'అయినా సేవ్ చేయి' : 'Save Anyway'),
                          ),
                        ],
                      ),
                    );
                    if (proceed != true) return;
                  }

                  await DatabaseHelper.instance.insertMember(
                    name: nameCtrl.text,
                    mobile: mobileCtrl.text,
                    village: villageCtrl.text,
                    nomineeName: nomineeCtrl.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadMembers();
                },
                child: Text(AppStrings.t('save', isTelugu)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: TextField(
              onChanged: (v) {
                _query = v;
                _loadMembers();
              },
              decoration: InputDecoration(
                hintText: AppStrings.t('search_members', isTelugu),
                prefixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: _members.isEmpty
                ? Center(child: Text(AppStrings.t('no_members', isTelugu)))
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                    itemCount: _members.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final m = _members[i];
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              (m['name'] as String).isNotEmpty
                                  ? (m['name'] as String)[0].toUpperCase()
                                  : '?',
                            ),
                          ),
                          title: Text('${m['name'] ?? ''} (${m['member_code'] ?? ''})'),
                          subtitle: Text(
                            '${m['mobile'] ?? ''}${(m['village'] ?? '').toString().isNotEmpty ? ' • ${m['village']}' : ''}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MemberLedgerScreen(
                                member: m,
                                isTelugu: isTelugu,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddMemberDialog,
        child: const Icon(Icons.person_add),
      ),
    );
  }
}
