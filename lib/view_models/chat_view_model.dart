import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../core/constants/ai_constants.dart';
import '../data/models/chat_message_model.dart';
import '../data/models/chat_turn.dart';
import '../data/repositories/chat_history_repository.dart';
import '../data/repositories/chat_repository.dart';

class ChatViewModel extends GetxController {
  // Keep the binding parameter public while retaining a private repository field.
  ChatViewModel({
    required ChatRepository repository,
    required this._historyRepository,
  }) : _repository = repository; // ignore: prefer_initializing_formals

  final ChatRepository _repository;
  final ChatHistoryRepository _historyRepository;
  final ImagePicker _imagePicker = ImagePicker();
  final AudioRecorder _audioRecorder = AudioRecorder();

  final RxList<ChatMessageModel> messages = <ChatMessageModel>[].obs;
  final RxBool isLoading = false.obs;
  final RxBool isHistoryLoading = true.obs;
  final RxBool isVoiceRequest = false.obs;
  final RxBool isImageRequest = false.obs;
  final RxBool isRecording = false.obs;
  final Rxn<Uint8List> selectedImageBytes = Rxn<Uint8List>();

  final RxString activeModel = ''.obs;
  final RxString selectedModel = ''.obs;
  final RxBool isFailoverActive = false.obs;
  final RxnString streamingMessageId = RxnString();
  final RxString streamingText = ''.obs;

  final TextEditingController textController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  String? _selectedImageMimeType;
  bool _scrollScheduled = false;

  @override
  void onInit() {
    super.onInit();
    selectedModel.value = _repository.primaryModel;
    activeModel.value = selectedModel.value;
    _repository.warmUp();
    unawaited(_loadChatHistory());
  }

  List<String> get availableModels => _repository.availableModels;

  void selectModel(String modelName) {
    if (!availableModels.contains(modelName)) {
      throw ArgumentError.value(
        modelName,
        'modelName',
        'The requested model is not configured.',
      );
    }
    selectedModel.value = modelName;
    if (!isLoading.value) {
      activeModel.value = modelName;
      isFailoverActive.value = false;
    }
  }

  Future<void> _loadChatHistory() async {
    try {
      final history = await _historyRepository.loadHistory();
      messages.assignAll(history);
      _repository.restoreHistory(_buildTurns(history));
      _scheduleScrollToBottom();
    } catch (error) {
      _addErrorBubble('Could not load chat history: $error');
    } finally {
      isHistoryLoading.value = false;
    }
  }

  List<ChatTurn> _buildTurns(Iterable<ChatMessageModel> history) {
    final entries = history.where((message) => !message.isError).toList();
    final turns = <ChatTurn>[];
    for (var index = 0; index + 1 < entries.length; index++) {
      final userMessage = entries[index];
      final assistantMessage = entries[index + 1];
      if (userMessage.isUser &&
          !assistantMessage.isUser &&
          assistantMessage.text.isNotEmpty) {
        turns.add(
          ChatTurn(
            userText: userMessage.text,
            assistantText: assistantMessage.text,
          ),
        );
        index++;
      }
    }
    return turns;
  }

  List<ChatTurn> _buildRecallContext(String prompt) {
    final normalizedPrompt = prompt.toLowerCase();
    const recallPhrases = <String>[
      'earlier',
      'previous',
      'before',
      'remember',
      'remind',
      'history',
      'again',
      'what did i ask',
      'what did i say',
      'you mentioned',
      'you said',
    ];
    if (!recallPhrases.any(normalizedPrompt.contains)) {
      return <ChatTurn>[];
    }

    final allTurns = _buildTurns(messages);
    if (allTurns.length <= AiConstants.maxHistoryTurns) {
      return <ChatTurn>[];
    }

    final queryTerms = RegExp(r'[a-z0-9]{3,}')
        .allMatches(normalizedPrompt)
        .map((match) => match[0]!)
        .where((term) => !_recallStopWords.contains(term));
    final terms = queryTerms.toSet();
    final olderTurns = allTurns
        .take(allTurns.length - AiConstants.maxHistoryTurns)
        .toList();

    List<ChatTurn> recentArchivedTurns() {
      final startIndex = olderTurns.length > AiConstants.maxRecallContextTurns
          ? olderTurns.length - AiConstants.maxRecallContextTurns
          : 0;
      return olderTurns.sublist(startIndex);
    }

    if (terms.isEmpty) return recentArchivedTurns();

    final matches = <({int index, int score, ChatTurn turn})>[];
    var index = 0;
    for (final turn in olderTurns) {
      final text = '${turn.userText} ${turn.assistantText}'.toLowerCase();
      final score = terms.where(text.contains).length;
      if (score > 0) {
        matches.add((index: index, score: score, turn: turn));
      }
      index++;
    }

    if (matches.isEmpty) return recentArchivedTurns();

    matches.sort((first, second) {
      final scoreOrder = second.score.compareTo(first.score);
      return scoreOrder != 0 ? scoreOrder : second.index.compareTo(first.index);
    });
    final selected = matches.take(AiConstants.maxRecallContextTurns).toList()
      ..sort((first, second) => first.index.compareTo(second.index));
    return selected.map((match) => match.turn).toList();
  }

