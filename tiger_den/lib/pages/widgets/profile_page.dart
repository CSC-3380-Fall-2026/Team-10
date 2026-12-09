import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../base_designs/sitewide/design_main.dart';
import '../../models/app_user.dart';
import '../../models/event.dart';
import '../../models/organization.dart';
import '../../services/auth_service.dart';
import '../../services/current_user_service.dart';
import '../../services/firestore_service.dart';
import '../../services/search_service.dart';
import '../entire_screen/navigation_bar.dart';
import '../entire_screen/search_page.dart';
import 'club_editing.dart';
import 'event_editing.dart';
import 'login_page.dart';

/// Profile Page for Tiger Den, based off wireframes.
///
/// Shows the logged-in user's profile (from CurrentUserService), their clubs, and the events they created, all loaded live from Firestore.
///   - Tap a club you own/admin to edit it; tap any other club to leave it
///     (or cancel a pending join request).
///   -Tap an event to edit it.
///   - The trash icon deletes a club you own, or an event you created (after an "Are you sure?" prompt). 
///      It's removed from search too.
///   - Sign out logs out of Firebase.
///
/// Pass [currentUserId] to show a specific user's profile instead of the logged-in user. 
/// The initialx parameters show fixed data with no database (for tests).
/// TODO: find out a way to fix transition between pages
class ProfilePage extends StatefulWidget {
  final AppUser? initialUser;
  final List<String>? initialClubs;
  final List<String>? initialEvents;
  final AuthService? authService;
  final FirestoreService? firestoreService;
  final VoidCallback? onSignOut;

  ///Whose profile to show. Null = logged-in user.
  final String? currentUserId;

  const ProfilePage({
    Key? super.key,
    AppUser? this.initialUser,
    List<String>? this.initialClubs,
    List<String>? this.initialEvents,
    AuthService? this.authService,
    FirestoreService? this.firestoreService,
    VoidCallback? this.onSignOut,
    String? this.currentUserId,
    });

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  AuthService? _authServiceInstance;
  FirestoreService? _firestoreServiceInstance;

  AuthService? _getAuthService() {
    if (widget.authService != null) return widget.authService;
    try {
      return _authServiceInstance ??= AuthService();
    } on Exception catch (e) {
      return null;
    } on Error catch (e) {
      return null;
    }
  }
  /// Fetches the firestore service
  FirestoreService? _getFirestoreService() {
    if (widget.firestoreService != null) return widget.firestoreService;
    try {
      return _firestoreServiceInstance ??= FirestoreService();
    } on Exception catch (e) {
      return null;
    } on Error catch (e) {
      return null;
    }
  }
  bool _signedOut = false;

  /// The logged-in user's profile service (null if Firebase isn't set up).
  CurrentUserService? _currentUserService;

  /// Live profile for [ProfilePage.currentUserId] (test mode only)
  Stream<AppUser?>? _userStream;

  /// The user whose clubs/events streams are open. The streams are only replaced when this changes, NOT on every redraw, 
  /// so the page doesn't keep re-reading the database.
  String? _streamsUid;
  Stream<List<Membership>>? _membershipsStream;
  Stream<List<Event>>? _eventsStream;

  @override
  void initState() {
    super.initState();
    final String? fixedUid = widget.currentUserId;
    if (fixedUid != null) {
      _userStream = _getFirestoreService()?.streamUser(fixedUid);
    } else if (widget.initialUser == null) {
      try {
        _currentUserService = CurrentUserService.instance;
      } on Exception catch (_) {
        _currentUserService = null;
      } on Error catch (_) {
        _currentUserService = null;
      }
    }
  }

