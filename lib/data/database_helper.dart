import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../domain/financial_engine.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  static const _uuid = Uuid();

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('chit_manager_offline.db');
    return _database!;
  }

  /// Injects an in-memory or FFI database for automated unit/integration tests.
  void setDatabaseForTest(Database db) {
    _database = db;
  }

  /// Exposes v2 schema creation for migration and repository integration tests.
  Future<void> createSchemaV2ForTest(Database db) => _createDBv2(db, 2);

  /// Exposes v1 -> v2 upgrade for migration tests.
  Future<void> runUpgradeForTest(Database db, int oldVersion, int newVersion) =>
      _onUpgrade(db, oldVersion, newVersion);

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createDBv2,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _createDBv2(Database db, int version) async {
    await db.execute('''
      CREATE TABLE hosts (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        business_name TEXT NOT NULL,
        host_name TEXT NOT NULL,
        mobile TEXT NOT NULL,
        address TEXT,
        village TEXT,
        district TEXT,
        preferred_language TEXT NOT NULL DEFAULT 'en',
        receipt_footer TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE members (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        member_code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        mobile TEXT NOT NULL,
        address TEXT,
        village TEXT,
        photo_path TEXT,
        nominee_name TEXT,
        guarantor_name TEXT,
        notes TEXT,
        joining_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE chit_groups (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        group_code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        total_amount_paise INTEGER NOT NULL,
        member_count INTEGER NOT NULL,
        monthly_instalment_paise INTEGER NOT NULL,
        duration_months INTEGER NOT NULL,
        commission_bps INTEGER NOT NULL DEFAULT 500,
        commission_basis TEXT NOT NULL DEFAULT 'gross_amount',
        dividend_rounding TEXT NOT NULL DEFAULT 'floor_to_rupee',
        due_day INTEGER NOT NULL DEFAULT 5,
        auction_day INTEGER NOT NULL DEFAULT 10,
        start_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE chit_memberships (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        group_id TEXT NOT NULL,
        member_id TEXT NOT NULL,
        ticket_number INTEGER NOT NULL,
        joining_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'active',
        has_won_prize INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT,
        FOREIGN KEY (group_id) REFERENCES chit_groups (id) ON DELETE RESTRICT,
        FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE RESTRICT,
        UNIQUE (group_id, ticket_number)
      )
    ''');

    await db.execute('''
      CREATE TABLE instalment_schedules (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        membership_id TEXT NOT NULL,
        group_id TEXT NOT NULL,
        member_id TEXT NOT NULL,
        instalment_number INTEGER NOT NULL,
        due_date TEXT NOT NULL,
        expected_paise INTEGER NOT NULL,
        paid_paise INTEGER NOT NULL DEFAULT 0,
        late_fee_paise INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'unpaid',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT,
        FOREIGN KEY (membership_id) REFERENCES chit_memberships (id) ON DELETE RESTRICT,
        FOREIGN KEY (group_id) REFERENCES chit_groups (id) ON DELETE RESTRICT,
        FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE RESTRICT,
        UNIQUE (membership_id, instalment_number)
      )
    ''');

    await db.execute('''
      CREATE TABLE payments (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        idempotency_key TEXT NOT NULL UNIQUE,
        membership_id TEXT NOT NULL,
        group_id TEXT NOT NULL,
        member_id TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        payment_mode TEXT NOT NULL,
        reference_number TEXT,
        remarks TEXT,
        collected_at TEXT NOT NULL,
        is_reversed INTEGER NOT NULL DEFAULT 0,
        reversed_by_payment_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT,
        FOREIGN KEY (membership_id) REFERENCES chit_memberships (id) ON DELETE RESTRICT,
        FOREIGN KEY (group_id) REFERENCES chit_groups (id) ON DELETE RESTRICT,
        FOREIGN KEY (member_id) REFERENCES members (id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE payment_allocations (
        id TEXT PRIMARY KEY,
        payment_id TEXT NOT NULL,
        schedule_id TEXT NOT NULL,
        allocated_paise INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (payment_id) REFERENCES payments (id) ON DELETE RESTRICT,
        FOREIGN KEY (schedule_id) REFERENCES instalment_schedules (id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE ledger_entries (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        group_id TEXT,
        member_id TEXT,
        entry_type TEXT NOT NULL,
        direction TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        reference_id TEXT,
        description TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE auctions (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        group_id TEXT NOT NULL,
        winning_membership_id TEXT NOT NULL,
        winner_member_id TEXT NOT NULL,
        auction_number INTEGER NOT NULL,
        bid_discount_paise INTEGER NOT NULL,
        foreman_commission_paise INTEGER NOT NULL,
        other_deductions_paise INTEGER NOT NULL DEFAULT 0,
        dividend_per_member_paise INTEGER NOT NULL,
        winner_payout_paise INTEGER NOT NULL,
        meeting_notes TEXT,
        auction_date TEXT NOT NULL,
        is_finalized INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT,
        FOREIGN KEY (group_id) REFERENCES chit_groups (id) ON DELETE RESTRICT,
        FOREIGN KEY (winning_membership_id) REFERENCES chit_memberships (id) ON DELETE RESTRICT,
        FOREIGN KEY (winner_member_id) REFERENCES members (id) ON DELETE RESTRICT,
        UNIQUE (group_id, auction_number)
      )
    ''');

    await db.execute('''
      CREATE TABLE auction_bids (
        id TEXT PRIMARY KEY,
        auction_id TEXT NOT NULL,
        membership_id TEXT NOT NULL,
        bid_discount_paise INTEGER NOT NULL,
        is_winning_bid INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (auction_id) REFERENCES auctions (id) ON DELETE RESTRICT,
        FOREIGN KEY (membership_id) REFERENCES chit_memberships (id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE prize_payouts (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        auction_id TEXT NOT NULL,
        group_id TEXT NOT NULL,
        membership_id TEXT NOT NULL,
        winner_member_id TEXT NOT NULL,
        net_payable_paise INTEGER NOT NULL,
        paid_paise INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'pending',
        payment_mode TEXT,
        reference_number TEXT,
        payout_date TEXT,
        acknowledgement_note TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT,
        FOREIGN KEY (auction_id) REFERENCES auctions (id) ON DELETE RESTRICT,
        FOREIGN KEY (group_id) REFERENCES chit_groups (id) ON DELETE RESTRICT,
        FOREIGN KEY (membership_id) REFERENCES chit_memberships (id) ON DELETE RESTRICT,
        FOREIGN KEY (winner_member_id) REFERENCES members (id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        tenant_id TEXT NOT NULL DEFAULT 'local',
        device_id TEXT NOT NULL DEFAULT 'local',
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        payment_mode TEXT NOT NULL,
        reference_number TEXT,
        expense_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'local',
        deleted_at TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE receipts (
        id TEXT PRIMARY KEY,
        receipt_number TEXT NOT NULL UNIQUE,
        payment_id TEXT NOT NULL,
        member_id TEXT NOT NULL,
        group_id TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        previous_due_paise INTEGER NOT NULL DEFAULT 0,
        remaining_due_paise INTEGER NOT NULL DEFAULT 0,
        issued_at TEXT NOT NULL,
        FOREIGN KEY (payment_id) REFERENCES payments (id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE documents (
        id TEXT PRIMARY KEY,
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        title TEXT NOT NULL,
        file_path TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE audit_logs (
        id TEXT PRIMARY KEY,
        table_name TEXT NOT NULL,
        record_id TEXT NOT NULL,
        action TEXT NOT NULL,
        reason TEXT,
        old_values_json TEXT,
        new_values_json TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE reminders (
        id TEXT PRIMARY KEY,
        member_id TEXT NOT NULL,
        group_id TEXT NOT NULL,
        due_date TEXT NOT NULL,
        amount_paise INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE backup_history (
        id TEXT PRIMARY KEY,
        file_name TEXT NOT NULL,
        record_count INTEGER NOT NULL,
        checksum TEXT NOT NULL,
        is_encrypted INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    // Performance Indexes
    await db.execute('CREATE INDEX idx_members_mobile ON members(mobile)');
    await db.execute('CREATE INDEX idx_memberships_group ON chit_memberships(group_id)');
    await db.execute('CREATE INDEX idx_memberships_member ON chit_memberships(member_id)');
    await db.execute('CREATE INDEX idx_schedules_member ON instalment_schedules(member_id, status)');
    await db.execute('CREATE INDEX idx_payments_date ON payments(collected_at)');
    await db.execute('CREATE INDEX idx_payments_member ON payments(member_id)');
    await db.execute('CREATE INDEX idx_ledger_member ON ledger_entries(member_id, occurred_at)');
    await db.execute('CREATE INDEX idx_audit_record ON audit_logs(table_name, record_id)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.transaction((txn) async {
        // Rename v1 tables if they exist
        for (final t in ['members', 'chit_groups', 'collections', 'auctions', 'expenses']) {
          final exists = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
            [t],
          );
          if (exists.isNotEmpty) {
            await txn.execute('ALTER TABLE $t RENAME TO ${t}_v1');
          }
        }

        // Create v2 tables
        await _createDBv2OnExecutor(txn);

        final now = DateTime.now().toIso8601String();

        // 1. Migrate members
        final hasMembersV1 = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='members_v1'");
        if (hasMembersV1.isNotEmpty) {
          final oldMembers = await txn.query('members_v1');
          int idx = 1;
          for (final m in oldMembers) {
            await txn.insert('members', {
              'id': m['id'],
              'member_code': 'MEM-${idx.toString().padLeft(4, '0')}',
              'name': m['name'],
              'mobile': m['mobile'],
              'village': m['village'],
              'nominee_name': m['nominee_name'],
              'joining_date': m['created_at'] ?? now,
              'status': 'active',
              'created_at': m['created_at'] ?? now,
              'updated_at': m['updated_at'] ?? now,
            });
            idx++;
          }
          await txn.execute('DROP TABLE members_v1');
        }

        // 2. Migrate chit_groups
        final hasGroupsV1 = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='chit_groups_v1'");
        if (hasGroupsV1.isNotEmpty) {
          final oldGroups = await txn.query('chit_groups_v1');
          int idx = 1;
          for (final g in oldGroups) {
            final totalPaise =
                FinancialEngine.rupeesToPaise((g['total_amount'] as num).toDouble());
            final instPaise = FinancialEngine.rupeesToPaise(
                (g['monthly_instalment'] as num).toDouble());
            final commBps =
                (((g['commission_percent'] as num?)?.toDouble() ?? 5.0) * 100)
                    .round();
            await txn.insert('chit_groups', {
              'id': g['id'],
              'group_code': 'CHT-${idx.toString().padLeft(3, '0')}',
              'name': g['name'],
              'total_amount_paise': totalPaise,
              'member_count': g['member_count'],
              'monthly_instalment_paise': instPaise,
              'duration_months': g['duration_months'],
              'commission_bps': commBps,
              'start_date': g['created_at'] ?? now,
              'status': g['status'] ?? 'active',
              'created_at': g['created_at'] ?? now,
              'updated_at': g['updated_at'] ?? now,
            });
            idx++;
          }
          await txn.execute('DROP TABLE chit_groups_v1');
        }

        // Helper to ensure membership exists during migration
        final Map<String, String> membershipCache = {};
        Future<String> ensureMembership(String groupId, String memberId) async {
          final key = '$groupId|$memberId';
          if (membershipCache.containsKey(key)) return membershipCache[key]!;
          final existing = await txn.query(
            'chit_memberships',
            where: 'group_id = ? AND member_id = ?',
            whereArgs: [groupId, memberId],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final id = existing.first['id'] as String;
            membershipCache[key] = id;
            return id;
          }
          final countRes = await txn.rawQuery(
            'SELECT COALESCE(MAX(ticket_number), 0) AS max_t FROM chit_memberships WHERE group_id = ?',
            [groupId],
          );
          final nextTicket = ((countRes.first['max_t'] as num?)?.toInt() ?? 0) + 1;
          final id = _uuid.v4();
          await txn.insert('chit_memberships', {
            'id': id,
            'group_id': groupId,
            'member_id': memberId,
            'ticket_number': nextTicket,
            'joining_date': now,
            'status': 'active',
            'created_at': now,
            'updated_at': now,
          });
          membershipCache[key] = id;
          return id;
        }

        // 3. Migrate collections -> payments + receipts + ledger_entries
        final hasCollectionsV1 = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='collections_v1'");
        if (hasCollectionsV1.isNotEmpty) {
          final oldCols = await txn.query('collections_v1');
          int rIdx = 1;
          for (final c in oldCols) {
            final groupId = c['group_id'] as String;
            final memberId = c['member_id'] as String;
            final membershipId = await ensureMembership(groupId, memberId);
            final paise =
                FinancialEngine.rupeesToPaise((c['amount'] as num).toDouble());
            final payId = c['id'] as String;
            await txn.insert('payments', {
              'id': payId,
              'idempotency_key': 'mig-$payId',
              'membership_id': membershipId,
              'group_id': groupId,
              'member_id': memberId,
              'amount_paise': paise,
              'payment_mode': c['payment_mode'] ?? 'Cash',
              'collected_at': c['collected_at'] ?? now,
              'created_at': c['created_at'] ?? now,
              'updated_at': c['updated_at'] ?? now,
            });
            await txn.insert('receipts', {
              'id': _uuid.v4(),
              'receipt_number': 'REC-MIG-${rIdx.toString().padLeft(5, '0')}',
              'payment_id': payId,
              'member_id': memberId,
              'group_id': groupId,
              'amount_paise': paise,
              'issued_at': c['collected_at'] ?? now,
            });
            await txn.insert('ledger_entries', {
              'id': _uuid.v4(),
              'entity_type': 'member',
              'entity_id': memberId,
              'group_id': groupId,
              'member_id': memberId,
              'entry_type': 'payment',
              'direction': 'credit',
              'amount_paise': paise,
              'reference_id': payId,
              'description': 'Migrated payment (M${c['month_number']})',
              'occurred_at': c['collected_at'] ?? now,
              'created_at': now,
            });
            rIdx++;
          }
          await txn.execute('DROP TABLE collections_v1');
        }

        // 4. Migrate auctions -> auctions + prize_payouts
        final hasAuctionsV1 = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='auctions_v1'");
        if (hasAuctionsV1.isNotEmpty) {
          final oldAucs = await txn.query('auctions_v1');
          for (final a in oldAucs) {
            final groupId = a['group_id'] as String;
            final winnerId = a['winner_member_id'] as String;
            final membershipId = await ensureMembership(groupId, winnerId);
            final payoutPaise = FinancialEngine.rupeesToPaise(
                (a['winner_payout'] as num).toDouble());
            final aucId = a['id'] as String;
            await txn.insert('auctions', {
              'id': aucId,
              'group_id': groupId,
              'winning_membership_id': membershipId,
              'winner_member_id': winnerId,
              'auction_number': a['month_number'] ?? 1,
              'bid_discount_paise': FinancialEngine.rupeesToPaise(
                  (a['bid_amount'] as num).toDouble()),
              'foreman_commission_paise': FinancialEngine.rupeesToPaise(
                  (a['foreman_commission'] as num).toDouble()),
              'dividend_per_member_paise': FinancialEngine.rupeesToPaise(
                  (a['dividend_per_member'] as num).toDouble()),
              'winner_payout_paise': payoutPaise,
              'auction_date': a['auction_date'] ?? now,
              'created_at': a['created_at'] ?? now,
              'updated_at': a['updated_at'] ?? now,
            });
            final isPaid = a['payout_status'] == 'paid';
            await txn.insert('prize_payouts', {
              'id': _uuid.v4(),
              'auction_id': aucId,
              'group_id': groupId,
              'membership_id': membershipId,
              'winner_member_id': winnerId,
              'net_payable_paise': payoutPaise,
              'paid_paise': isPaid ? payoutPaise : 0,
              'status': isPaid ? 'completed' : 'pending',
              'payment_mode': a['payout_mode'],
              'payout_date': isPaid ? (a['updated_at'] ?? now) : null,
              'created_at': a['created_at'] ?? now,
              'updated_at': a['updated_at'] ?? now,
            });
          }
          await txn.execute('DROP TABLE auctions_v1');
        }

        // 5. Migrate expenses
        final hasExpensesV1 = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='expenses_v1'");
        if (hasExpensesV1.isNotEmpty) {
          final oldExps = await txn.query('expenses_v1');
          for (final e in oldExps) {
            await txn.insert('expenses', {
              'id': e['id'],
              'title': e['title'],
              'category': e['category'],
              'amount_paise': FinancialEngine.rupeesToPaise(
                  (e['amount'] as num).toDouble()),
              'payment_mode': e['payment_mode'],
              'expense_date': e['expense_date'] ?? now,
              'notes': e['notes'],
              'created_at': e['created_at'] ?? now,
              'updated_at': e['updated_at'] ?? now,
            });
          }
          await txn.execute('DROP TABLE expenses_v1');
        }
      });
    }
  }

  Future<void> _createDBv2OnExecutor(Transaction txn) async {
    // Delegate to the same DDL statements on the transaction executor
    await _createDBv2(_TxnDatabaseAdapter(txn), 2);
  }

  // --- Backward-compatible queries for existing UI (delegated to v2 tables) ---
  Future<String> insertMember({
    required String name,
    required String mobile,
    String? village,
    String? nomineeName,
  }) async {
    final db = await database;
    final id = _uuid.v4();
    final now = DateTime.now().toIso8601String();
    final count = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM members')) ??
        0;
    await db.insert('members', {
      'id': id,
      'member_code': 'MEM-${(count + 1).toString().padLeft(4, '0')}',
      'name': name.trim(),
      'mobile': mobile.trim(),
      'village': village?.trim(),
      'nominee_name': nomineeName?.trim(),
      'joining_date': now,
      'status': 'active',
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<List<Map<String, dynamic>>> getMembers([String query = '']) async {
    final db = await database;
    if (query.trim().isEmpty) {
      return db.query('members',
          where: 'deleted_at IS NULL', orderBy: 'created_at DESC');
    }
    return db.query(
      'members',
      where: 'deleted_at IS NULL AND (name LIKE ? OR mobile LIKE ? OR member_code LIKE ?)',
      whereArgs: ['%$query%', '%$query%', '%$query%'],
      orderBy: 'name ASC',
    );
  }

  Future<String> insertChitGroup({
    required String name,
    required double totalAmount,
    required int memberCount,
    required double monthlyInstalment,
    required int durationMonths,
    required double commissionPercent,
    String commissionBasis = 'gross_amount',
    String dividendRounding = 'floor_to_rupee',
    int dueDay = 5,
    int auctionDay = 10,
    String status = 'active',
  }) async {
    final db = await database;
    final id = _uuid.v4();
    final now = DateTime.now().toIso8601String();
    final count = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM chit_groups')) ??
        0;
    await db.insert('chit_groups', {
      'id': id,
      'group_code': 'CHT-${(count + 1).toString().padLeft(3, '0')}',
      'name': name.trim(),
      'total_amount_paise': FinancialEngine.rupeesToPaise(totalAmount),
      'member_count': memberCount,
      'monthly_instalment_paise':
          FinancialEngine.rupeesToPaise(monthlyInstalment),
      'duration_months': durationMonths,
      'commission_bps': (commissionPercent * 100).round(),
      'commission_basis': commissionBasis,
      'dividend_rounding': dividendRounding,
      'due_day': dueDay,
      'auction_day': auctionDay,
      'start_date': now,
      'status': status,
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<List<Map<String, dynamic>>> getChitGroups() async {
    final db = await database;
    final rows = await db.query('chit_groups',
        where: 'deleted_at IS NULL', orderBy: 'created_at DESC');
    return rows.map((r) {
      return {
        ...r,
        'total_amount':
            FinancialEngine.paiseToRupees(r['total_amount_paise'] as int),
        'monthly_instalment':
            FinancialEngine.paiseToRupees(r['monthly_instalment_paise'] as int),
        'commission_percent': (r['commission_bps'] as int) / 100.0,
      };
    }).toList();
  }

  Future<List<Map<String, dynamic>>> getRecentCollections(
      {String? groupId, int limit = 20}) async {
    final db = await database;
    final whereGroup = groupId != null ? 'AND p.group_id = ?' : '';
    final args = <Object?>[if (groupId != null) groupId, limit];
    final rows = await db.rawQuery('''
      SELECT p.*, m.name AS member_name, m.mobile AS member_mobile,
             g.name AS group_name, r.receipt_number,
             r.previous_due_paise, r.remaining_due_paise
      FROM payments p
      LEFT JOIN members m ON p.member_id = m.id
      LEFT JOIN chit_groups g ON p.group_id = g.id
      LEFT JOIN receipts r ON r.payment_id = p.id
      WHERE p.is_reversed = 0 AND p.deleted_at IS NULL $whereGroup
      ORDER BY p.collected_at DESC
      LIMIT ?
    ''', args);
    return rows.map((r) {
      return {
        ...r,
        'amount': FinancialEngine.paiseToRupees(r['amount_paise'] as int),
        'month_number': 1,
      };
    }).toList();
  }

  Future<Map<String, dynamic>> getDashboardStats({String? groupId}) async {
    final db = await database;
    final groupFilter = groupId != null ? 'AND group_id = ?' : '';
    final groupArgs = <Object?>[if (groupId != null) groupId];

    final groupsCount = Sqflite.firstIntValue(
          await db.rawQuery(
              "SELECT COUNT(*) FROM chit_groups WHERE status = 'active' AND deleted_at IS NULL"),
        ) ??
        0;
    final membersCount = groupId != null
        ? (Sqflite.firstIntValue(await db.rawQuery(
                "SELECT COUNT(DISTINCT member_id) FROM chit_memberships WHERE group_id = ? AND deleted_at IS NULL",
                [groupId])) ??
            0)
        : (Sqflite.firstIntValue(await db.rawQuery(
                "SELECT COUNT(*) FROM members WHERE status = 'active' AND deleted_at IS NULL")) ??
            0);

    final todayPrefix = DateTime.now().toIso8601String().substring(0, 10);
    final monthPrefix = DateTime.now().toIso8601String().substring(0, 7);

    final todayRes = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 AND collected_at LIKE ? $groupFilter",
      ['$todayPrefix%', ...groupArgs],
    );
    final todayPaise = (todayRes.first['total'] as num?)?.toInt() ?? 0;

    final monthRes = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 AND collected_at LIKE ? $groupFilter",
      ['$monthPrefix%', ...groupArgs],
    );
    final monthPaise = (monthRes.first['total'] as num?)?.toInt() ?? 0;

    final totalRes = await db.rawQuery(
      "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 $groupFilter",
      groupArgs,
    );
    final totalPaise = (totalRes.first['total'] as num?)?.toInt() ?? 0;

    final outRes = await db.rawQuery(
      "SELECT COALESCE(SUM(expected_paise - paid_paise), 0) AS total FROM instalment_schedules WHERE status != 'paid' AND deleted_at IS NULL $groupFilter",
      groupArgs,
    );
    final outstandingPaise = (outRes.first['total'] as num?)?.toInt() ?? 0;

    final overdueCount = Sqflite.firstIntValue(await db.rawQuery(
          "SELECT COUNT(DISTINCT member_id) FROM instalment_schedules WHERE status != 'paid' AND due_date < ? AND deleted_at IS NULL $groupFilter",
          [todayPrefix, ...groupArgs],
        )) ??
        0;

    final pendingPayRes = await db.rawQuery(
      "SELECT COALESCE(SUM(net_payable_paise - paid_paise), 0) AS total, COUNT(*) AS cnt FROM prize_payouts WHERE status != 'completed' AND deleted_at IS NULL $groupFilter",
      groupArgs,
    );
    final pendingPayoutsPaise =
        (pendingPayRes.first['total'] as num?)?.toInt() ?? 0;
    final pendingPayoutsCount =
        (pendingPayRes.first['cnt'] as num?)?.toInt() ?? 0;

    return {
      'activeGroups': groupsCount,
      'totalMembers': membersCount,
      'todayCollection': FinancialEngine.paiseToRupees(todayPaise),
      'todayCollectionPaise': todayPaise,
      'monthCollectionPaise': monthPaise,
      'totalCollected': FinancialEngine.paiseToRupees(totalPaise),
      'totalCollectedPaise': totalPaise,
      'totalOutstandingPaise': outstandingPaise,
      'overdueMembersCount': overdueCount,
      'pendingPayoutsPaise': pendingPayoutsPaise,
      'pendingPayoutsCount': pendingPayoutsCount,
    };
  }

  Future<List<Map<String, dynamic>>> getMemberLedger(String memberId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT p.*, g.name AS group_name
      FROM payments p
      LEFT JOIN chit_groups g ON p.group_id = g.id
      WHERE p.member_id = ? AND p.is_reversed = 0
      ORDER BY p.collected_at DESC
    ''', [memberId]);
    return rows.map((r) {
      return {
        ...r,
        'amount': FinancialEngine.paiseToRupees(r['amount_paise'] as int),
        'month_number': 1,
      };
    }).toList();
  }

  Future<String> insertExpense({
    required String title,
    required String category,
    required double amount,
    required String paymentMode,
    String? notes,
  }) async {
    final db = await database;
    final id = _uuid.v4();
    final now = DateTime.now().toIso8601String();
    await db.insert('expenses', {
      'id': id,
      'title': title.trim(),
      'category': category,
      'amount_paise': FinancialEngine.rupeesToPaise(amount),
      'payment_mode': paymentMode,
      'expense_date': now,
      'notes': notes?.trim(),
      'created_at': now,
      'updated_at': now,
    });
    return id;
  }

  Future<List<Map<String, dynamic>>> getExpenses() async {
    final db = await database;
    final rows = await db.query('expenses',
        where: 'deleted_at IS NULL', orderBy: 'expense_date DESC');
    return rows.map((r) {
      return {
        ...r,
        'amount': FinancialEngine.paiseToRupees(r['amount_paise'] as int),
      };
    }).toList();
  }

  Future<Map<String, double>> getCashbookSummary() async {
    final db = await database;
    final colRes = await db.rawQuery(
      'SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0',
    );
    final payRes = await db.rawQuery(
      'SELECT COALESCE(SUM(paid_paise), 0) AS total FROM prize_payouts WHERE deleted_at IS NULL',
    );
    final expRes = await db.rawQuery(
      'SELECT COALESCE(SUM(amount_paise), 0) AS total FROM expenses WHERE deleted_at IS NULL',
    );
    final commRes = await db.rawQuery(
      'SELECT COALESCE(SUM(foreman_commission_paise), 0) AS total FROM auctions WHERE deleted_at IS NULL',
    );

    return {
      'collections': FinancialEngine.paiseToRupees(
          (colRes.first['total'] as num?)?.toInt() ?? 0),
      'payouts': FinancialEngine.paiseToRupees(
          (payRes.first['total'] as num?)?.toInt() ?? 0),
      'expenses': FinancialEngine.paiseToRupees(
          (expRes.first['total'] as num?)?.toInt() ?? 0),
      'commission': FinancialEngine.paiseToRupees(
          (commRes.first['total'] as num?)?.toInt() ?? 0),
    };
  }

  Future<Map<String, int>> getCashbookSummaryPaise() async {
    final db = await database;
    Future<int> sumQuery(String sql, [List<Object?>? args]) async {
      final res = await db.rawQuery(sql, args);
      return (res.first['total'] as num?)?.toInt() ?? 0;
    }

    final colTotal = await sumQuery(
        'SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0');
    final colCash = await sumQuery(
        "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 AND payment_mode = 'Cash'");
    final colUpi = await sumQuery(
        "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 AND payment_mode = 'UPI'");
    final colBank = await sumQuery(
        "SELECT COALESCE(SUM(amount_paise), 0) AS total FROM payments WHERE is_reversed = 0 AND payment_mode = 'Bank'");

    final payoutObligations = await sumQuery(
        'SELECT COALESCE(SUM(net_payable_paise), 0) AS total FROM prize_payouts WHERE deleted_at IS NULL');
    final payoutsPaid = await sumQuery(
        'SELECT COALESCE(SUM(paid_paise), 0) AS total FROM prize_payouts WHERE deleted_at IS NULL');
    final commission = await sumQuery(
        'SELECT COALESCE(SUM(foreman_commission_paise), 0) AS total FROM auctions WHERE deleted_at IS NULL');
    final expenses = await sumQuery(
        'SELECT COALESCE(SUM(amount_paise), 0) AS total FROM expenses WHERE deleted_at IS NULL');

    return {
      'collectionsPaise': colTotal,
      'cashPaise': colCash,
      'upiPaise': colUpi,
      'bankPaise': colBank,
      'payoutObligationsPaise': payoutObligations,
      'payoutsPaidPaise': payoutsPaid,
      'payoutsPendingPaise':
          (payoutObligations - payoutsPaid).clamp(0, payoutObligations),
      'commissionPaise': commission,
      'expensesPaise': expenses,
    };
  }

  Future<List<Map<String, dynamic>>> getAuctions() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT a.*, m.name AS winner_name, g.name AS group_name,
             COALESCE(pp.status, 'pending') AS payout_status,
             pp.id AS payout_id
      FROM auctions a
      LEFT JOIN members m ON a.winner_member_id = m.id
      LEFT JOIN chit_groups g ON a.group_id = g.id
      LEFT JOIN prize_payouts pp ON pp.auction_id = a.id
      WHERE a.deleted_at IS NULL
      ORDER BY a.auction_date DESC
    ''');
    return rows.map((r) {
      return {
        ...r,
        'month_number': r['auction_number'],
        'bid_amount':
            FinancialEngine.paiseToRupees(r['bid_discount_paise'] as int),
        'foreman_commission':
            FinancialEngine.paiseToRupees(r['foreman_commission_paise'] as int),
        'dividend_per_member': FinancialEngine.paiseToRupees(
            r['dividend_per_member_paise'] as int),
        'winner_payout':
            FinancialEngine.paiseToRupees(r['winner_payout_paise'] as int),
      };
    }).toList();
  }
}

/// Minimal adapter so `_createDBv2` can run inside `onUpgrade`'s `Transaction`.
class _TxnDatabaseAdapter implements Database {
  final Transaction _txn;
  _TxnDatabaseAdapter(this._txn);

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _txn.execute(sql, arguments);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
