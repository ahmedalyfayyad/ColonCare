import 'dart:async';
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/medicine/presentation/blocs/medicine_bloc.dart';
import 'package:coloncare/features/medicine/presentation/blocs/medicine_event.dart';
import 'package:coloncare/features/medicine/presentation/blocs/medicine_state.dart';
import 'package:get/get.dart';

class MedicineController extends GetxController {
  MedicineController() : _bloc = getIt<MedicineBloc>() {
    _subscription = _bloc.stream.listen((state) {
      currentState.value = state;
    });
  }

  final MedicineBloc _bloc;
  late final StreamSubscription<MedicineState> _subscription;

  final Rx<MedicineState> currentState = Rx<MedicineState>(const MedicineInitial());

  Stream<MedicineState> get stream => _bloc.stream;

  void loadToday() => _bloc.add(const LoadTodaysMedicines());
  void loadAll() => _bloc.add(const LoadAllMedicines());

  void saveMedicine({
    required String title,
    required String purpose,
    required DateTime startDate,
    DateTime? endDate,
    required int hourInterval,
    List<String> daysOfWeek = const [],
    String? medicineId,
  }) {
    _bloc.add(
      SaveMedicineEvent(
        title: title,
        purpose: purpose,
        startDate: startDate,
        endDate: endDate,
        hourInterval: hourInterval,
        daysOfWeek: daysOfWeek,
        medicineId: medicineId,
      ),
    );
  }

  void deleteMedicine(String medicineId) =>
      _bloc.add(DeleteMedicineEvent(medicineId));

  void toggleActive({
    required String medicineId,
    required bool active,
  }) =>
      _bloc.add(ToggleActiveEvent(medicineId: medicineId, active: active));

  void markTaken({
    required String medicineId,
    required bool taken,
    bool isFirstDoseOfDay = false,
  }) =>
      _bloc.add(
        MarkTakenEvent(
          medicineId: medicineId,
          taken: taken,
          isFirstDoseOfDay: isFirstDoseOfDay,
        ),
      );

  @override
  void onClose() {
    _subscription.cancel();
    _bloc.close();
    super.onClose();
  }
}
