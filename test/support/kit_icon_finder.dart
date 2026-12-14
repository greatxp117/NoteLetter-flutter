import 'package:flutter/widgets.dart';
import 'package:flutter_app/widgets/kit/kit_icon.dart';
import 'package:flutter_test/flutter_test.dart';

/// `find.byIcon` for the kit (ADR-309 part 5): the app draws every icon as a
/// [KitIcon], which paints web's glyph where web has one, so a web glyph is no
/// [Icon] at all and `find.byIcon` would miss it. Where web has none the
/// KitIcon holds a Material [Icon]; this finds the KitIcon, once, either way.
Finder findKitIcon(IconData icon) => find.byWidgetPredicate(
      (w) => w is KitIcon && w.icon == icon,
      description: 'KitIcon($icon)',
    );
