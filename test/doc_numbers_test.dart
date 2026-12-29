import 'package:doc_numbers/doc_numbers.dart';
import 'package:test/test.dart';

void main() {
  late SequenceStorage storage;
  setUp(() => storage = InMemorySequenceStorage());

  DocumentNumberGenerator make(
    String pattern, {
    String? sequence,
    ResetPolicy reset = ResetPolicy.never,
  }) => DocumentNumberGenerator(
    pattern: pattern,
    storage: storage,
    sequence: sequence,
    reset: reset,
  );

  test('preview never allocates and padding expands', () async {
    final g = make('فاتورة-{SEQ:1}');
    expect(await g.preview(), 'فاتورة-1');
    for (var i = 1; i <= 12; i++) {
      expect(await g.preview(), 'فاتورة-$i');
      expect(await g.next(), 'فاتورة-$i');
    }
  });

  test('custom values are literal and copied at construction', () async {
    final values = {'branch': 'CAI-{SEQ}'};
    final g = DocumentNumberGenerator(
      pattern: '{branch}/{branch}/{SEQ:4}',
      storage: storage,
      placeholders: values,
    );
    values.clear();
    expect(await g.next(), 'CAI-{SEQ}/CAI-{SEQ}/0001');
  });

  test('namespaces isolate or share counters across templates', () async {
    expect(await make('A{SEQ}').next(), 'A1');
    expect(await make('B{SEQ}').next(), 'B1');
    expect(await make('B{SEQ}', sequence: 'A{SEQ}').next(), 'B2');
    expect(await make('A{SEQ}', sequence: 'new').next(), 'A1');
  });

  test('multiple generators share one atomic memory counter', () async {
    final calls = List.generate(1000, (_) => make('{SEQ}').next());
    expect(
      await Future.wait(calls),
      unorderedEquals(List.generate(1000, (i) => '${i + 1}')),
    );
  });

  for (final policy in ResetPolicy.values) {
    test('calendar boundaries and backdating for $policy', () async {
      var now = DateTime.utc(2024, 2, 28);
      final g = DocumentNumberGenerator(
        pattern: '{YYYY}{MM}{DD}-{SEQ:3}',
        storage: storage,
        reset: policy,
        clock: () => now,
      );
      expect(await g.next(), '20240228-001');
      now = DateTime.utc(2024, 2, 29);
      expect(
        await g.next(),
        policy == ResetPolicy.daily ? '20240229-001' : '20240229-002',
      );
      expect(await g.next(at: DateTime.utc(2024, 3)), switch (policy) {
        ResetPolicy.daily || ResetPolicy.monthly => '20240301-001',
        _ => '20240301-003',
      });
      expect(
        await g.next(at: DateTime.utc(2025, 2, 28)),
        policy == ResetPolicy.never ? '20250228-004' : '20250228-001',
      );
      expect(await g.next(at: DateTime.utc(2024, 2, 28)), switch (policy) {
        ResetPolicy.never => '20240228-005',
        ResetPolicy.yearly => '20240228-004',
        ResetPolicy.monthly => '20240228-003',
        ResetPolicy.daily => '20240228-002',
      });
    });
  }

  for (final pattern in [
    'INV',
    '{SEQ}{SEQ}',
    '{SEQ:0}',
    '{SEQ:65}',
    '{SEQ:-2}',
    '{SEQ:}',
    '{SEQ}{',
    '}{SEQ}',
    '{UNKNOWN}{SEQ}',
    '{MM:2}{SEQ}',
    '{{SEQ}}',
  ]) {
    test(
      'rejects $pattern',
      () => expect(() => make(pattern), throwsFormatException),
    );
  }

  test('requires period tokens', () {
    expect(
      () => make('{SEQ}', reset: ResetPolicy.yearly),
      throwsFormatException,
    );
    expect(
      () => make('{YYYY}{SEQ}', reset: ResetPolicy.monthly),
      throwsFormatException,
    );
    expect(
      () => make('{YYYY}{MM}{SEQ}', reset: ResetPolicy.daily),
      throwsFormatException,
    );
  });

  test('rejects invalid keys', () {
    expect(() => make('{SEQ}', sequence: ' '), throwsArgumentError);
    for (final key in ['SEQ', 'MM', 'bad-key', '']) {
      expect(
        () => DocumentNumberGenerator(
          pattern: '{SEQ}',
          storage: storage,
          placeholders: {key: 'x'},
        ),
        throwsArgumentError,
      );
    }
  });

  test('rejects invalid backend values and propagates failures', () async {
    final g = DocumentNumberGenerator(
      pattern: '{SEQ}',
      storage: _BrokenStorage(),
    );
    await expectLater(g.next(), throwsStateError);
    await expectLater(g.preview(), throwsStateError);
    await expectLater(g.next(), throwsUnsupportedError);
  });
}

class _BrokenStorage implements SequenceStorage {
  bool failed = false;
  @override
  Future<int> increment(String key) async {
    if (failed) throw UnsupportedError('offline');
    failed = true;
    return 0;
  }

  @override
  Future<int> current(String key) async => 9007199254740991;
}
