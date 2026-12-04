import 'package:flutter/material.dart';

import '../widgets/kit/kit_d_format.dart' show kitCounted;
import '../widgets/kit/kit_provider_logo.dart';

/// Canonical provider ids (1.2.0) with display names for not-yet-connected
/// providers (the integration list only carries connected ones). The ids are
/// exactly the backend provider strings — earlier web builds passed `gdrive`
/// and got a 400.
///
/// One table for every surface that names a provider — Sources' connect grid
/// and "Import from" headers, and Settings' Organization rows — in the
/// reference's connect-grid order (web `CONNECTORS`).
const cloudProviders = <String, ({String name, String sub, IconData icon})>{
  'google_drive': (
    name: 'Google Drive',
    sub: 'Docs, PDFs, slides',
    icon: KitProviderLogo.googleDrive
  ),
  'onedrive': (
    name: 'OneDrive',
    sub: 'Files & folders',
    icon: KitProviderLogo.oneDrive
  ),
  'notion': (
    name: 'Notion',
    sub: 'Pages & databases',
    icon: KitProviderLogo.notion
  ),
  'dropbox': (
    name: 'Dropbox',
    sub: 'Files & folders',
    icon: KitProviderLogo.dropbox
  ),
};

/// What a provider's containers and items are called in a sentence (web
/// `cloudNouns`, 5.95.1, `screens/sources.md` §The cloud notices): Notion
/// offers databases and pages, never folders and files.
({String folder, String folders, String file, String files}) cloudNouns(
        String provider) =>
    provider == 'notion'
        ? (folder: 'database', folders: 'databases', file: 'page', files: 'pages')
        : (folder: 'folder', folders: 'folders', file: 'file', files: 'files');

/// What an import's 202 queued, as the reference says it (web
/// `CloudImportPanel` `setNotice`): *Queued 1 database and 60 pages from
/// Notion.*, each noun singular at one. The figures are the ones the server
/// counted, summed over the batches (ADR-103 §5, 5.56.0).
String cloudQueuedNotice(int folders, int files, String provider) {
  final w = cloudNouns(provider);
  return 'Queued ${kitCounted(folders, w.folder, w.folders)} and '
      '${kitCounted(files, w.file, w.files)} from '
      '${cloudProviders[provider]?.name ?? provider}.';
}

/// *Sync now*'s answer (web `CloudImportPanel`): *Checking 2 databases in
/// Notion…*.
String cloudCheckingNotice(int folders, String provider) {
  final w = cloudNouns(provider);
  return 'Checking ${kitCounted(folders, w.folder, w.folders)} in '
      '${cloudProviders[provider]?.name ?? provider}…';
}
