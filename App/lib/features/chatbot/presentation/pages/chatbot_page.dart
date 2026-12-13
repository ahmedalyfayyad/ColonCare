import 'package:coloncare/core/constants/assets_manager.dart';
import 'package:coloncare/core/widgets/brand_health_icon.dart';
import 'package:coloncare/features/chatbot/presentation/blocs/chatbot_bloc.dart';
import 'package:coloncare/features/chatbot/presentation/controllers/chatbot_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_input.dart';
import '../widgets/chat_welcome.dart';

class ChatbotPage extends StatelessWidget {
  const ChatbotPage({super.key});

  @override
  Widget build(BuildContext context) {
    Get.put(ChatbotController(), tag: 'chatbot_page');
    return const _ChatbotPageContent();
  }
}

class _ChatbotPageContent extends StatelessWidget {
  const _ChatbotPageContent();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          title: const Text('AI Colon Care'),
          leading: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: BrandHealthIcon(
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Container(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                ),
                child: CircleAvatar(
                  backgroundColor:
                  Colors.blue,
                  child: ClipOval(
                    child: SvgPicture.network(
                      AssetsManager.avatarUrl,
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: _buildChatContent(context),
            ),
            const ChatInputWidget(),
          ],
        ),
    );
  }

  Widget _buildChatContent(BuildContext context) {
    final controller = Get.find<ChatbotController>(tag: 'chatbot_page');
    return Obx(() {
        final state = controller.currentState.value;
        if (state.showWelcomeMessage) {
          return const ChatWelcomeWidget();
        }

        if (state.isLoading && state.messages.isEmpty) {
          return const Center(
            child: CircularProgressIndicator(),
          );
        }

        if (state.hasError && state.messages.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 60,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                Text(
                  state.errorMessage ?? 'An error occurred',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    controller.clearError();
                  },
                  child: const Text('Try Again'),
                ),
              ],
            ),
          );
        }

        return _buildChatMessages(context, state.messages);
      });
  }

  Widget _buildChatMessages(BuildContext context, List<ChatMessage> messages) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      reverse: true,
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const SizedBox(height: 20);
        }

        final messageIndex = messages.length - index;
        final message = messages[messageIndex];

        return ChatBubbleWidget(
          message: message,
          isFirstInSequence: messageIndex == 0 ||
              messages[messageIndex - 1].isUser != message.isUser,
          isLastInSequence: messageIndex == messages.length - 1 ||
              messages[messageIndex + 1].isUser != message.isUser,
        );
      },
    );
  }
}