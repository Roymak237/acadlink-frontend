import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_state.dart';
import '../widgets/common.dart';

const _brandImage = AssetImage('assets/login_brand.webp');
const _authBackground = Color(0xFF0B0A1F);
const _headingInk = Color(0xFF0B1B4D);
const _bodyInk = Color(0xFF334155);
const _accentBlue = Color(0xFF1D4ED8);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _adminCode = TextEditingController();

  bool _registering = false;
  bool _busy = false;
  bool _showPassword = false;
  bool _remember = true;
  String? _error;
  late final AnimationController _marquee;

  @override
  void initState() {
    super.initState();
    _marquee = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 42),
    )..repeat();
  }

  @override
  void dispose() {
    _marquee.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _adminCode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    final auth = context.read<AuthState>();
    try {
      if (_registering) {
        await auth.register(_name.text, _email.text, _password.text, adminCode: _adminCode.text);
      } else {
        await auth.signIn(_email.text, _password.text, remember: _remember);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void togglePasswordVisibility() =>
      setState(() => _showPassword = !_showPassword);
  void toggleRemember() => setState(() => _remember = !_remember);
  void setRemember(bool value) => setState(() => _remember = value);
  void toggleRegistering() => setState(() {
    _registering = !_registering;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _authBackground,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final mobile = constraints.maxWidth < 740;
          final overlay = mobile
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xCC0B0A1F),
                    Color(0x660B0A1F),
                    Color(0xD90B0A1F),
                  ],
                  stops: [0, 0.42, 1],
                )
              : const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0xE60B0A1F),
                    Color(0xB30B0A1F),
                    Color(0x590B0A1F),
                  ],
                  stops: [0, 0.45, 1],
                );
          return Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: _authBackground,
                  image: DecorationImage(
                    image: _brandImage,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                  ),
                ),
              ),
              DecoratedBox(decoration: BoxDecoration(gradient: overlay)),
              Positioned.fill(
                child: IgnorePointer(
                  child: _LightGlow(
                    reduced: MediaQuery.disableAnimationsOf(context),
                  ),
                ),
              ),
              if (mobile)
                _MobileLogin(this)
              else
                _DesktopLogin(this, constraints),
            ],
          );
        },
      ),
    );
  }
}

