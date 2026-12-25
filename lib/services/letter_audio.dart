import '../models/newsletter.dart';
import '../pages/letters/letter_reader.dart' show letterTitle;
import 'api.dart';
import 'now_playing.dart';

/// A letter for the app's player (screens/letters.md §Listen, 5.100.0): asks
/// `fn_letter_audio` for the narration's signed URL and where each passage
/// begins. The letter's own card and the car start a letter through this one.
/// Usually a moment, since the build narrates ahead; otherwise the 15–45 s of
/// synthesis.
///
/// Null when a 200 carried no `audio_url`: the endpoint is synchronous
/// (api/audio.md), so that is a failure, never a queue. A refusal throws.
Future<NowPlayingItem?> letterItem(Newsletter letter) async {
  final id = letter.id;
  final res = await Api.instance.letterAudio(id);
  final url = res['audio_url'] as String?;
  if (url == null || url.isEmpty) return null;
  return NowPlayingItem(
    kind: NowPlayingKind.letter,
    id: id,
    url: url,
    title: letterTitle(letter),
    artist: letterReadAloud,
    passages: HeardPassage.listFrom(res['passages']),
    // A lapsed URL is asked for again, once (§45 rule 2).
    refresh: () async {
      final r = await Api.instance.letterAudio(id);
      final u = r['audio_url'] as String?;
      return u == null || u.isEmpty ? null : u;
    },
  );
}
