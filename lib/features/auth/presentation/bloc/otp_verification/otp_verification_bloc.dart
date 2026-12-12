import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:maa_design_stitch_viewer/app/core/helpers/connectivity_helper.dart';
import 'package:maa_design_stitch_viewer/features/auth/domain/domain.dart';

part 'otp_verification_event.dart';
part 'otp_verification_state.dart';

class OtpVerificationBloc
    extends Bloc<OtpVerificationEvent, OtpVerificationState> {
  OtpVerificationBloc({required this.repository})
      : super(
          const OtpVerificationInitial(
            otp: '',
            timerSeconds: 30,
            canResend: false,
          ),
        ) {
    on<OtpInputChanged>(_onInputChanged);
    on<OtpSubmitted>(_onSubmitted);
    on<OtpResendRequested>(_onResendRequested);
    on<OtpTimerTicked>(_onTimerTicked);

    _startTimer();
  }

  final AuthRepository repository;
  Timer? _timer;
  static const int _initialTimerSeconds = 30;

  /// Source of truth for the countdown. Ticks that arrive while verifying are
  /// not emitted, so states can carry a stale value; read this instead.
  int _secondsRemaining = _initialTimerSeconds;

  void _startTimer() {
    _timer?.cancel();
    _secondsRemaining = _initialTimerSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) _secondsRemaining--;
      if (_secondsRemaining <= 0) timer.cancel();
      if (!isClosed) add(OtpTimerTicked(_secondsRemaining));
    });
  }

  void _onTimerTicked(
    OtpTimerTicked event,
    Emitter<OtpVerificationState> emit,
  ) {
    if (state is OtpVerifying || state is OtpVerificationSuccess) return;

    final seconds = event.secondsRemaining;
    final canResend = seconds <= 0;

    emit(
      OtpVerificationInitial(
        otp: state.otp,
        timerSeconds: seconds > 0 ? seconds : 0,
        canResend: canResend,
        errorMessage: state.errorMessage,
      ),
    );
  }

  void _onInputChanged(
    OtpInputChanged event,
    Emitter<OtpVerificationState> emit,
  ) {
    final sanitized = event.otp.replaceAll(RegExp(r'\D'), '');
    emit(
      OtpVerificationInitial(
        otp: sanitized,
        timerSeconds: state.timerSeconds,
        canResend: state.canResend,
        errorMessage: null,
      ),
    );
  }

  Future<void> _onSubmitted(
    OtpSubmitted event,
    Emitter<OtpVerificationState> emit,
  ) async {
    // Auto-submit and the button can both fire; verify only once.
    if (_submitting || state is OtpVerificationSuccess) return;
    _submitting = true;
    try {
      await _verify(event, emit);
    } finally {
      _submitting = false;
    }
  }

  bool _submitting = false;

  Future<void> _verify(
    OtpSubmitted event,
    Emitter<OtpVerificationState> emit,
  ) async {
    if (event.otp.length != 6) {
      emit(
        OtpVerificationFailure(
          otp: event.otp,
          errorMessage: 'Please enter a complete 6-digit OTP code',
          timerSeconds: state.timerSeconds,
          canResend: state.canResend,
        ),
      );
      return;
    }

    final isOnline = await ConnectivityHelper.checkIsOnline();
    if (!isOnline) {
      emit(
        OtpVerificationFailure(
          otp: event.otp,
          errorMessage:
              'No internet connection. Please check your network and try again.',
          timerSeconds: _secondsRemaining,
          canResend: _secondsRemaining <= 0,
        ),
      );
      return;
    }

    emit(
      OtpVerifying(
        otp: event.otp,
        timerSeconds: state.timerSeconds,
      ),
    );

    final result = await repository.verifyOtp(
      phoneNumber: event.phoneNumber,
      otp: event.otp,
    );

    result.fold(
      (failure) => emit(
        OtpVerificationFailure(
          otp: event.otp,
          errorMessage: failure.message,
          timerSeconds: _secondsRemaining,
          canResend: _secondsRemaining <= 0,
        ),
      ),
      (authResult) {
        _timer?.cancel();
        emit(
          OtpVerificationSuccess(
            otp: event.otp,
            authResult: authResult,
          ),
        );
      },
    );
  }

  Future<void> _onResendRequested(
    OtpResendRequested event,
    Emitter<OtpVerificationState> emit,
  ) async {
    if (!state.canResend) return;

    _timer?.cancel();
    emit(
      const OtpVerificationInitial(
        otp: '',
        timerSeconds: _initialTimerSeconds,
        canResend: false,
      ),
    );

    final result = await repository.resendOtp(
      phoneNumber: event.phoneNumber,
    );

    result.fold(
      (failure) {
        _secondsRemaining = 0;
        emit(
          OtpVerificationFailure(
            otp: '',
            errorMessage: failure.message,
            timerSeconds: 0,
            canResend: true,
          ),
        );
      },
      (_) {
        _startTimer();
        emit(
          const OtpResentSuccess(
            otp: '',
            timerSeconds: _initialTimerSeconds,
          ),
        );
      },
    );
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
