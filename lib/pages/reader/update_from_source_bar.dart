import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/cooldown.dart';
import '../../widgets/kit/kit.dart';
import 'reader_ui.dart';
import 'supersession_confirm.dart';

/// `screens/reader.md` §Source freshness — **Update from {Provider}, any time**
/// (5.12.0, ADR-172). The banner offers the update only when the provider copy
/// is newer; this is the reader pulling the current version NOW, whatever
/// freshness says and without waiting out a sync's 30-minute quiet period.
/// Same endpoint, same confirm and the same wait key as the banner, so the two
/// controls hold together. Write before you move: nothing changes until the
/// call has succeeded. Web: `src/pages/reader/UpdateFromSourceBar.jsx`.
///
/// Its provenance line says whether the source stays in sync (5.118.0,
/// ADR-311; kit §53): kept in sync, held by the reader's own edits, paused, or
/// imported and changed only when the reader asks. Until 5.118.0 it said
/// "Imported from {Provider}" of every cloud source, synced or not.
class UpdateFromSourceBar extends StatefulWidget {
  final String docId;
  final Document doc;

  /// A passage of this source carries the reader's edits, which a sync never
  /// replaces.
  final bool edited;
  const UpdateFromSourceBar(
      {super.key, required this.docId, required this.doc, this.edited = false});

  @override
  State<UpdateFromSourceBar> createState() => _UpdateFromSourceBarState();
}

class _UpdateFromSourceBarState extends State<UpdateFromSourceBar> {
  bool _updating = false;
  bool _asking = false;
  bool _queued = false;
  String? _error;

  /// One object per refusal that arrived. On a phone the bar can sit at the
  /// foot of the page's scroller, so the line under it lay under the tab bar;
  /// it comes into view when it arrives (F-194; web errRef, 19003d4).
  Object? _errorArrival;

  String? get _provider => widget.doc.sourceIntegration?['provider'] as String?;

  /// The run this bar queued has moved the document: from here its status says
  /// the rest, and a settled source is offered its update again.
  @override
  void didUpdateWidget(UpdateFromSourceBar old) {
    super.didUpdateWidget(old);
    if (old.doc.status != widget.doc.status ||
        old.doc.processedAt != widget.doc.processedAt) {
      _queued = false;
    }
  }

  Future<void> _update() async {
    setState(() {
      _updating = true;
      _error = null;
    });
    final res = await SupersessionConfirm.run(
      context,
      docId: widget.docId,
      title: SupersessionConfirm.updateTitle,
      lead: SupersessionConfirm.updateLead(_provider),
      confirmLabel: SupersessionConfirm.updateConfirmLabel,
      study: SupersessionConfirm.updateStudy,
      editedBy: SupersessionConfirm.updateEditedBy(_provider),
      onAsking: (a) => setState(() => _asking = a),
      action: () async {
        try {
          await Api.instance.updateFromSource(widget.docId);
          return null;
        } on ApiException catch (e) {
          return e.message;
        } catch (_) {
          return 'Update failed.';
        }
      },
      waitKey: WaitKey.sourceRefresh(widget.docId),
    );
    if (!mounted) return;
    setState(() {
      _updating = false;
      switch (res.outcome) {
        case SupersessionOutcome.done:
          _queued = true;
        case SupersessionOutcome.refused:
          // A cooldown with its number is the control's wait and says itself
          // until it ends (4.107.0, ADR-140).
          _error = res.waits ? null : res.message;
          _errorArrival = _error == null ? null : Object();
        case SupersessionOutcome.kept:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = _provider;
    if (provider == null || widget.doc.status != DocumentStatus.complete) {
      return const SizedBox.shrink();
    }
    final name = SupersessionConfirm.providerName(provider);
    return KitWait(
      waitKey: WaitKey.sourceRefresh(widget.docId),
      builder: (context, wait) {
        final slot = kitRefusalSlot(wait, _error);
        return Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_queued)
                ReaderNote(
                  'Update queued. NoteLetter is importing this source from '
                  '$name again, and the text will refresh when it’s done.',
                )
              else
                KitPanelBar(
                  lead: KitSyncSentence(doc: widget.doc, edited: widget.edited),
                  controls: [
                    KitButton.secondary(
                      _updating ? 'Queuing' : 'Update from $name',
                      wait: _updating ? 0 : wait.left,
                      busy: _updating && !_asking,
                      onPressed: _updating ? null : _update,
                    ),
                  ],
                ),
              if (slot != null) ...[
                const SizedBox(height: 6),
                KitIntoView(
                  arrival: _error != null ? _errorArrival : null,
                  child: slot,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
