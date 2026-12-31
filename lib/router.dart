import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'services/analytics.dart';
import 'shared/cloud_return.dart';
import 'shared/leave_guard.dart';
import 'shared/part.dart';
import 'state/auth_notifier.dart';
import 'theme/tokens.dart' show PartScope;
import 'widgets/app_layout.dart';
import 'widgets/kit/kit_nav.dart';
import 'widgets/support_shell.dart';
import 'pages/landing_page.dart';
import 'site/signin_page.dart';
import 'pages/library_page.dart';
import 'pages/search_page.dart';
import 'pages/activity_page.dart';
import 'pages/review_page.dart';
import 'pages/chat_page.dart';
import 'pages/ask/ask_off_page.dart';
import 'pages/settings_page.dart';
import 'services/camera_sweep_bridge.dart';
import 'pages/notification_settings_page.dart';
import 'pages/not_found_page.dart';
import 'pages/branding_page.dart';
import 'pages/reader_page.dart';
import 'pages/letter_settings_page.dart';
import 'pages/letters_page.dart';
import 'pages/sources_page.dart';
import 'pages/add_source_page.dart';
import 'pages/sources/oauth_return.dart';
import 'pages/sources/service_page.dart';
import 'pages/tags_page.dart';
import 'pages/tags/shelf_map_page.dart';
import 'pages/tags/shelf_page.dart';
import 'pages/guide_page.dart';
import 'pages/study_page.dart';
import 'pages/study/session_player.dart';
import 'pages/study/program_editor.dart';
import 'pages/study/study_how.dart';
import 'pages/support_page.dart';
import 'pages/onboarding/setup.dart' show Setup;
import 'pages/onboarding/wizard.dart';
import 'pages/share_page.dart';

/// The routes a signed-out reader may be on. Everything else redirects to
/// `/landing`; a signed-in reader on one of these goes to `/`.
///
/// `/start` is setup, with the account at its end (ADR-323): the session comes
/// while it is open, and it is left be until its last page opens the library.
const signedOutRoutes = {'/landing', '/signin', '/start'};

/// The share sheet (F-123) — open signed in or out, never redirected: a
/// signed-out reader is told "Sign in required" ON it, as iOS's sheet tells
/// them, rather than losing the share to the landing page.
const shareRoute = '/share';

/// A web build's cloud-connect return (ADR-012, ADR-158; 5.52.0, ADR-203):
/// the callback lands on `/connect?cloud_connect=…` — `/sources?…` until
/// 5.51.x, which is forwarded — and the return leaves the address before
/// anything draws. It is HELD for the connect page ([CloudReturn]), which
/// spends it once, and the address becomes `/connect/{provider}` (or
/// `/connect`), so neither a reload nor Back can claim twice. An app's return
/// arrives through its auth session instead and never passes here. Null when
/// [state] carries no return.
String? holdConnectReturn(GoRouterState state) {
  final r = CloudReturn.fromParams(state.uri.queryParameters);
  if (r == null) return null;
  // An error redirect names no provider: the one this run sent to consent
  // (a fresh web load has none in memory — the page recalls the stored one).
  final provider = r.provider ?? CloudReturn.connectingProvider;
  CloudReturn.hold(r);
  return CloudReturn.location(provider);
}

/// The home-screen widget's and the Search control's links (5.100.0,
/// ADR-293; screens/widget.md §Deep links): `noteletter://app/{route}` is the
/// app route it names, read here into a plain location before anything else
/// decides where the reader goes, so the signed-out rule below applies to it
/// and no screen ever sees a scheme. The one addition is Search's `focus=1`:
/// the link opens Search with its field focused, as the app's own Search pill
/// does (`SearchFocus`); a Search reached by a back step or a crumb does not
/// take focus. Null for anything else —
/// `noteletter://cloud-connect`, the in-app consent's return (ADR-159), is
/// the auth session's to catch, never a route.
String? widgetLinkLocation(Uri uri) {
  if (uri.scheme != 'noteletter' || uri.host != 'app') return null;
  final path = uri.path.isEmpty ? '/' : uri.path;
  final query = Map<String, String>.of(uri.queryParameters);
  if (path == '/search') query['focus'] = '1';
  return Uri(
    path: path,
    queryParameters: query.isEmpty ? null : query,
  ).toString();
}

