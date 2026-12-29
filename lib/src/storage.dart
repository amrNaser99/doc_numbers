/// A counter per opaque, case-sensitive key. Missing counters start at zero.
///
/// Persistent implementations must preserve keys verbatim and commit each
/// increment atomically across all writers sharing the same database.
abstract interface class SequenceStorage {
  /// Returns the last allocated value, or zero for a new key.
  Future<int> current(String key);

  /// Increments once and returns the newly allocated value in one operation.
  ///
  /// Throw on failure or exhaustion. Never wrap around or reuse a value.
  Future<int> increment(String key);
}

/// Volatile counters shared only by callers using this instance in one isolate.
final class InMemorySequenceStorage implements SequenceStorage {
  final _values = <String, int>{};

  @override
  Future<int> current(String key) async => _values[key] ?? 0;

  @override
  Future<int> increment(String key) async {
    // Keep the entire read-modify-write synchronous, even on the web.
    final value = _values[key] ?? 0;
    if (value >= maxCounter) throw StateError('Counter exhausted');
    return _values[key] = value + 1;
  }
}

// Largest consecutive safe integer on JavaScript targets.
const maxCounter = 9007199254740991;
