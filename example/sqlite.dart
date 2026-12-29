import 'package:doc_numbers/doc_numbers.dart';
import 'package:sqlite3/sqlite3.dart';

/// Use SQLite 3.35+ for RETURNING. The caller owns the connection.
final class SqliteSequenceStorage implements SequenceStorage {
  SqliteSequenceStorage(this.db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS doc_sequences (
        id TEXT PRIMARY KEY NOT NULL,
        value INTEGER NOT NULL CHECK(value BETWEEN 1 AND 9007199254740991)
      )
    ''');
  }

  final Database db;

  @override
  Future<int> current(String key) async {
    final rows = db.select('SELECT value FROM doc_sequences WHERE id = ?', [
      key,
    ]);
    return rows.isEmpty ? 0 : rows.single['value'] as int;
  }

  @override
  Future<int> increment(String key) async {
    final rows = db.select(
      '''
      INSERT INTO doc_sequences(id, value) VALUES (?, 1)
      ON CONFLICT(id) DO UPDATE SET value = value + 1
      RETURNING value
    ''',
      [key],
    );
    return rows.single['value'] as int;
  }
}

Future<void> main() async {
  final db = sqlite3.open('invoices.sqlite');
  try {
    final invoices = DocumentNumberGenerator(
      pattern: 'INV-{YYYY}-{SEQ:6}',
      reset: ResetPolicy.yearly,
      storage: SqliteSequenceStorage(db),
    );
    print(await invoices.next());
  } finally {
    db.close();
  }
}
