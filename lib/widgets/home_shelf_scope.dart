import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../models/document.dart';
import '../state/documents_notifier.dart';
import '../state/tags_notifier.dart';
import 'kit/kit.dart';

/// Provides [KitHomeShelf], and [KitHeldDocs] beside it (web `App.jsx`'s
/// `HeldDocsProvider`), from the app's ONE documents and ONE tags
/// subscription, above every route and overlay (ADR-306; web `App.jsx`'s
/// `HomeShelfProvider`, filled from `shelfModel(…).homeOf`). Every §33 Cover
/// lead not handed its cloth reads it, so a source draws in its home shelf's
/// colour on screens that hold no shelves — Search, Ask, Activity.
///
/// It only watches: the shell opens both subscriptions (the rail, and the
/// phone's header). Before they answer, and in a tree with neither notifier —
/// a bare widget test, the signed-out pages — every lead is ink.
class HomeShelfScope extends StatelessWidget {
  final Widget child;
  const HomeShelfScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final tags = context.watch<TagsNotifier?>();
    final docs = context.watch<DocumentsNotifier?>();
    final colorOf = <String, String?>{};
    if (tags != null && docs != null) {
      final homeOf = kitShelfModel(tags.tags, docs.documents).homeOf;
      for (final e in homeOf.entries) {
        colorOf[e.key] = e.value.color;
      }
    }
    return KitHomeShelf(
      colorOf: colorOf,
      child: _HeldDocs(
        documents: docs == null || docs.loading || docs.error != null
            ? null
            : docs.documents,
        child: child,
      ),
    );
  }
}

/// [KitHeldDocs], its map made once for each list the read hands over: a tags
/// snapshot rebuilds the scope, and no letter's cover needs to hear of it.
class _HeldDocs extends StatefulWidget {
  final List<Document>? documents;
  final Widget child;
  const _HeldDocs({required this.documents, required this.child});

  @override
  State<_HeldDocs> createState() => _HeldDocsState();
}

class _HeldDocsState extends State<_HeldDocs> {
  late Map<String, Document>? _docs = _byId();

  Map<String, Document>? _byId() {
    final docs = widget.documents;
    return docs == null ? null : {for (final d in docs) d.id: d};
  }

  @override
  void didUpdateWidget(_HeldDocs old) {
    super.didUpdateWidget(old);
    if (!identical(old.documents, widget.documents)) _docs = _byId();
  }

  @override
  Widget build(BuildContext context) =>
      KitHeldDocs(docs: _docs, child: widget.child);
}
