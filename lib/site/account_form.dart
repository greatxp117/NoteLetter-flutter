import 'package:firebase_auth/firebase_auth.dart' show UserCredential;
import 'package:flutter/services.dart' show TextInput, TextInputAction;
import 'package:flutter/widgets.dart';

import '../services/auth_errors.dart';
import '../services/auth_service.dart';
import '../shared/trim_text.dart';
import '../theme/app_radius.dart';
import '../theme/tokens.dart';
import '../widgets/kit/kit.dart';
import 'landing_parts.dart';
import 'site_controls.dart';

/// The one form that makes an account or opens one (contracts
/// screens/account.md; web's `pages/start/AccountForm.jsx`): `/signin` has it,
/// and so does setup's last step.
///
/// [onIn] hears once Firebase has said yes. Google answers both questions with
/// one button, so whether the account is new is its word and not the form's.
/// *Forgot it?* sends. There is no sign-in link by email: this project has it
/// off, and no client does it.
class AccountForm extends StatefulWidget {
  final Lp lp;

  /// An account is made here, rather than opened.
  final bool makes;
  final String submit;
  final ValueChanged<bool>? onIn;

  /// Under the form.
  final List<Widget> children;
  const AccountForm({super.key, required this.lp, required this.makes, required this.submit, this.onIn, this.children = const []});

  @override
  State<AccountForm> createState() => _AccountFormState();
}

enum _Press { google, email, forgot }

class _AccountFormState extends State<AccountForm> {
  final _email = TextEditingController(), _pass = TextEditingController(), _next = FocusNode();
  bool _seen = false;
  String _error = '', _said = '';

  /// Which control the wait is about; null when nothing is being asked.
  _Press? _busy;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _go(_Press which, Future<UserCredential> Function() call) async {
    if (_busy != null) return;
    setState(() {
      _error = _said = '';
      _busy = which;
    });
    try {
      final res = await call();
      TextInput.finishAutofillContext(); // the phone offers to keep the password
      widget.onIn?.call(res.additionalUserInfo?.isNewUser ?? false);
    } catch (e) {
      if (mounted) setState(() => _error = humanizeAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _submit() {
    final auth = AuthService.instance;
    if (trimText(_email.text).isEmpty) {
      setState(() => _error = humanizeAuthCode('missing-email'));
      return;
    }
    if (_pass.text.isEmpty) {
      setState(() => _error = humanizeAuthCode('missing-password'));
      return;
    }
    _go(_Press.email, () => widget.makes ? auth.signUp(_email.text, _pass.text) : auth.signIn(_email.text, _pass.text));
  }

  Future<void> _forgot() async {
    final to = trimText(_email.text);
    setState(() {
      _said = '';
      _error = to.isEmpty ? humanizeAuthCode('missing-email') : '';
    });
    if (to.isEmpty) return;
    setState(() => _busy = _Press.forgot);
    try {
      await AuthService.instance.sendPasswordReset(to);
      if (mounted) setState(() => _said = resetSaid);
    } catch (e) {
      if (mounted) setState(() => _error = resetRefusal(e));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lp = widget.lp, t = Tokens.of(context), small = lp.small, free = _busy == null, gap = SizedBox(height: small ? 10 : lp.svh(12, 2, 18));
    final or = lp.sans(t, 15, height: 1.45, color: t.fgMuted), rule = Expanded(child: Container(height: 2, color: t.border));
    return AutofillGroup(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SitePlate(
          lp: lp,
          tall: small ? 48 : 54,
          pad: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          radius: BorderRadius.circular(AppRadius.control(52)),
          edge: t.fg,
          onTap: free ? () => _go(_Press.google, AuthService.instance.signInWithGoogle) : null,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const GoogleMark(),
            const SizedBox(width: 12),
            Flexible(child: Text('Continue with Google', style: lp.sans(t, small ? 16.5 : 17, height: 1.2, weight: FontWeight.w600))),
            if (_busy == _Press.google) KitBusyMark(size: 17, color: t.fg),
          ]),
        ),
        gap,
        // a line of its own, held where larger type would not fit it
        MediaQuery.withClampedTextScaling(maxScaleFactor: 1.6, child: Row(children: [rule, Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('or with your email', style: or)), rule])),
        gap,
        SiteField(
          lp: lp,
          label: 'Email',
          controller: _email,
          enabled: free,
          fills: widget.makes ? const [AutofillHints.email] : const [AutofillHints.username, AutofillHints.email],
          keys: TextInputType.emailAddress,
          action: TextInputAction.next,
          onDone: _next.requestFocus,
        ),
        gap,
        SiteField(
          lp: lp,
          label: 'Password',
          controller: _pass,
          node: _next,
          enabled: free,
          hidden: !_seen,
          fills: [widget.makes ? AutofillHints.newPassword : AutofillHints.password],
          action: TextInputAction.done,
          onDone: _submit,
          beside: widget.makes
              ? Text('At least 6 characters', style: lp.siteSmall(t))
              : SiteWord('Forgot it?', lp: lp, reach: 7, busy: _busy == _Press.forgot, onTap: free ? _forgot : null),
          tail: SiteWord(_seen ? 'Hide' : 'Show', lp: lp, line: false, reach: 12, label: _seen ? 'Hide the password' : 'Show the password', onTap: () => setState(() => _seen = !_seen)),
        ),
        gap,
        if (_error.isNotEmpty) ...[SiteFailure(_error, lp: lp), gap],
        if (_said.isNotEmpty) ...[
          Semantics(liveRegion: true, child: Text(_said, style: lp.sans(t, 15.5, height: 1.45, weight: FontWeight.w600))),
          gap,
        ],
        SiteButton(_busy == _Press.email ? 'Please wait' : widget.submit, lp: lp, wide: true, busy: _busy == _Press.email, onTap: free ? _submit : null),
        if (widget.children.isNotEmpty) SizedBox(height: small ? 2 : 6),
        ...widget.children,
      ]),
    );
  }
}
