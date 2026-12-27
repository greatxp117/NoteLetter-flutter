import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/document.dart';
import '../shared/chosen_shelves.dart';
import '../shared/priority.dart';
import '../shared/stalled.dart';
import '../state/documents_notifier.dart';
import '../state/tags_notifier.dart';
import '../state/upload_notifier.dart';
import '../widgets/file_uploader.dart';
import '../widgets/kit/kit.dart';
import 'sources/browse_section.dart' show ProcessingList;
import 'sources/source_facets.dart';
import 'sources/sources_info_sheet.dart';

/// **Add a source** — route `/sources/add` (`screens/sources.md` §Composition,
/// *Add a source*; web `AddSource.jsx`): the drop zone and the link row in the
/// column, what the library takes on the sheet, and **Just added** — what this
/// visit created, READ FROM THE DOCUMENTS SUBSCRIPTION (never a timer: the
/// prototype's rows are simulated). A document the subscription has not
/// delivered yet is not drawn: its own arrival is the statement.
///
/// Quick add's *More options →* comes here (F-152), as on web, and so does the
/// return page's *Add files instead*. (Until F-152 Home's *Add files* came here
/// with a `pick` flag that opened the picker on arrival; it now picks and
/// opens quick add, as web's does, and the flag is gone.)
class AddSourcePage extends StatefulWidget {
  const AddSourcePage({super.key});

  /// The standfirst, verbatim from the reference.
  static const stand = 'Upload anything you’ve read, paste a link, or connect '
      'a service. NoteLetter parses the text, splits it into passages, and '
      'embeds each one for search.';

  @override
  State<AddSourcePage> createState() => _AddSourcePageState();
}

class _AddSourcePageState extends State<AddSourcePage> {
  final _uploader = GlobalKey<FileUploaderState>();

  /// Kit §20.3 (5.73.0, ADR-238): for this visit, on everything added from it.
  final _chosen = ChosenShelves();
  /// Kit §20.4 (5.101.0, ADR-294), beside [_chosen] and by its rules.
  final _weighed = ChosenWeight();

  /// Where the intake's created ids stood when this visit began: the ones
  /// after it are this visit's.
  late final int _mark;

  @override
  void initState() {
    super.initState();
    _mark = context.read<UploadNotifier>().addedMark;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DocumentsNotifier>().start();
      context.read<TagsNotifier>().start();
      // A page arriving starts with nothing answered (web: a new intake).
      context.read<UploadNotifier>().clearAnswered();
    });
  }

  @override
  void dispose() {
    _chosen.dispose();
    _weighed.dispose();
    super.dispose();
  }

  void _library() => context.go('/sources');

  // A Reader opened from here returns here (ADR-101, `shell/backOrigin.js`).
  void _open(Document d) => context.push(KitSourceLink.readerHref(
      d.id, 'from=${Uri.encodeComponent('/sources/add')}'));

  @override
  Widget build(BuildContext context) {
    final docs = context.watch<DocumentsNotifier>();
    final tags = context.watch<TagsNotifier>();
    final upload = context.watch<UploadNotifier>();

    final byId = {for (final d in docs.documents) d.id: d};
    final added = [
      for (final id in upload.addedSince(_mark).reversed)
        if (byId[id] != null) byId[id]!,
    ];
    final ready =
        added.where((d) => d.status == DocumentStatus.complete).toList();
    final reading =
        added.where((d) => d.status != DocumentStatus.complete).toList();
    // The rows on the way, or needing the reader.
    final needs = reading.where(needsReader).length;
    final shelvesOf = kitShelfModel(tags.tags, docs.documents).shelvesOf;

    return KitDPage(
      back: KitDBackControl('The library',
          onTap: () => KitNav.back(context, '/sources')),
      folio: 'The library · Add a source',
      title: 'Add to Your Library',
      stand: AddSourcePage.stand,
      sheet: KitDSheet(
        label: 'What you can add',
        peek: KitLibPeek(
          icon: KitUploadGlyph.icon,
          title: added.isEmpty ? 'What you can add' : 'Just added',
          count: added.isEmpty ? null : '${ready.length}',
          tail: added.isEmpty ? null : ' of ${added.length} ready',
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KitDLabel('What you can add', first: true),
            KitFigures(rows: kAddable),
            if (added.isNotEmpty) ...[
              const KitDLabel('Just added'),
              KitFigures(rows: [
                ('Ready', kitThousands(ready.length)),
                ('Being read', kitThousands(reading.length - needs)),
                if (needs > 0) ('Needs you', kitThousands(needs)),
              ]),
            ],
            KitSheetAlso(children: [
              KitAlsoButton('Go to the library',
                  icon: Icons.menu_book_outlined, onTap: _library),
              KitAlsoButton('What can I add?',
                  icon: Icons.help_outline,
                  onTap: () => SourcesInfoSheet.show(context)),
            ]),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The drop zone (touch copy: *tap*), the link row, the device's
          // image-set row, §20.3's shelves, and what adding answered — this
          // client's one upload path.
          FileUploader(
              key: _uploader,
              look: FileUploaderLook.add,
              chosen: _chosen,
              weighed: _weighed),
          if (added.isNotEmpty) ...[
            // `.dp-just{margin-top:56px}`.
            const SizedBox(height: 56),
            KitSectionHead(
              'Just added',
              small: true,
              meta: '${ready.length} of ${added.length} ready',
              actions: [KitHxLink('Go to library →', onTap: _library)],
            ),
            if (reading.isNotEmpty)
              ProcessingList(
                items: reading,
                uploadPcts: upload.uploadFractions,
              ),
            if (reading.isNotEmpty && ready.isNotEmpty)
              const SizedBox(height: 8),
            for (final d in ready)
              KitRegisterRow(
                key: ValueKey('just-${d.id}'),
                doc: d,
                shelves: shelvesOf[d.id],
                onOpen: () => _open(d),
              ),
          ],
        ],
      ),
    );
  }
}
