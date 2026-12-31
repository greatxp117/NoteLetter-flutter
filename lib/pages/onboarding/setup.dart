// What setup has been told, and what it does with it (contracts
// screens/onboarding.md, ADR-323; web's `pages/onboarding/setup.js`).
//
// Nothing leaves the phone while it is being told: a reader who has no account
// yet has nowhere for it to go. The choices are kept on the phone, so an app
// that was closed half way still has them; a file can't be kept there, so only
// its name is, and the reader is told to pick it again.
//
// [SetupSending] is the only writer. What it sends, in order: the shelves and
// the letter first, because what is added next is filed on the ones and read
// under the other; then the sources. Each is on its own, so one refusal costs
// none of the rest, and what has gone in is not sent again by *Try again*.
import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart' show PlatformFile;
import 'package:flutter/foundation.dart';
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/upload_file.dart';
import '../../services/analytics.dart';
import '../../services/auth_service.dart';
import '../../services/api.dart';
import '../../services/api_service.dart';
import '../../services/resumable_upload.dart';
import '../../shared/trim_text.dart';
import '../../shared/upload_types.dart';
import '../../state/scripture_letter_notifier.dart';
import '../../state/settings_notifier.dart';
import '../../state/upload_notifier.dart';
import 'ready_shelves.dart';

/// The services a reader's notes may be in, as setup offers them.
const setupServices = ['notion', 'google_drive', 'dropbox', 'onedrive'];

/// Setup's steps by id and name; the account is a fifth, for a reader who has
/// none yet.
const setupSteps = [('notes', 'Your notes'), ('focus', 'Your focus'), ('shelves', 'Your shelves'), ('letter', 'Your letter')];
const setupAccount = ('account', 'Your account');

const frequencies = [('daily', 'Every day'), ('weekdays', 'Weekdays'), ('weekly', 'Once a week')];
String often(String f) => frequencies.firstWhere((x) => x.$1 == f, orElse: () => frequencies.first).$2;

/// 7:00 a.m. from 07:00.
String clock(String t) {
  final at = t.split(':').map(int.tryParse).toList();
  if (at.length != 2 || at.contains(null)) return t;
  final h = at[0]!;
  return '${h % 12 == 0 ? 12 : h % 12}:${'${at[1]}'.padLeft(2, '0')} ${h < 12 ? 'a.m.' : 'p.m.'}';
}

/// Something to add: a file, some pictures that are one source, or a link.
class SetupPick {
  final String id, name, type;
  final PlatformFile? file;
  final List<PlatformFile>? images;
  final String? url;
  SetupPick._(this.name, this.type, {this.file, this.images, this.url}) : id = 'pick-${DateTime.now().microsecondsSinceEpoch}-${_ids++}';
  static int _ids = 0;

  SetupPick.file(PlatformFile f) : this._(f.name, uploadSourceType(name: f.name, mimeType: mimeOf(f)), file: f);
  SetupPick.images(List<PlatformFile> set) : this._('${set.length} images', 'image_set', images: set);
  SetupPick.link(String url, String type) : this._(url.replaceFirst(RegExp(r'^https?://(www\.)?'), ''), type, url: url);

  static String mimeOf(PlatformFile f) => lookupMimeType(f.name) ?? 'application/octet-stream';
}

/// What setup has been told. [reached] is how many steps the reader has gone on
/// from: what was only skipped past is not theirs, and is never sent.
class Setup {
  int step = 0, reached = 0, count = 3;
  List<SetupPick> picks = [];
  List<String> services = [];

  /// The files an app that was closed no longer has.
  List<String> lost = [];
  String purpose = '', frequency = 'weekdays', time = '07:00';
  bool ai = true, readings = false, signin = false;
  List<SetupShelf> shelves = [];

  bool get empty => picks.isEmpty && services.isEmpty;

  static const key = 'nl-setup';

  /// Longer ago than this it is begun again.
  static const maxAge = Duration(days: 1);

  static Setup? _live; // the same setup, left and come back to, still has its files

