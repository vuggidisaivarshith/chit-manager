import 'package:flutter/material.dart';
import '../data/database_helper.dart';
import '../domain/financial_engine.dart';
import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';

class DashboardScreen extends StatefulWidget {
  final bool isTelugu;
  final VoidCallback onGoToCollect;
  final VoidCallback onGoToMembers;
  final VoidCallback onGoToGroups;

  const DashboardScreen({
    super.key,
    required this.isTelugu,
    required this.onGoToCollect,
    required this.onGoToMembers,
    required this.onGoToGroups,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _stats = {
    'activeGroups': 0,
    'totalMembers': 0,
    'todayCollectionPaise': 0,
    'monthCollectionPaise': 0,
    'totalCollectedPaise': 0,
    'totalOutstandingPaise': 0,
    'overdueMembersCount': 0,
    'pendingPayoutsPaise': 0,
    'pendingPayoutsCount': 0,
  };
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _recent = [];
  String? _selectedGroupId;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    final groups = await DatabaseHelper.instance.getChitGroups();
    final stats = await DatabaseHelper.instance
        .getDashboardStats(groupId: _selectedGroupId);
    final recent = await DatabaseHelper.instance
        .getRecentCollections(groupId: _selectedGroupId, limit: 5);
    if (mounted) {
      setState(() {
        _groups = groups;
        _stats = stats;
        _recent = recent;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return RefreshIndicator(
      onRefresh: _loadStats,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.t('namaskaram', isTelugu),
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppStrings.t('overview', isTelugu),
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.offline_pin,
                        size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 4),
                    Text(
                      AppStrings.t('offline_badge', isTelugu),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            initialValue: _selectedGroupId,
            decoration: InputDecoration(
              isDense: true,
              labelText: isTelugu ? 'చిట్టీ గ్రూప్ ఫిల్టర్' : 'Filter by Group',
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(isTelugu ? 'అన్ని చిట్టీ గ్రూపులు' : 'All Chit Groups'),
              ),
              ..._groups.map((g) => DropdownMenuItem<String?>(
                    value: g['id'] as String,
                    child: Text('${g['name']}'),
                  )),
            ],
            onChanged: (v) {
              _selectedGroupId = v;
              _loadStats();
            },
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [
              _StatCard(
                label: AppStrings.t('active_groups', isTelugu),
                value: '${_stats['activeGroups']}',
                icon: Icons.layers_outlined,
                color: theme.colorScheme.primary,
              ),
              _StatCard(
                label: AppStrings.t('total_members', isTelugu),
                value: '${_stats['totalMembers']}',
                icon: Icons.people_outline,
                color: theme.colorScheme.secondary,
              ),
              _StatCard(
                label: AppStrings.t('today_collection', isTelugu),
                value: FinancialEngine.formatPaise(
                    (_stats['todayCollectionPaise'] as num?)?.toInt() ?? 0),
                icon: Icons.currency_rupee,
                color: AppColors.success,
              ),
              _StatCard(
                label: isTelugu ? 'ఈ నెల వసూలు' : 'This Month',
                value: FinancialEngine.formatPaise(
                    (_stats['monthCollectionPaise'] as num?)?.toInt() ?? 0),
                icon: Icons.calendar_today_outlined,
                color: isDark ? AppColors.darkCta : AppColors.lightPrimary,
              ),
              _StatCard(
                label: isTelugu ? 'మొత్తం బకాయి' : 'Outstanding Dues',
                value: FinancialEngine.formatPaise(
                    (_stats['totalOutstandingPaise'] as num?)?.toInt() ?? 0),
                icon: Icons.pending_actions_outlined,
                color: AppColors.warning,
              ),
              _StatCard(
                label: isTelugu ? 'గడువు దాటిన సభ్యులు' : 'Overdue Members',
                value: '${_stats['overdueMembersCount'] ?? 0}',
                icon: Icons.warning_amber_rounded,
                color: AppColors.error,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.emoji_events_outlined,
                  color: AppColors.warning),
              title: Text(isTelugu ? 'పెండింగ్ బహుమతి చెల్లింపులు' : 'Pending Prize Payouts'),
              subtitle: Text(
                '${_stats['pendingPayoutsCount'] ?? 0} ${isTelugu ? 'పెండింగ్' : 'pending'}',
              ),
              trailing: Text(
                FinancialEngine.formatPaise(
                    (_stats['pendingPayoutsPaise'] as num?)?.toInt() ?? 0),
                style: AppTypography.financialAmount(context, fontSize: 18),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            AppStrings.t('quick_actions', isTelugu),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: widget.onGoToCollect,
            icon: const Icon(Icons.add_card),
            label: Text(AppStrings.t('collect_payment', isTelugu)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: widget.onGoToMembers,
                  icon: const Icon(Icons.person_add_alt_1),
                  label: Text(AppStrings.t('add_member', isTelugu)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: widget.onGoToGroups,
                  icon: const Icon(Icons.group_add),
                  label: Text(AppStrings.t('create_chit', isTelugu)),
                ),
              ),
            ],
          ),
          if (_recent.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              AppStrings.t('recent_collections', isTelugu),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ..._recent.map((c) => Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    dense: true,
                    title: Text('${c['member_name'] ?? ''}'),
                    subtitle: Text(
                        '${c['group_name'] ?? ''} • ${c['payment_mode']} • ${c['receipt_number'] ?? ''}'),
                    trailing: Text(
                      FinancialEngine.formatPaise(
                          (c['amount_paise'] as num).toInt()),
                      style:
                          AppTypography.financialAmount(context, fontSize: 15),
                    ),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icon, color: color, size: 22),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: AppTypography.financialAmount(context, fontSize: 20),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
