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
  _isLeaving: false,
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

  // --- Agora Container Registration & Shadow DOM Traversal ---
  onContainerCreated: function(id, el) {
    this.containers[id] = el;
    if (id === 'agora-local-video' && this.localVideoTrack) {
      this._renderLocalVideo();
    }
    if (id === 'agora-remote-video') {
      const uids = Object.keys(this.remoteUsers);
      if (uids.length > 0) {
        const lastUser = this.remoteUsers[uids[uids.length - 1]];
        this._renderRemoteVideo(lastUser);
      }
    }
  },

  _findContainer: function(id) {
    if (this.containers[id] && (this.containers[id].isConnected || document.contains(this.containers[id]))) {
      return this.containers[id];
    }
    if (this.containers[id]) return this.containers[id];

    let el = document.getElementById(id);
    if (el) return el;

    const flt = document.querySelector('flt-glass-pane');
    if (flt && flt.shadowRoot) {
      const found = flt.shadowRoot.getElementById ? flt.shadowRoot.getElementById(id) : flt.shadowRoot.querySelector('#' + id);
      if (found) return found;
    }

    function findInTree(root) {
      if (!root) return null;
      if (root.getElementById) {
        const found = root.getElementById(id);
        if (found) return found;
      }
      if (root.querySelector) {
        const found = root.querySelector('#' + id);
        if (found) return found;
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
    return findInTree(document.body) || null;
  },

  // --- Client Lifecycle ---
  initClient: function(appId) {
    const run = async () => {
      if (!window.AgoraRTC) {
        this._emitError("SDK_MISSING", "Calling SDK failed to load. Please refresh and try again.");
        return false;
      }
      if (this.client) {
        try { await this.leaveChannel(); } catch(e) {}
      }
      this.appId = appId;
      this.client = AgoraRTC.createClient({ mode: "rtc", codec: "vp8" });
      this._setupListeners();

      // Always assign autoplay-unlock handler (property starts undefined until set)
      AgoraRTC.onAudioAutoplayFailed = () => {
        console.warn("[AgoraWeb] Audio autoplay blocked. Waiting for user interaction to resume...");
        const unlock = () => {
          try { AgoraRTC.resumeAudio(); } catch(e) {}
          window.removeEventListener("click", unlock);
          window.removeEventListener("touchstart", unlock);
        };
        window.addEventListener("click", unlock, { once: true });
        window.addEventListener("touchstart", unlock, { once: true });
      };

      console.log("[AgoraWeb] Client initialized with appId:", appId);
      return true;
    };
    this._initPromise = run();
    return this._initPromise;
  },

  _setupListeners: function() {
    if (!this.client) return;

    this.client.on("connection-state-change", (curState, prevState, reason) => {
      console.log("[AgoraWeb] Connection state:", prevState, "->", curState, reason || "");
      if (this.onConnectionStateCallback) {
        try { this.onConnectionStateCallback(String(curState), String(reason || "")); } catch(e) {}
      }
    });

    this.client.on("user-published", async (user, mediaType) => {
      console.log("[AgoraWeb] Remote user published:", user.uid, "mediaType:", mediaType);
      try {
        await this.client.subscribe(user, mediaType);
        this.remoteUsers[user.uid] = user;

        if (mediaType === "audio" && user.audioTrack) {
          user.audioTrack.play();
        }
        if (mediaType === "video") {
          this._renderRemoteVideo(user);
        }

        if (this.onUserJoinedCallback) {
          this.onUserJoinedCallback(user.uid);
        }
      } catch (err) {
        console.error("[AgoraWeb] Error subscribing to remote user:", err);
      }
    });

    this.client.on("user-unpublished", (user, mediaType) => {
      console.log("[AgoraWeb] Remote user unpublished:", user.uid, mediaType);
      if (mediaType === "video") {
        const el = this._findContainer("agora-remote-video");
        if (el) el.innerHTML = "";
      }
    });

    this.client.on("token-privilege-will-expire", () => {
      console.log("[AgoraWeb] Token privilege will expire");
      if (this.onTokenPrivilegeWillExpireCallback) {
        try { this.onTokenPrivilegeWillExpireCallback(this.channel || ""); } catch(e) {}
      }
    });

    this.client.on("user-left", (user, reason) => {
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

  joinChannel: async function(appId, channel, token, uid, isVideo) {
    this.channel = channel;
    // Wait for any in-flight initClient to finish before joining (prevents leave/join race)
    if (this._initPromise) {
      await this._initPromise;
    }
    if (!this.client) {
      const ok = await this.initClient(appId);
      if (!ok) return false;
    }
    try {
      console.log("[AgoraWeb] Joining channel:", channel, "uid:", uid, "isVideo:", isVideo);
      const joinedUid = await this.client.join(
        appId,
        channel,
        (token && token !== appId) ? token : null,
        uid ? parseInt(uid, 10) : null
      );
      console.log("[AgoraWeb] Joined channel successfully with uid:", joinedUid);

      const tracksToPublish = [];
      let micError = null;
      let camError = null;

      // 1. Microphone track (Audio)
      try {
        this.localAudioTrack = await AgoraRTC.createMicrophoneAudioTrack({
          AEC: true,
          ANS: true,
          AGC: true
        });
        tracksToPublish.push(this.localAudioTrack);
      } catch (err) {
        micError = err;
        const code = (err && (err.code || err.name)) || "MIC_ERROR";
        this._emitError(code, "Microphone permission denied or no microphone found.");
      }

      // 2. Camera track (Video)
      if (isVideo) {
        try {
          this.localVideoTrack = await AgoraRTC.createCameraVideoTrack({
            encoderConfig: "720p_1",
            facingMode: "user"
          });
          tracksToPublish.push(this.localVideoTrack);
          setTimeout(() => this._renderLocalVideo(), 300);
        } catch (err) {
          camError = err;
          const code = (err && (err.code || err.name)) || "CAMERA_ERROR";
          this._emitError(code, "Camera permission denied or no camera found.");
        }
      }

      if (tracksToPublish.length > 0) {
        await this.client.publish(tracksToPublish);
      } else if (micError && (!isVideo || camError)) {
        this._emitError("PERMISSION_DENIED", "Please allow microphone/camera permissions in your browser to call.");
      }

      if (this.onJoinSuccessCallback) {
        this.onJoinSuccessCallback(joinedUid);
      }
      return true;
    } catch (e) {
      this._emitError((e && e.code) || "JOIN_FAILED", (e && e.message) || "Unable to connect to call.");
      return false;
    }
  },

  _renderLocalVideo: function(retries = 20) {
    if (!this.localVideoTrack) return;
    const el = this._findContainer("agora-local-video");
    if (el) {
      el.innerHTML = "";
      el.style.width = "100%";
      el.style.height = "100%";
      el.style.position = "relative";
      this.localVideoTrack.play(el, { fit: "cover" });
    } else if (retries > 0) {
      setTimeout(() => this._renderLocalVideo(retries - 1), 200);
    }
  },

  _renderRemoteVideo: function(user, retries = 20) {
    if (!user || !user.videoTrack) return;
    const el = this._findContainer("agora-remote-video");
    if (el) {
      el.innerHTML = "";
      el.style.width = "100%";
      el.style.height = "100%";
      el.style.position = "absolute";
      el.style.top = "0";
      el.style.left = "0";
      user.videoTrack.play(el, { fit: "cover" });
    } else if (retries > 0) {
      setTimeout(() => this._renderRemoteVideo(user, retries - 1), 200);
    }
  },

  leaveChannel: async function() {
    if (this._isLeaving) return;
    this._isLeaving = true;
    this.stopRingtone();
    try {
      if (this.localAudioTrack) {
        this.localAudioTrack.stop();
        this.localAudioTrack.close();
        this.localAudioTrack = null;
      }
      if (this.localVideoTrack) {
        this.localVideoTrack.stop();
        this.localVideoTrack.close();
        this.localVideoTrack = null;
      }
      if (this.client) {
        try { await this.client.leave(); } catch (e) {}
        this.client.removeAllListeners();
        this.client = null;
      }
      this.remoteUsers = {};
      const localEl = this._findContainer("agora-local-video");
      if (localEl) localEl.innerHTML = "";
      const remoteEl = this._findContainer("agora-remote-video");
      if (remoteEl) remoteEl.innerHTML = "";
    } catch (e) {
      console.warn("[AgoraWeb] Error leaving channel:", e);
    } finally {
      this._isLeaving = false;
    }
  },

  muteLocalAudio: function(mute) {
    if (this.localAudioTrack) {
      this.localAudioTrack.setEnabled(!mute);
    }
  },

  muteAllRemoteAudio: function(mute) {
    Object.values(this.remoteUsers).forEach((user) => {
      if (user && user.audioTrack) {
        try {
          user.audioTrack.setVolume(mute ? 0 : 100);
        } catch(e) {}
      }
    });
  },

  muteLocalVideo: function(mute) {
    if (this.localVideoTrack) {
      this.localVideoTrack.setEnabled(!mute);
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
