import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:flutter_app/models/cloud_integration.dart';
import 'package:flutter_app/pages/sources/cloud_picker.dart';
import 'package:flutter_app/pages/sources/sync_folder_picker.dart';
import 'package:flutter_app/pages/sources/sync_settings_panel.dart';
import 'package:flutter_app/services/api_service.dart';
import 'package:flutter_app/state/cloud_notifier.dart';
import 'package:flutter_app/theme/app_theme.dart';
import 'package:flutter_app/widgets/kit/kit.dart';

import 'sources_harness.dart';
import '../support/kit_icon_finder.dart';

/// `screens/sources.md` §Sync control — the sync-folder scope (QUEUE F-47).
///
/// This client had no way to set `folder_ids`, so Sync now was disabled for
/// good and two sentences told the reader to "choose sync folders" on a screen
/// that could not. Each case is one clause of that section, over the REAL
/// `CloudNotifier` and a canned transport: what is sent, and that the panel
/// moves only on what came back.

class _Recorder implements HttpClientAdapter {
  _Recorder(this.reply);

  final (int, Object) Function(RequestOptions o) reply;
  final List<RequestOptions> sent = [];

  List<RequestOptions> to(String path) => [
    for (final o in sent)
      if (o.path.endsWith(path)) o,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    sent.add(options);
    final (status, body) = reply(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _listing = {
  'items': [
    {'id': 'fld-reading-2026', 'name': 'Reading', 'type': 'folder'},
    {'id': 'fld-b', 'name': 'Taxes', 'type': 'folder'},
    {
      'id': 'file-1',
      'name': 'loose.pdf',
      'type': 'file',
      'mime_type': 'application/pdf',
    },
  ],
  'folderId': 'root',
  'provider': 'google_drive',
};

Map<String, dynamic> _integration(
  List<String> ids, [
  Map? names,
]) => {
  'provider': 'google_drive',
  'token_valid': true,
  'sync_config': {
    'folder_ids': ids,
    if (names != null) 'folder_names': names,
    'include_types': ['pdf'],
  },
};

(int, Object) Function(RequestOptions) _server(
  (int, Object) Function(Map body) settings,
) => (o) {
  if (o.path.endsWith('/fn_list_cloud_files')) return (200, _listing);
  return settings(o.data as Map);
};

(int, Object) _refuse(Map _) => (
  400,
  {
    'error': 'folder_ids must be at most 20 strings',
    'error_code': 'VALIDATION',
  },
);

void main() {
  setUp(() => ApiService.instance.tokenProvider = () async => 'test-token');
  tearDown(() => ApiService.instance.resetTestSeams());

  /// The panel as the Sources screen mounts it: built from the notifier, so
  /// the only way a chip appears is the notifier holding a returned
  /// integration.
  Future<CloudNotifier> pumpPanel(
    WidgetTester tester, {
    List<String> stored = const [],
    Map<String, String> names = const {},
  }) async {
    final c = QuietCloud();
    final seed = CloudIntegration(
      provider: 'google_drive',
      tokenValid: true,
      folderIds: stored,
      folderNames: names,
      includeTypes: const ['pdf'],
    );
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<CloudNotifier>.value(
        value: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Consumer<CloudNotifier>(
                builder: (_, cloud, __) => SyncSettingsPanel(
                  providerId: 'google_drive',
                  integration: cloud.integrationFor('google_drive') ?? seed,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(findKitIcon(Icons.expand_more));
    await tester.pump();
    return c;
  }

  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.text('Choose folders…'));
    await tester.pumpAndSettle();
  }

  Finder remove(String id) => find.descendant(
    of: find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Remove folder $id',
    ),
    matching: findKitIcon(Icons.close),
  );

  Finder check(String name) => find.descendant(
    of: find.byKey(ValueKey('sync-folder-$name')),
    matching: find.byType(KitCheckbox),
  );

  testWidgets('the picker lists folders only, each with its disclosure', (
    tester,
  ) async {
    final r = _Recorder(_server(_refuse));
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester);
    expect(find.text('0/20'), findsOneWidget);
    await openPicker(tester);

    expect(
      r.to('/fn_list_cloud_files').single.queryParameters,
      {'provider': 'google_drive'},
      reason: 'the root is the listing with no folderId',
    );
    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Taxes'), findsOneWidget);
    expect(
      find.text('loose.pdf'),
      findsNothing,
      reason: 'folders-only mode lists no files',
    );
    expect(
      find.text('What’s in here?'),
      findsNWidgets(2),
      reason: '§Folder contents is on every folder row',
    );
    expect(
      r.to('/fn_scan_cloud_folder'),
      isEmpty,
      reason: 'a client MUST NOT scan the rows it lists',
    );
    expect(find.text('Sync 0 folders'), findsOneWidget);
  });

  testWidgets('confirm sends the whole list; chips come from the answer', (
    tester,
  ) async {
    final r = _Recorder(
      _server(
        (body) => (
          200,
          {
            'integration': _integration(
              List<String>.from(body['folder_ids']),
              body['folder_names'] as Map?,
            ),
          },
        ),
      ),
    );
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester, stored: const ['fld-b']);
    await tester.tap(find.text('Change folders…'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<KitCheckbox>(check('fld-b')).value,
      isTrue,
      reason: 'the picker opens on the stored scope',
    );
    await tester.tap(check('fld-reading-2026'));
    await tester.pump();
    expect(
      find.text('fld-reading-20…'),
      findsNothing,
      reason: 'a draft selection is not a saved folder',
    );
    await tester.tap(find.text('Sync 2 folders'));
    await tester.pumpAndSettle();

    final body = r.to('/fn_sync_settings').single.data as Map;
    expect(body, {
      'provider': 'google_drive',
      'folder_ids': ['fld-b', 'fld-reading-2026'],
      // 5.9.0: what each chosen folder is called, as the picker listed it.
      'folder_names': {'fld-b': 'Taxes', 'fld-reading-2026': 'Reading'},
    }, reason: 'a partial body with only the changed keys, the list whole');
    expect(
      find.widgetWithText(KitTag, 'Reading'),
      findsOneWidget,
      reason: 'the chip is the returned integration\'s folder_names[id]',
    );
    expect(find.text('fld-reading-20…'), findsNothing);
    expect(find.text('2/20'), findsOneWidget);
    expect(
      find.byType(SyncFolderPicker),
      findsNothing,
      reason: 'a saved choice closes the picker',
    );
  });

  testWidgets('a chip with no stored name is the cut id (5.9.0)',
      (tester) async {
    final r = _Recorder(_server(_refuse));
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester, stored: const ['fld-reading-2026']);
    expect(find.text('fld-reading-20…'), findsOneWidget,
        reason: 'chosen before 5.9.0: no folder_names, so the cut id');
    // Ruled 2026-10-14: with no name the tooltip is the WHOLE id, which the
    // pill cuts at 14.
    expect(
        find.byWidgetPredicate(
            (w) => w is Tooltip && w.message == 'fld-reading-2026'),
        findsOneWidget);
  });

  testWidgets('a stored name is the chip, and a remove sends ids alone so the '
      'server keeps the names it holds (5.9.0)', (tester) async {
    final r = _Recorder(_server(_refuse));
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester,
        stored: const ['fld-reading-2026'],
        names: const {'fld-reading-2026': 'Reading'});
    expect(find.widgetWithText(KitTag, 'Reading'), findsOneWidget);
    expect(find.text('fld-reading-20…'), findsNothing);
    // Ruled 2026-10-14: a named folder's tooltip is its name, not its id.
    expect(
        find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Reading'),
        findsOneWidget);
    expect(
        find.byWidgetPredicate(
            (w) => w is Tooltip && w.message == 'fld-reading-2026'),
        findsNothing);
    expect(remove('fld-reading-2026'), findsNothing,
        reason: 'the × is named by the folder\'s name, not its id');
    await tester.tap(remove('Reading'));
    await tester.pumpAndSettle();
    expect(r.to('/fn_sync_settings').last.data,
        {'provider': 'google_drive', 'folder_ids': <String>[]});
  });

