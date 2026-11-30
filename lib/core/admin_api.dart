import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/civic_models.dart';
import 'package:spark_admin/core/models.dart';

/// Result of the sign-in code: tokens saved, or an account choice (several accounts on the number).
sealed class SignInStep {
  const SignInStep();
}

class SignedIn extends SignInStep {
  const SignedIn();
}

class PickAccount extends SignInStep {
  const PickAccount(this.selectionToken, this.accounts);

  final String selectionToken;
  final List<AccountOption> accounts;
}

/// The calls the portal makes: sign-in (same OTP flow as the app) and `/admin/*`.
class AdminApi {
  AdminApi(this.client);

  final ApiClient client;

  Json _m(Object? o) => (o! as Map).cast<String, dynamic>();
  List<Json> _l(Object? o) => (o! as List).map(_m).toList();

  // --- sign-in ------------------------------------------------------------

  /// Returns (challengeId, devCode). devCode is set only on development servers.
  Future<(String, String?)> sendOtp(String phone) async {
    final j = _m(await client.post('/auth/send-otp', auth: false, body: {'countryCode': '+91', 'phoneNumber': phone}));
    return (j['challengeId'] as String, j['devCode'] as String?);
  }

  Future<SignInStep> verifyOtp(String challengeId, String code) async {
    final j = _m(
      await client.post(
        '/auth/verify-otp',
        auth: false,
        body: {'challengeId': challengeId, 'code': code, 'deviceName': 'Spark admin portal'},
      ),
    );
    if (j['next'] == 'CHOOSE_ACCOUNT') {
      final choice = _m(j['accountChoice']);
      return PickAccount(
        choice['selectionToken'] as String,
        _l(choice['accounts']).map(AccountOption.fromJson).toList(),
      );
    }
    await client.store.save(j['accessToken'] as String, j['refreshToken'] as String);
    return const SignedIn();
  }

  Future<void> selectAccount(String selectionToken, String userId) async {
    final j = _m(
      await client.post(
        '/auth/select-account',
        auth: false,
        body: {'selectionToken': selectionToken, 'userId': userId, 'deviceName': 'Spark admin portal'},
      ),
    );
    await client.store.save(j['accessToken'] as String, j['refreshToken'] as String);
  }

  Future<void> logout() async {
    try {
      await client.post('/auth/logout');
    } on ApiException {
      // already signed out
    }
    await client.store.clear();
  }

  // --- admin --------------------------------------------------------------

  Future<StaffMe> me() async => StaffMe.fromJson(_m(await client.get('/admin/me')));

  Future<Stats> stats() async => Stats.fromJson(_m(await client.get('/admin/stats')));

  Future<List<QueueItem>> queue(String status) async =>
      _l(await client.get('/admin/reports', query: {'status': status}))
          .map((j) => QueueItem.fromJson(j, client.resolve))
          .toList();

  Future<TargetDetail> target(String type, String id) async =>
      TargetDetail.fromJson(_m(await client.get('/admin/targets/$type/$id')), client.resolve);

  Future<TargetDetail> act(String action, String type, String id, String reason) async => TargetDetail.fromJson(
    _m(
      await client.post(
        '/admin/actions',
        body: {'action': action, 'targetType': type, 'targetId': id, 'reason': reason},
      ),
    ),
    client.resolve,
  );

  Future<List<UserCard>> findUsers(String q) async =>
      _l(await client.get('/admin/users', query: {'q': q})).map(UserCard.fromJson).toList();

  Future<UserDetail> user(String id) async =>
      UserDetail.fromJson(_m(await client.get('/admin/users/$id')), client.resolve);

  Future<UserDetail> setRole(String id, String role) async =>
      UserDetail.fromJson(_m(await client.put('/admin/users/$id/role', body: {'role': role})), client.resolve);

  Future<List<AppealItem>> appeals(String status) async =>
      _l(await client.get('/admin/appeals', query: {'status': status}))
          .map((j) => AppealItem.fromJson(j, client.resolve))
          .toList();

  Future<AppealItem> decideAppeal(String id, {required bool overturn, required String note}) async =>
      AppealItem.fromJson(
        _m(await client.post('/admin/appeals/$id/decision', body: {'overturn': overturn, 'note': note})),
        client.resolve,
      );

  Future<AuditPage> audit({String? cursor}) async =>
      AuditPage.fromJson(_m(await client.get('/admin/audit', query: {'cursor': cursor})));

  // --- government offices, employee verification, civic issues -------------

  Future<List<Institution>> institutions({String? q}) async =>
      _l(await client.get('/admin/institutions', query: {'q': q})).map(Institution.fromJson).toList();

  Future<Institution> saveInstitution({
    required String name,
    required String department,
    required List<String> categories,
    required String locationId,
    required bool active,
    String? id,
    String? nameTe,
  }) async {
    final body = {
      'name': name,
      'nameTe': nameTe,
      'department': department,
      'categories': categories,
      'locationId': locationId,
      'active': active,
    };
    final data = id == null
        ? await client.post('/admin/institutions', body: body)
        : await client.put('/admin/institutions/$id', body: body);
    return Institution.fromJson(_m(data));
  }

  Future<List<PlaceOption>> searchPlaces(String q) async =>
      _l(await client.get('/locations/search', query: {'q': q})).map(PlaceOption.fromJson).toList();

  Future<List<Verification>> verifications(String status) async =>
      _l(await client.get('/admin/verifications', query: {'status': status}))
          .map((j) => Verification.fromJson(j, client.resolve))
          .toList();

  Future<Verification> decideVerification(String id, {required bool approve, String? note}) async =>
      Verification.fromJson(
        _m(await client.post('/admin/verifications/$id/decision', body: {'approve': approve, 'note': note})),
        client.resolve,
      );

  /// [filter]: unrouted, overdue or all.
  Future<List<IssueRow>> issues(String filter) async =>
      _l(_m(await client.get('/admin/issues', query: {'filter': filter}))['items']).map(IssueRow.fromJson).toList();

  Future<IssueRow> routeIssue(String id, String institutionId) async =>
      IssueRow.fromJson(_m(await client.post('/admin/issues/$id/route', body: {'institutionId': institutionId})));
}
