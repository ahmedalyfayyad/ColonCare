import 'package:coloncare/core/utils/app_animations.dart';
import 'package:coloncare/core/utils/app_haptics.dart';
import 'package:coloncare/features/chatbot/presentation/blocs/chatbot_bloc.dart';
import 'package:coloncare/features/chatbot/presentation/controllers/chatbot_controller.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ChatInputWidget extends StatefulWidget {
  const ChatInputWidget({super.key});

  @override
  State<ChatInputWidget> createState() => _ChatInputWidgetState();
}

class _ChatInputWidgetState extends State<ChatInputWidget> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final RxString _currentText = ''.obs;
  late final ChatbotController _chatbotController;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _currentText.close();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _chatbotController = Get.find<ChatbotController>(tag: 'chatbot_page');
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
        final state = _chatbotController.currentState.value;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(
                color: Colors.grey[300]!,
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 8,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Obx(() => _buildTextField(context, state)),
              ),
              const SizedBox(width: 12),
              Obx(() => _buildSendButton(context, state)),
            ],
          ),
        );
      });
  }

  Widget _buildTextField(BuildContext context, ChatbotState state) {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      maxLines: 4,
      minLines: 1,
      enabled: !state.isLoading,
      decoration: InputDecoration(
        hintText: 'Type your message...',
        hintStyle: TextStyle(
          color: Colors.grey[500],
        ),
        filled: true,
        fillColor: Colors.grey[50],
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 12,
        ),
        suffixIcon: _currentText.value.isNotEmpty
            ? IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () {
            AppHaptics.selection();
            _clearInput();
          },
          color: Colors.grey[500],
        )
            : null,
      ),
      onChanged: (value) => _currentText.value = value,
      onSubmitted: (value) {
        if (value.trim().isNotEmpty && !state.isLoading) {
          AppHaptics.medium();
          _sendMessage(value.trim());
        }
      },
    );
  }

  Widget _buildSendButton(BuildContext context, ChatbotState state) {
    final isEnabled = _currentText.value.trim().isNotEmpty && !state.isLoading;

    return ScaleAnimation(
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: isEnabled
              ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).primaryColor,
              Theme.of(context).primaryColor.withOpacity(0.8),
            ],
          )
              : null,
          color: !isEnabled ? Colors.grey[300] : null,
          boxShadow: isEnabled
              ? [
            BoxShadow(
              color: Theme.of(context).primaryColor.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: isEnabled
                ? () {
                    AppHaptics.medium();
                    _sendMessage(_currentText.value.trim());
                  }
                : null,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              padding: const EdgeInsets.all(14),
              child: state.isLoading
                  ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(
                Icons.send,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _sendMessage(String message) {
    if (message.isEmpty) return;

    _chatbotController.sendMessage(message);
    _clearInput();
    _focusNode.unfocus();
  }

  void _clearInput() {
    _controller.clear();
    _currentText.value = '';
  }
}