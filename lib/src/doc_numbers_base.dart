import 'dart:convert';

import 'storage.dart';

/// Calendar period used to partition a sequence.
enum ResetPolicy {
  /// Keep counting across all dates.
  never,

  /// Start at one each calendar year.
  yearly,

  /// Start at one each calendar month.
  monthly,

  /// Start at one each calendar day.
  daily,
}

/// Formats document numbers using a shared [SequenceStorage].
///
/// Use a stable [sequence] when multiple formats should share a counter.
final class DocumentNumberGenerator {
  /// Creates a generator and validates its template before accessing storage.
  ///
  /// [pattern] requires one `{SEQ}` or `{SEQ:6}` (width 1–64).
  /// Include YYYY for yearly resets, YYYY and MM for monthly resets,
  /// and YYYY, MM and DD for daily resets, each enclosed in braces.
  /// Custom [placeholders] are copied and substituted literally.
  /// [clock] defaults to local time.
  DocumentNumberGenerator({
    required this.pattern,
    required this.storage,
    this.reset = ResetPolicy.never,
    String? sequence,
    Map<String, String> placeholders = const {},
    DateTime Function()? clock,
  }) : sequence = sequence ?? pattern,
       _clock = clock ?? DateTime.now {
    if (this.sequence.trim().isEmpty) {
      throw ArgumentError.value(this.sequence, 'sequence', 'Cannot be blank');
    }
    for (final name in placeholders.keys) {
      if (!_identifier.hasMatch(name) ||
          _dates.containsKey(name) ||
          name == 'SEQ') {
        throw ArgumentError.value(
          name,
          'placeholders',
          'Invalid or reserved name',
        );
      }
    }
    final found = <String>{};
    var offset = 0;
    for (final match in _token.allMatches(pattern)) {
      _parts.add(pattern.substring(offset, match.start));
      offset = match.end;
      final name = match[1];
      if (name == null || (name != 'SEQ' && match[2] != null)) {
        throw FormatException('Invalid placeholder', pattern, match.start);
      }
      if (name == 'SEQ') {
        if (!found.add(name)) {
          throw FormatException(
            'Only one SEQ is allowed',
            pattern,
            match.start,
          );
        }
        _width = int.tryParse(match[2] ?? '1') ?? 0;
        if (_width < 1 || _width > 64) {
          throw FormatException(
            'SEQ width must be 1 to 64',
            pattern,
            match.start,
          );
        }
        _parts.add(_Field.seq);
      } else if (_dates.containsKey(name)) {
        found.add(name);
        _parts.add(_dates[name]!);
      } else if (placeholders.containsKey(name)) {
        _parts.add(placeholders[name]!);
      } else {
        throw FormatException(
          'Unknown placeholder $name',
          pattern,
          match.start,
        );
      }
    }
    _parts.add(pattern.substring(offset));
    final requiredFields = switch (reset) {
      ResetPolicy.never => const ['SEQ'],
      ResetPolicy.yearly => const ['SEQ', 'YYYY'],
      ResetPolicy.monthly => const ['SEQ', 'YYYY', 'MM'],
      ResetPolicy.daily => const ['SEQ', 'YYYY', 'MM', 'DD'],
    };
    for (final name in requiredFields) {
      if (!found.contains(name)) {
        throw FormatException('Missing {$name}', pattern);
      }
    }
  }

  /// Template supplied at construction.
  final String pattern;

  /// Stable counter namespace. Defaults to the unexpanded pattern.
  final String sequence;

  /// How often the counter starts a new calendar period.
  final ResetPolicy reset;

  /// Backend shared by all writers for this sequence.
  final SequenceStorage storage;

  static final _identifier = RegExp(r'^[A-Za-z_][A-Za-z_0-9]*$');
  static final _token = RegExp(
    r'\{([A-Za-z_][A-Za-z_0-9]*)(?::([0-9]+))?\}|[{}]',
  );
  static const _dates = {
    'YYYY': _Field.year,
    'MM': _Field.month,
    'DD': _Field.day,
  };
  final DateTime Function() _clock;
  final _parts = <Object>[];
  late final int _width;

  /// Reserves and formats a number. [at] overrides the clock for this call.
  Future<String> next({DateTime? at}) =>
      _generate(at ?? _clock(), reserve: true);

  /// Predicts the next number without reserving it. Concurrent writers can
  /// immediately invalidate this result.
  Future<String> preview({DateTime? at}) =>
      _generate(at ?? _clock(), reserve: false);

  Future<String> _generate(DateTime date, {required bool reserve}) async {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final period = switch (reset) {
      ResetPolicy.never => '',
      ResetPolicy.yearly => year,
      ResetPolicy.monthly => '$year-$month',
      ResetPolicy.daily => '$year-$month-$day',
    };
    final key = jsonEncode(['doc_numbers', sequence, reset.name, period]);
    final value = reserve
        ? await storage.increment(key)
        : await storage.current(key) + 1;
    if (value < 1 || value > maxCounter) {
      throw StateError('Counter outside the safe integer range');
    }
    return _parts
        .map(
          (part) => switch (part) {
            _Field.seq => value.toString().padLeft(_width, '0'),
            _Field.year => year,
            _Field.month => month,
            _Field.day => day,
            _ => part as String,
          },
        )
        .join();
  }
}

enum _Field { seq, year, month, day }
