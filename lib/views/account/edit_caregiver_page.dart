import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_baby_sara/blocs/caregiver/caregiver_bloc.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';

class EditCaregiverPage extends StatelessWidget {
  final String caregiverID;
  final String caregiverName;

  const EditCaregiverPage({
    super.key,
    required this.caregiverID,
    required this.caregiverName,
  });

  Future<void> _remove(BuildContext context) async {
    final confirmed = await confirmDestructive(
      context,
      title: context.tr(
        'remove_caregiver_question',
        namedArgs: {'name': caregiverName},
      ),
      body: context.tr('edit_caregiver_page_info'),
      confirmLabel: context.tr('yes_delete'),
    );
    if (confirmed && context.mounted) {
      context.read<CaregiverBloc>().add(
        DeleteCaregiver(caregiverID: caregiverID),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<CaregiverBloc, CaregiverState>(
      listener: (context, state) {
        if (state is CaregiverDeleted) {
          showAppSnack(context, context.tr('caregiver_removed'));
          context.read<CaregiverBloc>().add(GetCaregivers());
          Navigator.pop(context);
        } else if (state is CaregiverError) {
          showAppSnack(context, context.tr('save_failed'), isError: true);
        }
      },
      child: AppPage(
        title: context.tr('edit_caregiver_details'),
        children: [
          AppCard(
            children: [
              AppRow(
                icon: Icons.person_outline_rounded,
                title: caregiverName,
                subtitle: context.tr('caregiver'),
              ),
              AppRow(
                icon: Icons.person_remove_outlined,
                title: context.tr('delete'),
                destructive: true,
                onTap: () => _remove(context),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          Text(
            context.tr('edit_caregiver_page_info'),
            style: AppText.body(context),
          ),
        ],
      ),
    );
  }
}
