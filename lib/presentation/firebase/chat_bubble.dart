import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/platform/media/chat_media_io.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'chat_service.dart';

class ChatBubble extends StatelessWidget {
  final String message;
  final bool alingment;
  final Color chatColor;
  final Color textColor;
  const ChatBubble({
    super.key,
    required this.message,
    required this.alingment,
    required this.chatColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(alingment ? 0 : 12),
          topLeft: const Radius.circular(12),
          topRight: const Radius.circular(12),
          bottomRight: Radius.circular(alingment ? 12 : 0),
        ),
        color: chatColor,
      ),
      child: Text(
        message,
        style: TextStyle(
          fontSize: 16,
          color: textColor,
        ),
      ),
    );
  }
}

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.isMe,
    required this.message,
    this.onLongPress,
    this.onActionTap,
    this.onSwipeReply,
  });

  final bool isMe;
  final Message message;
  final VoidCallback? onLongPress;
  final VoidCallback? onActionTap;
  final VoidCallback? onSwipeReply;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  Future<String>? _signedImageUrlFuture;
  String? _signedImageSource;

  Future<String> _ensureSignedImageUrl() {
    final raw = (widget.message.mediaUrl ?? '').trim();
    if (_signedImageUrlFuture == null || _signedImageSource != raw) {
      _signedImageSource = raw;
      final cached = ChatMediaHelper.getCachedSignedUrl(
        raw,
        fileName: widget.message.fileName,
      );
      _signedImageUrlFuture = cached != null
          ? Future<String>.value(cached)
          : ChatMediaHelper.resolveSignedMediaUrl(
              raw,
              Config.baseUrlApi,
              fileName: widget.message.fileName,
            );
    }
    return _signedImageUrlFuture!;
  }

  void _openImageLightbox(BuildContext context, String imageUrl, String? fileName) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Container(
                    padding: const EdgeInsets.all(24),
                    color: Colors.black54,
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image_outlined, color: Colors.white70, size: 48),
                        SizedBox(height: 8),
                        Text('Unable to preview image', style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Download image',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    icon: const Icon(Icons.download_rounded, color: Colors.white),
                    onPressed: () async {
                      final signedDownload =
                          await ChatMediaHelper.resolveSignedMediaUrl(
                        widget.message.mediaUrl,
                        Config.baseUrlApi,
                        download: true,
                        fileName: fileName,
                      );
                      if (signedDownload.isNotEmpty) {
                        ChatMediaIO.downloadFile(signedDownload, fileName: fileName);
                      }
                    },
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Close',
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildImageContent(BuildContext context, Color textColor) {
    final cachedUrl = ChatMediaHelper.getCachedSignedUrl(
      widget.message.mediaUrl,
      fileName: widget.message.fileName,
    );
    return FutureBuilder<String>(
      future: cachedUrl != null ? null : _ensureSignedImageUrl(),
      initialData: cachedUrl,
      builder: (context, snapshot) {
        final imageUrl = (snapshot.data ?? '').trim();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: imageUrl.isEmpty
                  ? null
                  : () => _openImageLightbox(context, imageUrl, widget.message.fileName),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 240,
                    maxHeight: 260,
                    minWidth: 140,
                    minHeight: 100,
                  ),
                  child: imageUrl.isEmpty
                      ? Container(
                          width: 200,
                          height: 150,
                          color: Colors.black12,
                          alignment: Alignment.center,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: widget.isMe ? Colors.white : AppColors.appColor,
                          ),
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            final expected = loadingProgress.expectedTotalBytes;
                            final value = expected != null && expected > 0
                                ? loadingProgress.cumulativeBytesLoaded / expected
                                : null;
                            return Container(
                              width: 200,
                              height: 150,
                              color: Colors.black12,
                              alignment: Alignment.center,
                              child: CircularProgressIndicator(
                                value: value,
                                strokeWidth: 2.5,
                                color: widget.isMe ? Colors.white : AppColors.appColor,
                              ),
                            );
                          },
                          errorBuilder: (_, __, ___) => Container(
                            width: 200,
                            height: 120,
                            color: Colors.black12,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.broken_image_outlined, color: textColor.withOpacity(0.7)),
                                const SizedBox(height: 6),
                                Text(
                                  'Image unavailable',
                                  style: TextStyle(fontSize: 12, color: textColor.withOpacity(0.75)),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ),
            if (widget.message.message.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                widget.message.message,
                style: TextStyle(fontSize: 14, color: textColor, height: 1.3),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildAudioContent(BuildContext context, Color textColor, Color subtleColor) {
    final rawMediaUrl = (widget.message.mediaUrl ?? '').trim();
    final audioKey = widget.message.id.isNotEmpty ? widget.message.id : rawMediaUrl;
    final chattingProvider = Provider.of<ChattingProvider>(context, listen: true);
    final isThisPlaying = chattingProvider.playingAudioId == audioKey && chattingProvider.isAudioPlaying;
    final isThisActive = chattingProvider.playingAudioId == audioKey;
    final totalMs = isThisActive && chattingProvider.audioDurationMs > 0
        ? chattingProvider.audioDurationMs
        : (widget.message.durationMs ?? 0);
    final posMs = isThisActive ? chattingProvider.audioPositionMs : 0;
    final sliderValue = (totalMs > 0 ? (posMs / totalMs) : 0.0).clamp(0.0, 1.0);

    return SizedBox(
      width: 220,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: rawMediaUrl.isEmpty
                ? null
                : () async {
                    final signedAudioUrl =
                        await ChatMediaHelper.resolveSignedMediaUrl(
                      rawMediaUrl,
                      Config.baseUrlApi,
                      fileName: widget.message.fileName,
                    );
                    if (signedAudioUrl.isEmpty) return;
                    chattingProvider.toggleAudioPlayback(
                      audioId: audioKey,
                      url: signedAudioUrl,
                      fallbackDurationMs: widget.message.durationMs,
                    );
                  },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              height: 36,
              width: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.isMe ? Colors.white24 : AppColors.appColor.withOpacity(0.15),
              ),
              child: Icon(
                isThisPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: widget.isMe ? Colors.white : AppColors.appColor,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    activeTrackColor: widget.isMe ? Colors.white : AppColors.appColor,
                    inactiveTrackColor: widget.isMe ? Colors.white38 : Colors.black26,
                    thumbColor: widget.isMe ? Colors.white : AppColors.appColor,
                  ),
                  child: Slider(
                    value: sliderValue,
                    onChanged: isThisActive
                        ? (val) => chattingProvider.seekAudioPlayback(audioKey, val)
                        : null,
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThisActive && posMs > 0
                          ? ChatMediaHelper.formatDuration(posMs)
                          : ChatMediaHelper.formatDuration(totalMs),
                      style: TextStyle(fontSize: 11, color: subtleColor),
                    ),
                    Text(
                      'Voice note',
                      style: TextStyle(fontSize: 10, color: subtleColor),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileContent(BuildContext context, Color textColor, Color subtleColor) {
    final fileName = (widget.message.fileName ?? '').trim().isNotEmpty
        ? widget.message.fileName!.trim()
        : 'Attachment';
    final sizeLabel = ChatMediaHelper.formatFileSize(widget.message.fileSize);
    final ext = ChatMediaHelper.extensionOf(fileName).toUpperCase();
    final rawMediaUrl = (widget.message.mediaUrl ?? '').trim();

    return InkWell(
      onTap: rawMediaUrl.isEmpty
          ? null
          : () async {
              final signedDownloadUrl =
                  await ChatMediaHelper.resolveSignedMediaUrl(
                rawMediaUrl,
                Config.baseUrlApi,
                download: true,
                fileName: fileName,
              );
              if (signedDownloadUrl.isNotEmpty) {
                ChatMediaIO.downloadFile(signedDownloadUrl, fileName: fileName);
              }
            },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isMe ? Colors.white.withOpacity(0.14) : Colors.black.withOpacity(0.05),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 38,
              width: 38,
              decoration: BoxDecoration(
                color: widget.isMe ? Colors.white24 : AppColors.appColor.withOpacity(0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Text(
                ext.isNotEmpty && ext.length <= 4 ? ext : 'FILE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: widget.isMe ? Colors.white : AppColors.appColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  if (sizeLabel.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sizeLabel,
                      style: TextStyle(fontSize: 11, color: subtleColor),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.download_rounded,
              size: 20,
              color: widget.isMe ? Colors.white : AppColors.appColor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCallLogBubble(BuildContext context, bool isDark) {
    final isVideo =
        (widget.message.callType ?? '').trim().toLowerCase() == 'video';
    final status =
        (widget.message.callStatus ?? '').trim().toLowerCase();
    final isMissed = status != 'completed';
    final dur =
        ChatMediaHelper.formatCallDuration(widget.message.callDurationSec);

    final accentColor =
        isMissed ? const Color(0xFFE53935) : const Color(0xFF00A884);
    final cardBg = isDark ? const Color(0xFF1E1D2A) : Colors.white;
    final borderColor = isMissed
        ? accentColor.withOpacity(0.32)
        : (isDark ? Colors.white12 : Colors.black.withOpacity(0.08));
    final titleColor = isMissed
        ? accentColor
        : (isDark ? Colors.white : const Color(0xFF1A1A22));
    final subtitleColor = isDark ? Colors.white70 : Colors.black54;

    final title = isMissed
        ? (isVideo ? 'Missed video call' : 'Missed voice call')
        : (isVideo ? 'Video call' : 'Voice call');

    final direction = widget.isMe ? 'Outgoing' : 'Incoming';
    final subtitle = isMissed
        ? (widget.isMe ? 'No answer' : 'Missed · Incoming')
        : (dur.isNotEmpty ? '$direction · $dur' : direction);

    final iconData = isMissed
        ? (isVideo
            ? Icons.missed_video_call_rounded
            : Icons.phone_missed_rounded)
        : (isVideo ? Icons.videocam_rounded : Icons.call_rounded);

    final timeStr = DateFormat('hh:mm a').format(
      DateTime.fromMicrosecondsSinceEpoch(
        widget.message.timestamp.microsecondsSinceEpoch,
      ),
    );

    return Align(
      alignment: widget.isMe ? Alignment.topRight : Alignment.topLeft,
      child: GestureDetector(
        onLongPress: widget.onLongPress,
        onSecondaryTap: widget.onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
            minWidth: 205,
          ),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(isDark ? 0.18 : 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(iconData, color: accentColor, size: 20),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: subtitleColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                timeStr,
                style: TextStyle(
                  fontSize: 10,
                  color: subtitleColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (widget.message.isCallLog && !widget.message.isDeleted) {
      return _buildCallLogBubble(context, isDark);
    }

    final otherBgColor = isDark ? const Color(0xFF262433) : Colors.grey.shade200;
    final otherTextColor = isDark ? Colors.white : Colors.black87;
    final otherTimeColor = isDark ? Colors.white60 : Colors.black54;
    final textColor = widget.isMe ? Colors.white : otherTextColor;
    final timeColor = widget.isMe ? Colors.white70 : otherTimeColor;

    Widget content;
    if (widget.message.isDeleted) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 15, color: timeColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'This message was deleted',
              style: TextStyle(
                fontSize: 13.5,
                fontStyle: FontStyle.italic,
                color: timeColor,
              ),
            ),
          ),
        ],
      );
    } else {
      switch (widget.message.messageType) {
        case ChatMessageType.image:
          content = _buildImageContent(context, textColor);
          break;
        case ChatMessageType.audio:
          content = _buildAudioContent(context, textColor, timeColor);
          break;
        case ChatMessageType.file:
          content = _buildFileContent(context, textColor, timeColor);
          break;
        default:
          content = Text(
            widget.message.message,
            style: TextStyle(
              fontSize: 15,
              color: textColor,
              height: 1.3,
            ),
          );
      }
    }

    final bubble = GestureDetector(
      onLongPress: widget.onLongPress,
      onSecondaryTap: widget.onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: widget.isMe ? AppColors.appColor : otherBgColor,
          borderRadius: widget.isMe
              ? const BorderRadius.only(
                  topRight: Radius.circular(4),
                  bottomRight: Radius.circular(14),
                  topLeft: Radius.circular(14),
                  bottomLeft: Radius.circular(14),
                )
              : const BorderRadius.only(
                  topRight: Radius.circular(14),
                  bottomRight: Radius.circular(14),
                  topLeft: Radius.circular(4),
                  bottomLeft: Radius.circular(14),
                ),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        padding: EdgeInsets.symmetric(
          horizontal: (!widget.message.isDeleted &&
                  widget.message.messageType == ChatMessageType.image)
              ? 8
              : 14,
          vertical: 8,
        ),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.74),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              widget.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!widget.message.isDeleted && widget.message.hasReply) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: widget.isMe
                      ? Colors.black.withOpacity(0.18)
                      : (isDark
                          ? Colors.white.withOpacity(0.08)
                          : Colors.black.withOpacity(0.05)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(
                      color: widget.isMe ? Colors.white : AppColors.appColor,
                      width: 3,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      (widget.message.replyToSenderName ?? '').trim().isNotEmpty
                          ? widget.message.replyToSenderName!.trim()
                          : 'Message',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: widget.isMe ? Colors.white : AppColors.appColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (widget.message.replyToMessage ?? '').trim().isNotEmpty
                          ? widget.message.replyToMessage!.trim()
                          : 'Replied message',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: widget.isMe
                            ? Colors.white.withOpacity(0.9)
                            : textColor.withOpacity(0.8),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!widget.message.isDeleted && widget.message.isForwarded) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.shortcut_rounded, size: 13, color: timeColor),
                  const SizedBox(width: 4),
                  Text(
                    'Forwarded',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      fontWeight: FontWeight.w600,
                      color: timeColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
            ],
            if (!widget.isMe &&
                !widget.message.isDeleted &&
                widget.message.senderName.trim().isNotEmpty &&
                widget.message.isMedia) ...[
              Text(
                widget.message.senderName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.appColor,
                ),
              ),
              const SizedBox(height: 4),
            ],
            content,
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.message.isEdited && !widget.message.isDeleted) ...[
                  Text(
                    'Edited · ',
                    style: TextStyle(
                      color: timeColor,
                      fontSize: 10,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                Text(
                  DateFormat('hh:mm a').format(
                    DateTime.fromMicrosecondsSinceEpoch(
                      widget.message.timestamp.microsecondsSinceEpoch,
                    ),
                  ),
                  style: TextStyle(
                    color: timeColor,
                    fontSize: 10,
                  ),
                ),
                if (widget.isMe && !widget.message.isDeleted) ...[
                  const SizedBox(width: 4),
                  widget.message.isRead
                      ? const Icon(Icons.done_all_rounded,
                          size: 14, color: Color(0xFF29B6F6))
                      : widget.message.isDelivered
                          ? const Icon(Icons.done_all_rounded,
                              size: 14, color: Colors.white70)
                          : const Icon(Icons.done_rounded,
                              size: 14, color: Colors.white70),
                ],
              ],
            ),
          ],
        ),
      ),
    );

    final actionButton = widget.onActionTap == null
        ? const SizedBox(width: 6)
        : InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onActionTap,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.more_vert_rounded,
                size: 16,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
          );

    final rowContent = Align(
      alignment: widget.isMe ? Alignment.topRight : Alignment.topLeft,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: widget.isMe
              ? [actionButton, Flexible(child: bubble)]
              : [Flexible(child: bubble), actionButton],
        ),
      ),
    );

    if (widget.onSwipeReply == null ||
        widget.message.isDeleted ||
        widget.message.isCallLog) {
      return rowContent;
    }

    return Dismissible(
      key: ValueKey('swipe_reply_${widget.message.id}_${widget.message.timestamp.microsecondsSinceEpoch}'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {DismissDirection.startToEnd: 0.18},
      confirmDismiss: (_) async {
        widget.onSwipeReply?.call();
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 18),
        child: Icon(
          Icons.reply_rounded,
          color: AppColors.appColor,
          size: 22,
        ),
      ),
      child: rowContent,
    );
  }
}

