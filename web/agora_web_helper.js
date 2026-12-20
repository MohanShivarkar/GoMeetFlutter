// web/agora_web_helper.js
// WebRTC calling bridge and Web Notifications for LoveCloud PWA using Agora Web SDK NG (v4.x)

window.agoraWebBridge = {
  client: null,
  appId: null,
  channel: null,
  localAudioTrack: null,
  localVideoTrack: null,
  remoteUsers: {},
  containers: {},
  _initPromise: null,
  _leavePromise: null,
  _isLeaving: false,
  _callSeq: 0,
  _activeSessionId: 0,
  _localMutedAudio: false,
  _localMutedVideo: false,
  _remoteMutedAudio: false,
  onJoinSuccessCallback: null,
  onUserJoinedCallback: null,
  onUserOfflineCallback: null,
  onErrorCallback: null,
  onConnectionStateCallback: null,
  onTokenPrivilegeWillExpireCallback: null,

  _ringtoneAudioCtx: null,
  _ringtoneInterval: null,

  _emitError: function(code, message) {
    console.warn("[AgoraWeb] Error [" + code + "]:", message);
    if (this.onErrorCallback) {
      try {
        this.onErrorCallback(String(code), String(message));
      } catch(e) {}
    }
  },

  _waitForSdk: async function(maxWaitMs = 6000) {
    if (window.AgoraRTC) return true;
    const deadline = Date.now() + maxWaitMs;
    while (!window.AgoraRTC && Date.now() < deadline) {
      await new Promise((r) => setTimeout(r, 150));
    }
    return Boolean(window.AgoraRTC);
  },

  // --- Web Notification & Ringtone Methods ---
  requestNotificationPermission: async function() {
    if (!("Notification" in window)) {
      console.log("[AgoraWeb] Web Notifications not supported in this browser");
      return false;
    }
    if (Notification.permission === "granted") {
      return true;
    }
    if (Notification.permission !== "denied") {
      try {
        const permission = await Notification.requestPermission();
        console.log("[AgoraWeb] Notification permission result:", permission);
        return permission === "granted";
      } catch(e) {
        console.warn("[AgoraWeb] Notification permission error:", e);
        return false;
      }
    }
    return false;
  },

  showWebNotification: function(title, body, icon) {
    if (!("Notification" in window) || Notification.permission !== "granted") {
      return;
    }
    try {
      const options = {
        body: body || "",
        icon: icon || "icons/Icon-192.png",
        badge: "icons/Icon-192.png",
        tag: "lovecloud-" + Date.now(),
        renotify: true,
        vibrate: [200, 100, 200]
      };
      const notif = new Notification(title, options);
      notif.onclick = function() {
        window.focus();
        notif.close();
      };
      setTimeout(() => { try { notif.close(); } catch(e) {} }, 8000);
    } catch(e) {
      console.warn("[AgoraWeb] showWebNotification error:", e);
    }
  },

  playRingtone: function() {
    this.stopRingtone();
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      this._ringtoneAudioCtx = new AudioCtx();
      if (this._ringtoneAudioCtx.state === 'suspended') {
        this._ringtoneAudioCtx.resume().catch(() => {});
      }

      const playBurst = () => {
        if (!this._ringtoneAudioCtx || this._ringtoneAudioCtx.state === 'closed') return;
        try {
          const now = this._ringtoneAudioCtx.currentTime;
          const osc1 = this._ringtoneAudioCtx.createOscillator();
          const osc2 = this._ringtoneAudioCtx.createOscillator();
          const gain = this._ringtoneAudioCtx.createGain();

          osc1.frequency.value = 440;
          osc2.frequency.value = 480;

          gain.gain.setValueAtTime(0.001, now);
          gain.gain.exponentialRampToValueAtTime(0.18, now + 0.05);
          gain.gain.setValueAtTime(0.18, now + 1.8);
          gain.gain.exponentialRampToValueAtTime(0.001, now + 1.95);

          osc1.connect(gain);
          osc2.connect(gain);
          gain.connect(this._ringtoneAudioCtx.destination);

          osc1.start(now);
          osc2.start(now);
          osc1.stop(now + 2.0);
          osc2.stop(now + 2.0);
        } catch(e) {
          console.warn("[AgoraWeb] playBurst error:", e);
        }
      };

      playBurst();
      this._ringtoneInterval = setInterval(playBurst, 4000);
    } catch(err) {
      console.warn("[AgoraWeb] Ringtone failed to start:", err);
    }
  },

  stopRingtone: function() {
    if (this._ringtoneInterval) {
      clearInterval(this._ringtoneInterval);
      this._ringtoneInterval = null;
    }
    if (this._ringtoneAudioCtx) {
      try { this._ringtoneAudioCtx.close(); } catch(e) {}
      this._ringtoneAudioCtx = null;
    }
  },

  // --- Agora Container Registration & Live DOM Traversal ---
  onContainerCreated: function(id, el) {
    if (!id || !el) return;
    this.containers[id] = el;
    // Wait a tick for Flutter to attach the platform view div into the live DOM
    const tryAttach = () => {
      if (id === 'agora-local-video' && this.localVideoTrack && !this._localMutedVideo) {
        this._renderLocalVideo(35);
      }
      if (id === 'agora-remote-video') {
        const uids = Object.keys(this.remoteUsers);
        for (let i = uids.length - 1; i >= 0; i--) {
          const u = this.remoteUsers[uids[i]];
          if (u && u.videoTrack) {
            this._renderRemoteVideo(u, 35);
            break;
          }
        }
      }
    };
    setTimeout(tryAttach, 50);
  },

  _findContainer: function(id) {
    // Only return a cached container if it is actually attached to the live DOM.
    const cached = this.containers[id];
    if (cached && cached.isConnected) {
      return cached;
    }
    if (cached && !cached.isConnected) {
      // Do NOT return a detached div from a previous call.
      delete this.containers[id];
    }

    let el = document.getElementById(id);
    if (el && el.isConnected) {
      this.containers[id] = el;
      return el;
    }

    const flt = document.querySelector('flt-glass-pane');
    if (flt && flt.shadowRoot) {
      const found = flt.shadowRoot.getElementById
        ? flt.shadowRoot.getElementById(id)
        : flt.shadowRoot.querySelector('#' + id);
      if (found && found.isConnected) {
        this.containers[id] = found;
        return found;
      }
    }

    function findInTree(root) {
      if (!root) return null;
      if (root.getElementById) {
        const found = root.getElementById(id);
        if (found && found.isConnected) return found;
      }
      if (root.querySelector) {
        const found = root.querySelector('#' + id);
        if (found && found.isConnected) return found;
      }
      const children = root.children || [];
      for (let i = 0; i < children.length; i++) {
        if (children[i].shadowRoot) {
          const found = findInTree(children[i].shadowRoot);
          if (found) return found;
        }
      }
      return null;
    }
    const found = findInTree(document.body);
    if (found) {
      this.containers[id] = found;
    }
    return found || null;
  },

  // --- Client Lifecycle ---
  beginSession: function(sessionId) {
    this._activeSessionId = sessionId || (this._activeSessionId + 1);
    return this._activeSessionId;
  },

  releaseSession: function(sessionId) {
    // Only clear callbacks if this session is still the active one (prevents
    // an older call's async dispose from wiping out a newer call's callbacks).
    if (sessionId && sessionId !== this._activeSessionId) {
      return;
    }
    this.onJoinSuccessCallback = null;
    this.onUserJoinedCallback = null;
    this.onUserOfflineCallback = null;
    this.onErrorCallback = null;
    this.onConnectionStateCallback = null;
    this.onTokenPrivilegeWillExpireCallback = null;
  },

  initClient: function(appId) {
    const seq = ++this._callSeq;
    const run = async () => {
      const sdkReady = await this._waitForSdk(6000);
      if (!sdkReady) {
        this._emitError("SDK_MISSING", "Calling SDK failed to load. Please refresh and try again.");
        return false;
      }
      if (this._leavePromise) {
        try { await this._leavePromise; } catch(e) {}
      }
      if (this.client) {
        try { await this.leaveChannel(); } catch(e) {}
      }
      if (seq !== this._callSeq) {
        return false;
      }

      this.appId = appId;
      this._localMutedAudio = false;
      this._localMutedVideo = false;
      this._remoteMutedAudio = false;
      this.remoteUsers = {};

      // Use h264 on Safari/iOS WebKit for better hardware acceleration, vp8 elsewhere
      const ua = (navigator.userAgent || "").toLowerCase();
      const isSafari = /safari/.test(ua) && !/chrome|crios|android/.test(ua);
      this.client = AgoraRTC.createClient({
        mode: "rtc",
        codec: isSafari ? "h264" : "vp8"
      });
      this._setupListeners(seq);

      AgoraRTC.onAudioAutoplayFailed = () => {
        console.warn("[AgoraWeb] Audio autoplay blocked. Waiting for user interaction to resume...");
        const unlock = () => {
          try { AgoraRTC.resumeAudio(); } catch(e) {}
          Object.values(this.remoteUsers).forEach((u) => {
            if (u && u.audioTrack) {
              try { u.audioTrack.play(); } catch(_) {}
            }
          });
        };
        window.addEventListener("click", unlock, { once: true });
        window.addEventListener("touchstart", unlock, { once: true });
      };

      console.log("[AgoraWeb] Client initialized with appId:", appId, "codec:", isSafari ? "h264" : "vp8");
      return true;
    };
    this._initPromise = run();
    return this._initPromise;
  },

  _subscribeAndPlay: async function(user, mediaType, seq) {
    if (!this.client || seq !== this._callSeq) return;
    try {
      await this.client.subscribe(user, mediaType);
      if (seq !== this._callSeq) return;
      this.remoteUsers[user.uid] = user;

      if (mediaType === "audio" && user.audioTrack) {
        try {
          user.audioTrack.play();
          if (this._remoteMutedAudio) {
            user.audioTrack.setVolume(0);
          }
        } catch(e) {
          console.warn("[AgoraWeb] audioTrack.play error:", e);
        }
      }
      if (mediaType === "video" && user.videoTrack) {
        this._renderRemoteVideo(user, 40);
      }

      if (this.onUserJoinedCallback) {
        this.onUserJoinedCallback(user.uid);
      }
    } catch (err) {
      console.error("[AgoraWeb] Error subscribing to remote user:", user.uid, mediaType, err);
    }
  },

  _setupListeners: function(seq) {
    if (!this.client) return;

    this.client.on("connection-state-change", (curState, prevState, reason) => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Connection state:", prevState, "->", curState, reason || "");
      if (this.onConnectionStateCallback) {
        try { this.onConnectionStateCallback(String(curState), String(reason || "")); } catch(e) {}
      }
    });

    // Notify Flutter immediately when a remote user enters the channel — even
    // before their camera/mic finishes publishing (prevents 35s false timeouts).
    this.client.on("user-joined", (user) => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Remote user joined channel:", user.uid);
      this.remoteUsers[user.uid] = user;
      if (this.onUserJoinedCallback) {
        try { this.onUserJoinedCallback(user.uid); } catch(e) {}
      }
    });

    this.client.on("user-published", async (user, mediaType) => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Remote user published:", user.uid, "mediaType:", mediaType);
      await this._subscribeAndPlay(user, mediaType, seq);
    });

    this.client.on("user-unpublished", (user, mediaType) => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Remote user unpublished:", user.uid, mediaType);
      if (mediaType === "video") {
        const el = this._findContainer("agora-remote-video");
        if (el) el.innerHTML = "";
      }
    });

    this.client.on("token-privilege-will-expire", () => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Token privilege will expire");
      if (this.onTokenPrivilegeWillExpireCallback) {
        try { this.onTokenPrivilegeWillExpireCallback(this.channel || ""); } catch(e) {}
      }
    });

    this.client.on("user-left", (user, reason) => {
      if (seq !== this._callSeq) return;
      console.log("[AgoraWeb] Remote user left:", user.uid, "reason:", reason);
      delete this.remoteUsers[user.uid];
      const el = this._findContainer("agora-remote-video");
      if (el && Object.keys(this.remoteUsers).length === 0) {
        el.innerHTML = "";
      }
      if (this.onUserOfflineCallback) {
        this.onUserOfflineCallback(user.uid);
      }
    });
  },

  _createCameraTrackWithFallback: async function() {
    const configs = [
      { encoderConfig: "720p_1", facingMode: "user" },
      { encoderConfig: "480p_1" },
      {}
    ];
    let lastErr = null;
    for (let i = 0; i < configs.length; i++) {
      try {
        return await AgoraRTC.createCameraVideoTrack(configs[i]);
      } catch (err) {
        lastErr = err;
        const name = (err && (err.code || err.name || "")).toString().toUpperCase();
        // Do not retry if user explicitly denied permission or no device exists
        if (name.includes("PERMISSION_DENIED") || name.includes("NOT_ALLOWED") || name.includes("DEVICE_NOT_FOUND")) {
          throw err;
        }
        console.warn("[AgoraWeb] Camera config attempt", i + 1, "failed, trying fallback:", err);
      }
    }
    throw lastErr;
  },

  joinChannel: async function(appId, channel, token, uid, isVideo) {
    this.channel = channel;
    if (this._initPromise) {
      await this._initPromise;
    }
    if (this._leavePromise) {
      try { await this._leavePromise; } catch(e) {}
    }
    if (!this.client) {
      const ok = await this.initClient(appId);
      if (!ok) return false;
    }
    const seq = this._callSeq;
    try {
      const parsedUid = (uid !== null && uid !== undefined && String(uid).trim() !== "" && parseInt(uid, 10) > 0)
        ? parseInt(uid, 10)
        : null;
      const effectiveToken = (token && token !== appId && String(token).trim() !== "")
        ? String(token).trim()
        : null;

      console.log("[AgoraWeb] Joining channel:", channel, "uid:", parsedUid, "isVideo:", isVideo);
      const joinedUid = await this.client.join(appId, channel, effectiveToken, parsedUid);
      if (seq !== this._callSeq || !this.client) {
        return false;
      }
      console.log("[AgoraWeb] Joined channel successfully with uid:", joinedUid);

      // Immediately tell Flutter we joined so local/remote AgoraVideoView containers mount
      // right away (do not block on browser camera/mic permission dialogs).
      if (this.onJoinSuccessCallback) {
        try { this.onJoinSuccessCallback(joinedUid); } catch(e) {}
      }

      // Catch up on any remote users who ALREADY joined/published before we finished joining
      const existingRemotes = Array.isArray(this.client.remoteUsers) ? this.client.remoteUsers : [];
      for (let i = 0; i < existingRemotes.length; i++) {
        const ru = existingRemotes[i];
        this.remoteUsers[ru.uid] = ru;
        if (this.onUserJoinedCallback) {
          try { this.onUserJoinedCallback(ru.uid); } catch(e) {}
        }
        if (ru.hasAudio) {
          await this._subscribeAndPlay(ru, "audio", seq);
        }
        if (ru.hasVideo) {
          await this._subscribeAndPlay(ru, "video", seq);
        }
      }

      const tracksToPublish = [];
      let micError = null;
      let camError = null;

      // 1. Microphone track (Audio)
      try {
        const audioTrack = await AgoraRTC.createMicrophoneAudioTrack({
          AEC: true,
          ANS: true,
          AGC: true
        });
        if (seq !== this._callSeq) {
          audioTrack.stop();
          audioTrack.close();
          return false;
        }
        this.localAudioTrack = audioTrack;
        if (this._localMutedAudio) {
          await this.localAudioTrack.setEnabled(false);
        }
        tracksToPublish.push(this.localAudioTrack);
      } catch (err) {
        micError = err;
        const code = (err && (err.code || err.name)) || "MIC_ERROR";
        this._emitError(code, "Microphone permission denied or no microphone found.");
      }

      // 2. Camera track (Video) with 720p -> 480p -> default fallback
      if (isVideo) {
        try {
          const videoTrack = await this._createCameraTrackWithFallback();
          if (seq !== this._callSeq) {
            videoTrack.stop();
            videoTrack.close();
            return false;
          }
          this.localVideoTrack = videoTrack;
          if (this._localMutedVideo) {
            await this.localVideoTrack.setEnabled(false);
          } else {
            setTimeout(() => this._renderLocalVideo(35), 100);
          }
          tracksToPublish.push(this.localVideoTrack);
        } catch (err) {
          camError = err;
          const code = (err && (err.code || err.name)) || "CAMERA_ERROR";
          this._emitError(code, "Camera unavailable or permission denied (continuing with audio).");
        }
      }

      if (seq !== this._callSeq || !this.client) {
        return false;
      }

      if (tracksToPublish.length > 0) {
        await this.client.publish(tracksToPublish);
      } else if (micError && (!isVideo || camError)) {
        this._emitError("PERMISSION_DENIED", "Please allow microphone/camera permissions in your browser to call.");
      }

      return true;
    } catch (e) {
      if (seq === this._callSeq) {
        this._emitError((e && e.code) || "JOIN_FAILED", (e && e.message) || "Unable to connect to call.");
      }
      return false;
    }
  },

  _renderLocalVideo: function(retries = 35) {
    if (!this.localVideoTrack || this._localMutedVideo) return;
    const el = this._findContainer("agora-local-video");
    if (el) {
      el.innerHTML = "";
      el.style.width = "100%";
      el.style.height = "100%";
      el.style.position = "relative";
      try {
        this.localVideoTrack.play(el, { fit: "cover" });
      } catch (e) {
        console.warn("[AgoraWeb] localVideoTrack.play error:", e);
      }
    } else if (retries > 0) {
      setTimeout(() => this._renderLocalVideo(retries - 1), 150);
    }
  },

  _renderRemoteVideo: function(user, retries = 40) {
    if (!user || !user.videoTrack) return;
    const el = this._findContainer("agora-remote-video");
    if (el) {
      el.innerHTML = "";
      el.style.width = "100%";
      el.style.height = "100%";
      el.style.position = "absolute";
      el.style.top = "0";
      el.style.left = "0";
      try {
        user.videoTrack.play(el, { fit: "cover" });
      } catch (e) {
        console.warn("[AgoraWeb] remote videoTrack.play error:", e);
      }
    } else if (retries > 0) {
      setTimeout(() => this._renderRemoteVideo(user, retries - 1), 150);
    }
  },

  leaveChannel: function() {
    if (this._leavePromise) return this._leavePromise;
    this._callSeq++;
    this._isLeaving = true;
    this.stopRingtone();

    const doLeave = async () => {
      try {
        if (this.localAudioTrack) {
          try { this.localAudioTrack.stop(); } catch (_) {}
          try { this.localAudioTrack.close(); } catch (_) {}
          this.localAudioTrack = null;
        }
        if (this.localVideoTrack) {
          try { this.localVideoTrack.stop(); } catch (_) {}
          try { this.localVideoTrack.close(); } catch (_) {}
          this.localVideoTrack = null;
        }
        if (this.client) {
          const oldClient = this.client;
          this.client = null;
          try { oldClient.removeAllListeners(); } catch (_) {}
          try { await oldClient.leave(); } catch (_) {}
        }
        this.remoteUsers = {};
        const localEl = this._findContainer("agora-local-video");
        if (localEl) localEl.innerHTML = "";
        const remoteEl = this._findContainer("agora-remote-video");
        if (remoteEl) remoteEl.innerHTML = "";
        this.containers = {};
      } catch (e) {
        console.warn("[AgoraWeb] Error leaving channel:", e);
      } finally {
        this._isLeaving = false;
        this._leavePromise = null;
      }
    };

    this._leavePromise = doLeave();
    return this._leavePromise;
  },

  muteLocalAudio: function(mute) {
    this._localMutedAudio = Boolean(mute);
    if (this.localAudioTrack) {
      this.localAudioTrack.setEnabled(!this._localMutedAudio);
    }
  },

  muteAllRemoteAudio: function(mute) {
    this._remoteMutedAudio = Boolean(mute);
    Object.values(this.remoteUsers).forEach((user) => {
      if (user && user.audioTrack) {
        try {
          user.audioTrack.setVolume(this._remoteMutedAudio ? 0 : 100);
        } catch(e) {}
      }
    });
  },

  muteLocalVideo: function(mute) {
    this._localMutedVideo = Boolean(mute);
    if (this.localVideoTrack) {
      this.localVideoTrack.setEnabled(!this._localMutedVideo);
      if (!this._localMutedVideo) {
        setTimeout(() => this._renderLocalVideo(35), 100);
      }
    }
  },

  switchCamera: async function() {
    if (!this.localVideoTrack) return;
    try {
      const cams = await AgoraRTC.getCameras();
      if (cams.length > 1) {
        const cur = this.localVideoTrack.getTrackLabel();
        const nextCam = cams.find(c => c.label !== cur) || cams[0];
        await this.localVideoTrack.setDevice(nextCam.deviceId);
      }
    } catch (e) {
      console.warn("[AgoraWeb] switchCamera error:", e);
    }
  },

  renewToken: async function(newToken) {
    if (!this.client || !newToken) return;
    try {
      await this.client.renewToken(String(newToken));
      console.log("[AgoraWeb] Token renewed successfully");
    } catch (e) {
      console.warn("[AgoraWeb] renewToken error:", e);
    }
  },

  trackUserPresence: function(uid) {
    if (!uid) return;
    window._lovecloud_uid = uid;
  }
};

// Global PWA visibility listener for accurate online/offline status
document.addEventListener("visibilitychange", function() {
  const uid = window._lovecloud_uid;
  if (!uid) return;
  const isOnline = document.visibilityState === "visible";
  try {
    if (window.firebase && window.firebase.firestore) {
      window.firebase.firestore().collection("datingUser").doc(String(uid)).set({
        isOnline: isOnline,
        lastActive: new Date()
      }, { merge: true });
    }
  } catch(e) {}
});

window.addEventListener("beforeunload", function() {
  const uid = window._lovecloud_uid;
  if (!uid) return;
  try {
    if (window.firebase && window.firebase.firestore) {
      window.firebase.firestore().collection("datingUser").doc(String(uid)).set({
        isOnline: false,
        lastActive: new Date()
      }, { merge: true });
    }
  } catch(e) {}
});
