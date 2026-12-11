import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/chat_message_model.dart';

class ChatHistoryRepository {
  static const String _fileName = 'chat_history.json';

  Future<File> _historyFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Future<List<ChatMessageModel>> loadHistory() async {
    final file = await _historyFile();
    if (!await file.exists()) return <ChatMessageModel>[];

    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! List) {
      throw const FormatException('Chat history must contain a JSON list.');
    }

    return decoded.map((entry) {
      if (entry is! Map) {
        throw const FormatException('Chat history entries must be objects.');
      }
      return ChatMessageModel.fromJson(Map<String, dynamic>.from(entry));
    }).toList();
  }

  Future<void> saveHistory(Iterable<ChatMessageModel> messages) async {
    final file = await _historyFile();
    final savedMessages = messages
        .where(
          (message) =>
              !message.isError && (message.isUser || message.text.isNotEmpty),
        )
        .map((message) => message.toJson())
        .toList();
    await file.writeAsString(jsonEncode(savedMessages), flush: true);
  }

  Future<void> clearHistory() async {
    final file = await _historyFile();
    if (await file.exists()) {
      await file.delete();
    }
  }
}
