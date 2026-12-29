![doc_numbers — Sequential numbers for invoices, receipts and purchase orders](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/cover.png)

[![pub.dev](https://img.shields.io/pub/v/doc_numbers.svg)](https://pub.dev/packages/doc_numbers)
[![Dart SDK](https://img.shields.io/badge/Dart-%5E3.9.0-1554be)](https://dart.dev/)
[![MIT License](https://img.shields.io/badge/license-MIT-00675c)](https://github.com/amrNaser99/doc_numbers/blob/main/LICENSE)

Generate numbers like **INV-CAI-2026-000042** in Dart and Flutter. Give each
branch its own counter, restart at calendar boundaries and preview the next
number while a customer edits an order. No runtime dependencies.

[Quick start](#quick-start) · [Patterns](#patterns) · [SQLite](#sqlite) · [Generator source](https://github.com/amrNaser99/doc_numbers/blob/main/lib/src/doc_numbers_base.dart) · [Report an issue](https://github.com/amrNaser99/doc_numbers/issues)

## Quick start

Run `flutter pub add doc_numbers` in a Flutter project or
`dart pub add doc_numbers` in a Dart project.

### Issue an invoice

This example uses a fixed date so you can see what happens on January 1.

```dart
import 'package:doc_numbers/doc_numbers.dart';

Future<void> main() async {
  final invoices = DocumentNumberGenerator(
    pattern: 'INV-{branch}-{YYYY}-{SEQ:6}',
    sequence: 'invoices:CAI',
    placeholders: {'branch': 'CAI'},
    reset: ResetPolicy.yearly,
    storage: InMemorySequenceStorage(),
  );
  final date = DateTime.utc(2026, 12, 31);
  print(await invoices.preview(at: date)); // INV-CAI-2026-000001
  print(await invoices.next(at: date)); // INV-CAI-2026-000001
  print(await invoices.next(at: date)); // INV-CAI-2026-000002
  print(await invoices.next(at: DateTime.utc(2027))); // INV-CAI-2027-000001
}
```

**Save the result of `next()`.** A preview leaves the counter unchanged.
Another writer may take that number before the draft is saved.
The in-memory store loses its counters when the app exits. For invoices
that need to survive a restart, see [SQLite](#sqlite).

[![Preview and reserve a Cairo invoice, increment the counter and start a new year](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/invoice.gif)](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/invoice.mp4)

[Download invoice walkthrough · MP4 · 20 seconds](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/invoice.mp4) · [Dart example](https://github.com/amrNaser99/doc_numbers/blob/main/example/doc_numbers_example.dart)

## Patterns

The pattern `INV-{branch}-{YYYY}-{SEQ:6}` produces this number for
the 42nd Cairo invoice of 2026.

![INV is the literal prefix, CAI is the branch, 2026 is the year and 000042 is the padded counter](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/pattern.png)

| Field | Meaning | Example |
| --- | --- | --- |
| `{SEQ}` | Counter starting at one | `42` |
| `{SEQ:4}` | Minimum width (1–64). Larger values keep all digits. | `0042` |
| `{YYYY}` | Calendar year | `2026` |
| `{MM}` | Month | `03` |
| `{DD}` | Day of month | `09` |
| `{branch}` | Literal value from `placeholders` | `CAI` |

Include exactly one sequence field. Braces are reserved for fields.
Custom names are case-sensitive ASCII identifiers. The generator throws
`FormatException` for malformed patterns or missing fields before it touches storage.

### Choose a reset policy

| ResetPolicy | Required date fields | Example template |
| --- | --- | --- |
| `never` (default) | None | `RET-{branch}-{SEQ:5}` |
| `yearly` | YYYY | `INV-{YYYY}-{SEQ:6}` |
| `monthly` | YYYY, MM | `PO-{YYYY}-{MM}-{SEQ:4}` |
| `daily` | YYYY, MM, DD | `REC-{YYYY}{MM}{DD}-{SEQ:3}` |

Each period keeps its own counter. If you backdate a receipt to yesterday,
the generator resumes yesterday’s sequence. The default clock uses local time.
Use `clock: () => DateTime.now().toUtc()` for UTC or pass the business date
with `at`. The generator uses that date without timezone conversion.

### Keep branch counters separate

Use the branch in both the visible number and the storage key.
Changing only the placeholder value shares the same counter.

```dart
Future<void> demoBranches() async {
  final storage = InMemorySequenceStorage();
  DocumentNumberGenerator returnsFor(String branch) => DocumentNumberGenerator(
    pattern: 'RET-{branch}-{SEQ:3}',
    placeholders: {'branch': branch},
    sequence: 'returns:$branch',
    storage: storage,
  );

  print(await returnsFor('CAI').next()); // RET-CAI-001
  print(await returnsFor('ALX').next()); // RET-ALX-001
  print(await returnsFor('CAI').next()); // RET-CAI-002
}
```

The storage key combines `sequence`, reset policy and period. By default,
`sequence` is the unexpanded pattern. Give it a stable name to preserve the
counter when you change the format. Changing the reset policy creates a new series.

## SQLite

The [SQLite example](https://github.com/amrNaser99/doc_numbers/blob/main/example/sqlite.dart)
uses the separate `sqlite3` package and a single atomic UPSERT with
`RETURNING` (SQLite 3.35+). Run it twice from the same directory.

```sh
git clone https://github.com/amrNaser99/doc_numbers
cd doc_numbers
dart pub get
dart run example/sqlite.dart
dart run example/sqlite.dart
```

The first run creates `invoices.sqlite`. The second process opens the same
file and issues the next number. With a fresh database in 2026, you get
`INV-2026-000001` followed by `INV-2026-000002`.

[![Two Dart processes opening the same SQLite file issue consecutive invoice numbers](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/sqlite.gif)](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/sqlite.mp4)

[Download SQLite walkthrough · MP4 · 16 seconds](https://raw.githubusercontent.com/amrNaser99/doc_numbers/main/assets/sqlite.mp4) · [Concurrency test](https://github.com/amrNaser99/doc_numbers/blob/main/test/sqlite_test.dart)

### Connect another database

Implement `SequenceStorage` with two operations. Preserve the opaque,
case-sensitive key exactly as received.

| Method | Contract |
| --- | --- |
| `current(key)` | Read the last allocated value, or zero if the key is absent. |
| `increment(key)` | Atomically increment and return the new value from 1 to 9007199254740991. Throw on failure or exhaustion. |

All writers for a series must share the same atomic backend.
Independent offline databases can issue duplicate numbers. Enforce uniqueness
on the final document number in your database.

A failed save can leave a gap. To roll back both changes together, reserve
the number and insert the document in the same transaction. Show the final
number to the customer only after commit.
