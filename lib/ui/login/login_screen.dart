import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/themes/theme.dart';
import '../core/widgets/widgets.dart';
import '../main_menu/main_menu_screen.dart';
import 'session.dart';

const demoEmployeeId = 'DEMO001';
const demoDriverName = 'Driver Demo';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.message});

  final String? message;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _employeeId = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  late String? _message = widget.message;

  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _employeeId.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _message = null;
      _fieldErrors = const {};
    });
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await session.login(_employeeId.text, _password.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _fieldErrors = e.fieldErrors;
        _message = e.fieldErrors.isEmpty ? e.message : null;
      });
      _formKey.currentState!.validate();
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const MainMenuScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final canPop = Navigator.of(context).canPop();
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: MooverColors.surface,
        body: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ColoredBox(
                color: MooverColors.navy,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    const Positioned(
                      right: -60,
                      bottom: -30,
                      width: 230,
                      child: MooverMark(opacity: 0.14),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        MooverSpace.xl,
                        MediaQuery.paddingOf(context).top + MooverSpace.screen,
                        MooverSpace.xl,
                        64,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SizedBox.square(
                                dimension: 48,
                                child: canPop
                                    ? IconButton(
                                        tooltip: 'Kembali',
                                        onPressed: () =>
                                            Navigator.of(context).maybePop(),
                                        style: IconButton.styleFrom(
                                          backgroundColor: const Color(
                                            0x1FFFFFFF,
                                          ),
                                          foregroundColor: MooverColors.surface,
                                          shape: const RoundedRectangleBorder(
                                            borderRadius: BorderRadius.all(
                                              Radius.circular(
                                                MooverRadius.input,
                                              ),
                                            ),
                                          ),
                                        ),
                                        icon: const Icon(
                                          LucideIcons.chevronLeft,
                                        ),
                                      )
                                    : null,
                              ),
                              Expanded(
                                child: Image.asset(
                                  'assets/brand/moover-logo-reverse.png',
                                  height: 24,
                                  semanticLabel: 'Moover',
                                ),
                              ),
                              const SizedBox.square(dimension: 48),
                            ],
                          ),
                          const SizedBox(height: 28),
                          Semantics(
                            header: true,
                            child: Text(
                              'Selamat datang kembali',
                              style: textTheme.headlineMedium?.copyWith(
                                fontSize: 28,
                                height: 1.15,
                                letterSpacing: -0.56,
                                fontWeight: FontWeight.w800,
                                color: MooverColors.surface,
                              ),
                            ),
                          ),
                          const SizedBox(height: MooverSpace.sm),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(
                              'Masuk dengan akun pegawai untuk melihat '
                              'jadwal hari ini.',
                              style: textTheme.bodyLarge?.copyWith(
                                fontSize: 15,
                                height: 1.5,
                                color: MooverColors.sky,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -36),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(
                        horizontal: MooverSpace.lg,
                      ),
                      padding: const EdgeInsets.fromLTRB(18, 26, 18, 20),
                      decoration: BoxDecoration(
                        color: MooverColors.surface,
                        borderRadius: BorderRadius.circular(MooverRadius.lg),
                        boxShadow: [
                          BoxShadow(
                            color: MooverColors.navy.withValues(alpha: 0.12),
                            blurRadius: 40,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: _form(textTheme),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        MooverSpace.xl,
                        MooverSpace.screen,
                        MooverSpace.xl,
                        MooverSpace.md,
                      ),
                      child: Text(
                        'Akun dibuat oleh admin.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(
                          color: MooverColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: MooverColors.surface,
            border: Border(top: BorderSide(color: MooverColors.hairline)),
          ),
          child: SafeArea(
            minimum: const EdgeInsets.only(bottom: MooverSpace.screen),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                MooverSpace.screen,
                MooverSpace.md,
                MooverSpace.screen,
                0,
              ),
              child: PrimaryButton(
                label: 'Login',
                onPressed: _submit,
                busy: _busy,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form(TextTheme textTheme) {
    Widget field(String label, Widget input) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(
            label,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: MooverColors.text,
            ),
          ),
          input,
        ],
      ),
    );
    final errorStyle = textTheme.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: StatusTone.err.foreground,
    );

    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: MooverSpace.lg,
          children: [
            field(
              'Personal Number (PN)',
              TextFormField(
                controller: _employeeId,
                enabled: !_busy,
                decoration: InputDecoration(
                  hintText: 'PN dari perusahaan Anda',
                  prefixIcon: const Icon(LucideIcons.idCard),
                  errorStyle: errorStyle,
                ),
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.username],
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Personal Number (PN) wajib diisi.'
                    : _fieldErrors['employee_id'],
              ),
            ),
            field(
              'Kata sandi',
              TextFormField(
                controller: _password,
                enabled: !_busy,
                decoration: InputDecoration(
                  hintText: 'Kata sandi Anda',
                  prefixIcon: const Icon(LucideIcons.lock),
                  errorStyle: errorStyle,
                  suffixIcon: IconButton(
                    tooltip: _obscure
                        ? 'Tampilkan kata sandi'
                        : 'Sembunyikan kata sandi',
                    icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                obscureText: _obscure,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => _submit(),
                validator: (v) => (v == null || v.isEmpty)
                    ? 'Kata sandi wajib diisi.'
                    : _fieldErrors['password'],
              ),
            ),
            if (_message != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _message!,
                  style: errorStyle?.copyWith(fontSize: 14),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
