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