class _DesktopLogin extends StatelessWidget {
  const _DesktopLogin(this.state, this.constraints);
  final _LoginScreenState state;
  final BoxConstraints constraints;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Row(
        children: [
          SizedBox(
            width: constraints.maxWidth * 610 / 1470,
            child: _BrandPanel(state),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
              child: Center(
                child: SingleChildScrollView(
                  child: _GlassCard(
                    padding: const EdgeInsets.fromLTRB(36, 34, 36, 20),
                    child: _AuthPanel(state),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 36,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xD1FFFFFF),
              borderRadius: radius,
              border: Border.all(color: const Color(0x80FFFFFF)),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel(this.state);
  final _LoginScreenState state;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 32, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _AcadLinkLogo(compact: false),
            const SizedBox(height: 56),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 338),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Learn calmly.\nGrow without worry.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1,
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Stay connected to every timetable, note and team update — with every account sealed and in flow.',
                    style: TextStyle(
                      color: Color(0xD9FFFFFF),
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              height: 260,
              child: ClipRect(child: _FeatureMarquee(state)),
            ),
            const SizedBox(height: 20),
            const _FeatureMarks(),
            const SizedBox(height: 28),
            const Text(
              '© 2026 AcadLink, Inc. All rights reserved.',
              style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthPanel extends StatelessWidget {
  const _AuthPanel(this.state);
  final _LoginScreenState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 402),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            state._registering ? 'Create your space' : 'Hello again!',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: 32,
              height: 40 / 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.7,
              color: _headingInk,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            state._registering
                ? 'Join AcadLink and carry on.'
                : 'Sign in to carry on.',
            style: const TextStyle(
              fontSize: 17,
              height: 24 / 17,
              color: _bodyInk,
            ),
          ),
          const SizedBox(height: 24),
          _SignInForm(state),
          const SizedBox(height: 22),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 14, color: _bodyInk),
              children: [
                TextSpan(
                  text: state._registering
                      ? 'Already have an AcadLink account? '
                      : 'No AcadLink account yet? ',
                ),
                WidgetSpan(
                  child: GestureDetector(
                    onTap: state._busy ? null : state.toggleRegistering,
                    child: Text(
                      state._registering ? 'Sign in' : 'Create an account',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _accentBlue,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [content, const SizedBox(height: 18), const _FooterLinks()],
    );
  }
}

class _SignInForm extends StatelessWidget {
  const _SignInForm(this.state);
  final _LoginScreenState state;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: state._formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (state._registering) ...[
              _fieldLabel('Full name'),
              const SizedBox(height: 7),
              TextFormField(
                controller: state._name,
                maxLength: 120,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
                decoration: _inputDecoration(
                  Icons.person,
                  'Enter your full name',
                ),
                autofillHints: const [AutofillHints.name],
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter your name' : null,
              ),
              const SizedBox(height: 15),
            ],
            _fieldLabel('Email'),
            const SizedBox(height: 7),
            TextFormField(
              controller: state._email,
              keyboardType: TextInputType.emailAddress,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
              decoration: _inputDecoration(
                Icons.mail_outline,
                'Enter your email',
              ),
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              validator: (v) {
                final value = v?.trim() ?? '';
                if (value.isEmpty) {
                  return 'Enter your email';
                }
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
                  return 'Enter a valid email';
                }
                return null;
              },
            ),
            const SizedBox(height: 15),
            _fieldLabel('Password'),
            const SizedBox(height: 7),
            TextFormField(
              controller: state._password,
              obscureText: !state._showPassword,
              style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
              decoration:
                  _inputDecoration(
                    Icons.lock_outline,
                    'Enter your password',
                  ).copyWith(
                    suffixIcon: IconButton(
                      tooltip: state._showPassword
                          ? 'Hide password'
                          : 'Show password',
                      icon: Icon(
                        state._showPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        size: 18,
                        color: const Color(0xFF2563EB),
                      ),
                      onPressed: state.togglePasswordVisibility,
                    ),
                  ),
              autofillHints: [
                state._registering
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
              ],
              textInputAction: state._registering
                  ? TextInputAction.next
                  : TextInputAction.done,
              onFieldSubmitted: state._registering
                  ? null
                  : (_) => state._submit(),
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return 'Enter your password';
                }
                if (state._registering && v.length < 8) {
                  return 'Use at least 8 characters';
                }
                return null;
              },
            ),
            if (state._registering) ...[
              const SizedBox(height: 15),
              _fieldLabel('Admin access code (optional)'),
              const SizedBox(height: 7),
              TextFormField(
                controller: state._adminCode,
                obscureText: !state._showPassword,
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 15),
                decoration: _inputDecoration(
                  Icons.admin_panel_settings_outlined,
                  'Leave blank for a student account',
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => state._submit(),
              ),
            ],
            if (!state._registering) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  InkWell(
                    onTap: state.toggleRemember,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: Checkbox(
                            value: state._remember,
                            onChanged: (v) => state.setRemember(v ?? false),
                            activeColor: _accentBlue,
                            checkColor: Colors.white,
                            side: const BorderSide(
                              color: Color(0xFF475569),
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Remember me',
                          style: TextStyle(
                            fontSize: 14,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showPasswordHelp(context),
                    style: TextButton.styleFrom(
                      foregroundColor: _accentBlue,
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      'Forgot password?',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
            if (state._error != null) ...[
              const SizedBox(height: 12),
              Text(
                state._error!,
                style: const TextStyle(
                  color: Color(0xFFB91C1C),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 40,
              child: ElevatedButton(
                onPressed: state._busy ? null : state._submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentBlue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF93C5FD),
                  disabledForegroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                child: state._busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(state._registering ? 'Create account' : 'Sign in'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String label) => Text(
    label,
    style: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: Color(0xFF1E293B),
    ),
  );

  InputDecoration _inputDecoration(IconData icon, String hint) =>
      InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
        prefixIcon: Icon(icon, size: 18, color: const Color(0xFF2563EB)),
        isDense: true,
        filled: true,
        fillColor: const Color(0xE6FFFFFF),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.6),
        ),
      );
}

class _AcadLinkLogo extends StatelessWidget {
  const _AcadLinkLogo({required this.compact});
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(
          Icons.school_rounded,
          color: Color(0xFF030712),
          size: 24,
        ),
      ),
      const SizedBox(width: 10),
      const Text(
        'AcadLink',
        style: TextStyle(
          color: Colors.white,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
        ),
      ),
    ],
  );
}

class _LightGlow extends StatelessWidget {
  const _LightGlow({required this.reduced});
  final bool reduced;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned(
        left: 330,
        top: 40,
        width: 300,
        height: 300,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                const Color(0x8CFFA84F),
                const Color(0x2EFF7A29),
                Colors.transparent,
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: -40,
        top: 330,
        width: 620,
        height: 360,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [const Color(0x527894FF), Colors.transparent],
            ),
          ),
        ),
      ),
    ],
  );
}

