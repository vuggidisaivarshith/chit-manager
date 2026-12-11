import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/repositories/chit_repository.dart';
import '../../domain/financial_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../host/host_profile.dart';
import '../reports/pdf_service.dart';

class MemberLedgerScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> member;
  final bool isTelugu;

  const MemberLedgerScreen({
    super.key,
    required this.member,
    required this.isTelugu,
  });

  @override
  ConsumerState<MemberLedgerScreen> createState() => _MemberLedgerScreenState();
}

class _MemberLedgerScreenState extends ConsumerState<MemberLedgerScreen> {
  Map<String, dynamic>? _intel;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ChitRepository.instance
        .getMemberIntelligence(widget.member['id'] as String);
    if (mounted) {
      setState(() {
        _intel = data;
        _loading = false;
      });
    }
  }

  Future<void> _sendReminder() async {
    final mobile =
        (widget.member['mobile'] ?? '').toString().replaceAll(' ', '');
    if (mobile.isEmpty) return;
    final phone = mobile.startsWith('+') ? mobile.substring(1) : '91$mobile';
    final name = widget.member['name'] ?? '';
    final dueStr = _intel != null
        ? FinancialEngine.formatPaise(_intel!['remainingPaise'] as int)
        : '';
    final msg = widget.isTelugu
        ? 'నమస్కారం $name గారు, మీ చిట్టీ బకాయి $dueStr చెల్లించవలసిందిగా కోరుతున్నాము. ధన్యవాదాలు!'
        : 'Namaskaram $name, gentle reminder for your pending chit balance of $dueStr. Thank you!';
    final uri =
        Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _exportPassbook() async {
    if (_intel == null) return;
    final host = ref.read(hostProfileProvider);
    await PdfService.shareMemberPassbook(
      businessName: host.businessName,
      member: widget.member,
      intelligence: _intel!,
      isTelugu: widget.isTelugu,
    );
  }

  Future<void> _reversePaymentDialog(Map<String, dynamic> payment) async {
    final reasonCtrl = TextEditingController();
    final isTelugu = widget.isTelugu;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTelugu ? 'చెల్లింపు రద్దు (Reversal)' : 'Reverse Payment'),
        content: TextField(
          controller: reasonCtrl,
          decoration: InputDecoration(
            labelText: isTelugu ? 'కారణం *' : 'Reason for reversal *',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(isTelugu ? 'రద్దు' : 'Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) return;
              await ChitRepository.instance.reversePaymentAtomic(
                paymentId: payment['id'] as String,
                reason: reasonCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _load();
            },
            child: Text(isTelugu ? 'నిర్ధారించు' : 'Confirm Reversal'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    final m = widget.member;

    return Scaffold(
      appBar: AppBar(
        title: Text('${m['name']} (${m['member_code'] ?? ''})'),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: isTelugu ? 'పాస్‌బుక్ PDF' : 'Passbook PDF',
            onPressed: _exportPassbook,
          ),
          IconButton(
            icon: const Icon(Icons.chat_outlined),
            tooltip: isTelugu ? 'రిమైండర్ పంపండి' : 'WhatsApp Reminder',
            onPressed: _sendReminder,
          ),
        ],
      ),
      body: _loading || _intel == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                children: [
                  _buildIntelligenceSummary(context, isTelugu),
                  const SizedBox(height: AppSpacing.lg),
                  _buildSchedulesSection(context, isTelugu),
                  const SizedBox(height: AppSpacing.lg),
                  _buildPaymentsSection(context, isTelugu),
                  const SizedBox(height: AppSpacing.lg),
                  _buildTimelineSection(context, isTelugu),
                ],
              ),
            ),
    );
  }

  Widget _buildIntelligenceSummary(BuildContext context, bool isTelugu) {
    final expected = _intel!['totalExpectedPaise'] as int;
    final paid = _intel!['totalPaidPaise'] as int;
    final remaining = _intel!['remainingPaise'] as int;
    final overdue = _intel!['overdueCount'] as int;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _metric(context, isTelugu ? 'మొత్తం' : 'Expected',
                    FinancialEngine.formatPaise(expected)),
                _metric(context, isTelugu ? 'చెల్లించినది' : 'Paid',
                    FinancialEngine.formatPaise(paid),
                    color: AppColors.success),
                _metric(context, isTelugu ? 'బకాయి' : 'Remaining',
                    FinancialEngine.formatPaise(remaining),
                    color: remaining > 0 ? AppColors.warning : AppColors.success),
              ],
            ),
            if (overdue > 0) ...[
              const Divider(height: 20),
              Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.error, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    isTelugu
                        ? '$overdue వాయిదాలు గడువు దాటినవి'
                        : '$overdue overdue instalment(s)',
                    style: const TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metric(BuildContext context, String label, String value,
      {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.financialAmount(context, fontSize: 18)
              .copyWith(color: color),
        ),
      ],
    );
  }

  Widget _buildSchedulesSection(BuildContext context, bool isTelugu) {
    final schedules =
        (_intel!['schedules'] as List).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTelugu ? 'వాయిదాల షెడ్యూల్' : 'Instalment Schedules',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (schedules.isEmpty)
          Text(
            isTelugu
                ? 'ఏ చిట్టీ గ్రూప్‌లోనూ సభ్యత్వం లేదు.'
                : 'Not enrolled in any chit group yet.',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          ...schedules.take(12).map((s) {
            final status = s['status'] as String;
            final color = status == 'paid'
                ? AppColors.success
                : (status == 'partial' ? AppColors.warning : AppColors.error);
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                title: Text(
                    '${s['group_name']} • #${s['instalment_number']} (${s['due_date']})'),
                subtitle: Text(
                  'Paid ${FinancialEngine.formatPaise(s['paid_paise'] as int)} / ${FinancialEngine.formatPaise(s['expected_paise'] as int)}',
                ),
                trailing: Text(
                  status.toUpperCase(),
                  style: TextStyle(
                      color: color, fontWeight: FontWeight.w700, fontSize: 11),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildPaymentsSection(BuildContext context, bool isTelugu) {
    final payments =
        (_intel!['payments'] as List).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTelugu ? 'చెల్లింపులు & రద్దు' : 'Payments (Tap to Reverse)',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (payments.isEmpty)
          Text(
            isTelugu ? 'ఇంకా చెల్లింపులు లేవు.' : 'No payments yet.',
            style: Theme.of(context).textTheme.bodyMedium,
          )
        else
          ...payments.map((p) {
            final reversed = (p['is_reversed'] as int) == 1;
            return Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                title: Text(
                  '${p['receipt_number'] ?? ''} • ${FinancialEngine.formatPaise(p['amount_paise'] as int)}',
                  style: TextStyle(
                    decoration: reversed ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: Text(
                  '${p['group_name']} • ${p['payment_mode']} • ${(p['collected_at'] as String).substring(0, 10)}${reversed ? ' (REVERSED)' : ''}',
                ),
                trailing: reversed
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.undo, size: 20),
                        tooltip: 'Reverse Payment',
                        onPressed: () => _reversePaymentDialog(p),
                      ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildTimelineSection(BuildContext context, bool isTelugu) {
    final timeline =
        (_intel!['timeline'] as List).cast<Map<String, dynamic>>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isTelugu ? 'పూర్తి టైమ్‌లైన్' : 'Chronological Ledger Timeline',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.sm),
        ...timeline.map((t) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                title: Text(t['description'] ?? ''),
                subtitle: Text((t['occurred_at'] as String).substring(0, 16)),
                trailing: Text(
                  '${t['direction'] == 'credit' ? '+' : '-'}${FinancialEngine.formatPaise(t['amount_paise'] as int)}',
                  style: AppTypography.financialAmount(context, fontSize: 15)
                      .copyWith(
                    color: t['direction'] == 'credit'
                        ? AppColors.success
                        : AppColors.error,
                  ),
                ),
              ),
            )),
      ],
    );
  }
}
