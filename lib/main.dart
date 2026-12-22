import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:month_year_picker/month_year_picker.dart';
import 'core/network/session_dio.dart';
import 'core/storage/app_session.dart';
import 'core/theme/app_theme.dart';
import '/ui/login_page.dart';
import '/ui/home_page.dart';

/// 화면 밖(네트워크 계층)에서 로그인 화면으로 이동할 때 사용
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 세션 쿠키를 기기에 저장(앱 재실행 후에도 서버 로그인 세션 유지)
  await SessionDio.init();

  // 서버 세션 만료(401) 시: 저장된 로그인 정보 삭제 → 로그인 화면
  SessionDio.onSessionExpired = () async {
    await AppSession.clear();
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
    final ctx = navigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        const SnackBar(content: Text('로그인이 만료되었습니다. 다시 로그인해 주세요.')),
      );
    }
  };

  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  Future<bool> _autoLogin() async {
    final userId = await AppSession.userId();
    return userId != null && userId.isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DSPM',
      navigatorKey: navigatorKey,
      theme: AppTheme.light,
      home: FutureBuilder<bool>(
        future: _autoLogin(),
        builder: (context, snapshot) {
          // 로딩 중
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }

          // 로그인 정보 있으면 홈
          if (snapshot.data!) {
            return const HomePage();
          }

          // 없으면 로그인
          return const LoginPage();
        },
      ),
      localizationsDelegates: const [
        MonthYearPickerLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('ko'),
        Locale('en'),
      ],
    );
  }
}
