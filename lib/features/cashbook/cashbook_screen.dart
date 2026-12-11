import 'package:flutter/material.dart';
import '../../data/database_helper.dart';
import '../../domain/financial_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

class CashbookScreen extends StatefulWidget {
  final bool isTelugu;
  const CashbookScreen({super.key, required this.isTelugu});

  @override
  State<CashbookScreen> createState() => _CashbookScreenState();
}

class _CashbookScreenState extends State<CashbookScreen> {
  Map<String, int> _summary = {
    'collectionsPaise': 0,
    'cashPaise': 0,
    'upiPaise': 0,
    'bankPaise': 0,
    'payoutObligationsPaise': 0,
    'payoutsPaidPaise': 0,
    'payoutsPendingPaise': 0,
    'commissionPaise': 0,
    'expensesPaise': 0,
  };
  List<Map<String, dynamic>> _expenses = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final summary = await DatabaseHelper.instance.getCashbookSummaryPaise();
    final expenses = await DatabaseHelper.instance.getExpenses();
    if (mounted) {
      setState(() {
        _summary = summary;
        _expenses = expenses;
      });
    }
  }

  Future<void> _showAddExpenseSheet() async {
    final titleCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String category = 'Office';
    String mode = 'Cash';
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isTelugu ? 'ఖర్చు నమోదు చేయండి' : 'Add Business Expense',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration: InputDecoration(
                  labelText: isTelugu ? 'ఖర్చు వివరం' : 'Expense Title',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isTelugu ? 'మొత్తం (₹)' : 'Amount (₹)',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: InputDecoration(
                  labelText: isTelugu ? 'వర్గం' : 'Category',
                ),
                items: const [
                  DropdownMenuItem(value: 'Office', child: Text('Office')),
                  DropdownMenuItem(value: 'Travel', child: Text('Travel')),
                  DropdownMenuItem(value: 'Tea/Snacks', child: Text('Tea / Snacks')),
                  DropdownMenuItem(value: 'Other', child: Text('Other')),
                ],
                onChanged: (v) => setModalState(() => category = v ?? 'Office'),
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'Cash', label: Text('Cash')),
                  ButtonSegment(value: 'UPI', label: Text('UPI')),
                  ButtonSegment(value: 'Bank', label: Text('Bank')),
                ],
                selected: {mode},
                onSelectionChanged: (s) => setModalState(() => mode = s.first),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  final amt = double.tryParse(amountCtrl.text) ?? 0;
                  if (titleCtrl.text.trim().isEmpty || amt <= 0) return;
                  await DatabaseHelper.instance.insertExpense(
                    title: titleCtrl.text,
                    category: category,
                    amount: amt,
                    paymentMode: mode,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                },
                child: Text(isTelugu ? 'సేవ్ చేయండి' : 'Save Expense'),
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
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            Text(
              isTelugu
                  ? 'ఆర్థిక నియంత్రణ కేంద్రం (వేరువేరు నిల్వలు)'
                  : 'Financial Control Centre',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              isTelugu
                  ? 'సభ్యుల డబ్బు, బహుమతి చెల్లింపులు మరియు నిర్వాహకుడి ఆదాయం వేరుగా ఉంచబడతాయి.'
                  : 'Member funds, payout obligations, and host income are strictly separated.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.5,
              children: [
                _BalanceCard(
                  label: isTelugu ? 'సభ్యుల వసూళ్లు' : 'Member Collections',
                  amount: FinancialEngine.formatPaise(
                      _summary['collectionsPaise'] ?? 0),
                  color: AppColors.success,
                ),
                _BalanceCard(
                  label: isTelugu ? 'బహుమతి బాధ్యత' : 'Payout Obligations',
                  amount: FinancialEngine.formatPaise(
                      _summary['payoutObligationsPaise'] ?? 0),
                  color: AppColors.warning,
                ),
                _BalanceCard(
                  label: isTelugu ? 'చెల్లించిన బహుమతులు' : 'Completed Payouts',
                  amount: FinancialEngine.formatPaise(
                      _summary['payoutsPaidPaise'] ?? 0),
                  color: Theme.of(context).colorScheme.primary,
                ),
                _BalanceCard(
                  label: isTelugu ? 'పెండింగ్ బహుమతులు' : 'Pending Payouts',
                  amount: FinancialEngine.formatPaise(
                      _summary['payoutsPendingPaise'] ?? 0),
                  color: AppColors.error,
                ),
                _BalanceCard(
                  label: isTelugu ? 'ఫోర్‌మ్యాన్ కమిషన్' : 'Host Commission',
                  amount: FinancialEngine.formatPaise(
                      _summary['commissionPaise'] ?? 0),
                  color: AppColors.success,
                ),
                _BalanceCard(
                  label: isTelugu ? 'నిర్వహణ ఖర్చులు' : 'Business Expenses',
                  amount: FinancialEngine.formatPaise(
                      _summary['expensesPaise'] ?? 0),
                  color: AppColors.error,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isTelugu ? 'చెల్లింపు విధానాల వారీగా' : 'Collections by Mode',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Cash: ${FinancialEngine.formatPaise(_summary['cashPaise'] ?? 0)}'),
                        Text('UPI: ${FinancialEngine.formatPaise(_summary['upiPaise'] ?? 0)}'),
                        Text('Bank: ${FinancialEngine.formatPaise(_summary['bankPaise'] ?? 0)}'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Text(
              isTelugu ? 'ఇటీవలి ఖర్చులు' : 'Operating Expenses',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_expenses.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Center(
                  child: Text(
                    isTelugu ? 'ఇంకా ఖర్చులు లేవు.' : 'No expenses recorded yet.',
                  ),
                ),
              )
            else
              ..._expenses.map((e) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(e['title'] ?? ''),
                      subtitle: Text(
                        '${e['category']} • ${e['payment_mode']} • ${(e['expense_date'] as String).substring(0, 10)}',
                      ),
                      trailing: Text(
                        FinancialEngine.formatPaise(
                            (e['amount_paise'] as num).toInt()),
                        style: AppTypography.financialAmount(context,
                            fontSize: 16),
                      ),
                    ),
                  )),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddExpenseSheet,
        child: const Icon(Icons.receipt_long),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  final String label;
  final String amount;
  final Color color;

  const _BalanceCard({
    required this.label,
    required this.amount,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              amount,
              style: AppTypography.financialAmount(context, fontSize: 19),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
