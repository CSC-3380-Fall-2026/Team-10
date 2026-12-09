import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/event.dart';
import '../models/organization.dart';
import '../services/firestore_service.dart';
import '../services/search_service.dart';

/// Labeled test clubs and events for trying out search and its filters.

/// Everything here is linked to the seed test users (User A to User E, from seed_data.dart), starts with "TEST:" and has a description starting with
/// "TEST CLUB:" or "TEST EVENT:", so it's easy to tell apart from real data.

/// This has Two jobs:
//   - [indexExistingTestData] adds the clubs and events that are already in Firebase with a "TEST" description (like the seed data) to search.
//     Firebase doesn't add things to search on its own, so this is needed for anything that wasn't made through the app's forms.

///   - [addTestData] adds 6 clubs and 12 events with different categories, tags, dates, a virtual event, an all-day event and a cancelled event,
//     then adds them to search. Safe to run again: it reuses anything with the same name or title and moves the event dates back into the coming weeks.
class TestSearchData {
  TestSearchData({FirestoreService? firestoreService})
    : _db = firestoreService ?? FirestoreService();

  final FirestoreService _db;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final SearchService _search = SearchService();

  // adds existing TEST data to search

  /// adds every club and event whose description starts with "TEST" to search. Returns how many were added.
  Future<int> indexExistingTestData(void Function(String) log) async {
    int count = 0;

    final QuerySnapshot<Map<String, Object?>> clubs = await _firestore
        .collection('organizations')
        .get();
    for (final QueryDocumentSnapshot<Map<String, Object?>> doc in clubs.docs) {
      final Organization club = Organization.fromDoc(doc);
      if (!club.description.startsWith('TEST')) continue;
      if (await _indexClub(club)) {
        count++;
        log('Added to search: ${club.name}');
      }
    }

    final QuerySnapshot<Map<String, Object?>> events = await _firestore
        .collection('events')
        .get();
    for (final QueryDocumentSnapshot<Map<String, Object?>> doc in events.docs) {
      final Event event = Event.fromDoc(doc);
      if (!event.description.startsWith('TEST')) continue;
      // Members-only events are kept out of search, like in the app
      if (event.visibility != EventVisibility.public) continue;
      if (await _indexEvent(event)) {
        count++;
        log('Added to search: ${event.title}');
      }
    }

    log('$count existing test items added to search');
    return count;
  }

  // adds new TEST data

