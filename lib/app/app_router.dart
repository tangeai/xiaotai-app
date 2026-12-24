import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:thingconnect/features/agents/agent_workspace_page.dart';
import 'package:thingconnect/features/agents/device_plugins_page.dart';
import 'package:thingconnect/features/agents/knowledge_page.dart';
import 'package:thingconnect/features/agents/mcp_tools_page.dart';
import 'package:thingconnect/features/auth/login_page.dart';
import 'package:thingconnect/features/auth/register_page.dart';
import 'package:thingconnect/features/auth/reset_password_page.dart';
import 'package:thingconnect/features/auth/session_controller.dart';
import 'package:thingconnect/features/auth/splash_page.dart';
import 'package:thingconnect/features/contacts/contact_page.dart';
import 'package:thingconnect/features/devices/bind_device_page.dart';
import 'package:thingconnect/features/devices/device_list_page.dart';
import 'package:thingconnect/features/devices/device_models.dart';
import 'package:thingconnect/features/devices/reminders.dart';
import 'package:thingconnect/features/group_talk/group_talk_page.dart';
import 'package:thingconnect/features/live/live_page.dart';

abstract final class AppRoutes {
  static const splash = '/splash';
  static const login = '/auth/login';
  static const register = '/auth/register';
  static const resetPassword = '/auth/reset-password';
  static const changePassword = '/account/change-password';
  static const devices = '/devices';
  static const bindDevice = '/devices/bind';
  static const liveDevice = '/devices/:deviceId/live';
  static const contactDevice = '/devices/:deviceId/contacts';
  static const groupTalkDevice = '/devices/:deviceId/group-talk';
  static const agentDevice = '/devices/:deviceId/agent';
  static const agentNew = '/devices/:deviceId/agent/new';
  static const agentKnowledge = '/devices/:deviceId/agent/resources/knowledge';
  static const agentMcp = '/devices/:deviceId/agent/resources/mcp';
  static const agentPlugins = '/devices/:deviceId/agent/resources/plugins';
  static const agentEdit = '/devices/:deviceId/agent/:agentId';

  static String liveDevicePath(String deviceId) => '/devices/$deviceId/live';
  static String contactDevicePath(String deviceId) =>
      '/devices/$deviceId/contacts';
  static String groupTalkDevicePath(String deviceId) =>
      '/devices/${Uri.encodeComponent(deviceId)}/group-talk';
  static String agentDevicePath(String deviceId) =>
      '/devices/${Uri.encodeComponent(deviceId)}/agent';
  static String agentNewPath(String deviceId) =>
      '${agentDevicePath(deviceId)}/new';
  static String agentKnowledgePath(String deviceId) =>
      '${agentDevicePath(deviceId)}/resources/knowledge';
  static String agentMcpPath(String deviceId) =>
      '${agentDevicePath(deviceId)}/resources/mcp';
  static String agentPluginsPath(String deviceId) =>
      '${agentDevicePath(deviceId)}/resources/plugins';
  static String agentEditPath(String deviceId, String agentId) =>
      '${agentDevicePath(deviceId)}/${Uri.encodeComponent(agentId)}';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  late final GoRouter router;
  // Only restore an empty binding form. Never replay a scan, live session or edit.
  String? bindingOwner;
  ref.listen<SessionState>(sessionControllerProvider, (before, after) {
    if (after.expired) {
      bindingOwner =
          router
                  .routerDelegate
                  .currentConfiguration
                  .matches
                  .lastOrNull
                  ?.matchedLocation ==
              AppRoutes.bindDevice
          ? before?.credentials?.userId
          : null;
    } else if (after.status == SessionStatus.authenticated) {
      final owner = bindingOwner;
      bindingOwner = null;
      if (owner == null ||
          owner.isEmpty ||
          after.credentials?.userId != owner) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (ref.read(sessionControllerProvider) == after &&
            router
                    .routerDelegate
                    .currentConfiguration
                    .matches
                    .lastOrNull
                    ?.matchedLocation ==
                AppRoutes.devices) {
          router.push<void>(AppRoutes.bindDevice);
        }
      });
    }
  });
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, routerState) {
      final session = ref.read(sessionControllerProvider);
      final location = routerState.matchedLocation;

      if (session.status == SessionStatus.unknown) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }
      if (session.status == SessionStatus.unauthenticated) {
        const publicRoutes = <String>{
          AppRoutes.login,
          AppRoutes.register,
          AppRoutes.resetPassword,
        };
        if (location == AppRoutes.splash && session.firstVisit) {
          return AppRoutes.register;
        }
        return publicRoutes.contains(location) ? null : AppRoutes.login;
      }
      if (location == AppRoutes.splash ||
          location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.resetPassword) {
        return AppRoutes.devices;
      }
      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterPage(),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (context, state) => const ResetPasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => ResetPasswordPage(
          fromProfile: true,
          initialPhone: state.extra == true,
        ),
      ),
      GoRoute(
        path: '/notifications',
        builder: (context, state) =>
            AlertPage(reference: state.uri.queryParameters['ref'] ?? ''),
      ),
      GoRoute(
        path: AppRoutes.devices,
        builder: (context, state) => const DeviceListPage(),
      ),
      GoRoute(
        path: AppRoutes.bindDevice,
        builder: (context, state) => BindDevicePage(
          scannedId: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.liveDevice,
        builder: (context, state) => LivePage(
          deviceId: state.pathParameters['deviceId']!,
          device: state.extra is DeviceSummary
              ? state.extra as DeviceSummary
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.contactDevice,
        builder: (context, state) =>
            ContactPage(initialDeviceId: state.pathParameters['deviceId']!),
      ),
      GoRoute(
        path: AppRoutes.groupTalkDevice,
        builder: (context, state) => GroupTalkPage(
          deviceId: state.pathParameters['deviceId']!,
          device: state.extra is DeviceSummary
              ? state.extra as DeviceSummary
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.agentDevice,
        builder: (context, state) => AgentWorkspacePage(
          deviceId: state.pathParameters['deviceId']!,
          device: state.extra is DeviceSummary
              ? state.extra as DeviceSummary
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.agentNew,
        builder: (context, state) => AgentWorkspacePage(
          deviceId: state.pathParameters['deviceId']!,
          createNew: true,
          device: state.extra is DeviceSummary
              ? state.extra as DeviceSummary
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.agentKnowledge,
        builder: (context, state) => const KnowledgePage(),
      ),
      GoRoute(
        path: AppRoutes.agentMcp,
        builder: (context, state) =>
            McpToolsPage(deviceId: state.pathParameters['deviceId']!),
      ),
      GoRoute(
        path: AppRoutes.agentPlugins,
        builder: (context, state) =>
            DevicePluginsPage(deviceId: state.pathParameters['deviceId']!),
      ),
      GoRoute(
        path: AppRoutes.agentEdit,
        builder: (context, state) => AgentWorkspacePage(
          deviceId: state.pathParameters['deviceId']!,
          initialRoleId: state.pathParameters['agentId']!,
          device: state.extra is DeviceSummary
              ? state.extra as DeviceSummary
              : null,
        ),
      ),
    ],
  );
  return router;
});

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      notifyListeners();
    });
  }
}
