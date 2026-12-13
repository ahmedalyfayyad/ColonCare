import 'dart:async';
import 'package:coloncare/core/di/injector.dart';
import 'package:coloncare/features/chatbot/presentation/blocs/chatbot_bloc.dart';
import 'package:get/get.dart';

class ChatbotController extends GetxController {
  ChatbotController() : _bloc = getIt<ChatbotBloc>() {
    _subscription = _bloc.stream.listen((state) {
      currentState.value = state;
    });
  }

  final ChatbotBloc _bloc;
  late final StreamSubscription<ChatbotState> _subscription;

  final Rx<ChatbotState> currentState = Rx<ChatbotState>(const ChatbotInitial());

  void sendMessage(String message) {
    _bloc.add(ChatbotMessageSent(message));
  }

  void clearError() {
    _bloc.add(ChatbotErrorCleared());
  }

  void clearConversation() {
    _bloc.add(ChatbotMessageCleared());
  }

  @override
  void onClose() {
    _subscription.cancel();
    _bloc.close();
    super.onClose();
  }
}
