import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/newsletter_settings.dart';
import '../shared/trim_text.dart';
import '../services/home_widget.dart';
import '../services/api.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/error_text.dart';
import '../services/firestore_service.dart';

class SettingsNotifier extends ChangeNotifier {
  NewsletterSettings? _newsletter;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  String? _readError;

  NewsletterSettings? get newsletter => _newsletter;

  /// The daily letter is ON: `settings/newsletter` holds `enabled: true`.
  /// Absent is off, and so is a read that has not answered or that failed —
  /// the letter chip is a claim about the letter, and an unread setting
  /// supports no claim (screens/library.md §The letter chip).
  bool get letterOn => newsletter?.enabled == true;

  /// The letter is on and has no purpose to choose by (screens/letters.md §The
  /// reminder). A read that has not answered, or that failed, is no evidence.
  bool get purposeMissing =>
      letterOn && readError == null && trimText(newsletter!.purposeText).isEmpty;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;

  /// The last write's refusal (the save path). Never the read's: a refused
  /// save is not a document nobody could read.
  String? get error => _error;

  /// The settings read's refusal, as §14.3 says it (web `failureDetail`): a
  /// Firestore read carries no envelope of ours, so the SDK's own words are
  /// never shown (ADR-111). Null while the read is out and once it answers.
  /// Each host puts its own sentence before it (F-193): Letters says *The
  /// schedule could not be read — …* under its Delivery figures (web),
  /// Letter settings' §14.1 block carries it as its detail.
  String? get readError => _readError;