  Future<void> addTestData(void Function(String) log) async {
    final Map<String, AppUser> users = <String, AppUser>{};
    for (final String letter in <String>['a', 'b', 'c', 'd', 'e']) {
      final AppUser? user = await _db.getUser('test_user_$letter');
      if (user == null) {
        log(
          'test_user_$letter is missing. Run the seed data first '
          '(see seed_data.dart).',
        );
        return;
      }
      users[letter] = user;
    }
    final AppUser a = users['a']!;
    final AppUser b = users['b']!;
    final AppUser c = users['c']!;
    final AppUser d = users['d']!;
    final AppUser e = users['e']!;
    log('Found test users A to E');

    // clubs
    final Organization robotics = await _club(
      owner: a,
      name: 'TEST: Tiger Robotics Society',
      description:
          'Build and program robots for regional competitions. '
          'No experience needed. Owner: User A.',
      category: 'Academic',
      tags: <String>['Technology and Engineering', 'Workshop', 'On Campus'],
      day: 'Thursday',
      time: '6:00 PM',
      location: 'Patrick F. Taylor Hall, Room 1200',
      requiresApproval: false,
    );
    final Organization volunteers = await _club(
      owner: b,
      name: 'TEST: Bayou Volunteers',
      description:
          'Weekend service projects around Baton Rouge. '
          'Owner: User B.',
      category: 'Service & Volunteer',
      tags: <String>['Volunteer', 'Public Outreach/Community', 'Off Campus'],
      day: 'Saturday',
      time: '9:00 AM',
      location: 'Meets at the Student Union steps',
      requiresApproval: false,
    );
    final Organization aCappella = await _club(
      owner: c,
      name: 'TEST: Purple Notes A Cappella',
      description:
          'Auditioned a cappella group that performs on campus '
          'every semester. Approval needed to join. Owner: User C.',
      category: 'Arts & Performance',
      tags: <String>['Music', 'Performing Arts'],
      day: 'Tuesday',
      time: '8:00 PM',
      location: 'Music & Dramatic Arts Building, Room 105',
      requiresApproval: true,
    );
    final Organization esports = await _club(
      owner: d,
      name: 'TEST: LSU Esports League',
      description:
          'Casual and competitive gaming nights and tournaments. '
          'Owner: User D.',
      category: 'Hobby & Interest',
      tags: <String>['Digital Gaming', 'Social'],
      day: 'Friday',
      time: '6:00 PM',
      location: 'Student Union Gaming Lounge',
      requiresApproval: false,
    );
    final Organization preLaw = await _club(
      owner: e,
      name: 'TEST: Pre-Law Society',
      description:
          'Guest speakers, LSAT prep and law school application '
          'help. Approval needed to join. Owner: User E.',
      category: 'Professional',
      tags: <String>['Career Development', 'Lecture'],
      day: 'Monday',
      time: '5:00 PM',
      location: 'Law Center, Room 202',
      requiresApproval: true,
    );
    final Organization international = await _club(
      owner: a,
      name: 'TEST: International Student Association',
      description:
          'A home for international students and anyone who loves '
          'other cultures. Owner: User A.',
      category: 'Cultural',
      tags: <String>['Cultural', 'Social', 'Culinary Arts'],
      day: 'Wednesday',
      time: '6:30 PM',
      location: 'International Cultural Center',
      requiresApproval: false,
    );
    final List<Organization> clubs = <Organization>[
      robotics,
      volunteers,
      aCappella,
      esports,
      preLaw,
      international,
    ];
    log('6 test clubs ready');

    // A few members, so member counts aren't all 1
    await _db.joinOrganization(robotics, c);
    await _db.joinOrganization(robotics, d);
    await _db.joinOrganization(volunteers, a);
    await _db.joinOrganization(esports, b);
    await _db.joinOrganization(esports, e);
    await _db.joinOrganization(international, b);
    await _db.joinOrganization(aCappella, e); // stays pending
    log('Test club members added');

    // Events
    final List<Event> events = <Event>[
      await _event(
        creator: a,
        club: robotics,
        title: 'TEST: Robot Build Night',
        description:
            'Help build this year\'s competition robot. '
            'Tools and pizza provided.',
        tags: <String>['Technology and Engineering', 'Workshop', 'On Campus'],
        daysFromToday: 3,
        startHour: 18,
        endHour: 21,
        place: 'Patrick F. Taylor Hall, Room 1200',
        capacity: 25,
      ),
      await _event(
        creator: b,
        club: volunteers,
        title: 'TEST: Park Cleanup Day',
        description:
            'Pick up litter and plant flowers at a local park. '
            'Gloves and water provided.',
        tags: <String>['Volunteer', 'The Outdoors and Nature', 'Off Campus'],
        daysFromToday: 6,
        startHour: 9,
        endHour: 12,
        place: 'City Park, Baton Rouge',
      ),
      await _event(
        creator: c,
        club: aCappella,
        title: 'TEST: Winter A Cappella Showcase',
        description: 'Our end-of-semester concert. Free and open to everyone.',
        tags: <String>['Music', 'Performing Arts', 'Social'],
        daysFromToday: 10,
        startHour: 19,
        endHour: 21,
        place: 'Union Theater',
      ),
      await _event(
        creator: d,
        club: esports,
        title: 'TEST: Smash Bros Tournament',
        description:
            'Double elimination bracket. Bring your own controller '
            'if you have one.',
        tags: <String>['Digital Gaming', 'Social', 'On Campus'],
        daysFromToday: 5,
        startHour: 18,
        endHour: 22,
        place: 'Student Union Gaming Lounge',
        capacity: 32,
      ),
      await _event(
        creator: e,
        club: preLaw,
        title: 'TEST: LSAT Info Session',
        description:
            'Online session on how the LSAT works and how to '
            'start studying.',
        tags: <String>['Career Development', 'Lecture', 'Virtual'],
        daysFromToday: 4,
        startHour: 17,
        endHour: 18,
        place: 'Online',
        meetingUrl: 'https://example.com/test-lsat-session',
      ),
      await _event(
        creator: a,
        club: international,
        title: 'TEST: Global Food Fair',
        description:
            'Food from over 20 countries, made by our members. '
            'Proceeds go to our scholarship fund.',
        tags: <String>['Cultural', 'Culinary Arts', 'Fundraiser', 'On Campus'],
        daysFromToday: 12,
        startHour: 11,
        endHour: 14,
        place: 'Parade Ground',
      ),
      await _event(
        creator: c,
        title: 'TEST: Pickup Basketball',
        description: 'Casual 5 on 5. All skill levels welcome.',
        tags: <String>['Team Sport', 'Physical Activity'],
        daysFromToday: 2,
        startHour: 16,
        endHour: 18,
        place: 'UREC Basketball Courts',
      ),
      await _event(
        creator: e,
        title: 'TEST: Board Game Hangout',
        description: 'Bring a game or play one of ours. Snacks welcome.',
        tags: <String>['Traditional/Analog/Physical Games', 'Social'],
        daysFromToday: 1,
        startHour: 19,
        endHour: 22,
        place: 'Middleton Library, Room 141',
      ),
      await _event(
        creator: b,
        title: 'TEST: Resume Review Workshop',
        description:
            'Bring a printed resume and get feedback from '
            'upperclassmen.',
        tags: <String>[
          'Career Development',
          'Workshop',
          'For Undergraduate Students',
        ],
        daysFromToday: 7,
        startHour: 15,
        endHour: 16,
        endMinute: 30,
        place: 'Career Center',
      ),
      await _event(
        creator: d,
        title: 'TEST: Sunrise Yoga',
        description: 'Gentle yoga by the lake. Bring a mat or towel.',
        tags: <String>[
          'Wellness and Health',
          'Physical Activity',
          'The Outdoors and Nature',
        ],
        daysFromToday: 8,
        startHour: 7,
        endHour: 8,
        place: 'University Lake',
      ),
      await _event(
        creator: a,
        title: 'TEST: Grad Student Study Day',
        description: 'All-day quiet study space for graduate students.',
        tags: <String>['Academic', 'For Graduate Students'],
        daysFromToday: 9,
        startHour: 0,
        endHour: 23,
        endMinute: 59,
        place: 'Hill Memorial Library',
        allDay: true,
      ),
      await _event(
        creator: b,
        club: volunteers,
        title: 'TEST: Cancelled Food Drive',
        description:
            'This food drive was cancelled. It shows how cancelled '
            'events look.',
        tags: <String>['Volunteer', 'Fundraiser', 'On Campus'],
        daysFromToday: 11,
        startHour: 10,
        endHour: 13,
        place: 'Student Union Steps',
      ),
    ];
    await _db.cancelEvent(events.last.id);
    log('12 test events ready (1 cancelled)');

    // A few RSVPs, so "X going" counts aren't all 0
    await _db.rsvp(events[0], c, RsvpStatus.going);
    await _db.rsvp(events[0], d, RsvpStatus.going);
    await _db.rsvp(events[3], b, RsvpStatus.going);
    await _db.rsvp(events[3], e, RsvpStatus.going);
    await _db.rsvp(events[6], a, RsvpStatus.going);
    await _db.rsvp(events[7], c, RsvpStatus.interested);
    log('Test RSVPs added');

    // Search
    int indexed = 0;
    for (final Organization club in clubs) {
      if (await _indexClub(club)) indexed++;
    }
    for (final Event event in events) {
      if (await _indexEvent(event)) indexed++;
    }
    log(
      'Added $indexed of ${clubs.length + events.length} new test items '
      'to search',
    );
  }

