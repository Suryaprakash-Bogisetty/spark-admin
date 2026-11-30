import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spark_admin/core/admin_api.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/config.dart';
import 'package:spark_admin/core/models.dart';

final configProvider = Provider<AppConfig>((ref) => throw UnimplementedError('configProvider'));
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider'));

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(
    baseUrl: ref.watch(configProvider).apiBaseUrl,
    store: TokenStore(ref.watch(prefsProvider)),
    onSessionEnded: () => ref.read(sessionProvider.notifier).ended(),
  ),
);

final adminApiProvider = Provider<AdminApi>((ref) => AdminApi(ref.watch(apiClientProvider)));

enum SessionStatus { loading, offline, signedOut, notStaff, ready }

class StaffSession {
  const StaffSession(this.status, {this.me, this.message});

  final SessionStatus status;
  final StaffMe? me;
  final String? message;
}

final sessionProvider = NotifierProvider<SessionController, StaffSession>(SessionController.new);

/// Signed in as Spark staff? Re-checked with `GET /admin/me` on start and after sign-in.
class SessionController extends Notifier<StaffSession> {
  @override
  StaffSession build() {
    unawaited(Future.microtask(check));
    return const StaffSession(SessionStatus.loading);
  }

  Future<void> check() async {
    final client = ref.read(apiClientProvider);
    if (client.store.accessToken == null) {
      state = const StaffSession(SessionStatus.signedOut);
      return;
    }
    state = const StaffSession(SessionStatus.loading);
    try {
      state = StaffSession(SessionStatus.ready, me: await ref.read(adminApiProvider).me());
    } on ApiException catch (e) {
      if (e.code == 'STAFF_ONLY') {
        state = const StaffSession(SessionStatus.notStaff);
      } else if (e.code == 'NETWORK_ERROR') {
        state = StaffSession(SessionStatus.offline, message: e.message);
      } else {
        await client.store.clear();
        state = StaffSession(SessionStatus.signedOut, message: e.message);
      }
    }
  }

  Future<void> signOut() async {
    await ref.read(adminApiProvider).logout();
    state = const StaffSession(SessionStatus.signedOut);
  }

  void ended() => state = const StaffSession(SessionStatus.signedOut, message: 'Signed out. Please sign in again.');
}
