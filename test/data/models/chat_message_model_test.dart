import 'package:cite_hackathon/data/models/chat_message_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chat history serialization preserves response metadata', () {
    final timestamp = DateTime.utc(2026, 12, 11, 12);
    final message = ChatMessageModel(
      id: 'assistant-1',
      text: 'Here is the response.',
      isUser: false,
      timestamp: timestamp,
      hasAudio: true,
      totalTokens: 42,
      responseDuration: const Duration(milliseconds: 1250),
      modelName: 'gemini-fast',
      isFailover: true,
    );

    final restored = ChatMessageModel.fromJson(message.toJson());

    expect(restored.id, message.id);
    expect(restored.text, message.text);
    expect(restored.isUser, message.isUser);
    expect(restored.timestamp, timestamp);
    expect(restored.hasAudio, isTrue);
    expect(restored.totalTokens, 42);
    expect(restored.responseDuration, const Duration(milliseconds: 1250));
    expect(restored.modelName, 'gemini-fast');
    expect(restored.isFailover, isTrue);
    expect(restored.imageBytes, isNull);
  });
}
