import 'dart:typed_data';

import '../models/chat_turn.dart';
import '../services/firebase_ai_service.dart';

class ChatRepository {
  // Keep the binding parameter public while retaining a private service field.
  ChatRepository({required FirebaseAiService aiService})
    : _aiService = aiService; // ignore: prefer_initializing_formals

  final FirebaseAiService _aiService;

  String get primaryModel => _aiService.primaryModel;
  List<String> get availableModels => _aiService.availableModels;

  void warmUp() => _aiService.warmUp();

  void restoreHistory(Iterable<ChatTurn> turns) {
    _aiService.restoreHistory(turns);
  }

  Stream<String> sendPromptStream({
    required String prompt,
    Uint8List? imageBytes,
    String? imageMimeType,
    Uint8List? audioBytes,
    String? audioMimeType,
    String? preferredModel,
    Iterable<ChatTurn> additionalContext = const <ChatTurn>[],
    void Function(String modelName, bool isFailover)? onModelSelected,
    void Function(AiResponseMetrics metrics)? onResponseMetrics,
  }) {
    return _aiService.sendMessageStream(
      prompt: prompt,
      imageBytes: imageBytes,
      imageMimeType: imageMimeType,
      audioBytes: audioBytes,
      audioMimeType: audioMimeType,
      preferredModel: preferredModel,
      additionalContext: additionalContext,
      onModelSelected: onModelSelected,
      onResponseMetrics: onResponseMetrics,
    );
  }

  void resetSession() {
    _aiService.resetChat();
  }
}
