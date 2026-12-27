// End-to-end check against the local Firebase emulators:
//
//   firebase emulators:start --only auth,firestore,storage
//   flutter test integration_test -d <simulator> \
//     --dart-define=USE_FIREBASE_EMULATOR=true
//
// Optional: --dart-define=SCREENSHOT_DIR=/some/dir
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/repositories/baby_repository.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/repositories/user_repository.dart';
import 'package:open_baby_sara/main.dart' as app;
import 'package:open_baby_sara/views/history/widgets/history_tile.dart';
import 'package:open_baby_sara/views/onboarding/welcome_page.dart';

import 'emulator.dart';

const _screenshots = String.fromEnvironment('SCREENSHOT_DIR');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  if (!const bool.fromEnvironment('USE_FIREBASE_EMULATOR')) {
    throw StateError('Refusing to run against the production project.');
  }

  final run = DateTime.now().millisecondsSinceEpoch;
  final ownerEmail = 'owner$run@example.com';
  final caregiverEmail = 'care$run@example.com';
  const password = 'emulator-only';
  final babyID = 'baby$run';

  testWidgets('history, editing, babies and caregivers', (tester) async {
    Future<void> settle([int seconds = 2]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      if (_screenshots.isEmpty) return;
      final view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final layer = view.layer! as OffsetLayer;
      final image = await layer.toImage(view.paintBounds);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '$_screenshots/$name.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    app.main();
    await settle(8);
    final auth = FirebaseAuth.instance;
    final db = FirebaseFirestore.instance;
    // An interrupted earlier run may have left somebody signed in.
    await auth.signOut();
    tester
        .element(find.byType(Navigator).first)
        .read<AuthBloc>()
        .add(AppStarted());
    await settle(3);
    expect(find.byType(WelcomePage), findsOneWidget);

    // ── A family with some records, written through the security rules ──
    final owner =
        (await auth.createUserWithEmailAndPassword(
          email: ownerEmail,
          password: password,
        )).user!;
    await db.collection('users').doc(owner.uid).set({
      'userID': owner.uid,
      'email': ownerEmail,
      'firstName': 'Elif',
      'parentID': 'family$run',
      'caregivers': [],
      'createdAt': Timestamp.now(),
    });
    final now = DateTime.now();
    await db.collection('babies').doc(babyID).set({
      'firstName': 'Defne',
      'gender': 'Female',
      'userID': owner.uid,
      'babyID': babyID,
      'parentID': 'family$run',
      'imageUrl': '',
      'nighttimeHours': {'from': '20:00', 'to': '07:00'},
      'dateTime': Timestamp.fromDate(now.subtract(const Duration(days: 130))),
    });
    var n = 0;
    Future<void> add(String type, DateTime at, Map<String, dynamic> data) {
      final id = 'a${n++}_$run';
      return db
          .collection('babies')
          .doc(babyID)
          .collection('activities')
          .doc(id)
          .set(
            ActivityModel(
              activityID: id,
              activityType: type,
              createdAt: at,
              updatedAt: at,
              activityDateTime: at,
              data: data,
              isSynced: true,
              createdBy: 'Elif',
              babyID: babyID,
            ).toFirestore(),
          );
    }

    final today = DateTime(now.year, now.month, now.day);
    DateTime at(int daysAgo, int h, int m) =>
        DateTime(today.year, today.month, today.day - daysAgo, h, m);
    Map<String, dynamic> sleep(DateTime from, Duration d) => {
      'startTimeDate': from.toIso8601String(),
      'endTimeDate': from.add(d).toIso8601String(),
      'totalTime': d.inMilliseconds,
      'notes': '',
    };
    await add('sleep', at(0, 0, 1), sleep(at(0, 0, 1), const Duration(minutes: 1)));
    await add('sleep', at(1, 13, 5), sleep(at(1, 13, 5), const Duration(minutes: 80)));
    await add('bottleFeed', at(1, 9, 0), {
      'mainSelection': 'formula',
      'totalAmount': 120.0,
      'totalUnit': 'ml',
      'notes': 'Hepsini içti',
    });
    await add('diaper', at(1, 10, 15), {
      'mainSelection': ['Wet', 'Dirty'],
      'textures': ['Mushy'],
      'colors': ['Yellow'],
      'notes': '',
    });
    await add('medication', at(1, 18, 0), {
      'medications': [
        {'name': 'Parol', 'amount': '2.5', 'unit': 'damla'},
      ],
      'notes': '',
    });
    await add('fever', at(2, 18, 0), {
      'temperature': 38.4,
      'temperatureUnit': '°C',
      'notes': '',
    });
    await add('growth', at(3, 11, 0), {
      'weight': 6.4,
      'weightUnit': 'kg',
      'height': 62.0,
      'heightUnit': 'cm',
      'notes': '',
    });
    await add('breastFeed', at(3, 7, 0), {
      'leftSideTotalTime': 600000,
      'rightSideTotalTime': 480000,
      'totalAmount': 0,
      'notes': '',
    });
    await auth.signOut();

    // ── Sign in through the app ──
    await tester
        .element(find.byType(WelcomePage))
        .setLocale(const Locale('tr', 'TR'));
    await settle();
    await getIt<UserRepository>().signInEmailAndPassword(ownerEmail, password);
    tester
        .element(find.byType(WelcomePage))
        .read<AuthBloc>()
        .add(AppStarted());
    await settle(8);
    await shot('01_home');

    // ── History ──
    await tester.tap(find.byIcon(Icons.history_outlined).first);
    await settle(3);
    await shot('02_history_today');
    await tester.tap(find.text('Son 7 Gün'));
    await settle();
    await shot('03_history_week');
    expect(find.text('Dün'), findsOneWidget);
    expect(find.text('38,4 °C'), findsNothing, reason: 'below the fold');

    // Further down in the list than the first screen.
    Future<void> scrollTo(Finder finder, double step) async {
      await tester.scrollUntilVisible(
        finder,
        step,
        scrollable:
            find
                .ancestor(
                  of: find.byType(HistoryTile).first,
                  matching: find.byType(Scrollable),
                )
                .first,
      );
      await settle(1);
    }

    await scrollTo(find.textContaining('09:00'), 150);
    await tester.tap(find.textContaining('09:00').first);
    await settle(3);
    await shot('04_edit_bottle');
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await settle();

    // Editing a sleep must keep its original times.
    await scrollTo(find.textContaining('13:05'), -150);
    await tester.tap(find.textContaining('13:05').first);
    await settle(3);
    await shot('05_edit_sleep');
    await tester.tap(find.text('Güncelle'));
    await settle(6);
    await shot('06_after_sleep_update');
    final savedSleep =
        await db.doc('babies/$babyID/activities/a1_$run').get(
          const GetOptions(source: Source.server),
        );
    expect(savedSleep.data()!['data']['totalTime'], 80 * 60000);
    expect(
      savedSleep.data()!['data']['startTimeDate'],
      at(1, 13, 5).toIso8601String(),
    );

    // Delete with a swipe, then undo.
    await tester.drag(find.byType(HistoryTile).at(1), const Offset(-200, 0));
    await settle(1);
    await shot('07_swipe');
    final before = find.byType(HistoryTile).evaluate().length;
    await tester.tap(find.byType(SlidableAction).first);
    await settle(1);
    await shot('08_deleted');
    await tester.tap(find.text('Geri al'));
    await settle(2);
    expect(find.byType(HistoryTile).evaluate().length, before);

    // The filter row is wider than the screen.
    Future<void> filter(String label) async {
      final row = find.ancestor(
        of: find.text('Beslenme'),
        matching: find.byType(Scrollable),
      );
      final list = tester.state<ScrollableState>(row.first);
      final chip = find.descendant(
        of: find.byWidget(list.widget),
        matching: find.text(label),
      );
      for (var i = 0; i < 10 && chip.hitTestable().evaluate().isEmpty; i++) {
        list.position.jumpTo(
          (list.position.pixels + 100).clamp(0, list.position.maxScrollExtent),
        );
        await settle(1);
      }
      await tester.tap(chip);
      await settle(2);
    }

    // Medication: the unit saved in Turkish by older versions still opens.
    await filter('İlaç');
    await shot('09_filter_medication');
    await tester.tap(find.byType(HistoryTile).first);
    await settle(2);
    await shot('10_edit_medication');
    await tester.tap(find.text('Ekle').first);
    await settle(2);
    await shot('11_medication_dialog');
    await tester.tap(find.text('İptal').last);
    await settle(1);
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await settle(1);
    await filter('Ateş');
    expect(find.text('38,4 °C'), findsOneWidget);
    await tester.tap(find.byType(HistoryTile).first);
    await settle(2);
    await shot('12_edit_fever');
    await tester.tap(find.byIcon(Icons.arrow_back).last);
    await settle(1);

    // ── Account ──
    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await settle(4);
    await shot('13_account');
    await tester.tap(find.text('Defne').last);
    await settle(2);
    await shot('14_edit_baby');
    await tester.enterText(find.byType(TextFormField).first, 'Defne Su');
    await tester.tap(find.text('Kaydet'));
    await settle(4);
    expect(find.text('Defne Su'), findsOneWidget);
    expect(
      (await getIt<BabyRepository>().getBabies()).single.firstName,
      'Defne Su',
    );

    // ── Caregiver: invited, joins, sees the baby, loses access ──
    final caregivers = getIt<CaregiverRepository>();
    final invite = InviteModel(
      senderID: owner.uid,
      receiverEmail: caregiverEmail,
      status: 'pending',
      firstName: 'Ayşe',
      parentID: 'family$run',
      createdAt: now,
      caregiverID: 'invite$run',
    );
    await caregivers.createCaregiver(invite);
    await getIt<UserRepository>().addCaregiverInUser(invite);
    await auth.signOut();
    final stranger = 'stranger$run@example.com';
    await caregivers.signUpCaregiverAndCheck('Stranger', stranger, password);
    await openVerificationLink(stranger);
    await expectLater(caregivers.finishCaregiverSignUp(), throwsA(anything));
    expect(auth.currentUser, isNull);
    await caregivers.signUpCaregiverAndCheck('Ayşe', caregiverEmail, password);
    await openVerificationLink(caregiverEmail);
    expect(await caregivers.finishCaregiverSignUp(), isTrue);
    final caregiverID = auth.currentUser!.uid;
    expect((await getIt<BabyRepository>().getBabies()).single.babyID, babyID);

    await auth.signInWithEmailAndPassword(
      email: ownerEmail,
      password: password,
    );
    final list = await caregivers.getCaregiverList();
    expect(list!.single.caregiverID, caregiverID);
    expect(list.single.status, 'active');
    await caregivers.deleteCaregiver(caregiverID);
    expect(await caregivers.getCaregiverList(), isEmpty);

    await auth.signInWithEmailAndPassword(
      email: caregiverEmail,
      password: password,
    );
    expect(await getIt<BabyRepository>().getBabies(), isEmpty);
    await expectLater(
      db.doc('babies/$babyID').get(const GetOptions(source: Source.server)),
      throwsA(isA<FirebaseException>()),
    );
    await auth.signOut();
  });
}
