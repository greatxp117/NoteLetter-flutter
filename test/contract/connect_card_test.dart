import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/cloud_integration.dart';
import 'package:flutter_app/models/organization_settings.dart';
import 'package:flutter_app/pages/settings/sources_section.dart';
import 'package:flutter_app/pages/settings_page.dart' show SourcesSettingsPage;
import 'package:flutter_app/pages/sources/sync_settings_panel.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/state/org_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/theme/tokens.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart';
import '../support/kit_icon_finder.dart';

/// One connect-card pattern (ruled 2026-10-08: "web's fixed card",
/// component-kit §5.1, `screens/sources.md` §Composition).
///
/// This client's card carried Browse files…, Sync now, Enable
/// auto-organization and Disconnect under its pill, a reconnect notice and a
/// footnote for the sync-now sentence. The reference keeps the card to its four
/// parts — iconbox → title → subtitle → status pill — and hangs the rest under
/// a §3 header per provider ("Import from {provider}", web `CloudImportPanel`,
/// `ed461b3`). Organizing is enabled from Settings (`screens/settings.md`
/// §Organization card), which is where the reference keeps that door.

/// Settings that were READ, and a write that records what it was asked for
/// and stores nothing — so a control that moved on the tap would show it.
class _LoadedOrg extends OrgNotifier {
  final writes = <Map<String, dynamic>>[];

  @override
  bool get settingsLoaded => true;

  @override
  OrganizationSettings get settings => OrganizationSettings.fromJson({
        'confidence_threshold': 0.75,
        'default_reorg_mode': 'split',
        'providers': {
          'google_drive': {'enabled': true}
        },
      });

  @override
  Future<String?> updateSettings(Map<String, dynamic> partial) async {
    writes.add(partial);
    return null;
  }

  @override
  Future<void> loadSettings() async {}
}

class _ConnectedCloud extends QuietCloud {
  _ConnectedCloud(this.integration);
  final CloudIntegration integration;

  @override
  CloudIntegration? integrationFor(String provider) =>
      provider == integration.provider ? integration : null;
}

/// Inside a service's row (direction D's Correspondence; the connect card
/// until F-141): a sentence or a control that belongs under the provider's
/// "Import from" header must never be drawn here.
Finder _inCard(Finder f) =>
    find.descendant(of: find.byType(KitServiceRow), matching: f);

Finder _link(String label) => find.widgetWithText(KitSettingLink, label);

