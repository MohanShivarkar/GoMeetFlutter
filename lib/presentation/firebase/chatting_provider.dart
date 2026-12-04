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
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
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

      item.progress = 0.98;
      notifyListeners();

      if (!context.mounted) return;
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
      );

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

    return Padding(
      padding: const EdgeInsets.all(10.0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Attach photo or file',
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            onPressed: () => _showAttachmentOptions(
              context: context,
              receiverId: resiverUserId.toString(),
              receiverName: receiverName,
              receiverPic: receiverPic,
            ),
            icon: Icon(
              Icons.attach_file_rounded,
              color: Theme.of(context).indicatorColor.withOpacity(0.75),
            ),
          ),
          Expanded(
            child: TextField(
              style: Theme.of(context).textTheme.bodyMedium,
              focusNode: focusnodee,
              controller: controller,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => sendMessage(
                resiverUserId: resiverUserId,
                fmctoken: fmctoken,
                context: context,
                receiverName: receiverName,
                receiverPic: receiverPic,
              ),
              decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.all(12),
                  suffixIcon: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: ontap,
                        child: icon,
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: ontap1,
                        child: SvgPicture.asset(images, height: 26, width: 26),
                      ),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: startVoiceRecording,
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Icon(
                            Icons.mic_none_rounded,
                            size: 24,
                            color: AppColors.appColor,
                          ),
                        ),
                      ),
                      InkWell(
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
                          margin: const EdgeInsets.all(5),
                          height: 38,
                          width: 38,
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
                                : SvgPicture.asset("assets/icons/Send.svg"),
                          ),
                        ),
                      ),
                    ],
                  ),
                  hintStyle: Theme.of(context).textTheme.bodySmall,
                  hintText: AppLocalizations.of(context)?.translate("Say Something..") ?? "Say Something..",
                  fillColor: Theme.of(context).cardColor,
                  filled: true,
                  border: OutlineInputBorder(
                      borderSide: BorderSide(
                          color: Theme.of(context).dividerTheme.color ??
                              Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(12)),
                  enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                          color: Theme.of(context).dividerTheme.color ??
                              Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(12)),
                  focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: AppColors.appColor),
                      borderRadius: BorderRadius.circular(12)),
                  disabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(
                          color: Theme.of(context).dividerTheme.color ??
                              Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(12))),
            ),
          ),
        ],
      ),
    );
  }


  Widget buildMessageList({required String resiverUserId, required context}) {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    String myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();
    final pending = pendingUploadsFor(resiverUserId);
    return Consumer<ChatServices>(
      builder: (context, value, child) => value.loading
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
              : (value.messages.isEmpty && pending.isEmpty)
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
                  controller: Provider.of<ChatServices>(context, listen: false).scrollController,
                  itemCount: value.messages.length + pending.length,
                  physics: const BouncingScrollPhysics(),
                  itemBuilder: (context, index) {
                    if (index < value.messages.length) {
                      final msg = value.messages[index];
                      final isMe = myUid.isNotEmpty && msg.senderId == myUid;
                      return Column(
                        children: [
                          MessageBubble(
                            isMe: isMe,
                            message: msg,
                          ),
                          const SizedBox(height: 10),
                        ],
                      );
                    }
                    final pendingItem = pending[index - value.messages.length];
                    return Column(
                      children: [
                        PendingMediaBubble(
                          item: pendingItem,
                          onRetry: () => retryPendingMedia(pendingItem.localId, context),
                          onCancel: () => cancelPendingMedia(pendingItem.localId),
                        ),
                        const SizedBox(height: 10),
                      ],
                    );
                  },
                ),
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
    isSendingMessage = true;
    notifyListeners();

    try {
      final chatService = Provider.of<ChatServices>(context, listen: false);
      await chatService.sendMessage(
        receiverId: resiverUserId,
        messeage: message,
        context: context,
        receiverName: receiverName,
        receiverPic: receiverPic,
      );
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
    controller.clear();
    searchController.clear();
    notifyListeners();
  }
}