import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/breasfeed_left_side_timer/breasfeed_left_side_timer_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/breastfeed_right_side_timer/breastfeed_right_side_timer_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/pump_left_side_timer/pump_left_side_timer_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/pump_right_side_timer/pump_right_side_timer_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/pump_total_timer/pump_total_timer_bloc.dart';
import 'package:open_baby_sara/blocs/all_timer/sleep_timer/sleep_timer_bloc.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/repositories/in_memory_timer_repository.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_baby_firsts_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_diaper_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_doctor_visit_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_feed_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_fever_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_growth_development_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_medical_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_pump_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_sleep_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_teething_tracker_bottom_sheet.dart';
import 'package:open_baby_sara/widgets/bottom_sheets/custom_vaccination_tracker_bottom_sheet.dart';

/// Opens the tracker sheet of a saved record.
Future<void> showEditActivitySheet(BuildContext context, ActivityModel a) {
  final id = a.babyID;
  final by = a.createdBy;
  final sheet = switch (ActivityType.values.byName(a.activityType)) {
    ActivityType.breastFeed ||
    ActivityType.bottleFeed ||
    ActivityType.solids => CustomFeedTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.pumpTotal ||
    ActivityType.pumpLeftRight => CustomPumpTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.diaper => CustomDiaperTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.sleep => CustomSleepTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.growth => CustomGrowthDevelopmentTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.babyFirsts => CustomBabyFirstsTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.teething => CustomTeethingTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.medication => CustomMedicalTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.fever => CustomFeverTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.vaccination => CustomVaccinationTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
    ActivityType.doctorVisit => CustomDoctorVisitTrackerBottomSheet(
      babyID: id,
      firstName: by,
      isEdit: true,
      existingActivity: a,
    ),
  };

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    // Timers of their own, so a sleep or feeding that is being timed right
    // now keeps running while an old record is edited.
    builder:
        (_) => MultiBlocProvider(
          providers: [
            BlocProvider(
              create:
                  (_) => SleepTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
            BlocProvider(
              create:
                  (_) => BreasfeedLeftSideTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
            BlocProvider(
              create:
                  (_) => BreastfeedRightSideTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
            BlocProvider(
              create:
                  (_) => PumpTotalTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
            BlocProvider(
              create:
                  (_) => PumpLeftSideTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
            BlocProvider(
              create:
                  (_) => PumpRightSideTimerBloc(
                    timerRepository: InMemoryTimerRepository(),
                  ),
            ),
          ],
          child: sheet,
        ),
  );
}
