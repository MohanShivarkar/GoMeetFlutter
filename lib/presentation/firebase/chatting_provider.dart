// ignore_for_file: avoid_print, prefer_typing_uninitialized_variables

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/platform/media/chat_media_io.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../Logic/cubits/Home_cubit/home_cubit.dart';
import '../../Logic/cubits/Home_cubit/homestate.dart';
import '../../core/config.dart';
import '../../core/ui.dart';
import '../../data/models/getblocklistapimodel.dart';
import '../../language/localization/app_localization.dart';
import 'chat_bubble.dart';
import 'chat_service.dart';

class ChattingProvider extends ChangeNotifier{
TextEditingController searchController = TextEditingController();


bool isSearch = false;

bool isLoading = false;

updateIsLoading(bool value){
  isLoading = value;
  notifyListeners();
}

updateIsSearch(){
  isSearch =! isSearch;
  notifyListeners();
}
  String? uid;
  updateUid(String value){
    uid = value;
  }

  TextEditingController controller = TextEditingController();
  String fmctoken = "";

  Future<dynamic> isMeassageAvalable(String uid) async {
    try {
      CollectionReference collectionReference =  FirebaseFirestore.instance.collection('datingUser');
      DocumentSnapshot value = await collectionReference.doc(uid).get();
      if (value.exists && value.data() != null) {
        var fields = value.data() as Map<String, dynamic>;
        fmctoken = fields["token"]?.toString() ?? "";
        notifyListeners();
      }
    } catch (e) {
      print("isMeassageAvalable error: $e");
    }
  }

  ScrollController scrollController = ScrollController();

  // --- Chat Media Attachments, Voice Recording & Playback State ---
  final List<PendingChatMedia> _pendingUploads = [];
  bool isRecordingVoice = false;
  int recordingElapsedMs = 0;
  Timer? _recordingTimer;

  String? playingAudioId;
  bool isAudioPlaying = false;
  int audioPositionMs = 0;
  int audioDurationMs = 0;

  // --- Message Editing, Replying & Clipboard State ---
  Message? editingMessage;
  String? editingReceiverId;
  Message? replyingToMessage;
  String? replyingReceiverId;

