import 'dart:async';
import 'package:flutter/material.dart';
import 'package:joyn/core/services/toast_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sms_autofill/sms_autofill.dart';
import '../../../core/services/otp_autofill_service.dart';
import '../../../core/services/auth_analytics_resolver.dart';
import '../../../core/theme/joyn_colors.dart';
import '../../../core/theme/joyn_typography.dart';
import '../../../core/widgets/joyn_button.dart';
import '../../../core/widgets/joyn_otp_input.dart';
import '../providers/auth_provider.dart';

class OtpVerificationScreen extends ConsumerStatefulWidget {
  const OtpVerificationScreen({super.key, this.isSignUp = false});

  final bool isSignUp;

  @override
  ConsumerState<OtpVerificationScreen> createState() =>
      _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends ConsumerState<OtpVerificationScreen>
    with CodeAutoFill {
  String _enteredCode = '';
  bool _isVerifying = false;
  StreamSubscription<String>? _otpSub;

  @override
  void initState() {
    super.initState();
    _initAutoFill();
  }

  void _initAutoFill() {
    try {
      listenForCode();
    } catch (e) {
      debugPrint('SMS AutoFill listen error: $e');
    }

    _otpSub = OtpAutoFillService.instance.otpStream.listen(_handleAutoOtp);

    final pending = OtpAutoFillService.instance.consumePendingOtp();
    if (pending != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleAutoOtp(pending);
      });
    } else {
      OtpAutoFillService.instance.startListening();
    }
  }

  void _handleAutoOtp(String otp4) {
    if (!mounted || _isVerifying || otp4.length < 4) return;
    final clean = otp4.substring(0, 4);
    if (_enteredCode == clean) return;
    setState(() {
      _enteredCode = clean;
    });
    _verifyOtp(clean);
  }

  @override
  void codeUpdated() {
    if (code != null && code!.isNotEmpty) {
      final otp = OtpAutoFillService.extractOtp(code!);
      if (otp != null) {
        _handleAutoOtp(otp);
      }
    }
  }

  @override
  void dispose() {
    _otpSub?.cancel();
    try {
      cancel();
    } catch (_) {}
    OtpAutoFillService.instance.stopListening();
    super.dispose();
  }

  void _verifyOtp([String? explicitCode]) async {
    if (_isVerifying) return;
    final otpToVerify =
        (explicitCode != null && explicitCode.trim().length >= 4)
        ? explicitCode.trim().substring(0, 4)
        : _enteredCode.trim();

    if (otpToVerify.length < 4) {
      ToastService.show('Please enter the 4-digit OTP');
      return;
    }

    setState(() {
      _isVerifying = true;
      _enteredCode = otpToVerify;
    });

    final res = await ref
        .read(authProvider.notifier)
        .verifyOtpApi(otpToVerify, isSignUp: widget.isSignUp);

    if (mounted) {
      setState(() {
        _isVerifying = false;
      });
      if (res['success'] == true) {
        // Go to company selection and clear auth stack so back navigation cannot re-enter OTP
        context.go('/company-selection', extra: extractAuthUserId(res));
      } else {
        ToastService.show(res['message'] ?? 'OTP verification failed');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);

    final String countdownText = authState.resendCountdown < 10
        ? '00:0${authState.resendCountdown}'
        : '00:${authState.resendCountdown}';

    return Scaffold(
      backgroundColor: JoynColors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),

              // Heading
              Text(
                'Verify Number',
                style: JoynTypography.heading.copyWith(fontSize: 28),
              ),

              const SizedBox(height: 8),

              // Subtitle
              Text(
                'Enter the 4-digit code sent to\n${authState.phoneNumber}',
                style: JoynTypography.subtitle.copyWith(height: 1.4),
              ),

              const SizedBox(height: 36),

              // 4-digit OTP Box with Auto Read support
              JoynOtpInput(
                length: 4,
                value: _enteredCode,
                onChanged: (code) {
                  _enteredCode = code;
                  if (code.length == 4) {
                    _verifyOtp(code);
                  }
                },
                onCompleted: (code) {
                  _enteredCode = code;
                  _verifyOtp(code);
                },
              ),

              const SizedBox(height: 32),

              // Resend Timer
              Center(
                child: authState.isTimerRunning
                    ? Text(
                        'Resend OTP in $countdownText',
                        style: JoynTypography.caption.copyWith(
                          fontSize: 14,
                          color: JoynColors.secondaryText,
                        ),
                      )
                    : TextButton(
                        onPressed: () async {
                          ref.read(authProvider.notifier).startOtpTimer();
                          await ref
                              .read(authProvider.notifier)
                              .sendOtpApi(authState.phoneNumber);
                        },
                        child: Text(
                          'Resend OTP',
                          style: JoynTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.w600,
                            color: JoynColors.primary,
                          ),
                        ),
                      ),
              ),

              const Spacer(),

              // Verify & Continue Button
              Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: JoynButton(
                  text: _isVerifying ? 'Verifying...' : 'Verify & Continue',
                  variant: JoynButtonVariant.filled,
                  isLoading: _isVerifying,
                  onPressed: () {
                    // Accept any entered OTP (or default mock verification)
                    if (_enteredCode.isEmpty) {}
                    _verifyOtp();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