class _FeatureMarquee extends StatelessWidget {
  const _FeatureMarquee(this.state);
  final _LoginScreenState state;

  static const _features = [
    (
      Icons.calendar_month_rounded,
      'Timetable',
      'Plan classes and repeating sessions, then see your whole week at a glance.',
    ),
    (
      Icons.menu_book_rounded,
      'Notes library',
      'Search approved course notes and open files straight from the app.',
    ),
    (
      Icons.campaign_rounded,
      'Announcements',
      'Read reviewed campus updates and send your own to admins for approval.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: state._marquee,
      builder: (context, _) {
        final offset = reduce ? -43.0 : -43 - state._marquee.value * 828;
        final all = List.generate(9, (i) => i % 3);
        return Transform.translate(
          offset: Offset(offset, 0),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            minWidth: 2484,
            maxWidth: 2484,
            child: SizedBox(
              width: 2484,
              child: Row(
                children: all
                    .map(
                      (i) => Padding(
                        padding: const EdgeInsets.only(right: 16),
                        child: _FeatureCard(
                          _features[i].$1,
                          _features[i].$2,
                          _features[i].$3,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard(this.icon, this.title, this.description);
  final IconData icon;
  final String title, description;
  @override
  Widget build(BuildContext context) => Container(
    width: 260,
    height: 260,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: const Color(0x700B0813),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0x1AFFFFFF)),
      boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 16)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0x1FFFFFFF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: const Color(0xFFFFC27A), size: 22),
        ),
        const Spacer(),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          description,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Color(0xCCFFFFFF),
            fontSize: 14,
            height: 20 / 14,
          ),
        ),
      ],
    ),
  );
}

class _FeatureMarks extends StatelessWidget {
  const _FeatureMarks();
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 338),
    child: Column(
      children: [
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0x38FFFFFF))),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Everything in one place',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            SizedBox(width: 8),
            Expanded(child: Divider(color: Color(0x38FFFFFF))),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 20,
          runSpacing: 14,
          children: const [
            _Mark(Icons.calendar_month_rounded, 'Timetable'),
            _Mark(Icons.menu_book_rounded, 'Course notes'),
            _Mark(Icons.campaign_rounded, 'Announcements'),
            _Mark(Icons.flag_rounded, 'Reports'),
          ],
        ),
      ],
    ),
  );
}

class _Mark extends StatelessWidget {
  const _Mark(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: const Color(0x8CFFFFFF), size: 17),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(
          color: Color(0xC7FFFFFF),
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

Future<void> _showPasswordHelp(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Forgot your password?'),
    content: const Text(
      "Passwords can't be reset from inside the app. Ask an administrator to reset it for you, then sign in with the new password.",
    ),
    actions: [
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Got it'),
      ),
    ],
  ),
);

class _FooterLinks extends StatelessWidget {
  const _FooterLinks();

  void _showInfo(BuildContext context, String title, String body) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final (label, title, body) in const [
        (
          'Terms',
          'Terms of use',
          "Use AcadLink respectfully. Upload only material you have the right to share, and don't post abusive or misleading content. Admins may remove anything that breaks these rules.",
        ),
        (
          'Privacy',
          'Privacy',
          'AcadLink stores your name, email, timetable and uploads to run the service. Your timetable is private to you; notes and announcements are visible to other signed-in users once an admin approves them.',
        ),
        (
          'Support',
          'Support',
          'For help with your account, a report or a note that needs removing, contact your course administrator or submit a report from the Report tab.',
        ),
      ])
        TextButton(
          onPressed: () => _showInfo(context, title, body),
          style: TextButton.styleFrom(
            foregroundColor: const Color(0xFF1E3A8A),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: const TextStyle(fontSize: 14),
          ),
          child: Text(label),
        ),
    ],
  );
}

class _MobileLogin extends StatelessWidget {
  const _MobileLogin(this.state);
  final _LoginScreenState state;
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: _AcadLinkLogo(compact: true),
            ),
            const SizedBox(height: 22),
            const Text(
              'Learn calmly.\nGrow without worry.',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                height: 1.18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Stay connected to every timetable, note and team update.',
              style: TextStyle(
                color: Color(0xD9FFFFFF),
                fontSize: 15,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            _GlassCard(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: _AuthPanel(state),
            ),
            const SizedBox(height: 22),
            SizedBox(
              height: 220,
              child: ClipRect(child: _FeatureMarquee(state)),
            ),
            const SizedBox(height: 18),
            const _FeatureMarks(),
            const SizedBox(height: 24),
            const Center(
              child: Text(
                '© 2026 AcadLink, Inc. All rights reserved.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xB3FFFFFF), fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
