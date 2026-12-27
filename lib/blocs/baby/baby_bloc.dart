import 'dart:async';
import 'dart:io';
import 'package:bloc/bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:open_baby_sara/core/utils/shared_prefs_helper.dart';
import 'package:open_baby_sara/data/repositories/locator.dart';
import 'package:open_baby_sara/data/repositories/baby_repository.dart';
import 'package:gender_picker/source/enums.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:open_baby_sara/data/models/baby_model.dart';
import 'package:meta/meta.dart';

part 'baby_event.dart';

part 'baby_state.dart';

class BabyBloc extends Bloc<BabyEvent, BabyState> {
  final BabyRepository _babyRepository = getIt<BabyRepository>();

  /// Other states (saving, picking a gender…) replace [BabyLoaded]; remember
  /// it so the rest of the app does not have to start over.
  BabyLoaded? _lastLoaded;
  String? _lastLoadedFor;

  BabyModel? babyById(String babyID) =>
      _lastLoaded?.babies.where((b) => b.babyID == babyID).firstOrNull;

  @override
  void onChange(Change<BabyState> change) {
    super.onChange(change);
    final next = change.nextState;
    if (next is BabyLoaded) {
      _lastLoaded = next;
      _lastLoadedFor = FirebaseAuth.instance.currentUser?.uid;
    }
  }

  /// The photo is a bonus: a failed upload must not cost the baby's profile.
  Future<void> _storePhoto(String babyID, File file) async {
    await _babyRepository.saveBabyImageLocally(babyID, file.path);
    await _uploadPhoto(babyID, file);
  }

  Future<void> _uploadPhoto(String babyID, File file) async {
    try {
      final url = await _babyRepository.uploadBabyImageToFile(babyID, file);
      if (url != null) {
        await _babyRepository.updateBaby(babyID, {'imageUrl': url});
      }
    } catch (e) {
      debugPrint('Photo upload failed: $e');
    }
  }

  Future<String> _createBaby({
    String? id,
    required String firstName,
    required String gender,
    required DateTime dateTime,
    Map<String, String>? nighttimeHours,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User not logged in');
    final userDoc =
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
    final babyID = id ?? const Uuid().v4();
    await _babyRepository.createBaby(
      BabyModel(
        firstName: firstName,
        gender: gender,
        userID: user.uid,
        babyID: babyID,
        parentID: userDoc.data()!['parentID'] as String,
        dateTime: dateTime,
        nighttimeHours: nighttimeHours,
      ),
    );
    return babyID;
  }

  late final StreamSubscription<User?> _userChanges;

  @override
  Future<void> close() {
    _userChanges.cancel();
    return super.close();
  }

  BabyBloc() : super(BabyInitial()) {
    // Two families may use one phone: never carry a baby over to the next one.
    _userChanges = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (_lastLoaded != null && _lastLoadedFor != user?.uid) {
        add(ForgetBabies());
      }
    });
    on<ForgetBabies>((event, emit) {
      if (_lastLoadedFor == FirebaseAuth.instance.currentUser?.uid) return;
      _lastLoaded = null;
      _lastLoadedFor = null;
      emit(BabyInitial());
    });

    on<RegisterBabies>((event, emit) async {
      emit(BabyLoading());
      try {
        for (final baby in event.babies) {
          await _createBaby(
            id: baby.id,
            firstName: baby.firstName,
            gender: baby.gender,
            dateTime: baby.dateTime,
          );
        }
        emit(BabySuccess());
      } catch (e) {
        emit(BabyFailure(e.toString()));
      }
    });