/// A link from outside while something stands over the page
/// (screens/widget.md §Deep links). A link changes only the page, and an
/// overlay is not one: the widget's Search came up beneath an open letter, the
/// keyboard over it. So what stands over the page is closed first, on both
/// stacks an overlay is pushed on: the root's (sheets, dialogs) and the support
/// shell's (the letter, and a source pushed over it). One that is holding (a
/// draft it would ask about, a call in flight: its [PopScope]) stays, with
/// everything under it, and the link's page waits below.
///
/// Attached before the app draws, so it is asked before go_router's own
/// observer, and it claims nothing: the link goes on to the router.
class LinkClearsOverlays with WidgetsBindingObserver {
  LinkClearsOverlays(this._router);
  final GoRouter _router;

  void attach() => WidgetsBinding.instance.addObserver(this);
  void detach() => WidgetsBinding.instance.removeObserver(this);

  @override
  Future<bool> didPushRouteInformation(
    RouteInformation routeInformation,
  ) async {
    final uri = routeInformation.uri;
    if (widgetLinkLocation(uri) != null || uri.path.startsWith('/reader/')) {
      if (_clear(_router.routerDelegate.navigatorKey.currentState)) {
        _clear(supportShellNavigatorKey.currentState);
      }
    }
    return false;
  }

  /// Down to the stack's first page. False when something held.
  bool _clear(NavigatorState? nav) {
    var held = false;
    nav?.popUntil((r) {
      if (r.isFirst) return true;
      return held = r.popDisposition == RoutePopDisposition.doNotPop;
    });
    return !held;
  }
}

GoRouter createRouter(AuthNotifier authNotifier) {
  return GoRouter(
    refreshListenable: authNotifier,
    redirect: (context, state) {
      if (state.matchedLocation == shareRoute) return null;
      final link = widgetLinkLocation(state.uri);
      if (link != null) return link;
      final loggedIn = authNotifier.isLoggedIn;
      // The signed-out surfaces (F-44a): the landing, and `/signin` — the
      // addressable sign-in a reader can be sent back to. A signed-in reader
      // on either (a stale bookmark, the tab that just signed in) goes home,
      // as the reference's App does for `/signin`.
      final signedOutRoute = signedOutRoutes.contains(state.matchedLocation);

      if (!loggedIn && !signedOutRoute) return '/landing';
      if (loggedIn && signedOutRoute) return Setup.open ? null : '/';
      return null;
    },
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: appRoutes(),
  );
}

/// `screen_view` for every navigation, keyed on the route PATTERN.
///
/// Here rather than in `services/analytics.dart` because this is where the
/// route table is — the reference emits it from its route effect for the same
/// reason. Keyed on the pattern (`/reader/:docId`), never on the location, so a
/// route that gains an id later cannot carry one onto the wire: that is the
/// reference's `buildPath`-with-no-ids argument, transposed.
///
/// Deduped on the pattern, because the delegate notifies on rebuilds as well as
/// navigations and a `screen_view` per rebuild measures how often Flutter
/// rebuilt. The post-frame call is for the FIRST screen, which is already
/// configured before anything can listen.
void attachAnalytics(GoRouter router) {
  String? last;
  void report() {
    String? pattern;
    String? provider;
    try {
      pattern = router.state.fullPath;
      provider = router.state.pathParameters['provider'];
    } catch (_) {
      return; // no configuration yet
    }
    final key = screenViewKey(pattern, provider);
    if (key == last) return;
    last = key;
    final token = Analytics.screenName(pattern, provider: provider);
    if (token != null) Analytics.track('screen_view', {'screen_name': token});
  }

  router.routerDelegate.addListener(report);
  WidgetsBinding.instance.addPostFrameCallback((_) => report());
}

