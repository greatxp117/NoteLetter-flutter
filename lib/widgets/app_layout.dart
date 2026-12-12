import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../services/now_playing.dart';
import '../shared/search_focus.dart';
import '../state/documents_notifier.dart';
import '../state/review_inbox.dart';
import '../state/tags_notifier.dart';
import '../theme/tokens.dart';
import 'kit/kit.dart';
import 'nav_drawer.dart';
import 'quick_add.dart';
import 'sidebar.dart';

/// The app shell (`component-kit.md` §1.1, direction D §30).
///
/// Wider than 1024: a plum **chrome rail** (the compact rail, kit §1.2) beside
/// an **inset main pane** — rounded on its leading top corner, carrying the
/// checker-and-grain ground, lifted by `--shadow-1`. D removes §1.3's utility
/// bar: every D page opens on its own masthead, whose rail carries the page's
/// tools.
///
/// At 1024 and under (§30, a WINDOW breakpoint): the **app header** (menu,
/// Search pill, the page's settings) over the full-bleed pane, the **tab bar**
/// (Home, Library, the page's action, Letters, Ask) at its foot, and the rail
/// in a drawer from the header's menu. The ground and the chrome surface stay.
/// The header and the tab bar read the page's registered tools
/// ([KitPageTools]), since they live outside the page.
class AppLayout extends StatelessWidget {
  final Widget child;

  const AppLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    // The shell's verbs for every D page's kit parts (web `DShellProvider`):
    // this client has no quick-search overlay, so Search goes where the
    // overlay would lead — /search, its field focused as the overlay's input
    // is ([SearchFocus]); Add opens quick add over the page (F-152), whose
    // *More options →* is Add a source, /sources/add.
    final shelled = KitDShell(
      openSearch: () => SearchFocus.open(context),
      openAdd: () => QuickAdd.show(context),
      // §45 (5.102.0, ADR-295): the Now playing bar at the foot of the pane,
      // after the routed view, so it covers nothing — above the tab bar on a
      // phone. Every screen in the app, the reader included, is drawn in
      // this shell, so every screen has it.
      child: KitNowPlayingFoot(
        onOpen: (item) => openNowPlaying(context, item),
        child: child,
      ),
    );
    final wide = MediaQuery.sizeOf(context).width > KitD.chromeMax;
    // §30: the status bar is on the plum chrome here, so its glyphs are light.
    Widget onChrome(Widget scaffold) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: KitD.statusBarOnChrome, child: scaffold);
    if (wide) {
      return onChrome(Scaffold(
        backgroundColor: t.chrome,
        body: KitShell(rail: const Sidebar(), child: shelled),
      ));
    }
    final route = GoRouterState.of(context).uri.path;
    return onChrome(Scaffold(
      backgroundColor: t.chrome,
      appBar: const _Header(),
      drawer: const NavDrawer(),
      body: KitShellCompact(child: shelled),
      bottomNavigationBar: KitTabBar(
        route: route,
        aiOn: shellAiOn(context),
        onGo: (path) => context.go(path),
        onAdd: () => QuickAdd.show(context),
      ),
    ));
  }
}

/// §30's app header, carrying §1.2's attention DOT while For your review's
/// count is above zero (4.100.0).
///
/// It opens the inbox ITSELF. On a phone the rail — the only other thing that
/// starts it — lives inside the drawer and is not built until the drawer is
/// opened, so a dot reading an inbox nobody had started could never appear:
/// the one signal on a phone that something was waiting was unreachable until
/// the reader had already gone looking (seen on the first device frames of
/// F-72, 2026-10-05). `start()` is idempotent (INV-02: one subscription).
class _Header extends StatefulWidget implements PreferredSizeWidget {
  const _Header();

  @override
  Size get preferredSize => const Size.fromHeight(54);

  @override
  State<_Header> createState() => _HeaderState();
}

class _HeaderState extends State<_Header> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ReviewInbox>().start();
      // §33's home-shelf lookup (ADR-306) reads the one documents and one
      // tags subscription app-wide, as web's App does; the rail that opens
      // them is not built on a phone until the drawer is.
      context.read<DocumentsNotifier?>()?.start();
      context.read<TagsNotifier?>()?.start();
    });
  }

  @override
  Widget build(BuildContext context) {
    final waiting = (context.watch<ReviewInbox>().view.count ?? 0) > 0;
    return KitAppHeader(
      attention: waiting,
      onMenu: () => Scaffold.of(context).openDrawer(),
      onSearch: () => SearchFocus.open(context),
    );
  }
}

/// The Now playing bar's title (component-kit §45): opens the item, and tells
/// the screen it lands on to show its card — a source's reader at its Listen
/// section (pushed, so Back returns here), a letter on Letters with the
/// letter open (`NowPlaying.takeOpenIntent`). A reader already showing the
/// source takes the intent where it is.
void openNowPlaying(BuildContext context, NowPlayingItem item) {
  NowPlaying.instance.markOpenIntent();
  final router = GoRouter.of(context);
  if (item.kind == NowPlayingKind.letter) {
    router.go('/letters');
    return;
  }
  final href = '/reader/${item.id}';
  if (router.state.uri.path == href) return;
  router.push(href);
}