  Map<String, dynamic> toJson() => {
        'step': step, 'reached': reached, 'count': count, 'purpose': purpose, 'frequency': frequency, 'time': time,
        'ai': ai, 'readings': readings, 'signin': signin, 'services': services,
        'lost': [...lost, for (final p in picks) if (p.url == null) p.name],
        'links': [for (final p in picks) if (p.url != null) [p.url, p.type]],
        'shelves': [for (final s in shelves) [s.title, s.description, s.color]],
        'at': DateTime.now().millisecondsSinceEpoch,
      };

  static Setup? fromJson(String? stored, {DateTime? now}) {
    try {
      final v = jsonDecode(stored!) as Map<String, dynamic>;
      if ((now ?? DateTime.now()).difference(DateTime.fromMillisecondsSinceEpoch(v['at'] as int)) > maxAge) return null;
      final s = Setup()
        ..reached = v['reached'] as int
        ..count = v['count'] as int
        ..purpose = v['purpose'] as String
        ..frequency = v['frequency'] as String
        ..time = v['time'] as String
        ..ai = v['ai'] as bool
        ..readings = v['readings'] as bool
        ..signin = v['signin'] as bool
        ..services = (v['services'] as List).cast()
        ..lost = (v['lost'] as List).cast()
        ..picks = [for (final p in v['links'] as List) SetupPick.link(p[0] as String, p[1] as String)]
        ..shelves = [for (final t in v['shelves'] as List) (title: t[0] as String, description: t[1] as String, color: t[2] as String)];
      // its files are gone with the app that held them: back to where they are picked, to be told so
      return s..step = s.lost.isEmpty ? v['step'] as int : 0;
    } catch (_) {
      return null; // nothing was kept, or an app before this one wrote it
    }
  }

  static Setup? get live => _live;

  static Future<Setup> kept() async => _live ??= fromJson((await SharedPreferences.getInstance()).getString(key)) ?? Setup();

  Future<void> keep() async {
    _live = this;
    await (await SharedPreferences.getInstance()).setString(key, jsonEncode(toJson()));
  }

  static Future<void> forget() async {
    _live = null;
    await (await SharedPreferences.getInstance()).remove(key);
  }

  /// Setup is open with an account being made in it. The router leaves it be
  /// when the session comes, until the library is opened from its last page.
  static bool open = false;
}

enum SetupAt { waiting, going, added, failed }

/// Sends what was told. It goes on when its page is gone: the library can be
/// opened at any time, and what is still to add is added.
class SetupSending extends ChangeNotifier {
  final Setup setup;

  /// Its settings go too: not for a reader who turned out to have an account,
  /// whose own are left as they are.
  final bool settings;

  /// The purpose already on the account, so only a change is sent.
  final String stored;
  final bool scripture;
  final SettingsNotifier letters;
  final ScriptureLetterNotifier readings;
  final UploadNotifier uploads;

  /// Who is signed in: what one reader picked never goes into the next one's
  /// library.
  final String? Function() who;

  SetupSending({required this.setup, required this.settings, this.stored = '', required this.scripture, required this.letters, required this.readings, required this.uploads, this.who = _who});

  static String? _who() {
    try {
      return AuthService.instance.currentUser?.uid;
    } catch (_) {
      return null; // no Firebase app (a widget test)
    }
  }

  late final String? _whose = who();

  final Set<String> _done = {};
  final Map<String, String> _rows = {}, _why = {}, _note = {}, failed = {};
  final Map<String, SetupAt> _at = {};
  bool busy = false, saving = false;

  bool saved(String job) => _done.contains(job);
  SetupAt at(SetupPick p) => _at[p.id] ?? SetupAt.waiting;

  /// Why it was refused, or what a playlist said it added.
  String? said(SetupPick p) => _why[p.id] ?? _note[p.id];

  /// How much of it is in, in hundredths; null while that is not known.
  int? percent(SetupPick p) {
    final row = _row(p), sent = row?.docId == null ? null : uploads.uploadFractions[row!.docId];
    return sent == null ? null : (sent * 100).round();
  }

  UploadFile? _row(SetupPick p) {
    for (final f in uploads.files) {
      if (f.id == _rows[p.id]) return f;
    }
    return null;
  }

  List<SetupPick> get lost => [for (final p in setup.picks) if (at(p) == SetupAt.failed) p];

  bool _told(String step) => settings && setup.reached > setupSteps.indexWhere((s) => s.$1 == step);