/// What makes two navigations the same `screen_view`. One pattern is four
/// screens for a service's page, each with its own token, so going from one to
/// another reports. Every other parameter stays out: two documents are one
/// `reader`, and an id must not decide what is measured.
String? screenViewKey(String? pattern, String? provider) =>
    Analytics.providerStems.containsKey(pattern)
    ? '$pattern=$provider'
    : pattern;

/// **The route table itself**, separated from [createRouter] so INV-22's gate
/// can walk it.
///
/// It is the same list the app runs — not a copy — which is the only form that
/// works: a gate reading a second declaration of the routes would go green on a
/// table the app does not use. Kept a function rather than a `const` because
/// `ShellRoute`/`GoRoute` builders are closures.
/// §40 Phone (ADR-309): a page you drill into is PUSHED — the platform's
/// slide and back gesture, on its own paper ([KitPushPage]). Every other route
/// is a destination and changes plainly (the theme's zero transitions).
Page<void> _pushed(GoRouterState state, Widget child) => KitPushPage<void>(
  key: state.pageKey,
  name: state.matchedLocation,
  child: _in(state, child),
);

/// The page in its part's color (§1.6). Round each page rather than the shell,
/// so a page on its way out keeps its own.
Widget _in(GoRouterState state, Widget child) =>
    PartScope(part: partOfPath(state.matchedLocation), child: child);

