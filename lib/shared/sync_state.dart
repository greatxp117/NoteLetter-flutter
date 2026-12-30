import '../models/cloud_integration.dart';
import '../models/document.dart';
import 'cloud_providers.dart';

/// Whether a document stays in sync with the service it came from (component
/// kit §53, screens/sources.md, reader.md §Source freshness; 5.118.0,
/// ADR-311). Web: `src/shared/syncState.js`, which this follows word for word.
///
/// A sync stamps `source_integration.sync_folder_id` when it reaches a file
/// through one of the integration's synced folders — discovery walks
/// subfolders, and a job knows only its immediate parent, so that stamp is the
/// only stored fact that can say it. Whether the folder is STILL synced, and
/// whether syncs still run, is the integration's: so the state is read from
/// both, and never from the document alone.
enum KitSync { synced, paused, from }

/// For [KitSync.from]: why nothing is kept in sync.
enum KitSyncDetail {
  /// The integrations were not read (out, or refused) — nothing is claimed.
  unknown,

  /// The service is no longer connected.
  gone,

  /// Connected; the source changes only when the reader asks.
  manual,
}

class SyncState {
  final KitSync state;
  final String provider;

  /// The service's name (*Google Drive*), or *your service* for an id no
  /// release has heard of.
  final String name;
  final KitSyncDetail? detail;
  const SyncState(this.state, this.provider, this.name, [this.detail]);
}

/// → null (not from a service), or the state. [integrations] is
/// `fn_get_cloud_integrations`' items, or null while that read is out or was
/// refused — then nothing is claimed about sync (INV-24).
SyncState? syncStateOf(Document doc, List<CloudIntegration>? integrations) {
  final provider = doc.sourceIntegration?['provider'];
  if (provider is! String || provider.isEmpty) return null;
  final name = cloudProviders[provider]?.name ?? 'your service';
  if (integrations == null) {
    return SyncState(KitSync.from, provider, name, KitSyncDetail.unknown);
  }
  CloudIntegration? i;
  for (final x in integrations) {
    if (x.provider == provider) {
      i = x;
      break;
    }
  }
  if (i == null) {
    return SyncState(KitSync.from, provider, name, KitSyncDetail.gone);
  }
  final folder = doc.sourceIntegration?['sync_folder_id'];
  final kept = folder is String &&
      folder.isNotEmpty &&
      i.folderIds.contains(folder) &&
      i.autoSyncEnabled &&
      i.access != 'picked';
  if (kept && i.status == 'reconnect_required') {
    return SyncState(KitSync.paused, provider, name);
  }
  if (kept && i.autoUpdate) return SyncState(KitSync.synced, provider, name);
  return SyncState(KitSync.from, provider, name, KitSyncDetail.manual);
}

/// The mark's words: its tooltip and its accessible name (§53).
String? syncLabel(SyncState? s) {
  if (s == null) return null;
  switch (s.state) {
    case KitSync.synced:
      return 'Kept in sync with ${s.name}';
    case KitSync.paused:
      return 'Sync with ${s.name} is paused. Reconnect it';
    case KitSync.from:
      return 'From ${s.name}';
  }
}

/// The reader's sentence (reader.md §Source freshness, the Original panel
/// bar). [edited]: a passage of this source carries the reader's edits, which
/// a sync never replaces (cloud-storage.md §Auto-sync, rule 4).
String? syncSentence(SyncState? s, {bool edited = false}) {
  if (s == null) return null;
  switch (s.state) {
    case KitSync.synced:
      return edited
          ? 'In a folder kept in sync with ${s.name}. You’ve edited this '
              'source, so a sync won’t replace it.'
          : 'Kept in sync with ${s.name}. When the file changes there, it '
              'updates here.';
    case KitSync.paused:
      return 'Sync with ${s.name} is paused until you reconnect it.';
    case KitSync.from:
      switch (s.detail) {
        case KitSyncDetail.gone:
          return 'Imported from ${s.name}, which is no longer connected.';
        case KitSyncDetail.manual:
          return 'Imported from ${s.name}. It only changes here when you update '
              'it.';
        case KitSyncDetail.unknown:
        case null:
          return 'Imported from ${s.name}';
      }
  }
}

/// The catalog card's figure: the service's name, and this.
String? syncFigure(SyncState? s, {bool edited = false}) {
  if (s == null) return null;
  switch (s.state) {
    case KitSync.synced:
      return edited ? 'Held by your edits' : 'In sync';
    case KitSync.paused:
      return 'Sync paused';
    case KitSync.from:
      switch (s.detail) {
        case KitSyncDetail.gone:
          return 'Disconnected';
        case KitSyncDetail.manual:
          return 'Imported';
        case KitSyncDetail.unknown:
        case null:
          return '—';
      }
  }
}
