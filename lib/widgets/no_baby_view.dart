import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:open_baby_sara/app/routes/app_router.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';

class NoBabyView extends StatelessWidget {
  const NoBabyView({super.key});

  @override
  Widget build(BuildContext context) {
    return MessageView(
      icon: Icons.child_care_rounded,
      title: context.tr('no_baby_title'),
      body: context.tr('no_baby_body'),
      actionLabel: context.tr('add_baby'),
      onAction: () => Navigator.pushNamed(context, AppRoutes.addBaby),
    );
  }
}
