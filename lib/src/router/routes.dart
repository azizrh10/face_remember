import 'package:face_remember/src/common/models/person_model.dart';
import 'package:face_remember/src/features/screens/camera_scanner_screen.dart';
import 'package:face_remember/src/features/screens/person_detail_screen.dart';
import 'package:face_remember/src/features/screens/person_list_screen.dart';
import 'package:face_remember/src/features/screens/register_person_screen.dart';
import 'package:face_remember/src/features/screens/splash_screen.dart';
import 'package:face_remember/src/router/error_route.dart';
import 'package:face_remember/src/router/route_transition.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MyAppRouter {
  static final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        name: AppRoute.splash,
        path: '/',
        pageBuilder: (context, state) => buildPageWithFadeTransition<void>(
          context: context,
          state: state,
          child: const SplashScreen(),
        ),
      ),
      GoRoute(
        name: AppRoute.scanner,
        path: '/${AppRoute.scanner}',
        pageBuilder: (context, state) => buildPageWithFadeTransition<void>(
          context: context,
          state: state,
          child: const CameraScannerScreen(),
        ),
      ),
      GoRoute(
        name: AppRoute.registerPerson,
        path: '/${AppRoute.registerPerson}',
        pageBuilder: (context, state) => buildPageWithFadeTransition<void>(
          context: context,
          state: state,
          child: const RegisterPersonScreen(),
        ),
      ),
      GoRoute(
        name: AppRoute.personList,
        path: '/${AppRoute.personList}',
        pageBuilder: (context, state) => buildPageWithFadeTransition<void>(
          context: context,
          state: state,
          child: const PersonListScreen(),
        ),
      ),
      GoRoute(
        name: AppRoute.personDetail,
        path: '/${AppRoute.personDetail}',
        pageBuilder: (context, state) {
          final person = state.extra as PersonModel;
          return buildPageWithFadeTransition<void>(
            context: context,
            state: state,
            child: PersonDetailScreen(person: person),
          );
        },
      ),
    ],
    errorPageBuilder: (context, state) {
      return const MaterialPage(child: ErrorPage());
    },
  );

  static void clearAndNavigate(BuildContext context, String name) {
    while (context.canPop()) {
      context.pop();
    }
    context.pushReplacementNamed(name);
  }
}

class AppRoute {
  static const String errorPage = 'error-page';
  static const String splash = 'splash';
  static const String scanner = 'scanner';
  static const String registerPerson = 'register-person';
  static const String personList = 'person-list';
  static const String personDetail = 'person-detail';
}