  void startReplyingToMessage(
    Message message,
    String receiverId, {
    FocusNode? focusNode,
  }) {
    if (message.isDeleted || message.isCallLog) return;
    if (editingMessage != null) {
      editingMessage = null;
      editingReceiverId = null;
      controller.clear();
    }
    replyingToMessage = message;
    replyingReceiverId = receiverId.trim();
    notifyListeners();
    if (focusNode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (focusNode.canRequestFocus) {
          focusNode.requestFocus();
        }
      });
    }
  }

  void cancelReplyingMessage({bool silent = false}) {
    if (replyingToMessage == null && replyingReceiverId == null) return;
    replyingToMessage = null;
    replyingReceiverId = null;
    if (!silent) {
      notifyListeners();
    }
  }

  void startEditingMessage(
    Message message,
    String receiverId, {
    FocusNode? focusNode,
  }) {
    if (message.isDeleted || message.isMedia || message.isCallLog) return;
    replyingToMessage = null;
    replyingReceiverId = null;
    editingMessage = message;
    editingReceiverId = receiverId.trim();
    controller.text = message.message;
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );
    notifyListeners();
    if (focusNode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (focusNode.canRequestFocus) {
          focusNode.requestFocus();
        }
      });
    }
  }

  void cancelEditingMessage({bool silent = false}) {
    if (editingMessage == null && editingReceiverId == null) return;
    editingMessage = null;
    editingReceiverId = null;
    controller.clear();
    if (!silent) {
      notifyListeners();
    }
  }

  Future<void> pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text ?? '';
      if (text.isEmpty) {
        Fluttertoast.showToast(msg: 'Clipboard is empty.');
        return;
      }
      final current = controller.text;
      final selection = controller.selection;
      if (selection.isValid &&
          selection.start >= 0 &&
          selection.end <= current.length) {
        final updated = current.replaceRange(selection.start, selection.end, text);
        controller.value = TextEditingValue(
          text: updated,
          selection: TextSelection.collapsed(
            offset: selection.start + text.length,
          ),
        );
      } else {
        final updated = '$current$text';
        controller.value = TextEditingValue(
          text: updated,
          selection: TextSelection.collapsed(offset: updated.length),
        );
      }
      notifyListeners();
    } catch (_) {
      Fluttertoast.showToast(
        msg: 'Use Ctrl+V / long-press in the text box to paste.',
      );
    }
  }

  Future<void> showMessageActionsSheet({
    required BuildContext context,
    required Message message,
    required bool isMe,
    required String resiverUserId,
    FocusNode? focusNode,
  }) async {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '').toString().trim();
    final chatService = Provider.of<ChatServices>(context, listen: false);

    final canReply = !message.isDeleted && !message.isCallLog;
    final canCopy = !message.isDeleted && message.message.trim().isNotEmpty;
    final canEdit = isMe &&
        !message.isDeleted &&
        !message.isMedia &&
        !message.isCallLog &&
        message.id.isNotEmpty;
    final canForward = !message.isDeleted && !message.isCallLog;
    final canDeleteForEveryone =
        isMe && !message.isDeleted && !message.isCallLog && message.id.isNotEmpty;

    final previewLabel = message.isDeleted
        ? 'Deleted message'
        : message.isCallLog
            ? message.message
            : (message.message.trim().isNotEmpty
                ? message.message.trim()
                : ChatMediaHelper.previewText(
                    messageType: message.messageType,
                    fileName: message.fileName,
                    durationMs: message.durationMs,
                  ));

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).dividerColor.withOpacity(0.5),
                  ),
                ),
                child: Text(
                  previewLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              if (canReply)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.reply_rounded, color: AppColors.appColor),
                  title: Text('Reply', style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    startReplyingToMessage(
                      message,
                      resiverUserId,
                      focusNode: focusNode,
                    );
                  },
                ),
              if (canCopy)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.copy_rounded, color: AppColors.appColor),
                  title: Text('Copy', style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    await Clipboard.setData(ClipboardData(text: message.message));
                    Fluttertoast.showToast(msg: 'Copied to clipboard');
                  },
                ),
              if (canEdit)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.edit_outlined, color: AppColors.appColor),
                  title: Text('Edit message', style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    startEditingMessage(
                      message,
                      resiverUserId,
                      focusNode: focusNode,
                    );
                  },
                ),
              if (canForward)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.shortcut_rounded, color: AppColors.appColor),
                  title: Text('Forward', style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () {
                    Navigator.pop(sheetCtx);
                    unawaited(_showForwardPickerSheet(
                      context: context,
                      sourceMessage: message,
                    ));
                  },
                ),
              if (message.id.isNotEmpty)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.orange),
                  title: Text('Delete for me', style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    try {
                      await chatService.deleteMessageForMe(
                        userId: myUid,
                        otherUserId: resiverUserId,
                        messageId: message.id,
                      );
                      Fluttertoast.showToast(msg: 'Message deleted for you');
                    } catch (e) {
                      debugPrint('Delete for me error: $e');
                      Fluttertoast.showToast(msg: 'Unable to delete message.');
                    }
                  },
                ),
              if (canDeleteForEveryone)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent),
                  title: const Text(
                    'Delete for everyone',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        title: const Text('Delete for everyone?'),
                        content: const Text(
                          'This message will be removed for both you and the recipient.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.redAccent,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                    try {
                      await chatService.deleteMessageForEveryone(
                        userId: myUid,
                        otherUserId: resiverUserId,
                        messageId: message.id,
                      );
                      if (editingMessage?.id == message.id) {
                        cancelEditingMessage();
                      }
                      Fluttertoast.showToast(msg: 'Message deleted for everyone');
                    } catch (e) {
                      debugPrint('Delete for everyone error: $e');
                      Fluttertoast.showToast(msg: 'Unable to delete message.');
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showForwardPickerSheet({
    required BuildContext context,
    required Message sourceMessage,
  }) async {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final login = homeProv.userlocalDataOrNull?.userLogin;
    final myUid = (homeProv.uid ?? login?.id ?? '').toString().trim();
    final myName = login?.name ?? 'User';
    final myPic = ChatServices.firstProfileImage(
      login?.otherPic ?? login?.profilePic?.toString(),
    );
    if (myUid.isEmpty) return;

    // Collect recipients from active chat_rooms + matched/liked profiles
    final Map<String, Map<String, String>> recipientsById = {};
    try {
      final roomsSnap = await FirebaseFirestore.instance
          .collection('chat_rooms')
          .where('participants', arrayContains: myUid)
          .get();
      for (final doc in roomsSnap.docs) {
        final data = doc.data();
        final otherId = ChatServices.otherParticipantId(data, myUid);
        if (otherId.isEmpty || otherId == myUid) continue;
        final usersMap = data['users'];
        String name = 'User';
        String pic = '';
        if (usersMap is Map && usersMap[otherId] is Map) {
          final u = usersMap[otherId] as Map;
          final rawName = (u['name'] ?? '').toString().trim();
          if (rawName.isNotEmpty) name = rawName;
          pic = ChatServices.firstProfileImage((u['pic'] ?? '').toString());
        }
        recipientsById[otherId] = {'id': otherId, 'name': name, 'pic': pic};
      }
    } catch (e) {
      debugPrint('Forward room lookup error: $e');
    }

    try {
      if (context.mounted) {
        final homeState = context.read<HomePageCubit>().state;
        if (homeState is HomeCompleteState) {
          for (final profile in homeState.homeData.profilelist ?? const []) {
            final pid = (profile.profileId ?? '').toString().trim();
            if (pid.isEmpty || pid == myUid) continue;
            final pic = (profile.profileImages != null &&
                    profile.profileImages!.isNotEmpty)
                ? profile.profileImages!.first.toString()
                : '';
            recipientsById.putIfAbsent(
              pid,
              () => {
                'id': pid,
                'name': (profile.profileName ?? 'User').toString(),
                'pic': ChatServices.firstProfileImage(pic),
              },
            );
          }
        }
      }
    } catch (_) {}

    final blockedUids = getblockListApi?.blockedUids ?? const <String>{};
    recipientsById.removeWhere((id, _) => blockedUids.contains(id));

    if (!context.mounted) return;
    final allRecipients = recipientsById.values.toList()
      ..sort((a, b) => (a['name'] ?? '').toLowerCase().compareTo((b['name'] ?? '').toLowerCase()));

    String query = '';
    bool forwarding = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = query.trim().isEmpty
              ? allRecipients
              : allRecipients
                  .where((r) => (r['name'] ?? '')
                      .toLowerCase()
                      .contains(query.trim().toLowerCase()))
                  .toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.65,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withOpacity(0.35),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Forward to...',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (v) => setSheetState(() => query = v),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        hintText: 'Search contacts...',
                        filled: true,
                        fillColor: Theme.of(context).cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Text(
                                'No contacts available to forward.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                color: Theme.of(context)
                                    .dividerColor
                                    .withOpacity(0.4),
                              ),
                              itemBuilder: (_, idx) {
                                final user = filtered[idx];
                                final targetId = user['id'] ?? '';
                                final targetName = user['name'] ?? 'User';
                                final targetPic = user['pic'] ?? '';
                                final avatarUrl = ChatServices.resolveAvatarUrl(
                                  targetPic,
                                  Config.baseUrl,
                                );
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 20,
                                    backgroundImage: avatarUrl.isNotEmpty
                                        ? NetworkImage(avatarUrl)
                                        : const AssetImage('assets/Image/05.png')
                                            as ImageProvider,
                                    onBackgroundImageError: (_, __) {},
                                  ),
                                  title: Text(
                                    targetName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyLarge
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                  ),
                                  trailing: ElevatedButton(
                                    onPressed: forwarding
                                        ? null
                                        : () async {
                                            setSheetState(() => forwarding = true);
                                            try {
                                              final chatService =
                                                  Provider.of<ChatServices>(
                                                context,
                                                listen: false,
                                              );
                                              await chatService.forwardMessageAs(
                                                senderId: myUid,
                                                senderName: myName,
                                                senderPic: myPic,
                                                receiverId: targetId,
                                                receiverName: targetName,
                                                receiverPic: targetPic,
                                                sourceMessage: sourceMessage,
                                              );
                                              if (ctx.mounted) {
                                                Navigator.pop(sheetCtx);
                                              }
                                              Fluttertoast.showToast(
                                                msg: 'Forwarded to $targetName',
                                              );
                                              if (context.mounted) {
                                                final body = sourceMessage.isMedia
                                                    ? ChatMediaHelper.previewText(
                                                        messageType: sourceMessage.messageType,
                                                        caption: sourceMessage.message,
                                                        fileName: sourceMessage.fileName,
                                                        durationMs: sourceMessage.durationMs,
                                                      )
                                                    : sourceMessage.message;
                                                unawaited(
                                                  dispatchServerPush(
                                                    context: context,
                                                    receiverId: targetId,
                                                    type: 'message',
                                                    title: myName,
                                                    body: body,
                                                  ),
                                                );
                                              }
                                            } catch (e) {
                                              debugPrint('Forward error: $e');
                                              setSheetState(() => forwarding = false);
                                              Fluttertoast.showToast(
                                                msg: 'Unable to forward message.',
                                              );
                                            }
                                          },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.appColor,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                    ),
                                    child: const Text(
                                      'Send',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<PendingChatMedia> pendingUploadsFor(String receiverId) {
    final target = receiverId.trim();
    return _pendingUploads.where((u) => u.receiverId == target).toList();
  }

  void toggleAudioPlayback({
    required String audioId,
    required String url,
    int? fallbackDurationMs,
  }) {
    if (playingAudioId == audioId && isAudioPlaying) {
      ChatMediaIO.pauseAudio(audioId);
      isAudioPlaying = false;
      notifyListeners();
      return;
    }
    playingAudioId = audioId;
    isAudioPlaying = true;
    audioDurationMs = fallbackDurationMs ?? 0;
    notifyListeners();

    ChatMediaIO.playAudio(
      id: audioId,
      url: url,
      onProgress: (posMs, durMs) {
        if (playingAudioId != audioId) return;
        audioPositionMs = posMs;
        if (durMs > 0) audioDurationMs = durMs;
        notifyListeners();
      },
      onEnded: () {
        if (playingAudioId != audioId) return;
        isAudioPlaying = false;
        audioPositionMs = 0;
        notifyListeners();
      },
      onError: (err) {
        if (playingAudioId == audioId) {
          isAudioPlaying = false;
          audioPositionMs = 0;
          notifyListeners();
        }
        Fluttertoast.showToast(msg: err);
      },
    );
  }

  void seekAudioPlayback(String audioId, double ratio) {
    if (playingAudioId != audioId) return;
    ChatMediaIO.seekAudio(audioId, ratio);
    if (audioDurationMs > 0) {
      audioPositionMs = (audioDurationMs * ratio).round();
      notifyListeners();
    }
  }

  void stopAllAudio() {
    ChatMediaIO.stopAllAudio();
    playingAudioId = null;
    isAudioPlaying = false;
    audioPositionMs = 0;
    audioDurationMs = 0;
    notifyListeners();
  }

  Future<void> pickAndSendMedia({
    required BuildContext context,
    required String receiverId,
    required String mediaType,
    String? receiverName,
    String? receiverPic,
  }) async {
    final accept = mediaType == ChatMessageType.image
        ? 'image/jpeg,image/png,image/webp,image/gif'
        : '.pdf,.txt,.csv,.doc,.docx,.xls,.xlsx,.ppt,.pptx,.zip,.jpg,.jpeg,.png,.webp,.gif,.mp3,.wav,.ogg,.m4a,.webm';
    try {
      final picked = await ChatMediaIO.pickFile(accept: accept);
      if (picked == null || !context.mounted) return;
      final validationError = ChatMediaHelper.validate(
        bytes: picked.bytes,
        mediaType: mediaType,
        fileName: picked.fileName,
      );
      if (validationError != null) {
        Fluttertoast.showToast(msg: validationError);
        return;
      }
      final caption = mediaType == ChatMessageType.image ? controller.text.trim() : '';
      if (caption.isNotEmpty) {
        controller.clear();
      }
      await uploadAndSendMedia(
        context: context,
        receiverId: receiverId,
        mediaType: mediaType,
        bytes: picked.bytes,
        fileName: picked.fileName,
        mimeType: picked.mimeType,
        caption: caption,
        receiverName: receiverName,
        receiverPic: receiverPic,
      );
    } catch (e) {
      Fluttertoast.showToast(msg: e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> startVoiceRecording() async {
    if (isRecordingVoice) return;
    try {
      await ChatMediaIO.startVoiceRecording();
      isRecordingVoice = true;
      recordingElapsedMs = 0;
      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        recordingElapsedMs += 250;
        notifyListeners();
      });
      notifyListeners();
    } catch (e) {
      isRecordingVoice = false;
      _recordingTimer?.cancel();
      notifyListeners();
      Fluttertoast.showToast(msg: e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  void cancelVoiceRecording() {
    _recordingTimer?.cancel();
    ChatMediaIO.cancelVoiceRecording();
    isRecordingVoice = false;
    recordingElapsedMs = 0;
    notifyListeners();
  }

  Future<void> stopAndSendVoiceRecording({
    required BuildContext context,
    required String receiverId,
    String? receiverName,
    String? receiverPic,
  }) async {
    if (!isRecordingVoice) return;
    _recordingTimer?.cancel();
    final elapsedFallback = recordingElapsedMs;
    isRecordingVoice = false;
    recordingElapsedMs = 0;
    notifyListeners();

    try {
      final recorded = await ChatMediaIO.stopVoiceRecording();
      if (!context.mounted) return;
      final validationError = ChatMediaHelper.validate(
        bytes: recorded.bytes,
        mediaType: ChatMessageType.audio,
        fileName: recorded.fileName,
      );
      if (validationError != null) {
        Fluttertoast.showToast(msg: validationError);
        return;
      }
      await uploadAndSendMedia(
        context: context,
        receiverId: receiverId,
        mediaType: ChatMessageType.audio,
        bytes: recorded.bytes,
        fileName: recorded.fileName,
        mimeType: recorded.mimeType,
        durationMs: recorded.durationMs ?? elapsedFallback,
        receiverName: receiverName,
        receiverPic: receiverPic,
      );
    } catch (e) {
      Fluttertoast.showToast(msg: e.toString().replaceFirst('Bad state: ', ''));
    }
  }

  Future<void> uploadAndSendMedia({
    required BuildContext context,
    required String receiverId,
    required String mediaType,
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
    int? durationMs,
    String caption = '',
    String? receiverName,
    String? receiverPic,
    PendingChatMedia? existingItem,
  }) async {
    final item = existingItem ??
        PendingChatMedia(
          localId: '${DateTime.now().microsecondsSinceEpoch}_${_pendingUploads.length}',
          receiverId: receiverId.trim(),
          receiverName: receiverName,
          receiverPic: receiverPic,
          mediaType: mediaType,
          bytes: bytes,
          fileName: fileName,
          mimeType: mimeType,
          durationMs: durationMs,
          caption: caption,
        );

    item.isFailed = false;
    item.errorMessage = null;
    item.progress = 0.05;
    if (existingItem == null) {
      _pendingUploads.add(item);
    }
    notifyListeners();

    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final senderUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '').toString();
    final chatService = Provider.of<ChatServices>(context, listen: false);
    chatService.scrollDown();

    try {
      final formData = FormData.fromMap({
        'uid': senderUid,
        'receiver_id': receiverId.trim(),
        'media_type': mediaType,
        'file_name': fileName,
        if (durationMs != null && durationMs > 0) 'duration_ms': durationMs.toString(),
        'media': MultipartFile.fromBytes(bytes, filename: fileName),
      });

      final response = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.chatMediaUpload}',
        data: formData,
        onSendProgress: (sent, total) {
          if (total > 0) {
            item.progress = (sent / total).clamp(0.05, 0.95);
            notifyListeners();
          }
        },
      );

      final parsed = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to upload attachment.',
      );
      if (!parsed.success) {
        throw StateError(parsed.message);
      }

      final mediaMap = parsed.data['media'];
      if (mediaMap is! Map) {
        throw StateError('Server did not return uploaded media metadata.');
      }
      final mediaUrl = (mediaMap['mediaUrl'] ?? '').toString().trim();
      if (mediaUrl.isEmpty) {
        throw StateError('Uploaded media URL is missing.');
      }
      final signedRel = (mediaMap['signedUrl'] ?? '').toString().trim();
      if (signedRel.isNotEmpty) {
        final normalizedApi = Config.baseUrlApi.endsWith('/')
            ? Config.baseUrlApi.substring(0, Config.baseUrlApi.length - 1)
            : Config.baseUrlApi;
        final fullSigned = signedRel.startsWith('http://') ||
                signedRel.startsWith('https://')
            ? signedRel
            : '$normalizedApi/${signedRel.startsWith('/') ? signedRel.substring(1) : signedRel}';
        ChatMediaHelper.cacheSignedUrl(mediaUrl, fullSigned);
      }

      item.progress = 0.98;
      notifyListeners();

      if (!context.mounted) return;
      final activeReplyForMedia = (replyingToMessage != null &&
              replyingReceiverId == receiverId.trim())
          ? replyingToMessage
          : null;
      await chatService.sendMediaMessage(
        receiverId: receiverId,
        context: context,
        messageType: mediaType,
        mediaUrl: mediaUrl,
        caption: caption,
        fileName: (mediaMap['fileName'] ?? fileName).toString(),
        mimeType: (mediaMap['mimeType'] ?? mimeType).toString(),
        fileSize: int.tryParse((mediaMap['fileSize'] ?? bytes.length).toString()) ?? bytes.length,
        durationMs: int.tryParse((mediaMap['durationMs'] ?? durationMs ?? '').toString()) ?? durationMs,
        receiverName: receiverName,
        receiverPic: receiverPic,
        replyTo: activeReplyForMedia,
      );
      if (activeReplyForMedia != null) {
        replyingToMessage = null;
        replyingReceiverId = null;
      }

      _pendingUploads.removeWhere((u) => u.localId == item.localId);
      notifyListeners();

      final preview = ChatMediaHelper.previewText(
        messageType: mediaType,
        caption: caption,
        fileName: fileName,
        durationMs: durationMs,
      );
      if (!context.mounted) return;
      unawaited(
        dispatchServerPush(
          context: context,
          receiverId: receiverId,
          type: 'message',
          title: homeProv.userlocalDataOrNull?.userLogin?.name ?? 'New Message',
          body: preview,
        ),
      );
    } on DioException catch (e) {
      final parsed = ApiActionResult.fromError(
        e,
        fallback: 'Upload failed. Check your connection and retry.',
      );
      item.isFailed = true;
      item.errorMessage = parsed.message;
      notifyListeners();
    } catch (e) {
      item.isFailed = true;
      item.errorMessage = e.toString().replaceFirst('Bad state: ', '');
      notifyListeners();
    }
  }

  Future<void> retryPendingMedia(String localId, BuildContext context) async {
    final idx = _pendingUploads.indexWhere((u) => u.localId == localId);
    if (idx < 0) return;
    final item = _pendingUploads[idx];
    await uploadAndSendMedia(
      context: context,
      receiverId: item.receiverId,
      mediaType: item.mediaType,
      bytes: item.bytes,
      fileName: item.fileName,
      mimeType: item.mimeType,
      durationMs: item.durationMs,
      caption: item.caption,
      receiverName: item.receiverName,
      receiverPic: item.receiverPic,
      existingItem: item,
    );
  }

  void cancelPendingMedia(String localId) {
    _pendingUploads.removeWhere((u) => u.localId == localId);
    notifyListeners();
  }

  void _showAttachmentOptions({
    required BuildContext context,
    required String receiverId,
    String? receiverName,
    String? receiverPic,
  }) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.appColor.withOpacity(0.14),
                  child: Icon(Icons.photo_library_outlined, color: AppColors.appColor),
                ),
                title: const Text('Photo'),
                subtitle: const Text('JPEG, PNG, WebP or GIF (max 5 MB)'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  pickAndSendMedia(
                    context: context,
                    receiverId: receiverId,
                    mediaType: ChatMessageType.image,
                    receiverName: receiverName,
                    receiverPic: receiverPic,
                  );
                },
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.blue.withOpacity(0.14),
                  child: const Icon(Icons.insert_drive_file_outlined, color: Colors.blue),
                ),
                title: const Text('Document / File'),
                subtitle: const Text('PDF, TXT, Office docs, ZIP (max 10 MB)'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  pickAndSendMedia(
                    context: context,
                    receiverId: receiverId,
                    mediaType: ChatMessageType.file,
                    receiverName: receiverName,
                    receiverPic: receiverPic,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildMessageInpurt({
    required resiverUserId,
    required context,
    required void Function() ontap,
    required FocusNode? focusnodee,
    required Icon icon,
    required String images,
    required void Function() ontap1,
    String? receiverName,
    String? receiverPic,
  }) {
    if (isRecordingVoice) {
      return Padding(
        padding: const EdgeInsets.all(10.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.appColor),
          ),
          child: Row(
            children: [
              const Icon(Icons.fiber_manual_record, color: Colors.red, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Recording voice... ${ChatMediaHelper.formatDuration(recordingElapsedMs)}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Cancel recording',
                onPressed: cancelVoiceRecording,
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => stopAndSendVoiceRecording(
                  context: context,
                  receiverId: resiverUserId.toString(),
                  receiverName: receiverName,
                  receiverPic: receiverPic,
                ),
                child: Container(
                  height: 38,
                  width: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.appColor,
                  ),
                  child: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final isEditingCurrent = editingMessage != null &&
        editingReceiverId == resiverUserId.toString().trim();
    final isReplyingCurrent = !isEditingCurrent &&
        replyingToMessage != null &&
        replyingReceiverId == resiverUserId.toString().trim();

    return Padding(
      padding: const EdgeInsets.all(10.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isReplyingCurrent)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: AppColors.appColor, width: 3.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, size: 17, color: AppColors.appColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Replying to ${replyingToMessage!.senderName.trim().isNotEmpty ? replyingToMessage!.senderName.trim() : 'message'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.appColor,
                          ),
                        ),
                        Text(
                          Message.replySnippetFor(replyingToMessage!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel reply',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: cancelReplyingMessage,
                  ),
                ],
              ),
            ),
          if (isEditingCurrent)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                borderRadius: BorderRadius.circular(10),
                border: Border(
                  left: BorderSide(color: AppColors.appColor, width: 3.5),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.edit_rounded, size: 16, color: AppColors.appColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Editing message',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.appColor,
                          ),
                        ),
                        Text(
                          editingMessage!.message,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel editing',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: cancelEditingMessage,
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(
                height: 44,
                child: IconButton(
                  tooltip: 'Attach photo or file',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => _showAttachmentOptions(
                    context: context,
                    receiverId: resiverUserId.toString(),
                    receiverName: receiverName,
                    receiverPic: receiverPic,
                  ),
                  icon: Icon(
                    Icons.attach_file_rounded,
                    size: 21,
                    color: Theme.of(context).indicatorColor.withOpacity(0.75),
                  ),
                ),
              ),
              SizedBox(
                height: 44,
                child: IconButton(
                  tooltip: 'Paste from clipboard',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
                  onPressed: pasteFromClipboard,
                  icon: Icon(
                    Icons.content_paste_rounded,
                    size: 19,
                    color: Theme.of(context).indicatorColor.withOpacity(0.7),
                  ),
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: Listenable.merge(
                    focusnodee != null ? [focusnodee] : const [],
                  ),
                  builder: (context, child) {
                    final hasFocus = focusnodee?.hasFocus ?? false;
                    return Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: hasFocus
                              ? AppColors.appColor
                              : (Theme.of(context).dividerTheme.color ??
                                  Theme.of(context).dividerColor),
                        ),
                      ),
                      child: child,
                    );
                  },
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          style: Theme.of(context).textTheme.bodyMedium,
                          focusNode: focusnodee,
                          controller: controller,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          minLines: 1,
                          maxLines: 5,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.fromLTRB(14, 12, 6, 12),
                            hintStyle: Theme.of(context).textTheme.bodySmall,
                            hintText: isEditingCurrent
                                ? 'Edit message...'
                                : (AppLocalizations.of(context)
                                        ?.translate("Say Something..") ??
                                    "Say Something.."),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            filled: false,
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              InkWell(
                                onTap: ontap,
                                child: icon,
                              ),
                              if (!isEditingCurrent) ...[
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: ontap1,
                                  child: SvgPicture.asset(
                                    images,
                                    height: 24,
                                    width: 24,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                InkWell(
                                  onTap: startVoiceRecording,
                                  child: Padding(
                                    padding: const EdgeInsets.all(2.0),
                                    child: Icon(
                                      Icons.mic_none_rounded,
                                      size: 23,
                                      color: AppColors.appColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                height: 44,
                child: Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: isSendingMessage
                        ? null
                        : () {
                            sendMessage(
                              resiverUserId: resiverUserId,
                              fmctoken: fmctoken,
                              context: context,
                              receiverName: receiverName,
                              receiverPic: receiverPic,
                            );
                          },
                    child: Container(
                      height: 40,
                      width: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSendingMessage
                            ? AppColors.appColor.withOpacity(0.6)
                            : AppColors.appColor,
                      ),
                      child: Center(
                        child: isSendingMessage
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : isEditingCurrent
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : SvgPicture.asset("assets/icons/Send.svg"),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }


  Widget buildMessageList({
    required String resiverUserId,
    required context,
    FocusNode? focusNode,
  }) {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    String myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();
    final pending = pendingUploadsFor(resiverUserId);
    return Consumer<ChatServices>(
      builder: (context, value, child) {
        final visibleMessages = value.visibleMessagesFor(myUid);
        return value.loading
            ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
            : value.messageError != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Unable to load messages. Check your connection.',
                          style: Theme.of(context).textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: value.retryMessages,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : (visibleMessages.isEmpty && pending.isEmpty)
                    ? Center(
                        child: Text(
                          'Say Hello!',
                          style: TextStyle(
                            color: Theme.of(context).indicatorColor.withOpacity(0.6),
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: Provider.of<ChatServices>(context, listen: false)
                            .scrollController,
                        itemCount: visibleMessages.length + pending.length,
                        physics: const BouncingScrollPhysics(),
                        itemBuilder: (context, index) {
                          if (index < visibleMessages.length) {
                            final msg = visibleMessages[index];
                            final isMe = myUid.isNotEmpty && msg.senderId == myUid;
                            void openActions() => showMessageActionsSheet(
                                  context: context,
                                  message: msg,
                                  isMe: isMe,
                                  resiverUserId: resiverUserId,
                                  focusNode: focusNode,
                                );
                            return Column(
                              children: [
                                MessageBubble(
                                  isMe: isMe,
                                  message: msg,
                                  onLongPress: openActions,
                                  onActionTap: msg.isCallLog ? null : openActions,
                                  onSwipeReply: (msg.isCallLog || msg.isDeleted)
                                      ? null
                                      : () => startReplyingToMessage(
                                            msg,
                                            resiverUserId,
                                            focusNode: focusNode,
                                          ),
                                ),
                                const SizedBox(height: 10),
                              ],
                            );
                          }
                          final pendingItem = pending[index - visibleMessages.length];
                          return Column(
                            children: [
                              PendingMediaBubble(
                                item: pendingItem,
                                onRetry: () =>
                                    retryPendingMedia(pendingItem.localId, context),
                                onCancel: () =>
                                    cancelPendingMedia(pendingItem.localId),
                              ),
                              const SizedBox(height: 10),
                            ],
                          );
                        },
                      );
      },
    );
  }

  // final ScrollController scrollController = ScrollController(initialScrollOffset: 50.0);

  List chatofdate = [];

  Widget buildMessageiteam(DocumentSnapshot document,context) {
    Map<String, dynamic> data = document.data() as Map<String, dynamic>;
    // WidgetsBinding.instance.addPostFrameCallback((_) {
    //   // scrollDown();
    // });

    var alingmentt = (data["senderid"] == Provider.of<HomeProvider>(context,listen: false).uid) ? Alignment.centerRight : Alignment.centerLeft;

    return Container(
      alignment: alingmentt,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment:
          (data["senderid"] == Provider.of<HomeProvider>(context,listen: false).uid)
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            ChatBubble(
              chatColor: (data["senderid"] == Provider.of<HomeProvider>(context,listen: false).uid)
                  ? AppColors.appColor
                  : Colors.grey.shade100,
              textColor: (data["senderid"] == Provider.of<HomeProvider>(context,listen: false).uid)
                  ? Colors.white
                  : Colors.black,
              message: data["message"],
              alingment: (data["senderid"] == Provider.of<HomeProvider>(context,listen: false).uid)
                  ? false
                  : true,
            ),

            const SizedBox(
              height: 5,
            ),

            Text(DateFormat('hh:mm a').format(DateTime.fromMicrosecondsSinceEpoch(data["timestamp"].microsecondsSinceEpoch)).toString(), style: const TextStyle(fontSize: 10,)),


          ],
        ),
      ),
    );
  }

  Future<void> sendMessage({
    required String resiverUserId,
    required String fmctoken,
    required BuildContext context,
    String? receiverName,
    String? receiverPic,
  }) async {
    final message = controller.text.trim();
    if (message.isEmpty || isSendingMessage) return;

    final isEditingCurrent = editingMessage != null &&
        editingReceiverId == resiverUserId.toString().trim();

    isSendingMessage = true;
    notifyListeners();

    try {
      final chatService = Provider.of<ChatServices>(context, listen: false);
      if (isEditingCurrent) {
        final homeProv = Provider.of<HomeProvider>(context, listen: false);
        final myUid = (homeProv.uid ??
                homeProv.userlocalDataOrNull?.userLogin?.id ??
                '')
            .toString()
            .trim();
        await chatService.editMessage(
          userId: myUid,
          otherUserId: resiverUserId,
          messageId: editingMessage!.id,
          newText: message,
        );
        editingMessage = null;
        editingReceiverId = null;
        controller.clear();
        if (context.mounted) {
          FocusScope.of(context).unfocus();
        }
        Fluttertoast.showToast(msg: 'Message updated');
        return;
      }

      final activeReply = (replyingToMessage != null &&
              replyingReceiverId == resiverUserId.toString().trim())
          ? replyingToMessage
          : null;

      await chatService.sendMessage(
        receiverId: resiverUserId,
        messeage: message,
        context: context,
        receiverName: receiverName,
        receiverPic: receiverPic,
        replyTo: activeReply,
      );
      if (activeReply != null) {
        replyingToMessage = null;
        replyingReceiverId = null;
      }
      controller.clear();
      if (context.mounted) {
        FocusScope.of(context).unfocus();
      }
    } catch (error) {
      debugPrint("Chat service send error: $error");
      if (context.mounted) {
        Fluttertoast.showToast(
          msg:
              AppLocalizations.of(context)?.translate("Something Want Wrong") ??
                  "Unable to send message. Please try again.",
        );
      }
      return;
    } finally {
      isSendingMessage = false;
      notifyListeners();
    }

    if (!context.mounted) return;
    final senderName = Provider.of<HomeProvider>(context, listen: false)
            .userlocalDataOrNull
            ?.userLogin
            ?.name ??
        'New Message';
    unawaited(
      dispatchServerPush(
        context: context,
        receiverId: resiverUserId,
        type: 'message',
        title: senderName,
        body: message,
      ),
    );
  }

  bool isSendingMessage = false;

  void scrollDown() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(scrollController.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeInOut);
  }

  final Api _api = Api();

  /// Sends a push notification strictly through the authenticated PHP backend
  /// (`POST /api/send_push.php`) so privileged FCM credentials stay server-side.
  Future<void> dispatchServerPush({
    required BuildContext context,
    required String receiverId,
    required String type,
    required String title,
    required String body,
    String? channelId,
  }) async {
    try {
      final homeProv = Provider.of<HomeProvider>(context, listen: false);
      final senderUid =
          (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '')
              .toString();
      if (senderUid.isEmpty || receiverId.trim().isEmpty) return;
      final senderName = homeProv.userlocalDataOrNull?.userLogin?.name ?? '';
      final senderPic = ChatServices.firstProfileImage(
        homeProv.userlocalDataOrNull?.userLogin?.otherPic ??
            homeProv.userlocalDataOrNull?.userLogin?.profilePic?.toString(),
      );
      await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.sendPushApi}',
        data: {
          'uid': senderUid,
          'receiver_id': receiverId.trim(),
          'type': type,
          'title': title,
          'body': body,
          'sender_name': senderName,
          'sender_pic': senderPic,
          if (channelId != null && channelId.isNotEmpty) 'channel_id': channelId,
        },
        options: Options(receiveTimeout: const Duration(seconds: 5)),
      );
    } catch (e) {
      debugPrint('Server push dispatch skipped/failed: $e');
    }
  }

  void sendPushMessage(String body, String title, String token, BuildContext context) async {
    // Legacy signature preserved; no client-side FCM credentials are used.
    // Callers should use dispatchServerPush with receiverId.
    if (uid == null || uid!.isEmpty) return;
  }

  Future<void> vcNotificationMessage(String body, String title, String token, BuildContext context, String vcId) async {
    if (uid == null || uid!.isEmpty) return;
    await dispatchServerPush(
      context: context,
      receiverId: uid!,
      type: 'video_call',
      title: title,
      body: body,
      channelId: vcId,
    );
  }

  Future<void> audioNotificationMessage(String body, String title, String token, BuildContext context, String vcId) async {
    if (uid == null || uid!.isEmpty) return;
    await dispatchServerPush(
      context: context,
      receiverId: uid!,
      type: 'audio_call',
      title: title,
      body: body,
      channelId: vcId,
    );
  }


  Future<dynamic> isUserOnlie(String uid, bool isonline) async {
    CollectionReference collectionReference =
    FirebaseFirestore.instance.collection('datingUser');
    collectionReference.doc(uid).update({"isOnline": isonline});
  }

  GetblockListApi? getblockListApi;

Future getblockklisttApi(context) async {
  final homeProv = Provider.of<HomeProvider>(context, listen: false);
  final currentUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '').toString();
  if (currentUid.isEmpty) return;

  Map data = {
    "uid" : currentUid,
  };

  try{
    var response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.getblockapi}",data: data);
    if (response.statusCode == 200) {
      dynamic payload = response.data;
      if (payload is String) {
        try {
          payload = jsonDecode(payload);
        } catch (_) {}
      }
      if (payload is Map) {
        getblockListApi = GetblockListApi.fromJson(Map<String, dynamic>.from(payload));
        notifyListeners();
      }
    }
  }catch(e){
    debugPrint("getblockklisttApi error: $e");
  }

}

  @override
  void dispose() {
    _recordingTimer?.cancel();
    ChatMediaIO.cancelVoiceRecording();
    ChatMediaIO.stopAllAudio();
    searchController.dispose();
    controller.dispose();
    scrollController.dispose();
    super.dispose();
  }

  /// Clears user-scoped chat UI state on logout or account deletion.
  void clearSession() {
    _recordingTimer?.cancel();
    ChatMediaIO.cancelVoiceRecording();
    ChatMediaIO.stopAllAudio();
    _pendingUploads.clear();
    isRecordingVoice = false;
    recordingElapsedMs = 0;
    playingAudioId = null;
    isAudioPlaying = false;
    audioPositionMs = 0;
    audioDurationMs = 0;
    uid = null;
    fmctoken = "";
    getblockListApi = null;
    isSearch = false;
    isLoading = false;
    isSendingMessage = false;
    editingMessage = null;
    editingReceiverId = null;
    replyingToMessage = null;
    replyingReceiverId = null;
    controller.clear();
    searchController.clear();
    notifyListeners();
  }
}