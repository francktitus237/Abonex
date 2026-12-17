import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/domain/entities/user.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/auth/presentation/pages/invite_accept_page.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/auth/presentation/pages/onboarding_page.dart';
import '../../features/auth/presentation/pages/register_page.dart';
import '../../features/auth/presentation/pages/reset_password_page.dart';
import '../../features/calendar/presentation/pages/calendar_page.dart';
import '../../features/dashboard/presentation/pages/dashboard_page.dart';
import '../../features/notifications/presentation/pages/notifications_page.dart';
import '../../features/profile/presentation/pages/profile_page.dart';
import '../../features/reports/presentation/pages/reports_page.dart';
import '../../features/savings/presentation/pages/incomes_page.dart';
import '../../features/savings/presentation/pages/savings_page.dart';
import '../../features/subscriptions/presentation/pages/subscription_detail_page.dart';
import '../../features/subscriptions/presentation/pages/subscriptions_page.dart';
import '../../features/users/presentation/pages/users_page.dart';
import '../../features/workspace/presentation/pages/employees_page.dart';
import '../../features/workspace/presentation/pages/audit_log_page.dart';
import '../../features/workspace/presentation/pages/governance_page.dart';
import '../../features/workspace/presentation/pages/pending_payments_page.dart';
import '../../features/workspace/presentation/pages/integrations_page.dart';
import '../storage/settings_storage.dart';
import '../widgets/app_shell.dart';
import '../widgets/splash_page.dart';

/// Chemins centralisés : jamais de chaîne d'URL en dur ailleurs.
/// Renommer une route = une seule ligne à changer.
abstract final class AppRoutes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const register = '/register';
  static const inviteAccept = '/invite';

  /// Réinitialisation du mot de passe — deep link
  /// `abonex://reset/<uid>/<token>` → `/reset-password?uid=…&token=…`.
  static const resetPassword = '/reset-password';

  static const home = '/';
  static const subscriptions = '/subscriptions';
  static const calendar = '/calendar';
  static const reports = '/reports';
  static const profile = '/profile';

  /// Réservé au Propriétaire — voir le guard dans `redirect`.
  static const users = '/users';

  /// Centre de notifications in-app.
  static const notifications = '/notifications';

  /// Validations de paiements déclarés par les assistants.
  static const pendingPayments = '/pending-payments';

  /// Journal d'audit — propriétaire uniquement.
  static const audit = '/audit';

  /// Pilotage : départements + budgets par poste (entreprise).
  static const governance = '/governance';

  /// Import CSV / connexions aux comptes fournisseurs.
  static const integrations = '/integrations';

  /// Gestion des employés — espaces entreprise uniquement.
  static const employees = '/employees';

  /// Économies : veille tarifaire, migrations de fournisseur,
  /// analyse revenus/charges, offres partenaires.
  static const savings = '/savings';

  /// Sources de revenu — alimentent l'analyse et le reste à vivre.
  static const incomes = '/incomes';

  /// Détail d'un abonnement — `/subscriptions/42`.
  static String subscriptionDetail(String id) => '/subscriptions/$id';
}

