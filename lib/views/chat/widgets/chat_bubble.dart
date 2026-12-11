import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/constants/ai_constants.dart';
import '../../../data/models/chat_message_model.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    this.streamingMessageId,
    this.streamingText,
  });

  final ChatMessageModel message;
  final RxnString? streamingMessageId;
  final RxString? streamingText;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final Color backgroundColor;
    final Color textColor;

    if (message.isError) {
      backgroundColor = colorScheme.errorContainer;
      textColor = colorScheme.onErrorContainer;
    } else if (message.isUser) {
      backgroundColor = colorScheme.primaryContainer;
      textColor = colorScheme.onPrimaryContainer;
    } else {
      backgroundColor = colorScheme.surfaceContainerHighest;
      textColor = colorScheme.onSurface;
    }

    final textStyle = TextStyle(color: textColor, fontSize: 15, height: 1.35);

    return Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.imageBytes != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    message.imageBytes!,
                    height: 180,
                    width: 220,
                    fit: BoxFit.cover,
                    cacheWidth: 440,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (message.hasAudio) ...[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.graphic_eq, size: 16, color: textColor),
                    const SizedBox(width: 6),
                    Text(
                      'Voice message',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              if (streamingMessageId != null && streamingText != null)
                Obx(() {
                  final isStreamingThis =
                      streamingMessageId!.value == message.id;
                  final displayText = isStreamingThis
                      ? streamingText!.value
                      : message.text;
                  return Text(
                    displayText.isEmpty ? '...' : displayText,
                    style: textStyle,
                  );
                })
              else
                Text(
                  message.text.isEmpty ? '...' : message.text,
                  style: textStyle,
                ),
              if (!message.isUser &&
                  !message.isError &&
                  message.responseDuration != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    if (message.modelName != null)
                      _ResponseMetric(
                        icon: Icons.memory_outlined,
                        label:
                            '${message.isFailover ? AiConstants.failoverModelLabel : AiConstants.selectedModelLabel}: ${message.modelName}',
                        color: textColor,
                      ),
                    _ResponseMetric(
                      icon: Icons.speed_outlined,
                      label: message.totalTokens == null
                          ? 'Total tokens: unavailable'
                          : 'Total tokens: ${message.totalTokens}',
                      color: textColor,
                    ),
                    _ResponseMetric(
                      icon: Icons.timer_outlined,
                      label: _formatDuration(message.responseDuration!),
                      color: textColor,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final milliseconds = duration.inMilliseconds;
    if (milliseconds < 1000) return '$milliseconds ms';
    return '${(milliseconds / 1000).toStringAsFixed(1)} s';
  }
}

class _ResponseMetric extends StatelessWidget {
  const _ResponseMetric({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color.withValues(alpha: 0.7)),
        const SizedBox(width: 3),
        Text(
          label,
          style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 11),
        ),
      ],
    );
  }
}
