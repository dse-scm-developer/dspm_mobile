import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../config/env.dart';

// ✅ Mobile에서만 필요
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

class SessionDio {
  SessionDio._();

  static final Dio dio = _create();

  /// 세션 쿠키 저장소. init() 전에는 메모리 저장소(앱 종료 시 사라짐).
  static CookieJar _jar = CookieJar();

  /// 서버가 401(로그인 세션 없음)을 돌려줄 때 호출. main.dart 에서 로그인 화면 이동을 연결한다.
  static Future<void> Function()? onSessionExpired;

  static bool _handlingExpired = false;

  /// 로그인 없이 호출하는 경로(401 처리 대상에서 제외)
  static const List<String> _publicPaths = [
    '/th/mobile/login',
    '/th/mobile/oauthLogin',
    '/th/mobile/privacyPolicy',
  ];

  static Dio _create() {
    final dio = Dio(
      BaseOptions(
        baseUrl: Env.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
        followRedirects: false,
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    // ✅ Mobile: 쿠키 저장/전송 (저장소는 init() 에서 파일 저장소로 교체)
    if (!kIsWeb) {
      dio.interceptors.add(CookieManager(_JarProxy()));
    }

    // ✅ 401: 서버 세션 만료/없음 → 저장된 로그인 정보 삭제 후 로그인 화면으로
    dio.interceptors.add(InterceptorsWrapper(
      onResponse: (response, handler) async {
        final path = response.requestOptions.path;
        final isPublic = _publicPaths.any((p) => path.endsWith(p));
        if (response.statusCode == 401 && !isPublic) {
          await _expireSession();
          return handler.reject(DioException(
            requestOptions: response.requestOptions,
            response: response,
            type: DioExceptionType.badResponse,
            message: '로그인이 만료되었습니다. 다시 로그인해 주세요.',
          ));
        }
        handler.next(response);
      },
    ));

    return dio;
  }

  /// 앱 시작 시 1회 호출: 세션 쿠키를 기기 파일에 저장해 앱을 다시 켜도 로그인 세션을 유지한다.
  static Future<void> init() async {
    if (kIsWeb) return;
    final dir = await getApplicationSupportDirectory();
    _jar = PersistCookieJar(
      persistSession: true,
      storage: FileStorage('${dir.path}/.cookies/'),
    );
  }

  /// 로그아웃·세션 만료 시 저장된 쿠키 삭제
  static Future<void> clearCookies() async {
    await _jar.deleteAll();
  }

  /// 로그인 성공 후 호출(만료 처리 중복 방지 플래그 해제)
  static void markLoggedIn() {
    _handlingExpired = false;
  }

  static Future<void> _expireSession() async {
    if (_handlingExpired) return; // 동시에 여러 요청이 401 을 받아도 1번만 처리
    _handlingExpired = true;
    await clearCookies();
    final cb = onSessionExpired;
    if (cb != null) await cb();
  }
}

/// CookieManager 생성 이후 init() 에서 저장소를 교체할 수 있도록 현재 저장소에 위임한다.
class _JarProxy implements CookieJar {
  @override
  bool get ignoreExpires => SessionDio._jar.ignoreExpires;

  @override
  Future<List<Cookie>> loadForRequest(Uri uri) => SessionDio._jar.loadForRequest(uri);

  @override
  Future<void> saveFromResponse(Uri uri, List<Cookie> cookies) => SessionDio._jar.saveFromResponse(uri, cookies);

  @override
  Future<void> delete(Uri uri, [bool withDomainSharedCookie = false]) =>
      SessionDio._jar.delete(uri, withDomainSharedCookie);

  @override
  Future<void> deleteAll() => SessionDio._jar.deleteAll();
}
