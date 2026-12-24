import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:open_baby_sara/app/routes/app_router.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/blocs/baby/baby_bloc.dart';
import 'package:open_baby_sara/blocs/caregiver/caregiver_bloc.dart';
import 'package:open_baby_sara/core/app_colors.dart';
import 'package:open_baby_sara/data/models/baby_model.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/services/notification_service.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:share_plus/share_plus.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  List<BabyModel> _babies = [];
  List<InviteModel> _caregivers = [];
  String _name = '';
  String _email = '';

  @override
  void initState() {
    super.initState();
    final babyState = context.read<BabyBloc>().state;
    if (babyState is BabyLoaded) _babies = babyState.babies;
    _readUser(context.read<AuthBloc>().state);
    context.read<BabyBloc>().add(LoadBabies());
    context.read<CaregiverBloc>().add(GetCaregivers());
  }

  void _readUser(AuthState state) {
    if (state is! Authenticated) return;
    _name = state.userModel.firstName;
    _email = state.userModel.email;
  }

  Future<void> _signOut() async {
    final confirmed = await confirmDestructive(
      context,
      title: context.tr('log_out_question'),
      body: context.tr('log_out_body'),
      confirmLabel: context.tr('log_out'),
    );
    if (confirmed && mounted) context.read<AuthBloc>().add(SignOut());
  }

  void _share() {
    SharePlus.instance.share(
      ShareParams(
        text:
            '${context.tr('share_message')}\n\n'
            'iPhone: https://apps.apple.com/app/id6746516938\n'
            'Android: https://play.google.com/store/apps/details?id=com.suleymansurucu.sarababy',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toLanguageTag();
    return MultiBlocListener(
      listeners: [
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) => setState(() => _readUser(state)),
        ),
        BlocListener<BabyBloc, BabyState>(
          listener: (context, state) {
            if (state is BabyLoaded) setState(() => _babies = state.babies);
          },
        ),
        BlocListener<CaregiverBloc, CaregiverState>(
          listener: (context, state) {
            if (state is GetCaregiverList) {
              setState(() => _caregivers = state.caregiverList);
            }
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ListView(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 28.h),
          children: [
            _ProfileCard(name: _name, email: _email),

            SectionTitle(
              context.tr('baby_info'),
              action: _AddButton(
                label: context.tr('add_baby'),
                onPressed:
                    () => Navigator.pushNamed(context, AppRoutes.addBaby),
              ),
            ),
            if (_babies.isNotEmpty)
              AppCard(
                children: [
                  for (final baby in _babies)
                    AppRow(
                      leading: BabyAvatar(
                        // A new key reloads the photo after it was changed.
                        key: UniqueKey(),
                        baby: baby,
                        size: 42.sp,
                      ),
                      title: baby.firstName,
                      subtitle: DateFormat.yMMMMd(locale).format(baby.dateTime),
                      onTap:
                          () => Navigator.pushNamed(
                            context,
                            AppRoutes.editBaby,
                            arguments: baby.babyID,
                          ),
                    ),
                ],
              ),

            SectionTitle(
              context.tr('caregivers'),
              action: _AddButton(
                label: context.tr('add_caregiver'),
                onPressed:
                    () => Navigator.pushNamed(context, AppRoutes.addCaregiver),
              ),
            ),
            AppCard(
              children: [
                if (_caregivers.isEmpty)
                  AppRow(
                    icon: Icons.group_outlined,
                    title: context.tr('you_have_not_added_any_caregivers_yet'),
                    onTap:
                        () => Navigator.pushNamed(
                          context,
                          AppRoutes.addCaregiver,
                        ),
                  ),
                for (final c in _caregivers)
                  AppRow(
                    icon: Icons.person_outline_rounded,
                    title: c.firstName,
                    subtitle:
                        '${c.receiverEmail}\n${context.tr(c.status == 'active' ? 'caregiver_active' : 'caregiver_pending')}',
                    onTap:
                        () => Navigator.pushNamed(
                          context,
                          AppRoutes.caregiverEdit,
                          arguments: {
                            'caregiverID': c.caregiverID,
                            'caregiverName': c.firstName,
                          },
                        ),
                  ),
              ],
            ),

            SectionTitle(context.tr('notif_settings_title')),
            const _NotificationSwitches(),

            SectionTitle(context.tr('settings')),
            AppCard(
              children: [
                AppRow(
                  icon: Icons.language_rounded,
                  title: context.tr('language_settings'),
                  onTap:
                      () => Navigator.pushNamed(
                        context,
                        AppRoutes.languageSettings,
                      ),
                ),
                AppRow(
                  icon: Icons.manage_accounts_outlined,
                  title: context.tr('my_account'),
                  onTap:
                      () => Navigator.pushNamed(context, AppRoutes.myAccount),
                ),
              ],
            ),

            SectionTitle(context.tr('share_and_more')),
            AppCard(
              children: [
                AppRow(
                  icon: Icons.ios_share_rounded,
                  title: context.tr('share_sara_baby_with_your_friends'),
                  onTap: _share,
                ),
                AppRow(
                  icon: Icons.star_outline_rounded,
                  title: context.tr('rate_sara_baby_on_the_app_store'),
                  // Unlike the in-app prompt this always opens something.
                  onTap:
                      () => InAppReview.instance.openStoreListing(
                        appStoreId: '6746516938',
                      ),
                ),
              ],
            ),

            SizedBox(height: 20.h),
            AppCard(
              children: [
                AppRow(
                  icon: Icons.logout_rounded,
                  title: context.tr('log_out'),
                  destructive: true,
                  onTap: _signOut,
                ),
              ],
            ),
            SizedBox(height: 16.h),
            Text(
              '© ${DateTime.now().year} Sara Baby',
              textAlign: TextAlign.center,
              style: AppText.body(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  final String name;
  final String email;

  const _ProfileCard({required this.name, required this.email});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.pumpColor, AppColors.growthColor],
        ),
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 26.sp,
            backgroundColor: Colors.white,
            child: Text(
              name.isEmpty ? '♡' : name.characters.first.toUpperCase(),
              style: AppText.pageTitle(
                context,
              ).copyWith(color: AppColors.accent, fontSize: 22.sp),
            ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.tr('welcome')}$name',
                  style: AppText.pageTitle(context),
                ),
                if (email.isNotEmpty)
                  Text(
                    email,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(context).copyWith(color: AppColors.ink),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _AddButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(foregroundColor: AppColors.accent),
      icon: Icon(Icons.add_rounded, size: 20.sp),
      label: Text(
        label,
        style: AppText.itemTitle(
          context,
        ).copyWith(fontSize: 14.sp, color: AppColors.accent),
      ),
    );
  }
}

class _NotificationSwitches extends StatefulWidget {
  const _NotificationSwitches();

  @override
  State<_NotificationSwitches> createState() => _NotificationSwitchesState();
}

class _NotificationSwitchesState extends State<_NotificationSwitches> {
  NotificationSettings? _settings;

  @override
  void initState() {
    super.initState();
    NotificationService.instance.loadSettings().then((settings) {
      if (mounted) setState(() => _settings = settings);
    });
  }

  Future<void> _save(NotificationSettings settings) async {
    final service = NotificationService.instance;
    setState(() => _settings = settings);
    await service.saveSettings(settings);
    if (!settings.feedRemindersEnabled) await service.cancelFeedReminder();
    if (!settings.sleepRemindersEnabled) await service.cancelSleepReminder();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings ?? const NotificationSettings();
    return AppCard(
      children: [
        _Switch(
          titleKey: 'notif_feed_reminders',
          value: settings.feedRemindersEnabled,
          onChanged: (v) => _save(settings.copyWith(feedRemindersEnabled: v)),
        ),
        _Switch(
          titleKey: 'notif_sleep_reminders',
          value: settings.sleepRemindersEnabled,
          onChanged: (v) => _save(settings.copyWith(sleepRemindersEnabled: v)),
        ),
      ],
    );
  }
}

class _Switch extends StatelessWidget {
  final String titleKey;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _Switch({
    required this.titleKey,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 2.h),
      activeTrackColor: AppColors.accent,
      title: Text(context.tr(titleKey), style: AppText.itemTitle(context)),
      subtitle: Text(
        context.tr('${titleKey}_desc'),
        style: AppText.body(context),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}
