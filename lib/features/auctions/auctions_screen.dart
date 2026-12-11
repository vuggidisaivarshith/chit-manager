import 'package:flutter/material.dart';
import '../../data/database_helper.dart';
import '../../data/repositories/chit_repository.dart';
import '../../domain/financial_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

class AuctionsScreen extends StatefulWidget {
  final bool isTelugu;
  const AuctionsScreen({super.key, required this.isTelugu});

  @override
  State<AuctionsScreen> createState() => _AuctionsScreenState();
}

class _AuctionsScreenState extends State<AuctionsScreen> {
  List<Map<String, dynamic>> _auctions = [];
  List<Map<String, dynamic>> _payouts = [];
  List<Map<String, dynamic>> _groups = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auctions = await DatabaseHelper.instance.getAuctions();
    final payouts = await ChitRepository.instance.getPrizePayouts();
    final groups = await DatabaseHelper.instance.getChitGroups();
    if (mounted) {
      setState(() {
        _auctions = auctions;
        _payouts = payouts;
        _groups = groups;
      });
    }
  }

  Future<void> _showRecordAuctionSheet() async {
    if (_groups.isEmpty) return;
    String groupId = _groups.first['id'] as String;
    List<Map<String, dynamic>> eligible =
        await ChitRepository.instance.getEligibleAuctionSubscribers(groupId);
    if (!mounted) return;

    String? winnerMembershipId =
        eligible.isNotEmpty ? eligible.first['id'] as String : null;
    final monthCtrl = TextEditingController(text: '1');
    final bidCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final List<Map<String, dynamic>> recordedBids = [];
    final isTelugu = widget.isTelugu;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final group = _groups.firstWhere((g) => g['id'] == groupId);
          final grossPaise = (group['total_amount_paise'] as num).toInt();
          final count = (group['member_count'] as num).toInt();
          final commBps = (group['commission_bps'] as num).toInt();
          final commBasis = group['commission_basis'] == 'bid_discount'
              ? CommissionBasis.bidDiscount
              : CommissionBasis.grossAmount;
          final rounding = group['dividend_rounding'] == 'exact_paise'
              ? DividendRounding.exactPaise
              : DividendRounding.floorToRupee;

          final bidRupees = double.tryParse(bidCtrl.text) ?? 0;
          final bidPaise = FinancialEngine.rupeesToPaise(bidRupees);

          AuctionCalculationResult? calc;
          if (bidPaise > 0 && bidPaise <= grossPaise) {
            calc = FinancialEngine.calculateAuction(
              grossAmountPaise: grossPaise,
              bidDiscountPaise: bidPaise,
              totalSubscribers: count,
              eligibleSubscribers: eligible.length,
              config: AuctionRuleConfig(
                commissionBasis: commBasis,
                commissionBasisPoints: commBps,
                dividendRounding: rounding,
              ),
            );
          }

          return Padding(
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
                  Text(
                    isTelugu ? 'వేలం నమోదు చేయండి' : 'Record Agreement Auction',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: groupId,
                    decoration: InputDecoration(
                      labelText: isTelugu ? 'చిట్టీ గ్రూప్' : 'Chit Group',
                    ),
                    items: _groups
                        .map((g) => DropdownMenuItem(
                              value: g['id'] as String,
                              child: Text('${g['name']}'),
                            ))
                        .toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      final nextEligible = await ChitRepository.instance
                          .getEligibleAuctionSubscribers(v);
                      setModalState(() {
                        groupId = v;
                        eligible = nextEligible;
                        winnerMembershipId = nextEligible.isNotEmpty
                            ? nextEligible.first['id'] as String
                            : null;
                        recordedBids.clear();
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  if (eligible.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        isTelugu
                            ? 'ఈ గ్రూప్‌లో అర్హత ఉన్న సభ్యులు లేరు (ముందు సభ్యులను చేర్చండి).'
                            : 'No eligible (non-winning) subscribers enrolled in this group.',
                        style: const TextStyle(color: AppColors.error),
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: winnerMembershipId,
                      decoration: InputDecoration(
                        labelText: isTelugu
                            ? 'విజేత (అర్హత గల సభ్యుడు)'
                            : 'Winning Eligible Subscriber',
                      ),
                      items: eligible
                          .map((m) => DropdownMenuItem(
                                value: m['id'] as String,
                                child: Text(
                                    '#${m['ticket_number']} ${m['member_name']}'),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setModalState(() => winnerMembershipId = v),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: monthCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: isTelugu ? 'వేలం #' : 'Auction #',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: bidCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModalState(() {}),
                          decoration: InputDecoration(
                            labelText: isTelugu
                                ? 'తగ్గింపు మొత్తం (₹)'
                                : 'Winning Bid Discount (₹)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (winnerMembershipId != null && bidPaise > 0)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () {
                          setModalState(() {
                            recordedBids.add({
                              'membership_id': winnerMembershipId,
                              'bid_discount_paise': bidPaise,
                            });
                          });
                        },
                        icon: const Icon(Icons.add),
                        label: Text(isTelugu
                            ? 'బిడ్ జాబితాలో చేర్చు (${recordedBids.length})'
                            : 'Log Bid (${recordedBids.length})'),
                      ),
                    ),
                  if (calc != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            _BreakdownRow(
                              'Commission (${commBps / 100}% on ${commBasis.name})',
                              FinancialEngine.formatPaise(
                                  calc.foremanCommissionPaise),
                            ),
                            _BreakdownRow(
                              isTelugu
                                  ? 'సభ్యుల డివిడెండ్'
                                  : 'Dividend / Member',
                              FinancialEngine.formatPaise(
                                  calc.dividendPerMemberPaise),
                            ),
                            const Divider(),
                            _BreakdownRow(
                              isTelugu
                                  ? 'విజేతకు చెల్లింపు'
                                  : 'Net Winner Payout',
                              FinancialEngine.formatPaise(
                                  calc.netWinnerPayoutPaise),
                              bold: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(
                      labelText: isTelugu ? 'సమావేశ గమనికలు' : 'Meeting Notes',
                    ),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: (winnerMembershipId == null || calc == null)
                        ? null
                        : () async {
                            try {
                              await ChitRepository.instance.recordAuctionAtomic(
                                groupId: groupId,
                                winningMembershipId: winnerMembershipId!,
                                auctionNumber: int.tryParse(monthCtrl.text) ?? 1,
                                bidDiscountPaise: bidPaise,
                                ruleConfig: AuctionRuleConfig(
                                  commissionBasis: commBasis,
                                  commissionBasisPoints: commBps,
                                  dividendRounding: rounding,
                                ),
                                bids: recordedBids,
                                meetingNotes: notesCtrl.text,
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
                    child: Text(
                        isTelugu ? 'నిర్ధారించి సేవ్ చేయి' : 'Confirm & Finalize Auction'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showPayoutSheet(Map<String, dynamic> p) async {
    final payablePaise = (p['net_payable_paise'] as num).toInt();
    final paidPaise = (p['paid_paise'] as num).toInt();
    final remPaise = (payablePaise - paidPaise).clamp(0, payablePaise);
    final amtCtrl = TextEditingController(text: '${remPaise ~/ 100}');
    final refCtrl = TextEditingController();
    final ackCtrl = TextEditingController();
    String mode = 'Bank';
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
                Text(
                  '${p['winner_name']} • ${p['group_name']}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                Text(
                  'Remaining Payable: ${FinancialEngine.formatPaise(remPaise)}',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'చెల్లించే మొత్తం (₹)' : 'Payout Amount (₹)',
                  ),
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
                const SizedBox(height: 10),
                TextField(
                  controller: refCtrl,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'రిఫరెన్స్ నంబర్' : 'Transaction Reference',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ackCtrl,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'రసీదు / హామీ వివరాలు' : 'Acknowledgement / Security Note',
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  onPressed: () async {
                    final amt = double.tryParse(amtCtrl.text) ?? 0;
                    if (amt <= 0) return;
                    await ChitRepository.instance.recordPrizePayoutAtomic(
                      payoutId: p['id'] as String,
                      paidAmountPaise: FinancialEngine.rupeesToPaise(amt),
                      paymentMode: mode,
                      referenceNumber: refCtrl.text,
                      acknowledgementNote: ackCtrl.text,
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _load();
                  },
                  child: Text(isTelugu ? 'చెల్లింపు నమోదు చేయి' : 'Record Payout'),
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
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: TabBar(
          tabs: [
            Tab(text: isTelugu ? 'వేలాలు' : 'Auctions'),
            Tab(text: isTelugu ? 'బహుమతి చెల్లింపులు' : 'Prize Payouts'),
          ],
        ),
        body: TabBarView(
          children: [
            _auctions.isEmpty
                ? Center(
                    child: Text(
                      isTelugu
                          ? 'ఇంకా వేలం వివరాలు లేవు. + నొక్కి నమోదు చేయండి.'
                          : 'No auctions yet. Tap + to record one.',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: _auctions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final a = _auctions[i];
                      return Card(
                        child: ListTile(
                          title: Text('${a['group_name']} • #${a['auction_number']}'),
                          subtitle: Text(
                            '${a['winner_name']} • Div: ${FinancialEngine.formatPaise((a['dividend_per_member_paise'] as num).toInt())}',
                          ),
                          trailing: Text(
                            FinancialEngine.formatPaise(
                                (a['winner_payout_paise'] as num).toInt()),
                            style: AppTypography.financialAmount(context,
                                fontSize: 16),
                          ),
                        ),
                      );
                    },
                  ),
            _payouts.isEmpty
                ? Center(
                    child: Text(isTelugu
                        ? 'బహుమతి చెల్లింపులు లేవు.'
                        : 'No prize payouts recorded yet.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    itemCount: _payouts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final p = _payouts[i];
                      final status = p['status'] as String;
                      final net = (p['net_payable_paise'] as num).toInt();
                      final paid = (p['paid_paise'] as num).toInt();
                      final color = status == 'completed'
                          ? AppColors.success
                          : (status == 'partial'
                              ? AppColors.warning
                              : AppColors.error);
                      return Card(
                        child: ListTile(
                          title: Text(
                              '${p['winner_name']} (${p['group_name']} #${p['auction_number']})'),
                          subtitle: Text(
                            'Paid ${FinancialEngine.formatPaise(paid)} / ${FinancialEngine.formatPaise(net)}',
                          ),
                          trailing: status == 'completed'
                              ? Text('COMPLETED',
                                  style: TextStyle(
                                      color: color,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11))
                              : FilledButton(
                                  onPressed: () => _showPayoutSheet(p),
                                  child: Text(isTelugu ? 'చెల్లించు' : 'Pay'),
                                ),
                        ),
                      );
                    },
                  ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: _showRecordAuctionSheet,
          child: const Icon(Icons.gavel),
        ),
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;

  const _BreakdownRow(this.label, this.value, {this.bold = false});

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(
            value,
            style: style?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
