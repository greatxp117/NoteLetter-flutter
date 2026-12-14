// The app header's Search pill (kit §30) starts the typing, not only the page
// (2026-12-06). Web's pill opens quick search, whose input takes focus as it
// opens; this client has no overlay, so the pill opened Search with its field
// unfocused and the reader tapped a second time to get a keyboard.
//
// Both ways the pill is reached: from another page (the field is built after
// the tap, so it takes the request as it builds), and from Search itself
// (`go('/search')` changes nothing there, so the field must hear it). And a
// Search reached any other way does not grab the keyboard.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/document.dart';
import 'package:flutter_app/pages/search/search_field.dart';
import 'package:flutter_app/state/review_inbox.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/app_layout.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

void main() {
  testWidgets('the bar\'s Search opens Search with its field focused',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final router = GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const AppLayout(
          child: KitDPage(folio: '§ Library', title: 'Home', child: Text('x')),
        ),
      ),
      GoRoute(
        path: '/search',
        builder: (_, _) => AppLayout(
          child: KitDPage(
            folio: '§ Search',
            title: 'Search',
            field: Material(
              child: SearchQueryField(
                controller: controller,
                onSubmitted: (_) {},
                onClear: () {},
              ),
            ),
            child: const SizedBox(height: 200),
          ),
        ),
      ),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ChangeNotifierProvider<ReviewInbox>(
        create: (_) => _inbox(),
        child:
            MaterialApp.router(theme: AppTheme.light, routerConfig: router)));
    await tester.pumpAndSettle();

    bool fieldFocused() =>
        FocusManager.instance.primaryFocus?.debugLabel == 'search-query';
    final verb = find.byKey(const ValueKey('d-bar-search'));

    // From another page: the field arrives focused, the keyboard up.
    await tester.tap(verb);
    await tester.pumpAndSettle();
    expect(router.state.matchedLocation, '/search');
    expect(fieldFocused(), isTrue,
        reason: 'Search opened but left its field unfocused');
    expect(tester.testTextInput.isVisible, isTrue,
        reason: 'no keyboard: the reader must tap a second time');

    // On Search itself the bar carries no Search: the field is the page's
    // own, in its masthead (§30.1).
    expect(verb, findsNothing);

    // A Search reached any other way does not take focus.
    FocusManager.instance.primaryFocus?.unfocus();
    router.go('/');
    await tester.pumpAndSettle();
    router.go('/search');
    await tester.pumpAndSettle();
    expect(fieldFocused(), isFalse,
        reason: 'only the Search verb asks for the keyboard');
  });
}

ReviewInbox _inbox({List<Document> docs = const []}) => ReviewInbox(
      docs: () => Stream.value(docs),
      holds: () => Stream.value(const []),
      suggestions: () => Stream.value(const []),
      tasks: () => Stream.value(const []),
    );
