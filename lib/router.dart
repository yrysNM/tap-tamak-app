import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_colors.dart';
import 'core/widgets/app_widgets.dart';
import 'features/auth/application/auth_controller.dart';
import 'features/auth/data/auth_models.dart';
import 'features/auth/presentation/forgot_password_screen.dart';
import 'features/auth/presentation/login_screen.dart';
import 'features/auth/presentation/register_screen.dart';
import 'features/auth/presentation/role_screen.dart';
import 'features/basket/presentation/basket_screen.dart';
import 'features/checkout/presentation/checkout_screen.dart';
import 'features/cook/dashboard/cook_dashboard_screen.dart';
import 'features/cook/menu/cook_menu_manager_screen.dart';
import 'features/cook/orders/cook_orders_screen.dart';
import 'features/cook/profile/cook_profile_screen.dart';
import 'features/cook/verification/verification_screen.dart';
import 'features/cooks/presentation/cook_menu_screen.dart';
import 'features/cooks/presentation/cooks_map_screen.dart';
import 'features/cooks/presentation/home_screen.dart';
import 'features/orders/presentation/orders_screen.dart';
import 'features/legal/legal_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/shell/kitchen_orders_banner.dart';
import 'features/shell/main_shell.dart';

const _authPaths = {'/login', '/register', '/forgot-password', '/role'};

/// Pure routing rule, ported from the web app's auth.global.ts middleware.
/// Returns where [location] should redirect to, or null to stay.
String? resolveRedirect(AuthState auth, String location) {
  if (auth.status == AuthStatus.unknown) {
    return location == '/splash' ? null : '/splash';
  }
  final path = Uri.parse(location).path;
  final isLegal = path.startsWith('/legal/');
  final isAuthPage = _authPaths.contains(path);
  final isCookRoute = path == '/cook' || path.startsWith('/cook/');

  if (!auth.isSignedIn) {
    if (isAuthPage || isLegal) return null;
    return '/login';
  }
  if (isLegal) return null;

  final cookHome = auth.isApprovedCook ? '/cook/dashboard' : '/cook/verify';
  if (isAuthPage || path == '/splash' || path == '/') {
    return auth.actsAsCook ? cookHome : '/home';
  }
  if (auth.actsAsCook) {
    if (!isCookRoute) return cookHome;
    final onVerify = path == '/cook/verify';
    if (!auth.isApprovedCook && !onVerify) return '/cook/verify';
    if (auth.isApprovedCook && onVerify) return '/cook/dashboard';
    return null;
  }
  if (isCookRoute) return '/home';
  return null;
}

/// Bridges Riverpod auth state to go_router's refreshListenable.
class _AuthListenable extends ChangeNotifier {
  _AuthListenable(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (prev, next) {
      if (prev?.status != next.status ||
          prev?.user?.role != next.user?.role ||
          prev?.verificationStatus != next.verificationStatus ||
          prev?.clientMode != next.clientMode) {
        notifyListeners();
      }
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _AuthListenable(ref);
  ref.onDispose(listenable.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) =>
        resolveRedirect(ref.read(authControllerProvider), state.uri.toString()),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/role', builder: (_, _) => const RoleScreen()),
      GoRoute(
        path: '/register',
        builder: (_, s) => RegisterScreen(
          role: s.uri.queryParameters['role'] == 'cook'
              ? UserRole.cook
              : UserRole.user,
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/legal/:doc',
        builder: (_, s) => LegalScreen(
          doc: parseLegalDoc(s.pathParameters['doc']) ?? LegalDoc.terms,
        ),
      ),
      GoRoute(
        path: '/cooks/:cookId',
        builder: (_, s) => CookMenuScreen(cookId: s.pathParameters['cookId']!),
      ),
      GoRoute(path: '/basket', builder: (_, _) => const BasketScreen()),
      GoRoute(path: '/checkout', builder: (_, _) => const CheckoutScreen()),
      GoRoute(
        path: '/cook/verify',
        builder: (_, _) => const VerificationScreen(),
      ),

      // Customer tabs.
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(
          shell: shell,
          tabs: clientTabs,
          banner: const KitchenOrdersBanner(),
        ),
        branches: [
          _branch('/home', const HomeScreen()),
          _branch('/orders', const OrdersScreen()),
          _branch('/cooks', const CooksMapScreen()),
          _branch('/profile', const ProfileScreen()),
        ],
      ),

      // Cook tabs (only reachable once verification is approved).
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => MainShell(shell: shell, tabs: cookTabs),
        branches: [
          _branch('/cook/dashboard', const CookDashboardScreen()),
          _branch('/cook/orders', const CookOrdersScreen()),
          _branch('/cook/menu', const CookMenuManagerScreen()),
          _branch('/cook/profile', const CookProfileScreen()),
        ],
      ),
    ],
  );
});

StatefulShellBranch _branch(String path, Widget screen) => StatefulShellBranch(
  routes: [GoRoute(path: path, builder: (_, _) => screen)],
);

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: AppColors.peachWash,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppLogo(size: 120),
          SizedBox(height: 14),
          BrandLockup(showLogo: false, fontSize: 30),
        ],
      ),
    ),
  );
}
