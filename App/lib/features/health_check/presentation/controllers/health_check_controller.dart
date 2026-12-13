import 'dart:async';
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/health_check/blocs/health_check_bloc.dart';
import 'package:coloncare/features/health_check/domain/entities/health_check_question.dart';
import 'package:get/get.dart';

class HealthCheckController extends GetxController {
  HealthCheckController() : _bloc = getIt<HealthCheckBloc>() {
    _subscription = _bloc.stream.listen((state) {
      currentState.value = state;
    });
  }

  final HealthCheckBloc _bloc;
  late final StreamSubscription<HealthCheckState> _subscription;

  final Rx<HealthCheckState> currentState =
      Rx<HealthCheckState>(HealthCheckInitial());

  void checkForQuestions() => _bloc.add(const CheckForQuestions());

  void answerQuestion({
    required String questionId,
    required String answer,
  }) =>
      _bloc.add(AnswerQuestion(questionId: questionId, answer: answer));

  void completeHealthCheck() => _bloc.add(const CompleteHealthCheck());

  void skipToDoctorCall() => _bloc.add(const SkipToDoctorCall());

  List<HealthCheckQuestion> get currentQuestions {
    final state = currentState.value;
    if (state is QuestionsReady) return state.questions;
    return const [];
  }

  @override
  void onClose() {
    _subscription.cancel();
    _bloc.close();
    super.onClose();
  }
}
