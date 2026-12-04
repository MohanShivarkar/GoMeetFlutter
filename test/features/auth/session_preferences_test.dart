import 'dart:convert';

import 'package:dating/Logic/cubits/onBording_cubit/onbording_cubit.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('Session Preferences & Auth Helpers', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await Preferences.clear();
    });

    test('saveUserDetails normalizes valid sessions and refuses empty user IDs', () async {
      await Preferences.saveUserDetails({'UserLogin': {}});
      expect(await Preferences.hasValidSession(), isFalse);

      await Preferences.saveUserDetails({
        'UserLogin': {'id': '42', 'name': 'Priya', 'mobile': '9876543210'},
      });
      expect(await Preferences.hasValidSession(), isTrue);
      expect(await Preferences.getUserId(), '42');
    });

    test('fetchUserDetails recovers from double-encoded sessions and clears corrupt JSON', () async {
      final payload = jsonEncode({
        'UserLogin': {'id': '29', 'name': 'QA A'},
      });
      SharedPreferences.setMockInitialValues({
        'UserLogin': jsonEncode(payload), // double-encoded
      });
      expect(await Preferences.getUserId(), '29');

      SharedPreferences.setMockInitialValues({
        'UserLogin': 'not-valid-json{{{',
        'isLogin': true,
      });
      expect(await Preferences.fetchUserDetails(), '');
      expect(await Preferences.hasValidSession(), isFalse);
    });

    test('clear removes auth session while preserving theme and onboarding flag', () async {
      SharedPreferences.setMockInitialValues({
        'ThemeData': 'dark',
        'valuelangauge': 3,
      });
      await Preferences.saveUserDetails({
        'UserLogin': {'id': '29', 'name': 'QA A'},
      });
      await Preferences.clear();

      expect(await Preferences.hasValidSession(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ThemeData'), 'dark');
      expect(prefs.getInt('valuelangauge'), 3);
      expect(prefs.getBool('Onbording'), isFalse);
    });

    test('OnbordingCubit.normalizeCountryCode avoids duplicate plus signs', () {
      expect(OnbordingCubit.normalizeCountryCode('91'), '+91');
      expect(OnbordingCubit.normalizeCountryCode('+91'), '+91');
      expect(OnbordingCubit.normalizeCountryCode('++1'), '+1');
      expect(OnbordingCubit.normalizeCountryCode('   '), '+91');
    });

    test('UserLogin.toJson handles null birthDate without throwing', () {
      final login = UserLogin(id: '29', name: 'QA A', birthDate: null);
      final map = login.toJson();
      expect(map['id'], '29');
      expect(map['birth_date'], isNull);
    });

    test('saveUserDetails persists auth_token, preserves it on profile refresh, and strips password', () async {
      const sampleToken =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      await Preferences.saveUserDetails({
        'UserLogin': {'id': '29', 'name': 'QA A', 'password': 'secret_password'},
        'auth_token': sampleToken,
        'token_expires_at': '2030-01-01T00:00:00Z',
      });
      expect(await Preferences.getAuthToken(), sampleToken);
      expect(await Preferences.getTokenExpiresAt(), '2030-01-01T00:00:00Z');
      final loginMap = await Preferences.getUserLoginMap();
      expect(loginMap?.containsKey('password'), isFalse);

      // Profile edit refresh without auth_token must NOT wipe the stored Bearer token
      await Preferences.saveUserDetails({
        'UserLogin': {'id': '29', 'name': 'QA A Updated'},
      });
      expect(await Preferences.getAuthToken(), sampleToken);
      expect((await Preferences.getUserLoginMap())?['name'], 'QA A Updated');

      // Logout clears the Bearer token completely
      await Preferences.clear();
      expect(await Preferences.getAuthToken(), isNull);
    });

    test('Api.isAuthRequiredError triggers only on 401 AUTH_REQUIRED for protected endpoints', () {
      final protectedReq = RequestOptions(path: '${Config.baseUrlApi}${Config.homeData}');
      final authExpiredErr = DioException(
        requestOptions: protectedReq,
        response: Response(
          requestOptions: protectedReq,
          statusCode: 401,
          data: {'ResponseCode': '401', 'Result': 'false', 'code': 'AUTH_REQUIRED'},
        ),
        type: DioExceptionType.badResponse,
      );
      expect(Api.isAuthRequiredError(authExpiredErr), isTrue);

      final loginReq = RequestOptions(path: '${Config.baseUrlApi}${Config.userLogin}');
      final badLoginErr = DioException(
        requestOptions: loginReq,
        response: Response(
          requestOptions: loginReq,
          statusCode: 401,
          data: {'ResponseCode': '401', 'Result': 'false', 'code': 'AUTH_REQUIRED'},
        ),
        type: DioExceptionType.badResponse,
      );
      expect(Api.isAuthRequiredError(badLoginErr), isFalse);
    });
  });
}
