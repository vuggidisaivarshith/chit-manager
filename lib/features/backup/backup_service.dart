import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import '../../data/database_helper.dart';

class BackupService {
  static Future<String> exportJsonBackup() async {
    final db = await DatabaseHelper.instance.database;
    final members = await db.query('members');
    final groups = await db.query('chit_groups');
    final collections = await db.query('collections');
    final auctions = await db.query('auctions');
    final expenses = await db.query('expenses');

    final payload = {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'data': {
        'members': members,
        'chit_groups': groups,
        'collections': collections,
        'auctions': auctions,
        'expenses': expenses,
      },
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static Map<String, int>? validateBackup(String jsonStr) {
    try {
      final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
      if (decoded['version'] == null || decoded['data'] == null) return null;
      final data = decoded['data'] as Map<String, dynamic>;
      return {
        'members': (data['members'] as List?)?.length ?? 0,
        'chit_groups': (data['chit_groups'] as List?)?.length ?? 0,
        'collections': (data['collections'] as List?)?.length ?? 0,
        'auctions': (data['auctions'] as List?)?.length ?? 0,
        'expenses': (data['expenses'] as List?)?.length ?? 0,
      };
    } catch (_) {
      return null;
    }
  }

  static Future<void> restoreJsonBackup(String jsonStr) async {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>;
    final db = await DatabaseHelper.instance.database;

    await db.transaction((txn) async {
      for (final table in [
        'members',
        'chit_groups',
        'collections',
        'auctions',
        'expenses'
      ]) {
        await txn.delete(table);
        final rows = (data[table] as List?) ?? [];
        for (final row in rows) {
          await txn.insert(
            table,
            Map<String, dynamic>.from(row as Map),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  static Future<String> exportCollectionsCsv() async {
    final rows = await DatabaseHelper.instance.getRecentCollections();
    final buf = StringBuffer(
        'ReceiptID,Member,Mobile,Group,Month,Amount,Mode,CollectedAt\n');
    for (final r in rows) {
      buf.writeln(
        '"${r['id']}","${r['member_name'] ?? ''}","${r['member_mobile'] ?? ''}","${r['group_name'] ?? ''}",${r['month_number']},${r['amount']},"${r['payment_mode']}","${r['collected_at']}"',
      );
    }
    return buf.toString();
  }
}
