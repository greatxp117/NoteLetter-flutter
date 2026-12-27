import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'state/theme_notifier.dart';
import 'theme/app_theme.dart';
import 'widgets/app_toast.dart';
import 'widgets/home_shelf_scope.dart';
import 'widgets/kit/kit_d_parts.dart' show KitD;
import 'widgets/kit/kit_keyboard.dart';
import 'widgets/kit/kit_opening.dart';
import 'widgets/shelves_read_scope.dart';

class NoteLetterApp extends StatelessWidget {
  final GoRouter router;

  const NoteLetterApp({super.key, required this.router});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'NoteLetter',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      // INV-24 for the shelves every §20 host lists (F-196): the tags read's
      // state, above every route and overlay. Kit §44 (F-210): the on-screen
      // keyboard goes down on a tap on nothing and on a drag, app-wide. The
      // on-screen channel's toasts (F-213, ADR-014) stand above every route.
      // §30: a page outside the shell is on --bg, and the status bar's glyphs
      // follow the theme; the shell's own region says light on its chrome.
      // §33 (ADR-306): every Cover lead finds its source's home shelf here.
      // §52: the opening stands over all of it until the first screen is in.
      // Every line of text has its leading shared evenly over and under it, as
      // CSS shares it: the theme says so in its styles, and a DefaultTextStyle
      // that states a whole style of its own drops it.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: KitD.statusBarOnGround(Theme.of(context).brightness),
        child: DefaultTextHeightBehavior(
          textHeightBehavior: const TextHeightBehavior(
            leadingDistribution: TextLeadingDistribution.even,
          ),
          child: KitOpening(
            child: KitKeyboardDismissal(
              child: ShelvesReadScope(
                child: HomeShelfScope(
                  child: ActivityToastHost(
                      child: child ?? const SizedBox.shrink()),
                ),
              ),
            ),
          ),
        ),
      ),
      // The themes are built from the semantic tokens in `theme/app_theme.dart`.
      // They used to be declared inline here with
      // `ColorScheme.fromSeed(seedColor: brick-500)`, which derived a whole
      // tonal palette from one token by algorithm: most widgets drew colours
      // that appear nowhere in design-tokens.md, and only scaffold/card/divider
      // were actually token-set. A generated palette is always self-consistent,
      // so nothing ever looked broken — it was simply a different design.
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: context.watch<ThemeNotifier>().themeMode,
    );
  }
}
