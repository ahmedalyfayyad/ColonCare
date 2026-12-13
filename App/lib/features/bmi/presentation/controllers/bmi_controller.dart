import 'dart:async';
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/bmi/presentation/blocs/bmi_bloc.dart';
import 'package:coloncare/features/bmi/presentation/blocs/bmi_event.dart';
import 'package:coloncare/features/bmi/presentation/blocs/bmi_state.dart';
import 'package:get/get.dart';

class BmiController extends GetxController {
  BmiController() : _bloc = getIt<BmiBloc>() {
    _subscription = _bloc.stream.listen((state) {
      currentState.value = state;
    });
  }

  final BmiBloc _bloc;
  late final StreamSubscription<BmiState> _subscription;

  final Rx<BmiState> currentState = Rx<BmiState>(const BmiInitial());

  void changeInput({double? weight, double? height, String? notes}) {
    _bloc.add(BmiInputChanged(weight: weight, height: height, notes: notes));
  }

  void calculate({
    required double weight,
    required double height,
    String? notes,
  }) {
    _bloc.add(BmiCalculateRequested(weight: weight, height: height, notes: notes));
  }

  void loadHistory() {
    _bloc.add(const BmiHistoryRequested());
  }

  void deleteRecord(String id) {
    _bloc.add(BmiRecordDeleted(id));
  }

  void retryHistory() {
    _bloc.add(const BmiHistoryRequested());
  }

  @override
  void onClose() {
    _subscription.cancel();
    _bloc.close();
    super.onClose();
  }
}
