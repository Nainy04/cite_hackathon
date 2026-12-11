import 'dart:typed_data';

class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isError = false,
    this.imageBytes,
    this.hasAudio = false,
    this.totalTokens,
    this.responseDuration,
    this.modelName,
    this.isFailover = false,
  });

  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isError;
  final Uint8List? imageBytes;
  final bool hasAudio;
  final int? totalTokens;
  final Duration? responseDuration;
  final String? modelName;
  final bool isFailover;

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    final responseDurationMs = json['responseDurationMs'] as int?;
    return ChatMessageModel(
      id: json['id'] as String,
      text: json['text'] as String,
      isUser: json['isUser'] as bool,
      timestamp: DateTime.parse(json['timestamp'] as String),
      isError: json['isError'] as bool? ?? false,
      hasAudio: json['hasAudio'] as bool? ?? false,
      totalTokens: json['totalTokens'] as int?,
      responseDuration: responseDurationMs == null
          ? null
          : Duration(milliseconds: responseDurationMs),
      modelName: json['modelName'] as String?,
      isFailover: json['isFailover'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'isUser': isUser,
      'timestamp': timestamp.toIso8601String(),
      'isError': isError,
      'hasAudio': hasAudio,
      'totalTokens': totalTokens,
      'responseDurationMs': responseDuration?.inMilliseconds,
      'modelName': modelName,
      'isFailover': isFailover,
    };
  }

  ChatMessageModel copyWith({
    String? id,
    String? text,
    bool? isUser,
    DateTime? timestamp,
    bool? isError,
    Uint8List? imageBytes,
    bool? hasAudio,
    int? totalTokens,
    Duration? responseDuration,
    String? modelName,
    bool? isFailover,
  }) {
    return ChatMessageModel(
      id: id ?? this.id,
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      timestamp: timestamp ?? this.timestamp,
      isError: isError ?? this.isError,
      imageBytes: imageBytes ?? this.imageBytes,
      hasAudio: hasAudio ?? this.hasAudio,
      totalTokens: totalTokens ?? this.totalTokens,
      responseDuration: responseDuration ?? this.responseDuration,
      modelName: modelName ?? this.modelName,
      isFailover: isFailover ?? this.isFailover,
    );
  }
}
