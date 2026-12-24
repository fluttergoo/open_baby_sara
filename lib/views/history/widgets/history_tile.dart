import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:open_baby_sara/core/app_colors.dart';
import 'package:open_baby_sara/core/constant/activity_constants.dart';
import 'package:open_baby_sara/core/utils/activity_summary.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';

Color activityColor(String activityType) => switch (activityType) {
  'breastFeed' || 'bottleFeed' || 'solids' => AppColors.feedColor,
  'pumpTotal' || 'pumpLeftRight' => AppColors.pumpColor,
  'sleep' => AppColors.sleepColor,
  'diaper' => AppColors.diaperColor,
  'growth' => AppColors.growthColor,
  'babyFirsts' => AppColors.babyFirstsColor,
  'teething' => AppColors.teethingColor,
  'medication' => AppColors.medicalColor,
  'fever' => AppColors.feverTrackerColor,
  'vaccination' => AppColors.vaccineColor,
  'doctorVisit' => AppColors.doctorVisitColor,
  _ => AppColors.historyChipBg,
};

/// One record. Tap to edit, swipe or use the menu to delete.
class HistoryTile extends StatelessWidget {
  final ActivityModel activity;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const HistoryTile({
    super.key,
    required this.activity,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final summary = summarizeActivity(context, activity);
    final icon = activityIconMap[activity.activityType];

    return Slidable(
      groupTag: 'history',
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.28,
        children: [
          SlidableAction(
            onPressed: (_) => onDelete(),
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline_rounded,
            label: context.tr('delete'),
          ),
        ],
      ),
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12.w, 10.h, 0, 10.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42.sp,
                height: 42.sp,
                padding: EdgeInsets.all(6.sp),
                decoration: BoxDecoration(
                  color: activityColor(activity.activityType),
                  borderRadius: BorderRadius.circular(13.r),
                ),
                child:
                    icon == null
                        ? null
                        : Image.asset(
                          'assets/icons/$icon.png',
                          excludeFromSemantics: true,
                        ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(summary.title, style: AppText.itemTitle(context)),
                    Text(
                      summary.time,
                      style: AppText.itemTitle(context).copyWith(
                        fontSize: 14.sp,
                        color: AppColors.accent,
                      ),
                    ),
                    for (final line in summary.details)
                      Text(
                        line,
                        style: AppText.body(
                          context,
                        ).copyWith(color: AppColors.ink),
                      ),
                    if (summary.notes.isNotEmpty)
                      Text(
                        '“${summary.notes}”',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(
                          context,
                        ).copyWith(fontStyle: FontStyle.italic),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<VoidCallback>(
                icon: const Icon(
                  Icons.more_vert_rounded,
                  color: AppColors.inkMuted,
                ),
                onSelected: (action) => action(),
                itemBuilder:
                    (context) => [
                      PopupMenuItem(
                        value: onEdit,
                        child: Text(
                          context.tr('edit'),
                          style: AppText.itemTitle(context),
                        ),
                      ),
                      PopupMenuItem(
                        value: onDelete,
                        child: Text(
                          context.tr('delete'),
                          style: AppText.itemTitle(
                            context,
                          ).copyWith(color: AppColors.danger),
                        ),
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