    // Fetch babies from user account...
    on<LoadBabies>((event, emit) async {
      // Never show the babies of somebody who has signed out.
      final previous =
          _lastLoadedFor == FirebaseAuth.instance.currentUser?.uid
              ? _lastLoaded
              : null;
      if (previous == null) {
        emit(BabyLoading());
      } else if (state is! BabyLoaded) {
        emit(previous);
      }
      try {
        final babies = await _babyRepository.getBabies();
        final savedID =
            previous?.selectedBaby?.babyID ??
            await SharedPrefsHelper.getSelectedBabyID();
        final selected =
            babies.where((b) => b.babyID == savedID).firstOrNull ??
            babies.firstOrNull;
        final image =
            selected == null
                ? null
                : await _babyRepository.getLocalBabyImage(selected.babyID);
        emit(
          BabyLoaded(
            babies: babies,
            selectedBaby: selected,
            imagePath: image?.path,
          ),
        );
      } catch (e) {
        debugPrint('LoadBabies error: $e');
        // Keep showing what we have; only a first load needs an error screen.
        if (previous == null) emit(BabyFailure(e.toString()));
      }
    });
    on<GetBabyInfo>((event, emit) async {
      emit(BabyLoading());
      try {
        final babyModel = await _babyRepository.getSelectedBaby(event.babyID);
        if (babyModel != null) {
          emit(GotBabyInfo(babyModel: babyModel));
        }
      } catch (e) {
        debugPrint(e.toString());
        emit(BabyFailure('Get Baby selected Error!: ${e.toString()}'));
      }
    });
    on<onGenderSelectedEvent>((event, emit) {
      emit(onGenderSelectedState(newGender: event.gender));
    });
    on<UploadBabyImage>((event, emit) async {
      emit(BabyLoading());
      final newImageUrl = await _babyRepository.uploadBabyImage(event.babyID);
      if (newImageUrl != null) {
        final updatedBaby = await _babyRepository.getSelectedBaby(event.babyID);
        if (updatedBaby != null) {
          emit(GotBabyInfo(babyModel: updatedBaby));
        } else {
          emit(BabyFailure('Baby not found'));
        }
      } else {
        emit(BabyFailure('Image upload failed'));
      }
    });
    on<UpdatedBaby>((event, emit) async {
      emit(BabyLoading());
      try {
        if (event.updatedFields.isNotEmpty) {
          await _babyRepository.updateBaby(event.babyID, event.updatedFields);
        }
        if (event.photo != null) await _storePhoto(event.babyID, event.photo!);
        emit(BabyUpdated());
      } catch (e) {
        emit(BabyFailure(e.toString()));
      }
    });
    on<DeletedBaby>((event, emit) async {
      emit(BabyLoading());
      try {
        await _babyRepository.deleteBaby(event.babyID);
        emit(BabyDeleted());
      } catch (e) {
        emit(BabyFailure(e.toString()));
      }
    });
    on<AddBaby>((event, emit) async {
      emit(BabyLoading());
      try {
        final babyID = await _createBaby(
          firstName: event.firstName,
          gender: event.gender,
          dateTime: event.dateTime,
          nighttimeHours: event.nighttimeHours,
        );
        if (event.file != null) await _storePhoto(babyID, event.file!);
        emit(AddedBaby());
      } catch (e) {
        emit(BabyFailure(e.toString()));
      }
    });
    on<SelectBaby>((event, emit) async {
      if (state is BabyLoaded) {
        final currentState = state as BabyLoaded;

        final file = await _babyRepository.getLocalBabyImage(
          event.selectBabyModel.babyID,
        );

        emit(
          BabyLoaded(
            babies: currentState.babies,
            selectedBaby: event.selectBabyModel,
            imagePath: file?.path,
          ),
        );
      }
    });

    on<SaveBabyImage>((event, emit) async {
      try {
        final directory = await getApplicationDocumentsDirectory();
        final savePath = '${directory.path}/baby_images';
        final folder = Directory(savePath);

        if (!await folder.exists()) {
          await folder.create(recursive: true);
        }

        final filePath = '$savePath/${event.babyID}.jpg';
        await event.imageFile.copy(filePath);
      } catch (e) {
        emit(BabyFailure('Failed to save image: ${e.toString()}'));
      }
    });

    on<UpdateBabyImageLocal>((event, emit) async {
      final newPath = await _babyRepository.saveBabyImageLocally(
        event.babyID,
        event.imagePath,
      );
      if (newPath != null) {
        unawaited(_uploadPhoto(event.babyID, File(newPath)));
        if (state is BabyLoaded) {
          final current = state as BabyLoaded;
          emit(BabyLoaded(
            babies: current.babies,
            selectedBaby: current.selectedBaby,
            imagePath: newPath,
          ));
        } else {
          emit(BabyImagePathLoaded(imagePath: newPath));
        }
      } else {
        emit(BabyFailure('Failed to save image.'));
      }
    });

    on<LoadBabyImagePath>((event, emit) async {
      final file = await _babyRepository.getLocalBabyImage(event.babyID);
      if (file != null) {
        if (state is BabyLoaded) {
          final current = state as BabyLoaded;
          emit(BabyLoaded(
            babies: current.babies,
            selectedBaby: current.selectedBaby,
            imagePath: file.path,
          ));
        } else {
          emit(BabyImagePathLoaded(imagePath: file.path));
        }
      }
    });
  }
}
