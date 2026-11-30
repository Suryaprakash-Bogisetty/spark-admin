import 'package:spark_admin/core/models.dart';

Json _obj(Object? o) => (o! as Map).cast<String, dynamic>();

/// Issue categories (must match the API's IssueCategory).
const issueCategories = [
  'ROADS',
  'DRINKING_WATER',
  'DRAINAGE',
  'ELECTRICITY',
  'GARBAGE',
  'STREETLIGHTS',
  'HEALTH',
  'TRANSPORT',
  'EDUCATION',
  'AGRICULTURE',
  'PUBLIC_SAFETY',
  'OTHER',
];

class Institution {
  const Institution({
    required this.id,
    required this.name,
    required this.department,
    required this.categories,
    required this.locationId,
    required this.active,
    required this.memberCount,
    this.nameTe,
    this.locationName,
  });

  factory Institution.fromJson(Json j) => Institution(
    id: j['id'] as String,
    name: j['name'] as String,
    nameTe: j['nameTe'] as String?,
    department: j['department'] as String,
    categories: (j['categories'] as List).cast<String>(),
    locationId: j['locationId'] as String,
    locationName: j['locationName'] as String?,
    active: j['active'] as bool,
    memberCount: j['memberCount'] as int,
  );

  final String id;
  final String name;
  final String? nameTe;
  final String department;
  final List<String> categories;
  final String locationId;
  final String? locationName;
  final bool active;
  final int memberCount;
}

class PlaceOption {
  const PlaceOption({required this.id, required this.name, required this.type});

  factory PlaceOption.fromJson(Json j) =>
      PlaceOption(id: j['id'] as String, name: j['name'] as String, type: j['type'] as String);

  final String id;
  final String name;
  final String type;
}

class Verification {
  const Verification({
    required this.id,
    required this.designation,
    required this.status,
    required this.createdAt,
    this.username,
    this.displayName,
    this.institution,
    this.proofUrl,
    this.note,
  });

  factory Verification.fromJson(Json j, UrlResolver resolve) => Verification(
    id: j['id'] as String,
    username: j['username'] as String?,
    displayName: j['displayName'] as String?,
    institution: j['institution'] == null ? null : Institution.fromJson(_obj(j['institution'])),
    designation: j['designation'] as String,
    proofUrl: j['proof'] == null ? null : resolve(_obj(j['proof'])['url'] as String),
    status: j['status'] as String,
    note: j['note'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
  );

  final String id;
  final String? username;
  final String? displayName;
  final Institution? institution;
  final String designation;
  final String? proofUrl;
  final String status;
  final String? note;
  final DateTime createdAt;
}

class IssueRow {
  const IssueRow({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.status,
    required this.supportersCount,
    required this.isOverdue,
    required this.isPublic,
    required this.createdAt,
    this.communityName,
    this.institutionName,
  });

  factory IssueRow.fromJson(Json j) => IssueRow(
    id: j['id'] as String,
    category: j['category'] as String,
    title: j['title'] as String,
    description: j['description'] as String,
    status: j['status'] as String,
    supportersCount: j['supportersCount'] as int,
    isOverdue: j['isOverdue'] as bool,
    isPublic: j['isPublic'] as bool,
    communityName: j['communityName'] as String?,
    institutionName: j['institution'] == null ? null : _obj(j['institution'])['name'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
  );

  final String id;
  final String category;
  final String title;
  final String description;
  final String status;
  final int supportersCount;
  final bool isOverdue;
  final bool isPublic;
  final String? communityName;
  final String? institutionName;
  final DateTime createdAt;
}
