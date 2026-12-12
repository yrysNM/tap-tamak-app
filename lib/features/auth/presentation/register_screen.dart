import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/phone.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../legal/legal_screen.dart';
import '../application/auth_controller.dart';
import '../data/auth_models.dart';
import 'auth_scaffold.dart';
import 'legal_consent.dart';
import 'validators.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.role});
  final UserRole role;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _acceptedLegal = false;
  bool _acceptedOffer = false;
  bool _loading = false;
  String? _error;

  bool get _isCook => widget.role == UserRole.cook;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final valid = _form.currentState!.validate();
    if (!_acceptedLegal) {
      setState(() => _error = 'l_Login_legal_required');
      return;
    }
    if (!_acceptedOffer) {
      setState(() => _error = 'l_Offer_agreement_required');
      return;
    }
    if (!valid) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .registerAndLogin(
            firstName: _name.text,
            phone: _phone.text,
            password: _password.text,
            role: widget.role,
          );
    } on ApiException catch (e) {
      setState(() => _error = e.isNetwork ? 'l_Network_error' : e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      showBack: true,
      eyebrow: context.t('l_Home_food_near_you'),
      title: context.t(_isCook ? 'l_Register_as_cook' : 'l_Register_as_client'),
      subtitle: context.t('l_Register_hint'),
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
                    _RoleChip(isCook: _isCook),
                    const SizedBox(height: 16),
                    AppTextField(
                      label: context.t('l_Name'),
                      hint: context.t('l_Name_placeholder'),
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.givenName],
                      validator: (v) => requiredValidator(context, v),
                    ),
                    const SizedBox(height: 14),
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
                      hint: context.t('l_Password_min_placeholder'),
                      controller: _password,
                      isNew: true,
                      textInputAction: TextInputAction.done,
                      validator: (v) => passwordValidator(context, v),
                    ),
                    const SizedBox(height: 10),
                    ConsentCheckbox(
                      value: _acceptedLegal,
                      onChanged: (v) => setState(() => _acceptedLegal = v),
                      spans: privacyAndTermsSpans(context),
                    ),
                    ConsentCheckbox(
                      value: _acceptedOffer,
                      onChanged: (v) => setState(() => _acceptedOffer = v),
                      spans: [
                        TextSpan(text: context.t('l_Offer_agreement_prefix')),
                        legalLink(
                          context,
                          context.t('l_Offer_agreement_link'),
                          _isCook ? LegalDoc.offerCook : LegalDoc.offerClient,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_error != null) ...[
                      ErrorBanner(_error!),
                      const SizedBox(height: 12),
                    ],
                    PrimaryButton(
                      label: context.t('l_Create_account'),
                      loading: _loading,
                      onPressed: _submit,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    context.t('l_Already_have_account'),
                    style: const TextStyle(fontSize: 15),
                  ),
                  TextButton(
                    onPressed: () => context.go('/login'),
                    child: Text(context.t('l_Sign_in')),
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

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.isCook});
  final bool isCook;

  @override
  Widget build(BuildContext context) {
    final color = isCook ? AppColors.section : AppColors.primaryText;
    return Container(
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            isCook ? Icons.soup_kitchen_rounded : Icons.restaurant_menu_rounded,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.t(isCook ? 'l_Cook' : 'l_Client'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/role'),
            child: Text(context.t('l_Change_role')),
          ),
        ],
      ),
    );
  }
}
