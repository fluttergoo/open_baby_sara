import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:open_baby_sara/core/utils/firebase_auth_errors.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/models/user_model.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NoInvitation implements Exception {
  @override
  String toString() => 'no_invitation_found'.tr();
}

class CaregiverRepositoryImpl extends CaregiverRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  Future<void> createCaregiver(InviteModel caregiver) async {
    await _firestore
        .collection('invites')
        .doc(caregiver.caregiverID)
        .set(caregiver.toMap());
    await _claimFamily(caregiver.parentID);
  }

  /// From now on somebody else knows the family's key. This keeps people whose
  /// access was taken away from coming back with it.
  Future<void> _claimFamily(String parentID) async {
    final family = _firestore.collection('families').doc(parentID);
    try {
      if ((await family.get()).exists) return;
      await family.set({'owner': _auth.currentUser!.uid});
    } on FirebaseException catch (e) {
      debugPrint('Family not claimed: ${e.code}'); // An invited caregiver.
    }
  }

  /// Babies that a leaving caregiver had added now belong to the parent.
  Future<void> _takeOverBabies(
    WriteBatch batch,
    String parentID,
    Set<String> caregiverIDs,
  ) async {
    final babies =
        await _firestore
            .collection('babies')
            .where('parentID', isEqualTo: parentID)
            .get();
    for (final baby in babies.docs) {
      if (caregiverIDs.contains(baby.data()['userID'])) {
        batch.update(baby.reference, {'userID': _auth.currentUser!.uid});
      }
    }
  }

  /// Other people's profiles are private: being refused means it exists.
  Future<bool> _accountIsGone(String userID) async {
    try {
      final profile = await _firestore
          .collection('users')
          .doc(userID)
          .get(const GetOptions(source: Source.server));
      return !profile.exists;
    } on FirebaseException {
      return false;
    }
  }

  static const _pendingKey = 'pending_caregiver_';

  @override
  Future<bool> signUpCaregiverAndCheck(
    String firstName,
    String email,
    String password, {
    String? languageCode,
  }) async {
    final user = await _createOrResume(email, password);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_pendingKey${user.uid}', firstName);
    if (await finishCaregiverSignUp()) return true;
    await resendVerification(languageCode: languageCode);
    return false;
  }

  Future<User> _createOrResume(String email, String password) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      return credential.user!;
    } on FirebaseAuthException catch (e) {
      if (e.code != 'email-already-in-use') {
        throw getFirebaseAuthErrorMessage(e.code);
      }
    }
    // Perhaps the app was closed before the address was confirmed.
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user!;
      if (!(await _profile(user).get()).exists) return user;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'network-request-failed') {
        throw getFirebaseAuthErrorMessage(e.code);
      }
    } on FirebaseException {
      await _auth.signOut();
      throw 'load_error_body'.tr();
    }
    await _auth.signOut();
    throw 'account_already_exists_message'.tr();
  }

  @override
  Future<bool> finishCaregiverSignUp() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      await _auth.currentUser!.reload();
      final user = _auth.currentUser!;
      if (!user.emailVerified) return false;
      // The security rules read the confirmation from the token.
      await user.getIdToken(true);
      await _acceptInvite(
        user,
        prefs.getString('$_pendingKey${user.uid}') ??
            user.email!.split('@').first,
      );
      await prefs.remove('$_pendingKey${user.uid}');
      return true;
    } on NoInvitation {
      // Do not leave an account without a family behind.
      await cancelCaregiverSignUp();
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw getFirebaseAuthErrorMessage(e.code);
    } on FirebaseException catch (e) {
      debugPrint('Joining the family failed: $e');
      throw 'load_error_body'.tr();
    }
  }

  @override
  Future<void> resendVerification({String? languageCode}) async {
    try {
      await _auth.setLanguageCode(languageCode);
      await _auth.currentUser!.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw getFirebaseAuthErrorMessage(e.code);
    }
  }

  @override
  Future<void> cancelCaregiverSignUp() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    // Only ever an account that this sign-up left without a profile.
    if (await isWaitingForVerification(user.uid)) {
      try {
        await user.delete();
        await prefs.remove('$_pendingKey${user.uid}');
      } on FirebaseAuthException catch (e) {
        debugPrint('Unfinished account stays: ${e.code}');
      }
    }
    await _auth.signOut();
  }

  @override
  Future<bool> isWaitingForVerification(String userID) async =>
      (await SharedPreferences.getInstance()).containsKey(
        '$_pendingKey$userID',
      );

  DocumentReference<Map<String, dynamic>> _profile(User user) =>
      _firestore.collection('users').doc(user.uid);

  @override
  Future<void> signUpCaregiverWithGoogle(
    String firstName,
    String email,
  ) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    try {
      await _acceptInvite(user, firstName);
    } catch (_) {
      await _auth.signOut();
      rethrow;
    }
  }

  /// Creates the caregiver's profile and marks the invitation as used, in one
  /// step. The parent's own list is updated by [getCaregiverList].
  Future<void> _acceptInvite(User user, String firstName) async {
    // Same spelling as in the auth token, which the security rules compare to.
    final email = user.email!;
    final profile = _profile(user);
    if ((await profile.get()).exists) {
      throw 'account_already_exists_message'.tr();
    }

    final invites =
        await _firestore
            .collection('invites')
            .where('receiverEmail', isEqualTo: email)
            .where('status', isEqualTo: 'pending')
            .get();
    if (invites.docs.isEmpty) {
      throw NoInvitation();
    }
    final invite = invites.docs.first;

    final batch = _firestore.batch();
    batch.set(profile, {
      ...UserModel(
        userID: user.uid,
        email: email,
        firstName: firstName,
        parentID: invite.data()['parentID'] as String,
      ).toMap(),
      'inviteID': invite.id,
    });
    batch.update(invite.reference, {
      'status': 'active',
      'acceptedBy': user.uid,
      'acceptedName': firstName,
    });
    await batch.commit();
  }

  @override
  Future<List<InviteModel>?> getCaregiverList() async {
    final userID = _auth.currentUser!.uid;
    final userRef = _firestore.collection('users').doc(userID);
    final me = (await userRef.get()).data();
    final caregivers = _caregiversOf(me);

    final accepted =
        await _firestore
            .collection('invites')
            .where('senderID', isEqualTo: userID)
            .where('status', isEqualTo: 'active')
            .get();

    if (accepted.docs.isNotEmpty) {
      for (final doc in accepted.docs) {
        final invite = doc.data();
        caregivers
          ..removeWhere(
            (c) =>
                c['caregiverID'] == doc.id ||
                c['caregiverID'] == invite['acceptedBy'],
          )
          ..add({
            ...invite,
            'caregiverID': invite['acceptedBy'],
            'firstName': invite['acceptedName'],
          }..removeWhere((key, _) => key.startsWith('accepted')));
      }
      final batch = _firestore.batch();
      batch.update(userRef, {'caregivers': caregivers});
      for (final doc in accepted.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }

    final gone = <String>{
      for (final c in caregivers)
        if (c['status'] == 'active' && await _accountIsGone(c['caregiverID']))
          c['caregiverID'],
    };
    if (gone.isNotEmpty && me?.containsKey('inviteID') == false) {
      caregivers.removeWhere((c) => gone.contains(c['caregiverID']));
      final batch = _firestore.batch();
      batch.update(userRef, {'caregivers': caregivers});
      await _takeOverBabies(batch, me!['parentID'], gone);
      await batch.commit();
    }

    return caregivers.map(InviteModel.fromMap).toList();
  }

  @override
  Future<void> deleteCaregiver(String caregiverID) async {
    final userRef = _firestore.collection('users').doc(_auth.currentUser!.uid);
    final me = (await userRef.get()).data()!;
    final caregivers = _caregiversOf(me);
    final isActive = caregivers.any(
      (c) => c['caregiverID'] == caregiverID && c['status'] == 'active',
    );
    caregivers.removeWhere((c) => c['caregiverID'] == caregiverID);

    // Together, so nobody disappears from the list while keeping access.
    final batch = _firestore.batch();
    batch.update(userRef, {'caregivers': caregivers});
    if (isActive) {
      await _claimFamily(me['parentID']);
      await _takeOverBabies(batch, me['parentID'], {caregiverID});
      batch.update(_firestore.collection('users').doc(caregiverID), {
        'parentID': '',
        'revoked': true,
      });
    } else {
      batch.delete(_firestore.collection('invites').doc(caregiverID));
    }
    await batch.commit();
  }

  List<Map<String, dynamic>> _caregiversOf(Map<String, dynamic>? user) => [
    for (final c in user?['caregivers'] as List<dynamic>? ?? [])
      Map<String, dynamic>.from(c as Map),
  ];
}
