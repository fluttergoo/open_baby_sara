import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:open_baby_sara/blocs/activity/activity_bloc.dart';
import 'package:open_baby_sara/blocs/baby/baby_bloc.dart';
import 'package:open_baby_sara/blocs/bottom_nav/bottom_nav_bloc.dart';
import 'package:open_baby_sara/blocs/history/history_cubit.dart';
import 'package:open_baby_sara/core/app_colors.dart';
import 'package:open_baby_sara/core/utils/activity_summary.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/models/baby_model.dart';
import 'package:open_baby_sara/data/repositories/activity_reposityory.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/views/history/widgets/history_tile.dart';
import 'package:open_baby_sara/widgets/app_ui.dart';
import 'package:open_baby_sara/widgets/baby_profile_header.dart';
import 'package:open_baby_sara/widgets/edit_activity_sheet.dart';
import 'package:open_baby_sara/widgets/no_baby_view.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HistoryCubit(getIt<ActivityRepository>()),
      child: const _HistoryBody(),
    );
  }
}

class _HistoryBody extends StatefulWidget {
  const _HistoryBody();

  @override
  State<_HistoryBody> createState() => _HistoryBodyState();
}

class _HistoryBodyState extends State<_HistoryBody> {
  List<BabyModel> _babies = [];

  @override
  void initState() {
    super.initState();
    final babyState = context.read<BabyBloc>().state;
    if (babyState is BabyLoaded) {
      _showBabies(babyState);
    } else {
      context.read<BabyBloc>().add(LoadBabies());
    }
  }

