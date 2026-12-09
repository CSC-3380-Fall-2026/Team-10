# Database Setup (Firestore)

Everything for the database lives in these folders. Drop them into the
project's `lib/` folder, keeping the same folder names.

```
lib/
├── models/
│   ├── model_utils.dart      helper functions the models share
│   ├── app_user.dart         AppUser
│   ├── organization.dart     Organization, OrgMember, Membership
│   ├── event.dart            Event, EventLocation, Attendee
│   └── calendar_entry.dart   CalendarEntry
├── services/
│   ├── firestore_service.dart   every database read/write
│   └── auth_service.dart        sign up / log in / log out
└── dev/
    └── seed_data.dart        fills the database with sample data (run once)
```

## Steps once you have project access

1. **Create the database** (skip if it already exists): Firebase Console →
   Build → Firestore Database → Create database → pick `us-central` →
   **Start in test mode**.
2. **Turn on login**: Firebase Console → Build → Authentication → Get started
   → Sign-in method → enable **Email/Password**.
3. **Add the packages**. In the VS Code terminal, from the project folder:
   ```
   flutter pub add cloud_firestore firebase_auth
   ```
   (`firebase_core` should already be there from the project setup.)
4. **Copy the folders** above into `lib/`.
5. **Load sample data once.** In `main.dart`, add the import at the top:
   ```dart
   import 'dev/seed_data.dart';
   ```
   and right after the `await Firebase.initializeApp(...)` line, add:
   ```dart
   await seedSampleData();
   ```
   Run the app one time, open Firestore in the Console to see the data, then
   **delete that `seedSampleData()` line** so it doesn't duplicate data on
   every launch.

> Heads-up: test mode lets anyone read/write and **expires after 30 days**.
> Before then, the group will need real security rules.

## Using it from a screen

```dart
final db = FirestoreService();
final auth = AuthService();

// Show upcoming events, updating live:
StreamBuilder<List<Event>>(
  stream: db.streamUpcomingEvents(),
  builder: (context, snapshot) {
    if (!snapshot.hasData) return const CircularProgressIndicator();
    final events = snapshot.data!;
    return ListView(
      children: [for (final e in events) ListTile(title: Text(e.title))],
    );
  },
);

// Sign up:
await auth.signUp(
  email: 'me@school.edu',
  password: 'secret123',
  username: 'me',
  displayName: 'My Name',
);
```

## Database structure

```
users/{userId}                      (userId = Firebase Auth UID)
  ├─ memberships/{orgId}            clubs this user is in
  └─ calendar/{entryId}             RSVPs + personal entries
organizations/{orgId}
  └─ members/{userId}               who's in the club + role
events/{eventId}
  └─ attendees/{userId}             RSVPs
```

Events and organizations are top-level so anyone can browse them. Ownership
is tracked with `createdBy` (events) and `ownerId` / `adminIds` (clubs).

### users/{userId}
| Field | Type | Notes |
|---|---|---|
| email | string | |
| username | string | |
| displayName | string | name shown in the app |
| firstName, lastName | string | |
| profilePhotoUrl | string? | |
| bio | string | |
| phone | string? | |
| major | string? | |
| gradYear | number? | |
| interests | array of strings | for recommendations later |
| createdAt, updatedAt | timestamp | set automatically |

Passwords are **not** stored here. Firebase Authentication handles them.

### users/{userId}/memberships/{orgId}
| Field | Type | Notes |
|---|---|---|
| orgName | string | copy of the club's name |
| role | string | `owner` / `admin` / `member` |
| joinedAt | timestamp | |

### users/{userId}/calendar/{entryId}
| Field | Type | Notes |
|---|---|---|
| eventId | string? | null for personal entries |
| title | string | |
| startTime, endTime | timestamp | |
| allDay | bool | |
| location | string? | |
| type | string | `rsvp` / `personal` |
| reminderMinutesBefore | number? | |
| color | string? | e.g. `#4A90E2` |

For RSVP entries, the entry ID equals the event ID.

### organizations/{orgId}
| Field | Type | Notes |
|---|---|---|
| name, description, category | string | |
| tags | array of strings | |
| logoUrl, bannerUrl | string? | |
| contactEmail | string? | |
| socialLinks | map | `{instagram: url, discord: url}` |
| meetingInfo | map | `{day, time, location}` |
| ownerId | string | user who owns the club |
| adminIds | array of strings | users who can edit it |
| memberCount | number | kept up to date automatically |
| isPublic | bool | |
| requiresApproval | bool | if true, joiners start as `pending` |
| createdAt, updatedAt | timestamp | |

