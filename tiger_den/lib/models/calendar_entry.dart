import 'package:cloud_firestore/cloud_firestore.dart';
import 'model_utils.dart';

/// 'rsvp' = added automatically when the user RSVPs to an event.
/// 'personal' = something the user added to their own calendar.
enum CalendarEntryType { rsvp, personal }

/// One item on a user's personal calendar.
/// Stored at: users/{userId}/calendar/{id}
/// For RSVP entries, the document ID is the event's ID, so each event
/// can only appear once on someone's calendar.
class CalendarEntry {
  final String id;
  final String? eventId; // null for personal entries
  final String title;
  final DateTime startTime;
  final DateTime endTime;
  final bool allDay;
  final String? location;
  //Type everywhere else is used to signal if its a event or club, i also dont get what the point of this is < (Logan)
  final CalendarEntryType type;
  final int? reminderMinutesBefore;
  final String? color; // e.g. '#4A90E2'

  CalendarEntry({
    required String this.id,
    required String this.title,
    required DateTime this.startTime,
    required DateTime this.endTime,
    String? this.eventId,
    bool this.allDay = false,
    String? this.location,
    CalendarEntryType this.type = CalendarEntryType.personal,
    int? this.reminderMinutesBefore,
    String? this.color,
  });

  factory CalendarEntry.fromDoc(DocumentSnapshot<Map<String, Object?>> doc) {
    Map<String, Object?> d = doc.data() ?? <String, Object?>{};
    return CalendarEntry(
      id: doc.id,
      eventId: d['eventId'] as String?,
      title: d['title'] as String? ?? '',
      startTime: dateFrom(d['startTime']) ?? DateTime.now(),
      endTime: dateFrom(d['endTime']) ?? DateTime.now(),
      allDay: d['allDay'] as bool? ?? false,
      location: d['location'] as String?,
      type: enumFrom(
          CalendarEntryType.values, d['type'], CalendarEntryType.personal),
      reminderMinutesBefore: (d['reminderMinutesBefore'] as num?)?.toInt(),
      color: d['color'] as String?,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'eventId': eventId,
        'title': title,
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(endTime),
        'allDay': allDay,
        'location': location,
        'type': type.name,
        'reminderMinutesBefore': reminderMinutesBefore,
        'color': color,
      };
}
