import 'package:flutter_app/theme/app_theme.dart';

/// The role a stylesheet names for a serif rule's weight: `var(--wght-name)`
/// is [SerifRole.name] (ADR-316). A number there is not a role.
SerifRole webRole(String fontWeight) {
  final m = RegExp(r'^var\(--wght-(\w+)\)$').firstMatch(fontWeight);
  if (m == null) throw StateError('$fontWeight names no role');
  return SerifRole.values.byName(m.group(1)!);
}
