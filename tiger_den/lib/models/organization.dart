import 'package:cloud_firestore/cloud_firestore.dart';
import 'model_utils.dart';

/// Roles a person can have inside an organization.
enum OrgRole { owner, admin, member }

/// Whether someone is a full member or still waiting for approval.
enum MemberStatus { active, pending }

/// A club / organization. Publicly visible, but owned by a user.
/// Stored at: organizations/{id}
class Organization {
  final String id;
  final String name;
  final String description;
  final String category;
  final List<String> tags;
  final String? logoUrl;
  final String? bannerUrl;
  final String? contactEmail;

  /// e.g. {'instagram': 'https://...', 'discord': 'https://...'}
  final Map<String, String> socialLinks;

  /// e.g. {'day': 'Tuesday', 'time': '6:00 PM', 'location': 'Room 204'}
  final Map<String, String> meetingInfo;

  final String ownerId;
  final List<String> adminIds;
  final int memberCount;
  final bool isPublic;
  final bool requiresApproval;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Organization({
    required String this.id,
    required String this.name,
    required String this.ownerId,
    String this.description = '',
    String this.category = '',
    List<String> this.tags = const <String>[],
    String? this.logoUrl,
    String? this.bannerUrl,
    String? this.contactEmail,
    Map<String, String> this.socialLinks = const <String, String>{},
    Map<String, String> this.meetingInfo = const <String, String>{},
    List<String> this.adminIds = const <String>[],
    int this.memberCount = 0,
    bool this.isPublic = true,
    bool this.requiresApproval = false,
    DateTime? this.createdAt,
    DateTime? this.updatedAt,
  });

  factory Organization.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return Organization(
      id: doc.id,
      name: d['name'] as String? ?? '',
      description: d['description'] as String? ?? '',
      category: d['category'] as String? ?? '',
      tags: stringList(d['tags']),
      logoUrl: d['logoUrl'] as String?,
      bannerUrl: d['bannerUrl'] as String?,
      contactEmail: d['contactEmail'] as String?,
      socialLinks: stringMap(d['socialLinks']),
      meetingInfo: stringMap(d['meetingInfo']),
      ownerId: d['ownerId'] as String? ?? '',
      adminIds: stringList(d['adminIds']),
      memberCount: (d['memberCount'] as num?)?.toInt() ?? 0,
      isPublic: d['isPublic'] as bool? ?? true,
      requiresApproval: d['requiresApproval'] as bool? ?? false,
      createdAt: dateFrom(d['createdAt']),
      updatedAt: dateFrom(d['updatedAt']),
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'name': name,
        'description': description,
        'category': category,
        'tags': tags,
        'logoUrl': logoUrl,
        'bannerUrl': bannerUrl,
        'contactEmail': contactEmail,
        'socialLinks': socialLinks,
        'meetingInfo': meetingInfo,
        'ownerId': ownerId,
        'adminIds': adminIds,
        'memberCount': memberCount,
        'isPublic': isPublic,
        'requiresApproval': requiresApproval,
      };
}

/// One person inside a club.
/// Stored at: organizations/{orgId}/members/{userId}
class OrgMember {
  final String userId;
  final OrgRole role;
  final String displayName;
  final MemberStatus status;
  final DateTime? joinedAt;

  OrgMember({
    required String this.userId,
    required String this.displayName,
    OrgRole this.role = OrgRole.member,
    MemberStatus this.status = MemberStatus.active,
    DateTime? this.joinedAt,
  });

  factory OrgMember.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return OrgMember(
      userId: doc.id,
      displayName: d['displayName'] as String? ?? '',
      role: enumFrom(OrgRole.values, d['role'], OrgRole.member),
      status: enumFrom(MemberStatus.values, d['status'], MemberStatus.active),
      joinedAt: dateFrom(d['joinedAt']),
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'displayName': displayName,
        'role': role.name,
        'status': status.name,
      };
}

/// The user's side of a membership (the "My Clubs" list).
/// Stored at: users/{userId}/memberships/{orgId}
class Membership {
  final String orgId;
  final String orgName;
  final OrgRole role;

  /// 'pending' while waiting for a club admin to approve the join request.
  final MemberStatus status;
  final DateTime? joinedAt;

  Membership({
    required String this.orgId,
    required String this.orgName,
    OrgRole this.role = OrgRole.member,
    MemberStatus this.status = MemberStatus.active,
    DateTime? this.joinedAt,
  });

  factory Membership.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return Membership(
      orgId: doc.id,
      orgName: d['orgName'] as String? ?? '',
      role: enumFrom(OrgRole.values, d['role'], OrgRole.member),
      status: enumFrom(MemberStatus.values, d['status'], MemberStatus.active),
      joinedAt: dateFrom(d['joinedAt']),
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'orgName': orgName,
        'role': role.name,
        'status': status.name,
      };
}
