import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/models/user_model.dart';

abstract class UserRepository {
  Future<void> createUserInFireStore(UserModel user);
  Future<void> signInEmailAndPassword(String email, String password);
  Future<UserModel?> getCurrentUser();
  Future<void> signOut();
  Future<void> addCaregiverInUser(InviteModel caregiver);
  Future<void> changePassword(String password);

  /// Deletes the account and everything that belongs to it, after checking
  /// once more who is asking ([password], or a Google sign-in). Returns false
  /// when that check was cancelled.
  Future<bool> deleteUser({String? password});
  Future<void> forgotPassword(String email);
}
