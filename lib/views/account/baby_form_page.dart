import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:gender_picker/source/enums.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/blocs/baby/baby_bloc.dart';
import 'package:open_baby_sara/core/app_colors.dart';
import 'package:open_baby_sara/data/models/baby_model.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:open_baby_sara/widgets/custom_gender_selector.dart';
import 'package:open_baby_sara/widgets/custom_text_form_field.dart';

/// Adds a baby, or edits [baby] when given.
class BabyFormPage extends StatefulWidget {
  final BabyModel? baby;

  const BabyFormPage({super.key, this.baby});

  @override
  State<BabyFormPage> createState() => _BabyFormPageState();
}

class _BabyFormPageState extends State<BabyFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.baby?.firstName);
  late DateTime? _birthDate = widget.baby?.dateTime;
  late Gender? _gender = switch (widget.baby?.gender) {
    'Male' => Gender.Male,
    'Female' => Gender.Female,
    'Other' || 'Others' => Gender.Others,
    _ => null,
  };
  late TimeOfDay _nightStart = _parseTime('from') ?? _defaultStart;
  late TimeOfDay _nightEnd = _parseTime('to') ?? _defaultEnd;
  File? _photo;
  bool _busy = false;
  bool _showDateError = false;

  static const _defaultStart = TimeOfDay(hour: 20, minute: 0);
  static const _defaultEnd = TimeOfDay(hour: 7, minute: 0);

  TimeOfDay? _parseTime(String key) {
    final parts = widget.baby?.nighttimeHours?[key]?.toString().split(':');
    if (parts == null || parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    return hour == null || minute == null
        ? null
        : TimeOfDay(hour: hour, minute: minute);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      imageQuality: 85,
    );
    if (picked != null && mounted) setState(() => _photo = File(picked.path));
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    var first = DateTime(now.year - 6);
    final current = _birthDate;
    if (current != null && current.isBefore(first)) first = current;
    var last = DateTime(now.year, now.month + 10, now.day); // Due dates.
    if (current != null && current.isAfter(last)) last = current;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: first,
      lastDate: last,
      helpText: context.tr('birthdate_or_due_date'),
    );
    if (picked != null && mounted) {
      setState(() {
        _birthDate = picked;
        _showDateError = false;
      });
    }
  }

  Future<void> _pickNight({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _nightStart : _nightEnd,
    );
    if (picked != null && mounted) {
      setState(() => start ? _nightStart = picked : _nightEnd = picked);
    }
  }

  void _save() {
    setState(() => _showDateError = _birthDate == null);
    final valid = _formKey.currentState!.validate();
    if (!valid || _birthDate == null) return;

    final name = _name.text.trim();
    final gender = _gender?.name ?? '';
    final night = {'from': _format(_nightStart), 'to': _format(_nightEnd)};
    final bloc = context.read<BabyBloc>();
    final baby = widget.baby;

    setState(() => _busy = true);
    if (baby == null) {
      bloc.add(
        AddBaby(
          firstName: name,
          gender: gender,
          dateTime: _birthDate!,
          nighttimeHours: night,
          file: _photo,
        ),
      );
    } else {
      bloc.add(
        UpdatedBaby(
          babyID: baby.babyID,
          updatedFields: {
            if (name != baby.firstName) 'firstName': name,
            if (_gender != null && gender != baby.gender) 'gender': gender,
            if (_birthDate != baby.dateTime) 'dateTime': _birthDate,
            'nighttimeHours': night,
          },
          photo: _photo,
        ),
      );
    }
  }

  static String _format(TimeOfDay t) =>
      '${t.hour}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _delete() async {
    final confirmed = await confirmDestructive(
      context,
      title: context.tr(
        'delete_baby_question',
        namedArgs: {'name': widget.baby!.firstName},
      ),
      body: context.tr('delete_baby_body'),
      confirmLabel: context.tr('yes_delete'),
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = _deleting = true);
    context.read<BabyBloc>().add(DeletedBaby(babyID: widget.baby!.babyID));
  }

  /// Invited caregivers may only remove a baby they added themselves.
  bool get _mayDelete {
    final auth = context.read<AuthBloc>().state;
    if (auth is! Authenticated) return false;
    final me = auth.userModel;
    return !me.isInvited || widget.baby?.userID == me.userID;
  }

  bool _deleting = false;

  void _onState(BuildContext context, BabyState state) {
    if (!_busy) return;
    if (state is BabyFailure) {
      showAppSnack(
        context,
        context.tr(_deleting ? 'delete_failed' : 'save_failed'),
        isError: true,
      );
      setState(() => _busy = _deleting = false);
    } else if (state is AddedBaby ||
        state is BabyUpdated ||
        state is BabyDeleted) {
      _busy = false;
      showAppSnack(
        context,
        context.tr(state is BabyDeleted ? 'baby_deleted' : 'changes_saved'),
      );
      Navigator.pop(context);
    } else {
      return;
    }
    // The pages behind this one show the list again.
    context.read<BabyBloc>().add(LoadBabies());
  }

  @override
  Widget build(BuildContext context) {
    final baby = widget.baby;
    final locale = context.locale.toLanguageTag();
    return BlocListener<BabyBloc, BabyState>(
      listener: _onState,
      child: AppPage(
        title: context.tr(baby == null ? 'add_baby' : 'edit_baby_details'),
        bottom: PrimaryButton(
          label: context.tr('save'),
          loading: _busy,
          onPressed: _save,
        ),
        children: [
          Center(
            child: Semantics(
              button: true,
              label: context.tr('tap_to_upload_your_baby_photo'),
              excludeSemantics: true,
              child: GestureDetector(
                onTap: _pickPhoto,
                child: Stack(
                  children: [
                    BabyAvatar(
                      key: ValueKey(_photo?.path),
                      baby: baby,
                      picked: _photo,
                      size: 104.sp,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 17.sp,
                        backgroundColor: AppColors.accent,
                        child: Icon(
                          Icons.photo_camera_rounded,
                          size: 17.sp,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SectionTitle(context.tr('baby_first_name')),
          Form(
            key: _formKey,
            child: CustomTextFormField(
              controller: _name,
              hintText: context.tr('baby_first_name'),
              validator:
                  (value) =>
                      value == null || value.trim().isEmpty
                          ? context.tr('required')
                          : null,
            ),
          ),
          SizedBox(height: 16.h),
          AppCard(
            children: [
              AppRow(
                icon: Icons.cake_outlined,
                title: context.tr('birthdate_or_due_date'),
                subtitle:
                    _birthDate != null
                        ? DateFormat.yMMMMd(locale).format(_birthDate!)
                        : _showDateError
                        ? '⚠ ${context.tr('required')}'
                        : context.tr('select_your_birthdate'),
                onTap: _pickBirthDate,
              ),
              AppRow(
                icon: Icons.bedtime_outlined,
                title: context.tr('night_starts'),
                trailing: Text(
                  _nightStart.format(context),
                  style: AppText.itemTitle(context),
                ),
                onTap: () => _pickNight(start: true),
              ),
              AppRow(
                icon: Icons.wb_sunny_outlined,
                title: context.tr('night_ends'),
                trailing: Text(
                  _nightEnd.format(context),
                  style: AppText.itemTitle(context),
                ),
                onTap: () => _pickNight(start: false),
              ),
            ],
          ),
          SectionTitle(context.tr('gender')),
          GenderSelector(
            selectedGender: _gender,
            onGenderSelected: (gender) => setState(() => _gender = gender),
          ),
          if (baby != null && _mayDelete) ...[
            SizedBox(height: 28.h),
            AppCard(
              children: [
                AppRow(
                  icon: Icons.delete_outline_rounded,
                  title: context.tr('delete_baby'),
                  destructive: true,
                  onTap: _busy ? null : _delete,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
