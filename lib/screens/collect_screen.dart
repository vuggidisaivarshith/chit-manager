import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/database_helper.dart';
import '../data/repositories/chit_repository.dart';
import '../domain/financial_engine.dart';
import '../features/host/host_profile.dart';
import '../features/reports/pdf_service.dart';
import '../l10n/app_strings.dart';
import '../theme/design_tokens.dart';

class CollectScreen extends ConsumerStatefulWidget {
  final bool isTelugu;
  const CollectScreen({super.key, required this.isTelugu});

  @override
  ConsumerState<CollectScreen> createState() => _CollectScreenState();
}

class _CollectScreenState extends ConsumerState<CollectScreen> {
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _register = [];
  List<Map<String, dynamic>> _recent = [];
  String? _filterGroupId;
  String _search = '';

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final groups = await DatabaseHelper.instance.getChitGroups();
    final register = await ChitRepository.instance
        .getDailyCollectionRegister(groupId: _filterGroupId);
    final recent = await DatabaseHelper.instance
        .getRecentCollections(groupId: _filterGroupId);
    if (mounted) {
      setState(() {
        _groups = groups;
        _register = register;
        _recent = recent;
      });
    }
  }

  Future<void> _openCollectSheet(Map<String, dynamic> row) async {
    final instPaise = (row['monthly_instalment_paise'] as num).toInt();
    final duePaise = (row['due_paise'] as num).toInt();
    final defaultPaise = duePaise > 0 && duePaise < instPaise ? duePaise : instPaise;
    final amountCtrl = TextEditingController(
      text: (defaultPaise ~/ 100).toString(),
    );
    final refCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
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
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row['member_name']} (#${row['ticket_number']})',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                Text(
                  '${row['group_name']} • ${isTelugu ? 'మొత్తం బకాయి' : 'Open Due'}: ${FinancialEngine.formatPaise(duePaise)}',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: AppStrings.t('amount_received', isTelugu),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                        value: 'Cash',
                        label: Text(AppStrings.t('cash', isTelugu))),
                    ButtonSegment(
                        value: 'UPI',
                        label: Text(AppStrings.t('upi', isTelugu))),
                    ButtonSegment(
                        value: 'Bank',
                        label: Text(AppStrings.t('bank', isTelugu))),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setModalState(() => mode = s.first),
                ),
                if (mode != 'Cash') ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: refCtrl,
                    decoration: InputDecoration(
                      labelText: isTelugu
                          ? 'యూపీఐ / బ్యాంక్ రిఫరెన్స్ నంబర్'
                          : 'UPI / Bank Reference No.',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: InputDecoration(
                    labelText: isTelugu ? 'గమనిక (ఐచ్ఛికం)' : 'Remarks (Optional)',
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () async {
                    final rupees = double.tryParse(amountCtrl.text) ?? 0;
                    if (rupees <= 0) return;
                    final paymentId =
                        await ChitRepository.instance.recordPaymentAtomic(
                      membershipId: row['membership_id'] as String,
                      amountPaise: FinancialEngine.rupeesToPaise(rupees),
                      paymentMode: mode,
                      referenceNumber: refCtrl.text,
                      remarks: remarksCtrl.text,
                    );
                    final receipt = await ChitRepository.instance
                        .getReceiptByPaymentId(paymentId);
                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadData();
                    if (receipt != null && mounted) {
                      _showReceiptDialog(receipt);
                    }
                  },
                  icon: const Icon(Icons.check_circle_outline),
                  label: Text(AppStrings.t('record_payment', isTelugu)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showReceiptDialog(Map<String, dynamic> receipt) async {
    final isTelugu = widget.isTelugu;
    final host = ref.read(hostProfileProvider);
    final amountStr =
        FinancialEngine.formatPaise((receipt['amount_paise'] as num).toInt());
    final prevStr = FinancialEngine.formatPaise(
        (receipt['previous_due_paise'] as num?)?.toInt() ?? 0);
    final remStr = FinancialEngine.formatPaise(
        (receipt['remaining_due_paise'] as num?)?.toInt() ?? 0);

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isTelugu ? 'రసీదు సిద్ధంగా ఉంది' : 'Payment Receipt'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${receipt['receipt_number']}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const Divider(),
            Text('${receipt['member_name']} (${receipt['group_name']})'),
            const SizedBox(height: 6),
            Text('${isTelugu ? 'ముందు బకాయి' : 'Previous Due'}: $prevStr'),
            Text('${isTelugu ? 'చెల్లించినది' : 'Paid'}: $amountStr (${receipt['payment_mode']})',
                style: const TextStyle(
                    color: AppColors.success, fontWeight: FontWeight.w700)),
            Text('${isTelugu ? 'మిగిలిన బకాయి' : 'Remaining Due'}: $remStr'),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => PdfService.sharePaymentReceipt(
              businessName: host.businessName,
              hostMobile: host.mobile,
              receipt: receipt,
              isTelugu: isTelugu,
            ),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('PDF'),
          ),
          TextButton.icon(
            onPressed: () => _sendWhatsAppReceipt(receipt),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('WhatsApp'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendWhatsAppReceipt(Map<String, dynamic> r) async {
    final mobile = (r['member_mobile'] ?? '').toString().replaceAll(' ', '');
    if (mobile.isEmpty) return;
    final phone = mobile.startsWith('+') ? mobile.substring(1) : '91$mobile';
    final amt = FinancialEngine.formatPaise((r['amount_paise'] as num).toInt());
    final rem = FinancialEngine.formatPaise(
        (r['remaining_due_paise'] as num?)?.toInt() ?? 0);
    final msg = widget.isTelugu
        ? 'నమస్కారం ${r['member_name']}, రసీదు ${r['receipt_number'] ?? ''}: ${r['group_name']} కోసం $amt (${r['payment_mode']}) అందింది. మిగిలిన బకాయి: $rem.'
        : 'Namaskaram ${r['member_name']}, Receipt ${r['receipt_number'] ?? ''}: Received $amt (${r['payment_mode']}) for ${r['group_name']}. Remaining Due: $rem.';
    final uri =
        Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(msg)}');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final isTelugu = widget.isTelugu;
    final filteredRegister = _register.where((r) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return (r['member_name'] as String).toLowerCase().contains(q) ||
          (r['member_mobile'] as String).contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          DropdownButtonFormField<String?>(
            initialValue: _filterGroupId,
            decoration: InputDecoration(
              labelText: isTelugu ? 'చిట్టీ గ్రూప్ ఫిల్టర్' : 'Filter by Group',
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(isTelugu ? 'అన్ని గ్రూపులు' : 'All Groups'),
              ),
              ..._groups.map((g) => DropdownMenuItem<String?>(
                    value: g['id'] as String,
                    child: Text('${g['name']} (${g['group_code'] ?? ''})'),
                  )),
            ],
            onChanged: (v) {
              _filterGroupId = v;
              _loadData();
            },
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: AppStrings.t('search_members', isTelugu),
              prefixIcon: const Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            isTelugu ? 'వసూలు రిజిస్టర్ (1-ట్యాప్)' : 'Collection Register (1-Tap)',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (filteredRegister.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Text(
                    isTelugu
                        ? 'గ్రూప్‌లో సభ్యులను చేర్చిన తర్వాత ఇక్కడ వసూలు చేయవచ్చు.'
                        : 'Enroll members in a Chit Group to collect payments here.',
                  ),
                ),
              ),
            )
          else
            ...filteredRegister.map((r) {
              final duePaise = (r['due_paise'] as num).toInt();
              final overdue = (r['overdue_count'] as num).toInt();
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${r['member_name']} (#${r['ticket_number']})'),
                  subtitle: Text(
                    '${r['group_name']} • ${isTelugu ? 'బకాయి' : 'Due'}: ${FinancialEngine.formatPaise(duePaise)}${overdue > 0 ? ' • $overdue OVERDUE' : ''}',
                    style: TextStyle(
                      color: overdue > 0 ? AppColors.error : null,
                    ),
                  ),
                  trailing: FilledButton(
                    onPressed: () => _openCollectSheet(r),
                    child: Text(isTelugu ? 'వసూలు' : 'Collect'),
                  ),
                ),
              );
            }),
          const SizedBox(height: 20),
          Text(
            AppStrings.t('recent_collections', isTelugu),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          ..._recent.map((c) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    '${c['member_name'] ?? ''} • ${FinancialEngine.formatPaise((c['amount_paise'] as num).toInt())}',
                  ),
                  subtitle: Text(
                    '${c['receipt_number'] ?? ''} • ${c['group_name'] ?? ''} • ${c['payment_mode']}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.receipt_long_outlined),
                        onPressed: () async {
                          final r = await ChitRepository.instance
                              .getReceiptByPaymentId(c['id'] as String);
                          if (r != null && mounted) _showReceiptDialog(r);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.chat_outlined),
                        onPressed: () => _sendWhatsAppReceipt(c),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ),
    );
  }
}
