import 'package:flutter/material.dart';
import '../../data/database_helper.dart';
import '../../data/repositories/chit_repository.dart';
import '../../domain/financial_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

class GroupDetailScreen extends StatefulWidget {
  final Map<String, dynamic> group;
  final bool isTelugu;

  const GroupDetailScreen({
    super.key,
    required this.group,
    required this.isTelugu,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  List<Map<String, dynamic>> _memberships = [];
  late String _status;

  @override
  void initState() {
    super.initState();
    _status = (widget.group['status'] as String?) ?? 'active';
    _load();
  }

  Future<void> _load() async {
    final rows = await ChitRepository.instance
        .getGroupMemberships(widget.group['id'] as String);
    if (mounted) setState(() => _memberships = rows);
  }

  Future<void> _showEnrollSheet() async {
    final allMembers = await DatabaseHelper.instance.getMembers();
    final enrolledIds = _memberships.map((m) => m['member_id']).toSet();
    final available =
        allMembers.where((m) => !enrolledIds.contains(m['id'])).toList();
    if (!mounted) return;

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.isTelugu
              ? 'చేర్చడానికి సభ్యులు అందుబాటులో లేరు.'
              : 'All existing members are already enrolled, or add a new member first.'),
        ),
      );
      return;
    }

    String selectedMemberId = available.first['id'] as String;
    final ticketCtrl =
        TextEditingController(text: '${_memberships.length + 1}');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.isTelugu ? 'సభ్యుడిని చేర్చండి' : 'Enroll Subscriber',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedMemberId,
                decoration: InputDecoration(
                  labelText: widget.isTelugu ? 'సభ్యుడు' : 'Select Member',
                ),
                items: available
                    .map((m) => DropdownMenuItem(
                          value: m['id'] as String,
                          child: Text('${m['name']} (${m['mobile']})'),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setModalState(() => selectedMemberId = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ticketCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: widget.isTelugu ? 'టికెట్ నంబర్' : 'Ticket Number',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  final ticket = int.tryParse(ticketCtrl.text) ?? 0;
                  if (ticket <= 0) return;
                  try {
                    await ChitRepository.instance.enrollMemberInGroup(
                      groupId: widget.group['id'] as String,
                      memberId: selectedMemberId,
                      ticketNumber: ticket,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _load();
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('Error: $e')),
                      );
                    }
                  }
                },
                child: Text(widget.isTelugu ? 'చేర్చండి' : 'Enroll & Generate Schedule'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.group;
    final isTelugu = widget.isTelugu;
    final totalPaise = (g['total_amount_paise'] as num?)?.toInt() ?? 0;
    final instPaise = (g['monthly_instalment_paise'] as num?)?.toInt() ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text('${g['name']} (${g['group_code'] ?? ''})'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        FinancialEngine.formatPaise(totalPaise),
                        style: AppTypography.financialAmount(context,
                            fontSize: 24),
                      ),
                      DropdownButton<String>(
                        value: _status,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 'draft', child: Text('Draft')),
                          DropdownMenuItem(
                              value: 'pending_docs',
                              child: Text('Pending Docs')),
                          DropdownMenuItem(
                              value: 'active', child: Text('Active')),
                          DropdownMenuItem(
                              value: 'suspended', child: Text('Suspended')),
                          DropdownMenuItem(
                              value: 'completed', child: Text('Completed')),
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          await ChitRepository.instance.updateGroupStatus(
                            groupId: g['id'] as String,
                            newStatus: v,
                          );
                          setState(() => _status = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${FinancialEngine.formatPaise(instPaise)}/mo • ${g['duration_months']} months • ${_memberships.length}/${g['member_count']} subscribers',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Due day: ${g['due_day'] ?? 5} • Auction day: ${g['auction_day'] ?? 10} • Rule: ${g['commission_basis'] ?? 'gross_amount'}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            isTelugu ? 'సభ్యుల జాబితా' : 'Enrolled Subscribers',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_memberships.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  isTelugu
                      ? 'ఇంకా సభ్యులు చేరలేదు. + నొక్కి చేర్చండి.'
                      : 'No subscribers yet. Tap + to enroll a member.',
                ),
              ),
            )
          else
            ..._memberships.map((m) {
              final exp = (m['total_expected_paise'] as num?)?.toInt() ?? 0;
              final paid = (m['total_paid_paise'] as num?)?.toInt() ?? 0;
              final won = (m['has_won_prize'] as num?)?.toInt() == 1;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text('#${m['ticket_number']}'),
                  ),
                  title: Text('${m['member_name']}'),
                  subtitle: Text(
                    '${m['member_mobile']} • Paid ${FinancialEngine.formatPaise(paid)} / ${FinancialEngine.formatPaise(exp)}',
                  ),
                  trailing: won
                      ? const Chip(
                          label: Text('PRISED', style: TextStyle(fontSize: 10)),
                        )
                      : null,
                ),
              );
            }),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showEnrollSheet,
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(isTelugu ? 'సభ్యుడిని చేర్చండి' : 'Enroll'),
      ),
    );
  }
}
