import 'dart:async';
import 'dart:io';
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/predict/presentation/blocs/prediction_bloc.dart';
import 'package:get/get.dart';

class PredictionController extends GetxController {
  PredictionController() : _bloc = getIt<PredictionBloc>() {
    _subscription = _bloc.stream.listen((state) {
      currentState.value = state;
    });
  }

  final PredictionBloc _bloc;
  late final StreamSubscription<PredictionState> _subscription;

  final Rx<PredictionState> currentState =
      Rx<PredictionState>(PredictionInitial());

  void pickImage(File imageFile) {
    _bloc.add(PredictionImageSelected(imageFile));
  }

  void predict(File imageFile) {
    _bloc.add(PredictFromImage(imageFile));
  }

  void loadHistory() {
    _bloc.add(const LoadPredictionHistory());
  }

  void retryHistory() {
    _bloc.add(const LoadPredictionHistory());
  }

  void deletePredictionById(String id) {
    _bloc.add(DeletePrediction(id));
  }

  void clearError() {
    _bloc.add(const ClearPredictionState());
  }

  @override
  void onClose() {
    _subscription.cancel();
    _bloc.close();
    super.onClose();
  }
}