  void _showBabies(BabyLoaded state) {
    _babies = state.babies;
    final id = state.selectedBaby?.babyID;
    if (id != null) context.read<HistoryCubit>().selectBaby(id);
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocListener(
      listeners: [
        BlocListener<BabyBloc, BabyState>(
          listenWhen: (_, state) => state is BabyLoaded,
          listener:
              (context, state) =>
                  setState(() => _showBabies(state as BabyLoaded)),
        ),
        BlocListener<ActivityBloc, ActivityState>(
          listenWhen:
              (_, state) => state is ActivityUpdated || state is ActivityAdded,
          listener: (context, _) => context.read<HistoryCubit>().reload(),
        ),
      ],
      child: BlocBuilder<BabyBloc, BabyState>(
        builder: (context, babyState) {
          if (_babies.isEmpty) {
            return Scaffold(
              backgroundColor: Colors.transparent,
              body: switch (babyState) {
                BabyLoaded() => const NoBabyView(),
                BabyFailure() => LoadErrorView(
                  onRetry: () => context.read<BabyBloc>().add(LoadBabies()),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            );
          }
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(12.w, 6.h, 12.w, 4.h),
                    child: BabyProfileHeader(babiesList: _babies),
                  ),
                  const _RangeSelector(),
                  const Expanded(
                    child: Column(
                      children: [
                        _TypeFilter(),
                        Expanded(child: _HistoryList()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RangeSelector extends StatelessWidget {
  const _RangeSelector();

  Future<void> _pickDates(BuildContext context) async {
    final cubit = context.read<HistoryCubit>();
    final now = DateTime.now();
    final (start, end) = cubit.state.days(now);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 6),
      lastDate: now,
      initialDateRange: DateTimeRange(start: start, end: end),
      builder:
          (context, child) => Theme(
            // The app theme makes scaffolds transparent.
            data: Theme.of(
              context,
            ).copyWith(scaffoldBackgroundColor: Colors.white),
            child: child!,
          ),
    );
    if (picked != null) {
      await cubit.selectCustomRange(picked.start, picked.end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HistoryCubit>().state;
    final locale = context.locale.toLanguageTag();
    final (start, end) = state.days(DateTime.now());

    String label(HistoryRange range) => switch (range) {
      HistoryRange.today => context.tr('today'),
      HistoryRange.week => context.tr('last_7_days'),
      HistoryRange.month => context.tr('last_30_days'),
      HistoryRange.custom =>
        state.range == HistoryRange.custom
            ? DateUtils.isSameDay(start, end)
                ? DateFormat.MMMd(locale).format(start)
                : '${DateFormat.MMMd(locale).format(start)} – ${DateFormat.MMMd(locale).format(end)}'
            : context.tr('custom'),
    };

    return SizedBox(
      height: 48.h,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16.w),
        children: [
          for (final range in HistoryRange.values)
            _Pill(
              label: label(range),
              icon:
                  range == HistoryRange.custom
                      ? Icon(
                        Icons.calendar_month_rounded,
                        size: 16.sp,
                        color:
                            state.range == range
                                ? Colors.white
                                : AppColors.inkMuted,
                      )
                      : null,
              selected: state.range == range,
              selectedColor: AppColors.accent,
              onTap:
                  range == HistoryRange.custom
                      ? () => _pickDates(context)
                      : () => context.read<HistoryCubit>().selectRange(range),
            ),
        ],
      ),
    );
  }
}

class _TypeFilter extends StatelessWidget {
  const _TypeFilter();

  static const _types = [
    (null, 'all', null),
    ('Feed', 'feed', 'feed'),
    ('Sleep', 'sleep', 'sleep'),
    ('Diaper', 'diaper', 'diaper'),
    ('Pump', 'pump', 'pump'),
    ('Medication', 'medication', 'medication'),
    ('Fever', 'fever', 'fever'),
    ('Growth', 'growth', 'growth'),
    ('Doctor Visit', 'doctor_visit', 'doctorVisit'),
    ('Vaccination', 'vaccination', 'vaccination'),
    ('Teething', 'teething', 'teething'),
    ('Baby Firsts', 'baby_firsts', 'babyFirsts'),
  ];

  @override
  Widget build(BuildContext context) {
    final selected = context.select((HistoryCubit c) => c.state.filter);
    return SizedBox(
      height: 52.h,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 2.h),
        children: [
          for (final (filter, labelKey, icon) in _types)
            _Pill(
              label: context.tr(labelKey),
              icon:
                  icon == null
                      ? null
                      : Image.asset(
                        'assets/icons/$icon.png',
                        height: 20.sp,
                        excludeFromSemantics: true,
                      ),
              selected: selected == filter,
              selectedColor: AppColors.ink,
              onTap: () => context.read<HistoryCubit>().selectFilter(filter),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Widget? icon;
  final bool selected;
  final Color selectedColor;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    this.icon,
    required this.selected,
    required this.selectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(right: 8.w),
      child: Center(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? selectedColor : Colors.white,
            shape: StadiumBorder(
              side: BorderSide(
                color: selected ? selectedColor : AppColors.historyChipBg,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: BoxConstraints(minHeight: 40.h, minWidth: 48.w),
                padding: EdgeInsets.symmetric(horizontal: 14.w),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[icon!, SizedBox(width: 6.w)],
                    Text(
                      label,
                      style: AppText.itemTitle(context).copyWith(
                        fontSize: 13.sp,
                        color: selected ? Colors.white : AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList();

  Future<void> _refresh(BuildContext context) async {
    final synced = await context.read<HistoryCubit>().sync();
    if (!synced && context.mounted) {
      showAppSnack(context, context.tr('load_error_body'), isError: true);
    }
  }

  Future<void> _delete(BuildContext context, ActivityModel activity) async {
    final cubit = context.read<HistoryCubit>();
    await cubit.delete(activity);
    if (!context.mounted) return;
    showAppSnack(
      context,
      context.tr('activity_deleted'),
      action: SnackBarAction(
        label: context.tr('undo'),
        textColor: AppColors.pumpColor,
        onPressed: () => cubit.undoDelete(activity),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HistoryCubit>().state;
    switch (state.status) {
      case HistoryStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case HistoryStatus.failed:
        return LoadErrorView(
          onRetry: () => context.read<HistoryCubit>().reload(),
        );
      case HistoryStatus.loaded:
        break;
    }

    final days = <DateTime, List<ActivityModel>>{};
    for (final a in state.activities) {
      days
          .putIfAbsent(DateUtils.dateOnly(a.activityDateTime), () => [])
          .add(a);
    }

    return RefreshIndicator(
      onRefresh: () => _refresh(context),
      child:
          days.isEmpty
              ? _EmptyHistory(state: state)
              : SlidableAutoCloseBehavior(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 32.h),
                  children: [
                    for (final MapEntry(key: day, value: activities)
                        in days.entries) ...[
                      _DayHeader(
                        day: day,
                        totals:
                            state.filter == null
                                ? DayTotals.of(activities)
                                : null,
                      ),
                      AppCard(
                        children: [
                          for (final a in activities)
                            HistoryTile(
                              key: ValueKey(a.activityID),
                              activity: a,
                              onEdit: () => showEditActivitySheet(context, a),
                              onDelete: () => _delete(context, a),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  final HistoryState state;

  const _EmptyHistory({required this.state});

  @override
  Widget build(BuildContext context) {
    final filtered = state.filter != null;
    return LayoutBuilder(
      builder:
          (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: MessageView(
                icon: Icons.event_note_rounded,
                title: context.tr(
                  filtered
                      ? 'no_activities_with_filter'
                      : 'no_activities_date_range',
                ),
                actionLabel: context.tr(
                  filtered ? 'all_activities' : 'track_new_activity',
                ),
                onAction:
                    filtered
                        ? () => context.read<HistoryCubit>().selectFilter(null)
                        : () =>
                            context.read<BottomNavBloc>().add(
                              NavItemSelected(2),
                            ),
              ),
            ),
          ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  final DateTime day;
  final DayTotals? totals;

  const _DayHeader({required this.day, this.totals});

  @override
  Widget build(BuildContext context) {
    final t = totals;
    return Padding(
      padding: EdgeInsets.fromLTRB(4.w, 14.h, 4.w, 8.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              formatDay(context, day),
              style: AppText.itemTitle(context).copyWith(fontSize: 18.sp),
            ),
          ),
          if (t != null && (t.feeds > 0 || t.diapers > 0 || t.sleep > Duration.zero))
            Padding(
              padding: EdgeInsets.only(top: 4.h),
              child: Wrap(
                spacing: 14.w,
                runSpacing: 4.h,
                children: [
                  if (t.feeds > 0)
                    _Total(
                      icon: 'feed',
                      label: context.tr('feed'),
                      value: [
                        '${t.feeds}×',
                        if (t.feedVolume > 0)
                          '${NumberFormat(t.feedUnit.toLowerCase() == 'oz' ? '0.#' : '0', context.locale.toLanguageTag()).format(t.feedVolume)} ${t.feedUnit}',
                      ].join(' · '),
                    ),
                  if (t.sleep > Duration.zero)
                    _Total(
                      icon: 'sleep',
                      label: context.tr('sleep'),
                      value: formatHoursMinutes(context, t.sleep),
                    ),
                  if (t.diapers > 0)
                    _Total(
                      icon: 'diaper',
                      label: context.tr('diaper'),
                      value: '${t.diapers}×',
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  final String icon;
  final String label;
  final String value;

  const _Total({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/icons/$icon.png',
          height: 18.sp,
          semanticLabel: label,
        ),
        SizedBox(width: 5.w),
        Text(value, style: AppText.body(context)),
      ],
    );
  }
}
