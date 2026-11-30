typedef Json = Map<String, dynamic>;
typedef UrlResolver = String Function(String path);

Json _m(Object? o) => (o! as Map).cast<String, dynamic>();
List<Json> _l(Object? o) => (o! as List).map(_m).toList();
DateTime _d(Object? o) => DateTime.parse(o! as String).toLocal();

class StaffMe {
  const StaffMe({required this.userId, required this.role, this.username, this.displayName});

  factory StaffMe.fromJson(Json j) => StaffMe(
    userId: j['userId'] as String,
    username: j['username'] as String?,
    displayName: j['displayName'] as String?,
    role: j['role'] as String,
  );

  final String userId;
  final String? username;
  final String? displayName;

  /// MODERATOR or ADMIN.
  final String role;
  bool get isAdmin => role == 'ADMIN';
}

class Stats {
  const Stats(this.openReports, this.openAppeals, this.suspendedUsers, this.actionsToday);

  factory Stats.fromJson(Json j) => Stats(
    j['openReports'] as int,
    j['openAppeals'] as int,
    j['suspendedUsers'] as int,
    j['actionsToday'] as int,
  );

  final int openReports;
  final int openAppeals;
  final int suspendedUsers;
  final int actionsToday;
}

class UserCard {
  const UserCard({
    required this.userId,
    required this.status,
    required this.role,
    required this.openReports,
    required this.createdAt,
    this.username,
    this.displayName,
  });

  factory UserCard.fromJson(Json j) => UserCard(
    userId: j['userId'] as String,
    username: j['username'] as String?,
    displayName: j['displayName'] as String?,
    status: j['status'] as String,
    role: j['role'] as String,
    openReports: j['openReports'] as int,
    createdAt: _d(j['createdAt']),
  );

  final String userId;
  final String? username;
  final String? displayName;

  /// ACTIVE or SUSPENDED.
  final String status;
  final String role;
  final int openReports;
  final DateTime createdAt;

  bool get suspended => status != 'ACTIVE';
  String get label => username == null ? '(no profile yet)' : '@$username';
}

class Photo {
  const Photo(this.url, this.thumbUrl);

  factory Photo.fromJson(Json j, UrlResolver r) => Photo(r(j['url'] as String), r(j['thumbUrl'] as String));

  final String url;
  final String thumbUrl;
}

class TargetPreview {
  const TargetPreview({
    required this.type,
    required this.id,
    required this.media,
    required this.state,
    required this.createdAt,
    this.owner,
    this.text,
    this.postId,
  });

  factory TargetPreview.fromJson(Json j, UrlResolver r) => TargetPreview(
    type: j['type'] as String,
    id: j['id'] as String,
    owner: j['owner'] == null ? null : UserCard.fromJson(_m(j['owner'])),
    text: j['text'] as String?,
    media: _l(j['media']).map((m) => Photo.fromJson(m, r)).toList(),
    postId: j['postId'] as String?,
    state: j['state'] as String,
    createdAt: _d(j['createdAt']),
  );

  /// POST, COMMENT, STORY or USER.
  final String type;
  final String id;
  final UserCard? owner;
  final String? text;
  final List<Photo> media;
  final String? postId;

  /// ACTIVE, REMOVED, DELETED, EXPIRED or SUSPENDED.
  final String state;
  final DateTime createdAt;

  bool get isContent => type != 'USER';
}

class QueueItem {
  const QueueItem(this.target, this.reportCount, this.reasons, this.latestAt);

  factory QueueItem.fromJson(Json j, UrlResolver r) => QueueItem(
    TargetPreview.fromJson(_m(j['target']), r),
    j['reportCount'] as int,
    (j['reasons'] as List).cast<String>(),
    _d(j['latestAt']),
  );

  final TargetPreview target;
  final int reportCount;
  final List<String> reasons;
  final DateTime latestAt;
}

class ReportItem {
  const ReportItem(this.id, this.reporter, this.reason, this.details, this.status, this.createdAt);