### organizations/{orgId}/members/{userId}
| Field | Type | Notes |
|---|---|---|
| displayName | string | |
| role | string | `owner` / `admin` / `member` |
| status | string | `active` / `pending` |
| joinedAt | timestamp | |

### events/{eventId}
| Field | Type | Notes |
|---|---|---|
| title, description, category | string | |
| tags | array of strings | |
| imageUrl | string? | |
| organizationId | string? | null if hosted by a user, not a club |
| organizationName | string? | copy of the club's name |
| createdBy | string | owner user ID |
| hostIds | array of strings | |
| startTime, endTime | timestamp | |
| allDay | bool | |
| timezone | string | e.g. `America/Chicago` |
| location | map | `{name, address, geo, isVirtual, meetingUrl}` |
| capacity | number? | null = unlimited |
| minCapacity | number? | null = none/0 |
| attendeeCount | number | counts "going" RSVPs, kept up to date |
| visibility | string | `public` / `membersOnly` |
| status | string | `scheduled` / `cancelled` / `completed` |
| recurrence | string? | optional, e.g. `weekly` |
| createdAt, updatedAt | timestamp | |

### events/{eventId}/attendees/{userId}
| Field | Type | Notes |
|---|---|---|
| displayName | string | |
| status | string | `going` / `interested` / `notGoing` |
| rsvpAt | timestamp | |

## Test data (from `lib/dev/seed_data.dart`)

Everything is labeled so it's obvious what it's for when testing.

