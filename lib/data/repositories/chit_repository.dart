import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../domain/financial_engine.dart';
import '../database_helper.dart';

class ChitRepository {
  static final ChitRepository instance = ChitRepository._();
  static const _uuid = Uuid();

  ChitRepository._();

  Future<Database> get _db => DatabaseHelper.instance.database;

  /// Returns an active membership ID for (groupId, memberId), enrolling with the next
  /// available ticket number if the member is not yet enrolled in that group.
  Future<String> ensureMembershipId({
    required String groupId,
    required String memberId,
  }) async {
    final db = await _db;
    final existing = await db.query(
      'chit_memberships',
      where: 'group_id = ? AND member_id = ? AND deleted_at IS NULL',
      whereArgs: [groupId, memberId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return existing.first['id'] as String;
    }
    final maxRes = await db.rawQuery(
      'SELECT COALESCE(MAX(ticket_number), 0) AS max_t FROM chit_memberships WHERE group_id = ?',
      [groupId],
    );
    final nextTicket = ((maxRes.first['max_t'] as num?)?.toInt() ?? 0) + 1;
    return enrollMemberInGroup(
      groupId: groupId,
      memberId: memberId,
      ticketNumber: nextTicket,
    );
  }

  /// Enrolls a member into a chit group and generates all monthly instalment schedules atomically.
  Future<String> enrollMemberInGroup({
    required String groupId,
    required String memberId,
    required int ticketNumber,
  }) async {
    final db = await _db;
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final membershipId = _uuid.v4();

    await db.transaction((txn) async {
      final groups = await txn.query(
        'chit_groups',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [groupId],
        limit: 1,
      );
      if (groups.isEmpty) {
        throw StateError('Chit group not found');
      }
      final group = groups.first;
      final duration = group['duration_months'] as int;
      final expectedPaise = group['monthly_instalment_paise'] as int;
      final dueDay = group['due_day'] as int;
      final start = DateTime.tryParse(group['start_date'] as String) ?? now;

      await txn.insert('chit_memberships', {
        'id': membershipId,
        'group_id': groupId,
        'member_id': memberId,
        'ticket_number': ticketNumber,
        'joining_date': nowIso,
        'status': 'active',
        'has_won_prize': 0,
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      for (int m = 1; m <= duration; m++) {
        final dueDate = DateTime(start.year, start.month + (m - 1), dueDay);
        await txn.insert('instalment_schedules', {
          'id': _uuid.v4(),
          'membership_id': membershipId,
          'group_id': groupId,
          'member_id': memberId,
          'instalment_number': m,
          'due_date': dueDate.toIso8601String().substring(0, 10),
          'expected_paise': expectedPaise,
          'paid_paise': 0,
          'status': 'unpaid',
          'created_at': nowIso,
          'updated_at': nowIso,
        });
      }

      await _writeAuditLog(
        txn,
        tableName: 'chit_memberships',
        recordId: membershipId,
        action: 'create',
        newValues: {'group_id': groupId, 'member_id': memberId, 'ticket_number': ticketNumber},
      );
    });

    return membershipId;
  }

  /// Records a payment atomically: validates membership, allocates FIFO across open
  /// instalments, creates receipt, appends ledger entry, and writes audit log.
  Future<String> recordPaymentAtomic({
    required String membershipId,
    required int amountPaise,
    required String paymentMode,
    String? referenceNumber,
    String? remarks,
    String? idempotencyKey,
  }) async {
    if (amountPaise <= 0) {
      throw ArgumentError('Payment amount must be greater than zero');
    }

    final db = await _db;
    final paymentId = _uuid.v4();
    final key = idempotencyKey ?? _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      // Idempotency check
      final dup = await txn.query(
        'payments',
        where: 'idempotency_key = ?',
        whereArgs: [key],
        limit: 1,
      );
      if (dup.isNotEmpty) {
        throw StateError('Duplicate payment submission detected');
      }

      final memberships = await txn.query(
        'chit_memberships',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [membershipId],
        limit: 1,
      );
      if (memberships.isEmpty) {
        throw StateError('Membership not found for this group');
      }
      final membership = memberships.first;
      final groupId = membership['group_id'] as String;
      final memberId = membership['member_id'] as String;

      final scheduleRows = await txn.query(
        'instalment_schedules',
        where: "membership_id = ? AND status != 'paid' AND deleted_at IS NULL",
        whereArgs: [membershipId],
        orderBy: 'instalment_number ASC',
      );

      final slots = scheduleRows
          .map((r) => InstalmentSlot(
                scheduleId: r['id'] as String,
                instalmentNumber: r['instalment_number'] as int,
                expectedPaise: r['expected_paise'] as int,
                alreadyPaidPaise: r['paid_paise'] as int,
              ))
          .toList();

      final previousDuePaise =
          slots.fold<int>(0, (sum, s) => sum + s.remainingPaise);

      final plan = FinancialEngine.allocatePaymentFifo(
        paymentPaise: amountPaise,
        slots: slots,
      );

      await txn.insert('payments', {
        'id': paymentId,
        'idempotency_key': key,
        'membership_id': membershipId,
        'group_id': groupId,
        'member_id': memberId,
        'amount_paise': amountPaise,
        'payment_mode': paymentMode,
        'reference_number': referenceNumber?.trim(),
        'remarks': remarks?.trim(),
        'collected_at': nowIso,
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      for (final alloc in plan.allocations) {
        await txn.insert('payment_allocations', {
          'id': _uuid.v4(),
          'payment_id': paymentId,
          'schedule_id': alloc.scheduleId,
          'allocated_paise': alloc.allocatedPaise,
          'created_at': nowIso,
        });

        await txn.update(
          'instalment_schedules',
          {
            'paid_paise': alloc.newPaidPaise,
            'status': alloc.newStatus,
            'updated_at': nowIso,
          },
          where: 'id = ?',
          whereArgs: [alloc.scheduleId],
        );
      }

      final remainingDuePaise =
          (previousDuePaise - plan.totalAllocatedPaise).clamp(0, previousDuePaise);
      final receiptCount = Sqflite.firstIntValue(
            await txn.rawQuery('SELECT COUNT(*) FROM receipts'),
          ) ??
          0;
      final receiptNo = 'REC-${(receiptCount + 1).toString().padLeft(6, '0')}';

      await txn.insert('receipts', {
        'id': _uuid.v4(),
        'receipt_number': receiptNo,
        'payment_id': paymentId,
        'member_id': memberId,
        'group_id': groupId,
        'amount_paise': amountPaise,
        'previous_due_paise': previousDuePaise,
        'remaining_due_paise': remainingDuePaise,
        'issued_at': nowIso,
      });

      await txn.insert('ledger_entries', {
        'id': _uuid.v4(),
        'entity_type': 'member',
        'entity_id': memberId,
        'group_id': groupId,
        'member_id': memberId,
        'entry_type': 'payment',
        'direction': 'credit',
        'amount_paise': amountPaise,
        'reference_id': paymentId,
        'description':
            'Payment $receiptNo ($paymentMode)${plan.advanceRemainingPaise > 0 ? ' [Advance: ${FinancialEngine.formatPaise(plan.advanceRemainingPaise)}]' : ''}',
        'occurred_at': nowIso,
        'created_at': nowIso,
      });

      await _writeAuditLog(
        txn,
        tableName: 'payments',
        recordId: paymentId,
        action: 'create',
        newValues: {
          'membership_id': membershipId,
          'amount_paise': amountPaise,
          'payment_mode': paymentMode,
          'receipt_number': receiptNo,
        },
      );
    });

    return paymentId;
  }

  /// Reverses a finalized payment without deleting it, restoring instalment dues and logging the reason.
  Future<void> reversePaymentAtomic({
    required String paymentId,
    required String reason,
  }) async {
    if (reason.trim().isEmpty) {
      throw ArgumentError('A reversal reason is required');
    }

    final db = await _db;
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final rows = await txn.query(
        'payments',
        where: 'id = ? AND is_reversed = 0',
        whereArgs: [paymentId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Payment not found or already reversed');
      }
      final payment = rows.first;
      final amountPaise = payment['amount_paise'] as int;
      final memberId = payment['member_id'] as String;
      final groupId = payment['group_id'] as String;

      // Restore allocations
      final allocs = await txn.query(
        'payment_allocations',
        where: 'payment_id = ?',
        whereArgs: [paymentId],
      );
      for (final a in allocs) {
        final scheduleId = a['schedule_id'] as String;
        final allocPaise = a['allocated_paise'] as int;
        final schedRows = await txn.query(
          'instalment_schedules',
          where: 'id = ?',
          whereArgs: [scheduleId],
          limit: 1,
        );
        if (schedRows.isNotEmpty) {
          final sched = schedRows.first;
          final currentPaid = sched['paid_paise'] as int;
          final expected = sched['expected_paise'] as int;
          final newPaid = (currentPaid - allocPaise).clamp(0, expected);
          final newStatus =
              newPaid == 0 ? 'unpaid' : (newPaid >= expected ? 'paid' : 'partial');
          await txn.update(
            'instalment_schedules',
            {'paid_paise': newPaid, 'status': newStatus, 'updated_at': nowIso},
            where: 'id = ?',
            whereArgs: [scheduleId],
          );
        }
      }

      await txn.update(
        'payments',
        {'is_reversed': 1, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [paymentId],
      );

      await txn.insert('ledger_entries', {
        'id': _uuid.v4(),
        'entity_type': 'member',
        'entity_id': memberId,
        'group_id': groupId,
        'member_id': memberId,
        'entry_type': 'reversal',
        'direction': 'debit',
        'amount_paise': amountPaise,
        'reference_id': paymentId,
        'description': 'Payment reversal: ${reason.trim()}',
        'occurred_at': nowIso,
        'created_at': nowIso,
      });

      await _writeAuditLog(
        txn,
        tableName: 'payments',
        recordId: paymentId,
        action: 'reverse',
        reason: reason.trim(),
        oldValues: {'is_reversed': 0, 'amount_paise': amountPaise},
        newValues: {'is_reversed': 1},
      );
    });
  }

  /// Records an auction using the configurable FinancialEngine and creates a pending Prize Payout.
  Future<String> recordAuctionAtomic({
    required String groupId,
    required String winningMembershipId,
    required int auctionNumber,
    required int bidDiscountPaise,
    required AuctionRuleConfig ruleConfig,
    List<Map<String, dynamic>> bids = const [],
    String? meetingNotes,
  }) async {
    final db = await _db;
    final auctionId = _uuid.v4();
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final groups = await txn.query(
        'chit_groups',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [groupId],
        limit: 1,
      );
      if (groups.isEmpty) throw StateError('Chit group not found');
      final group = groups.first;

      final memberships = await txn.query(
        'chit_memberships',
        where: 'id = ? AND group_id = ? AND deleted_at IS NULL',
        whereArgs: [winningMembershipId, groupId],
        limit: 1,
      );
      if (memberships.isEmpty) {
        throw StateError('Selected winner is not a subscriber in this group');
      }
      final winnerMembership = memberships.first;
      if ((winnerMembership['has_won_prize'] as int) == 1) {
        throw StateError('This subscriber has already won a prize in this group');
      }

      final eligibleCount = Sqflite.firstIntValue(
            await txn.rawQuery(
              'SELECT COUNT(*) FROM chit_memberships WHERE group_id = ? AND has_won_prize = 0 AND deleted_at IS NULL',
              [groupId],
            ),
          ) ??
          1;

      final calc = FinancialEngine.calculateAuction(
        grossAmountPaise: group['total_amount_paise'] as int,
        bidDiscountPaise: bidDiscountPaise,
        totalSubscribers: group['member_count'] as int,
        eligibleSubscribers: eligibleCount,
        config: ruleConfig,
      );

      final winnerMemberId = winnerMembership['member_id'] as String;

      await txn.insert('auctions', {
        'id': auctionId,
        'group_id': groupId,
        'winning_membership_id': winningMembershipId,
        'winner_member_id': winnerMemberId,
        'auction_number': auctionNumber,
        'bid_discount_paise': calc.bidDiscountPaise,
        'foreman_commission_paise': calc.foremanCommissionPaise,
        'other_deductions_paise': calc.otherDeductionsPaise,
        'dividend_per_member_paise': calc.dividendPerMemberPaise,
        'winner_payout_paise': calc.netWinnerPayoutPaise,
        'meeting_notes': meetingNotes?.trim(),
        'auction_date': nowIso,
        'is_finalized': 1,
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      await txn.update(
        'chit_memberships',
        {'has_won_prize': 1, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [winningMembershipId],
      );

      for (final b in bids) {
        await txn.insert('auction_bids', {
          'id': _uuid.v4(),
          'auction_id': auctionId,
          'membership_id': b['membership_id'],
          'bid_discount_paise': b['bid_discount_paise'],
          'is_winning_bid':
              b['membership_id'] == winningMembershipId ? 1 : 0,
          'created_at': nowIso,
        });
      }

      final payoutId = _uuid.v4();
      await txn.insert('prize_payouts', {
        'id': payoutId,
        'auction_id': auctionId,
        'group_id': groupId,
        'membership_id': winningMembershipId,
        'winner_member_id': winnerMemberId,
        'net_payable_paise': calc.netWinnerPayoutPaise,
        'paid_paise': 0,
        'status': 'pending',
        'created_at': nowIso,
        'updated_at': nowIso,
      });

      await _writeAuditLog(
        txn,
        tableName: 'auctions',
        recordId: auctionId,
        action: 'create',
        newValues: {
          'group_id': groupId,
          'auction_number': auctionNumber,
          'winner_payout_paise': calc.netWinnerPayoutPaise,
        },
      );
    });

    return auctionId;
  }

  /// Records a partial or full prize payout disbursement atomically.
  Future<void> recordPrizePayoutAtomic({
    required String payoutId,
    required int paidAmountPaise,
    required String paymentMode,
    String? referenceNumber,
    String? acknowledgementNote,
  }) async {
    if (paidAmountPaise <= 0) {
      throw ArgumentError('Payout amount must be positive');
    }

    final db = await _db;
    final nowIso = DateTime.now().toIso8601String();

    await db.transaction((txn) async {
      final rows = await txn.query(
        'prize_payouts',
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [payoutId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Prize payout record not found');
      final payout = rows.first;
      final netPayable = payout['net_payable_paise'] as int;
      final currentPaid = payout['paid_paise'] as int;
      final newPaid = (currentPaid + paidAmountPaise).clamp(0, netPayable);
      final newStatus = newPaid >= netPayable ? 'completed' : 'partial';

      await txn.update(
        'prize_payouts',
        {
          'paid_paise': newPaid,
          'status': newStatus,
          'payment_mode': paymentMode,
          'reference_number': referenceNumber?.trim(),
          'payout_date': nowIso,
          'acknowledgement_note': acknowledgementNote?.trim(),
          'updated_at': nowIso,
        },
        where: 'id = ?',
        whereArgs: [payoutId],
      );

      await txn.insert('ledger_entries', {
        'id': _uuid.v4(),
        'entity_type': 'payout',
        'entity_id': payoutId,
        'group_id': payout['group_id'],
        'member_id': payout['winner_member_id'],
        'entry_type': 'prize_payout',
        'direction': 'debit',
        'amount_paise': paidAmountPaise,
        'reference_id': payoutId,
        'description': 'Prize payout ($paymentMode, $newStatus)',
        'occurred_at': nowIso,
        'created_at': nowIso,
      });

      await _writeAuditLog(
        txn,
        tableName: 'prize_payouts',
        recordId: payoutId,
        action: 'payout_update',
        oldValues: {'paid_paise': currentPaid, 'status': payout['status']},
        newValues: {'paid_paise': newPaid, 'status': newStatus},
      );
    });
  }

  /// Detects potential duplicate members by normalized mobile or exact name.
  Future<List<Map<String, dynamic>>> findPotentialDuplicateMembers({
    required String name,
    required String mobile,
  }) async {
    final db = await _db;
    final cleanMobile = mobile.replaceAll(RegExp(r'\s+'), '');
    return db.query(
      'members',
      where: 'deleted_at IS NULL AND (mobile = ? OR LOWER(name) = LOWER(?))',
      whereArgs: [cleanMobile, name.trim()],
    );
  }

  /// Returns all memberships for a group with member info and aggregate paid/due paise.
  Future<List<Map<String, dynamic>>> getGroupMemberships(String groupId) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT cm.*, m.name AS member_name, m.mobile AS member_mobile, m.member_code,
             COALESCE((SELECT SUM(expected_paise) FROM instalment_schedules s WHERE s.membership_id = cm.id), 0) AS total_expected_paise,
             COALESCE((SELECT SUM(paid_paise) FROM instalment_schedules s WHERE s.membership_id = cm.id), 0) AS total_paid_paise
      FROM chit_memberships cm
      JOIN members m ON cm.member_id = m.id
      WHERE cm.group_id = ? AND cm.deleted_at IS NULL
      ORDER BY cm.ticket_number ASC
    ''', [groupId]);
  }

  /// Returns only eligible (non-winning, active) subscribers for a group's auction.
  Future<List<Map<String, dynamic>>> getEligibleAuctionSubscribers(
      String groupId) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT cm.*, m.name AS member_name, m.mobile AS member_mobile, m.member_code
      FROM chit_memberships cm
      JOIN members m ON cm.member_id = m.id
      WHERE cm.group_id = ? AND cm.status = 'active' AND cm.has_won_prize = 0 AND cm.deleted_at IS NULL
      ORDER BY cm.ticket_number ASC
    ''', [groupId]);
  }

  /// Daily collection register: lists active memberships with open dues & overdue counts.
  Future<List<Map<String, dynamic>>> getDailyCollectionRegister(
      {String? groupId}) async {
    final db = await _db;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final whereGroup = groupId != null ? 'AND cm.group_id = ?' : '';
    final args = <Object?>[today, if (groupId != null) groupId];
    return db.rawQuery('''
      SELECT cm.id AS membership_id, cm.ticket_number, cm.group_id, cm.member_id,
             m.name AS member_name, m.mobile AS member_mobile, m.member_code,
             g.name AS group_name, g.monthly_instalment_paise,
             COALESCE((SELECT SUM(expected_paise - paid_paise) FROM instalment_schedules s WHERE s.membership_id = cm.id AND s.status != 'paid'), 0) AS due_paise,
             COALESCE((SELECT COUNT(*) FROM instalment_schedules s WHERE s.membership_id = cm.id AND s.status != 'paid' AND s.due_date < ?), 0) AS overdue_count
      FROM chit_memberships cm
      JOIN members m ON cm.member_id = m.id
      JOIN chit_groups g ON cm.group_id = g.id
      WHERE cm.status = 'active' AND cm.deleted_at IS NULL AND g.deleted_at IS NULL $whereGroup
      ORDER BY overdue_count DESC, due_paise DESC, m.name ASC
    ''', args);
  }

  /// Comprehensive member intelligence profile: memberships, schedules, and timeline.
  Future<Map<String, dynamic>> getMemberIntelligence(String memberId) async {
    final db = await _db;
    final memberships = await db.rawQuery('''
      SELECT cm.*, g.name AS group_name, g.group_code, g.total_amount_paise, g.monthly_instalment_paise
      FROM chit_memberships cm
      JOIN chit_groups g ON cm.group_id = g.id
      WHERE cm.member_id = ? AND cm.deleted_at IS NULL
    ''', [memberId]);

    final schedules = await db.rawQuery('''
      SELECT s.*, g.name AS group_name
      FROM instalment_schedules s
      JOIN chit_groups g ON s.group_id = g.id
      WHERE s.member_id = ? AND s.deleted_at IS NULL
      ORDER BY s.due_date ASC, s.instalment_number ASC
    ''', [memberId]);

    final payments = await db.rawQuery('''
      SELECT p.*, g.name AS group_name, r.receipt_number, r.previous_due_paise, r.remaining_due_paise
      FROM payments p
      JOIN chit_groups g ON p.group_id = g.id
      LEFT JOIN receipts r ON r.payment_id = p.id
      WHERE p.member_id = ? AND p.deleted_at IS NULL
      ORDER BY p.collected_at DESC
    ''', [memberId]);

    final timeline = await db.query(
      'ledger_entries',
      where: 'member_id = ?',
      whereArgs: [memberId],
      orderBy: 'occurred_at DESC',
    );

    final payouts = await db.rawQuery('''
      SELECT pp.*, g.name AS group_name, a.auction_number
      FROM prize_payouts pp
      JOIN chit_groups g ON pp.group_id = g.id
      JOIN auctions a ON pp.auction_id = a.id
      WHERE pp.winner_member_id = ? AND pp.deleted_at IS NULL
      ORDER BY pp.created_at DESC
    ''', [memberId]);

    int totalExpectedPaise = 0;
    int totalPaidPaise = 0;
    int overdueCount = 0;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    for (final s in schedules) {
      final exp = s['expected_paise'] as int;
      final paid = s['paid_paise'] as int;
      totalExpectedPaise += exp;
      totalPaidPaise += paid;
      if (s['status'] != 'paid' && (s['due_date'] as String).compareTo(today) < 0) {
        overdueCount++;
      }
    }

    return {
      'memberships': memberships,
      'schedules': schedules,
      'payments': payments,
      'timeline': timeline,
      'payouts': payouts,
      'totalExpectedPaise': totalExpectedPaise,
      'totalPaidPaise': totalPaidPaise,
      'remainingPaise': (totalExpectedPaise - totalPaidPaise).clamp(0, totalExpectedPaise),
      'overdueCount': overdueCount,
    };
  }

  /// Returns all prize payouts with group, auction, and winner info.
  Future<List<Map<String, dynamic>>> getPrizePayouts() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT pp.*, m.name AS winner_name, m.mobile AS winner_mobile,
             g.name AS group_name, a.auction_number, a.auction_date
      FROM prize_payouts pp
      JOIN members m ON pp.winner_member_id = m.id
      JOIN chit_groups g ON pp.group_id = g.id
      JOIN auctions a ON pp.auction_id = a.id
      WHERE pp.deleted_at IS NULL
      ORDER BY pp.created_at DESC
    ''');
  }

  /// Updates group operational status with audit trail.
  Future<void> updateGroupStatus({
    required String groupId,
    required String newStatus,
    String? reason,
  }) async {
    final db = await _db;
    final nowIso = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query('chit_groups',
          where: 'id = ?', whereArgs: [groupId], limit: 1);
      if (rows.isEmpty) throw StateError('Group not found');
      final oldStatus = rows.first['status'];
      await txn.update(
        'chit_groups',
        {'status': newStatus, 'updated_at': nowIso},
        where: 'id = ?',
        whereArgs: [groupId],
      );
      await _writeAuditLog(
        txn,
        tableName: 'chit_groups',
        recordId: groupId,
        action: 'status_change',
        reason: reason,
        oldValues: {'status': oldStatus},
        newValues: {'status': newStatus},
      );
    });
  }

  /// Fetches full receipt data by payment ID.
  Future<Map<String, dynamic>?> getReceiptByPaymentId(String paymentId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT r.*, p.payment_mode, p.reference_number, p.collected_at,
             m.name AS member_name, m.mobile AS member_mobile, m.member_code,
             g.name AS group_name, g.group_code
      FROM receipts r
      JOIN payments p ON r.payment_id = p.id
      JOIN members m ON r.member_id = m.id
      JOIN chit_groups g ON r.group_id = g.id
      WHERE r.payment_id = ?
      LIMIT 1
    ''', [paymentId]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> _writeAuditLog(
    Transaction txn, {
    required String tableName,
    required String recordId,
    required String action,
    String? reason,
    Map<String, dynamic>? oldValues,
    Map<String, dynamic>? newValues,
  }) async {
    await txn.insert('audit_logs', {
      'id': _uuid.v4(),
      'table_name': tableName,
      'record_id': recordId,
      'action': action,
      'reason': reason,
      'old_values_json': oldValues != null ? jsonEncode(oldValues) : null,
      'new_values_json': newValues != null ? jsonEncode(newValues) : null,
      'created_at': DateTime.now().toIso8601String(),
    });
  }
}