  // Helpers

  // this finds a test club by name, or creates it with [owner] as owner.
  Future<Organization> _club({
    required AppUser owner,
    required String name,
    required String description,
    required String category,
    required List<String> tags,
    required String day,
    required String time,
    required String location,
    required bool requiresApproval,
  }) async {
    final String id =
        await _findId('organizations', 'name', name) ??
        await _db.createOrganization(
          Organization(
            id: '',
            name: name,
            ownerId: owner.id,
            description: 'TEST CLUB: $description',
            category: category,
            tags: tags,
            contactEmail: '${owner.username}@test.com',
            meetingInfo: <String, String>{
              'day': day,
              'time': time,
              'location': location,
            },
            requiresApproval: requiresApproval,
          ),
          owner,
        );
    return (await _db.getOrganization(id))!;
  }

  // Finds a test event by title and moves it to the new dates, or creates it. Events with a [club] are "official"; the rest are "casual".
  Future<Event> _event({
    required AppUser creator,
    Organization? club,
    required String title,
    required String description,
    required List<String> tags,
    required int daysFromToday,
    required int startHour,
    required int endHour,
    int endMinute = 0,
    required String place,
    String? meetingUrl,
    int? capacity,
    bool allDay = false,
  }) async {
    final DateTime today = DateTime.now();
    final DateTime start = DateTime(
      today.year,
      today.month,
      today.day + daysFromToday + 14,
      startHour,
    );
    final DateTime end = DateTime(
      today.year,
      today.month,
      today.day + daysFromToday + 14,
      endHour,
      endMinute,
    );

    final String? existingId = await _findId('events', 'title', title);
    final String id;
    if (existingId != null) {
      id = existingId;
      await _db.updateEvent(id, <String, Object?>{
        'startTime': Timestamp.fromDate(start),
        'endTime': Timestamp.fromDate(end),
        'status': EventStatus.scheduled.name,
      });
    } else {
      id = await _db.createEvent(
        Event(
          id: '',
          title: title,
          description: 'TEST EVENT: $description',
          category: club == null ? 'casual' : 'official',
          tags: tags,
          organizationId: club?.id,
          organizationName: club?.name,
          createdBy: creator.id,
          hostIds: <String>[creator.id],
          startTime: start,
          endTime: end,
          allDay: allDay,
          location: EventLocation(
            name: place,
            isVirtual: meetingUrl != null,
            meetingUrl: meetingUrl,
          ),
          capacity: capacity,
        ),
      );
    }
    return (await _db.getEvent(id))!;
  }

  Future<String?> _findId(String collection, String field, String value) async {
    final QuerySnapshot<Map<String, Object?>> snap = await _firestore
        .collection(collection)
        .where(field, isEqualTo: value)
        .limit(1)
        .get();
    return snap.docs.isEmpty ? null : snap.docs.first.id;
  }

  Future<bool> _indexClub(Organization club) async {
    final String id = await _search.createIndex(
      'club',
      club.name,
      club.description,
      club.id,
      club.tags,
      'official',
    );
    return id.isNotEmpty;
  }

  Future<bool> _indexEvent(Event event) async {
    final String id = await _search.createIndex(
      'event',
      event.title,
      event.description,
      event.id,
      event.tags,
      event.category,
    );
    return id.isNotEmpty;
  }
}
