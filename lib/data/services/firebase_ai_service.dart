import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_ai/firebase_ai.dart';

import '../../core/constants/ai_constants.dart';
import '../models/chat_turn.dart';

class AiResponseMetrics {
  const AiResponseMetrics({
    required this.totalTokens,
    required this.duration,
    required this.modelName,
    required this.isFailover,
  });

  final int? totalTokens;
  final Duration duration;
  final String modelName;
  final bool isFailover;
}

class FirebaseAiService {
  FirebaseAiService({
    List<String> models = AiConstants.modelPriority,
    this._maxOutputTokens = AiConstants.defaultMaxOutputTokens,
    int maxHistoryTurns = AiConstants.maxHistoryTurns,
  }) : assert(models.isNotEmpty, 'At least one model must be configured.'),
       assert(maxHistoryTurns > 0, 'maxHistoryTurns must be positive.'),
       _models = models,
       _maxHistoryTurns = maxHistoryTurns;

  final List<String> _models;
  final int? _maxOutputTokens;
  final int _maxHistoryTurns;
  final Map<String, GenerativeModel> _modelCache = <String, GenerativeModel>{};
  final List<Content> _history = <Content>[];

  String get primaryModel => _models.first;

  List<String> get availableModels => List<String>.unmodifiable(_models);

  void warmUp() {
    _getModel(_models.first);
  }

  void restoreHistory(Iterable<ChatTurn> turns) {
    final restored = turns.toList();
    final recentTurns = restored.length > _maxHistoryTurns
        ? restored.sublist(restored.length - _maxHistoryTurns)
        : restored;

    _history
      ..clear()
      ..addAll(_contentsForTurns(recentTurns));
  }

  GenerativeModel _getModel(String modelName) {
    return _modelCache.putIfAbsent(
      modelName,
      () => FirebaseAI.googleAI().generativeModel(
        model: modelName,
        generationConfig: GenerationConfig(
          maxOutputTokens: _maxOutputTokens,
          thinkingConfig: ThinkingConfig.withThinkingLevel(ThinkingLevel.low),
        ),
        systemInstruction: Content.system(
          'Answer directly and concisely. Skip greetings and filler. For images or voice, state key detected details and the direct answer.',
        ),
      ),
    );
  }

  Stream<String> sendMessageStream({
    required String prompt,
    Uint8List? imageBytes,
    String? imageMimeType,
    Uint8List? audioBytes,
    String? audioMimeType,
    String? preferredModel,
    Iterable<ChatTurn> additionalContext = const <ChatTurn>[],
    void Function(String modelName, bool isFailover)? onModelSelected,
    void Function(AiResponseMetrics metrics)? onResponseMetrics,
  }) async* {
    final content = _buildContent(
      prompt: prompt,
      imageBytes: imageBytes,
      imageMimeType: imageMimeType,
      audioBytes: audioBytes,
      audioMimeType: audioMimeType,
    );

    Object? lastError;
    final stopwatch = Stopwatch()..start();
    if (preferredModel != null && !_models.contains(preferredModel)) {
      throw ArgumentError.value(
        preferredModel,
        'preferredModel',
        'The requested model is not configured.',
      );
    }
    final modelsToTry = preferredModel == null
        ? _models
        : <String>[
            preferredModel,
            ..._models.where((modelName) => modelName != preferredModel),
          ];

    for (var i = 0; i < modelsToTry.length; i++) {
      final modelName = modelsToTry[i];
      final isFailover = i > 0;
      onModelSelected?.call(modelName, isFailover);

      final session = _getModel(modelName).startChat(
        history: <Content>[
          ..._contentsForTurns(additionalContext),
          ..._history,
        ],
      );
      final isMultimodalRequest = imageBytes != null || audioBytes != null;
      final iterator = isMultimodalRequest
          ? null
          : StreamIterator<GenerateContentResponse>(
              session.sendMessageStream(content),
            );

      var emittedAnyChunk = false;
      int? totalTokens;
      GenerateContentResponse? lastResponse;
      try {
        if (isMultimodalRequest) {
          final response = await session
              .sendMessage(content)
              .timeout(AiConstants.multimodalResponseTimeout);
          lastResponse = response;
          totalTokens = response.usageMetadata?.totalTokenCount;
          final text = response.text;
          if (text != null && text.trim().isNotEmpty) {
            emittedAnyChunk = true;
            yield text;
          }
        } else {
          while (true) {
            final timeout = emittedAnyChunk
                ? AiConstants.chunkTimeout
                : AiConstants.firstTokenTimeout;
            final hasNext = await iterator!.moveNext().timeout(timeout);
            if (!hasNext) break;

            final response = iterator.current;
            lastResponse = response;
            totalTokens =
                response.usageMetadata?.totalTokenCount ?? totalTokens;
            final chunk = response.text;
            if (chunk != null && chunk.isNotEmpty) {
              emittedAnyChunk = true;
              yield chunk;
            }
          }
        }

        if (!emittedAnyChunk) {
          throw StateError(_emptyResponseMessage(modelName, lastResponse));
        }

        _updateTrimmedHistory(session.history);
        stopwatch.stop();
        onResponseMetrics?.call(
          AiResponseMetrics(
            totalTokens: totalTokens,
            duration: stopwatch.elapsed,
            modelName: modelName,
            isFailover: isFailover,
          ),
        );
        return;
      } catch (error) {
        lastError = error;
        await iterator?.cancel();
        // If text already started streaming to the user, don't duplicate output.
        if (_isTimeoutError(error) ||
            emittedAnyChunk ||
            i == modelsToTry.length - 1) {
          rethrow;
        }
      }
    }

    if (lastError != null) {
      throw lastError;
    }
  }

