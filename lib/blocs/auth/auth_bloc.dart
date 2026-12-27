import 'package:bloc/bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:open_baby_sara/core/constant/message_constants.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/models/user_model.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';
import 'package:open_baby_sara/data/repositories/user_repository.dart';
import 'package:open_baby_sara/data/services/firebase/auth_service.dart';
import 'package:open_baby_sara/core/utils/firebase_auth_errors.dart';

import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

part 'auth_event.dart';

part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthService _authService = getIt<AuthService>();
  final UserRepository _userRepository = getIt<UserRepository>();

  Future<UserModel> _createProfile(User user, {String? firstName}) async {
    final displayName = user.displayName?.trim().split(' ').first ?? '';
    final email = user.email ?? '';
    final userModel = UserModel(
      userID: user.uid,
      email: email,
      parentID: const Uuid().v4(),
      firstName:
          firstName ??
          (displayName.isNotEmpty ? displayName : email.split('@').first),
      caregivers: [],
      createdAt: DateTime.now(),
    );
    await _userRepository.createUserInFireStore(userModel);
    return userModel;
  }

  AuthBloc() : super(AuthInitial()) {
    on<RegisterUser>((event, emit) async {
      emit(AuthLoading());
      try {
        final user = await _authService.registerWithEmailAndPassword(
          event.email,
          event.password,
        );
        if (user != null) {
          emit(
            Authenticated(
              userModel: await _createProfile(user, firstName: event.firstname),
            ),
          );
        } else {
          emit(AuthFailure('auth_error_generic'.tr()));
        }
      } on FirebaseAuthException catch (e) {
        emit(AuthFailure(getFirebaseAuthErrorMessage(e.code)));
      } catch (e) {
        debugPrint('Registration failed: $e');
        emit(AuthFailure('auth_error_generic'.tr()));
      }
    });
    on<SignInWithEmailAndPassword>((event, emit) async {
      emit(AuthLoading());
      try {
        await _userRepository.signInEmailAndPassword(
          event.email,
          event.password,
        );
        await Future.delayed(Duration(milliseconds: 300));
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          await Future.delayed(Duration(milliseconds: 300));
          // Signing up can stop halfway (account made, profile refused or
          // offline). Without this the parent could never get in again.
          var userModel = await _userRepository.getCurrentUser();
          if (userModel == null &&
              await getIt<CaregiverRepository>().isWaitingForVerification(
                user.uid,
              )) {
            // Invited, but not in the family yet: no family of their own.
            await _userRepository.signOut();
            emit(AuthFailure('caregiver_verify_first'.tr()));
            return;
          }
          userModel ??= await _createProfile(user);
          emit(Authenticated(userModel: userModel));
        } else {
          emit(AuthFailure('auth_error_no_user'.tr()));
        }
      } on FirebaseAuthException catch (e) {
        final errorMessage = getFirebaseAuthErrorMessage(e.code);
        emit(AuthFailure(errorMessage));
      } catch (e) {
        debugPrint('Sign-in failed: $e');
        emit(AuthFailure('auth_error_generic'.tr()));
      }
    });
    on<SignInWithGoogle>((event, emit) async {
      emit(AuthLoading());
      try {
        debugPrint(
          'AuthBloc: Starting Google Sign-In... (isSignUp: ${event.isSignUp})',
        );
        final user = await _authService.signInWithGoogle();
        if (user == null) {
          // User cancelled Google Sign-In, return to unauthenticated state
          debugPrint('AuthBloc: Google Sign-In cancelled by user');
          emit(Unauthenticated());
          return;
        }

        debugPrint('AuthBloc: Google Sign-In successful, user ID: ${user.uid}');
        await Future.delayed(Duration(milliseconds: 300));

        // Check if user exists in Firestore
        var userModel = await _userRepository.getCurrentUser();

        // If this is a sign up flow and user already exists, emit UserAlreadyExists
        if (event.isSignUp && userModel != null) {
          debugPrint('AuthBloc: User already exists during sign up flow');
          emit(UserAlreadyExists());
          return;
        }

        // If this is a sign in flow and user doesn't exist, emit error
        if (!event.isSignUp && userModel == null) {
          debugPrint('AuthBloc: User not found during sign in flow');
          emit(AuthFailure('auth_error_no_user'.tr()));
          return;
        }

        // If user doesn't exist in Firestore, create new user (only for sign up flow)
        if (userModel == null) {
          debugPrint(
            'AuthBloc: User not found in Firestore, creating new user...',
          );
          userModel = await _createProfile(user);
          debugPrint('AuthBloc: New user created in Firestore');
        } else {
          debugPrint('AuthBloc: Existing user found in Firestore');
        }

        emit(Authenticated(userModel: userModel));
        debugPrint('AuthBloc: Authentication successful');
      } on FirebaseAuthException catch (e) {
        debugPrint('AuthBloc: FirebaseAuthException: ${e.code} - ${e.message}');
        debugPrint('AuthBloc: Stack trace: ${e.stackTrace}');
        final errorMessage = getFirebaseAuthErrorMessage(e.code);
        emit(AuthFailure(errorMessage));
      } catch (e, stackTrace) {
        debugPrint('AuthBloc: Google Sign-In Error: ${e.toString()}');
        debugPrint('AuthBloc: Stack trace: $stackTrace');
        // Provide a more user-friendly error message
        String errorMessage = 'auth_error_generic'.tr();
        if (e.toString().contains('network') ||
            e.toString().contains('connection')) {
          errorMessage = 'load_error_body'.tr();
        } else if (e.toString().contains('cancelled') ||
            e.toString().contains('cancel')) {
          emit(Unauthenticated());
          return;
        }
        emit(AuthFailure(errorMessage));
      }
    });
    on<AppStarted>((event, emit) async {
      try {
        final user = await _userRepository.getCurrentUser();
        emit(user != null ? Authenticated(userModel: user) : Unauthenticated());
      } catch (e) {
        debugPrint('Could not load profile: $e');
        emit(AuthProfileUnavailable());
      }
    });
    on<SignOut>((event, emit) async {
      await _userRepository.signOut();
      emit(AuthSignOut());
    });
    on<ChangePassword>((event, emit) async {
      final signedIn = state;
      emit(AuthLoading());
      try {
        await _userRepository.changePassword(event.password);
        emit(PasswordChanged(MessageConstants.saveSuccess));
      } catch (e) {
        emit(AuthFailure(e.toString()));
      }
      // Other pages read the user's name from this state.
      emit(signedIn);
    });

    on<DeleteUser>((event, emit) async {
      final signedIn = state;
      emit(AuthLoading());
      try {
        final deleted = await _userRepository.deleteUser(
          password: event.password,
        );
        emit(deleted ? UserDeleted() : signedIn);
      } catch (e) {
        debugPrint('Deleting the account failed: $e');
        // Texts are meant for the user, everything else is technical.
        emit(AuthFailure(e is String ? e : 'delete_failed'.tr()));
        emit(signedIn);
      }
    });

    on<ForgotPasswordUser>((event, emit) async {
      emit(AuthLoading());
      try {
        await _userRepository.forgotPassword(event.email);
        emit(ForgotPasswordSuccess());
      } catch (e) {
        debugPrint('Password reset failed: $e');
        emit(AuthFailure('auth_error_generic'.tr()));
      }
    });
  }
}
