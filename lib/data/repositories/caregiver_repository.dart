import 'package:open_baby_sara/data/models/invite_model.dart';

abstract class CaregiverRepository {
  Future<void> createCaregiver(InviteModel caregiver);

  /// Creates the account, or continues with one whose sign-up was not
  /// finished. Returns false while the address still has to be confirmed; a
  /// message is on its way then.
  Future<bool> signUpCaregiverAndCheck(
    String firstName,
    String email,
    String password, {
    String? languageCode,
  });

  /// Joins the family once the address is confirmed. False if it is not yet.
  Future<bool> finishCaregiverSignUp();
  Future<void> resendVerification({String? languageCode});

  /// Gives up a sign-up that was not finished, so the address is free again.
  Future<void> cancelCaregiverSignUp();

  /// Whether this account still has to confirm its address to join a family.
  Future<bool> isWaitingForVerification(String userID);
  Future<void> signUpCaregiverWithGoogle(
    String firstName,
    String email,
  );
  Future<List<InviteModel>?> getCaregiverList();
  Future<void> deleteCaregiver(String caregiverID);
}
