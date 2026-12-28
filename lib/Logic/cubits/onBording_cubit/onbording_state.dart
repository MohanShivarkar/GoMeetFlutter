class OnbordingState {}

class InitState extends OnbordingState {}

class LoadingState extends OnbordingState {}

class CompletSteps extends OnbordingState {

}

class otpComplete extends OnbordingState {}

class MfaRequiredState extends OnbordingState {
  final String challengeId;
  final int expiresInSeconds;
  final String message;

  MfaRequiredState({
    required this.challengeId,
    this.expiresInSeconds = 300,
    this.message = 'Enter the 6-digit code from your authenticator app.',
  });
}

class ErrorState extends OnbordingState {
  String error;
  ErrorState(this.error);
}
