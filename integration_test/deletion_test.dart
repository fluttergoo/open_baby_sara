// Leaving a family and deleting babies and accounts, against the local
// Firebase emulators. See app_test.dart for how to run it.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/data/models/activity_model.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/repositories/activity_reposityory.dart';
import 'package:open_baby_sara/data/repositories/baby_repository.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/repositories/user_repository.dart';
import 'package:open_baby_sara/data/services/firebase/activity_service.dart';
import 'package:open_baby_sara/main.dart' as app;
import 'package:open_baby_sara/views/onboarding/welcome_page.dart';

import 'emulator.dart';

const _screenshots = String.fromEnvironment('SCREENSHOT_DIR');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('USE_FIREBASE_EMULATOR')) {
    throw StateError('Refusing to run against the production project.');
  }

  final run = DateTime.now().millisecondsSinceEpoch;
  final family = 'family$run';
  final mother = 'mum$run@example.com';
  final father = 'dad$run@example.com';
  final granny = 'gran$run@example.com';
  const password = 'emulator-only';

  testWidgets('what is deleted is gone, everything else stays', (tester) async {
    Future<void> settle([double seconds = 1]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    void done(String step) => debugPrint('STEP OK   $step');

    Future<void> shot(String name) async {
      if (_screenshots.isEmpty) return;
      final view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final image = await (view.layer! as OffsetLayer).toImage(view.paintBounds);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_screenshots/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    app.main();
    await settle(8);
    final auth = FirebaseAuth.instance;
    final db = FirebaseFirestore.instance;
    final caregivers = getIt<CaregiverRepository>();
    final babies = getIt<BabyRepository>();
    final users = getIt<UserRepository>();
    final records = getIt<ActivityRepository>();
    void refresh() => tester
        .element(find.byType(Navigator).first)
        .read<AuthBloc>()
        .add(AppStarted());
    Future<User> signIn(String email) async =>
        (await auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        )).user!;

    await auth.signOut();
    refresh();
    await settle(3);
    await tester
        .element(find.byType(WelcomePage))
        .setLocale(const Locale('tr', 'TR'));

    // ── A family with two babies ──
    final motherID =
        (await auth.createUserWithEmailAndPassword(
          email: mother,
          password: password,
        )).user!.uid;
    await db.doc('users/$motherID').set({
      'userID': motherID,
      'email': mother,
      'firstName': 'Elif',
      'parentID': family,
      'caregivers': [],
      'createdAt': Timestamp.now(),
    });
    Future<void> addBaby(String id, String name) => db.doc('babies/$id').set({
      'firstName': name,
      'gender': 'Female',
      'userID': auth.currentUser!.uid,
      'babyID': id,
      'parentID': family,
      'imageUrl': '',
      'dateTime': Timestamp.now(),
    });
    final first = 'first$run', second = 'second$run', third = 'third$run';
    await addBaby(first, 'Defne');
    await addBaby(second, 'Deniz');
    ActivityModel record(String babyID, int i) => ActivityModel(
      activityID: '${babyID}_$i',
      activityType: 'diaper',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      activityDateTime: DateTime.now(),
      data: const {'mainSelection': ['Wet'], 'notes': ''},
      isSynced: true,
      createdBy: 'Elif',
      babyID: babyID,
    );
    // More than one page, so deleting has to continue.
    for (final (baby, count) in [(first, 5), (second, 230)]) {
      final batch = db.batch();
      for (var i = 0; i < count; i++) {
        batch.set(
          db.doc('babies/$baby/activities/${baby}_$i'),
          record(baby, i).toFirestore(),
        );
      }
      await batch.commit();
    }
    final photo = File('${Directory.systemTemp.path}/photo.jpg')
      ..writeAsBytesSync(List.filled(2000, 7));
    for (final baby in [first, second]) {
      await babies.uploadBabyImageToFile(baby, photo);
    }
    expect(await filesUnder('users/$motherID/'), hasLength(2));

    Future<void> invite(String id, String email) async {
      final invitation = InviteModel(
        senderID: motherID,
        receiverEmail: email,
        status: 'pending',
        firstName: id,
        parentID: family,
        createdAt: DateTime.now(),
        caregiverID: '$id$run',
      );
      await caregivers.createCaregiver(invitation);
      await users.addCaregiverInUser(invitation);
    }

    await invite('dad', father);
    await invite('gran', granny);
    await invite('nobody', 'nobody$run@example.com');
    expect(await documentsIn('families'), contains(family));

    // ── Only the real owner of the address gets in ──
    await auth.signOut();
    expect(
      await caregivers.signUpCaregiverAndCheck('Baba', father, password),
      isFalse,
    );
    expect(await babies.getBabies(), isEmpty);
    expect(await caregivers.finishCaregiverSignUp(), isFalse);
    await expectLater(
      db
          .collection('invites')
          .where('receiverEmail', isEqualTo: father)
          .get(const GetOptions(source: Source.server)),
      throwsA(isA<FirebaseException>()),
    );
    // The app is closed, and later the same details are entered again.
    await auth.signOut();
    expect(
      await caregivers.signUpCaregiverAndCheck('Baba', father, password),
      isFalse,
    );
    await openVerificationLink(father);
    expect(await caregivers.finishCaregiverSignUp(), isTrue);
    expect(await babies.getBabies(), hasLength(2));
    final fatherID = auth.currentUser!.uid;
    done('caregiver confirms the address');

    // ── A deletion reaches the other phone ──
    await records.fullSync(first);
    Future<int> onThisPhone(String baby) async =>
        (await records.fetchLocalActivities())
            .where((a) => a.babyID == baby)
            .length;
    expect(await onThisPhone(first), 5);
    await getIt<ActivityService>().deleteActivityFromFirebase(
      first,
      '${first}_0',
    );
    await records.fullSync(first);
    expect(await onThisPhone(first), 4);
    expect(await documentsIn('babies/$first/activities'), hasLength(4));
    done('deleted record disappears on the other phone');

    // ── Caregivers cannot delete the parents' baby ──
    await expectLater(
      db.doc('babies/$first').delete(),
      throwsA(isA<FirebaseException>()),
    );

    // ── A caregiver leaves; the baby they added stays with the family ──
    await addBaby(third, 'Can');
    expect(await users.deleteUser(password: password), isTrue);
    expect(auth.currentUser, isNull);
    expect(await documentsIn('users'), isNot(contains(fatherID)));
    expect(await documentsIn('babies'), containsAll([first, second, third]));
    expect(await onThisPhone(first), 0);
    done('caregiver account deleted, family untouched');

    await caregivers.signUpCaregiverAndCheck('Anneanne', granny, password);
    await openVerificationLink(granny);
    expect(await caregivers.finishCaregiverSignUp(), isTrue);
    final grannyID = auth.currentUser!.uid;

    await signIn(mother);
    final list = await caregivers.getCaregiverList();
    expect(
      {for (final c in list!) c.caregiverID},
      {grannyID, 'nobody$run'},
      reason: 'the father is gone from the list',
    );
    expect((await db.doc('babies/$third').get()).data()!['userID'], motherID);
    done('parent takes over the baby of the caregiver who left');

    // ── Deleting one baby through the app ──
    await auth.signOut();
    await signIn(mother);
    refresh();
    await settle(8);
    await records.fullSync(second);
    expect(await onThisPhone(second), 230);
    await tester.tap(find.byIcon(Icons.account_circle_outlined));
    await settle(4);
    await tester.tap(find.text('Deniz').last);
    await settle(2);
    final deleteBaby = find.text('Bebeği Sil');
    await tester.scrollUntilVisible(
      deleteBaby,
      200,
      scrollable:
          find
              .ancestor(
                of: find.byType(TextFormField).first,
                matching: find.byType(Scrollable),
              )
              .last,
    );
    await settle(0.5);
    await tester.tap(deleteBaby);
    await settle();
    await shot('d1_delete_baby');
    await tester.tap(find.text('Evet, Sil'));
    await settle(8);
    await shot('d2_after_delete_baby');
    expect(await documentsIn('babies'), isNot(contains(second)));
    expect(await documentsIn('babies/$second/activities'), isEmpty);
    expect(await documentsIn('babies/$second/deletions'), isEmpty);
    expect(await onThisPhone(second), 0);
    expect(await filesUnder('users/$motherID/'), hasLength(1));
    expect(await documentsIn('babies'), containsAll([first, third]));
    expect(find.text('Deniz'), findsNothing);
    done('baby deleted with all records and its photo');

    // ── Deleting the whole account through the app ──
    await tester.scrollUntilVisible(
      find.text('Hesabım'),
      200,
      scrollable:
          find
              .ancestor(
                of: find.text('Defne').last,
                matching: find.byType(Scrollable),
              )
              .first,
    );
    // Clear of the navigation bar, which floats above the list.
    await tester.ensureVisible(find.text('Hesabım').last);
    await settle(0.5);
    await tester.tap(find.text('Hesabım').last);
    await settle(2);
    final confirm = find.text('Evet, Sil');
    Future<void> deleteAccount(String typed) async {
      await tester.tap(find.text('Hesabı Sil').last);
      await settle();
      await tester.enterText(find.byType(TextFormField).last, typed);
      await settle(0.5);
      await shot('d3_delete_account');
      await tester.tap(confirm);
    }

    await deleteAccount('wrong-password');
    await settle(3);
    await shot('d4_wrong_password');
    expect(find.text('E-posta veya şifre hatalı.'), findsWidgets);
    expect(await documentsIn('babies'), containsAll([first, third]));
    expect(await documentsIn('users'), contains(motherID));
    await settle(4);
    await deleteAccount(password);
    await settle(10);
    await shot('d5_after_delete_account');
    expect(find.byType(WelcomePage), findsOneWidget);
    expect(auth.currentUser, isNull);
    final left = await documentsIn('babies');
    for (final baby in [first, second, third]) {
      expect(left, isNot(contains(baby)));
      expect(await documentsIn('babies/$baby/activities'), isEmpty);
      expect(await documentsIn('babies/$baby/deletions'), isEmpty);
      expect(await onThisPhone(baby), 0);
    }
    expect(await documentsIn('users'), isNot(contains(motherID)));
    expect(await documentsIn('families'), isNot(contains(family)));
    expect(
      (await documentsIn('invites')).where((id) => id.endsWith('$run')),
      isEmpty,
    );
    expect(await filesUnder('users/$motherID/'), isEmpty);
    await expectLater(signIn(mother), throwsA(isA<FirebaseAuthException>()));
    done('account deleted, nothing left');

    // ── The remaining caregiver has no family any more, but can leave ──
    await signIn(granny);
    expect(await babies.getBabies(), isEmpty);
    expect(await users.deleteUser(password: password), isTrue);
    expect(await documentsIn('users'), isNot(contains(grannyID)));
    done('caregiver without a family can delete the account');
  }, timeout: const Timeout(Duration(minutes: 8)));
}