  static const Set<String> _recallStopWords = <String>{
    'again',
    'and',
    'ask',
    'asked',
    'before',
    'did',
    'earlier',
    'history',
    'i',
    'me',
    'mention',
    'mentioned',
    'previous',
    'remember',
    'remind',
    'repeat',
    'said',
    'tell',
    'the',
    'was',
    'what',
    'when',
    'where',
    'which',
    'who',
    'why',
    'you',
  };

  Future<void> pickImage(ImageSource source) async {
    if (isLoading.value || isRecording.value || isHistoryLoading.value) return;

    try {
      final pickedFile = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1024,
        imageQuality: 75,
      );
      if (pickedFile == null) return;

      final bytes = await pickedFile.readAsBytes();
      selectedImageBytes.value = bytes;
      _selectedImageMimeType = _inferImageMimeType(pickedFile.path);
    } catch (error) {
      _addErrorBubble('Image pick failed: $error');
    }
  }

  void clearSelectedImage() {
    selectedImageBytes.value = null;
    _selectedImageMimeType = null;
  }

  Future<void> toggleRecording() async {
    if (isLoading.value || isHistoryLoading.value) return;

    if (!isRecording.value) {
      try {
        final hasPermission = await _audioRecorder.hasPermission();
        if (!hasPermission) {
          _addErrorBubble('Microphone permission is required for voice input.');
          return;
        }

        final tempDir = await getTemporaryDirectory();
        final filePath =
            '${tempDir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.wav';

        await _audioRecorder.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
          ),
          path: filePath,
        );
        isRecording.value = true;
      } catch (error) {
        isRecording.value = false;
        _addErrorBubble('Could not start recording: $error');
      }
      return;
    }

    try {
      final path = await _audioRecorder.stop();
      isRecording.value = false;

      if (path == null) {
        _addErrorBubble('Recording failed to save.');
        return;
      }

      final file = File(path);
      try {
        final audioBytes = await file.readAsBytes();
        if (audioBytes.isEmpty) {
          _addErrorBubble('The voice recording was empty. Please try again.');
          return;
        }
        await _sendStreamMessage(
          audioBytes: audioBytes,
          audioMimeType: 'audio/wav',
        );
      } finally {
        if (await file.exists()) {
          await file.delete();
        }
      }
    } catch (error) {
      isRecording.value = false;
      _addErrorBubble('Could not process recording: $error');
    }
  }

  Future<void> sendMessage() async {
    if (isLoading.value || isRecording.value || isHistoryLoading.value) return;
    await _sendStreamMessage();
  }

  Future<void> _sendStreamMessage({
    Uint8List? audioBytes,
    String? audioMimeType,
  }) async {
    final rawText = textController.text.trim();
    final imageBytes = selectedImageBytes.value;
    final imageMimeType = _selectedImageMimeType;

    if (rawText.isEmpty && imageBytes == null && audioBytes == null) {
      return;
    }

    final effectivePrompt = _buildEffectivePrompt(
      rawText: rawText,
      hasImage: imageBytes != null,
      hasAudio: audioBytes != null,
    );

    textController.clear();
    clearSelectedImage();

    final aiMessageId = '${DateTime.now().microsecondsSinceEpoch}_ai';
    messages.addAll([
      ChatMessageModel(
        id: '${DateTime.now().microsecondsSinceEpoch}_user',
        text: rawText.isNotEmpty ? rawText : effectivePrompt,
        isUser: true,
        timestamp: DateTime.now(),
        imageBytes: imageBytes,
        hasAudio: audioBytes != null,
      ),
      ChatMessageModel(
        id: aiMessageId,
        text: '',
        isUser: false,
        timestamp: DateTime.now(),
      ),
    ]);

    final aiMessageIndex = messages.length - 1;
    streamingMessageId.value = aiMessageId;
    streamingText.value = '';
    isLoading.value = true;
    isVoiceRequest.value = audioBytes != null;
    isImageRequest.value = imageBytes != null;
    _scheduleScrollToBottom();

    final buffer = StringBuffer();

    await _saveChatHistory();
    try {
      final stream = _repository.sendPromptStream(
        prompt: effectivePrompt,
        imageBytes: imageBytes,
        imageMimeType: imageMimeType,
        audioBytes: audioBytes,
        audioMimeType: audioMimeType,
        preferredModel: selectedModel.value,
        additionalContext: _buildRecallContext(effectivePrompt),
        onModelSelected: (modelName, isFailover) {
          activeModel.value = modelName;
          isFailoverActive.value = isFailover;
        },
        onResponseMetrics: (metrics) {
          messages[aiMessageIndex] = messages[aiMessageIndex].copyWith(
            totalTokens: metrics.totalTokens,
            responseDuration: metrics.duration,
            modelName: metrics.modelName,
            isFailover: metrics.isFailover,
          );
        },
      );

      await for (final chunk in stream) {
        buffer.write(chunk);
        streamingText.value = buffer.toString();
        _scheduleScrollToBottom();
      }

      if (buffer.isEmpty) {
        messages[aiMessageIndex] = messages[aiMessageIndex].copyWith(
          text: 'Error: Received an empty response from Gemini.',
          isError: true,
        );
      } else {
        messages[aiMessageIndex] = messages[aiMessageIndex].copyWith(
          text: buffer.toString(),
        );
      }
    } catch (error) {
      messages[aiMessageIndex] = messages[aiMessageIndex].copyWith(
        text: 'Error: $error',
        isError: true,
      );
    } finally {
      await _saveChatHistory();
      streamingMessageId.value = null;
      streamingText.value = '';
      isLoading.value = false;
      isVoiceRequest.value = false;
      isImageRequest.value = false;
      _scheduleScrollToBottom();
    }
  }

  Future<void> _saveChatHistory() async {
    try {
      await _historyRepository.saveHistory(messages);
    } catch (error) {
      _addErrorBubble('Could not save chat history: $error');
    }
  }

  String _buildEffectivePrompt({
    required String rawText,
    required bool hasImage,
    required bool hasAudio,
  }) {
    if (rawText.isNotEmpty) return rawText;
    if (hasImage && hasAudio) {
      return 'Analyze this image and listen to this voice recording, then respond helpfully.';
    }
    if (hasImage) {
      return 'Detect and describe what you see in this image.';
    }
    return 'Listen to this voice message, transcribe what was said, and respond helpfully.';
  }

  String _inferImageMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  void _addErrorBubble(String message) {
    messages.add(
      ChatMessageModel(
        id: '${DateTime.now().microsecondsSinceEpoch}_err',
        text: message,
        isUser: false,
        timestamp: DateTime.now(),
        isError: true,
      ),
    );
    _scheduleScrollToBottom();
  }

  Future<void> clearChat() async {
    if (isLoading.value || isRecording.value || isHistoryLoading.value) return;
    messages.clear();
    clearSelectedImage();
    activeModel.value = selectedModel.value;
    isFailoverActive.value = false;
    _repository.resetSession();
    try {
      await _historyRepository.clearHistory();
    } catch (error) {
      _addErrorBubble('Could not clear chat history: $error');
    }
  }

  void _scheduleScrollToBottom() {
    if (_scrollScheduled) return;
    _scrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollScheduled = false;
      if (!scrollController.hasClients) return;
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
    });
  }

  @override
  void onClose() {
    _audioRecorder.dispose();
    textController.dispose();
    scrollController.dispose();
    super.onClose();
  }
}
