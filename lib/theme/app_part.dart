import 'package:flutter/widgets.dart';

/// Which of the library's six parts a page, or a section of one, belongs to
/// (component-kit §1.6, ADR-319). A page of none (Settings, Activity, the
/// Guide) is about the app and not about the library, and is drawn in ink.
enum AppPart { home, library, shelves, ask, letters, study }

/// What a page's line goes by on its way down (component-kit §54): the blocks of
/// a page that are another part's ([PartScope], web's `data-part`) and its
/// section heads ([PageHead], web's `.hx-sh`). Each says where it stands by being
/// here while it is mounted; the line reads them after every layout.
///
/// Only what is inside the page's main column is a mark: the page puts one of
/// these round it, and a side list or an open sheet has none.
class PageMarks extends InheritedWidget {
  final PageMarkList list;
  const PageMarks({super.key, required this.list, required super.child});

  static PageMarkList? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PageMarks>()?.list;

  @override
  bool updateShouldNotify(PageMarks old) => !identical(old.list, list);
}

class PageMarkList {
  final _heads = <_PageHeadState>{};
  final _blocks = <PagePartState>{};

  /// In order down the page, from [page]'s own corner: where each stands, the
  /// part it wears (null: the page's own), and whether it is a named section,
  /// which the line crosses over at its head. A block with a head in it is one
  /// section, crossed once; one without only changes the line's color going by.
  List<({double y, AppPart? part, bool own, bool head})> read(RenderBox page) {
    double? top(State s, double inset) {
      final box = s.mounted ? s.context.findRenderObject() : null;
      if (box is! RenderBox || !box.attached || !box.hasSize) return null;
      if (box.size.width == 0) return null;
      return box.localToGlobal(Offset(0, inset), ancestor: page).dy;
    }

    final out = <({double y, AppPart? part, bool own, bool head})>[];
    final heads = [
      for (final h in _heads)
        if (h.widget.crossed)
          if (top(h, h.widget.inset) case final double y) (y: y, block: h.block),
    ]..sort((a, b) => a.y.compareTo(b.y));
    final seen = <PagePartState>{};
    for (final h in heads) {
      final block = h.block;
      if (block != null && !seen.add(block)) continue;
      out.add((y: h.y, part: block?.part, own: block == null, head: true));
    }
    for (final b in _blocks) {
      if (seen.contains(b) || b.outer != null) continue;
      if (top(b, 0) case final double y) {
        out.add((y: y, part: b.part, own: false, head: false));
      }
    }
    return out..sort((a, b) => a.y.compareTo(b.y));
  }
}

/// A block of another part, as the page's line sees it. [PartScope] is one.
class PagePart extends StatefulWidget {
  final AppPart? part;
  final Widget child;
  const PagePart({super.key, required this.part, required this.child});

  @override
  State<PagePart> createState() => PagePartState();
}

class PagePartState extends State<PagePart> {
  PageMarkList? _list;

  /// The block this one is inside, in the same column.
  PagePartState? outer;

  AppPart? get part => widget.part;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final list = PageMarks.maybeOf(context);
    outer = _Block.of(context, list);
    if (identical(list, _list)) return;
    _list?._blocks.remove(this);
    _list = list?.._blocks.add(this);
  }

  @override
  void dispose() {
    _list?._blocks.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _Block(block: this, list: _list, child: widget.child);
}

class _Block extends InheritedWidget {
  final PagePartState block;
  final PageMarkList? list;
  const _Block({required this.block, required this.list, required super.child});

  /// The nearest one in [list]'s own column: a page's part goes round the page,
  /// and is not a block on it.
  static PagePartState? of(BuildContext context, PageMarkList? list) {
    final b = context.getInheritedWidgetOfExactType<_Block>();
    return b != null && list != null && identical(b.list, list)
        ? b.block
        : null;
  }

  @override
  bool updateShouldNotify(_Block old) => false;
}

/// A section's head, as the page's line sees it. [inset]: how far down its own
/// box the head starts, where the box brings the room above it. [crossed]: false
/// for a head the line goes by (the shelf map's, over its lists).
class PageHead extends StatefulWidget {
  final double inset;
  final bool crossed;
  final Widget child;
  const PageHead({
    super.key,
    this.inset = 0,
    this.crossed = true,
    required this.child,
  });

  @override
  State<PageHead> createState() => _PageHeadState();
}

class _PageHeadState extends State<PageHead> {
  PageMarkList? _list;
  PagePartState? block;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final list = PageMarks.maybeOf(context);
    block = _Block.of(context, list);
    if (identical(list, _list)) return;
    _list?._heads.remove(this);
    _list = list?.._heads.add(this);
  }

  @override
  void dispose() {
    _list?._heads.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
