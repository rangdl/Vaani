import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shelfsdk/audiobookshelf_api.dart';
import 'package:vaani/features/downloads/view/downloads_page.dart';
import 'package:vaani/features/explore/view/explore_page.dart';
import 'package:vaani/features/explore/view/search_result_page.dart';
import 'package:vaani/features/item_viewer/view/library_item_page.dart';
import 'package:vaani/features/logging/view/logs_page.dart';
import 'package:vaani/features/onboarding/view/callback_page.dart';
import 'package:vaani/features/settings/api_settings_provider.dart'
    show apiSettingsProvider;
import 'package:vaani/api/server_provider.dart'
    show audiobookShelfServerProvider;
import 'package:vaani/features/onboarding/view/onboarding_single_page.dart';
import 'package:vaani/features/settings/view/app_settings_page.dart';
import 'package:vaani/features/settings/view/auto_sleep_timer_settings_page.dart';
import 'package:vaani/features/settings/view/download_settings_page.dart';
import 'package:vaani/features/settings/view/home_page_settings_page.dart';
import 'package:vaani/features/settings/view/notification_settings_page.dart';
import 'package:vaani/features/settings/view/player_settings_page.dart';
import 'package:vaani/features/settings/view/shake_detector_settings_page.dart';
import 'package:vaani/features/settings/view/theme_settings_page.dart';
import 'package:vaani/features/statistics/abs_statistics.dart';
import 'package:vaani/features/settings/view/cached_settings_page.dart';
import 'package:vaani/features/you/view/server_manager.dart';
import 'package:vaani/features/you/view/you_page.dart';
import 'package:vaani/globals.dart';
import 'package:vaani/pages/home_page.dart';
import 'package:vaani/pages/library_page.dart';
import 'package:vaani/pages/player_page.dart';

import 'scaffold_with_nav_bar.dart';
import 'transitions/slide.dart';

part 'constants.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<NavigatorState> sectionHomeNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'HomeNavigator');

/// 由 main() 在 runApp 之前注入，供路由 redirect 读取登录状态。
late ProviderContainer appContainer;

// GoRouter configuration
class MyAppRouter {
  const MyAppRouter();