/// Optimistic upload/retry bubble rendered while an attachment is uploading or
/// if the upload fails.
class PendingMediaBubble extends StatelessWidget {
  final PendingChatMedia item;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  const PendingMediaBubble({
    super.key,
    required this.item,
    required this.onRetry,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (item.progress * 100).clamp(0, 100).round();
    final icon = item.mediaType == ChatMessageType.image
        ? Icons.image_outlined
        : item.mediaType == ChatMessageType.audio
            ? Icons.mic_rounded
            : Icons.insert_drive_file_outlined;

    return Align(
      alignment: Alignment.topRight,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        decoration: BoxDecoration(
          color: item.isFailed
              ? Colors.red.shade700.withOpacity(0.92)
              : AppColors.appColor.withOpacity(0.85),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(4),
            bottomRight: Radius.circular(14),
            topLeft: Radius.circular(14),
            bottomLeft: Radius.circular(14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    item.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  ChatMediaHelper.formatFileSize(item.bytes.length),
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (!item.isFailed) ...[
              LinearProgressIndicator(
                value: item.progress > 0 ? item.progress : null,
                backgroundColor: Colors.white24,
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                minHeight: 4,
              ),
              const SizedBox(height: 4),
              Text(
                'Uploading... $pct%',
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ] else ...[
              Text(
                item.errorMessage ?? 'Upload failed.',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton.icon(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white24,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 15),
                    label: const Text('Retry', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                    child: const Text('Dismiss', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
