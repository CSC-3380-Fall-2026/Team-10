import 'package:cloud_firestore/cloud_firestore.dart';
import 'model_utils.dart';

/// One user of the app.
/// Stored at: users/{id}
/// The document ID is the user's Firebase Auth UID, so a user's login
/// and their profile always share the same ID.
class AppUser {
  final String id;
  final String email;
  final String username;
  final String displayName;
  final String firstName;
  final String lastName;
  final String? profilePhotoUrl;
  final String bio;
  final String? phone;
  final String? major;
  final int? gradYear;
  final List<String> interests;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  AppUser({
    required String this.id,
    required String this.email,
    required String this.username,
    required String this.displayName,
    String this.firstName = '',
    String this.lastName = '',
    String? this.profilePhotoUrl,
    String this.bio = '',
    String? this.phone,
    String? this.major,
    int? this.gradYear,
    List<String> this.interests = const <String>[],
    DateTime? this.createdAt,
    DateTime? this.updatedAt,
  });

  /// Builds an AppUser from a document read out of Firestore.
  factory AppUser.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return AppUser(
      id: doc.id,
      email: d['email'] as String? ?? '',
      username: d['username'] as String? ?? '',
      displayName: d['displayName'] as String? ?? '',
      firstName: d['firstName'] as String? ?? '',
      lastName: d['lastName'] as String? ?? '',
      profilePhotoUrl: d['profilePhotoUrl'] as String?,
      bio: d['bio'] as String? ?? '',
      phone: d['phone'] as String?,
      major: d['major'] as String?,
      gradYear: (d['gradYear'] as num?)?.toInt(),
      interests: stringList(d['interests']),
      createdAt: dateFrom(d['createdAt']),
      updatedAt: dateFrom(d['updatedAt']),
    );
  }

  /// Converts this user into a map Firestore can save.
  /// (The id is not included because it's the document's name, not a field.)
  Map<String, Object?> toMap() => <String, Object?>{
        'email': email,
        'username': username,
        'displayName': displayName,
        'firstName': firstName,
        'lastName': lastName,
        'profilePhotoUrl': profilePhotoUrl,
        'bio': bio,
        'phone': phone,
        'major': major,
        'gradYear': gradYear,
        'interests': interests,
      };
}
