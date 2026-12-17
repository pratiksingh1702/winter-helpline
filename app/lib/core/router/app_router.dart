import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../presentation/need_help/need_help_screen.dart';
import '../../presentation/ngo/ngo_dashboard_screen.dart';
import '../../presentation/offer_help/offer_help_screen.dart';
import '../../presentation/onboarding/onboarding_screen.dart';
import '../../presentation/operator/operator_console_screen.dart';
import '../../presentation/public/public_screens.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    refreshListenable: authRouterListenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      if ((loc == '/ngo' || loc.startsWith('/ngo/')) && !auth.isAuthenticated) return '/';
      if ((loc == '/operator' || loc.startsWith('/operator/')) && (!auth.isAuthenticated || !auth.isOperator)) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: '/need-help', builder: (context, state) => const NeedHelpScreen()),
      GoRoute(
        path: '/ticket/:id',
        builder: (context, state) => TicketStatusScreen(
          ticketId: state.pathParameters['id']!,
          token: state.uri.queryParameters['token'] ?? '',
        ),
      ),
      GoRoute(path: '/offer-help', builder: (context, state) => const OfferHelpScreen()),
      GoRoute(path: '/ngo', builder: (context, state) => const NgoDashboardScreen()),
      GoRoute(path: '/operator', builder: (context, state) => const OperatorConsoleScreen()),
      GoRoute(path: '/campaigns', builder: (context, state) => const CampaignsScreen()),
      GoRoute(path: '/ngos', builder: (context, state) => const NgoTransparencyScreen()),
    ],
  );
});
