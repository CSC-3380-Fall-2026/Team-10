import 'package:cloud_firestore/cloud_firestore.dart';

/// Small helpers shared by all the model classes.
/// Firestore gives data back as loosely-typed maps, so these
/// convert values safely into proper Dart types.

/// Firestore stores dates as 'Timestamp'. This turns one into a Dart DateTime.
DateTime? dateFrom(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

/// Turns a stored string like "going" back into an enum value like RsvpStatus.going.
///If the value is missing or unrecognized, returns [fallback] instead of crashing.
T enumFrom<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final T v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// Safely reads a list of strings (tags, adminIds).
List<String> stringList(Object? value) => value is List
    ? value
          .where((Object? e) => e != null)
          .map<String>((Object? e) => e.toString())
          .toList()
    : <String>[];

/// Safely reads a map of strings (socialLinks).
Map<String, String> stringMap(Object? value) => value is Map
    ? value.map<String, String>(
        (Object? k, Object? v) => MapEntry<String, String>(
          k.toString(),
          v == null ? '' : v.toString(),
        ),
      )
    : <String, String>{};

///Safely reads a nested map (an event's location).
Map<String, Object?> objectMap(Object? value) =>
    value is Map ? Map<String, Object?>.from(value) : <String, Object?>{};