List<RouteBase> appRoutes() {
  return [
    GoRoute(path: '/landing', builder: (context, state) => const LandingPage()),
    // over the landing, by the platform's own slide and back gesture
    GoRoute(path: '/signin', pageBuilder: (context, state) => _pushed(state, const SignInPage())),
    GoRoute(path: '/start', pageBuilder: (context, state) => _pushed(state, const StartPage())),
    // Outside both shells: a sheet over the app that shared, with no rail and
    // no footer, as iOS's extension has neither (INV-22's exemption names it).
    GoRoute(
        path: shareRoute,
        builder: (context, state) => _in(state, const SharePage())),
    // INV-22 — the OUTER shell, and the single place the support footer is
    // composed. Every authenticated route is nested inside it, including the
    // reader, which sits outside the rail-and-pane shell below. `/landing` and
    // `/signin` are deliberately outside: sending a support message requires a signed-in
    // caller (INV-01), so there is nothing for the footer to link to.
    ShellRoute(
      navigatorKey: supportShellNavigatorKey,
      // First-run onboarding (`spec/screens/onboarding.md`) wraps the whole
      // authenticated surface, OUTSIDE the support shell and outside
      // `AppLayout`: the wizard has its own frame, and the app's rail is
      // exactly what a reader with nothing in their library has no use for yet.
      // Outside `/landing` too — the gate reads a documents subscription, and
      // there is no reader to have a first run until someone is signed in.
      builder: (context, state, child) => OnboardingGate(
        child: SupportShell(route: state.matchedLocation, child: child),
      ),
      routes: [
        GoRoute(
          path: '/reader/:docId',
          // **The unsaved-edit guard hangs HERE, on the route** (C10, the
          // Flutter half of B13). `onExit` is the one place every way out of
          // the reader passes through: a `pop()` from the back control, a
          // `go()` that replaces the stack, the platform's back button and the
          // iOS swipe gesture. Guarding the back control instead would cover
          // the one exit this client draws and miss the ones nobody writes
          // code for. `LeaveGuard` answers yes when nothing is registered, so
          // a reader with no edits never sees a frame of this.
          onExit: (context, state) =>
              LeaveGuard.mayLeave(context, page: state.pageKey),
          // `?p=` is the passage a link asked for (INV-21) — the id-built
          // target the daily letter, the cohesive reading and search all hand
          // out. It was parsed by nothing on this client until 4.40.0, so
          // every one of those links opened the document at its top.
          pageBuilder: (context, state) => _pushed(
            state,
            // One page per id, here and on the three below: go_router keys a
            // page by its pattern, so without a key of its own the next id
            // draws over this one's text and edits.
            ReaderPage(
              key: ValueKey(state.pathParameters['docId']),
              docId: state.pathParameters['docId']!,
              passageId: state.uri.queryParameters['p'],
              // `?from=` is the screen the Reader was opened from (4.65.0,
              // ADR-101) — its back control names that screen and returns there.
              from: state.uri.queryParameters['from'],
            ),
          ),
        ),
        ShellRoute(
          // The app's cloud-connect return opens the connect page from
          // wherever the reader pressed Connect (5.52.0, ADR-203).
          builder: (context, state, child) =>
              AppLayout(child: ConnectOnReturn(child: child)),
          routes: [
            // `/` IS the library (spec/screens/library.md) — the web reference's
            // default view and the rail's Home. `/library` is kept as a redirect
            // because it was this client's route for the volume table, which now
            // lives on Sources.
            GoRoute(
              path: '/',
              builder: (context, state) => _in(state, const LibraryPage()),
            ),
            GoRoute(path: '/library', redirect: (context, state) => '/'),
            // 4.53.0 — the route is `/ask`, as the reference's has always been.
            // `/chat` stays as a redirect: it is in this app's own history and
            // a renamed route that 404s is a link the reader cannot tell from
            // a deleted screen.
            GoRoute(path: '/chat', redirect: (context, state) => '/ask'),
            GoRoute(
              path: '/search',
              // `focus=1` is the widget's link (widgetLinkLocation).
              builder: (context, state) =>
                  _in(state, SearchPage(focus: state.uri.queryParameters['focus'] == '1')),
            ),
            GoRoute(
              path: '/activity',
              builder: (context, state) => _in(state, const ActivityPage()),
            ),
            // The Guide (UI-only at 5.118.1, screens/guide.md): the rail's
            // foot and What can I add?'s *Read the guide*.
            GoRoute(
              path: '/guide',
              builder: (context, state) =>
                  _in(state, GuidePage(at: state.uri.queryParameters['at'])),
            ),
            // 4.100.0 (ADR-135) — For your review, the one inbox.
            GoRoute(
              path: '/review',
              builder: (context, state) => _in(state, const ReviewPage()),
            ),
            // Ask's three forms (4.65.0, ADR-101) — a new conversation, one
            // SCOPED to a shelf (4.62.0, ADR-098), and an OPEN one. The thread
            // form takes no shelf segment: a thread carries the scope it was
            // created with, and that scope wins over the route's.
            //
            // The open conversation was screen state until 4.65.0, so a reload
            // — and every return from a Reader a citation opened — drew the
            // new-conversation state over a transcript the reader was reading
            // a second earlier.
            //
            // While generative AI is off (or unread) each form is the §12
            // Notice instead (5.29.0, INV-34; ask.md §While generative AI is
            // off) — a bookmark still arrives somewhere that says why.
            GoRoute(
              path: '/ask',
              builder: (context, state) => _in(state, const AskGate(child: ChatPage())),
            ),
            GoRoute(
              path: '/ask/shelf/:tagId',
              builder: (context, state) => _in(state, AskGate(
                child: ChatPage(scopeTagId: state.pathParameters['tagId']),
              )),
            ),
            GoRoute(
              path: '/ask/thread/:threadId',
              builder: (context, state) => _in(state, AskGate(
                child: ChatPage(threadId: state.pathParameters['threadId']),
              )),
            ),
            // Study (2.34.0). `/study/session/:id` is where the session
            // email's CTA lands, so it must be a real route, not a tab.
            GoRoute(
              path: '/study',
              builder: (context, state) => _in(state, const StudyPage()),
            ),
            // *Study this* (5.49.0) pushes here with a [StudySeed] as `extra`
            // — never in the address; without one it is a plain new program.
            GoRoute(
              path: '/study/new',
              pageBuilder: (context, state) => _pushed(
                state,
                ProgramEditorPage(
                  seed: state.extra is StudySeed
                      ? state.extra as StudySeed
                      : null,
                ),
              ),
            ),
            // How Deep Study Works (5.45.0). Declared before `/study/:programId`
            // (go_router matches in order), though a program id — a Firestore
            // auto-id — is never this name.
            GoRoute(
              path: '/study/how-it-works',
              pageBuilder: (context, state) =>
                  _pushed(state, const StudyHowPage()),
            ),
            GoRoute(
              path: '/study/session/:sessionId',
              pageBuilder: (context, state) => _pushed(
                state,
                SessionPlayerPage(
                  key: ValueKey(state.pathParameters['sessionId']),
                  sessionId: state.pathParameters['sessionId']!,
                ),
              ),
            ),
            GoRoute(
              path: '/study/:programId',
              pageBuilder: (context, state) => _pushed(
                state,
                ProgramEditorPage(
                  key: ValueKey(state.pathParameters['programId']),
                  programId: state.pathParameters['programId'],
                ),
              ),
            ),
            GoRoute(
              path: '/settings',
              builder: (context, state) => _in(state, const SettingsPage()),
            ),
            // Settings' own pages (screens/settings.md §Phone (native),
            // 2026-12-21): each group of the root list opens one.
            GoRoute(
              path: '/settings/appearance',
              pageBuilder: (context, state) =>
                  _pushed(state, const AppearanceSettingsPage()),
            ),
            GoRoute(
              path: '/settings/ai',
              pageBuilder: (context, state) =>
                  _pushed(state, const AiSettingsPage()),
            ),
            GoRoute(
              path: '/settings/summaries',
              pageBuilder: (context, state) =>
                  _pushed(
                    state,
                    SummariesSettingsPage(
                      from: state.uri.queryParameters['from'],
                    ),
                  ),
            ),
            GoRoute(
              path: '/settings/scripture',
              pageBuilder: (context, state) =>
                  _pushed(state, const ScriptureSettingsPage()),
            ),
            GoRoute(
              path: '/settings/account',
              pageBuilder: (context, state) =>
                  _pushed(state, const AccountSettingsPage()),
            ),
            GoRoute(
              path: '/settings/notifications',
              pageBuilder: (context, state) =>
                  _pushed(state, const NotificationSettingsPage()),
            ),
            GoRoute(
              // The camera roll's settings were a Settings sub-screen until
              // 5.43.0 (F-125 S3). In D they are the panel its Library row
              // opens (ADR-198 decision 6): a kept link lands in the Library
              // with the panel open — only where there is a photo library.
              path: '/settings/camera-roll',
              redirect: (context, state) => CameraSweepBridge.isAvailable
                  ? '/sources?camera_roll=settings'
                  : '/settings',
            ),
            GoRoute(
              // Settings' Connected sources page (settings.md §Sources
              // section) — the Sources page's door, and its Settings row.
              path: '/settings/sources',
              pageBuilder: (context, state) =>
                  _pushed(state, const SourcesSettingsPage()),
            ),
            // Add a source (direction D, screens/sources.md §Composition) —
            // ahead of any `/sources/:x` form. Quick add's *More options →*.
            GoRoute(
              path: '/sources/add',
              pageBuilder: (context, state) =>
                  _pushed(state, const AddSourcePage()),
            ),
            // A connected service's own page, what *Manage* opens (5.59.0,
            // ADR-213; sources.md §A service's page). The provider is the
            // stored id; `/sources/add` above keeps its meaning. A path naming
            // no connected service is answered by the page, which opens the
            // Library in its place.
            GoRoute(
              path: '/sources/:provider',
              pageBuilder: (context, state) => _pushed(
                state,
                ServicePage(
                  key: ValueKey(state.pathParameters['provider']),
                  provider: state.pathParameters['provider']!,
                ),
              ),
            ),
            GoRoute(
              path: '/sources',
              // The OAuth callback's web target until 5.51.x: a return that
              // still lands here is the connect page's (5.52.0, ADR-203).
              redirect: (context, state) => holdConnectReturn(state),
              builder: (context, state) => _in(state, SourcesPage(
                openCameraRoll:
                    state.uri.queryParameters['camera_roll'] == 'settings',
              )),
            ),
            // The connect page (5.52.0, ADR-203; sources.md §The OAuth
            // return) — its own address, never drawn in place on Sources. The
            // provider is the stored id, never a second spelling.
            GoRoute(
              path: '/connect',
              redirect: (context, state) => holdConnectReturn(state),
              builder: (context, state) => _in(state, const ConnectPage()),
            ),
            GoRoute(
              path: '/connect/:provider',
              redirect: (context, state) => holdConnectReturn(state),
              pageBuilder: (context, state) => _pushed(
                state,
                ConnectPage(provider: state.pathParameters['provider']),
              ),
            ),
            GoRoute(
              path: '/branding',
              builder: (context, state) => _in(state, const BrandingPage()),
            ),
            GoRoute(
              path: '/letters',
              builder: (context, state) => _in(state, const LettersPage()),
            ),
            // The widget's link to the latest letter (5.100.0, ADR-293):
            // resolved when it is opened, never by an id in the address, and
            // `listen=1` starts its player (screens/widget.md §Deep links).
            GoRoute(
              path: '/letters/latest',
              builder: (context, state) => _in(state, LettersPage(
                openLatest: true,
                listen: state.uri.queryParameters['listen'] == '1',
              )),
            ),
            // The letter's form is its own screen, as the reference has it —
            // it was a section inside /settings until F-05.
            GoRoute(
              path: '/letters/settings',
              pageBuilder: (context, state) => _pushed(
                state,
                LetterSettingsPage(
                  from: state.uri.queryParameters['from'],
                  at: state.uri.queryParameters['at'],
                ),
              ),
            ),
            // Shelves (F-08). `/shelves` and `/shelves/:id` are the
            // reference's own routes; `/tags` stays as a redirect because it
            // was this client's route for the whole life of the screen, and a
            // renamed route that 404s is a link the reader cannot tell from a
            // deleted screen.
            GoRoute(
              path: '/shelves',
              builder: (context, state) => _in(state, const ShelvesPage()),
            ),
            // The shelf map (5.25.0, ADR-177). Ahead of the id form: a shelf
            // id is a 20-character Firestore auto-id, never "map". The shelf
            // to focus rides `extra` — navigation state, never the address,
            // where a shelf id would reach analytics' page_location (INV-25b).
            GoRoute(
              path: '/shelves/map',
              pageBuilder: (context, state) => _pushed(
                state,
                ShelfMapPage(
                  focusShelfId: state.extra is String
                      ? state.extra as String
                      : null,
                ),
              ),
            ),
            GoRoute(
              path: '/shelves/:shelfId',
              pageBuilder: (context, state) => _pushed(
                state,
                ShelfPage(shelfId: state.pathParameters['shelfId']!),
              ),
            ),
            GoRoute(path: '/tags', redirect: (context, state) => '/shelves'),
            // Support (4.18.0, ADR-054; spec/screens/support.md). `from` is the
            // route the user was on when they clicked the footer — supplied by
            // the shell, which is the only thing that knows it.
            GoRoute(
              path: supportRoute,
              pageBuilder: (context, state) => _pushed(
                state,
                SupportPage(fromRoute: state.uri.queryParameters['from']),
              ),
            ),
          ],
        ),
      ],
    ),
  ];
}
