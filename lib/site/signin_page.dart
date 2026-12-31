import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import 'account_form.dart';
import 'bands.dart';
import 'landing_copy.dart';
import 'landing_parts.dart';
import 'site_controls.dart';
import 'site_frame.dart';

/// `/signin` (contracts screens/account.md; web's `pages/SignIn.jsx`): for
/// someone who has an account. One window of the landing's, on its blue, with
/// the line coming round to the quill.
///
/// A sign-in goes nowhere from here: the router's redirect sees the session and
/// takes the reader into the app, as the reference's AuthGate does. A new
/// account is not made here but at the end of setup (`/start`), except by
/// Google's button, which answers both.
class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

/// Off a page between the landing and the app: back to the landing under it, or
/// to a new one where the page was opened from a link.
void leaveToSite(BuildContext context) => context.canPop() ? context.pop() : context.go('/landing');

class _SignInPageState extends State<SignInPage> {
  final _clear = GlobalKey();

  @override
  Widget build(BuildContext context) {
    void start() => context.canPop() ? context.pushReplacement('/start') : context.go('/start');
    void leave() => leaveToSite(context);
    return SiteFrame(
      color: Band.cobalt,
      quill: true,
      clear: _clear,
      back: true,
      onLeave: leave,
      onBack: context.canPop() ? null : leave,
      act: Builder(builder: (context) => LandingButton(LandingCopy.start, lp: Lp.of(context), onTap: start, small: true)),
      page: (context, lp, least) => SiteOne(
        lp: lp,
        least: least,
        title: 'Welcome back.',
        lede: 'Everything is where you left it.',
        children: [
          SizedBox(height: lp.svh(20, 4, 40)),
          AccountForm(lp: lp, makes: false, submit: 'Sign in', children: [
            SiteAsk('New here?', key: _clear, SiteWord(LandingCopy.start, lp: lp, onTap: start), lp: lp),
          ]),
        ],
      ),
    );
  }
}
