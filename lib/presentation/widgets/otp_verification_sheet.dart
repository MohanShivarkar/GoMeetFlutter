import 'dart:async';

import 'package:dating/core/otp_service.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/language/localization/app_localization.dart';
import 'package:flutter/material.dart';
import 'package:otp_text_field/otp_field.dart';
import 'package:otp_text_field/otp_field_style.dart';
import 'package:otp_text_field/style.dart';

/// Opens a unified, provider-agnostic 6-digit OTP verification sheet
/// (supports Firebase Phone Auth, MSG91, and Twilio with Resend countdown).
///
/// Returns the server-issued single-use `otp_token` on success, or `null` if cancelled.
Future<String?> showOtpVerificationSheet({
  required BuildContext context,
  required String mobile,
  required String ccode,
  required OtpPurpose purpose,
  required OtpSendResult initialSendResult,
  OtpService? otpService,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (sheetContext) => _OtpVerificationSheetBody(
      mobile: mobile,
      ccode: ccode,
      purpose: purpose,
      initialSendResult: initialSendResult,
      otpService: otpService ?? OtpService(),
    ),
  );
}

class _OtpVerificationSheetBody extends StatefulWidget {
  final String mobile;
  final String ccode;
  final OtpPurpose purpose;
  final OtpSendResult initialSendResult;
  final OtpService otpService;

  const _OtpVerificationSheetBody({
    required this.mobile,
    required this.ccode,
    required this.purpose,
    required this.initialSendResult,
    required this.otpService,
  });

  @override
  State<_OtpVerificationSheetBody> createState() =>
      _OtpVerificationSheetBodyState();
}

class _OtpVerificationSheetBodyState extends State<_OtpVerificationSheetBody> {
  late OtpSendResult _currentSendResult;
  final OtpFieldController _otpController = OtpFieldController();
  String _otpCode = '';
  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorText;
  String? _statusText;
  int _resendSeconds = 30;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _currentSendResult = widget.initialSendResult;
    _startCooldown(
      widget.initialSendResult.cooldownSeconds > 0
          ? widget.initialSendResult.cooldownSeconds
          : 30,
    );
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() {
      _resendSeconds = seconds;
    });
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        timer.cancel();
        setState(() {
          _resendSeconds = 0;
        });
      } else {
        setState(() {
          _resendSeconds -= 1;
        });
      }
    });
  }

  Future<void> _handleVerify() async {
    if (_isVerifying) return;
    final cleaned = _otpCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.length != 6) {
      setState(() {
        _errorText = 'Please enter the 6-digit OTP code.';
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorText = null;
      _statusText = null;
    });

    final result = await widget.otpService.verifyOtp(
      mobile: widget.mobile,
      ccode: widget.ccode,
      purpose: widget.purpose,
      smsCode: cleaned,
      sendResult: _currentSendResult,
    );

    if (!mounted) return;
    if (result.success) {
      Navigator.of(context).pop(result.otpToken);
    } else {
      setState(() {
        _isVerifying = false;
        _errorText = result.message;
      });
    }
  }

  Future<void> _handleResend() async {
    if (_isResending || _resendSeconds > 0) return;
    setState(() {
      _isResending = true;
      _errorText = null;
      _statusText = null;
    });

    final res = await widget.otpService.sendOtp(
      mobile: widget.mobile,
      ccode: widget.ccode,
      purpose: widget.purpose,
    );

    if (!mounted) return;
    setState(() {
      _isResending = false;
    });

    if (res.success) {
      _currentSendResult = res;
      _otpCode = '';
      try {
        _otpController.clear();
      } catch (_) {}
      setState(() {
        _statusText = 'A new OTP has been sent.';
      });
      _startCooldown(res.cooldownSeconds > 0 ? res.cooldownSeconds : 30);
    } else {
      setState(() {
        _errorText = res.message;
      });
      if (res.retryAfterSeconds > 0) {
        _startCooldown(res.retryAfterSeconds);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dividerColor =
        Theme.of(context).dividerTheme.color ?? Theme.of(context).dividerColor;
    final displayPhone =
        OtpService.formatDisplayPhone(widget.mobile, widget.ccode);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppLocalizations.of(context)?.translate("Awesome") ??
                        "Verify OTP",
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _isVerifying
                        ? null
                        : () => Navigator.of(context).pop(null),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: AppLocalizations.of(context)
                              ?.translate("We have sent the OTP to") ??
                          "We have sent the OTP to",
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    TextSpan(
                      text: " $displayPhone",
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              OTPTextField(
                controller: _otpController,
                length: 6,
                width: MediaQuery.of(context).size.width,
                fieldWidth: 42,
                keyboardType: TextInputType.number,
                outlineBorderRadius: 8,
                style: Theme.of(context).textTheme.headlineSmall ??
                    const TextStyle(fontSize: 20),
                textFieldAlignment: MainAxisAlignment.spaceAround,
                fieldStyle: FieldStyle.box,
                otpFieldStyle: OtpFieldStyle(
                  borderColor: dividerColor,
                  errorBorderColor: Colors.redAccent,
                  focusBorderColor: AppColors.appColor,
                  enabledBorderColor: dividerColor,
                  disabledBorderColor: dividerColor,
                  backgroundColor: Theme.of(context).cardColor,
                ),
                onChanged: (value) {
                  setState(() {
                    _otpCode = value;
                    if (_errorText != null) _errorText = null;
                  });
                },
                onCompleted: (value) {
                  _otpCode = value;
                },
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 13,
                  ),
                ),
              ],
              if (_statusText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusText!,
                  style: const TextStyle(
                    color: Colors.green,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: (_resendSeconds > 0 || _isResending)
                        ? null
                        : _handleResend,
                    child: Text(
                      _isResending
                          ? 'Sending...'
                          : _resendSeconds > 0
                              ? 'Resend OTP in ${_resendSeconds}s'
                              : 'Resend OTP',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.appColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _isVerifying ? null : _handleVerify,
                  child: Text(
                    _isVerifying
                        ? 'Verifying...'
                        : (AppLocalizations.of(context)?.translate("Continue") ??
                            "Continue"),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
