import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/app_widgets.dart';
import '../application/auth_controller.dart';
import 'auth_scaffold.dart';
import 'legal_consent.dart';
import 'validators.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  // Ticked by default, as in the previous app; required to sign in.
  bool _acceptedLegal = true;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    if (!_acceptedLegal) {
      setState(() => _error = 'l_Login_legal_required');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(phone: _phone.text, password: _password.text);
      // The router redirects to the right home for the role.
    } on ApiException catch (e) {
      setState(() => _error = _loginError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _loginError(ApiException e) {
    final m = e.message;
    if (m.contains('not found user')) return 'l_User_not_found';
    if (m.contains('not valid password')) return 'l_Incorrect_password';
    if (e.isNetwork) return 'l_Network_error';
    if (e.statusCode == 401) return 'l_Invalid_phone_or_password';
    return m;
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      eyebrow: context.t('l_Welcome_to_TapTamaq'),
      title: context.t('l_Login_title'),
      subtitle: context.t('l_Login_hint'),
      child: Form(
        key: _form,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppTextField(
                      label: context.t('l_Phone'),
                      hint: context.t('l_Phone_mask_placeholder'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [KzPhoneInputFormatter()],
                      autofillHints: const [AutofillHints.telephoneNumber],
                      textInputAction: TextInputAction.next,
                      validator: (v) => phoneValidator(context, v),
                    ),
                    const SizedBox(height: 14),
                    PasswordField(
                      label: context.t('l_Password'),
                      hint: context.t('l_Password_placeholder'),
                      controller: _password,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submit(),
                      validator: (v) => passwordValidator(context, v),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => context.push('/forgot-password'),
                        child: Text(context.t('l_Forgot_password_q')),
                      ),
                    ),
                    if (_error != null) ...[
                      ErrorBanner(_error!),
                      const SizedBox(height: 12),
                    ],
                    PrimaryButton(
                      label: context.t('l_Sign_in'),
                      loading: _loading,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Small consent checkbox under the form (ticked by default).
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: Transform.scale(
                      scale: 0.85,
                      child: Checkbox(
                        value: _acceptedLegal,
                        onChanged: (v) => setState(() {
                          _acceptedLegal = v ?? false;
                          if (_acceptedLegal &&
                              _error == 'l_Login_legal_required') {
                            _error = null;
                          }
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text.rich(
                        TextSpan(children: privacyAndTermsSpans(context)),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppColors.subtle,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.t('l_No_account'),
                    style: const TextStyle(fontSize: 15),
                  ),
                  TextButton(
                    onPressed: () => context.go('/role'),
                    child: Text(context.t('l_Create_account')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
