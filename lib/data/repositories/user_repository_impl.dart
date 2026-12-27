import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:open_baby_sara/core/utils/firebase_auth_errors.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/models/user_model.dart';
import 'package:open_baby_sara/data/repositories/baby_repository.dart';
import 'package:open_baby_sara/data/repositories/baby_repsitory_impl.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/repositories/user_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UserRepositoryImpl implements UserRepository {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  @override
  Future<void> createUserInFireStore(UserModel user) async {
    await _firestore.collection('users').doc(user.userID).set(user.toMap());
  }

  @override
  Future<void> signInEmailAndPassword(String email, String password) async {
    await _firebaseAuth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  @override
  Future<UserModel?> getCurrentUser() async {
    final user = _firebaseAuth.currentUser;
    if (user != null) {
      final doc = await _firestore.collection('users').doc(user.uid).get();

      if (doc.exists && doc.data() != null) {
        return UserModel.fromMap(doc.data()!);
      } else {
        print(
          'Firestore document does not exist or has no data for user: ${user.uid}',
        );
        return null;
      }
    }

    return null;
  }

  @override
  Future<void> signOut() async {
    // Sign out from Firebase Auth
    final user = _firebaseAuth.currentUser;
    if (user != null) {
      await _firebaseAuth.signOut();
    }
    // Also sign out from Google Sign-In to clear cached account
    await _googleSignIn.signOut();
  }

  @override
  Future<void> addCaregiverInUser(InviteModel caregiver) async {
    final user = _firebaseAuth.currentUser;
    await _firestore.collection('users').doc(user!.uid).update({
      'caregivers': FieldValue.arrayUnion([caregiver.toMap()]),
    });
  }

  @override
  Future<void> changePassword(String password) async {
    final user = _firebaseAuth.currentUser;
    try {
      await user!.updatePassword(password);
    } on FirebaseAuthException catch (e) {
      throw getFirebaseAuthErrorMessage(e.code);
    }
  }

  @override
  Future<bool> deleteUser({String? password}) async {
    final user = _firebaseAuth.currentUser!;
    try {
      // First of all: Firebase refuses to delete an account that signed in
      // long ago, and by then the data would already be gone.
      if (!await _confirmIdentity(user, password)) return false;

      final profile = _firestore.collection('users').doc(user.uid);
      final data = (await profile.get(_server).timeout(_timeout)).data();
      if (data != null) await _deleteFamilyData(user.uid, data);

      final photos =
          await FirebaseStorage.instance
              .ref('users/${user.uid}/baby_image')
              .listAll();
      await Future.wait(photos.items.map((photo) => photo.delete()));

      if (data != null) await profile.delete().timeout(_timeout);
      await user.delete();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(BabyRepositoryImpl.knownBabiesKey(user.uid));
    } on FirebaseAuthException catch (e) {
      throw getFirebaseAuthErrorMessage(e.code);
    }
    await _googleSignIn.signOut();
    return true;
  }

  static const _server = GetOptions(source: Source.server);
  static const _timeout = Duration(seconds: 20);

  Future<bool> _confirmIdentity(User user, String? password) async {
    final AuthCredential credential;
    if (password != null) {
      credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
    } else {
      await _googleSignIn.signOut();
      final account = await _googleSignIn.signIn();
      if (account == null) return false;
      final google = await account.authentication;
      credential = GoogleAuthProvider.credential(
        accessToken: google.accessToken,
        idToken: google.idToken,
      );
    }
    await user.reauthenticateWithCredential(credential);
    return true;
  }

  Future<void> _deleteFamilyData(String uid, Map<String, dynamic> me) async {
    final babies = getIt<BabyRepository>();
    final parentID = me['parentID'] as String? ?? '';
    final caregiverIDs = {
      for (final c in me['caregivers'] as List<dynamic>? ?? [])
        if (c['status'] != 'pending') c['caregiverID'] as String,
    };

    final invites = await _firestore
        .collection('invites')
        .where('senderID', isEqualTo: uid)
        .get(_server)
        .timeout(_timeout);
    for (final invite in invites.docs) {
      // Accepted, but not in the parent's own list yet.
      final acceptedBy = invite.data()['acceptedBy'] as String?;
      if (acceptedBy != null) caregiverIDs.add(acceptedBy);
    }

    if (parentID.isNotEmpty) {
      final family = await _firestore
          .collection('babies')
          .where('parentID', isEqualTo: parentID)
          .get(_server)
          .timeout(_timeout);
      final invited = me.containsKey('inviteID');
      var keptSome = false;
      for (final baby in family.docs) {
        // Caregivers who joined with an old app version look like parents.
        // So never touch a baby that somebody else brought into the family.
        final creator = baby.data()['userID'];
        if (!invited && (creator == uid || caregiverIDs.contains(creator))) {
          await babies.deleteBaby(baby.id);
        } else {
          keptSome = true;
          await babies.forgetBaby(baby.id);
        }
      }

      if (!invited) {
        for (final id in caregiverIDs) {
          await _ignoreRefusal(
            _firestore.collection('users').doc(id).update({
              'parentID': '',
              'revoked': true,
            }),
          );
        }
        if (!keptSome) {
          await _ignoreRefusal(
            _firestore.collection('families').doc(parentID).delete(),
          );
        }
      }
    }

    for (final invite in invites.docs) {
      await invite.reference.delete().timeout(_timeout);
    }
  }

  /// For documents that may not exist (any more), which the rules refuse.
  Future<void> _ignoreRefusal(Future<void> write) async {
    try {
      await write.timeout(_timeout);
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied' && e.code != 'not-found') rethrow;
    }
  }

  @override
  Future<void> forgotPassword(String email) async {
    try {
      await _firebaseAuth.sendPasswordResetEmail(email: email);
    } catch (e) {
      throw Exception(e.toString());
    }
  }
}
