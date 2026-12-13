import 'dart:convert';
import 'package:coloncare/core/services/api_base_url_service.dart';
import 'package:coloncare/features/chatbot/data/models/chat_request_model.dart';
import 'package:coloncare/features/chatbot/data/models/chat_response_model.dart';
import 'package:coloncare/features/chatbot/domain/usecase/chatbot_failure.dart';
import 'package:http/http.dart' as http;

abstract class ChatbotRemoteDataSource {
  Future<ChatResponseModel> sendMessage(String message);
}

class ChatbotRemoteDataSourceImpl implements ChatbotRemoteDataSource {
  final http.Client httpClient;
  final ApiBaseUrlService apiBaseUrl;

  ChatbotRemoteDataSourceImpl({
    required this.httpClient,
    required this.apiBaseUrl,
  });

  @override
  Future<ChatResponseModel> sendMessage(String message) async {
    try {
      final request = ChatRequestModel(message: message);
      final uri = apiBaseUrl.endpoint('chat');

      final response = await httpClient.post(
        uri,
        headers: apiBaseUrl.jsonHeadersWithOpenAi(),
        body: jsonEncode(request.toJson()),
      );

      if (response.statusCode != 200) {
        throw ChatbotApiFailed(
          'Chatbot API failed (${response.statusCode}): ${response.body}',
        );
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return ChatResponseModel.fromJson(json);
    } on MissingApiBaseUrlException catch (e) {
      throw ChatbotApiFailed(e.message);
    } catch (e) {
      if (e is ChatbotApiFailed) rethrow;
      throw ChatbotApiFailed('Failed to reach chatbot server: $e');
    }
  }
}
