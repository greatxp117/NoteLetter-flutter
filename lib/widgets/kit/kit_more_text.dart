import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'kit_d_library.dart' show KitLibAct;
import 'kit_text.dart';

/// Component kit §57: a sentence somebody else wrote may be any length (a
/// server's reason for a refusal, a description of a picture). It is cut after
/// [lines], with *Read more* under it to open the whole in place and *Read
/// less* to fold it again.
///
/// The control is drawn only while something is really cut, which is measured
/// on the text as it is laid out, never guessed from a length: the same
/// sentence is one line on a desk and five under a cover.
class KitMoreText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final int lines;

  const KitMoreText(this.text, {super.key, required this.style, this.lines = 2});

  /// Web's `.more`: a measure of 72ch.
  static const double measure = 72;

  @override
  State<KitMoreText> createState() => _KitMoreTextState();
}

class _KitMoreTextState extends State<KitMoreText> {
  bool _open = false;

  @override
  void didUpdateWidget(KitMoreText old) {
    super.didUpdateWidget(old);
    // Another sentence in the same place starts folded.
    if (old.text != widget.text) _open = false;
  }

  @override
  Widget build(BuildContext context) {
    // As [Text] would set it, the reader's bold-text setting with it.
    var style = DefaultTextStyle.of(context).style.merge(widget.style);
    if (MediaQuery.boldTextOf(context)) {
      style = style.merge(const TextStyle(fontWeight: FontWeight.bold));
    }
    final ch = KitText.ch(context, style);
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.min(c.maxWidth, ch * KitMoreText.measure);
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: widget.lines,
        )..layout(maxWidth: width);
        final cut = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: Text(
                widget.text,
                style: widget.style,
                maxLines: _open ? null : widget.lines,
                overflow: _open ? null : TextOverflow.ellipsis,
              ),
            ),
            if (cut) ...[
              const SizedBox(height: 4),
              KitLibAct(
                _open ? 'Read less' : 'Read more',
                expanded: _open,
                onTap: () => setState(() => _open = !_open),
              ),
            ],
          ],
        );
      },
    );
  }
}
