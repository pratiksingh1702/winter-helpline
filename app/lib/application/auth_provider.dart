import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/network/dio_client.dart';
import '../data/repositories/auth_repository.dart';

class AuthState {
  final bool loading;
  final String? idToken;
  final String? email;
  final List<String> groups;
  final Map<String, dynamic>? party;

  const AuthState({
    this.loading = false,
    this.idToken,
    this.email,
    this.groups = const [],
    this.party,
  });

  bool get isAuthenticated => idToken != null && idToken!.isNotEmpty;
  bool get isOperator => groups.contains('operator') || groups.contains('admin');
  bool get isNgo => groups.contains('ngo');
  bool get isApprovedNgo => isNgo && party?['verification_status'] == 'APPROVED';
}

final authRepoProvider = Provider<AuthRepository>((ref) => CognitoHttpAuthRepository());

final authRouterListenable = ValueNotifier<int>(0);

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthState(loading: true);
  }

  Future<void> _restore() async {
    final tokens = await ref.read(authRepoProvider).loadStoredTokens();
    if (tokens == null) {
      state = const AuthState(loading: false);
      authRouterListenable.value++;
      return;
    }
    state = AuthState(loading: false, idToken: tokens.idToken);
    await fetchMe();
  }

  Future<void> fetchMe() async {
    if (!state.isAuthenticated) return;
    try {
      final resp = await ref.read(dioProvider).get('/v1/me');
      final data = Map<String, dynamic>.from(resp.data as Map);
      state = AuthState(
        loading: false,
        idToken: state.idToken,
        email: data['email'] as String?,
        groups: (data['groups'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        party: data['party'] as Map<String, dynamic>?,
      );
    } catch (_) {
      state = const AuthState(loading: false);
    }
    authRouterListenable.value++;
  }

  Future<void> signIn(String email, String password) async {
    state = AuthState(loading: true, idToken: state.idToken);
    try {
      final tokens = await ref.read(authRepoProvider).signIn(email, password);
      state = AuthState(loading: false, idToken: tokens.idToken);
      await fetchMe();
    } catch (e) {
      state = const AuthState(loading: false);
      rethrow;
    }
  }

  Future<void> signOut() async {
    await ref.read(authRepoProvider).signOut();
    state = const AuthState(loading: false);
    authRouterListenable.value++;
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

final dioProvider = Provider<Dio>((ref) {
  final repo = ref.read(authRepoProvider);
  return createDioClient(
    getIdToken: () async => ref.read(authProvider).idToken,
    refreshIdToken: () async {
      final refreshed = await repo.refresh();
      return refreshed?.idToken;
    },
  );
});
