// Everything a new family does, through the real pages, against the local
// Firebase emulators. See app_test.dart for how to run it.
//
// Every step reports on its own, so one problem does not hide the others.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:open_baby_sara/blocs/auth/auth_bloc.dart';
import 'package:open_baby_sara/data/repositories/activity_reposityory.dart';
import 'package:open_baby_sara/data/repositories/baby_repsitory_impl.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/repositories/timer_repository.dart';
import 'package:open_baby_sara/main.dart' as app;
import 'package:open_baby_sara/views/auth/baby_sign_up_page.dart';
import 'package:open_baby_sara/views/auth/request_notification_permission.dart';
import 'package:open_baby_sara/views/auth/sign_in_options_page.dart';
import 'package:open_baby_sara/views/auth/sign_in_page.dart';
import 'package:open_baby_sara/views/onboarding/welcome_page.dart';
import 'package:open_baby_sara/widgets/custom_birthdate_picker.dart';
import 'package:open_baby_sara/widgets/custom_card.dart';
import 'package:open_baby_sara/widgets/custom_teeth_selector.dart';
import 'package:open_baby_sara/widgets/customize_growth_card.dart';

import 'emulator.dart';

const _screenshots = String.fromEnvironment('SCREENSHOT_DIR');
const _server = GetOptions(source: Source.server);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  if (!const bool.fromEnvironment('USE_FIREBASE_EMULATOR')) {
    throw StateError('Refusing to run against the production project.');
  }

  final run = DateTime.now().millisecondsSinceEpoch;
  final mother = 'mother$run@example.com';
  final helper = 'helper$run@example.com';
  final stuck = 'stuck$run@example.com';
  const password = 'emulator-only';

  testWidgets('a new family can do everything', (tester) async {
    final failures = <String>[];

    Future<void> settle([double seconds = 1]) async {
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> shot(String name) async {
      if (_screenshots.isEmpty) return;
      final view = tester.binding.renderViews.first;
      // ignore: invalid_use_of_protected_member
      final image = await (view.layer! as OffsetLayer).toImage(view.paintBounds);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_screenshots/$name.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    }

    Future<void> step(String name, Future<void> Function() body) async {
      String? problem;
      try {
        await body().timeout(const Duration(seconds: 60));
      } catch (e) {
        problem = '$e'.split('\n').take(6).join(' | ');
      }
      final uiError = tester.takeException();
      if (uiError != null) {
        problem = '${problem ?? ''} UI: ${'$uiError'.split('\n').first}';
      }
      // ignore: avoid_print
      print('STEP ${problem == null ? 'OK  ' : 'FAIL'} $name ${problem ?? ''}');
      if (problem != null) {
        failures.add('$name: $problem');
        await shot('fail_${name.replaceAll(RegExp('[^a-z0-9]+'), '_')}');
      }
    }

    Future<void> tapOn(Finder finder, [double wait = 1]) async {
      await tester.ensureVisible(finder);
      await settle(0.3);
      await tester.tap(finder);
      await settle(wait);
    }

    late final FirebaseAuth auth;
    late final FirebaseFirestore db;
    Finder field(int i) => find.byType(TextFormField).hitTestable().at(i);

    void backToRoot() {
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .popUntil((r) => r.isFirst);
    }

    Future<void> signOut() async {
      backToRoot();
      tester
          .element(find.byType(Navigator).first)
          .read<AuthBloc>()
          .add(SignOut());
      await settle(4);
    }

    Future<void> openOptions() async {
      await tapOn(find.text('Atla').hitTestable(), 2);
      expect(find.byType(SignInOptionsPage), findsOneWidget);
    }

    Future<void> openSignIn() async {
      await openOptions();
      await tapOn(find.textContaining('Zaten hesabınız var mı').last, 2);
      expect(find.byType(SignInPage), findsOneWidget);
    }

    Future<void> signIn(String email, String pass, [double wait = 5]) async {
      await tester.enterText(field(0), email);
      await tester.enterText(field(1), pass);
      await tapOn(find.widgetWithText(ElevatedButton, 'Giriş Yap').last, wait);
    }

    bool atHome() => find.byType(CustomCard).evaluate().isNotEmpty;

    // System dialogs cannot be answered from here and would cover the app.
    for (final (channel, answer) in [
      ('dev.britannio.in_app_review', false),
      ('dexterous.com/flutter/local_notifications', true),
    ]) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(channel),
        (call) async => switch (call.method) {
          'checkPermissions' => <String, bool>{'isEnabled': answer},
          'pendingNotificationRequests' => <Object>[],
          _ => answer,
        },
      );
    }
    app.main();
    await settle(7);
    auth = FirebaseAuth.instance;
    db = FirebaseFirestore.instance;
    await auth.signOut();
    tester
        .element(find.byType(Navigator).first)
        .read<AuthBloc>()
        .add(AppStarted());
    await settle(2);
    await tester
        .element(find.byType(WelcomePage))
        .setLocale(const Locale('tr', 'TR'));
    await settle();

    // ── Sign up ──
    await step('open sign up', () async {
      await shot('o01_welcome');
      await openOptions();
      await shot('o02_options');
      await tapOn(find.text('Sara ile yeni bir yolculuğa başla'), 2);
    });

    await step('sign up checks its fields', () async {
      final button = find.widgetWithText(ElevatedButton, 'Kayıt Ol');
      await tapOn(button);
      expect(find.text('Gerekli'), findsWidgets);
      await tester.enterText(field(0), 'Zeynep');
      await tester.enterText(field(1), 'not-an-address');
      await tester.enterText(field(2), '123');
      await tester.enterText(field(3), '456');
      await tapOn(button);
      expect(find.text('Geçersiz E-posta'), findsOneWidget);
      expect(find.text('En az 6 karakter'), findsOneWidget);
      expect(find.text('Şifreler eşleşmiyor'), findsOneWidget);
      expect(auth.currentUser, isNull);
      await shot('o03_sign_up_errors');
    });

    await step('sign up', () async {
      await tester.enterText(field(1), mother);
      await tester.enterText(field(2), password);
      await tester.enterText(field(3), password);
      await tapOn(find.widgetWithText(ElevatedButton, 'Kayıt Ol'), 6);
      expect(find.byType(BabySignUpPage), findsOneWidget);
      final me = await db.doc('users/${auth.currentUser!.uid}').get(_server);
      expect(me.data()!['firstName'], 'Zeynep');
      expect(me.data()!['parentID'], isNotEmpty);
    });

    await step('baby without a birth date is explained', () async {
      await tester.enterText(field(0), 'Ada');
      await tapOn(find.widgetWithText(ElevatedButton, 'Kaydet'));
      expect(find.text('Gerekli'), findsOneWidget);
      await shot('o04_baby_errors');
    });

    await step('add two babies', () async {
      await tapOn(find.text('Başka Bebek Ekle'));
      final names = find.widgetWithText(TextFormField, 'Bebek Adı');
      await tester.ensureVisible(names.last);
      await tester.enterText(names.last, 'Can');
      // The date itself comes from a native-style wheel.
      for (final f in tester.widgetList<BirthdayField>(
        find.byType(BirthdayField),
      )) {
        f.controller.text = DateFormat(
          'M/d/yyyy',
        ).format(DateTime.now().subtract(const Duration(days: 100)));
      }
      await settle();
      await shot('o05_two_babies');
      await tapOn(find.widgetWithText(ElevatedButton, 'Kaydet'), 6);
      expect(find.byType(RequestNotificationPermission), findsOneWidget);
      await shot('o06_notifications');
      await tapOn(find.text('Atla').last, 4);
      expect(atHome(), isTrue, reason: 'home page after signing up');
      await shot('o07_home');
      final me = await db.doc('users/${auth.currentUser!.uid}').get(_server);
      final babies = await db
          .collection('babies')
          .where('parentID', isEqualTo: me.data()!['parentID'])
          .get(_server);
      expect(
        babies.docs.map((d) => d.data()['firstName']).toSet(),
        {'Ada', 'Can'},
      );
      expect(babies.docs, hasLength(2));
    });

    // ── Records ──
    Future<List<Map<String, dynamic>>> saved(String type) async {
      final me = await db.doc('users/${auth.currentUser!.uid}').get(_server);
      final babies = await db
          .collection('babies')
          .where('parentID', isEqualTo: me.data()!['parentID'])
          .get(_server);
      return [
        for (final b in babies.docs)
          for (final a
              in (await b.reference
                      .collection('activities')
                      .where('activityType', isEqualTo: type)
                      .get(_server))
                  .docs)
            Map<String, dynamic>.from(a.data()['data'] as Map),
      ];
    }

    Future<void> open(String title) async {
      final card = find.ancestor(
        of: find.text(title),
        matching: find.byWidgetPredicate(
          (w) => w is CustomCard || w is CustomizeGrowthCard,
        ),
      );
      await tapOn(
        find
            .descendant(of: card.first, matching: find.byIcon(Icons.add_circle))
            .first,
        1.5,
      );
    }

    Future<void> save() async {
      await tester.tap(find.text('Kaydet').hitTestable().first);
      await settle(5);
    }

    Future<void> closeSheets() async {
      backToRoot();
      await settle(1);
    }

    Future<void> record(String name, Future<void> Function() body) async {
      await step('record $name', body);
      await closeSheets();
    }

    await record('nothing entered is refused', () async {
      await open('Bez');
      await tester.tap(find.text('Kaydet').hitTestable().first);
      await settle(1);
      expect(find.text('Lütfen bez durumunu seçin'), findsOneWidget);
      await settle(4);
      expect(await saved('diaper'), isEmpty);
    });
    await record('diaper', () async {
      await open('Bez');
      await tapOn(find.text('Kuru').last);
      await save();
      expect((await saved('diaper')).single['mainSelection'], ['Dry']);
    });
    await record('bottle', () async {
      await open('Beslenme');
      await tapOn(find.text('Biberonla Besleme'));
      await tapOn(find.text('Hazır mama'));
      await tester.enterText(field(0), '90,5');
      await save();
      final data = (await saved('bottleFeed')).single;
      expect(data['totalAmount'], 90.5);
      expect(data['mainSelection'], 'formula');
    });
    await record('breastfeeding timer', () async {
      final timers = getIt<TimerRepository>();
      await open('Beslenme');
      await tapOn(find.byIcon(Icons.play_arrow_rounded).first, 2);
      expect((await timers.loadTimer('leftBreastfeedTimer'))?['isRunning'], 1);
      expect(await timers.loadTimer('leftPumpTimer'), isNull);
      await shot('o08_breastfeeding');
      await closeSheets();
      await open('Beslenme');
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      await tapOn(find.byIcon(Icons.pause_rounded).first, 1);
      await save();
      final data = (await saved('breastFeed')).single;
      expect(data['leftSideTotalTime'], greaterThan(1000));
    });
    await record('sleep timer', () async {
      await open('Uyku');
      await tapOn(find.byIcon(Icons.play_arrow_rounded).first, 3);
      await tapOn(find.byIcon(Icons.pause_rounded).first, 1);
      await save();
      expect(await saved('sleep'), hasLength(1));
    });
    await record('pump timer', () async {
      await open('Pompa');
      await tapOn(find.byIcon(Icons.play_arrow_rounded).first, 3);
      await tapOn(find.byIcon(Icons.pause_rounded).first, 1);
      await shot('o09_pump');
      await tester.enterText(field(0), '60');
      await save();
      expect(await saved('pumpTotal'), hasLength(1));
    });
    await record('fever', () async {
      await open('Ateş');
      await tester.enterText(field(0), '38,2');
      if (find.text('°C').evaluate().isNotEmpty) {
        await tapOn(find.text('°C').last);
        await tester.enterText(field(0), '38,2');
      }
      await save();
      final data = (await saved('fever')).single;
      expect(data['temperature'], 38.2);
      expect(data['temperatureUnit'], '°C');
    });
    await record('growth', () async {
      await open('Kilo');
      await tapOn(find.text('kg'));
      await tester.enterText(field(0), '6,45');
      await save();
      final data = (await saved('growth')).single;
      expect(data['weight'], 6.45);
      expect(data['weightUnit'], 'kg');
    });
    Future<void> pickName(String name) async {
      await tapOn(find.text('Ekle').last);
      final dialog = find.byType(Dialog);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextFormField)),
        name,
      );
      await tapOn(find.descendant(of: dialog, matching: find.text('Ekle')));
      await tapOn(find.descendant(of: dialog, matching: find.text('Kaydet')));
    }

    await record('medication', () async {
      await open('İlaç');
      await pickName('Vitamin D');
      await tester.enterText(field(0), '3');
      await tapOn(find.byType(DropdownButton<String>).first);
      await shot('o10_medication_unit');
      await tapOn(find.byType(DropdownMenuItem<String>).hitTestable().last);
      await save();
      final list = (await saved('medication')).single['medications'] as List;
      expect(list.single['name'], 'Vitamin D');
      expect(list.single['amount'].toString(), startsWith('3'));
    });
    await record('vaccination', () async {
      await open('Aşı');
      await pickName('KKK');
      await save();
      expect(await saved('vaccination'), hasLength(1));
    });
    await record('doctor visit', () async {
      await open('Doktor Ziyareti');
      await tapOn(find.byType(DropdownButton<String>).last);
      await tapOn(find.byType(DropdownMenuItem<String>).hitTestable().last);
      await shot('o11_doctor');
      await save();
      expect(await saved('doctorVisit'), hasLength(1));
    });
    await record('baby firsts', () async {
      await open('Bebeğin İlkleri');
      await tapOn(find.text('Ekle').last, 2);
      await shot('o12_firsts');
      await tapOn(find.byType(ExpansionTile).first);
      await tapOn(find.byType(Checkbox).hitTestable().first);
      await tapOn(find.text('Ekle').hitTestable().last);
      await save();
      expect(await saved('babyFirsts'), hasLength(1));
    });
    await record('teething', () async {
      await open('Diş Çıkarma');
      await tapOn(find.text('Ekle').last, 2);
      final tooth =
          find
              .descendant(
                of: find.byType(CustomTeethSelector).last,
                matching: find.byType(GestureDetector),
              )
              .first;
      await tapOn(tooth);
      await tapOn(tooth); // off again
      await tapOn(tooth);
      await tapOn(find.text('Çıktı').last);
      await shot('o13_teething');
      await save();
      expect(await saved('teething'), hasLength(1));
    });

    // ── Offline ──
    await record('offline record is sent later', () async {
      await db.disableNetwork();
      try {
        await open('Bez');
        await tapOn(find.text('Kuru').last);
        await save();
        expect(find.text('Kaydet').hitTestable(), findsNothing);
      } finally {
        await db.enableNetwork();
      }
      await settle(2);
      await getIt<ActivityRepository>().syncActivities();
      expect(await saved('diaper'), hasLength(2));
    });

    await step('photo upload', () async {
      final me = await db.doc('users/${auth.currentUser!.uid}').get(_server);
      final baby =
          (await db
                  .collection('babies')
                  .where('parentID', isEqualTo: me.data()!['parentID'])
                  .get(_server))
              .docs
              .first
              .id;
      final photo = File('${Directory.systemTemp.path}/photo.jpg')
        ..writeAsBytesSync(List.filled(2000, 7));
      final url = await BabyRepositoryImpl().uploadBabyImageToFile(baby, photo);
      expect(url, contains(baby));
    });

    await step('home and history after recording', () async {
      await shot('o14_home_filled');
      await tapOn(find.byIcon(Icons.history_outlined).first, 3);
      await shot('o15_history');
    });

    // ── Coming back ──
    await step('sign out and wrong password', () async {
      await signOut();
      expect(find.byType(WelcomePage), findsOneWidget);
      await openSignIn();
      await signIn(mother, 'wrong-password', 2);
      expect(find.byType(SignInPage), findsOneWidget);
      expect(find.text('E-posta veya şifre hatalı.'), findsWidgets);
      await shot('o16_wrong_password');
      await settle(3);
    });
    await step('sign in again', () async {
      await signIn('$mother ', password);
      await settle(3);
      expect(find.byType(SignInPage), findsNothing);
      expect(find.byType(SignInOptionsPage), findsNothing);
      await shot('o17_signed_in');
      expect(await saved('diaper'), hasLength(2));
    });

    await step('taken address is explained', () async {
      await signOut();
      await openOptions();
      await tapOn(find.text('Sara ile yeni bir yolculuğa başla'), 2);
      await tester.enterText(field(0), 'Zeynep');
      await tester.enterText(field(1), mother);
      await tester.enterText(field(2), password);
      await tester.enterText(field(3), password);
      await tapOn(find.widgetWithText(ElevatedButton, 'Kayıt Ol'), 3);
      expect(find.textContaining('zaten mevcut'), findsWidgets);
      await settle(3);
    });

    await step('sign in from the sign up page', () async {
      await tapOn(find.textContaining('Zaten hesabınız var mı').last, 2);
      await signIn(mother, password);
      await settle(2);
      expect(find.byType(BabySignUpPage), findsNothing);
      expect(find.byType(SignInPage), findsNothing);
      expect(await saved('diaper'), hasLength(2));
    });
    await step('sign up from the sign in page', () async {
      await signOut();
      await openSignIn();
      await tapOn(find.textContaining('Hesabınız yok mu').last, 2);
      await tester.enterText(field(0), 'Derya');
      await tester.enterText(field(1), 'second$run@example.com');
      await tester.enterText(field(2), password);
      await tester.enterText(field(3), password);
      await tapOn(find.widgetWithText(ElevatedButton, 'Kayıt Ol'), 6);
      expect(find.byType(BabySignUpPage), findsOneWidget);
    });

    // Signed up while the database refused everything (summer 2026).
    await step('half finished account gets in', () async {
      await signOut();
      await auth.createUserWithEmailAndPassword(
        email: stuck,
        password: password,
      );
      final uid = auth.currentUser!.uid;
      await auth.signOut();
      await openSignIn();
      await signIn(stuck, password);
      await settle(3);
      expect(find.byType(SignInPage), findsNothing);
      expect((await db.doc('users/$uid').get(_server)).exists, isTrue);
      await shot('o18_recovered');
    });

    await step('caregiver joins through the pages', () async {
      await signOut();
      await auth.signInWithEmailAndPassword(email: mother, password: password);
      final me = await db.doc('users/${auth.currentUser!.uid}').get(_server);
      await db.doc('invites/i$run').set({
        'senderID': auth.currentUser!.uid,
        'receiverEmail': helper,
        'status': 'pending',
        'firstName': 'Anneanne',
        'parentID': me.data()!['parentID'],
        'createdAt': Timestamp.now(),
        'caregiverID': 'i$run',
      });
      await auth.signOut();
      await openOptions();
      await tapOn(find.text('Var olan bir aileye katıl'), 2);
      await tester.enterText(field(0), 'Anneanne');
      await tester.enterText(field(1), helper);
      await tester.enterText(field(2), password);
      await tapOn(
        find.widgetWithText(ElevatedButton, 'Bir Aileye Katıl'),
        4,
      );
      await shot('o18b_confirm_email');
      final confirmed = find.widgetWithText(ElevatedButton, 'Bağlantıyı açtım');
      await tapOn(confirmed, 2);
      expect(find.textContaining('henüz doğrulanmadı'), findsOneWidget);
      expect(atHome(), isFalse);
      await shot('o18c_not_confirmed');

      // Signing in normally must not start a second family meanwhile.
      await auth.signOut();
      backToRoot();
      await settle(4);
      await openSignIn();
      await signIn(helper, password, 3);
      expect(find.textContaining('henüz katılmadınız'), findsWidgets);
      expect(auth.currentUser, isNull);
      await settle(4);
      backToRoot();
      await settle();

      await openOptions();
      await tapOn(find.text('Var olan bir aileye katıl'), 2);
      await tester.enterText(field(0), 'Anneanne');
      await tester.enterText(field(1), helper);
      await tester.enterText(field(2), password);
      await tapOn(
        find.widgetWithText(ElevatedButton, 'Bir Aileye Katıl'),
        4,
      );
      await openVerificationLink(helper);
      await tapOn(confirmed, 8);
      expect(atHome(), isTrue, reason: 'caregiver sees the home page');
      expect(await saved('diaper'), hasLength(2));
      await shot('o19_caregiver_home');
    });

    await step('forgot password', () async {
      await signOut();
      await openSignIn();
      await tapOn(find.textContaining('Şifremi Unuttum').last, 2);
      await tester.enterText(field(0), mother);
      await tapOn(find.text('Sıfırlama Bağlantısı Gönder'), 2);
      expect(find.text('E-posta Gönderildi!'), findsWidgets);
      await shot('o20_forgot');
      await settle(5);
      expect(find.byType(SignInPage), findsWidgets);
    });

    await auth.signOut();
    expect(failures, isEmpty, reason: failures.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
