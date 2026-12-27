import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_baby_sara/core/app_colors.dart';
import 'package:open_baby_sara/data/models/baby_model.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:open_baby_sara/widgets/custom_text_form_field.dart';

/// Shared building blocks of the history and account pages.

/// A sub page: white app bar with a title, content, optional sticky button.
class AppPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget? bottom;

  const AppPage({
    super.key,
    required this.title,
    required this.children,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.historyBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        foregroundColor: AppColors.ink,
        centerTitle: true,
        title: Text(title, style: AppText.pageTitle(context)),
      ),
      body: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 24.h),
          children: children,
        ),
      ),
      bottomNavigationBar:
          bottom == null
              ? null
              : Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: SafeArea(
                  minimum: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
                  child: bottom!,
                ),
              ),
    );
  }
}

/// The font files are picked per weight, so the weight has to be given to
/// GoogleFonts; `copyWith(fontWeight: …)` alone would keep the thin letters.
abstract final class AppText {
  static TextStyle pageTitle(BuildContext context) => GoogleFonts.baloo2(
    fontSize: 19.sp,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );

  static TextStyle itemTitle(BuildContext context) => GoogleFonts.baloo2(
    fontSize: 16.sp,
    fontWeight: FontWeight.w600,
    color: AppColors.ink,
    height: 1.3,
  );

  static TextStyle body(BuildContext context) => GoogleFonts.baloo2(
    fontSize: 14.sp,
    fontWeight: FontWeight.w500,
    color: AppColors.inkMuted,
    height: 1.35,
  );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? action;

  const SectionTitle(this.text, {super.key, this.action});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4.w, 20.h, 4.w, 8.h),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: AppText.itemTitle(context).copyWith(fontSize: 17.sp),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// White rounded card; [children] are separated by hairlines.
class AppCard extends StatelessWidget {
  final List<Widget> children;

  const AppCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18.r),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                color: AppColors.historyBackground,
              ),
            child,
          ],
        ],
      ),
    );
  }
}

class AppRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool destructive;

  const AppRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.danger : AppColors.ink;
    return ListTile(
      minTileHeight: 54.h,
      contentPadding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 2.h),
      leading:
          leading ??
          (icon == null
              ? null
              : Icon(
                icon,
                size: 22.sp,
                color: destructive ? AppColors.danger : AppColors.accent,
              )),
      title: Text(
        title,
        style: AppText.itemTitle(context).copyWith(color: color),
      ),
      subtitle:
          subtitle == null
              ? null
              : Text(subtitle!, style: AppText.body(context)),
      trailing:
          trailing ??
          (onTap == null || destructive
              ? null
              : const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.inkMuted,
              )),
      onTap: onTap,
    );
  }
}

class PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        minimumSize: Size.fromHeight(50.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16.r),
        ),
      ),
      child:
          loading
              ? SizedBox.square(
                dimension: 22.sp,
                child: const CircularProgressIndicator(strokeWidth: 2.5),
              )
              : Text(
                label,
                style: AppText.itemTitle(
                  context,
                ).copyWith(color: Colors.white, fontSize: 16.sp),
              ),
    );
  }
}

/// Icon, message and at most one thing to do next.
class MessageView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48.sp, color: AppColors.historyPink),
            SizedBox(height: 14.h),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppText.itemTitle(context).copyWith(fontSize: 17.sp),
            ),
            if (body != null) ...[
              SizedBox(height: 6.h),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: AppText.body(context),
              ),
            ],
            if (onAction != null) ...[
              SizedBox(height: 20.h),
              PrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}

class LoadErrorView extends StatelessWidget {
  final VoidCallback onRetry;

  const LoadErrorView({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return MessageView(
      icon: Icons.cloud_off_rounded,
      title: context.tr('load_error'),
      body: context.tr('load_error_body'),
      actionLabel: context.tr('retry'),
      onAction: onRetry,
    );
  }
}

/// Asks before something that cannot be undone. Returns true when confirmed.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
}) async =>
    await _confirm(
      context,
      title: title,
      body: body,
      confirmLabel: confirmLabel,
    ) !=
    null;

/// Like [confirmDestructive], but asks for the password as well and returns it.
Future<String?> confirmWithPassword(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
}) => _confirm(
  context,
  title: title,
  body: body,
  confirmLabel: confirmLabel,
  askPassword: true,
);

Future<String?> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  bool askPassword = false,
}) {
  var password = '';
  final formKey = GlobalKey<FormState>();
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
    ),
    builder:
        (context) => SafeArea(
          minimum: EdgeInsets.fromLTRB(20.w, 24.h, 20.w, 16.h),
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppText.pageTitle(context),
                ),
                SizedBox(height: 8.h),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: AppText.body(context),
                ),
                SizedBox(height: 20.h),
                if (askPassword) ...[
                  Form(
                    key: formKey,
                    child: CustomTextFormField(
                      hintText: context.tr('password'),
                      isPassword: true,
                      onChanged: (value) => password = value,
                      validator:
                          (value) =>
                              value == null || value.isEmpty
                                  ? context.tr('required')
                                  : null,
                    ),
                  ),
                  SizedBox(height: 16.h),
                ],
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.danger,
                    minimumSize: Size.fromHeight(48.h),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16.r),
                    ),
                  ),
                  onPressed: () {
                    if (askPassword && !formKey.currentState!.validate())
                      return;
                    Navigator.pop(context, password);
                  },
                  child: Text(
                    confirmLabel,
                    style: AppText.itemTitle(
                      context,
                    ).copyWith(color: Colors.white),
                  ),
                ),
                SizedBox(height: 4.h),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.fromHeight(48.h),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    context.tr('cancel'),
                    style: AppText.itemTitle(context),
                  ),
                ),
              ],
            ),
          ),
        ),
  );
}

void showAppSnack(
  BuildContext context,
  String message, {
  bool isError = false,
  SnackBarAction? action,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: AppText.itemTitle(context).copyWith(color: Colors.white),
        ),
        backgroundColor: isError ? AppColors.danger : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: action == null ? 3 : 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14.r),
        ),
        action: action,
      ),
    );
}

/// Round baby photo: the one on this phone, else the one in the cloud.
class BabyAvatar extends StatelessWidget {
  final BabyModel? baby;
  final double size;

  /// A photo that was just picked and is not saved yet.
  final File? picked;

  const BabyAvatar({super.key, this.baby, required this.size, this.picked});

  static Future<File?> _localPhoto(String babyID) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'baby_images', '$babyID.jpg'));
    return await file.exists() ? file : null;
  }

  @override
  Widget build(BuildContext context) {
    const placeholder = AssetImage('assets/images/default_baby.png');
    final url = baby?.imageUrl ?? '';
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.vaccineColor,
      ),
      child: FutureBuilder<File?>(
        future:
            picked != null || baby == null
                ? Future.value(picked)
                : _localPhoto(baby!.babyID),
        builder: (context, snapshot) {
          final ImageProvider image =
              snapshot.data != null
                  ? FileImage(snapshot.data!)
                  : url.isNotEmpty
                  ? NetworkImage(url)
                  : placeholder;
          return Image(
            image: image,
            fit: BoxFit.cover,
            errorBuilder:
                (_, _, _) => const Image(image: placeholder, fit: BoxFit.cover),
          );
        },
      ),
    );
  }
}
