import 'package:chit_manager/data/database_helper.dart';
import 'package:chit_manager/data/repositories/chit_repository.dart';
import 'package:chit_manager/domain/financial_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<Database> openFreshV2Db() async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) async => await db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, v) async =>
            await DatabaseHelper.instance.createSchemaV2ForTest(db),
      ),
    );
    DatabaseHelper.instance.setDatabaseForTest(db);
    return db;
  }

  group('Module A & B SQLite Integration Tests', () {
    test('v1 -> v2 migration preserves data in integer paise and creates memberships',
        () async {
      final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      await db.execute('''
        CREATE TABLE members (id TEXT PRIMARY KEY, name TEXT, mobile TEXT, village TEXT, nominee_name TEXT, created_at TEXT, updated_at TEXT)
      ''');
      await db.execute('''
        CREATE TABLE chit_groups (id TEXT PRIMARY KEY, name TEXT, total_amount REAL, member_count INTEGER, monthly_instalment REAL, duration_months INTEGER, commission_percent REAL, status TEXT, created_at TEXT, updated_at TEXT)
      ''');
      await db.execute('''
        CREATE TABLE collections (id TEXT PRIMARY KEY, group_id TEXT, member_id TEXT, month_number INTEGER, amount REAL, payment_mode TEXT, collected_at TEXT, created_at TEXT, updated_at TEXT)
      ''');
      await db.execute('''
        CREATE TABLE auctions (id TEXT PRIMARY KEY, group_id TEXT, winner_member_id TEXT, month_number INTEGER, bid_amount REAL, foreman_commission REAL, dividend_per_member REAL, winner_payout REAL, payout_status TEXT, payout_mode TEXT, auction_date TEXT, created_at TEXT, updated_at TEXT)
      ''');
      await db.execute('''
        CREATE TABLE expenses (id TEXT PRIMARY KEY, title TEXT, category TEXT, amount REAL, payment_mode TEXT, expense_date TEXT, notes TEXT, created_at TEXT, updated_at TEXT)
      ''');

      const now = '2026-12-01T10:00:00.000';
      await db.insert('members', {
        'id': 'm1',
        'name': 'Ramesh',
        'mobile': '9876543210',
        'village': 'Shadnagar',
        'created_at': now,
        'updated_at': now,
      });
      await db.insert('chit_groups', {
        'id': 'g1',
        'name': 'Sri Sai 1L',
        'total_amount': 100000.0,
        'member_count': 10,
        'monthly_instalment': 10000.0,
        'duration_months': 10,
        'commission_percent': 5.0,
        'status': 'active',
        'created_at': now,
        'updated_at': now,
      });
      await db.insert('collections', {
        'id': 'c1',
        'group_id': 'g1',
        'member_id': 'm1',
        'month_number': 1,
        'amount': 10000.50,
        'payment_mode': 'UPI',
        'collected_at': now,
        'created_at': now,
        'updated_at': now,
      });

      await DatabaseHelper.instance.runUpgradeForTest(db, 1, 2);

      final migratedPayments = await db.query('payments');
      expect(migratedPayments.length, 1);
      expect(migratedPayments.first['amount_paise'], 1000050);

      final migratedMemberships = await db.query('chit_memberships');
      expect(migratedMemberships.length, 1);
      expect(migratedMemberships.first['group_id'], 'g1');
      expect(migratedMemberships.first['member_id'], 'm1');

      await db.close();
    });

    test('End-to-end enrollment, multi-month payment, reversal, auction & payout',
        () async {
      final db = await openFreshV2Db();

      final memberId = await DatabaseHelper.instance.insertMember(
        name: 'Srinivas Rao',
        mobile: '9988776655',
        village: 'Chevella',
      );
      final outsiderId = await DatabaseHelper.instance.insertMember(
        name: 'Outsider',
        mobile: '9000000000',
      );
      final groupId = await DatabaseHelper.instance.insertChitGroup(
        name: 'Village 1L Group',
        totalAmount: 100000,
        memberCount: 10,
        monthlyInstalment: 10000,
        durationMonths: 10,
        commissionPercent: 5,
      );

      final membershipId = await ChitRepository.instance.enrollMemberInGroup(
        groupId: groupId,
        memberId: memberId,
        ticketNumber: 1,
      );

      // 10 monthly schedules generated
      final scheds = await db.query('instalment_schedules',
          where: 'membership_id = ?', whereArgs: [membershipId]);
      expect(scheds.length, 10);

      // Pay ₹20,000 -> allocates across Month 1 and Month 2
      final payId = await ChitRepository.instance.recordPaymentAtomic(
        membershipId: membershipId,
        amountPaise: 2000000,
        paymentMode: 'Cash',
        idempotencyKey: 'key-1',
      );

      // Duplicate idempotency key rejected
      expect(
        () => ChitRepository.instance.recordPaymentAtomic(
          membershipId: membershipId,
          amountPaise: 2000000,
          paymentMode: 'Cash',
          idempotencyKey: 'key-1',
        ),
        throwsStateError,
      );

      final paidScheds = await db.query('instalment_schedules',
          where: "membership_id = ? AND status = 'paid'",
          whereArgs: [membershipId]);
      expect(paidScheds.length, 2);

      // Receipt generated
      final receipt = await ChitRepository.instance.getReceiptByPaymentId(payId);
      expect(receipt, isNotNull);
      expect(receipt!['amount_paise'], 2000000);

      // Reverse payment -> restores dues and keeps audit trail
      await ChitRepository.instance.reversePaymentAtomic(
        paymentId: payId,
        reason: 'Wrong amount entered',
      );
      final afterRevPaid = await db.query('instalment_schedules',
          where: "membership_id = ? AND status = 'paid'",
          whereArgs: [membershipId]);
      expect(afterRevPaid.length, 0);

      final ledger = await db.query('ledger_entries',
          where: 'member_id = ?', whereArgs: [memberId]);
      expect(ledger.length, 2); // credit + reversal debit

      // Outsider cannot win auction in group
      expect(
        () => ChitRepository.instance.recordAuctionAtomic(
          groupId: groupId,
          winningMembershipId: outsiderId,
          auctionNumber: 1,
          bidDiscountPaise: 2000000,
          ruleConfig: const AuctionRuleConfig(),
        ),
        throwsStateError,
      );

      // Valid auction creates pending prize payout
      final aucId = await ChitRepository.instance.recordAuctionAtomic(
        groupId: groupId,
        winningMembershipId: membershipId,
        auctionNumber: 1,
        bidDiscountPaise: 2000000,
        ruleConfig: const AuctionRuleConfig(),
      );

      // Same member cannot win twice
      expect(
        () => ChitRepository.instance.recordAuctionAtomic(
          groupId: groupId,
          winningMembershipId: membershipId,
          auctionNumber: 2,
          bidDiscountPaise: 1500000,
          ruleConfig: const AuctionRuleConfig(),
        ),
        throwsStateError,
      );

      final payouts = await db.query('prize_payouts',
          where: 'auction_id = ?', whereArgs: [aucId]);
      expect(payouts.length, 1);
      final payoutId = payouts.first['id'] as String;
      expect(payouts.first['status'], 'pending');

      // Partial payout (₹50,000 of ₹80,000) -> 'partial'
      await ChitRepository.instance.recordPrizePayoutAtomic(
        payoutId: payoutId,
        paidAmountPaise: 5000000,
        paymentMode: 'UPI',
        referenceNumber: 'UTR123',
      );
      var updatedPayout = (await db.query('prize_payouts',
              where: 'id = ?', whereArgs: [payoutId]))
          .first;
      expect(updatedPayout['status'], 'partial');

      // Remaining ₹30,000 -> 'completed'
      await ChitRepository.instance.recordPrizePayoutAtomic(
        payoutId: payoutId,
        paidAmountPaise: 3000000,
        paymentMode: 'Bank',
        referenceNumber: 'NEFT456',
      );
      updatedPayout = (await db.query('prize_payouts',
              where: 'id = ?', whereArgs: [payoutId]))
          .first;
      expect(updatedPayout['status'], 'completed');

      await db.close();
    });
  });
}
