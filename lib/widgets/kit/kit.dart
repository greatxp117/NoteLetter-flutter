/// The NoteLetter component kit — the **composition** layer.
///
/// One widget per named pattern in `../../../NoteLetter-contracts/spec/
/// component-kit.md`. Screens compose from these; they do not build their own.
///
/// Why this exists (ADR-041): this client reached full feature parity, a
/// current contract pin and a green device run **with no component layer at
/// all**. Every screen composed `Padding`/`Column`/`Card` inline, so every
/// screen re-derived the app's look independently and eleven screens drifted
/// eleven different ways — while tokens, conformance and the device run all
/// stayed correctly green, because none of them look at composition.
///
/// The rule that keeps that from recurring is structural, not stylistic:
/// **a page file never styles its own type or spacing.** If a screen needs
/// something this kit does not have, the fix is a new kit widget (and a
/// `/contract-change` if it is a new pattern), never a local `TextStyle`.
library;

export 'kit_ask_answer.dart';
export 'kit_back_swipe.dart';
export 'kit_bleed.dart';
export 'kit_busy_mark.dart';
export 'kit_haptics.dart';
export 'kit_icon.dart';
export 'kit_cards.dart';
export 'kit_compare.dart';
export 'kit_composer.dart';
export 'kit_config.dart';
export 'kit_confirm.dart';
export 'kit_controls.dart';
export 'kit_d_camera.dart';
export 'kit_d_catalogue.dart';
export 'kit_d_chrome.dart';
export 'kit_d_covers.dart';
export 'kit_d_echoes.dart';
export 'kit_d_format.dart';
export 'kit_d_frame.dart';
export 'kit_d_guide.dart';
export 'kit_d_home.dart';
export 'kit_d_letter.dart';
export 'kit_d_letters.dart';
export 'kit_letter_length.dart';
export 'kit_d_library.dart';
export 'kit_d_pages.dart';
export 'kit_d_parts.dart';
export 'kit_d_reader.dart';
export 'kit_d_settings.dart';
export 'kit_settings_list.dart';
export 'kit_d_shelf.dart';
export 'kit_d_shelves.dart';
export 'kit_d_study.dart';
export 'kit_d_support.dart';
export 'kit_empty.dart';
export 'kit_failure.dart';
export 'kit_form.dart';
export 'kit_frame.dart';
export 'kit_headers.dart';
export 'kit_heard_passage.dart';
export 'kit_keyboard.dart';
export 'kit_letter.dart';
export 'kit_leave.dart';
export 'kit_lift.dart';
export 'kit_markers.dart';
export 'kit_more_text.dart';
export 'kit_nav.dart';
export 'kit_note_composer.dart';
export 'kit_onboarding.dart';
export 'kit_opening.dart';
export 'kit_note_entry.dart';
export 'kit_notice.dart';
export 'kit_now_playing.dart';
export 'kit_overlay.dart';
export 'kit_pdf_stage.dart';
export 'kit_provider_logo.dart';
export 'kit_quick_add.dart';
export 'kit_popover.dart';
export 'kit_program_card.dart';
export 'kit_progress.dart';
export 'kit_rail.dart';
export 'kit_reading.dart';
export 'kit_relationship_map.dart';
export 'kit_recipe.dart';
export 'kit_rows.dart';
export 'kit_shelf_chips.dart';
export 'kit_shell.dart';
export 'kit_source_link.dart';
export 'kit_support_footer.dart';
export 'kit_sync_mark.dart';
export 'kit_text.dart';
export 'kit_underline.dart';
export 'kit_wait.dart';
