import 'package:flutter/widgets.dart';

/// §44 · The on-screen keyboard (5.98.0, UI-only; F-210). Editing ends the
/// way the platform's own apps end it: a tap on nothing, a drag, Return on a
/// single-line field, a composer's send. A tap is never spent on putting the
/// keyboard away.
///
/// Rule 4 (Return) is `EditableText`'s own default for a single-line field
/// that sets no `onEditingComplete`, and rule 5 is each composer's send
/// calling [endEditing]. This file holds the other three.
abstract final class KitKeyboard {
  /// The field being edited: the primary focus when it is a text field's.
  /// Null when nothing is, so a focused button or a focus scope is left alone.
  static FocusNode? editing() {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f is FocusScopeNode) return null;
    return f.context?.findAncestorStateOfType<EditableTextState>() == null
        ? null
        : f;
  }

  /// Ends editing: the field loses focus and the keyboard goes down. Whatever
  /// the field does on blur then happens as on any other blur.
  static void endEditing() => editing()?.unfocus();
}

/// Rules 1–3, once, above every route and overlay (`app.dart`'s builder).
///
/// **Rules 1 and 2** are a translucent tap at the root. The gesture arena
/// gives a tap to the innermost recognizer, so the root's fires only on a tap
/// no control took: a button acts on its first tap, and a tap on another
/// field moves editing into it with no blur between. Never a per-field
/// `onTapOutside` for this — it fires on the pointer DOWN of a scroll and of
/// Send.
///
/// **Rule 3** listens for every scrollable's drag here rather than setting
/// `ScrollViewKeyboardDismissBehavior.onDrag` on each. `onDrag`'s listener
/// hears every scroll BELOW it, so a page's caught the focused field's own
/// lines scrolling (`EditableText` lets its notifications bubble) and the
/// shelf picker's list, whose overlay reports through the page it is anchored
/// in. One listener covers every scrollable, the ones not yet written
/// included, and leaves out exactly the drags §44 says belong to the field.
class KitKeyboardDismissal extends StatelessWidget {
  final Widget child;

  const KitKeyboardDismissal({super.key, required this.child});

  bool _onScroll(ScrollUpdateNotification n) {
    if (n.dragDetails == null) return false; // a fling, a jump, an animation
    final field = KitKeyboard.editing();
    final at = n.context;
    if (field == null || at == null) return false;
    // The field's own lines: a multi-line field scrolling under the finger.
    if (at.findAncestorStateOfType<EditableTextState>()?.widget.focusNode ==
        field) {
      return false;
    }
    // Rule 6: a list that belongs to the field being edited.
    final region = at.findAncestorWidgetOfExactType<KitKeyboardRegion>();
    if (region != null &&
        identical(
          region,
          field.context?.findAncestorWidgetOfExactType<KitKeyboardRegion>(),
        )) {
      return false;
    }
    field.unfocus();
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollUpdateNotification>(
        onNotification: _onScroll,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: KitKeyboard.endEditing,
          // The whole app is not one tappable node to a screen reader.
          excludeFromSemantics: true,
          child: child,
        ),
      );
}

/// Rule 6 · A field and the list it drives are one region (§20.1 Shelf
/// picker, web's `data-keyboard-region`). A tap on the region's own ground is
/// claimed here, so the root never ends editing for it, and a drag that
/// scrolls its list is the field's.
class KitKeyboardRegion extends StatelessWidget {
  final Widget child;

  const KitKeyboardRegion({super.key, required this.child});

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () {},
    excludeFromSemantics: true,
    child: child,
  );
}
