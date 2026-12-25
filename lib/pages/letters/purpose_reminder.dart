// The purpose reminder (screens/letters.md §Your librarian, *The reminder*; web
// `shared/PurposeReminder.jsx`): the letter is on and nobody has said what it
// should choose by. Onboarding asks, but only over an empty library, once, and
// it can be skipped. One card on Home and on Letters; its button opens the
// field that is missing (Letter settings, *Your librarian*), never a second
// editor of it (kit §28).

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../shared/local_flags.dart';
import '../../state/settings_notifier.dart';
import '../../widgets/kit/kit.dart';

class PurposeReminder extends StatefulWidget {
  final VoidCallback onWrite;
  const PurposeReminder({super.key, required this.onWrite});

  @override
  State<PurposeReminder> createState() => _PurposeReminderState();
}

class _PurposeReminderState extends State<PurposeReminder> {
  @override
  void initState() {
    super.initState();
    LocalFlags.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final missing = context.watch<SettingsNotifier>().purposeMissing;
    return ListenableBuilder(
      listenable: Listenable.merge([
        LocalFlags.loaded,
        LocalFlags.purposeRestedAt,
      ]),
      // Until the flags are read a rest may be on, so nothing is asked.
      builder: (context, _) =>
          !missing || !LocalFlags.loaded.value || LocalFlags.purposeResting()
          ? const SizedBox.shrink()
          : KitPurposeBand(
              onWrite: widget.onWrite,
              onRest: LocalFlags.restPurpose,
            ),
    );
  }
}
