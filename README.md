# doc_numbers

Generate invoice, receipt and purchase order numbers such as
`INV-2026-000001` in Dart or Flutter. No runtime dependencies.

## Quick start

```sh
dart pub add doc_numbers
```

```dart
import 'package:doc_numbers/doc_numbers.dart';

Future<void> main() async {
  final storage = InMemorySequenceStorage();
  final invoices = DocumentNumberGenerator(
    pattern: 'INV-{YYYY}-{SEQ:6}',
    sequence: 'invoices',
    reset: ResetPolicy.yearly,
    storage: storage,
  );

  final date = DateTime.utc(2026, 12, 31);
  print(await invoices.preview(at: date)); // INV-2026-000001
  print(await invoices.next(at: date));    // INV-2026-000001
  print(await invoices.next(at: date));    // INV-2026-000002
  print(await invoices.next(at: DateTime.utc(2027))); // INV-2027-000001
}
```

Use `preview()` for draft screens. Always save the value returned by
`next()` because another writer may reserve the previewed number first.

## Templates

| Field | Meaning | Example |
| --- | --- | --- |
| `{SEQ}` | Counter starting at one | 42 |
| `{SEQ:4}` | Minimum width from 1 to 64, never truncated | 0042 |
| `{YYYY}` | Calendar year | 2026 |
| `{MM}` | Month | 03 |
| `{DD}` | Day of month | 09 |
| `{branch}` | Value supplied in `placeholders` | CAI |

Include exactly one sequence field. Braces are reserved for fields.
Names are case-sensitive ASCII identifiers. Values are inserted verbatim.
Invalid templates throw `FormatException` before accessing storage.

| ResetPolicy | Required date fields | Example template |
| --- | --- | --- |
| never (default) | None | `RET-{branch}-{SEQ:5}` |
| yearly | YYYY | `INV-{YYYY}-{SEQ:6}` |
| monthly | YYYY, MM | `PO-{YYYY}-{MM}-{SEQ:4}` |
| daily | YYYY, MM, DD | `REC-{YYYY}{MM}{DD}-{SEQ:3}` |

Each period has a separate counter. Backdated calls resume that period.
The generator uses the supplied date as-is, without timezone conversion.
Use `clock: () => DateTime.now().toUtc()` for UTC or supply your business
calendar date with `at`. The default clock uses local time.

## Independent branches

```dart
DocumentNumberGenerator returnsFor(String branch, SequenceStorage storage) {
  return DocumentNumberGenerator(
    pattern: 'RET-{branch}-{SEQ:5}',
    placeholders: {'branch': branch},
    sequence: 'returns:$branch',
    storage: storage,
  );
}
```

Counters are keyed by sequence, reset policy and period. The sequence
defaults to the raw template, so changing placeholder values alone shares
the counter. Specify a stable sequence to keep counting across template
changes. Changing the reset policy creates a separate series. Keep outputs
distinct across series and use separators around variable-length fields.

## Persistence and concurrency

`InMemorySequenceStorage` is for tests and temporary numbers. Reuse the same
instance within one isolate. Its counters disappear when the app stops.

For durable numbers, implement `SequenceStorage` in your database. Store
each opaque key exactly as received. Return zero from `current` for absent
keys. Implement `increment` as one atomic operation returning the new value
between 1 and 9007199254740991. A read followed by an unprotected write
can issue duplicates.

See [the SQLite example](example/sqlite.dart) for an UPSERT with RETURNING
(SQLite 3.35+). It uses the separate `sqlite3` package. Run it twice from
this repository to see the counter persist in `invoices.sqlite`.

```sh
dart pub get
dart run example/sqlite.dart
```

All writers must share an atomic backend for shared numbering. Independent
offline databases can issue identical numbers. Enforce uniqueness on the
final number in your document table. A reservation can leave a gap if
saving the document fails. To roll both changes back together, use the
same database transaction and expose the number only after commit.
