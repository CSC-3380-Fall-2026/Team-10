import 'package:cloud_firestore/cloud_firestore.dart';
import 'model_utils.dart';

//To avoid issues and bugs, capacity will remain and act as max capacity. minCapacity is minium capcity

enum EventVisibility { public, membersOnly }

enum EventStatus { scheduled, cancelled, completed }

enum RsvpStatus { going, interested, notGoing }

/// Where an event happens. Saved as a nested map inside the event.
class EventLocation {
  final String name;
  final String? address;
  final GeoPoint? geo; // latitude/longitude, for maps later
  final bool isVirtual;
  final String? meetingUrl; // Zoom/Teams link if virtual

  EventLocation({
    required String this.name,
    String? this.address,
    GeoPoint? this.geo,
    bool this.isVirtual = false,
    String? this.meetingUrl,
  });

  factory EventLocation.fromMap(Object? raw) {
    final Map<String, Object?> m = objectMap(raw); 
    return EventLocation(
      name: m['name'] as String? ?? '',
      address: m['address'] as String?,
      geo: m['geo'] is GeoPoint ? m['geo'] as GeoPoint : null,
      isVirtual: m['isVirtual'] as bool? ?? false,
      meetingUrl: m['meetingUrl'] as String?,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'name': name,
        'address': address,
        'geo': geo,
        'isVirtual': isVirtual,
        'meetingUrl': meetingUrl,
      };

}

/// An event. Publicly visible, but owned by the user in [createdBy]
/// and (optionally) belonging to an organization.
/// Stored at: events/{id}
class Event {
  final String id;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final String? imageUrl;

  /// Null if a user is hosting this on their own, not through a club.
  final String? organizationId;
  final String? organizationName;

  final String createdBy;
  final List<String> hostIds;

  final DateTime startTime;
  final DateTime endTime;
  final bool allDay;
  final String timezone;

  final EventLocation location;

  /// Null means unlimited.
  final int? capacity;
  ///Null means no min
  final int? minCapacity;
  final int attendeeCount;

  final EventVisibility visibility;
  final EventStatus status;

  /// Optional, e.g. 'weekly'. Fine to ignore for the first version.
  final String? recurrence;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  Event({
    required String this.id,
    required String this.title,
    required String this.createdBy,
    required DateTime this.startTime,
    required DateTime this.endTime,
    required EventLocation this.location,
    String this.description = '',
    String this.category = '',
    List<String> this.tags = const <String>[],
    String? this.imageUrl,
    String? this.organizationId,
    String? this.organizationName,
    List<String> this.hostIds = const <String>[],
    bool this.allDay = false,
    String this.timezone = 'America/Chicago',
    int? this.capacity,
    int? this.minCapacity,
    int this.attendeeCount = 0,
    EventVisibility this.visibility = EventVisibility.public,
    EventStatus this.status = EventStatus.scheduled,
    String? this.recurrence,
    DateTime? this.createdAt,
    DateTime? this.updatedAt,
  });

  factory Event.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return Event(
      id: doc.id,
      title: d['title'] as String? ?? '' ,
      description: d['description'] as String? ?? '',
      category: d['category'] as String? ?? '',
      tags: stringList(d['tags']),
      imageUrl: d['imageUrl'] as String?,
      organizationId: d['organizationId'] as String?,
      organizationName: d['organizationName'] as String?,
      createdBy: d['createdBy'] as String? ?? '',
      hostIds: stringList(d['hostIds']),
      startTime: dateFrom(d['startTime']) ?? DateTime.now(),
      endTime: dateFrom(d['endTime']) ?? DateTime.now(),
      allDay: d['allDay'] as bool? ?? false,
      timezone: d['timezone'] as String? ?? 'America/Chicago',
      location: EventLocation.fromMap(d['location']),
      capacity: (d['capacity'] as num?)?.toInt(),  //in case a double is returned so it doesnt break
      minCapacity: (d['minCapacity'] as num?)?.toInt(),
      attendeeCount: (d['attendeeCount'] as num?)?.toInt() ?? 0,
      visibility: enumFrom(
          EventVisibility.values, d['visibility'], EventVisibility.public),
      status: enumFrom(EventStatus.values, d['status'], EventStatus.scheduled),
      recurrence: d['recurrence'] as String?,
      createdAt: dateFrom(d['createdAt']),
      updatedAt: dateFrom(d['updatedAt']),
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'title': title,
        'description': description,
        'category': category,
        'tags': tags,
        'imageUrl': imageUrl,
        'organizationId': organizationId,
        'organizationName': organizationName,
        'createdBy': createdBy,
        'hostIds': hostIds,
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(endTime),
        'allDay': allDay,
        'timezone': timezone,
        'location': location.toMap(),
        'capacity': capacity,
        'minCapacity': minCapacity,
        'attendeeCount': attendeeCount,
        'visibility': visibility.name,
        'status': status.name,
        'recurrence': recurrence,
      };
}

/// One RSVP on an event.
/// Stored at: events/{eventId}/attendees/{userId}
class Attendee {
  final String userId;
  final String displayName;
  final RsvpStatus status;
  final DateTime? rsvpAt;

  Attendee({
    required String this.userId,
    required String this.displayName,
    RsvpStatus this.status = RsvpStatus.going,
    DateTime? this.rsvpAt,
  });

  factory Attendee.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    final Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return Attendee(
      userId: doc.id,
      displayName: d['displayName'] as String? ?? '',
      status: enumFrom(RsvpStatus.values, d['status'], RsvpStatus.going),
      rsvpAt: dateFrom(d['rsvpAt']),
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'displayName': displayName,
        'status': status.name,
      };
}