/// The bundled faces, so a width is a real width: the test font draws every
/// glyph as a full em box and measures a 35-character link at ~470 where a
/// phone draws it at ~245 (the same loader as kit_golden_test.dart).
Future<void> _loadRealFonts() async {
  const faces = {
    'Geist': ['Geist-Variable.ttf'],
    'Geist Mono': ['GeistMono-Regular.ttf', 'GeistMono-Medium.ttf'],
    'Source Serif 4': [
      'SourceSerif4-Variable.ttf',
      'SourceSerif4-Italic-Variable.ttf',
    ],
  };
  for (final e in faces.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

/// The pill by its label — it draws the label in mono caps.
Finder _pill(String label, {bool? positive}) => find.byWidgetPredicate((w) =>
    w is KitStatusPill &&
    w.label == label &&
    (positive == null || w.positive == positive));

void main() {
  group('the card is fixed', () {
    testWidgets('four parts, and nothing a call site can add', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: KitConnectCard(
            icon: Icons.cloud_outlined,
            title: 'OneDrive',
            subtitle: 'Files & folders',
            status: 'Connect',
          ),
        ),
      ));
      expect(findKitIcon(Icons.cloud_outlined), findsOneWidget);
      expect(find.text('OneDrive'), findsOneWidget);
      expect(find.text('Files & folders'), findsOneWidget);
      expect(_pill('Connect', positive: false), findsOneWidget);
      expect(find.byType(KitButton), findsNothing);
    });

    // Direction D (screens/sources.md §Composition, Correspondence): the
    // connect cards are retired; a service is a ROW — its mark, its name,
    // *Connected* or its line, and one quiet control: *Connect*, or **Manage**
    // once connected (5.59.0, ADR-213), which opens the service's own page.
    // Everything a connected provider can do lives there, never in the row.
    testWidgets('Sources: one control per service row; Connected says Manage',
        (tester) async {
      await pumpSources(tester, SourcesStubService(),
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true, folderIds: ['f1'])));
      expect(find.byType(KitConnectCard), findsNothing);
      final rows = find.byType(KitServiceRow);
      expect(rows, findsNWidgets(4));
      Finder inRow(String name, Finder f) => find.descendant(
          of: find.widgetWithText(KitServiceRow, name), matching: f);
      for (final name in ['Google Drive', 'OneDrive', 'Notion', 'Dropbox']) {
        expect(inRow(name, find.byType(KitLibAct)), findsOneWidget,
            reason: '$name: one control, never a panel inside the row');
        expect(inRow(name, find.byType(KitButton)), findsNothing);
        expect(inRow(name, find.byType(KitSettingLink)), findsNothing);
        expect(inRow(name, find.text('Sync now')), findsNothing);
      }
      expect(inRow('Google Drive', find.text('Connected')), findsOneWidget);
      expect(inRow('Google Drive', find.text('Manage')), findsOneWidget);
      expect(find.text('Disconnect'), findsNothing,
          reason: 'Disconnect is on the service\'s page (ADR-213)');
      expect(inRow('OneDrive', find.text('Files & folders')), findsOneWidget);
      expect(inRow('OneDrive', find.text('Connect')), findsOneWidget);
      // No per-service panel on the Library any more.
      expect(find.textContaining('Import from'), findsNothing);
      expect(_link('Sync settings'), findsNothing);
      expect(_link('Browse files…'), findsNothing);
      expect(find.text('1 of 4 connected'), findsOneWidget);
      expect(find.text('Enable auto-organization'), findsNothing,
          reason: 'organizing is enabled from Settings now');
    });

    testWidgets('Sources: nothing connected offers the services', (tester) async {
      await pumpSources(tester, SourcesStubService());
      expect(find.byType(KitServiceRow), findsNWidgets(4));
      expect(find.text('Services that send you volumes'), findsOneWidget);
      expect(find.widgetWithText(KitLibAct, 'Connect'), findsNWidgets(4));
      expect(find.textContaining('Import from'), findsNothing);
    });
  });

  // What hung under "Import from {provider}" on the Library is a service's
  // own page since 5.59.0 (ADR-213): Browse in §Bring in's head, Sync now in
  // §Sync settings', Organization settings in §Filing's.
  group('a service\'s page', () {
    testWidgets('a connected provider gets its page\'s controls',
        (tester) async {
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true, folderIds: ['f1'])));
      for (final l in [
        'Sync now',
        'Browse files…',
        // The door to Settings → Sources (ruled 2026-10-09), drawn for a
        // provider whose organizing is NOT on — Settings is where it is
        // turned on, so this is the way in.
        'Organization settings',
      ]) {
        expect(_link(l), findsOneWidget, reason: l);
      }
      // The panel is the section's body, open: no disclosure.
      expect(find.byType(SyncSettingsPanel), findsOneWidget);
      expect(_link('Sync settings'), findsNothing);
      expect(
          find.descendant(
              of: find.byType(SyncSettingsPanel),
              matching: find.text('Auto-sync')),
          findsOneWidget);
      expect(find.textContaining('Sync · '), findsNothing,
          reason: 'the section is the disclosure; the panel draws no second one');
    });

    testWidgets('the no-folders sentence is under Sync now, not in the row',
        (tester) async {
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive', tokenValid: true)));
      const sentence = 'There’s nothing to sync. Choose sync folders first.';
      expect(find.text(sentence), findsOneWidget);
      expect(_inCard(find.text(sentence)), findsNothing);
      final syncNow =
          tester.widget<KitSettingLink>(_link('Sync now'));
      expect(syncNow.onTap, isNull, reason: 'held with its reason on screen');
    });

    testWidgets('an expired sign-in: the banner is under Bring in, Browse held',
        (tester) async {
      await pumpServicePage(tester, SourcesStubService(),
          provider: 'google_drive',
          cloud: _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive',
              tokenValid: false,
              folderIds: ['f1'],
              status: 'reconnect_required',
              statusReason: 'Google revoked the token.')));
      expect(
          find.textContaining(
              'Your Google Drive sign-in has expired. Reconnect it to keep importing.'),
          findsOneWidget);
      expect(find.textContaining('Google revoked the token.'), findsOneWidget);
      // The kit's banner, not a shape the page draws (web `.import-reconnect`):
      // the page's soft color with no line round it, the sentence in the ink
      // that color carries and the provider's own words in the app's.
      // Mutant: the page's own banner back — red.
      final banner = find.byType(KitReconnect);
      expect(banner, findsOneWidget);
      final box = tester
          .widget<Container>(
              find.descendant(of: banner, matching: find.byType(Container)).first)
          .decoration as BoxDecoration;
      final t = Tokens.of(tester.element(banner));
      expect(box.color, t.accentSoft);
      expect(box.border, isNull);
      expect(
          tester
              .widget<Text>(find.textContaining('sign-in has expired'))
              .style!
              .color,
          t.accentChipFg);
      expect(tester.widget<Text>(find.text('Google revoked the token.')).style,
          KitCloudNote.styleOf(tester.element(banner)));
      expect(_link('Reconnect'), findsOneWidget);
      expect(_inCard(_link('Reconnect')), findsNothing);
      expect(tester.widget<KitSettingLink>(_link('Browse files…')).onTap,
          isNull);
      expect(tester.widget<KitSettingLink>(_link('Sync now')).onTap, isNull);
    });
  });

  group('Settings → Sources (ruled 2026-10-09; the Organization card)', () {
    setUpAll(_loadRealFonts);

    Future<void> mount(WidgetTester tester, CloudNotifier cloud) async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<CloudNotifier>.value(value: cloud),
          ChangeNotifierProvider<OrgNotifier>(create: (_) => QuietOrg()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          // Settings' own frame, so a row is as wide as it is on the page.
          home: const Scaffold(
              body: KitPage(
                  width: KitFrameWidth.reading, child: SourcesSection())),
        ),
      ));
      await tester.pump();
    }

    testWidgets('nothing while no provider is connected', (tester) async {
      await mount(tester, QuietCloud());
      expect(find.text('Sources'), findsNothing);
      expect(find.byType(KitSettingRow), findsNothing);
    });

    testWidgets('a connected provider without a write grant: Enable organizing',
        (tester) async {
      await mount(
          tester,
          _ConnectedCloud(const CloudIntegration(
              provider: 'dropbox', tokenValid: true)));
      expect(find.text('Sources'), findsOneWidget);
      expect(find.text('Dropbox'), findsOneWidget);
      expect(find.textContaining('To organize, NoteLetter needs permission'), findsOneWidget);
      expect(_link('Enable organizing'), findsOneWidget);
    });

    testWidgets('a write grant the provider withheld says so', (tester) async {
      await mount(
          tester,
          _ConnectedCloud(const CloudIntegration(
              provider: 'onedrive',
              tokenValid: true,
              orgScopeLevel: 'read')));
      expect(find.textContaining('You didn’t give write access'), findsOneWidget);
      expect(_link('Enable organizing'), findsOneWidget);
    });

    testWidgets('on a phone the longest link fits: no overflow at 390',
        (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await mount(
          tester,
          _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive',
              tokenValid: true,
              orgEnabled: true,
              orgWriteAccess: true)));
      expect(tester.takeException(), isNull,
          reason: 'a RenderFlex overflow is the row drawn past its edge');
      expect(_link('Choose organized folders'), findsOneWidget);
    });

    testWidgets('settings read: the threshold, the mode and the switches are here',
        (tester) async {
      final org = _LoadedOrg();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<CloudNotifier>.value(
              value: _ConnectedCloud(const CloudIntegration(
                  provider: 'google_drive',
                  tokenValid: true,
                  orgEnabled: true,
                  orgWriteAccess: true))),
          ChangeNotifierProvider<OrgNotifier>.value(value: org),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
              body: KitPage(
                  width: KitFrameWidth.reading, child: SourcesSection())),
        ),
      ));
      await tester.pump();
      expect(find.text('Confidence threshold'), findsOneWidget);
      expect(find.text('Default reorganize mode'), findsOneWidget);
      for (final l in ['Folder READMEs', 'Out-of-place detection', 'Place new uploads']) {
        expect(find.text(l), findsOneWidget, reason: l);
      }

      // Write before you move: Copy is asked for, Split stays drawn until the
      // notifier stores the answer.
      await tester.ensureVisible(find.text('Copy'));
      await tester.tap(find.text('Copy'));
      await tester.pump();
      expect(org.writes, [
        {'default_reorg_mode': 'copy'}
      ]);
      // §34 in D (settings.md §Composition): the STORED mode on the Switch.
      expect(
          tester
              .widget<KitSlideSwitch<String>>(
                  find.byType(KitSlideSwitch<String>))
              .value,
          'split');

      // A switch writes the provider ON with its flag, as the reference does.
      final readmes = find.byType(KitSwitch).first;
      await tester.ensureVisible(readmes);
      await tester.tap(readmes);
      await tester.pump();
      expect(org.writes.last, {
        'providers': {
          'google_drive': {'enabled': true, 'readmes_enabled': true}
        }
      });
    });

    // `/settings/sources` was Settings scrolled to this section until the
    // native list (2026-12-21, settings.md §Phone (native)); now it is the
    // section's own page, so the section stands on the first screen.
    testWidgets('opened as /settings/sources, the section is its own page, '
        'on the first screen; with nothing connected the page says so',
        (tester) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Widget page(CloudNotifier cloud) => MultiProvider(
            providers: [
              ChangeNotifierProvider<CloudNotifier>.value(value: cloud),
              ChangeNotifierProvider<OrgNotifier>(create: (_) => QuietOrg()),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(body: SourcesSettingsPage()),
            ),
          );
      await tester.pumpWidget(page(_ConnectedCloud(const CloudIntegration(
          provider: 'dropbox', tokenValid: true))));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // The connected service's own row (`cloudProviders[p].name`).
      final row = find.text('Dropbox');
      expect(row, findsOneWidget);
      expect(tester.getTopLeft(row).dy, lessThan(874),
          reason: 'the section is on the first screen, not under a page');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(page(QuietCloud()));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(row, findsNothing);
      expect(
          find.text('No service is connected. Connect one from Add a source.'),
          findsOneWidget);
    });

    testWidgets('write-ready: the row points at Sources', (tester) async {
      await mount(
          tester,
          _ConnectedCloud(const CloudIntegration(
              provider: 'google_drive',
              tokenValid: true,
              orgEnabled: true,
              orgWriteAccess: true)));
      // The provider's own page (5.59.0, ADR-213; settings.md §Sources
      // section): web `go(`service-${p.id}`)`.
      expect(_link('Choose organized folders'), findsOneWidget);
      expect(_link('Enable organizing'), findsNothing);
    });
  });

  test('the organization block is read off the integration', () {
    final i = CloudIntegration.fromJson({
      'provider': 'google_drive',
      'organization': {
        'enabled': true,
        'write_access': true,
        'scope_level': 'write',
      },
    });
    expect(i.orgWriteReady, isTrue);
    expect(i.orgScopeLevel, 'write');
    final denied = CloudIntegration.fromJson({
      'provider': 'google_drive',
      'organization': {
        'enabled': true,
        'write_access': false,
        'scope_level': 'read',
      },
    });
    expect(denied.orgWriteReady, isFalse);
    expect(CloudIntegration.fromJson({'provider': 'x'}).orgWriteReady, isFalse);
  });
}
