import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spark_admin/app.dart';
import 'package:spark_admin/core/api_client.dart';
import 'package:spark_admin/core/config.dart';
import 'package:spark_admin/core/providers.dart';

typedef Handler = (int, Object?) Function(RequestOptions r);

class FakeApi implements HttpClientAdapter {
  final Map<String, Handler> routes = {};
  final List<RequestOptions> requests = [];

  void on(String method, String path, Handler h) => routes['$method $path'] = h;
  void reply(String method, String path, int status, [Object? body]) => on(method, path, (_) => (status, body));
  int count(String method, String path) => requests.where((r) => r.method == method && r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    requests.add(o);
    final h = routes['${o.method} ${o.path}'];
    final (status, body) = h == null
        ? (404, {'error': {'code': 'NOT_FOUND', 'message': 'no route ${o.method} ${o.path}'}})
        : h(o);
    return ResponseBody.fromString(body == null ? '' : jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> owner({String status = 'ACTIVE'}) => {
  'userId': 'u-bad',
  'username': 'baduser',
  'displayName': 'Bad User',
  'status': status,
  'role': 'USER',
  'openReports': 2,
  'createdAt': '2026-11-28T09:00:00+05:30',
};

Map<String, dynamic> target({String state = 'ACTIVE'}) => {
  'type': 'POST',
  'id': 'p-1',
  'owner': owner(),
  'text': 'Buy cheap followers now!!!',
  'media': <Object>[],
  'postId': null,
  'state': state,
  'createdAt': '2026-11-29T10:00:00+05:30',
};

Map<String, dynamic> detail({String state = 'ACTIVE', String reportStatus = 'OPEN'}) => {
  'target': target(state: state),
  'reports': [
    {
      'id': 'r-1',
      'reporter': 'goodcitizen',
      'reason': 'SPAM',
      'details': 'scam link',
      'status': reportStatus,
      'createdAt': '2026-11-29T10:05:00+05:30',
    },
  ],
  'actions': <Object>[],
};

FakeApi signedInStaff() => FakeApi()
  ..reply('GET', '/admin/me', 200, {'userId': 'u-mod', 'username': 'mod', 'displayName': 'Mod', 'role': 'MODERATOR'})
  ..reply('GET', '/admin/stats', 200, {'openReports': 1, 'openAppeals': 0, 'suspendedUsers': 0, 'actionsToday': 3});

Future<ProviderContainer> pumpPortal(WidgetTester tester, FakeApi api, {bool signedIn = true}) async {
  tester.view
    ..physicalSize = const Size(1280, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(
    signedIn ? {'spark_admin.access': 'access', 'spark_admin.refresh': 'refresh-token-00000000001'} : {},
  );
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      configProvider.overrideWithValue(const AppConfig(appEnv: 'test', apiBaseUrl: 'http://api.test')),
      prefsProvider.overrideWithValue(prefs),
      apiClientProvider.overrideWith(
        (ref) => ApiClient(
          baseUrl: 'http://api.test',
          store: TokenStore(prefs),
          adapter: api,
          onSessionEnded: () => ref.read(sessionProvider.notifier).ended(),
        ),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const SparkAdminApp()));
  await tester.pumpAndSettle();
  return container;
}

void main() {
  test('portal redirect rules', () {
    expect(portalRedirect(SessionStatus.signedOut, '/reports'), '/login');
    expect(portalRedirect(SessionStatus.notStaff, '/'), '/denied');
    expect(portalRedirect(SessionStatus.ready, '/login'), '/');
    expect(portalRedirect(SessionStatus.ready, '/users/x'), isNull);
  });

  testWidgets('sign in with a code, then the dashboard', (tester) async {
    final api = signedInStaff()
      ..reply('POST', '/auth/send-otp', 200, {'challengeId': 'c-1', 'devCode': '123456'})
      ..reply('POST', '/auth/verify-otp', 200, {
        'next': 'SIGNED_IN',
        'accessToken': 'a',
        'refreshToken': 'refresh-token-00000000002',
      });
    await pumpPortal(tester, api, signedIn: false);
    expect(find.text('Spark admin'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('phone')), '9876543210');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text('123456'), findsOneWidget, reason: 'dev code filled in');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
    expect(find.text('Open reports'), findsOneWidget);
    expect(find.text('@mod · Moderator'), findsOneWidget);
  });

  testWidgets('a non-staff account is turned away', (tester) async {
    final api = FakeApi()
      ..reply('GET', '/admin/me', 403, {'error': {'code': 'STAFF_ONLY', 'message': 'Only the Spark team can do this'}});
    await pumpPortal(tester, api);
    expect(find.text('This account is not part of the Spark team.'), findsOneWidget);
  });

  testWidgets('queue → item → remove with a reason', (tester) async {
    var removed = false;
    final api = signedInStaff()
      ..reply('GET', '/admin/reports', 200, [
        {'target': target(), 'reportCount': 2, 'reasons': ['SPAM'], 'latestAt': '2026-11-29T10:05:00+05:30'},
      ])
      ..on('GET', '/admin/targets/POST/p-1', (_) => (200, removed ? detail(state: 'REMOVED', reportStatus: 'ACTIONED') : detail()))
      ..on('POST', '/admin/actions', (_) {
        removed = true;
        return (200, detail(state: 'REMOVED', reportStatus: 'ACTIONED'));
      });
    await pumpPortal(tester, api);
    await tester.tap(find.text('Reports').first);
    await tester.pumpAndSettle();
    expect(find.text('2 reports'), findsOneWidget);
    await tester.tap(find.byKey(const Key('queue-p-1')));
    await tester.pumpAndSettle();
    expect(find.text('Buy cheap followers now!!!'), findsOneWidget);
    expect(find.textContaining('scam link\nby @goodcitizen'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason-field')), 'Spam link');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reason-confirm')));
    await tester.pumpAndSettle();

    final body = api.requests.lastWhere((r) => r.path == '/admin/actions').data as Map;
    expect(body, {'action': 'REMOVE_CONTENT', 'targetType': 'POST', 'targetId': 'p-1', 'reason': 'Spam link'});
    expect(find.byKey(const Key('restore')), findsOneWidget);
  });

  testWidgets('appeals can be overturned', (tester) async {
    Map<String, dynamic> appeal(String status) => {
      'id': 'ap-1',
      'status': status,
          'message': 'This was an official notice',
          'createdAt': '2026-11-29T11:00:00+05:30',
          'decisionNote': null,
          'action': {
            'id': 'act-1',
            'action': 'REMOVE_CONTENT',
            'targetType': 'POST',
            'targetId': 'p-1',
            'targetUsername': 'baduser',
            'moderator': 'mod',
            'reason': 'Misinformation',
            'createdAt': '2026-11-29T10:30:00+05:30',
          },
          'target': target(state: 'REMOVED'),
    };
    final api = signedInStaff()
      ..reply('GET', '/admin/appeals', 200, [appeal('OPEN')])
      ..reply('POST', '/admin/appeals/ap-1/decision', 200, appeal('OVERTURNED'));
    await pumpPortal(tester, api);
    await tester.tap(find.text('Appeals').first);
    await tester.pumpAndSettle();
    expect(find.text('Appeal: "This was an official notice"'), findsOneWidget);
    await tester.tap(find.byKey(const Key('overturn-ap-1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reason-field')), 'Confirmed with the ward office');
    await tester.pump();
    await tester.tap(find.byKey(const Key('reason-confirm')));
    await tester.pumpAndSettle();
    final body = api.requests.lastWhere((r) => r.path == '/admin/appeals/ap-1/decision').data as Map;
    expect(body, {'overturn': true, 'note': 'Confirmed with the ward office'});
  });

  const office = {
    'id': 'inst-1',
    'name': 'Addanki Municipality',
    'nameTe': null,
    'department': 'Municipal',
    'categories': ['ROADS'],
    'locationId': 'loc-1',
    'locationName': 'Addanki',
    'active': true,
    'memberCount': 0,
  };

  testWidgets('approve a government employee', (tester) async {
    Map<String, dynamic> request(String status) => {
      'id': 'v-1',
      'userId': 'u-2',
      'username': 'clerk',
      'displayName': 'Clerk',
      'institution': office,
      'designation': 'Sanitary Inspector',
      'proof': null,
      'status': status,
      'note': null,
      'createdAt': '2026-11-29T10:00:00+05:30',
      'decidedAt': null,
    };
    final api = signedInStaff()
      ..reply('GET', '/admin/verifications', 200, [request('PENDING')])
      ..reply('POST', '/admin/verifications/v-1/decision', 200, request('APPROVED'));
    await pumpPortal(tester, api);
    await tester.tap(find.text('Gov staff').first);
    await tester.pumpAndSettle();
    expect(find.text('Sanitary Inspector at Addanki Municipality'), findsOneWidget);
    await tester.tap(find.byKey(const Key('approve-v-1')));
    await tester.pumpAndSettle();
    final body = api.requests.lastWhere((r) => r.path == '/admin/verifications/v-1/decision').data as Map;
    expect(body['approve'], true);
  });

  testWidgets('route an issue that found no office', (tester) async {
    final issue = {
      'id': 'i-1',
      'category': 'HEALTH',
      'title': 'No doctor at the PHC',
      'description': 'Closed since Monday',
      'status': 'SUBMITTED',
      'supportersCount': 4,
      'isOverdue': false,
      'isPublic': false,
      'communityName': 'Addanki',
      'institution': null,
      'createdAt': '2026-11-29T10:00:00+05:30',
    };
    final api = signedInStaff()
      ..reply('GET', '/admin/issues', 200, {
        'items': [issue],
        'nextCursor': null,
      })
      ..reply('GET', '/admin/institutions', 200, [office])
      ..reply('POST', '/admin/issues/i-1/route', 200, {
        ...issue,
        'institution': {'id': 'inst-1', 'name': 'Addanki Municipality'},
      });
    await pumpPortal(tester, api);
    await tester.tap(find.text('Issues').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('route-i-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('route-to-inst-1')));
    await tester.pumpAndSettle();
    final body = api.requests.lastWhere((r) => r.path == '/admin/issues/i-1/route').data as Map;
    expect(body, {'institutionId': 'inst-1'});
  });
}
