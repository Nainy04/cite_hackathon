import 'package:get/get.dart';

import '../../view_models/chat_binding.dart';
import '../../views/chat/chat_view.dart';
import 'app_routes.dart';

abstract final class AppPages {
  static const String initial = AppRoutes.chat;

  static final List<GetPage<dynamic>> pages = [
    GetPage<dynamic>(
      name: AppRoutes.chat,
      page: () => const ChatView(),
      binding: ChatBinding(),
    ),
  ];
}