  Future<void> loadAll() async {
    _isLoading = true;
    _error = null;
    _readError = null;
    notifyListeners();
    try {
      await _loadNewsletter();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Settings are a direct one-shot Firestore read, not a function call
  // (spec/api/newsletter.md — only the PUT re-embeds purposeText and needs
  // a function).
  Future<void> _loadNewsletter() async {
    try {
      _newsletter = await FirestoreService.instance.getNewsletterSettings();
    } catch (e) {
      _readError = describeSdkError(e);
    }
  }

  // The third site C4 names, and it needed DELETING rather than a notice.
  //
  // It was not one swallow but a whole unreachable cluster: the list, the
  // loader, `isConnected`, `integrationFor` and `disconnectProvider`. Sources
  // reads every one of those off `CloudNotifier`, which is where the screen
  // that draws them lives; nothing anywhere called this copy.
  //
  // The read swallowed `ApiException` under `// Non-fatal` and everything
  // else under `// Ignore`, and both were accurate — nothing downstream could
  // tell the difference, because nothing downstream existed.
  //
  // So the swallow could not be surfaced, because there was no screen to
  // surface it on. Exposing an error for data nothing renders is a dead branch
  // added on purpose — the shape this workspace keeps finding and calling a
  // spec nobody wrote. The request is gone with the state it fed, one fewer
  // call on every visit to letter settings.

  /// The raw body of the last `fn_newsletter_settings` PUT, so the screen can
  /// read `activationSend` (2.30.0). Null until a save happens.
  Map<String, dynamic>? lastActivation;

  /// The letter form's Save — every editable key **except `enabled`**.
  ///
  /// The switch owns `enabled` and writes it on its own ([setScheduledDelivery]).
  /// Two writers for one field is how a screen starts disagreeing with itself:
  /// a Save that carried the switch's value would also re-send `enabled: true`
  /// on every unrelated edit, and 2.30.0's activation send is keyed on the
  /// TRANSITION, so a client that includes the key in an unrelated partial save
  /// is one deploy away from mailing its user for a typo fix.
  ///
  /// [purposeText] is sent only when given, and the screen gives it only when
  /// the mission changed (screens/letters.md §Your librarian, 5.48.0): the
  /// endpoint re-embeds whenever the key is present, and an embedding failure
  /// refuses the whole PUT, so an unchanged mission riding along would let an
  /// embedder outage refuse a new delivery hour. `''` is a change (removing
  /// the mission) and is sent.
  Future<String?> saveLetterSettings({
    required String emailAddress,
    required String frequency,
    required String deliveryTime,
    required String timezone,
    String? purposeText,
    required int itemsPerNewsletter,
    required int excludeRecentDays,
  }) =>
      _put({
        'emailAddress': emailAddress,
        'frequency': frequency,
        'deliveryTime': deliveryTime,
        // 2.29.0 — sent in the SAME call as `deliveryTime`, always. An hour
        // with no zone is UTC, which is nobody's morning by choice.
        'timezone': timezone,
        'purposeText': ?purposeText,
        'itemsPerNewsletter': itemsPerNewsletter,
        'excludeRecentDays': excludeRecentDays,
      });

  /// First-run onboarding's ONE write (`spec/screens/onboarding.md` §Rules).
  ///
  /// Unlike [saveLetterSettings] this DOES carry `enabled: true`, and that is
  /// the point: finishing the wizard is the transition that turns the letter
  /// on, so 2.30.0's activation send is supposed to fire here. `emailAddress`
  /// is sent only when it has a value — a present-but-null key is not the same
  /// as an absent one, and the account's own address is a legitimate seed for
  /// the first save, editable in Letter settings after. `purposeText` is sent
  /// only when setup changed it: null is "not changed", an empty one clears.
  Future<String?> saveOnboardingLetter({
    required String frequency,
    required String deliveryTime,
    required int itemsPerNewsletter,
    required String timezone,
    String? purposeText,
  }) {
    final email = AuthService.instance.currentUser?.email;
    return _put({
      'enabled': true,
      'frequency': frequency,
      'deliveryTime': deliveryTime,
      'itemsPerNewsletter': itemsPerNewsletter,
      // 2.29.0 — sent in the SAME call as `deliveryTime`, always.
      'timezone': timezone,
      if (email != null && email.isNotEmpty) 'emailAddress': email,
      // Null is "not changed here"; an empty one clears what is stored.
      'purposeText': ?purposeText,
    });
  }

  /// Scheduled delivery, from wherever the reader is (2.29.0 rule 1). Off is a
  /// **pause**: it keeps every other setting, and "Send now" keeps working.
  ///
  /// Turning it ON stores the zone too, because `deliveryTime` alone is read as
  /// UTC by the orchestrator.
  Future<String?> setScheduledDelivery({
    required bool enabled,
    required String deliveryTime,
    required String timezone,
  }) =>
      _put(enabled
          ? {
              'enabled': true,
              'deliveryTime': deliveryTime,
              'timezone': timezone,
            }
          : {'enabled': false});

  /// The letter read aloud (5.100.0, ADR-293): `{readAloud}` alone, from its
  /// own switch, so a lapsed plan refuses only this and never a Save. The
  /// stored document is re-read ([_put]), and the switch moves on that read.
  /// The widget's Listen follows the setting, so it is asked to redraw.
  Future<String?> setReadAloud(bool on) async {
    final error = await _put({'readAloud': on});
    if (error == null) HomeWidget.reload();
    return error;
  }

  /// *Why this, today* in the narration (5.123.0, ADR-315): `{readAloudWhy}`
  /// alone, from its own switch, moved by the re-read as [setReadAloud] is.
  Future<String?> setReadAloudWhy(bool on) => _put({'readAloudWhy': on});

  /// One PUT path, so `activationSend` is captured and the stored document is
  /// re-read the same way whatever wrote it.
  Future<String?> _put(Map<String, dynamic> partial) async {
    _isSaving = true;
    _error = null;
    notifyListeners();
    try {
      final res = await Api.instance.updateNewsletterSettings(partial);
      // 2.30.0 (ADR-031): present only when this request TRANSITIONED delivery
      // on. Kept so the screen can state what the backend decided instead of
      // inferring it — the reason vocabulary is open.
      lastActivation = res;
      // Response echoes only the applied partial update — re-read the full
      // doc from Firestore rather than assume its shape.
      _newsletter = await FirestoreService.instance.getNewsletterSettings();
      return null;
    } on UnauthorizedException {
      await AuthService.instance.signOut();
      return 'Session expired.';
    } on ApiException catch (e) {
      _error = e.message;
      return e.message;
    } catch (_) {
      const msg = 'Failed to save settings. Please try again.';
      _error = msg;
      return msg;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<String?> connectProvider(String provider) async {
    try {
      final data = await Api.instance.connectCloudStorage(provider);
      final authUrl = data['authUrl'] as String?;
      if (authUrl == null) return 'No auth URL returned from server.';
      final uri = Uri.parse(authUrl);
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) return 'Could not open the browser for authorization.';
      return null;
    } on UnauthorizedException {
      await AuthService.instance.signOut();
      return 'Session expired.';
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Failed to start cloud storage connection.';
    }
  }
}
