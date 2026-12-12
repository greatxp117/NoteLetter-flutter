/// The upload allowlist, client side (contract 4.10.0, ADR-046; per-type cap
/// 4.13.0, ADR-049).
///
/// The backend's `fn_create_upload_session` is the authority and rejects with a
/// 400 — this file exists so the picker can filter and so a rejected file can
/// fail **instantly, in the same words**, not to replace that check. Every call
/// site must still surface the server's message: the extension filter is
/// advisory (a share sheet and a paste bypass it entirely), and a `null` from
/// [uploadRejection] is **not** an accept — it means "worth sending".
///
/// Spec: `NoteLetter-contracts/spec/api/uploads.md` §The accepted set is
/// closed. Gated both ways by `harness/upload_set_check.py`, which reads the
/// `_EXTS` lists below and compares them to the spec table and to `main.py` —
/// so a class added here and nowhere else fails the commit, and so does one
/// added there and not here.
///
/// **The set was declared three times with the spec eight extensions behind**
/// and nothing noticed, because under-declaring breaks the *picker*, not any
/// request (4.11.1). That is the whole reason this file is parsed rather than
/// trusted.
library;

const List<String> audioExts = [
  'm4a', 'mp3', 'wav', 'aac', 'm4b', 'ogg', 'oga', 'opus',
  'flac', 'caf', 'aiff', 'aif', 'wma', 'amr',
];

const List<String> imageExts = [
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif', 'bmp',
  'tif', 'tiff', 'avif',
];

const List<String> textExts = ['txt', 'text', 'md', 'markdown', 'rst'];

/// 4.13.0 (ADR-049). `mp4`/`webm`/`3gp` live on **both** this list and the
/// audio branch — the MIME separates `audio/mp4` from `video/mp4` — and they
/// are absent from [audioExts] so the extension fallback below resolves them to
/// video, which is what they overwhelmingly are. `ts` is deliberately absent:
/// it is a real transport-stream container and also TypeScript, which
/// [_codeExts] claims first.
const List<String> videoExts = [
  'mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi', 'wmv', 'flv',
  '3gp', 'mpg', 'mpeg', 'mts', 'm2ts', 'ogv',
];

/// Source files decode as valid UTF-8, so they would produce a *correct*
/// document — this is a product rule, not a defect fix, and the message says so
/// rather than calling a readable text file "unsupported".
const Set<String> _codeExts = {
  'py', 'pyw', 'ipynb', 'js', 'mjs', 'cjs', 'jsx', 'ts', 'tsx', 'json', 'jsonl',
  'yaml', 'yml', 'toml', 'ini', 'cfg', 'env', 'css', 'scss', 'sass', 'less',
  'html', 'htm', 'xml', 'svg', 'vue', 'svelte', 'sh', 'bash', 'zsh', 'fish',
  'ps1', 'bat', 'cmd', 'sql', 'graphql', 'proto', 'java', 'kt', 'kts', 'swift',
  'm', 'mm', 'rb', 'go', 'rs', 'c', 'h', 'cpp', 'cc', 'hpp', 'cs', 'php',
  'pl', 'pm', 'lua', 'r', 'jl', 'scala', 'clj', 'ex', 'exs', 'erl', 'hs',
  'dart', 'gradle', 'cmake', 'mk', 'dockerfile', 'tf', 'patch', 'diff', 'lock',
};

/// Every accepted extension, for `FilePicker`'s `allowedExtensions`.
///
/// The picker is `FileType.custom` with this list — it was `FileType.image`,
/// which offered a reader **nothing but photographs** on a screen whose own
/// copy promises PDFs, Word, PowerPoint, text, audio and video. That is not a
/// refusal a user can see and argue with; it is six document classes that
/// appear not to exist.
List<String> get uploadAllowedExtensions => [
      'pdf',
      'docx',
      'pptx',
      'epub',
      ...imageExts,
      ...textExts,
      ...audioExts,
      ...videoExts,
    ];

/// Human copy for the drop zone — kept beside the list so they cannot drift.
const String uploadAcceptHelp =
    'PDF, EPUB, Word, PowerPoint, Markdown, plain text, images, audio '
    'recordings, or video';

/// ADR-152: an EPUB is read — the class it had been refused under since
/// 4.10.0 is now a real one, `epub`, in the `books/` folder.
const String _epubMime = 'application/epub+zip';

