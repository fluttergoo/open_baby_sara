import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:open_baby_sara/widgets/custom_text_form_field.dart';

class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    context.read<AuthBloc>().add(ChangePassword(password: _password.text));
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is PasswordChanged) {
          showAppSnack(context, context.tr('changes_saved'));
          Navigator.pop(context);
        } else if (state is AuthFailure) {
          showAppSnack(context, state.message, isError: true);
        }
      },
      builder:
          (context, state) => AppPage(
            title: context.tr('change_password'),
            bottom: PrimaryButton(
              label: context.tr('save'),
              loading: state is AuthLoading,
              onPressed: _save,
            ),
            children: [
              Text(
                context.tr('change_password_description'),
                style: AppText.body(context),
              ),
              SizedBox(height: 16.h),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    CustomTextFormField(
                      hintText: context.tr('password'),
                      controller: _password,
                      isPassword: true,
                      validator:
                          (value) =>
                              value != null && value.length > 5
                                  ? null
                                  : context.tr('min_6_characters'),
                    ),
                    SizedBox(height: 12.h),
                    CustomTextFormField(
                      hintText: context.tr('confirm_password'),
                      controller: _confirmation,
                      isPassword: true,
                      validator:
                          (value) =>
                              value == _password.text
                                  ? null
                                  : context.tr('passwords_do_not_match'),
                    ),
                  ],
                ),
              ),
            ],
          ),
    );
  }
}