  test('an import names the folders it was given, by what the listing '
      'called them, and forgets an unticked one (5.9.0)', () async {
    final r = _Recorder(_server((_) => (202, {
          'queued_folders': 1,
          'queued_files': 0,
        })));
    ApiService.instance.httpClientAdapter = r;
    final c = QuietCloud();
    await c.openPicker('google_drive');
    expect(c.toggleFolder('fld-b'), isNull);
    expect(c.toggleFolder('fld-reading-2026'), isNull);
    expect(c.toggleFolder('fld-reading-2026'), isNull); // unticked again
    final (_, isError) = await c.importSelection();
    expect(isError, isFalse);
    expect(r.to('/fn_import_from_cloud').single.data, {
      'provider': 'google_drive',
      'folder_ids': ['fld-b'],
      'file_ids': <String>[],
      'folder_names': {'fld-b': 'Taxes'},
    });
    c.dispose();
  });

  testWidgets('a long name is clipped in the pill, not run off the row; the '
      'picker re-sends a kept folder\'s stored name (5.9.0)', (tester) async {
    final long = 'A folder name far longer than any phone row ' * 4; // 180
    final r = _Recorder(_server((body) => (
          200,
          {
            'integration': _integration(
              List<String>.from(body['folder_ids']),
              body['folder_names'] as Map?,
            ),
          },
        )));
    ApiService.instance.httpClientAdapter = r;
    // 600, not a phone's 390: the test font draws every glyph 1em wide, so
    // the picker's own crumb row (Root + "1/20 folders selected") runs out of
    // a 390 row here that it does not on a device. The name is ~2,000 test
    // pixels either way.
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = QuietCloud();
    await tester.pumpWidget(ChangeNotifierProvider<CloudNotifier>.value(
      value: c,
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Consumer<CloudNotifier>(
              builder: (_, cloud, __) => SyncSettingsPanel(
                providerId: 'google_drive',
                integration: cloud.integrationFor('google_drive') ??
                    CloudIntegration(
                      provider: 'google_drive',
                      tokenValid: true,
                      folderIds: const ['fld-kept'],
                      folderNames: {'fld-kept': long},
                      includeTypes: const ['pdf'],
                    ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(findKitIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull,
        reason: 'a 180-character name overflowed its pill');
    final pill = tester.getSize(find.byType(KitTag));
    expect(pill.width, lessThanOrEqualTo(600));
    await tester.tap(find.text('Change folders…'));
    await tester.pumpAndSettle();
    await tester.tap(check('fld-b'));
    await tester.pump();
    await tester.tap(find.text('Sync 2 folders'));
    await tester.pumpAndSettle();
    expect((r.to('/fn_sync_settings').single.data as Map)['folder_names'], {
      'fld-kept': long,
      'fld-b': 'Taxes',
    }, reason: 'web seeds the picker with the stored names');
  });

  testWidgets('a refused save moves nothing and keeps the draft', (
    tester,
  ) async {
    final r = _Recorder(_server(_refuse));
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester);
    await openPicker(tester);
    await tester.tap(check('fld-b'));
    await tester.pump();
    await tester.tap(find.text('Sync 1 folder'));
    await tester.pumpAndSettle();

    expect(
      find.byType(SyncFolderPicker),
      findsOneWidget,
      reason: 'closing on a refusal throws away what the reader chose',
    );
    expect(
      find.descendant(
        of: find.byType(KitFailureInline),
        matching: find.text('folder_ids must be at most 20 strings'),
      ),
      findsOneWidget,
      reason: '§14.2 inline, the server\'s sentence',
    );
    expect(tester.widget<KitCheckbox>(check('fld-b')).value, isTrue);
    expect(
      find.text('0/20'),
      findsOneWidget,
      reason: 'the stored scope did not move',
    );
    expect(find.text('fld-b'), findsNothing, reason: 'no chip for a refusal');
  });

  testWidgets('a chip\'s remove sends the list without it, and waits', (
    tester,
  ) async {
    var refuse = true;
    final r = _Recorder(
      _server(
        (body) => refuse
            ? _refuse(body)
            : (
                200,
                {
                  'integration': _integration(
                    List<String>.from(body['folder_ids']),
                  ),
                },
              ),
      ),
    );
    ApiService.instance.httpClientAdapter = r;
    await pumpPanel(tester, stored: const ['fld-a', 'fld-b']);
    expect(find.text('fld-a'), findsOneWidget);
    expect(find.text('2/20'), findsOneWidget);

    await tester.tap(remove('fld-a'));
    await tester.pumpAndSettle();
    expect((r.to('/fn_sync_settings').last.data as Map)['folder_ids'], [
      'fld-b',
    ]);
    expect(
      find.text('fld-a'),
      findsOneWidget,
      reason: 'a refused remove leaves the chip — write before move',
    );
    expect(find.byType(KitFailureInline), findsOneWidget);

    refuse = false;
    await tester.tap(remove('fld-a'));
    await tester.pumpAndSettle();
    expect(find.text('fld-a'), findsNothing);
    expect(find.text('fld-b'), findsOneWidget);
  });

  testWidgets('at the cap a toggle no-ops and says why', (tester) async {
    final full = [for (var i = 0; i < 20; i++) 'f$i'];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyncFolderPicker(
              provider: 'google_drive',
              initial: full,
              onConfirm: (_, __) async => null,
              onCancel: () {},
              list: (_, {folderId, pageToken}) async => _listing,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(check('fld-b'));
    await tester.pump();
    expect(tester.widget<KitCheckbox>(check('fld-b')).value, isFalse);
    expect(
      find.text('You’ve reached the 20-folder limit. Untick one to choose another.'),
      findsOneWidget,
    );
    expect(find.text('20/20 folders selected'), findsOneWidget);
  });

  testWidgets('a failed listing is a failure, never "No subfolders here."', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SyncFolderPicker(
            provider: 'notion',
            initial: const [],
            onConfirm: (_, __) async => null,
            onCancel: () {},
            list: (_, {folderId, pageToken}) async =>
                throw const ApiException(502, 'Notion did not answer.'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Notion did not answer.'), findsOneWidget);
    expect(find.text('No subfolders here.'), findsNothing);
    expect(
      find.textContaining('Notion only shares the pages'),
      findsNothing,
      reason: 'the advisory rides a listing that answered',
    );
  });

  testWidgets('Notion carries its standing advisory (ADR-026 §3)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SyncFolderPicker(
            provider: 'notion',
            initial: const [],
            onConfirm: (_, __) async => null,
            onCancel: () {},
            list: (_, {folderId, pageToken}) async => {'items': <Object>[]},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Notion only shares the pages you ticked'),
      findsOneWidget,
    );
    expect(
      find.text('No subfolders here.'),
      findsOneWidget,
      reason: 'empty is a claim about a listing that answered',
    );
  });

  // F-67: the sync chooser is web's CloudFilePicker in `folders` mode — the
  // SAME flat panel as the import picker, composed from the same parts.
  Future<void> pumpPicker(
    WidgetTester tester, {
    List<String> initial = const [],
    bool allowEmpty = true,
    required Future<String?> Function(List<String>, Map<String, String>) onConfirm,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SyncFolderPicker(
              provider: 'google_drive',
              initial: initial,
              allowEmpty: allowEmpty,
              onConfirm: onConfirm,
              onCancel: () {},
              list: (_, {folderId, pageToken}) async => _listing,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the flat panel: Root crumb, counter on its row, unboxed rows', (
    tester,
  ) async {
    await pumpPicker(tester, onConfirm: (_, __) async => null);
    expect(find.byType(CloudPickerPanel), findsOneWidget);
    expect(find.text('Root'), findsOneWidget, reason: 'a .set-link, not caps');
    expect(find.text('ROOT'), findsNothing);
    final crumbs = find.byType(CloudPickerCrumbs);
    expect(
      find.descendant(of: crumbs, matching: find.text('0/20 folders selected')),
      findsOneWidget,
      reason: 'the counter sits at the right of the crumb row',
    );
    expect(find.byType(CloudPickerFolderRow), findsNWidgets(2));
    expect(
      find.byType(KitSourceRow),
      findsNothing,
      reason: 'a folder row is a checkbox and a link, never a boxed row',
    );
    expect(findKitIcon(Icons.folder_outlined), findsNothing);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('unticking every saved folder is a save (allowEmpty)', (
    tester,
  ) async {
    List<String>? sent;
    await pumpPicker(
      tester,
      initial: const ['fld-b'],
      onConfirm: (ids, _) async {
        sent = ids;
        return null;
      },
    );
    await tester.tap(check('fld-b'));
    await tester.pump();
    final button = find.widgetWithText(KitButton, 'Sync 0 folders');
    expect(tester.widget<KitButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });

  testWidgets('with nothing saved and nothing ticked there is nothing to do', (
    tester,
  ) async {
    await pumpPicker(tester, onConfirm: (_, __) async => null);
    expect(
      tester
          .widget<KitButton>(find.widgetWithText(KitButton, 'Sync 0 folders'))
          .onPressed,
      isNull,
    );
  });

  testWidgets('a refusal with no sentence still leaves one (§18)', (
    tester,
  ) async {
    await pumpPicker(
      tester,
      initial: const ['fld-b'],
      onConfirm: (_, __) async => throw StateError('no envelope'),
    );
    await tester.tap(find.text('Sync 1 folder'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save these folders.'), findsOneWidget);
    expect(find.text('Sync 1 folder'), findsOneWidget);
  });
}
