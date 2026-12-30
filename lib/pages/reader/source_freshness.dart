
import 'package:flutter/material.dart';
import '../../models/document.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../shared/cooldown.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import 'supersession_confirm.dart';

const _providerName = {
  'google_drive': 'Google Drive',
  'onedrive': 'OneDrive',
  'dropbox': 'Dropbox',
  'notion': 'Notion',
};

/// Reader source-freshness banner (1.4.0, ADR-007). For cloud-imported docs
/// (`source_integration`, `status: complete`), calls `fn_check_source_freshness`
/// AT MOST ONCE per document per app session (module-level cache; never a poll —
/// INV-02). `newer_at_provider` → "Update from source" (`fn_update_from_source`).
/// `missing_at_provider` → muted note. Check failures degrade silently.
class SourceFreshness extends StatefulWidget {
  final String docId;
  final Document doc;

  /// The space above the notice: in the masthead, [KitReaderMastNote.gap]
  /// (16, 10 on a short screen).
  final double top;
  const SourceFreshness({
    super.key,
    required this.docId,
    required this.doc,
    this.top = 12,
  });

  /// Session cache: docId → freshness result (or null = checked & irrelevant).
  /// **Only a check that ANSWERED is cached** — see the `catchError` below.
  static final Map<String, Map<String, dynamic>?> _cache = {};

  /// The cache is a process-lifetime static, so a suite that fills it leaks
  /// into whatever runs next — the same one-way door `test_isolation_test`
  /// refuses for the service singletons.
  @visibleForTesting
  static void resetCacheForTest() => _cache.clear();

  @visibleForTesting
  static bool debugCacheHas(String docId) => _cache.containsKey(docId);

  @override
  State<SourceFreshness> createState() => _SourceFreshnessState();
}

class _SourceFreshnessState extends State<SourceFreshness> {
  Map<String, dynamic>? _freshness;
  bool _updating = false;
  bool _asking = false;
  bool _queued = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final doc = widget.doc;
    if (doc.sourceIntegration == null || doc.status != DocumentStatus.complete) {
      return;
    }
    if (SourceFreshness._cache.containsKey(widget.docId)) {
      _freshness = SourceFreshness._cache[widget.docId];
      return;
    }
    Api.instance.checkSourceFreshness(widget.docId).then((res) {
      SourceFreshness._cache[widget.docId] = res;
      if (mounted) setState(() => _freshness = res);
    }).catchError((_) {
      // Degrade silently — the reader never blocks on the freshness check —
      // but do NOT cache the failure. A cached `null` is indistinguishable
      // from "checked, nothing to say", and it lasted the whole process: one
      // dropped request meant this document could never show its banner again
      // until the app was restarted. Not caching means the next mount asks
      // again, which is still at most once per open (INV-02 forbids a poll,
      // not a retry).
    });
  }

  /// reader.md §Supersession confirm: through the §18 confirm when a passage
  /// was edited (or that could not be checked) — since 5.12.0 an update keeps
  /// the study schedule, so membership no longer asks (ADR-172); a refusal
  /// inside it stays in the panel. With no confirm
  /// owed, a refusal is §14.2 in the banner, as before. Write before you
  /// move: the banner flips to queued only once the call has succeeded.
  Future<void> _update() async {
    setState(() {
      _updating = true;
      _error = null;
    });
    final res = await SupersessionConfirm.run(
      context,
      docId: widget.docId,
      title: SupersessionConfirm.updateTitle,
      lead: SupersessionConfirm.updateLead(_freshness?['provider'] as String?),
      confirmLabel: SupersessionConfirm.updateConfirmLabel,
      study: SupersessionConfirm.updateStudy,
      editedBy: SupersessionConfirm.updateEditedBy(_freshness?['provider'] as String?),
      onAsking: (a) => setState(() => _asking = a),
      action: () async {
        try {
          await Api.instance.updateFromSource(widget.docId);
          // Here, not with the banner: the source's row can move first, and
          // the banner goes with it.
          SourceFreshness._cache.remove(widget.docId);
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
          // in this slot until it ends (4.107.0, ADR-140).
          _error = res.waits ? null : res.message;
        case SupersessionOutcome.kept:
          break;
      }
    });
  }

  /// The refresh cooldown (4.107.0, ADR-140): the control is held for the
  /// wait a refusal carried, and its sentence is the banner's calm caption for
  /// as long (§6.1, 4.108.0) — the same wait as the Sources row's Update from
  /// source for this document.
  @override
  Widget build(BuildContext context) => KitWait(
        waitKey: WaitKey.sourceRefresh(widget.docId),
        builder: _banner,
      );

  Widget _banner(BuildContext context, CooldownWait wait) {
    final f = _freshness;
    // The cooldown is the calm caption, any other refusal §14.2, under the
    // line they are about (reader.md, 4.108.0, ADR-145; web's banner).
    final slot = kitRefusalSlot(wait, _error);
    if (widget.doc.sourceIntegration == null || f == null) {
      return const SizedBox.shrink();
    }
    final t = Tokens.of(context);
    final provider = _providerName[f['provider']] ?? '${f['provider']}';

    if (f['missing_at_provider'] == true) {
      // `.proc-note` — a remark about the document, `--fg-subtle`.
      return KitProcNote(
        'The original file is no longer in $provider. This imported copy is '
        'the only one left.',
        padding: EdgeInsets.only(top: widget.top),
      );
    }
    if (f['newer_at_provider'] != true) return const SizedBox.shrink();

    // `.import-reconnect` — the sentence on the accent's soft ground.
    final words =
        AppTheme.sans(fontSize: 13, height: 24 / 13, color: t.accentChipFg);
    return Container(
      margin: EdgeInsets.only(top: widget.top),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration:
          BoxDecoration(color: t.accentSoft, borderRadius: AppRadius.lgR),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: KitIcon(Icons.warning_amber_rounded,
              size: 13, color: t.accentChipFg),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _queued
              ? Text(
                  'Update queued. NoteLetter is importing this source from '
                  '$provider again, and the text will refresh when it’s done.',
                  style: words)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('A newer version of this file exists in $provider.',
                        style: words),
                    if (slot != null) ...[
                      const SizedBox(height: 6),
                      slot,
                    ],
                  ],
                ),
        ),
        if (!_queued) ...[
          const SizedBox(width: 8),
          // The reference's `.set-link`, from the kit — a Material TextButton
          // could not carry §6.1's wait, and was a control in no token file.
          KitSettingLink(
            _updating ? 'Queuing' : 'Update from source',
            icon: null,
            wait: _updating ? 0 : wait.left,
                  busy: _updating && !_asking,
                  onTap: _updating ? null : _update,
          ),
        ],
      ]),
    );
  }
}