  factory ReportItem.fromJson(Json j) => ReportItem(
    j['id'] as String,
    j['reporter'] as String?,
    j['reason'] as String,
    j['details'] as String?,
    j['status'] as String,
    _d(j['createdAt']),
  );

  final String id;
  final String? reporter;
  final String reason;
  final String? details;
  final String status;
  final DateTime createdAt;
}

class ActionItem {
  const ActionItem({
    required this.id,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.reason,
    required this.createdAt,
    this.targetUsername,
    this.moderator,
  });

  factory ActionItem.fromJson(Json j) => ActionItem(
    id: j['id'] as String,
    action: j['action'] as String,
    targetType: j['targetType'] as String,
    targetId: j['targetId'] as String,
    targetUsername: j['targetUsername'] as String?,
    moderator: j['moderator'] as String?,
    reason: j['reason'] as String,
    createdAt: _d(j['createdAt']),
  );

  final String id;
  final String action;
  final String targetType;
  final String targetId;
  final String? targetUsername;
  final String? moderator;
  final String reason;
  final DateTime createdAt;
}

class TargetDetail {
  const TargetDetail(this.target, this.reports, this.actions);

  factory TargetDetail.fromJson(Json j, UrlResolver r) => TargetDetail(
    TargetPreview.fromJson(_m(j['target']), r),
    _l(j['reports']).map(ReportItem.fromJson).toList(),
    _l(j['actions']).map(ActionItem.fromJson).toList(),
  );

  final TargetPreview target;
  final List<ReportItem> reports;
  final List<ActionItem> actions;
}

class UserDetail {
  const UserDetail({
    required this.card,
    required this.phoneMasked,
    required this.accountsOnNumber,
    required this.postsCount,
    required this.followersCount,
    required this.followingCount,
    required this.recentPosts,
    required this.actions,
  });

  factory UserDetail.fromJson(Json j, UrlResolver r) => UserDetail(
    card: UserCard.fromJson(j),
    phoneMasked: j['phoneMasked'] as String,
    accountsOnNumber: j['accountsOnNumber'] as int,
    postsCount: j['postsCount'] as int,
    followersCount: j['followersCount'] as int,
    followingCount: j['followingCount'] as int,
    recentPosts: _l(j['recentPosts']).map((p) => TargetPreview.fromJson(p, r)).toList(),
    actions: _l(j['actions']).map(ActionItem.fromJson).toList(),
  );

  final UserCard card;
  final String phoneMasked;
  final int accountsOnNumber;
  final int postsCount;
  final int followersCount;
  final int followingCount;
  final List<TargetPreview> recentPosts;
  final List<ActionItem> actions;
}

class AppealItem {
  const AppealItem({
    required this.id,
    required this.status,
    required this.message,
    required this.createdAt,
    required this.action,
    required this.target,
    this.decisionNote,
  });

  factory AppealItem.fromJson(Json j, UrlResolver r) => AppealItem(
    id: j['id'] as String,
    status: j['status'] as String,
    message: j['message'] as String,
    createdAt: _d(j['createdAt']),
    decisionNote: j['decisionNote'] as String?,
    action: ActionItem.fromJson(_m(j['action'])),
    target: TargetPreview.fromJson(_m(j['target']), r),
  );

  final String id;
  final String status;
  final String message;
  final DateTime createdAt;
  final String? decisionNote;
  final ActionItem action;
  final TargetPreview target;
}

class AuditPage {
  const AuditPage(this.items, this.nextCursor);

  factory AuditPage.fromJson(Json j) =>
      AuditPage(_l(j['items']).map(ActionItem.fromJson).toList(), j['nextCursor'] as String?);

  final List<ActionItem> items;
  final String? nextCursor;
}

/// One account on the signed-in number (account picker after the code).
class AccountOption {
  const AccountOption(this.userId, this.username, this.displayName, {required this.suspended});

  factory AccountOption.fromJson(Json j) => AccountOption(
    j['userId'] as String,
    j['username'] as String?,
    j['displayName'] as String?,
    suspended: j['suspended'] as bool,
  );

  final String userId;
  final String? username;
  final String? displayName;
  final bool suspended;
}