  GoRouter get config => GoRouter(
    initialLocation: Routes.home.localPath,
    debugLogDiagnostics: true,
    // 用 redirect 统一处理未登录/未配置服务器的引导跳转，
    // 避免在 widget build 期间触发导航（会导致首帧异常/导航丢失）。
    redirect: (BuildContext context, GoRouterState state) {
      final activeUser = appContainer.read(apiSettingsProvider).activeUser;
      final servers = appContainer.read(audiobookShelfServerProvider);
      final needOnboarding = activeUser == null || servers.isEmpty;
      final onOnboarding =
          state.matchedLocation == Routes.onboarding.localPath;
      if (needOnboarding && !onOnboarding) {
        return Routes.onboarding.localPath;
      }
      if (!needOnboarding && onOnboarding) {
        return Routes.home.localPath;
      }
      return null;
    },
    routes: [
      // sign in page
      GoRoute(
        path: Routes.onboarding.localPath,
        name: Routes.onboarding.name,
        builder: (context, state) => const OnboardingSinglePage(),
        routes: [
          // open id callback
          GoRoute(
            path: Routes.openIDCallback.pathName,
            name: Routes.openIDCallback.name,
            pageBuilder: handleCallback,
          ),
        ],
      ),
      // callback for open id
      // need to duplicate  because of https://github.com/flutter/flutter/issues/100624
      GoRoute(
        path: Routes.openIDCallback.localPath,
        // name: Routes.openIDCallback.name,
        // builder: handleCallback,
        pageBuilder: handleCallback,
      ),
      // The main app shell
      StatefulShellRoute.indexedStack(
        builder:
            (
              BuildContext context,
              GoRouterState state,
              StatefulNavigationShell navigationShell,
            ) {
              // Return the widget that implements the custom shell (in this case
              // using a BottomNavigationBar). The StatefulNavigationShell is passed
              // to be able access the state of the shell and to navigate to other
              // branches in a stateful way.
              return ScaffoldWithNavBar(navigationShell: navigationShell);
            },
        branches: <StatefulShellBranch>[
          // The route branch for the first tab of the bottom navigation bar.
          StatefulShellBranch(
            navigatorKey: sectionHomeNavigatorKey,
            routes: <RouteBase>[
              GoRoute(
                path: Routes.home.localPath,
                name: Routes.home.name,
                // builder: (context, state) => const HomePage(),
                pageBuilder: defaultPageBuilder(const HomePage()),
              ),
              GoRoute(
                path: Routes.libraryItem.localPath,
                name: Routes.libraryItem.name,
                // builder: (context, state) {
                //   final itemId = state
                //       .pathParameters[Routes.libraryItem.pathParamName]!;
                //   return LibraryItemPage(
                //       itemId: itemId, extra: state.extra);
                // },
                pageBuilder: (context, state) {
                  final itemId =
                      state.pathParameters[Routes.libraryItem.pathParamName]!;
                  final child = LibraryItemPage(
                    itemId: itemId,
                    extra: state.extra,
                  );
                  return buildPageWithDefaultTransition(
                    context: context,
                    state: state,
                    child: child,
                  );
                },
              ),
              // downloads page
              GoRoute(
                path: Routes.downloads.localPath,
                name: Routes.downloads.name,
                pageBuilder: defaultPageBuilder(const DownloadsPage()),
              ),
            ],
          ),

          // Library page
          StatefulShellBranch(
            routes: <RouteBase>[
              // GoRoute(
              //   path: Routes.libraryBrowser.localPath,
              //   name: Routes.libraryBrowser.name,
              //   pageBuilder: defaultPageBuilder(const LibraryBrowserPage()),
              // ),
              GoRoute(
                path: Routes.library.localPath,
                name: Routes.library.name,
                pageBuilder: defaultPageBuilder(LibraryPage()),
                // pageBuilder: (context, state) {
                //   final child = LibraryPage(
                //     seriesId: state.extra is String
                //         ? state.extra as String
                //         : null,
                //   );
                //   return buildPageWithDefaultTransition(
                //     context: context,
                //     state: state,
                //     child: child,
                //   );
                // },
                routes: [
                  GoRoute(
                    path: Routes.series.pathName,
                    name: Routes.series.name,
                    // pageBuilder: defaultPageBuilder(
                    //   const SeriesPage(),
                    // ),
                    pageBuilder: (context, state) {
                      final child = SeriesPage(
                        state.extra is Series ? state.extra as Series : null,
                      );
                      return buildPageWithDefaultTransition(
                        context: context,
                        state: state,
                        child: child,
                      );
                    },
                  ),
                  GoRoute(
                    path: Routes.libraryStatistics.pathName,
                    name: Routes.libraryStatistics.name,
                    pageBuilder: defaultPageBuilder(
                      const LibraryStatisticsPage(),
                    ),
                  ),
                ],
              ),
            ],
          ),
          // search/explore page
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: Routes.explore.localPath,
                name: Routes.explore.name,
                // builder: (context, state) => const ExplorePage(),
                pageBuilder: defaultPageBuilder(const ExplorePage()),
              ),
              // search page
              GoRoute(
                path: Routes.search.localPath,
                name: Routes.search.name,
                // builder: (context, state) {
                //   final libraryId = state
                //       .pathParameters[Routes.library.pathParamName]!;
                //   return LibrarySearchPage(
                //     libraryId: libraryId,
                //     extra: state.extra,
                //   );
                // },
                pageBuilder: (context, state) {
                  final queryParam = state.uri.queryParameters['q']!;
                  final category = state.uri.queryParameters['category'];
                  final child = SearchResultPage(
                    extra: state.extra,
                    query: queryParam,
                    category: category != null
                        ? SearchResultCategory.values.firstWhereOrNull(
                            (e) => e.toString().split('.').last == category,
                          )
                        : null,
                  );
                  return buildPageWithDefaultTransition(
                    context: context,
                    state: state,
                    child: child,
                  );
                },
              ),
            ],
          ),
          // you page
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: Routes.you.localPath,
                name: Routes.you.name,
                pageBuilder: defaultPageBuilder(const YouPage()),
              ),
              GoRoute(
                path: Routes.settings.localPath,
                name: Routes.settings.name,
                // builder: (context, state) => const AppSettingsPage(),
                pageBuilder: defaultPageBuilder(const AppSettingsPage()),
                routes: [
                  GoRoute(
                    path: Routes.themeSettings.pathName,
                    name: Routes.themeSettings.name,
                    pageBuilder: defaultPageBuilder(const ThemeSettingsPage()),
                  ),
                  GoRoute(
                    path: Routes.autoSleepTimerSettings.pathName,
                    name: Routes.autoSleepTimerSettings.name,
                    pageBuilder: defaultPageBuilder(
                      const AutoSleepTimerSettingsPage(),
                    ),
                  ),
                  GoRoute(
                    path: Routes.notificationSettings.pathName,
                    name: Routes.notificationSettings.name,
                    pageBuilder: defaultPageBuilder(
                      const NotificationSettingsPage(),
                    ),
                  ),
                  GoRoute(
                    path: Routes.playerSettings.pathName,
                    name: Routes.playerSettings.name,
                    pageBuilder: defaultPageBuilder(const PlayerSettingsPage()),
                  ),
                  GoRoute(
                    path: Routes.downloadSettings.pathName,
                    name: Routes.downloadSettings.name,
                    pageBuilder: defaultPageBuilder(
                      const DownloadSettingsPage(),
                    ),
                  ),
                  GoRoute(
                    path: Routes.shakeDetectorSettings.pathName,
                    name: Routes.shakeDetectorSettings.name,
                    pageBuilder: defaultPageBuilder(
                      const ShakeDetectorSettingsPage(),
                    ),
                  ),
                  GoRoute(
                    path: Routes.homePageSettings.pathName,
                    name: Routes.homePageSettings.name,
                    pageBuilder: defaultPageBuilder(
                      const HomePageSettingsPage(),
                    ),
                  ),
                  GoRoute(
                    path: Routes.cachedManagement.localPath,
                    name: Routes.cachedManagement.name,
                    pageBuilder: defaultPageBuilder(const CachedManagerPage()),
                  ),
                ],
              ),
              GoRoute(
                path: Routes.userManagement.localPath,
                name: Routes.userManagement.name,
                pageBuilder: defaultPageBuilder(const ServerManagerPage()),
              ),
            ],
          ),
        ],
      ),

      // player full page
      GoRoute(
        path: Routes.player.localPath,
        name: Routes.player.name,
        pageBuilder: defaultPageBuilder(const PlayerPage()),
      ),

      // loggers page
      GoRoute(
        path: Routes.logs.localPath,
        name: Routes.logs.name,
        // builder: (context, state) => const LogsPage(),
        pageBuilder: defaultPageBuilder(const LogsPage()),
      ),
    ],
  );

  Page handleCallback(BuildContext context, GoRouterState state) {
    // extract the code and state from the uri
    final code = state.uri.queryParameters['code'];
    final stateParam = state.uri.queryParameters['state'];
    appLogger.fine('deep linking callback: code: $code, state: $stateParam');

    var callbackPage = CallbackPage(
      code: code,
      state: stateParam,
      key: ValueKey(stateParam),
    );
    return buildPageWithDefaultTransition(
      context: context,
      state: state,
      child: callbackPage,
    );
  }
}
