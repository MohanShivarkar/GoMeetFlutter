import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dating/features/shell/widgets/web_connectivity_bridge.dart';
import 'package:flutter/material.dart';

/// Wraps [child] and overlays a slim dismissable banner at the top of the
/// screen whenever network connectivity is lost, plus a brief "Back online"
/// confirmation strip when connectivity returns.
class OfflineBanner extends StatefulWidget {
  final Widget child;

  /// Override the connectivity stream (for testing only).
  final Stream<ConnectivityResult>? connectivityStream;

  const OfflineBanner({
    super.key,
    required this.child,
    this.connectivityStream,
  });

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  bool _isOffline = false;
  bool _wasOffline = false;
  bool _showBackOnline = false;
  StreamSubscription<ConnectivityResult>? _subscription;
  StreamSubscription<bool>? _webOnlineSub;
  Timer? _backOnlineTimer;

  Stream<ConnectivityResult> get _effectiveStream =>
      widget.connectivityStream ?? Connectivity().onConnectivityChanged;

  @override
  void initState() {
    super.initState();
    _subscription = _effectiveStream.listen(_handleConnectivity);

    if (widget.connectivityStream == null) {
      if (!WebConnectivityBridge.isOnline) {
        _isOffline = true;
        _wasOffline = true;
      }
      _webOnlineSub = WebConnectivityBridge.onStatusChanged.listen((online) {
        if (!mounted) return;
        _applyOfflineState(!online);
      });
      Connectivity().checkConnectivity().then((result) {
        if (mounted) _handleConnectivity(result);
      });
    }
  }

  void _handleConnectivity(ConnectivityResult result) {
    _applyOfflineState(result == ConnectivityResult.none);
  }

  void _applyOfflineState(bool offline) {
    if (!mounted) return;
    if (offline) {
      _backOnlineTimer?.cancel();
      setState(() {
        _isOffline = true;
        _wasOffline = true;
        _showBackOnline = false;
      });
    } else {
      final recovered = _wasOffline;
      _wasOffline = false;
      setState(() {
        _isOffline = false;
        _showBackOnline = recovered;
      });
      if (recovered) {
        _backOnlineTimer?.cancel();
        _backOnlineTimer = Timer(const Duration(seconds: 2), () {
          if (mounted) {
            setState(() => _showBackOnline = false);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _webOnlineSub?.cancel();
    _backOnlineTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (_isOffline)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _OfflineBannerStrip(
              onDismiss: () => setState(() => _isOffline = false),
            ),
          )
        else if (_showBackOnline)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _BackOnlineBannerStrip(
              onDismiss: () {
                _backOnlineTimer?.cancel();
                setState(() => _showBackOnline = false);
              },
            ),
          ),
      ],
    );
  }
}

/// The visible offline banner strip — rose branded, slim, dismissable.
class _OfflineBannerStrip extends StatelessWidget {
  final VoidCallback onDismiss;

  const _OfflineBannerStrip({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        color: const Color(0xFFFF4458),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'You are offline — connect to continue.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onDismiss,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Brief green recovery banner shown when connection is restored.
class _BackOnlineBannerStrip extends StatelessWidget {
  final VoidCallback onDismiss;

  const _BackOnlineBannerStrip({required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        color: const Color(0xFF00A884),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: SafeArea(
          bottom: false,
          child: Row(
            children: [
              const Icon(
                Icons.wifi_rounded,
                color: Colors.white,
                size: 18,
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Back online',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onDismiss,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
