import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_state.dart';
import '../widgets/common.dart';

const _brandImage =
    'https://d2ol7oe51mr4n9.cloudfront.net/user_38xzZboKViGWJOttwIXH07lWA1P/d889cba6-535c-450f-9b74-7270c0e01e9a.webp';
const _authBackground = Color(0xFFF7F8FC);

/// The brand photo is decorative; if it can't load (offline, tests) the panel
/// simply keeps its dark background instead of reporting an uncaught error.
void _ignoreBrandImageError(Object error, StackTrace? stackTrace) {}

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

  bool _registering = false;
  bool _busy = false;
  bool _showPassword = false;
  bool _remember = true;
  bool _asAdmin = false;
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
        await auth.register(_name.text, _email.text, _password.text);
      } else {
        await auth.signIn(_email.text, _password.text, remember: _remember);
        if (_asAdmin && !auth.isAdmin) {
          await auth.signOut();
          if (mounted) {
            setState(() => _error = 'This account does not have admin access.');
          }
          return;
        }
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
    _asAdmin = false;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _authBackground,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final mobile = constraints.maxWidth < 740;
          if (mobile) return _MobileLogin(this, constraints);
          return Row(
            children: [
              SizedBox(
                width: constraints.maxWidth * 610 / 1470,
                child: _BrandPanel(this),
              ),
              Expanded(
                child: ColoredBox(
                  color: const Color(0xFFFAFBFC),
                  child: _AuthPanel(this),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel(this.state);
  final _LoginScreenState state;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFF0B0A1F),
            image: DecorationImage(
              image: NetworkImage(_brandImage),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              onError: _ignoreBrandImageError,
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: _LightGlow(reduced: MediaQuery.disableAnimationsOf(context)),
          ),
        ),
        SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 32, 24, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _AcadLinkLogo(compact: false),
                const SizedBox(height: 64),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 338),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Learn calmly.\nGrow without worry.',
                        style: TextStyle(
                          color: Color(0xFFE5E6EE),
                          fontSize: 30,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Stay connected to every timetable, note and team update — with every account sealed and in flow.',
                        style: TextStyle(
                          color: Color(0xB3FFFFFF),
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  height: 260,
                  child: ClipRect(child: _TestimonialMarquee(state)),
                ),
                const SizedBox(height: 24),
                const _TrustMarks(),
                const SizedBox(height: 32),
                const Text(
                  '© 2026 AcadLink, Inc. All rights reserved.',
                  style: TextStyle(color: Color(0x80FFFFFF), fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AuthPanel extends StatelessWidget {
  const _AuthPanel(this.state, {this.mobile = false});
  final _LoginScreenState state;
  final bool mobile;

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
              fontWeight: FontWeight.w600,
              letterSpacing: -0.7,
              color: const Color(0xFF030712),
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
              color: Color(0xFF4A4D54),
            ),
          ),
          const SizedBox(height: 24),
          _SignInForm(state),
          const SizedBox(height: 24),
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: 14, color: Color(0xFF4A4D54)),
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
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF030712),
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

    if (mobile) {
      return Column(
        children: [content, const SizedBox(height: 20), const _FooterLinks()],
      );
    }

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scroll = constraints.maxHeight > 820;
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: scroll ? 24 : 12,
                  ),
                  child: Align(alignment: Alignment.topCenter, child: content),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 24),
                child: _FooterLinks(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SignInForm extends StatelessWidget {
  const _SignInForm(this.state);
  final _LoginScreenState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                      ),
                      onPressed: state.togglePasswordVisibility,
                    ),
                  ),
              autofillHints: [
                state._registering
                    ? AutofillHints.newPassword
                    : AutofillHints.password,
              ],
              onFieldSubmitted: (_) => state._submit(),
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
                          style: TextStyle(fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showPasswordHelp(context),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFF030712),
                      padding: EdgeInsets.zero,
                    ),
                    child: const Text(
                      'Forgot password?',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
            if (state._error != null) ...[
              const SizedBox(height: 12),
              Text(
                state._error!,
                style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
              ),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 38,
              child: ElevatedButton(
                onPressed: state._busy ? null : state._submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF030712),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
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
    style: const TextStyle(fontSize: 14, color: Color(0xFF4A4D54)),
  );

  InputDecoration _inputDecoration(IconData icon, String hint) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 16, color: const Color(0xFF4E5157)),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE5E5E5)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFFE5E5E5)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: Color(0xFF9CA3AF)),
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

class _TestimonialMarquee extends StatelessWidget {
  const _TestimonialMarquee(this.state);
  final _LoginScreenState state;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final cards = const [
      '“AcadLink keeps every class, deadline and update in one calm place.”',
      '“The new timetable flow is clear, fast and easy to share.”',
      '“Everything our team needs to stay organised is finally together.”',
    ];
    final names = const [
      ('Maya Chen', 'Student, Northbridge'),
      ('Ravi Shah', 'Course Lead'),
      ('Leila Grant', 'Academic Mentor'),
    ];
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
                        child: _TestimonialCard(
                          cards[i],
                          names[i].$1,
                          names[i].$2,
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

class _TestimonialCard extends StatelessWidget {
  const _TestimonialCard(this.quote, this.name, this.role);
  final String quote, name, role;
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
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          quote,
          style: const TextStyle(
            color: Color(0xDDFFFFFF),
            fontSize: 14,
            height: 20 / 14,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    role,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0x78FFFFFF),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF7C6DB1),
              child: Text(
                name.split(' ').map((e) => e[0]).take(2).join(),
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _TrustMarks extends StatelessWidget {
  const _TrustMarks();
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 338),
    child: Column(
      children: [
        const Row(
          children: [
            Expanded(child: Divider(color: Color(0x38FFFFFF))),
            SizedBox(width: 8),
            Text(
              'Trusted across campus',
              style: TextStyle(color: Colors.white, fontSize: 13),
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
            _Mark(Icons.auto_awesome, 'Northbridge'),
            _Mark(Icons.waves, 'Lantern'),
            _Mark(Icons.hexagon_outlined, 'Velum'),
            _Mark(Icons.change_history, 'Orrick'),
            _Mark(Icons.blur_circular, 'Tessa'),
            _Mark(Icons.public, 'Quarra'),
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
                foregroundColor: const Color(0xFF4A4D54),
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
  const _MobileLogin(this.state, this.constraints);
  final _LoginScreenState state;
  final BoxConstraints constraints;
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            height: 220,
            width: double.infinity,
            decoration: const BoxDecoration(
              color: Color(0xFF0B0A1F),
              image: DecorationImage(
                image: NetworkImage(_brandImage),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                onError: _ignoreBrandImageError,
              ),
            ),
            child: const SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(24, 20, 24, 24),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _AcadLinkLogo(compact: true),
                ),
              ),
            ),
          ),
          ColoredBox(
            color: const Color(0xFFFAFBFC),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 402),
                child: _AuthPanel(state, mobile: true),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            decoration: const BoxDecoration(
              color: Color(0xFF0B0A1F),
              image: DecorationImage(
                image: NetworkImage(_brandImage),
                fit: BoxFit.cover,
                alignment: Alignment.bottomCenter,
                onError: _ignoreBrandImageError,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 260,
                  child: ClipRect(child: _TestimonialMarquee(state)),
                ),
                const SizedBox(height: 24),
                const _TrustMarks(),
                const SizedBox(height: 32),
                const Text(
                  '© 2026 AcadLink, Inc. All rights reserved.',
                  style: TextStyle(color: Color(0x80FFFFFF), fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
