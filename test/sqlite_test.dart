@TestOn('vm')
library;

import 'dart:io';
import 'dart:isolate';

import 'package:doc_numbers/doc_numbers.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

import '../example/sqlite.dart';

Future<List<String>> issue(String path, int count) async {
  final db = sqlite3.open(path);
  try {
    db.execute('PRAGMA busy_timeout = 10000');
    final generator = DocumentNumberGenerator(
      pattern: 'R-{SEQ}',
      storage: SqliteSequenceStorage(db),
    );
    final values = <String>[];
    for (var i = 0; i < count; i++) {
      values.add(await generator.next());
    }
    return values;
  } finally {
    db.close();
  }
}

void main() {
  test(
    'independent SQLite connections allocate once and survive reopening',
    () async {
      final dir = Directory.systemTemp.createTempSync('doc_numbers_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = dir.uri.resolve('test.sqlite').toFilePath();
      final results = await Future.wait(
        List.generate(4, (_) => Isolate.run(() => issue(path, 25))),
      );
      expect(
        results.expand((v) => v),
        unorderedEquals(List.generate(100, (i) => 'R-${i + 1}')),
      );
      final db = sqlite3.open(path);
      addTearDown(db.close);
      final generator = DocumentNumberGenerator(
        pattern: 'R-{SEQ}',
        storage: SqliteSequenceStorage(db),
      );
      expect(await generator.preview(), 'R-101');
      expect(await generator.next(), 'R-101');
    },
  );
}