  /// Opens the clubs/events streams for [uid], once per user
  void _connectListsFor(String uid) {
    if (_streamsUid == uid) return;
    final FirestoreService? fs = _getFirestoreService();
    _streamsUid = uid;
    _membershipsStream = fs?.streamMyMemberships(uid);
    _eventsStream = fs?.streamEventsCreatedBy(uid);
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), backgroundColor: Colors.purple),
    );
  }

  // Sign-out promptt
  Future<void> _handleSignOut() async {
    final bool? shouldSignOut = await _confirm(
      'Are you sure you want to sign out?',
    );

    if (shouldSignOut == true) {
      try {
        final AuthService? auth = _getAuthService();
        if (auth != null) {
          await auth.logOut();
        }
      } on Exception catch (e) {
        debugPrint('Sign out failed due to a connection or authentication issue: $e');
      } on Error catch (e) {
        debugPrint('Sign out failed due to error: $e');
      }

      if (mounted) {
        setState(() {
          _signedOut = true;
        });
        _showMessage('Signed out successfully.');
        widget.onSignOut?.call();
      }
    }
  }

  /// A Yes/no dialog in the same style as the sign-out prompt
  Future<bool?> _confirm(String question) {
    return showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16.0),
          ),
          title: Text(
            question,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18.0,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: <Widget>[
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.purple,
                side: const BorderSide(color: Colors.purple, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.0),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: context.style.spaceLarge,
                  vertical: context.style.spaceSmall,
                ),
              ),
              child: const Text(
                'No',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10.0),
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: context.style.spaceLarge,
                  vertical: context.style.spaceSmall,
                ),
              ),
              child: const Text(
                'Yes',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  // Club and event buttons

  /// Opens [form] full-screen with a back arrow
  void _openPage(String title, Widget form) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => Scaffold(
          appBar: AppBar(
            centerTitle: true,
            foregroundColor: AppColors.yellow,
            backgroundColor: AppColors.purple,
            title: Text(title),
          ),
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.style.pageMargin,
                vertical: context.style.spaceMedium,
              ),
              child: form,
            ),
          ),
        ),
      ),
    );
  }

  /// Owners/admins edit the club; members can leave; pending can cancel.
  Future<void> _onClubTapped(AppUser user, Membership membership) async {
    final bool isPending = membership.status == MemberStatus.pending;
    final bool canEdit = !isPending &&
        (membership.role == OrgRole.owner || membership.role == OrgRole.admin);

    if (canEdit) {
      _openPage(
        'Edit: ${membership.orgName}',
        ClubEditForm(orgId: membership.orgId, currentUserId: user.id),
      );
      return;
    }

    final String action = isPending ? 'Cancel join request' : 'Leave club';
    final bool? chosen = await showModalBottomSheet<bool>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Padding(
          padding: EdgeInsets.all(context.style.spaceMedium),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                membership.orgName,
                style: const TextStyle(
                  fontSize: 18.0,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              SizedBox(height: context.style.spaceExtraSmall),
              Text(
                isPending
                    ? 'Your request to join is waiting for approval.'
                    : 'You are a member of this club.',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              SizedBox(height: context.style.spaceMedium),
              OutlinedButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade700, width: 1.5),
                ),
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != true || !mounted) return;

    final bool? confirmed = await _confirm(
      isPending
          ? 'Cancel your request to join ${membership.orgName}?'
          : 'Leave ${membership.orgName}?',
    );
    if (confirmed != true) return;

    final FirestoreService? fs = _getFirestoreService();
    if (fs == null) return;
    try {
      await fs.leaveOrganization(membership.orgId, user.id);
      _showMessage(isPending
          ? 'Join request cancelled.'
          : 'You left ${membership.orgName}.');
    } on Exception catch (e) {
      _showMessage('Failed to update membership due to a connection issue: $e');
    } on Error catch (e) {
      _showMessage('Could not leave the club due to error: $e');
    }
  }

  /// Deletes a club the user owns, along with its events, after asking.
  Future<void> _deleteClub(AppUser user, Membership membership) async {
    final bool? confirmed = await _confirm(
      'Delete ${membership.orgName}? This also deletes all of its events and can\'t be undone.',
    );
    if (confirmed != true) return;

    final FirestoreService? fs = _getFirestoreService();
    if (fs == null) return;
    try {
      final List<String> eventIds = await fs.deleteOrganization(membership.orgId, user.id);
      await _removeFromSearch(<String>[membership.orgId, ...eventIds]);
      _showMessage('${membership.orgName} was deleted.');
    } on Exception catch (e) {
      _showMessage('Failed to delete club due to a connection issue: $e');
    } on Error catch (e) {
      _showMessage('Could not delete the club. Error: $e');
    }
  }

  /// Deletes an event the user is allowed to delete, after asking.
  Future<void> _deleteEvent(AppUser user, Event event) async {
    final FirestoreService? fs = _getFirestoreService();
    if (fs == null) return;
    if (!await fs.canDeleteEvent(event, user.id)) {
      _showMessage('You don\'t have permission to delete this event.');
      return;
    }

    final bool? confirmed = await _confirm(
      'Delete ${event.title}? This can\'t be undone.',
    );
    if (confirmed != true) return;

    try {
      await fs.deleteEvent(event.id);
      await _removeFromSearch(<String>[event.id]);
      _showMessage('${event.title} was deleted.');
    } on Exception catch (e) {
      _showMessage('Failed to delete event due to a connection issue: $e');
    } on Error catch (e) {
      _showMessage('Could not delete the event. Error: $e');
    }
  }

  /// Removes deleted clubs/events from search. If search isn't set up (no Algolia keys in .env), this is skipped.
  Future<void> _removeFromSearch(List<String> ids) async {
    try {
      final SearchService search = SearchService();
      for (final String id in ids) {
        await search.deleteIndex(id);
      }
    } on Exception catch (e) {
      debugPrint('Issue connecting to search. Deleted, but not removed from search: $e');
    } on Error catch (e) {
      debugPrint('Deleted, but not removed from search. Error: $e');
    }
  }

  /// Opens the edit form for an event created by the user.
  void _onEventTapped(AppUser user, Event event) {
    _openPage(
      'Edit: ${event.title}',
      EventEditForm(eventId: event.id, currentUserId: user.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    final AppUser? widgeInitialU = widget.initialUser;
    if (_signedOut) {
      body = _buildMessageOut('You are signed out.');
    } else if (widgeInitialU != null) {
      body = _buildProfile(widgeInitialU);
    } else if (_userStream != null) {
      
      body = StreamBuilder<AppUser?>(
        stream: _userStream,
        builder: (BuildContext context, AsyncSnapshot<AppUser?> snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final AppUser? user = snapshot.data;
          return user == null
              ? _buildMessageOut('This profile could not be found.')
              : _buildProfile(user);
        },
      );
    } else if (_currentUserService != null) {
      final CurrentUserService me = _currentUserService!;
      body = ListenableBuilder(
        listenable: me,
        builder: (BuildContext context, Widget? child) {
          if (me.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          final AppUser? user = me.user;
          if (user != null) return _buildProfile(user);
          final String? meUid = me.uid;
          return _buildMessageOut(meUid == null
              ? 'Log in to see your profile.'
              : 'Your profile could not be found.');
        },
      );
    } else {
      body = _buildMessageOut('Log in to see your profile.');
    }

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        foregroundColor: AppColors.yellow,
        backgroundColor: AppColors.purple,
        title: const Text('Tiger Den Profile'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Search',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (BuildContext context) => const SearchPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: body,
      bottomNavigationBar: const AppNavigationBar(currentIndex: 2),
    );
  }

  ///builds message for error and has a button that signs user out if applicable and then takes them to the login screen
  Widget _buildMessageOut(String text) {
    return Column(
      children: <Widget>[
        Center(
          child: Padding(
            padding: EdgeInsets.all(context.style.spaceLarge),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16.0, color: Colors.grey.shade700),
            ),
          ),
        ),
        _buildOutButton(),
      ]
    );
  }
  /// Button for if profile fails to load;
  Widget _buildOutButton(){
    return Column(
      children: <Widget>[
        Center(
          child: Text(
            "If you see the above message and do not expect it, try clicking this button and logging in again.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16.0, color: Colors.grey.shade700)
            )
          ),
        SizedBox(height: context.style.spaceMedium),
        SizedBox(
          width: double.infinity,
          height: 48.0,
          child: ElevatedButton(
            onPressed: _handleOut,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.purple,
              foregroundColor: Colors.white,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.0),
              ),
            ),
            child: Text(
              'Back to Login',
              style: TextStyle(
                fontSize: 16.0,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        )
      ]
    );
  }
  /// Handles signing out if there is an error when loading the profile
  Future<void>_handleOut() async{
    bool success = true;
      try {
        final AuthService? auth = _getAuthService();
        if (auth != null) {
          await auth.logOut();
        }
      } on Exception catch (e) {
        debugPrint('Sign out failed due to a connection or authentication issue: $e');
        _showMessage('Sign out unsuccessful. Try Logging in again if possible anyway.');
        success = false;
      } on Error catch (e) {
        debugPrint('Sign out Error: $e');
        _showMessage('Sign out unsuccessful. Try Logging in again if possible anyway.');
        success = false;
      }
      if (mounted) {
        setState(() {
          _signedOut = true;
        });
        if(success){
          _showMessage('Signed out successfully.');
        }
        widget.onSignOut?.call();
      }
    
    if (mounted){
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          pageBuilder: (BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => const LoginPage(),
          transitionsBuilder: (BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
              FadeTransition(opacity: animation, child: child),
          transitionDuration: const Duration(milliseconds: 150),
        ),
      );
    }
  }

  Widget _buildProfile(AppUser user) {
    final String username = user.username.isNotEmpty ? '@${user.username}' : user.email;

    final String fullName = '${user.firstName} ${user.lastName}'.trim();
    final String displayName = user.displayName.isNotEmpty
        ? user.displayName
        : (fullName.isNotEmpty ? fullName : user.email);

    final String bio = user.bio.isNotEmpty ? user.bio : 'No bio yet.';

    final String? photoUrl = user.profilePhotoUrl;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.symmetric(
        horizontal: context.style.pageMargin,
        vertical: context.style.spaceLarge,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // User Header 
          Row(
            children: <Widget>[
              _buildAvatar(photoUrl, displayName),
              SizedBox(width: context.style.spaceMedium),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      username,
                      style: const TextStyle(
                        fontSize: 20.0,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    SizedBox(height: context.style.spaceExtraSmall),
                    Text(
                      displayName,
                      style: TextStyle(
                        fontSize: 15.0,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          SizedBox(height: context.style.spaceLarge),

          // Bio Section 
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(context.style.spaceMedium),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: Colors.grey.shade300, width: 1.5),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Bio',
                  style: TextStyle(
                    fontSize: 16.0,
                    fontWeight: FontWeight.bold,
                    color: Colors.purple,
                  ),
                ),
                SizedBox(height: context.style.spaceSmall),
                Text(
                  bio,
                  style: TextStyle(
                    fontSize: 14.0,
                    color: Colors.grey.shade800,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          SizedBox(height: context.style.spaceLarge),

          // Clubs Section 
          const Text(
            'Clubs',
            style: TextStyle(
              fontSize: 18.0,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          SizedBox(height: context.style.spaceMedium * 0.75),
          _buildClubsList(user),

          SizedBox(height: context.style.spaceLarge),

          // Events Section 
          const Text(
            'Events',
            style: TextStyle(
              fontSize: 18.0,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
          SizedBox(height: context.style.spaceMedium * 0.75),
          _buildEventsList(user),

          SizedBox(height: context.style.spaceExtraLarge),

          _buildSignOutButton(),

          SizedBox(height: context.style.spaceMedium),
        ],
      ),
    );
  }
  Widget _buildSignOutButton(){
    return SizedBox(
      width: double.infinity,
      height: 48.0,
      child: ElevatedButton(
        onPressed: _handleSignOut,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.purple,
          foregroundColor: Colors.white,
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.0),
          ),
        ),
        child: const Text(
          'Sign Out',
          style: TextStyle(
            fontSize: 16.0,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
  Widget _buildAvatar(String? photoUrl, String displayName) {
    return Container(
      width: 68.0,
      height: 68.0,
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(color: Colors.purple.shade200, width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14.0),
        child: photoUrl != null && photoUrl.isNotEmpty
            ? Image.network(
                photoUrl,
                fit: BoxFit.cover,
                errorBuilder:
                    (BuildContext context, Object error, StackTrace? stack) =>
                        _avatarFallback(displayName),
              )
            : _avatarFallback(displayName),
      ),
    );
  }

  Widget _avatarFallback(String displayName) {
    return Center(
      child: displayName.isNotEmpty
          ? Text(
              displayName[0].toUpperCase(),
              style: const TextStyle(
                fontSize: 28.0,
                fontWeight: FontWeight.bold,
                color: AppColors.purple,
              ),
            )
          : const Icon(
              Icons.person,
              size: 36.0,
              color: Colors.purple,
            ),
    );
  }

  // -------------------------------------------------------------------------
  // Clubs and events listz
  // ------------------------------------------------------------------------

  Widget _buildClubsList(AppUser user) {
    if (widget.initialClubs != null) {
      return _buildCards(
        <_CardData>[
          for (final String name in widget.initialClubs!)
            _CardData(title: name),
        ],
        icon: Icons.groups_rounded,
        emptyText: 'No clubs joined yet.',
      );
    }

    _connectListsFor(user.id);
    final Stream<List<Membership>>? stream = _membershipsStream;
    if (stream == null) return _buildListMessage('No clubs joined yet.');

    return StreamBuilder<List<Membership>>(
      stream: stream,
      builder: (BuildContext context,
          AsyncSnapshot<List<Membership>> snapshot) {
        if (snapshot.hasError) {
          return _buildListMessage('Could not load clubs.');
        }
        if (!snapshot.hasData) return _buildListLoading();
        final List<Membership> memberships = List<Membership>.from(snapshot.data!)
          ..sort((Membership a, Membership b) => a.orgName.toLowerCase().compareTo(b.orgName.toLowerCase()));
        return _buildCards(
          <_CardData>[
            for (final Membership m in memberships)
              _CardData(
                title: m.orgName,
                tag: _clubTag(m),
                onTap: () => _onClubTapped(user, m),
                onDelete: m.role == OrgRole.owner && m.status == MemberStatus.active
                    ? () => _deleteClub(user, m) :  null,
              ),
          ],
          icon: Icons.groups_rounded,
          emptyText: 'No clubs joined yet.',
        );
      },
    );
  }

  /// Owner/Admin/Pending, or null for regular members
  String? _clubTag(Membership membership) {
    if (membership.status == MemberStatus.pending) return 'Pending';
    if (membership.role == OrgRole.owner) return 'Owner';
    if (membership.role == OrgRole.admin) return 'Admin';
    return null;
  }

  Widget _buildEventsList(AppUser user) {
    if (widget.initialEvents != null) {
      return _buildCards(
        <_CardData>[
          for (final String title in widget.initialEvents!)
            _CardData(title: title),
        ],
        icon: Icons.event_rounded,
        emptyText: 'No events yet.',
      );
    }

    _connectListsFor(user.id);
    final Stream<List<Event>>? stream = _eventsStream;
    if (stream == null) return _buildListMessage('No events yet.');

    return StreamBuilder<List<Event>>(
      stream: stream,
      builder: (BuildContext context, AsyncSnapshot<List<Event>> snapshot) {
        if (snapshot.hasError) {
          return _buildListMessage('Could not load events.');
        }
        if (!snapshot.hasData) return _buildListLoading();
        return _buildCards(
          <_CardData>[
            for (final Event e in snapshot.data!)
              _CardData(
                title: e.title,
                subtitle: _formatDate(e.startTime),
                tag: e.status == EventStatus.cancelled ? 'Cancelled' : null,
                onTap: () => _onEventTapped(user, e),
                onDelete: () => _deleteEvent(user, e),
              ),
          ],
          icon: Icons.event_rounded,
          emptyText: 'No events yet.',
        );
      },
    );
  }

  String _formatDate(DateTime date) {
    const List<String> months = <String>[
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final int hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final String minute = date.minute.toString().padLeft(2, '0');
    final String period = date.hour < 12 ? 'AM' : 'PM';
    return '${months[date.month - 1]} ${date.day}, ${date.year} | $hour:$minute $period';
  }

  Widget _buildListLoading() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.style.spaceSmall),
      child: const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildListMessage(String text) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: context.style.spaceSmall),
      child: Text(text, style: const TextStyle(color: Colors.grey)),
    );
  }

  /// The club/event cards (same look as the skeleton), now tappable
  Widget _buildCards(
    List<_CardData> cards, {
    required IconData icon,
    required String emptyText,
  }) {
    if (cards.isEmpty) return _buildListMessage(emptyText);

    return Column(
      children: <Widget>[
        for (final _CardData card in cards)
          Container(
            margin: EdgeInsets.only(bottom: context.style.spaceSmall),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12.0),
              border: Border.all(color: Colors.grey.shade300),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12.0),
                onTap: card.onTap,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.style.spaceMedium,
                    vertical: context.style.spaceMedium * 0.75,
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 34.0,
                        height: 34.0,
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8.0),
                        ),
                        child: Icon(
                          icon,
                          color: Colors.purple,
                          size: 20.0,
                        ),
                      ),
                      SizedBox(width: context.style.spaceMedium * 0.75),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              card.title,
                              style: const TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (card.subtitle != null)
                              Text(
                                card.subtitle!,
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Colors.grey.shade600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      if (card.tag != null)
                        Container(
                          margin: EdgeInsets.only(left: context.style.spaceSmall),
                          padding: EdgeInsets.symmetric(
                            horizontal: context.style.spaceSmall,
                            vertical: context.style.spaceExtraSmall / 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8.0),
                          ),
                          child: Text(
                            card.tag!,
                            style: const TextStyle(
                              fontSize: 11.0,
                              fontWeight: FontWeight.w600,
                              color: Colors.purple,
                            ),
                          ),
                        ),
                      if (card.onDelete != null)
                        IconButton(
                          icon: Icon(Icons.delete_outline,
                              color: Colors.red.shade700),
                          tooltip: 'Delete',
                          visualDensity: VisualDensity.compact,
                          onPressed: card.onDelete,
                        ),
                      Icon(Icons.chevron_right,
                          color: Colors.grey.shade400, size: 20.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What one club/event card shows, and what tapping it does
class _CardData {
  const _CardData({
    required String this.title,
    String? this.subtitle,
    String? this.tag,
    FutureOr<void> Function()? this.onTap,
    FutureOr<void> Function()? this.onDelete,
  });

  final String title;
  final String? subtitle;
  final String? tag;
  final FutureOr<void> Function()? onTap;

  /// Shows a trash icon when set (only for things the user may delete)
  final FutureOr<void> Function()? onDelete;
}
