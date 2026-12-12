import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maa_design_stitch_viewer/app/core/network/network.dart';
import 'package:maa_design_stitch_viewer/app/services/services.dart';
import 'package:maa_design_stitch_viewer/features/auth/auth.dart';
import 'package:maa_design_stitch_viewer/features/home/home.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDio extends DioClient {
  _FakeDio(this.response);
  final Map<String, dynamic> response;

  @override
  Future<Either<ApiException, Map<String, dynamic>>> postFormUrlEncoded(
          String path, Map<String, dynamic> data) async =>
      right(response);
}

class _SlowVerifyAuthRepo implements AuthRepository {
  final verifyGate = Completer<void>();
  int verifyCalls = 0;

  @override
  Future<Either<ApiException, AuthResultModel>> verifyOtp(
      {required String phoneNumber, required String otp}) async {
    verifyCalls++;
    await verifyGate.future;
    return left(const ApiException(message: 'Invalid OTP'));
  }

  @override
  Future<Either<ApiException, String>> sendOtp({required String phoneNumber}) =>
      throw UnimplementedError();
  @override
  Future<Either<ApiException, String>> resendOtp(
          {required String phoneNumber}) =>
      throw UnimplementedError();
  @override
  bool get isLoggedIn => false;
  @override
  String? get token => null;
  @override
  String? get phoneNumber => null;
}

void main() {
  group('auth response parsing', () {
    test('sendOtp rejects an explicit status:false body', () async {
      final repo = AuthRepositoryImpl(
          dioClient: _FakeDio({'status': false, 'message': 'Blocked number'}));
      final r = await repo.sendOtp(phoneNumber: '9999999999');
      expect(r.isLeft(), isTrue);
      r.fold((e) => expect(e.message, 'Blocked number'), (_) {});
    });

    test('sendOtp accepts a plain success body', () async {
      final repo =
          AuthRepositoryImpl(dioClient: _FakeDio({'message': 'OTP sent'}));
      expect((await repo.sendOtp(phoneNumber: '9999999999')).isRight(), isTrue);
    });

    test('verifyOtp does not log in on a failure body that carries data',
        () async {
      SharedPreferences.setMockInitialValues({});
      final session = SessionService(await SharedPreferences.getInstance());
      final repo = AuthRepositoryImpl(
        dioClient: _FakeDio({
          'status': false,
          'message': 'Invalid OTP',
          'data': <String, dynamic>{}
        }),
        sessionService: session,
      );
      final r = await repo.verifyOtp(phoneNumber: '9999999999', otp: '123456');
      expect(r.isLeft(), isTrue);
      expect(session.isLoggedIn, isFalse);
    });

    test('verifyOtp saves the session on success', () async {
      SharedPreferences.setMockInitialValues({});
      final session = SessionService(await SharedPreferences.getInstance());
      final repo = AuthRepositoryImpl(
        dioClient: _FakeDio({'status': true, 'token': 'abc'}),
        sessionService: session,
      );
      final r = await repo.verifyOtp(phoneNumber: '9999999999', otp: '123456');
      expect(r.isRight(), isTrue);
      expect(session.token, 'abc');
      expect(session.isLoggedIn, isTrue);
    });
  });

  test('resend becomes available when timer expires during verify', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => ['wifi'],
    );
    fakeAsync((clock) {
      final repo = _SlowVerifyAuthRepo();
      final bloc = OtpVerificationBloc(repository: repo);

      clock.elapse(const Duration(seconds: 28));
      bloc.add(const OtpSubmitted(phoneNumber: '9999999999', otp: '123456'));
      clock.flushMicrotasks();
      expect(bloc.state, isA<OtpVerifying>());

      // Countdown finishes while the request is in flight.
      clock.elapse(const Duration(seconds: 5));
      repo.verifyGate.complete();
      clock.flushMicrotasks();

      expect(bloc.state, isA<OtpVerificationFailure>());
      expect(bloc.state.canResend, isTrue);
      expect(bloc.state.timerSeconds, 0);
      bloc.close();
      clock.flushMicrotasks();
    });
  });

  test('auto-submit plus button tap verifies the OTP only once', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (call) async => ['wifi'],
    );
    fakeAsync((clock) {
      final repo = _SlowVerifyAuthRepo();
      final bloc = OtpVerificationBloc(repository: repo);
      const submit = OtpSubmitted(phoneNumber: '9999999999', otp: '123456');
      bloc
        ..add(submit)
        ..add(submit);
      clock.flushMicrotasks();
      repo.verifyGate.complete();
      clock.flushMicrotasks();
      expect(repo.verifyCalls, 1);
      bloc.close();
      clock.flushMicrotasks();
    });
  });

  test('logout clears the session', () async {
    SharedPreferences.setMockInitialValues({});
    final session = SessionService(await SharedPreferences.getInstance());
    await session.saveSession(
        token: 't', userId: 'u', phoneNumber: '9999999999');
    expect(session.isLoggedIn, isTrue);

    final bloc = HomeBloc(
      repository: HomeRepositoryImpl(
        stitchParserService: StitchParserService(),
        fileHandlerService: FileHandlerService(),
        sessionService: session,
      ),
    );
    bloc.add(const LogoutHomeEvent());
    await bloc.stream.firstWhere((s) => s is HomeLoggedOut);
    expect(session.isLoggedIn, isFalse);
    expect(session.token, isNull);
    await bloc.close();
  });
}