  /// What there is to send: each answers why it could not be, or null.
  Map<String, Future<String?> Function()> get jobs {
    final purpose = trimText(setup.purpose), changed = purpose != stored;
    return {
      if (_told('shelves') && setup.shelves.isNotEmpty)
        'shelves': () => _refused('Couldn’t create your shelves', () async {
              final res = await Api.instance.approveTags([for (final s in setup.shelves) {'title': s.title, 'description': s.description, 'color': s.color}]);
              for (var i = 0; i < ((res['tagIds'] as List?)?.length ?? 0); i++) {
                Analytics.track('shelf_created', {'origin': 'suggested'});
              }
            }),
      if (_told('focus')) 'ai': () => _refused('Couldn’t save your AI choice', () => Api.instance.updateAiSettings(generativeAI: setup.ai)),
      // One document, one request: the purpose rides with the letter it is for.
      if (_told('letter') || (_told('focus') && changed))
        'letter': () async {
          final no = await letters.saveSetup(
            letter: _told('letter') ? (frequency: setup.frequency, deliveryTime: setup.time, itemsPerNewsletter: setup.count) : null,
            purposeText: changed ? purpose : null,
          );
          return no == null ? null : 'Couldn’t save your letter settings: $no';
        },
      // A second letter with a document of its own (ADR-029).
      if (_told('letter') && scripture && setup.readings)
        'readings': () async {
          await readings.turnOn();
          final no = readings.saveError;
          return no == null ? null : 'Couldn’t turn on the readings letter: $no';
        },
    };
  }

  static Future<String?> _refused(String what, Future<void> Function() call) async {
    try {
      await call();
      return null;
    } catch (e) {
      return '$what: ${e is ApiException ? e.message : 'That request couldn’t be completed.'}';
    }
  }

  /// Everything that has not gone in yet.
  Future<void> run() async {
    if (busy || who() != _whose) return;
    busy = saving = true;
    failed.clear();
    notifyListeners();
    await Future.wait([
      for (final MapEntry(:key, :value) in jobs.entries)
        if (!_done.contains(key))
          value().then((no) {
            no == null ? _done.add(key) : failed[key] = no;
            notifyListeners();
          }),
    ]);
    saving = false;
    // one at a time: a phone's connection shared by ten uploads finishes none of them
    for (final p in setup.picks) {
      if (_done.contains(p.id)) continue;
      if (who() != _whose) break; // signed out of while it was still going in
      final old = _rows.remove(p.id);
      if (old != null) uploads.removeFile(old);
      _why.remove(p.id);
      _at[p.id] = SetupAt.going;
      notifyListeners();
      final no = await _add(p);
      if (no == null) {
        _done.add(p.id);
        _at[p.id] = SetupAt.added;
        final note = _row(p)?.note;
        if (note != null) _note[p.id] = note;
      } else {
        _at[p.id] = SetupAt.failed;
        _why[p.id] = no;
      }
      notifyListeners();
    }
    busy = false;
    notifyListeners();
  }

  /// One pick into the library, the way everything else gets there (INV-07,
  /// INV-08). Answers why it could not be, or null.
  Future<String?> _add(SetupPick p) async {
    const lost = 'It couldn’t be added.';
    void row(String id) => _rows[p.id] = id;
    try {
      if (p.url case final url?) return await uploads.addUrl(url, onRow: row);
      if (p.images case final set?) {
        final images = [
          for (final f in set)
            (name: f.name, size: f.size, bytes: f.bytes ?? await ChunkSource.file(f.path!, f.size).read(0, f.size), mimeType: imageMimeOf(f.name, SetupPick.mimeOf(f)) ?? 'image/jpeg'),
        ];
        await uploads.addImageSet(images, onRow: row);
      } else {
        final f = p.file!, path = kIsWeb ? null : f.path;
        await uploads.addFile(f.name, f.size, f.bytes, SetupPick.mimeOf(f), source: path == null ? null : ChunkSource.file(path, f.size), onRow: row);
      }
      final end = _row(p);
      return end?.status == UploadStatus.error ? end!.errorMessage ?? lost : null;
    } catch (_) {
      return lost; // the file itself could not be read
    }
  }
}