| Test user | Document ID | Permissions it tests |
|---|---|---|
| User A | `test_user_a` | Owner of User A's Club |
| User B | `test_user_b` | Owner of User B's Club; **admin** in User A's Club |
| User C | `test_user_c` | Regular member of both clubs (approved into User B's Club) |
| User D | `test_user_d` | **Pending** member of User B's Club |
| User E | `test_user_e` | In no clubs; hosts their own event |

| Club | Joining | Members | memberCount |
|---|---|---|---|
| User A's Club | Open | A (owner), B (admin), C (member) | 3 |
| User B's Club | Requires approval | B (owner), C (member), D (pending) | 2 (pending not counted) |

| Event | Type | RSVPs | attendeeCount |
|---|---|---|---|
| User A's Event | Public, User A's Club | A, B, C going; E interested | 3 |
| User B's Members-Only Event | Members only, User B's Club | B, C going | 2 |
| User A's Cancelled Event | Cancelled | none | 0 |
| User E's Event (No Club, Virtual) | No club, online | E going; A not going | 1 |
| User C's Past Event | Completed, last week | C going | 1 |

Calendars: A has 1 entry, B has 2, C has 4 (including a personal reminder),
D has 0, E has 2.

Test users are profile documents only, not login accounts.

## Things to know

- **Copied fields.** `organizationName` and `orgName` are copies. If a club is
  renamed, those copies need updating too.
- **Linked writes.** Joining a club and RSVPing each write to several places at
  once, using batches/transactions, so the data never ends up half-saved.
  Always go through `FirestoreService` rather than writing to Firestore
  directly, so this stays consistent.
- **Sample users can't log in.** Accounts made by the seed script are profiles
  only. Real accounts come from `AuthService.signUp`.

## Login sessions

Login is handled by **Firebase Authentication**. When a user logs in, Firebase
creates a session for that device and saves it, so the user stays logged in
after closing and reopening the app, until they log out. Each device has its
own session, so different users on different phones are fully separate.

`lib/services/session_service.dart` keeps track of the active session:

```dart
final session = SessionService.instance;

session.isLoggedIn;            // true / false
session.currentUid;            // logged-in user's ID (same as users/{uid}), or null
session.session?.sessionId;    // unique ID for this session
await session.logIn(email, password);
await session.logOut();

// Rebuild a widget whenever someone logs in or out:
ListenableBuilder(
  listenable: SessionService.instance,
  builder: (context, type _) => Text(SessionService.instance.currentUid ?? 'Logged out'),
);
```

`session.isReady` is false for a moment at startup while Firebase checks for a
saved login. Show a loading spinner until it's true.

### Testing sessions without the login screen

Two dummy login accounts exist in Firebase Authentication (listed in
`lib/dev/test_accounts.dart`):

| Account | Email | Password |
|---|---|---|
| Test User 1 | testuser1@tigerden.dev | TigerDenTest1! |
| Test User 2 | testuser2@tigerden.dev | TigerDenTest2! |

These are test-only. The repository is public, so never reuse them.

Run the session test page instead of the normal app (from `tiger_den`):

```
flutter run -t lib/dev/session_test_main.dart -d emulator-5554
```

It shows who's logged in, their user ID, and the session ID, with buttons to
log in as either test user or log out. `main.dart` is not affected.



## Loading the logged-in user's profile

`lib/services/current_user_service.dart` loads the logged-in user's profile
(`users/{uid}`) into the session. When someone logs in, it takes their user ID
from `SessionService` and loads their profile. When they log out, it clears it.
The profile stays live, so changes in the database show up automatically.

```dart
final me = CurrentUserService.instance;

me.user?.displayName;   // logged-in user's profile (AppUser), or null
me.isLoading;           // true while the profile is loading
me.isMissingProfile;    // logged in, but no users/{uid} document exists

// Rebuild a widget when the profile loads or changes:
ListenableBuilder(
  listenable: CurrentUserService.instance,
  builder: (context, type _) =>
      Text(CurrentUserService.instance.user?.displayName ?? 'Guest'),
);
```

Only one database listener is open at a time (for the logged-in user), so
using it from many screens doesn't cause extra reads.

The 2 test login accounts have matching profiles in `users/` (display names
"Test User 1" and "Test User 2"). On the session test page, logging in shows
both the session and the loaded profile. If an account has no profile yet,
the page offers a "Create test profile" button.


## Password reset

`AuthService.sendPasswordReset(email)` emails the user a link to reset their
password. Firebase sends the email, the user picks a new password on Firebase's
reset page, and Firebase updates the stored (hashed) password itself.
Passwords never pass through our code or Firestore.

If it fails, it throws a `PasswordResetException` whose `message` is safe to
show the user (e.g. "Too many attempts. Please wait a few minutes and try
again."):

```dart
try {
  await AuthService().sendPasswordReset(email);
  // "If an account exists for this email, a reset link was sent."
} on PasswordResetException on Object catch (e) {
  // show e.message
}
```

For privacy, Firebase doesn't reveal whether an account exists for an email,
so an unknown email still "succeeds" (no email is sent). Word the success
message as "If an account exists...".

The login page's "Forgot Password?" dialog already uses this.

**Testing:** `flutter run -t lib/dev/password_reset_test_main.dart -d emulator-5554`
sends a reset email and then checks that the new password logs in. Use an
account with a real inbox (the `@tigerden.dev` test accounts can't receive
email). The email comes from `noreply@...firebaseapp.com`, so check spam.

**Email template:** Firebase currently blocks editing the email templates for
this project ("Email template updates are currently unavailable"), so the
default reset email is used.


## Editing an event

The event editing page (`lib/pages/widgets/event_editing.dart`,
`EventEditForm(eventId: ..., currentUserId: ...)`) mirrors the event creation
form. It starts filled in with the event's current info, and only the event's
creator, its hosts, or an owner/admin of its club can edit.

It saves with `FirestoreService.updateEvent(eventId, changes)`, which always
edits the event's existing document (same ID), so it never creates a copy.
It doesn't change `createdBy`, `attendeeCount`, `status`, or `createdAt`.

RSVPs copy an event's title, times, and location into each attendee's
calendar (`users/{uid}/calendar/{eventId}`). When an edit changes any of
those, `updateEvent` also updates the copies for everyone who is "going" or
"interested". Other changes (description, tags, capacity) cost no extra
writes.

After saving, the page also updates the event's search entry (Algolia) by its
ID. Without the Algolia keys in `.env`, this is skipped and the event still
saves.

**Testing:** `flutter run -t lib/dev/event_edit_test_main.dart -d emulator-5554`
lets you pick a test user and open any event's editing page. On User A's
Event, User A (creator) and User B (host) can edit it, and User C can't.
## Editing a club

The club editing page (`lib/pages/widgets/club_Editing.dart`) saves with
`FirestoreService.updateOrganization(orgId, changes)`. This always edits the
club's existing document, using the same ID, so it never creates a copy. If
the club doesn't exist, it throws instead.

When the change includes a new `name`, `updateOrganization` also updates
every copy of the club's name:
- `events/{eventId}.organizationName` for the club's events
- `users/{uid}/memberships/{orgId}.orgName` for each member's "My Clubs" list

If the name didn't change, nothing extra is read or written.

After saving, the page also updates the club's search entry (Algolia) by its
ID, overwriting the old entry. This needs the Algolia keys in `.env`. Without
them, the club still saves and the search update is skipped.

**Testing:** `flutter run -t lib/dev/club_edit_test_main.dart -d emulator-5554`
lets you pick a test user and open any club's editing page. User A (owner) and
User B (admin) can edit User A's Club. User C (member) can't.



## Creating a club

The club creation page (`lib/pages/widgets/club_creation.dart`,
`ClubCreateForm(currentUserId: ...)`) has the same fields as the club editing
page and starts empty. It saves with
`FirestoreService.createOrganization(club, owner)`, which in one step:
- creates the club in `organizations/` (Firestore picks the ID)
- makes the current user its owner (`ownerId`, `adminIds`, and
  `organizations/{orgId}/members/{uid}` with role `owner`)
- adds it to their "My Clubs" (`users/{uid}/memberships/{orgId}`)

Logos and banners are compressed and uploaded with `ImageService`. The new
club is also added to search (skipped if the Algolia keys aren't in `.env`).
The page can't create the same club twice: the button locks while saving,
and the form is replaced by a "created" message afterward.

## Club form choices

Both club pages use dropdowns for **category** and **meeting day**, a time
picker for **meeting time** (saved like `6:00 PM`), and the same
`TagService` list as events for **tags**. The category and day lists live in
`lib/models/club_options.dart`. Add new categories there, and both pages
update. If a club already has a value that isn't in the list (e.g. older
typed tags), it stays selectable, so saving never drops it.

**Testing:** `flutter run -t lib/dev/club_edit_test_main.dart -d emulator-5554`
has a "Create a club" button plus the club editing list.



## Calendar

The calendar page (`lib/pages/widgets/calendar.dart`, `Calendar()`) shows the
logged-in user's personal calendar (`users/{uid}/calendar`): events they
RSVP'd "going" or "interested" to, plus personal entries. Each entry appears
inside its day's square with a short time and title (e.g. "6p Mixer"), up to
2 per day, then "+N more". All-day entries come first, and multi-day entries
show on every day they cover. Today is outlined in purple.

By default it shows whoever is logged in (`SessionService`). Pass
`Calendar(currentUserId: ...)` to show a specific user.

It keeps one live connection to the user's calendar
(`FirestoreService.streamCalendar`), which only changes when a different user
logs in. Switching months or redrawing doesn't re-read the database, and
changes in Firestore show up automatically.

Tapping a day doesn't do anything yet (showing that day's events below the
calendar is a separate task).

**Testing:** `flutter run -t lib/dev/calendar_test_main.dart -d emulator-5554`
lets you pick a test user. Their events are in early October 2026, so tap <
to go back.



## Profile page

The profile page (`lib/pages/widgets/profile_page.dart`, `ProfilePage()`)
shows the logged-in user's profile from `CurrentUserService` and updates as
soon as it loads. It shows a spinner while loading and "Log in to see your
profile" when logged out.

- **Clubs:** the user's memberships (`users/{uid}/memberships`), labeled
  Owner / Admin / Pending. Tapping a club opens `ClubEditForm` for owners and
  admins, a "Leave club" option for members, or "Cancel join request" for
  pending ones (both use `leaveOrganization` after an "Are you sure?").
- **Events:** events the user created (`streamEventsCreatedBy`), with dates.
  Tapping one opens `EventEditForm`.
- **Sign Out** logs out of Firebase.

Each list keeps one database connection per user instead of reconnecting on
every redraw.

Pass `ProfilePage(currentUserId: ...)` to show a specific user's profile
(used for testing). The `initialUser` / `initialClubs` / `initialEvents`
parameters still show fixed data without the database.

**Testing:** `flutter run -t lib/dev/profile_test_main.dart -d emulator-5554`
opens the profile as any test user (A owner, B admin, C member, D pending,
E no clubs) or the logged-in user.



## Event details page and RSVP

`lib/pages/widgets/event_details_page.dart` is a reusable page for one
event. Open it from anywhere with:

```dart
EventDetailsPage.open(context, eventId);
```

It shows the event's image, title, club or student event, host club,
date/time, location (or meeting link), "X going" and capacity, description,
and tags, all updating live.

The logged-in user can tap **RSVP: Going**, which uses
`FirestoreService.rsvp`: it adds the event to their calendar and raises
`attendeeCount`. **Cancel RSVP** uses `cancelRsvp` to undo both. Their current
RSVP comes from `streamMyRsvp`. Full, cancelled, or past events, or a
logged-out user, show a disabled button with the reason instead.

It opens from search results (events) and from the calendar's day list.

**Testing:** `flutter run -t lib/dev/event_details_test_main.dart -d emulator-5554`
opens any event as any test user. The seeded events are in October (past),
so move one to a future date with the event edit test page first.



## Club Page and Joining

`ClubPage.open(context, orgId)` opens a club's page from anywhere (search results use it).

- **Join** calls `joinOrganization`. It adds the user to `organizations/{orgId}/members/{uid}` and to `users/{uid}/memberships/{orgId}`, and adds 1 to `memberCount`.
- If the club has `requiresApproval: true`, both entries are saved with status `pending` and `memberCount` doesn't change until an admin approves.
- **Leave club** and **Cancel request** call `leaveOrganization`. That removes both entries, and subtracts 1 from `memberCount` only if the user was an active member.
- Owners and admins can't leave from this page.
- The page updates live, so the member count and button change right away.

Test page: `flutter run -t lib/dev/club_page_test_main.dart -d emulator-5554`



## "+" Create Button

Home has a "+" button (`CreateButton` in `lib/pages/widgets/create_menu.dart`). It opens a menu with:

- **Create Event**, which opens `EventCreationForm` on its own page.
- **Create Club**, which opens `ClubCreateForm` on its own page.

Both forms use the logged-in user (`SessionService.instance.currentUid`) instead of a hard-coded test user. If nobody is logged in, the button shows a message instead.

To add the button to another page: `floatingActionButton: const CreateButton(),`



## Demo Data

`lib/dev/demo_data.dart` sets up everything for the class demo around one login, testuser1@tigerden.dev.

Run it with: `flutter run -t lib/dev/demo_data_main.dart -d emulator-5554`

- **Create / refresh demo data** creates 3 clubs (Tiger Chess Club, Tiger Photography Guild, LSU Running Club), 4 events in the coming week, RSVPs and members, and adds all of them to search. Safe to run again: it reuses existing clubs and events (matched by name) and moves the event dates back into the coming week instead of making duplicates.
- **Reset live demo steps** removes testuser1 from Tiger Chess Club and cancels its RSVP to Friday Night Blitz, so the demo's Join and RSVP steps can be practiced again.

Jordan Lee, Maya Patel and Chris Nguyen (`demo_jordan`, `demo_maya`, `demo_chris`) are profile-only users with no logins. Run "Create / refresh" the day before the demo.



## Deleting Clubs and Events

Profile shows a trash icon on clubs you own and events you created. Each delete asks "Are you sure?" first, and also removes the item from search. Images are not deleted.

- `deleteOrganization(orgId, requestedBy)` (owner only) deletes the club, its `members`, every member's `users/{uid}/memberships/{orgId}` entry, and all of the club's events. It returns the deleted event IDs so they can be removed from search too.
- `deleteEvent(eventId)` deletes the event, its `attendees`, and everyone's calendar copy (`users/{uid}/calendar/{eventId}`).
- `canDeleteEvent(event, uid)` is true for the event's creator, its hosts, or an owner/admin of its club.



## Formatting and Input Styles

Every screen except the event/club create and edit forms now follows `design_main.dart`:

- Spacing uses `context.style.spaceExtraSmall / spaceSmall / spaceMedium / spaceLarge / spaceExtraLarge` instead of hard-coded numbers.
- Page edges use `context.style.pageMargin`, which grows on wider screens.
- Text boxes use `AppTextField`, checkboxes use `AppCheckbox`, and the search bar uses `appInputDecoration` (all in `base_designs/input_field_design`).

`AppTextField` also has two optional settings: `onFieldSubmitted` (runs when Enter is pressed) and `textCapitalization` (e.g. `TextCapitalization.words` for names).



## Test Search Data

Last few days before submission were being worked on to ensure we had enough data before final submission.

`lib/dev/test_search_data.dart` fills Firebase and search with labeled test data.

Run it with: `flutter run -t lib/dev/test_search_data_main.dart -d emulator-5554` (needs the seed test users and the `.env` search keys)

- **1. Add existing TEST data to search** adds every club and event whose description starts with "TEST" (the seed data) to search. Members-only events are skipped, like in the app.
- **2. Add new test clubs and events** creates 6 clubs and 12 events linked to Users A to E, then adds them to search. Titles start with "TEST:" and descriptions with "TEST CLUB:" / "TEST EVENT:". They cover 6 club categories, official and casual events, about 25 tags, a virtual event, an all-day event and a cancelled event.

Safe to run again: it reuses anything with the same name or title and moves the event dates back into the coming weeks.

Firebase doesn't add anything to search on its own. Only the app's create forms and these dev pages do.