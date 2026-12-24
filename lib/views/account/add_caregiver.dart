import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/blocs/caregiver/caregiver_bloc.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:open_baby_sara/widgets/custom_text_form_field.dart';

class AddCaregiver extends StatefulWidget {
  const AddCaregiver({super.key});

  @override
  State<AddCaregiver> createState() => _AddCaregiverState();
}

class _AddCaregiverState extends State<AddCaregiver> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    context.read<CaregiverBloc>().add(
      CreateCaregiver(firstName: _name.text, email: _email.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CaregiverBloc, CaregiverState>(
      listener: (context, state) {
        if (state is CaregiverAdded) {
          showAppSnack(context, context.tr('caregiver_invited'));
          context.read<CaregiverBloc>().add(GetCaregivers());
          Navigator.pop(context);
        } else if (state is CaregiverError) {
          showAppSnack(context, context.tr('save_failed'), isError: true);
        }
      },
      builder:
          (context, state) => AppPage(
            title: context.tr('add_caregiver'),
            bottom: PrimaryButton(
              label: context.tr('save'),
              loading: state is CaregiverLoading,
              onPressed: _save,
            ),
            children: [
              Text(
                context.tr('add_caregiver_page_body_info'),
                style: AppText.body(context),
              ),
              SizedBox(height: 16.h),
              Form(
                key: _formKey,
                child: Column(
                  children: [
                    CustomTextFormField(
                      controller: _name,
                      hintText: context.tr('first_name'),
                      validator:
                          (value) =>
                              value == null || value.trim().isEmpty
                                  ? context.tr('required')
                                  : null,
                    ),
                    SizedBox(height: 12.h),
                    CustomTextFormField(
                      controller: _email,
                      hintText: 'Email',
                      keyboardType: TextInputType.emailAddress,
                      validator:
                          (value) =>
                              RegExp(
                                    r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                  ).hasMatch(value?.trim() ?? '')
                                  ? null
                                  : context.tr('invalid_email'),
                    ),
                  ],
                ),
              ),
            ],
          ),
    );
  }
}
