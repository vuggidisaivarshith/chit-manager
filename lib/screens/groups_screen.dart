import 'package:flutter/material.dart';
import '../../data/database_helper.dart';
import '../../domain/financial_engine.dart';
import '../../features/groups/group_detail_screen.dart';
import '../../l10n/app_strings.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

class GroupsScreen extends StatefulWidget {
  final bool isTelugu;
  const GroupsScreen({super.key, required this.isTelugu});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  List<Map<String, dynamic>> _groups = [];

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    final rows = await DatabaseHelper.instance.getChitGroups();
    if (mounted) setState(() => _groups = rows);
  }

  Future<void> _showCreateGroupDialog() async {
    final nameCtrl = TextEditingController();
    final totalCtrl = TextEditingController();
    final countCtrl = TextEditingController(text: '20');
    final instCtrl = TextEditingController();
    final durCtrl = TextEditingController(text: '20');
    final commCtrl = TextEditingController(text: '5');
    final dueDayCtrl = TextEditingController(text: '5');
    final auctionDayCtrl = TextEditingController(text: '10');
    String commissionBasis = 'gross_amount';
    String dividendRounding = 'floor_to_rupee';
    String status = 'active';
    final isTelugu = widget.isTelugu;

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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppStrings.t('create_chit', isTelugu),
                    style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                      labelText: AppStrings.t('group_name', isTelugu)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: totalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: AppStrings.t('total_amount', isTelugu)),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: countCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: AppStrings.t('member_count', isTelugu)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: durCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: AppStrings.t('duration', isTelugu)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: instCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText:
                                AppStrings.t('monthly_instalment', isTelugu)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: commCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: AppStrings.t('commission', isTelugu)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dueDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isTelugu ? 'గడువు తేదీ' : 'Due Day (1-28)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: auctionDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: isTelugu ? 'వేలం తేదీ' : 'Auction Day',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: commissionBasis,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'కమిషన్ విధానం' : 'Commission Rule',
                  ),
                  items: const [
                    DropdownMenuItem(
                        value: 'gross_amount',
                        child: Text('On Gross Chit Value')),
                    DropdownMenuItem(
                        value: 'bid_discount',
                        child: Text('On Bid Discount Amount')),
                  ],
                  onChanged: (v) =>
                      setModalState(() => commissionBasis = v ?? 'gross_amount'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'స్థితి' : 'Operational Status',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('Draft')),
                    DropdownMenuItem(
                        value: 'pending_docs', child: Text('Pending Docs')),
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                  ],
                  onChanged: (v) =>
                      setModalState(() => status = v ?? 'active'),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    final total = double.tryParse(totalCtrl.text) ?? 0;
                    final inst = double.tryParse(instCtrl.text) ?? 0;
                    if (nameCtrl.text.trim().isEmpty ||
                        total <= 0 ||
                        inst <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Please enter Group Name, Total Value, and Monthly Instalment'),
                        ),
                      );
                      return;
                    }
                    try {
                      await DatabaseHelper.instance.insertChitGroup(
                        name: nameCtrl.text,
                        totalAmount: total,
                        memberCount: int.tryParse(countCtrl.text) ?? 20,
                        monthlyInstalment: inst,
                        durationMonths: int.tryParse(durCtrl.text) ?? 20,
                        commissionPercent: double.tryParse(commCtrl.text) ?? 5,
                        commissionBasis: commissionBasis,
                        dividendRounding: dividendRounding,
                        dueDay: (int.tryParse(dueDayCtrl.text) ?? 5).clamp(1, 28),
                        auctionDay:
                            (int.tryParse(auctionDayCtrl.text) ?? 10).clamp(1, 28),
                        status: status,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      _loadGroups();
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(content: Text('Failed to save group: $e')),
                        );
                      }
                    }
                  },
                  child: Text(AppStrings.t('save', isTelugu)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    return Scaffold(
      body: _groups.isEmpty
          ? Center(child: Text(AppStrings.t('no_groups', isTelugu)))
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: _groups.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final g = _groups[i];
                final totalPaise =
                    (g['total_amount_paise'] as num?)?.toInt() ?? 0;
                final instPaise =
                    (g['monthly_instalment_paise'] as num?)?.toInt() ?? 0;
                return Card(
                  child: ListTile(
                    title: Text('${g['name']} (${g['group_code'] ?? ''})'),
                    subtitle: Text(
                      '${g['member_count']} members • ${g['duration_months']}m • ${FinancialEngine.formatPaise(instPaise)}/mo • ${g['status']}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          FinancialEngine.formatPaise(totalPaise),
                          style: AppTypography.financialAmount(context,
                              fontSize: 16),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              GroupDetailScreen(group: g, isTelugu: isTelugu),
                        ),
                      );
                      _loadGroups();
                    },
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showCreateGroupDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