/// The cap is **per type** (4.13.0, ADR-049). A client that checks a flat
/// 100 MB refuses a legal video locally, showing the user a limit the server
/// does not have. Mirrors `_UPLOAD_CAP_MB` in `main.py`.
const int _capMbDefault = 100;
const Map<String, int> _capMb = {'video': 2048};

String _capLabel(int mb) => mb >= 1024 ? '${mb ~/ 1024} GB' : '$mb MB';

String _extOf(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

/// Mirror of the backend rule. Returns a rejection message, or `null` if the
/// file looks acceptable.
///
/// [mimeType] may be empty — a share sheet and a file picker both hand over
/// files with no type at all, and the extension decides then, exactly as on the
/// server.
String? uploadRejection({
  required String name,
  required int size,
  String mimeType = '',
}) {
  final mime = mimeType.split(';').first.trim().toLowerCase();
  final ext = _extOf(name);

  if (_codeExts.contains(ext)) {
    return 'Source code files aren’t supported (.$ext).';
  }
  // Legacy binary Office formats name their own remedy rather than falling to
  // the generic refusal — every route to reading one is a system binary the
  // backend runtime does not carry, so this is permanent, not a gap.
  if (ext == 'ppt' || mime == 'application/vnd.ms-powerpoint') {
    return 'Legacy .ppt files aren’t supported — re-save as .pptx and upload '
        'again.';
  }
  if (ext == 'doc' || mime == 'application/msword') {
    return 'Legacy .doc files aren’t supported — re-save as .docx and upload '
        'again.';
  }
  // A Google-native mime names a document with no bytes, whatever it
  // contains — `…google-apps.presentation` matched the pptx row's "contains
  // presentation" and took a Slides deck for a .pptx (uploads.md, 4.94.0).
  // Only the cloud picker meets one; the kinds Drive exports arrive under
  // their export type.
  if (mime.startsWith('application/vnd.google-apps.')) {
    return '“$name” isn’t a supported file type. $uploadAcceptHelp.';
  }

  String? tooBig(String docType) {
    final cap = _capMb[docType] ?? _capMbDefault;
    return size > cap * 1024 * 1024
        ? 'That file is over the ${_capLabel(cap)} limit.'
        : null;
  }

  // The class is resolved BEFORE the size check, because the cap is per-type
  // and the class selects it (4.13.0, ADR-049) — the same ordering as the
  // server, where `_classify_upload` runs ahead of the size check so a refused
  // upload leaves no state behind.
  for (final (matches, exts, docType) in _mimeClasses(mime)) {
    if (matches) {
      if (ext.isNotEmpty && !exts.contains(ext)) {
        return '“$name” is declared as $mime but has a .$ext extension.';
      }
      return tooBig(docType);
    }
  }

  // MIME unhelpful (empty / octet-stream / vendor type) — the extension
  // decides, exactly as on the server. This branch is why a .pdf the picker
  // declined to type still uploads.
  for (final (exts, docType) in _extClasses) {
    if (exts.contains(ext)) return tooBig(docType);
  }

  return '“$name” isn’t a supported file type. $uploadAcceptHelp.';
}

// The classes an upload resolves to, by declared MIME and then by extension —
// one declaration, read by [uploadRejection] and by [uploadSourceType] (web
// `mimeClasses` / `EXT_CLASSES`, `uploadTypes.js`).
List<(bool, List<String>, String)> _mimeClasses(String mime) => [
      (mime == 'application/pdf', ['pdf'], 'pdf'),
      (mime.contains('word'), ['docx'], 'docx'),
      (mime.contains('presentation'), ['pptx'], 'pptx'),
      (mime == _epubMime, ['epub'], 'epub'),
      (mime.startsWith('image/'), imageExts, 'image'),
      (
        mime.startsWith('audio/'),
        [...audioExts, 'mp4', 'webm', '3gp'],
        'audio'
      ),
      (mime.startsWith('video/'), videoExts, 'video'),
      (mime == 'text/plain', [...textExts, ''], 'plain'),
    ];

// Video is listed after audio for the same reason the server's `_EXT_FALLBACK`
// is: `.mp4`/`.webm`/`.3gp` are absent from [audioExts], so an untyped one
// resolves to video.
const List<(List<String>, String)> _extClasses = [
  (['pdf'], 'pdf'),
  (['docx'], 'docx'),
  (['pptx'], 'pptx'),
  (['epub'], 'epub'),
  (imageExts, 'image'),
  (textExts, 'plain'),
  (audioExts, 'audio'),
  (videoExts, 'video'),
];

/// The document `type` an upload will become — the object its row draws
/// while no document exists yet (component-kit §33 Cover lead, ADR-306; web
/// `uploadSourceType`). Read from the same classes as the refusal, by MIME and
/// then by extension; a file neither names falls to `plain`, the backend's own
/// default (`_mime_to_source_type`). The retired plate guessed PDF or NOTE
/// from `mime.contains('pdf')`, so a Word file, an EPUB and a recording all
/// read NOTE.
String uploadSourceType({required String name, String mimeType = ''}) {
  final mime = mimeType.split(';').first.trim().toLowerCase();
  for (final (matches, _, docType) in _mimeClasses(mime)) {
    if (matches) return docType;
  }
  final ext = _extOf(name);
  for (final (exts, docType) in _extClasses) {
    if (exts.contains(ext)) return docType;
  }
  return 'plain';
}

/// The one sentence every set-making surface carries, verbatim (5.10.0,
/// ADR-170; spec/screens/sources.md §Endpoints used). The server decides from
/// the pixels whether a set is one scroll and joins it into one picture; this
/// is the only place a reader learns that can happen before it does. Change
/// it in the spec first — web's `SCROLL_HINT` and iOS carry the same words.
const kScrollHint = 'Screenshots of one long scroll are joined into one picture.';

// ── Several images as one source (5.10.0, ADR-170) ──────────────────────────
// screens/sources.md §Endpoints used: when 2+ images arrive together, the
// surface asks "Add these N images as one source?". Mirrors web
// `uploadTypes.js` (`IMAGE_SET_MAX`, `imageMimeOf`, `orderFrames`): which files
// that question is about, and in what order a set's pages go. Asked here by
// quick add (F-152); this client's other set-making surface is *Add an image
// set*, which never asks.

/// The most pages `fn_create_multi_image_session` takes (api/uploads.md).
const int kImageSetMax = 20;

const Map<String, String> _imageMimeByExt = {
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png',
  'gif': 'image/gif', 'webp': 'image/webp', 'heic': 'image/heic',
  'heif': 'image/heif', 'bmp': 'image/bmp', 'tif': 'image/tiff',
  'tiff': 'image/tiff', 'avif': 'image/avif',
};

/// The image MIME a set declares for a file, or null when it is not an image:
/// [mimeType] when it names one; otherwise the extension's — a picker hands a
/// `.heic` over untyped, and the set session refuses anything not `image/*`.
String? imageMimeOf(String name, [String mimeType = '']) {
  final mime = mimeType.split(';').first.trim().toLowerCase();
  if (mime.startsWith('image/')) return mime;
  if (mime.isNotEmpty && mime != 'application/octet-stream') return null;
  return _imageMimeByExt[_extOf(name)];
}

/// Whether a file is one the one-source question is about: an image the
/// allowlist would send. A refused one is refused on its own, as it always was.
bool isSetImage({required String name, required int size, String mimeType = ''}) =>
    imageMimeOf(name, mimeType) != null &&
    uploadRejection(name: name, size: size, mimeType: mimeType) == null;

/// Natural filename order, case-insensitive: "IMG_9" before "IMG_10" (web's
/// `Intl.Collator(undefined, {numeric: true, sensitivity: 'base'})`).
int naturalCompare(String a, String b) {
  final re = RegExp(r'(\d+)|(\D+)');
  final pa = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final pb = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final x = pa[i], y = pb[i];
    final nx = int.tryParse(x), ny = int.tryParse(y);
    final c = (nx != null && ny != null) ? nx.compareTo(ny) : x.compareTo(y);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// A set's pages in the order a scroll's screenshots are taken: oldest first
/// by [lastModified] (milliseconds; 0 when unknown), then by natural filename.
/// A pick has no reliable selection order.
List<T> orderFrames<T>(List<T> files,
    {required String Function(T) name, required int Function(T) lastModified}) {
  final out = [...files];
  out.sort((a, b) {
    final byTime = lastModified(a).compareTo(lastModified(b));
    return byTime != 0 ? byTime : naturalCompare(name(a), name(b));
  });
  return out;
}
