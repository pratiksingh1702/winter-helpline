import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../application/auth_provider.dart';
import '../../data/models/models.dart';
import '../../presentation/need_help/need_help_screen.dart';
import '../../presentation/ngo/ngo_dashboard_screen.dart';
import '../../presentation/ngo/ngo_login_screen.dart';
import '../../presentation/offer_help/offer_help_screen.dart';
import '../../presentation/onboarding/onboarding_screen.dart';
import '../../presentation/operator/operator_console_screen.dart';
import '../../presentation/public/ngo_profile_screen.dart';
import '../../presentation/public/pin_detail_screen.dart';
import '../../presentation/public/public_screens.dart';

CustomTransitionPage<void> _smoothPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 220),
    reverseTransitionDuration: const Duration(milliseconds: 180),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    refreshListenable: authRouterListenable,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      if ((loc == '/ngo' || loc.startsWith('/ngo/')) && !auth.isAuthenticated) return '/ngo-login';
      return null;
    },
    routes: [
      GoRoute(path: '/', pageBuilder: (c, s) => _smoothPage(s, const OnboardingScreen())),
      GoRoute(path: '/need-help', pageBuilder: (c, s) => _smoothPage(s, const NeedHelpScreen())),
      GoRoute(
        path: '/ticket/:id',
        pageBuilder: (c, s) => _smoothPage(
          s,
          TicketStatusScreen(
            ticketId: s.pathParameters['id']!,
            token: s.uri.queryParameters['token'] ?? '',
          ),
        ),
      ),
      GoRoute(path: '/offer-help', pageBuilder: (c, s) => _smoothPage(s, const OfferHelpScreen())),
      GoRoute(path: '/ngo-login', pageBuilder: (c, s) => _smoothPage(s, const NgoLoginScreen())),
      GoRoute(path: '/ngo', pageBuilder: (c, s) => _smoothPage(s, const NgoDashboardScreen())),
      GoRoute(path: '/operator', pageBuilder: (c, s) => _smoothPage(s, const OperatorConsoleScreen())),
      GoRoute(path: '/campaigns', pageBuilder: (c, s) => _smoothPage(s, const CampaignsScreen())),
      GoRoute(path: '/ngos', pageBuilder: (c, s) => _smoothPage(s, const NgoTransparencyScreen())),
      GoRoute(
        path: '/ngos/:id',
        pageBuilder: (c, s) => _smoothPage(
          s,
          NgoProfileDetailScreen(
            partyId: s.pathParameters['id']!,
            initialProfile: s.extra is NgoPublicProfile ? s.extra as NgoPublicProfile : null,
          ),
        ),
      ),
      GoRoute(
        path: '/pins/:id',
        pageBuilder: (c, s) => _smoothPage(
          s,
          PinDetailScreen(
            pinId: s.pathParameters['id']!,
            initialPin: s.extra is MapPinItem ? s.extra as MapPinItem : null,
          ),
        ),
      ),
    ],
  );
});
