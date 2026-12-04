/**
 * LoveCloud Chat Media Web Bridge
 * Provides browser file picking, MediaRecorder voice recording, HTML5 Audio
 * playback with progress/seek, and CORS-safe file downloads.
 */
(function () {
  if (window.loveCloudChatMedia) return;

  let mediaRecorder = null;
  let recordingStream = null;
  let recordingChunks = [];
  let recordingStartedAt = 0;
  let recordingMimeType = 'audio/webm';

  let activeAudio = null;
  let activeAudioId = null;

  function arrayBufferToBase64(buffer) {
    const bytes = new Uint8Array(buffer);
    let binary = '';
    const chunkSize = 0x8000;
    for (let i = 0; i < bytes.length; i += chunkSize) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunkSize));
    }
    return btoa(binary);
  }

  function pickFile(accept, onResult, onError) {
    try {
      const input = document.createElement('input');
      input.type = 'file';
      input.accept = accept || '*/*';
      input.style.display = 'none';
      document.body.appendChild(input);

      let settled = false;
      let focusTimer = null;
      const onWindowFocus = () => {
        if (focusTimer) clearTimeout(focusTimer);
        focusTimer = setTimeout(() => {
          if (!settled && (!input.files || input.files.length === 0)) {
            settled = true;
            cleanup();
            onResult(null);
          }
        }, 500);
      };
      const cleanup = () => {
        if (focusTimer) {
          clearTimeout(focusTimer);
          focusTimer = null;
        }
        window.removeEventListener('focus', onWindowFocus);
        if (input.parentNode) input.parentNode.removeChild(input);
      };

      input.onchange = () => {
        if (settled) return;
        settled = true;
        const file = input.files && input.files[0];
        cleanup();
        if (!file) {
          onResult(null);
          return;
        }
        const reader = new FileReader();
        reader.onload = () => {
          try {
            const base64 = arrayBufferToBase64(reader.result);
            onResult(JSON.stringify({
              name: file.name || 'attachment',
              mimeType: file.type || 'application/octet-stream',
              size: file.size || 0,
              base64: base64
            }));
          } catch (err) {
            onError(String(err));
          }
        };
        reader.onerror = () => onError('Unable to read the selected file.');
        reader.readAsArrayBuffer(file);
      };

      input.oncancel = () => {
        if (settled) return;
        settled = true;
        cleanup();
        onResult(null);
      };

      window.addEventListener('focus', onWindowFocus, { once: true });
      input.click();
    } catch (err) {
      onError(String(err));
    }
  }

  function chooseRecorderMimeType() {
    if (typeof MediaRecorder === 'undefined' || !MediaRecorder.isTypeSupported) {
      return 'audio/webm';
    }
    const candidates = [
      'audio/webm;codecs=opus',
      'audio/webm',
      'audio/mp4;codecs=mp4a.40.2',
      'audio/mp4',
      'audio/ogg;codecs=opus',
      'audio/ogg'
    ];
    for (const mime of candidates) {
      if (MediaRecorder.isTypeSupported(mime)) return mime;
    }
    return 'audio/webm';
  }

  function extensionForAudioMime(mime) {
    const lower = (mime || '').toLowerCase();
    if (lower.includes('ogg')) return 'ogg';
    if (lower.includes('mp4') || lower.includes('m4a')) return 'm4a';
    if (lower.includes('wav')) return 'wav';
    if (lower.includes('mpeg') || lower.includes('mp3')) return 'mp3';
    return 'webm';
  }

  function releaseRecorder() {
    try {
      if (recordingStream) {
        recordingStream.getTracks().forEach((t) => t.stop());
      }
    } catch (_) {}
    recordingStream = null;
    mediaRecorder = null;
    recordingChunks = [];
  }

  function startRecording(onStarted, onError) {
    try {
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
        onError('Microphone recording is not supported in this browser.');
        return;
      }
      if (typeof MediaRecorder === 'undefined') {
        onError('Voice recording is not supported in this browser.');
        return;
      }
      releaseRecorder();
      navigator.mediaDevices.getUserMedia({ audio: true }).then((stream) => {
        recordingStream = stream;
        recordingChunks = [];
        recordingMimeType = chooseRecorderMimeType();
        try {
          mediaRecorder = new MediaRecorder(stream, { mimeType: recordingMimeType });
        } catch (_) {
          mediaRecorder = new MediaRecorder(stream);
          recordingMimeType = mediaRecorder.mimeType || 'audio/webm';
        }
        mediaRecorder.ondataavailable = (ev) => {
          if (ev.data && ev.data.size > 0) {
            recordingChunks.push(ev.data);
          }
        };
        recordingStartedAt = Date.now();
        mediaRecorder.start(200);
        onStarted();
      }).catch((err) => {
        releaseRecorder();
        const msg = err && err.name === 'NotAllowedError'
          ? 'Microphone permission was denied. Please allow microphone access in your browser.'
          : 'Unable to access microphone: ' + (err && err.message ? err.message : String(err));
        onError(msg);
      });
    } catch (err) {
      releaseRecorder();
      onError(String(err));
    }
  }

  function stopRecording(onResult, onError) {
    if (!mediaRecorder) {
      onError('No active voice recording.');
      return;
    }
    const recorder = mediaRecorder;
    const durationMs = Math.max(500, Date.now() - recordingStartedAt);

    recorder.onstop = () => {
      try {
        const effectiveMime = ((recorder.mimeType || recordingMimeType || 'audio/webm').split(';')[0] || 'audio/webm').trim();
        const ext = extensionForAudioMime(effectiveMime);
        const blob = new Blob(recordingChunks, { type: effectiveMime });
        releaseRecorder();
        if (!blob || blob.size === 0) {
          onError('Voice recording was empty.');
          return;
        }
        const reader = new FileReader();
        reader.onload = () => {
          try {
            const base64 = arrayBufferToBase64(reader.result);
            onResult(JSON.stringify({
              name: 'voice_' + Date.now() + '.' + ext,
              mimeType: effectiveMime,
              size: blob.size,
              durationMs: durationMs,
              base64: base64
            }));
          } catch (e) {
            onError(String(e));
          }
        };
        reader.onerror = () => onError('Unable to read recorded audio.');
        reader.readAsArrayBuffer(blob);
      } catch (e) {
        releaseRecorder();
        onError(String(e));
      }
    };

    try {
      if (recorder.state !== 'inactive') {
        recorder.stop();
      } else {
        releaseRecorder();
        onError('Recording already stopped.');
      }
    } catch (err) {
      releaseRecorder();
      onError(String(err));
    }
  }

  function cancelRecording() {
    try {
      if (mediaRecorder && mediaRecorder.state !== 'inactive') {
        mediaRecorder.onstop = null;
        mediaRecorder.stop();
      }
    } catch (_) {}
    releaseRecorder();
  }

  function stopAllAudio() {
    if (activeAudio) {
      try {
        activeAudio.pause();
        activeAudio.src = '';
      } catch (_) {}
    }
    activeAudio = null;
    activeAudioId = null;
  }

  function playAudio(id, url, onProgress, onEnded, onError) {
    try {
      if (activeAudio && activeAudioId === id) {
        if (activeAudio.paused) {
          activeAudio.play().catch((err) => onError(String(err)));
        } else {
          activeAudio.pause();
        }
        return;
      }
      stopAllAudio();
      const audio = new Audio(url);
      audio.crossOrigin = 'anonymous';
      audio.preload = 'auto';
      audio.setAttribute('playsinline', '');
      activeAudio = audio;
      activeAudioId = id;

      audio.onloadedmetadata = () => {
        const dur = Number.isFinite(audio.duration) && audio.duration > 0 ? audio.duration : 0;
        if (dur > 0) {
          onProgress(0, Math.round(dur * 1000));
        }
      };

      audio.ontimeupdate = () => {
        const dur = Number.isFinite(audio.duration) && audio.duration > 0 ? audio.duration : 0;
        const pos = Number.isFinite(audio.currentTime) ? audio.currentTime : 0;
        onProgress(Math.round(pos * 1000), Math.round(dur * 1000));
      };
      audio.onended = () => {
        if (activeAudioId === id) {
          activeAudio = null;
          activeAudioId = null;
        }
        onEnded();
      };
      audio.onerror = () => {
        if (activeAudioId === id) {
          activeAudio = null;
          activeAudioId = null;
        }
        onError('Unable to play voice message.');
      };
      audio.play().catch((err) => {
        onError('Audio playback blocked or failed: ' + (err && err.message ? err.message : String(err)));
      });
    } catch (err) {
      onError(String(err));
    }
  }

  function pauseAudio(id) {
    if (activeAudio && activeAudioId === id) {
      try {
        activeAudio.pause();
      } catch (_) {}
    }
  }

  function seekAudio(id, ratio) {
    if (activeAudio && activeAudioId === id && Number.isFinite(activeAudio.duration) && activeAudio.duration > 0) {
      const clamped = Math.max(0, Math.min(1, Number(ratio) || 0));
      activeAudio.currentTime = activeAudio.duration * clamped;
    }
  }

  function downloadFile(url, fileName) {
    try {
      let targetUrl = String(url || '');
      if (targetUrl.includes('chat_media_file.php') && !targetUrl.includes('download=')) {
        targetUrl += (targetUrl.includes('?') ? '&' : '?') + 'download=1';
      }
      const a = document.createElement('a');
      a.href = targetUrl;
      if (fileName) a.download = fileName;
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
    } catch (_) {
      window.open(url, '_blank');
    }
  }

  window.loveCloudChatMedia = {
    pickFile,
    startRecording,
    stopRecording,
    cancelRecording,
    playAudio,
    pauseAudio,
    seekAudio,
    stopAllAudio,
    downloadFile
  };
})();
