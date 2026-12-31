import 'dart:async';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../shared/cloud_return.dart';
import '../../site/bands.dart';
import '../../site/landing_parts.dart';
import '../../site/site_controls.dart';
import '../../site/site_frame.dart';
import '../../state/cloud_notifier.dart';
import '../../state/upload_notifier.dart';
import '../../theme/tokens.dart';
import '../../widgets/kit/kit.dart';
import 'setup.dart';
import 'steps.dart' show serviceName;

/// The end of setup (contracts screens/onboarding.md §Finishing; web's
/// `pages/onboarding/Finishing.jsx`): what was told is sent, and what is on its
/// way is said with its own figure. The library can be opened at any time: what
/// is still to add goes on being added.
///
/// A service is connected from here, once the settings are in. Its own page
/// opens over the app, so an upload that is still running is not cut off by it.
class Finishing extends StatefulWidget {
  final SetupSending sending;

  /// The reader made an account here, or turned out to have one.
  final bool account;
  final VoidCallback onDone;
  const Finishing({super.key, required this.sending, required this.account, required this.onDone});

  @override
  State<Finishing> createState() => _FinishingState();
}

class _FinishingState extends State<Finishing> {
  final _clear = GlobalKey();
  late final Listenable _moved = Listenable.merge([widget.sending, context.read<UploadNotifier>()]);
  String? _off, _refused;

  @override
  void initState() {
    super.initState();
    // after the first frame: what it sends tells the whole app at once
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(widget.sending.run()));
  }

  Future<void> _connect(String p) async {
    setState(() {
      _refused = null;
      _off = p;
    });
    final no = await context.read<CloudNotifier>().connect(p);
    if (!mounted) return;
    setState(() {
      _off = null;
      _refused = no;
    });
    // its answer is read in the app: the library opens, and the connect page over it
    if (no == null && CloudReturn.pending.value != null) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => SiteFrame(
        color: Band.marigold,
        quill: true,
        clear: _clear,
        onBack: widget.onDone,
        page: (context, lp, least) => ListenableBuilder(listenable: _moved, builder: (context, _) => _page(context, lp, least)),
      );

  Widget _page(BuildContext context, Lp lp, double least) {
    final t = Tokens.of(context), it = widget.sending, s = it.setup, lost = it.lost;
    final old = widget.account && !it.settings, wrong = it.failed.values.toList(), ready = !it.busy && wrong.isEmpty && lost.isEmpty && it.jobs.keys.every(it.saved);
    final name = lp.sans(t, 17, height: 1.3, weight: FontWeight.w600), what = lp.sans(t, 15.5, height: 1.3, color: t.fgMuted), end = lp.sans(t, 15.5, height: 1.3, weight: FontWeight.w600).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    Widget wait() => KitBusyMark(size: 16, color: t.fg, solo: true);
    Widget tick(String label) => KitIcon(Icons.check, size: 18, color: t.fg, semanticLabel: label);

    Widget row(Widget k, String? v, Widget state) => Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.border, width: 2))),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                k,
                if (v != null && v.isNotEmpty) ...[const SizedBox(height: 2), Text(v, style: what)],
              ]),
            ),
            const SizedBox(width: 16),
            state,
          ]),
        );
    Widget job(String k, String said, String v) => row(Text(said, style: name), v, it.failed[k] != null ? Text('Not saved', style: end) : (it.saved(k) ? tick('Saved') : wait()));
    Widget pick(SetupPick p) {
      final pct = it.percent(p);
      return row(
        Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: name),
        it.said(p),
        switch (it.at(p)) {
          SetupAt.added => tick('Added'),
          SetupAt.failed => Text('Not added', style: end),
          SetupAt.waiting => Text('Waiting', style: end),
          SetupAt.going => pct == null ? wait() : Text('$pct%', style: end),
        },
      );
    }

    return SiteOne(
      lp: lp,
      least: least,
      title: old ? 'Welcome back.' : (ready ? 'Your library is ready.' : 'Setting up your library.'),
      lede: old
          ? 'You already have an account, so your letter, your focus and your shelves are as you left them.'
          : (s.picks.isEmpty ? 'Add something to read whenever you like.' : 'What you add is read in the background. You don’t have to wait for it.'),
      children: [
        SizedBox(height: lp.svh(16, 3, 30)),
        if (it.jobs.containsKey('letter') && s.reached > 3) job('letter', 'Your letter', '${often(s.frequency)} at ${clock(s.time)}'),
        if (it.jobs.containsKey('shelves')) job('shelves', 'Your shelves', s.shelves.map((x) => x.title).join(', ')),
        for (final p in s.picks) pick(p),
        for (final p in s.services)
          row(
            Row(children: [ExcludeSemantics(child: KitProviderLogo(provider: p, size: 20)), const SizedBox(width: 10), Flexible(child: Text(serviceName(p), style: name))]),
            null,
            SiteButton('Connect', lp: lp, small: true, busy: _off == p, onTap: it.saving || _off != null ? null : () => _connect(p)),
          ),
        for (final w in [...wrong, ?_refused, if (lost.isNotEmpty && !it.busy) '${kitCounted(lost.length, 'source')} couldn’t be added.'])
          Padding(padding: const EdgeInsets.only(top: 12), child: SiteFailure(w, lp: lp)),
        SizedBox(height: lp.svh(16, 3, 28)),
        Wrap(key: _clear, spacing: 22, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SiteButton('Open your library', lp: lp, onTap: widget.onDone),
          if (!it.busy && (wrong.isNotEmpty || lost.isNotEmpty)) SiteWord('Try again', lp: lp, onTap: () => unawaited(it.run())),
        ]),
      ],
    );
  }
}
