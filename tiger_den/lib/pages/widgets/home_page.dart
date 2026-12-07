import 'dart:math';

import 'package:carousel_slider/carousel_slider.dart';
import 'package:flutter/material.dart';

import '../../base_designs/sitewide/design_main.dart';
import '../../models/event.dart';
import '../../models/organization.dart';
import '../../services/firestore_service.dart';
import '../entire_screen/navigation_bar.dart';
import '../entire_screen/search_page.dart';
import 'club_page.dart';
import 'create_menu.dart';
import 'event_details_page.dart';

/// Home Page for Tiger Den App.
///
/// Displays up to 5 randomized public events and up to 5 randomized public
/// clubs from Firestore, along with search, create menu, and bottom navigation.
class HomePage extends StatefulWidget {
  const HomePage({Key? super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const int _maxCarouselItems = 5;
  static const double _fixedBodyHeight = 148.0;
  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  late final FirestoreService _db;
  late final Stream<List<Event>> _eventsStream;
  late final Stream<List<Organization>> _clubsStream;
  late final int _eventShuffleSeed;
  late final int _clubShuffleSeed;

  // Club and Event slideshow controllers and playback state
  final CarouselSliderController _eventController = CarouselSliderController();
  final CarouselSliderController _clubController = CarouselSliderController();
  bool _isEventPlaying = true;
  bool _isClubPlaying = true;
  int _currentEventIndex = 0;
  int _currentClubIndex = 0;

  @override
  void initState() {
    super.initState();
    _db = FirestoreService();
    _eventsStream = _db.streamPublicEvents();
    _clubsStream = _db.streamPublicOrganizations();

    final int baseSeed = Random().nextInt(1 << 31);
    _eventShuffleSeed = baseSeed;
    _clubShuffleSeed = baseSeed ^ 0x5A5A5A5A;
  }

  /// Deterministic per-session hash so random ordering stays stable across
  /// widget rebuilds (such as toggling play/pause) while changing each visit.
  int _stableHash(String value, int seed) {
    int hash = 2166136261 ^ seed;
    for (int i = 0; i < value.length; i++) {
      hash ^= value.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash;
  }

  /// Picks up to [_maxCarouselItems] random public non-cancelled events.
  /// Prefers upcoming events when available, falling back to any public
  /// non-cancelled events if none are upcoming.
  List<Event> _selectHomeEvents(List<Event> publicEvents) {
    final DateTime now = DateTime.now();
    final List<Event> publicOnly = publicEvents
        .where((Event e) =>
            e.visibility == EventVisibility.public &&
            e.status != EventStatus.cancelled)
        .toList();

    final List<Event> upcoming = publicOnly
        .where((Event e) =>
            e.status != EventStatus.completed && e.endTime.isAfter(now))
        .toList();

    final List<Event> pool =
        upcoming.isNotEmpty ? upcoming : List<Event>.from(publicOnly);
    pool.sort(
      (Event a, Event b) => _stableHash(a.id, _eventShuffleSeed)
          .compareTo(_stableHash(b.id, _eventShuffleSeed)),
    );

    if (pool.length > _maxCarouselItems) {
      return pool.sublist(0, _maxCarouselItems);
    }
    return pool;
  }

  /// Picks up to [_maxCarouselItems] random public clubs.
  List<Organization> _selectHomeClubs(List<Organization> publicClubs) {
    final List<Organization> pool = publicClubs
        .where((Organization c) => c.isPublic)
        .toList();
    pool.sort(
      (Organization a, Organization b) => _stableHash(a.id, _clubShuffleSeed)
          .compareTo(_stableHash(b.id, _clubShuffleSeed)),
    );

    if (pool.length > _maxCarouselItems) {
      return pool.sublist(0, _maxCarouselItems);
    }
    return pool;
  }

  String _formatEventSubtitle(Event event) {
    final DateTime start = event.startTime;
    final int hour = start.hour % 12 == 0 ? 12 : start.hour % 12;
    final String minute = start.minute.toString().padLeft(2, '0');
    final String period = start.hour < 12 ? 'AM' : 'PM';
    final String datePart = event.allDay
        ? '${_months[start.month - 1]} ${start.day} · All day'
        : '${_months[start.month - 1]} ${start.day} · $hour:$minute $period';
    final String locationName = event.location.isVirtual
        ? 'Online'
        : event.location.name.trim();
    if (locationName.isEmpty) return datePart;
    return '$datePart · $locationName';
  }

  String _formatClubSubtitle(Organization club) {
    final String members = club.memberCount == 1
        ? '1 member'
        : '${club.memberCount} members';
    final String category = club.category.trim();
    if (category.isEmpty) return members;
    return '$members · $category';
  }

  Widget _buildImageFallback(IconData icon) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            AppColors.purple,
            AppColors.purple.withValues(alpha: 0.65),
          ],
        ),
      ),
      child: Center(
        child: Icon(icon, color: AppColors.white, size: 48.0),
      ),
    );
  }

  Widget _buildNetworkImage({
    required String url,
    required Widget fallback,
  }) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      loadingBuilder: (
        BuildContext context,
        Widget child,
        ImageChunkEvent? loadingProgress,
      ) {
        if (loadingProgress == null) {
          return child;
        }
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[
                AppColors.purple.withValues(alpha: 0.8),
                AppColors.purple.withValues(alpha: 0.5),
              ],
            ),
          ),
          child: const Center(
            child: CircularProgressIndicator(color: AppColors.white),
          ),
        );
      },
      errorBuilder: (
        BuildContext context,
        Object error,
        StackTrace? stackTrace,
      ) =>
          fallback,
    );
  }

  bool _isValidNetworkUrl(String? rawUrl) {
    final String trimmed = rawUrl?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final Uri? uri = Uri.tryParse(trimmed);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Widget _buildSlideImage({
    required String? primaryUrl,
    String? secondaryUrl,
    required IconData fallbackIcon,
  }) {
    final String primary = primaryUrl?.trim() ?? '';
    final String secondary = secondaryUrl?.trim() ?? '';
    final bool hasPrimary = _isValidNetworkUrl(primary);
    final bool hasSecondary = _isValidNetworkUrl(secondary);
    final Widget fallback = _buildImageFallback(fallbackIcon);

    if (hasPrimary) {
      return _buildNetworkImage(
        url: primary,
        fallback: hasSecondary && secondary != primary
            ? _buildNetworkImage(url: secondary, fallback: fallback)
            : fallback,
      );
    }
    if (hasSecondary) {
      return _buildNetworkImage(url: secondary, fallback: fallback);
    }
    return fallback;
  }

  void _openEventDetails(BuildContext context, String eventId) {
    EventDetailsPage.open(context, eventId);
  }

  void _openClubPage(BuildContext context, String orgId) {
    ClubPage.open(context, orgId);
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
  }) {
    final AppStyle style = context.style;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: style.pageMargin),
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 18.0,
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _buildCarouselPlaceholder(
    BuildContext context, {
    required double height,
    required Widget child,
  }) {
    final AppStyle style = context.style;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: style.pageMargin),
      child: Container(
        height: height,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.purple.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(style.radius),
          border: Border.all(
            color: AppColors.purple.withValues(alpha: 0.2),
          ),
        ),
        child: Center(child: child),
      ),
    );
  }

  Widget _buildSlideCard({
    required BuildContext context,
    required String title,
    required String subtitle,
    required String? primaryImageUrl,
    String? secondaryImageUrl,
    required IconData fallbackIcon,
    required VoidCallback onTap,
    required bool showPlaybackToggle,
    required bool isPlaying,
    required VoidCallback onTogglePlayback,
  }) {
    final AppStyle style = context.style;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(style.radius),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _buildSlideImage(
              primaryUrl: primaryImageUrl,
              secondaryUrl: secondaryImageUrl,
              fallbackIcon: fallbackIcon,
            ),
            // Dark overlay gradient mask for readable label text
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const <double>[0.35, 1.0],
                    colors: <Color>[
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.75),
                    ],
                  ),
                ),
              ),
            ),
            // Play/Pause trigger in top-right (clear of the bottom-right FAB)
            if (showPlaybackToggle)
              Positioned(
                top: style.spaceSmall,
                right: style.spaceSmall,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTogglePlayback,
                  child: Container(
                    padding: EdgeInsets.all(style.spaceExtraSmall),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      color: AppColors.white,
                      size: 26.0,
                    ),
                  ),
                ),
              ),
            // Label text overlay
            Positioned(
              bottom: style.spaceMedium * 0.75,
              left: style.spaceMedium,
              right: style.spaceMedium,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 16.0,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: style.spaceExtraSmall / 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: AppColors.white.withValues(alpha: 0.88),
                      fontSize: 12.0,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageIndicators({
    required int count,
    required int activeIndex,
  }) {
    if (count <= 1) return SizedBox(height: context.style.spaceMedium * 0.75);
    final int safeIndex = activeIndex.clamp(0, count - 1);
    return Padding(
      padding: EdgeInsets.only(top: context.style.spaceSmall),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          for (int i = 0; i < count; i++)
            Container(
              width: i == safeIndex ? 16.0 : 6.0,
              height: 6.0,
              margin: EdgeInsets.symmetric(
                horizontal: context.style.spaceExtraSmall * 0.75,
              ),
              decoration: BoxDecoration(
                color: i == safeIndex
                    ? AppColors.purple
                    : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3.0),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEventsSlideshow(BuildContext context, double carouselHeight) {
    return StreamBuilder<List<Event>>(
      stream: _eventsStream,
      builder: (BuildContext context, AsyncSnapshot<List<Event>> snapshot) {
        if (snapshot.hasError) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: Padding(
              padding: EdgeInsets.all(context.style.spaceMedium),
              child: const Text(
                'Could not load events.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: const CircularProgressIndicator(),
          );
        }

        final List<Event> events = _selectHomeEvents(
          snapshot.data ?? const <Event>[],
        );
        if (events.isEmpty) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: Padding(
              padding: EdgeInsets.all(context.style.spaceMedium),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.event_busy,
                    color: AppColors.purple,
                    size: 36.0,
                  ),
                  SizedBox(height: context.style.spaceSmall),
                  Text(
                    'No public events available yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
          );
        }

        final bool hasMultiple = events.length > 1;
        return Column(
          children: <Widget>[
            SizedBox(
              height: carouselHeight,
              child: CarouselSlider(
                carouselController: _eventController,
                options: CarouselOptions(
                  viewportFraction: 0.9,
                  enlargeCenterPage: hasMultiple,
                  enableInfiniteScroll: hasMultiple,
                  autoPlay: _isEventPlaying && hasMultiple,
                  autoPlayInterval: const Duration(seconds: 4),
                  height: carouselHeight,
                  onPageChanged: (int index, CarouselPageChangedReason reason) {
                    setState(() {
                      _currentEventIndex = index;
                    });
                  },
                ),
                items: events.map((Event event) {
                  return _buildSlideCard(
                    context: context,
                    title: event.title,
                    subtitle: _formatEventSubtitle(event),
                    primaryImageUrl: event.imageUrl,
                    fallbackIcon: Icons.event,
                    onTap: () => _openEventDetails(context, event.id),
                    showPlaybackToggle: hasMultiple,
                    isPlaying: _isEventPlaying,
                    onTogglePlayback: () => setState(
                      () => _isEventPlaying = !_isEventPlaying,
                    ),
                  );
                }).toList(),
              ),
            ),
            _buildPageIndicators(
              count: events.length,
              activeIndex: _currentEventIndex,
            ),
          ],
        );
      },
    );
  }

  Widget _buildClubsSlideshow(BuildContext context, double carouselHeight) {
    return StreamBuilder<List<Organization>>(
      stream: _clubsStream,
      builder: (
        BuildContext context,
        AsyncSnapshot<List<Organization>> snapshot,
      ) {
        if (snapshot.hasError) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: Padding(
              padding: EdgeInsets.all(context.style.spaceMedium),
              child: const Text(
                'Could not load clubs.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: const CircularProgressIndicator(),
          );
        }

        final List<Organization> clubs = _selectHomeClubs(
          snapshot.data ?? const <Organization>[],
        );
        if (clubs.isEmpty) {
          return _buildCarouselPlaceholder(
            context,
            height: carouselHeight,
            child: Padding(
              padding: EdgeInsets.all(context.style.spaceMedium),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.groups_outlined,
                    color: AppColors.purple,
                    size: 36.0,
                  ),
                  SizedBox(height: context.style.spaceSmall),
                  Text(
                    'No public clubs available yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
          );
        }

        final bool hasMultiple = clubs.length > 1;
        return Column(
          children: <Widget>[
            SizedBox(
              height: carouselHeight,
              child: CarouselSlider(
                carouselController: _clubController,
                options: CarouselOptions(
                  viewportFraction: 0.9,
                  enlargeCenterPage: hasMultiple,
                  enableInfiniteScroll: hasMultiple,
                  autoPlay: _isClubPlaying && hasMultiple,
                  autoPlayInterval: const Duration(seconds: 5),
                  height: carouselHeight,
                  onPageChanged: (int index, CarouselPageChangedReason reason) {
                    setState(() {
                      _currentClubIndex = index;
                    });
                  },
                ),
                items: clubs.map((Organization club) {
                  return _buildSlideCard(
                    context: context,
                    title: club.name,
                    subtitle: _formatClubSubtitle(club),
                    primaryImageUrl: club.bannerUrl,
                    secondaryImageUrl: club.logoUrl,
                    fallbackIcon: Icons.groups,
                    onTap: () => _openClubPage(context, club.id),
                    showPlaybackToggle: hasMultiple,
                    isPlaying: _isClubPlaying,
                    onTogglePlayback: () => setState(
                      () => _isClubPlaying = !_isClubPlaying,
                    ),
                  );
                }).toList(),
              ),
            ),
            _buildPageIndicators(
              count: clubs.length,
              activeIndex: _currentClubIndex,
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        foregroundColor: AppColors.yellow,
        backgroundColor: AppColors.purple,
        title: const Text('Tiger Den Home'),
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
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double carouselHeight =
                ((constraints.maxHeight - _fixedBodyHeight) / 2.0)
                    .clamp(160.0, 260.0);

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppStyle.maxContentWidth,
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: context.style.spaceMedium * 0.75,
                    bottom: context.style.spaceMedium,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // Event Slideshow
                      _buildSectionHeader(
                        context,
                        title: 'Featured Events',
                      ),
                      SizedBox(height: context.style.spaceSmall),
                      _buildEventsSlideshow(context, carouselHeight),

                      SizedBox(height: context.style.spaceLarge),

                      // Club Slideshow
                      _buildSectionHeader(
                        context,
                        title: 'Featured Clubs',
                      ),
                      SizedBox(height: context.style.spaceSmall),
                      _buildClubsSlideshow(context, carouselHeight),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
      floatingActionButton: const CreateButton(),
      bottomNavigationBar: const AppNavigationBar(currentIndex: 0),
    );
  }
}
