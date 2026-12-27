import 'package:bloc/bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/models/invite_model.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository.dart';
import 'package:open_baby_sara/data/repositories/caregiver_repository_impl.dart'
    show NoInvitation;
import 'package:open_baby_sara/data/repositories/user_repository.dart';
import 'package:open_baby_sara/data/services/firebase/auth_service.dart';
import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

part 'caregiver_event.dart';

part 'caregiver_state.dart';

class CaregiverBloc extends Bloc<CaregiverEvent, CaregiverState> {
  final CaregiverRepository _caregiverRepository = getIt<CaregiverRepository>();
  final UserRepository _userRepository = getIt<UserRepository>();
  final AuthService _authService = getIt<AuthService>();

  CaregiverBloc() : super(CaregiverInitial()) {
    on<CreateCaregiver>((event, emit) async {
      emit(CaregiverLoading());
      try {
        final user = FirebaseAuth.instance.currentUser;
        var userMap =
            (await FirebaseFirestore.instance
                    .collection('users')
                    .doc(user!.uid)
                    .get())
                .data();
        final String parentID = userMap!['parentID'];

        InviteModel newCaregiver = InviteModel(
          senderID: user.uid,
          // Firebase signs people in with a lower-case address.
          receiverEmail: event.email.trim().toLowerCase(),
          parentID: parentID,
          status: 'pending',
          createdAt: DateTime.now(),
          caregiverID: Uuid().v4(),
          firstName: event.firstName.trim(),
        );
        await _caregiverRepository.createCaregiver(newCaregiver);
        await _userRepository.addCaregiverInUser(newCaregiver);
        emit(CaregiverAdded());
      } catch (e) {
        emit(CaregiverError(e.toString()));
      }
    });
    on<CaregiverSignUp>((event, emit) async {
      emit(CaregiverLoading());
      try {
        final joined = await _caregiverRepository.signUpCaregiverAndCheck(
          event.firstName,
          event.email,
          event.password,
          languageCode: event.languageCode,
        );
        emit(joined ? CaregiverSignedUp() : CaregiverVerificationNeeded());
      } catch (e) {
        emit(CaregiverError(e.toString()));
      }
    });
    on<CaregiverEmailConfirmed>((event, emit) async {
      emit(CaregiverLoading());
      try {
        emit(
          await _caregiverRepository.finishCaregiverSignUp()
              ? CaregiverSignedUp()
              : CaregiverVerificationNeeded(
                message: 'verify_email_waiting'.tr(),
                isProblem: true,
              ),
        );
      } on NoInvitation catch (e) {
        emit(CaregiverError(e.toString()));
      } catch (e) {
        emit(
          CaregiverVerificationNeeded(message: e.toString(), isProblem: true),
        );
      }
    });
    on<ResendCaregiverEmail>((event, emit) async {
      emit(CaregiverLoading());
      try {
        await _caregiverRepository.resendVerification(
          languageCode: event.languageCode,
        );
        emit(CaregiverVerificationNeeded(message: 'verify_email_sent'.tr()));
      } catch (e) {
        emit(
          CaregiverVerificationNeeded(message: e.toString(), isProblem: true),
        );
      }
    });
    on<CancelCaregiverSignUp>((event, emit) async {
      emit(CaregiverLoading());
      try {
        await _caregiverRepository.cancelCaregiverSignUp();
      } catch (e) {
        debugPrint('Could not cancel the sign-up: $e');
      }
      emit(CaregiverInitial());
    });
    on<CaregiverSignUpWithGoogle>((event, emit) async {
      emit(CaregiverLoading());
      try {
        // First, perform Google Sign-In
        final user = await _authService.signInWithGoogle();
        if (user == null) {
          // User cancelled Google Sign-In, return to initial state
          emit(CaregiverInitial());
          return;
        }

        // Extract user information from Google account
        final email = user.email ?? '';
        if (email.isEmpty) {
          emit(CaregiverError('Email not found in Google account'));
          return;
        }

        final displayName = user.displayName ?? 'User';
        final firstName = displayName.split(' ').first;

        // Email kontrolü ve Firestore işlemlerini yap
        await _caregiverRepository.signUpCaregiverWithGoogle(firstName, email);
        emit(CaregiverSignedUp());
      } catch (e) {
        emit(CaregiverError(e.toString()));
      }
    });
    on<GetCaregivers>((event, emit) async {
      try {
        final caregiverList = await _caregiverRepository.getCaregiverList();
        emit(GetCaregiverList(caregiverList: caregiverList ?? []));
      } catch (e) {
        emit(CaregiverError(e.toString()));
      }
    });

    on<DeleteCaregiver>((event, emit) async {
      try {
        await _caregiverRepository.deleteCaregiver(event.caregiverID);
        emit(CaregiverDeleted());
      } catch (e) {
        emit(CaregiverError(e.toString()));
      }
    });
  }
}