  bool _isTimeoutError(Object error) {
    if (error is TimeoutException) return true;

    final message = error.toString().toLowerCase();
    return message.contains('timeout') ||
        message.contains('timed out') ||
        message.contains('deadline_exceeded') ||
        message.contains('deadline exceeded');
  }

  String _emptyResponseMessage(
    String modelName,
    GenerateContentResponse? response,
  ) {
    if (response == null) {
      return 'Empty response from $modelName: no response chunks received.';
    }

    final details = <String>[
      'received ${response.candidates.length} candidate(s)',
    ];
    final finishReasons = response.candidates
        .map((candidate) => candidate.finishReason?.name)
        .whereType<String>()
        .toSet();
    if (finishReasons.isNotEmpty) {
      details.add('finish reason: ${finishReasons.join(', ')}');
    }
    final finishMessages = response.candidates
        .map((candidate) => candidate.finishMessage)
        .whereType<String>()
        .where((message) => message.isNotEmpty)
        .toSet();
    if (finishMessages.isNotEmpty) {
      details.add(finishMessages.join('; '));
    }
    final blockReason = response.promptFeedback?.blockReason;
    if (blockReason != null) {
      details.add('prompt blocked: $blockReason');
    }

    return 'Empty response from $modelName: ${details.join('; ')}.';
  }

  List<Content> _contentsForTurns(Iterable<ChatTurn> turns) {
    return turns
        .expand(
          (turn) => <Content>[
            Content.text(turn.userText),
            Content.model([TextPart(turn.assistantText)]),
          ],
        )
        .toList();
  }

  void _updateTrimmedHistory(Iterable<Content> sessionHistory) {
    final maxItems = _maxHistoryTurns * 2;
    final updated = sessionHistory
        .map((content) {
          final text = content.parts.whereType<TextPart>().map((part) {
            return part.text;
          }).join();
          if (text.isEmpty) return null;
          if (content.role == 'model') {
            return Content.model([TextPart(text)]);
          }
          return Content.text(text);
        })
        .whereType<Content>()
        .toList();

    if (updated.length > maxItems) {
      var startIndex = updated.length - maxItems;
      while (startIndex < updated.length &&
          updated[startIndex].role != 'user') {
        startIndex++;
      }
      updated.removeRange(0, startIndex);
    }

    _history
      ..clear()
      ..addAll(updated);
  }

  Content _buildContent({
    required String prompt,
    Uint8List? imageBytes,
    String? imageMimeType,
    Uint8List? audioBytes,
    String? audioMimeType,
  }) {
    if (imageBytes == null && audioBytes == null) {
      return Content.text(prompt);
    }

    final parts = <Part>[];
    if (prompt.isNotEmpty) {
      parts.add(TextPart(prompt));
    }
    if (imageBytes != null) {
      parts.add(InlineDataPart(imageMimeType ?? 'image/jpeg', imageBytes));
    }
    if (audioBytes != null) {
      parts.add(InlineDataPart(audioMimeType ?? 'audio/wav', audioBytes));
    }
    return Content.multi(parts);
  }

  void resetChat() {
    _history.clear();
  }
}
