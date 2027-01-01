import 'dart:convert';

import 'package:dating/core/api.dart';
import 'package:dating/core/app_toast.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Account Security screen for managing RFC 6238 Authenticator-App 2FA (TOTP).
///
/// Works with Google Authenticator, Authy, 1Password, or Microsoft Authenticator
/// at zero SMS cost. Backward-compatible opt-in flow so existing accounts are
/// never locked out.
class TwoFactorAuthScreen extends StatefulWidget {
  static const String routeName = '/twoFactorAuth';

  const TwoFactorAuthScreen({super.key});

  @override
  State<TwoFactorAuthScreen> createState() => _TwoFactorAuthScreenState();
}

class _TwoFactorAuthScreenState extends State<TwoFactorAuthScreen> {
  final Api _api = Api();
  final TextEditingController _confirmCodeCtrl = TextEditingController();
  final TextEditingController _disablePasswordCtrl = TextEditingController();
  final TextEditingController _disableCodeCtrl = TextEditingController();

  bool _loading = true;
  bool _submitting = false;
  bool _enabled = false;
  int _recoveryCodesRemaining = 0;

  // Pending enrollment state
  String? _manualSecret;
  String? _otpauthUri;
  List<String> _freshRecoveryCodes = const [];

  String? _inlineError;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _confirmCodeCtrl.dispose();
    _disablePasswordCtrl.dispose();
    _disableCodeCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> _decodeMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return const {};
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _inlineError = null;
    });
    try {
      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.mfaSetupApi}',
        data: {'action': 'status'},
      );
      final data = _decodeMap(res.data);
      if (!mounted) return;
      if (data['Result']?.toString() == 'true') {
        setState(() {
          _enabled = data['mfa_enabled'] == true;
          _recoveryCodesRemaining =
              int.tryParse(data['recovery_codes_remaining']?.toString() ?? '0') ?? 0;
        });
      } else {
        setState(() {
          _inlineError = data['ResponseMsg']?.toString() ??
              'Unable to load two-factor authentication status.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError =
            'Two-factor authentication service is currently unavailable. Please try again later.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _startEnrollment() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _inlineError = null;
      _freshRecoveryCodes = const [];
    });
    try {
      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.mfaSetupApi}',
        data: {'action': 'begin'},
      );
      final data = _decodeMap(res.data);
      if (!mounted) return;
      if (data['Result']?.toString() == 'true') {
        setState(() {
          _manualSecret = data['manual_secret']?.toString();
          _otpauthUri = data['otpauth_uri']?.toString();
          _confirmCodeCtrl.clear();
        });
      } else {
        setState(() {
          _inlineError =
              data['ResponseMsg']?.toString() ?? 'Unable to start 2FA setup.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError = 'Network error starting 2FA setup. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmEnrollment() async {
    if (_submitting) return;
    final code = _confirmCodeCtrl.text.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _inlineError = 'Please enter the 6-digit code from your authenticator app.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.mfaSetupApi}',
        data: {'action': 'confirm', 'code': code},
      );
      final data = _decodeMap(res.data);
      if (!mounted) return;
      if (data['Result']?.toString() == 'true') {
        final rawCodes = data['recovery_codes'];
        final codes = rawCodes is List
            ? rawCodes.map((e) => e.toString()).toList()
            : <String>[];
        setState(() {
          _enabled = true;
          _manualSecret = null;
          _otpauthUri = null;
          _freshRecoveryCodes = codes;
          _recoveryCodesRemaining = codes.length;
          _confirmCodeCtrl.clear();
        });
        AppToast.success(context, 'Two-factor authentication enabled!');
      } else {
        setState(() {
          _inlineError = data['ResponseMsg']?.toString() ??
              'Invalid verification code. Please check your app clock and try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError = 'Unable to confirm 2FA code right now. Please retry.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _disableTwoFactor() async {
    if (_submitting) return;
    final password = _disablePasswordCtrl.text;
    final code = _disableCodeCtrl.text.trim();
    if (password.isEmpty) {
      setState(() {
        _inlineError = 'Enter your current account password to disable 2FA.';
      });
      return;
    }
    if (code.length < 6) {
      setState(() {
        _inlineError =
            'Enter a 6-digit authenticator code or an 8-character recovery code.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _inlineError = null;
    });
    try {
      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.mfaDisableApi}',
        data: {'password': password, 'code': code},
      );
      final data = _decodeMap(res.data);
      if (!mounted) return;
      if (data['Result']?.toString() == 'true') {
        setState(() {
          _enabled = false;
          _recoveryCodesRemaining = 0;
          _freshRecoveryCodes = const [];
          _disablePasswordCtrl.clear();
          _disableCodeCtrl.clear();
        });
        AppToast.info(context, 'Two-factor authentication has been disabled.');
      } else {
        setState(() {
          _inlineError = data['ResponseMsg']?.toString() ??
              'Could not disable 2FA. Verify your password and code.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inlineError = 'Network error disabling 2FA. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AppToast.success(context, '$label copied to clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.dividerTheme.color ?? theme.dividerColor;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        backgroundColor: theme.scaffoldBackgroundColor,
        leading: const BackButtons(),
        title: Text(
          'Two-Factor Auth (2FA)',
          style: theme.textTheme.headlineSmall,
        ),
      ),
      body: SafeArea(
        child: _loading
            ? Center(
                child: CircularProgressIndicator(color: AppColors.appColor),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildStatusCard(theme, borderColor),
                    if (_inlineError != null && _inlineError!.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.withOpacity(0.4)),
                        ),
                        child: Text(
                          _inlineError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    if (_freshRecoveryCodes.isNotEmpty)
                      _buildRecoveryCodesCard(theme, borderColor),
                    if (!_enabled && _manualSecret == null)
                      _buildEnableIntro(theme),
                    if (!_enabled && _manualSecret != null)
                      _buildEnrollmentStep(theme, borderColor),
                    if (_enabled)
                      _buildDisableSection(theme, borderColor),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildStatusCard(ThemeData theme, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: (_enabled ? Colors.green : AppColors.appColor)
                  .withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _enabled
                  ? Icons.verified_user_rounded
                  : Icons.shield_outlined,
              color: _enabled ? Colors.green : AppColors.appColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _enabled ? '2FA is Active' : '2FA is Not Enabled',
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  _enabled
                      ? 'Authenticator app protection enabled ($_recoveryCodesRemaining recovery codes remaining).'
                      : 'Protect your LoveCloud account with an authenticator app even if your password is exposed.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnableIntro(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'How it works',
          style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          '1. Install Google Authenticator, Authy, or Microsoft Authenticator.\n'
          '2. Add the generated setup key to your authenticator app.\n'
          '3. Confirm with a 6-digit code and save your 8 one-time recovery codes.',
          style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.appColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _submitting ? null : _startEnrollment,
            child: Text(
              _submitting ? 'Preparing Setup...' : 'Set Up Authenticator App',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEnrollmentStep(ThemeData theme, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step 1: Add Setup Key',
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'Open your authenticator app, choose "Enter a setup key" (Time-based / TOTP), and paste this secret key:',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: theme.scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    _manualSecret ?? '',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy setup key',
                  icon: Icon(Icons.copy_rounded, color: AppColors.appColor),
                  onPressed: () => _copyText(_manualSecret ?? '', 'Setup key'),
                ),
              ],
            ),
          ),
          if (_otpauthUri != null && _otpauthUri!.isNotEmpty) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => _copyText(_otpauthUri!, 'Authenticator URI'),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Copy otpauth:// link'),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Step 2: Enter 6-Digit Verification Code *',
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirmCodeCtrl,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              hintText: '123456',
              counterText: '',
              filled: true,
              fillColor: theme.scaffoldBackgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.appColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _submitting ? null : _confirmEnrollment,
              child: Text(
                _submitting ? 'Verifying...' : 'Verify & Enable 2FA',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecoveryCodesCard(ThemeData theme, Color borderColor) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.withOpacity(0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.key_rounded, color: Colors.amber, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Save Your Recovery Codes (Shown Once)',
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Store these 8 single-use codes in a safe place. You can use any code if you lose access to your authenticator app.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _freshRecoveryCodes
                .map(
                  (code) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderColor),
                    ),
                    child: SelectableText(
                      code,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _copyText(
              _freshRecoveryCodes.join('\n'),
              'Recovery codes',
            ),
            icon: const Icon(Icons.copy_all_rounded, size: 18),
            label: const Text('Copy All Recovery Codes'),
          ),
        ],
      ),
    );
  }

  Widget _buildDisableSection(ThemeData theme, Color borderColor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Disable Two-Factor Authentication',
            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'To turn off 2FA, confirm your account password and a current 6-digit authenticator code (or recovery code).',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _disablePasswordCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Account Password *',
              filled: true,
              fillColor: theme.scaffoldBackgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _disableCodeCtrl,
            decoration: InputDecoration(
              labelText: '6-Digit Code or Recovery Code *',
              filled: true,
              fillColor: theme.scaffoldBackgroundColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _submitting ? null : _disableTwoFactor,
              child: Text(
                _submitting ? 'Disabling...' : 'Disable 2FA',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
