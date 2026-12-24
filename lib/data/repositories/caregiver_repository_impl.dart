import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:open_baby_sara/core/utils/firebase_auth_errors.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/models/user_model.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';

class CaregiverRepositoryImpl extends CaregiverRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  Future<void> createCaregiver(InviteModel caregiver) async {
    await _firestore
        .collection('invites')
        .doc(caregiver.caregiverID)
        .set(caregiver.toMap());
  }

  @override
  Future<void> signUpCaregiverAndCheck(
    String firstName,
    String email,
    String password,
  ) async {
    // Invitations are only readable by the invited address, so the account has
    // to exist before we can look for one.
    final User user;
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      user = credential.user!;
    } on FirebaseAuthException catch (e) {
      throw getFirebaseAuthErrorMessage(e.code);
    }

    try {
      await _acceptInvite(user, firstName);
    } catch (_) {
      // Do not leave an account without a family behind.
      await user.delete();
      rethrow;
    }
  }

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
    final profile = _firestore.collection('users').doc(user.uid);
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
      throw 'no_invitation_found'.tr();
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
    final caregivers = _caregiversOf((await userRef.get()).data());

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

    return caregivers.map(InviteModel.fromMap).toList();
  }

  @override
  Future<void> deleteCaregiver(String caregiverID) async {
    final userRef = _firestore.collection('users').doc(_auth.currentUser!.uid);
    final caregivers = _caregiversOf((await userRef.get()).data());
    final isActive = caregivers.any(
      (c) => c['caregiverID'] == caregiverID && c['status'] == 'active',
    );
    caregivers.removeWhere((c) => c['caregiverID'] == caregiverID);

    // Together, so nobody disappears from the list while keeping access.
    final batch = _firestore.batch();
    batch.update(userRef, {'caregivers': caregivers});
    if (isActive) {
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