/// Routeur unique de l'application.
///
/// Le `redirect` est le GUARD côté UI (le CDC exige que la sécurité
/// réelle reste côté Django — ici on masque seulement l'interface) :
/// - pas de session → /login
/// - session active sur /login → /
/// - /users → réservé au Propriétaire
GoRouter buildRouter(AuthCubit authCubit, SettingsStorage settingsStorage) {
  // Clé du navigateur racine : permet aux pages "plein écran"
  // (détail abonnement, notifications) de couvrir la barre d'onglets.
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.splash,
    // Le routeur réévalue ses guards à chaque changement d'état d'auth
    // (login, logout, session expirée par l'intercepteur Dio).
    refreshListenable: _AuthListenable(authCubit),
    redirect: (context, state) {
      final location = state.matchedLocation;
      final onPublicAuth = location == AppRoutes.login ||
          location == AppRoutes.register ||
          location == AppRoutes.inviteAccept ||
          location == AppRoutes.resetPassword;
      final onOnboarding = location == AppRoutes.onboarding;

      return switch (authCubit.state) {
        // Session en cours de restauration : on reste sur le splash.
        AuthUnknown() => location == AppRoutes.splash
            ? null
            : AppRoutes.splash,
        Unauthenticated() => () {
          if (location == AppRoutes.splash) {
            return settingsStorage.onboardingSeen
                ? AppRoutes.login
                : AppRoutes.onboarding;
          }
          if (!settingsStorage.onboardingSeen && !onOnboarding) {
            return AppRoutes.onboarding;
          }
          if (onOnboarding || onPublicAuth) return null;
          return AppRoutes.login;
        }(),
        Authenticated(user: final user) => () {
          if (onPublicAuth ||
              onOnboarding ||
              location == AppRoutes.splash) {
            return AppRoutes.home;
          }
          // Guard par rôle, exigence CDC.
          if (state.matchedLocation == AppRoutes.users &&
              !user.role.canManageUsers) {
            return AppRoutes.home;
          }
          return null;
        }(),
      };
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const SplashPage(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingPage(),
      ),
      GoRoute(path: AppRoutes.login, builder: (_, _) => const LoginPage()),
      GoRoute(
        path: AppRoutes.register,
        builder: (_, _) => const RegisterPage(),
      ),
      GoRoute(
        path: AppRoutes.inviteAccept,
        builder: (_, state) => InviteAcceptPage(
          initialToken: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: AppRoutes.resetPassword,
        builder: (_, state) => ResetPasswordPage(
          initialUid: state.uri.queryParameters['uid'],
          initialToken: state.uri.queryParameters['token'],
        ),
      ),

      // --- Shell à 5 onglets (l'état de chaque branche est préservé) ---
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, _) => const DashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.subscriptions,
                builder: (_, _) => const SubscriptionsPage(),
                routes: [
                  GoRoute(
                    path: ':id',
                    // Plein écran au-dessus de la barre d'onglets —
                    // pushable depuis n'importe quel contexte.
                    parentNavigatorKey: rootNavigatorKey,
                    builder: (_, state) => SubscriptionDetailPage(
                      subscriptionId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.calendar,
                builder: (_, _) => const CalendarPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.reports,
                builder: (_, _) => const ReportsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (_, _) => const ProfilePage(),
              ),
            ],
          ),
        ],
      ),

      // --- Routes hors onglets ---
      GoRoute(path: AppRoutes.users, builder: (_, _) => const UsersPage()),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (_, _) => const NotificationsPage(),
      ),
      GoRoute(
        path: AppRoutes.integrations,
        builder: (_, _) => const IntegrationsPage(),
      ),
      GoRoute(
        path: AppRoutes.governance,
        builder: (_, _) => const GovernancePage(),
      ),
      GoRoute(
        path: AppRoutes.audit,
        builder: (_, _) => const AuditLogPage(),
      ),
      GoRoute(
        path: AppRoutes.pendingPayments,
        builder: (_, _) => const PendingPaymentsPage(),
      ),
      GoRoute(
        path: AppRoutes.employees,
        builder: (_, _) => const EmployeesPage(),
      ),
      GoRoute(
        path: AppRoutes.savings,
        builder: (_, _) => const SavingsPage(),
      ),
      GoRoute(
        path: AppRoutes.incomes,
        builder: (_, _) => const IncomesPage(),
      ),
    ],
  );
}

/// Pont Cubit → Listenable : refreshListenable de GoRouter n'accepte
/// que des Listenable, pas des Stream. Ce wrapper notifie le routeur
/// à chaque nouvel état d'auth.
final class _AuthListenable extends ChangeNotifier {
  _AuthListenable(AuthCubit cubit) {
    _subscription = cubit.stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
