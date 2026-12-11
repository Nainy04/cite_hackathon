import 'package:get/get.dart';

import '../data/repositories/chat_history_repository.dart';
import '../data/repositories/chat_repository.dart';
import '../data/services/firebase_ai_service.dart';
import 'chat_view_model.dart';

class ChatBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<FirebaseAiService>(() => FirebaseAiService());
    Get.lazyPut<ChatRepository>(
      () => ChatRepository(aiService: Get.find<FirebaseAiService>()),
    );
    Get.lazyPut<ChatHistoryRepository>(() => ChatHistoryRepository());
    Get.lazyPut<ChatViewModel>(
      () => ChatViewModel(
        repository: Get.find<ChatRepository>(),
        historyRepository: Get.find<ChatHistoryRepository>(),
      ),
    );
  }
}
