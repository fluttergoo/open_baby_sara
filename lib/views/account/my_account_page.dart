import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/app/routes/app_router.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class MyAccountPage extends StatelessWidget {
  const MyAccountPage({super.key});

  static const _supportEmail = 'support@sarababy.app';

  Future<void> _deleteAccount(BuildContext context) async {
    final confirmed = await confirmDestructive(
      context,
      title: context.tr('delete_account_question'),
      body: context.tr('delete_account_body'),
      confirmLabel: context.tr('yes_delete'),
    );
    if (confirmed && context.mounted) {
      context.read<AuthBloc>().add(DeleteUser());
    }
  }

  @override
  Widget build(BuildContext context) {
    // People who sign in with Google have no password here.
    final hasPassword =
        FirebaseAuth.instance.currentUser?.providerData.any(
          (p) => p.providerId == 'password',
        ) ??
        false;

    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (_, _) => ModalRoute.of(context)?.isCurrent ?? false,
      listener: (context, state) {
        if (state is UserDeleted) {
          Navigator.popUntil(context, (route) => route.isFirst);
        } else if (state is AuthFailure) {
          showAppSnack(context, state.message, isError: true);
        }
      },
      child: AppPage(
        title: context.tr('my_account'),
        children: [
          AppCard(
            children: [
              if (hasPassword)
                AppRow(
                  icon: Icons.lock_outline_rounded,
                  title: context.tr('change_password'),
                  onTap:
                      () => Navigator.pushNamed(
                        context,
                        AppRoutes.changePassword,
                      ),
                ),
              AppRow(
                icon: Icons.help_outline_rounded,
                title: context.tr('faq_title'),
                onTap: () => Navigator.pushNamed(context, AppRoutes.faq),
              ),
              AppRow(
                icon: Icons.mail_outline_rounded,
                title: context.tr('contact_us'),
                subtitle: _supportEmail,
                onTap: () => launchUrl(Uri.parse('mailto:$_supportEmail')),
              ),
              AppRow(
                icon: Icons.gavel_rounded,
                title: context.tr('legal_title'),
                onTap: () => Navigator.pushNamed(context, AppRoutes.legalPage),
              ),
              AppRow(
                icon: Icons.info_outline_rounded,
                title: context.tr('version'),
                trailing: FutureBuilder(
                  future: PackageInfo.fromPlatform(),
                  builder:
                      (context, snapshot) => Text(
                        snapshot.data?.version ?? '',
                        style: AppText.body(context),
                      ),
                ),
              ),
            ],
          ),
          SizedBox(height: 20.h),
          AppCard(
            children: [
              AppRow(
                icon: Icons.delete_outline_rounded,
                title: context.tr('delete_account'),
                destructive: true,
                onTap: () => _deleteAccount(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
