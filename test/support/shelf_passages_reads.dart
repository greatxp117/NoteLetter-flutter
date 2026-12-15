// The shelf page reads its *Passages from other sources* once, through
// `FirestoreService.instance` (5.115.0, ADR-310). A test that mounts the page
// with no Firebase app would see that read refused and the section's §14.2
// line drawn, so it installs this double: the read answers [rows], or
// refuses with [error].
import 'package:flutter_app/models/chunk.dart';
import 'package:flutter_app/services/firestore_service.dart';
import 'package:flutter_test/flutter_test.dart';

class ShelfPassagesReads extends FirestoreService {
  ShelfPassagesReads({this.rows = const [], this.error}) : super.stub();

  final List<Chunk> rows;
  final Object? error;

  /// The shelf ids each read asked for, in order.
  final List<Set<String>> asked = [];

  @override
  String? get currentUid => 'u1';

  @override
  Future<List<Chunk>> listShelfPassages(Iterable<String> shelfIds) async {
    asked.add(shelfIds.toSet());
    if (error != null) throw error!;
    return rows;
  }
}

/// Installs a [ShelfPassagesReads] for every test in the file, and resets it.
void useShelfPassagesReads() {
  setUp(() => FirestoreService.instance = ShelfPassagesReads());
  tearDown(FirestoreService.resetInstance);
}
