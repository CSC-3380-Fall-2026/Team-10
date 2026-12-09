import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:multi_dropdown/multi_dropdown.dart';

import '../../models/event.dart';
import '../../models/organization.dart';
import '../../services/firestore_service.dart';
import '../../services/image_service.dart';
import '../../services/search_service.dart';
import '../../services/tag_service.dart';

import '../../base_designs/input_field_design/app_checkbox.dart';
import '../../base_designs/input_field_design/app_dropdown.dart';
import '../../base_designs/input_field_design/app_text_field.dart';
import '../../base_designs/input_field_design/input_decoration.dart';
import '../../base_designs/sitewide/design_main.dart';

/// A form for editing an existing event. It mirrors the event creation form
/// (event_creation_ui.dart), but starts filled in with the event's current
/// info and saves back to the SAME event (same ID, never a copy).
/// Only the event's creator, its hosts, or an owner/admin of its club can edit.
class EventEditForm extends StatefulWidget {
  final String eventId;
  final String currentUserId;

  const EventEditForm({
    Key? super.key,
    required String this.eventId,
    required String this.currentUserId,
  });

  @override
  EventEditFormState createState() => EventEditFormState();
}

/// Stores the state and form data for EventEditForm
class EventEditFormState extends State<EventEditForm> {
  /// The key used to validate this form
  final GlobalKey<FormState> eventFormKey = GlobalKey<FormState>();

  /// The service used for image compression and upload
  ImageService imageService = ImageService();

  /// The service used to communicate with Cloud Firestore
  FirestoreService firestoreService = FirestoreService();

  /// Used to get the list of tags
  TagService tagService = TagService();

  /// The event being edited (as loaded from the database)
  Event? event;

  /// The current user's club memberships
  List<Membership> userMemberships = <Membership>[];

  bool isLoading = true;
  bool isSaving = false;
  bool isPublic = true;

  TextEditingController titleController = TextEditingController();
  TextEditingController descriptionController = TextEditingController();
  TextEditingController locationController = TextEditingController();
  TextEditingController capacityController = TextEditingController();
  TextEditingController meetingLinkController = TextEditingController();
  TextEditingController minCapController = TextEditingController();
  MultiSelectController<String> multiSelectController =
      MultiSelectController<String>();

  bool virtualChecked = false;
  bool allDayChecked = false;

  /// "official" (for a club) or "casual"
  String category = "casual";

  DateTime? selectedStartDate;
  DateTime? selectedEndDate;
  TimeOfDay? selectedStartTime;
  TimeOfDay? selectedEndTime;

  /// The ID of the club this event is for (when category is "official")
  String? selectedClubId;

  /// The tags selected for this event
  List<String> selectedTags = <String>[];

  /// A NEW image picked while editing (null = keep the current image)
  XFile? selectedImage;
  ImagePicker picker = ImagePicker();

  void showMessage(String text, {bool isError = false}) {
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: isError
            ? const Duration(seconds: 6)
            : const Duration(seconds: 4),
      ),
    );
  }

  /// The clubs the current user owns or is an admin of
  List<Membership> get adminMemberships => userMemberships
      .where(
        (Membership m) => m.role == OrgRole.owner || m.role == OrgRole.admin,
      )
      .toList();

  /// Returns whether the current user manages at least one club
  bool isAdmin() => adminMemberships.isNotEmpty;

  /// Only the creator, a host, or an owner/admin of the event's club can edit.
  bool canEdit() {
    final Event? e = event;
    if (e == null) return false;
    if (e.createdBy == widget.currentUserId) return true;
    if (e.hostIds.contains(widget.currentUserId)) return true;
    final String? orgId = e.organizationId;
    return orgId != null &&
        adminMemberships.any((Membership m) => m.orgId == orgId);
  }

  /// Returns whether the user is the creator, used for public/private visibility toggle
  bool isCreator() => event != null && event!.createdBy == widget.currentUserId;

  /// Loads the event and the user's memberships, and fills in the form
  Future<void> loadInitialData() async {
    try {
      final Event? loaded = await firestoreService.getEvent(widget.eventId);
      final List<Membership> memberships = await firestoreService
          .streamMyMemberships(widget.currentUserId)
          .first;
      if (!mounted) return;
      setState(() {
        event = loaded;
        userMemberships = memberships;
        if (loaded != null) fillForm(loaded);
        isLoading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage('Failed to load Event Details due to a connection issue: $e');
    } on Error catch (e) {
      if (!mounted) return;
      setState(() => isLoading = false);
      showMessage('Error loading event: $e');
    }
  }

  /// Puts the event's current values into the form fields
  void fillForm(Event e) {
    titleController.text = e.title;
    descriptionController.text = e.description;
    locationController.text = e.location.name;
    capacityController.text = e.capacity?.toString() ?? '';
    virtualChecked = e.location.isVirtual;
    meetingLinkController.text = e.location.meetingUrl ?? '';
    allDayChecked = e.allDay;
    isPublic = e.visibility == EventVisibility.public;
    category = e.category == 'official' ? 'official' : 'casual';
    selectedClubId = e.organizationId;
    selectedTags = List<String>.from(e.tags);
    selectedStartDate = DateTime(
      e.startTime.year,
      e.startTime.month,
      e.startTime.day,
    );
    selectedEndDate = DateTime(e.endTime.year, e.endTime.month, e.endTime.day);
    selectedStartTime = TimeOfDay.fromDateTime(e.startTime);
    selectedEndTime = TimeOfDay.fromDateTime(e.endTime);
  }

  @override
  void initState() {
    super.initState();
    loadInitialData();
  }

  /// Selects an image from the gallery and compresses it
  Future<void> pickImageFromGalleryAndDisplay() async {
    try {
      final XFile? image = await picker.pickImage(source: ImageSource.gallery);
      if (image == null) return;
      final XFile? compressed = await imageService.compressFile(image);
      if (compressed == null) {
        showMessage('Could not compress that image.');
        return;
      }
      final int size = await compressed.length();
      if (size >= 100000) {
        showMessage('Compressed size: $size bytes. File too large to upload.');
        return;
      }
      setState(() => selectedImage = compressed);
    } on Exception catch (e) {
      showMessage(
        'Failed to access or compress image to size for database: $e',
      );
    } on Error catch (e) {
      showMessage('Could not pick image: $e');
    }
  }

  /// Reverts Firebase edits if syncing the Algolia search index failed,
  /// keeping Firebase and Algolia in sync and notifying the user.
  Future<void> _revertEventChanges({
    required Map<String, Object?> previousChanges,
    required EventVisibility previousVisibility,
    required bool visibilityChanged,
    String? errorDetail,
  }) async {
    try {
      await firestoreService.updateEvent(widget.eventId, previousChanges);
      if (visibilityChanged) {
        await firestoreService.setEventVisibility(
          widget.eventId,
          widget.currentUserId,
          previousVisibility,
        );
      }
      final String detail = errorDetail == null ? '' : ' ($errorDetail)';
      showMessage(
        'Failed to update search index$detail. '
        'Event changes were reverted in Firebase to keep search in sync. '
        'Please try again.',
        isError: true,
      );
    } on Object catch (rollbackError) {
      showMessage(
        'Event changes were saved to Firebase, failed to update search, '
        'and could not be reverted automatically: $rollbackError',
        isError: true,
      );
    }
  }

  /// Validates the form and saves the changes to the existing event
  Future<void> submitForm() async {
    if (isSaving) return;
    if (!eventFormKey.currentState!.validate()) {
      showMessage('Form validation failed', isError: true);
      return;
    }
    final Event? currentEvent = event;
    if (currentEvent == null || !canEdit()) {
      showMessage(
        'You do not have permission to edit this event.',
        isError: true,
      );
      return;
    }

    setState(() => isSaving = true);
    bool firestoreUpdated = false;
    bool visibilityUpdated = false;
    Map<String, Object?> previousChanges = <String, Object?>{};
    try {
      String? newImageUrl;
      bool errorShown = false;
      if (selectedImage != null) {
        try {
          newImageUrl = await imageService.uploadImageToImgbb(selectedImage);
        } on Exception catch (e) {
          errorShown = true;
          final String text = e.toString();
          showMessage('Image Failed to Upload: $text', isError: true);
        }
        if (newImageUrl == null && !errorShown) {
          showMessage('Image upload failed. Event not saved.', isError: true);
          return;
        }
      }

      final DateTime startDate = selectedStartDate!;
      final DateTime endDate = selectedEndDate ?? startDate;
      final DateTime startDateTime = DateTime(
        startDate.year,
        startDate.month,
        startDate.day,
        allDayChecked ? 0 : (selectedStartTime?.hour ?? 0),
        allDayChecked ? 0 : (selectedStartTime?.minute ?? 0),
      );
      final DateTime endDateTime = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        allDayChecked ? 23 : (selectedEndTime?.hour ?? 23),
        allDayChecked ? 59 : (selectedEndTime?.minute ?? 59),
      );
      if (endDateTime.isBefore(startDateTime)) {
        showMessage('The event can\'t end before it starts.', isError: true);
        return;
      }

      // Which club the event belongs to (official events only).
      String? orgId;
      String? orgName;
      if (category == 'official' && selectedClubId != null) {
        orgId = selectedClubId;
        final Iterable<Membership> match = userMemberships.where(
          (Membership m) => m.orgId == orgId,
        );
        orgName = match.isNotEmpty
            ? match.first.orgName
            : currentEvent.organizationName; // keep the existing name copy
      }

      // Only the fields the form edits. createdBy, attendeeCount, status and createdAt are left alone, so the event keeps its owner and RSVPs.
      final Map<String, Object?> changes = <String, Object?>{
        'title': titleController.text.trim(),
        'description': descriptionController.text.trim(),
        'category': category,
        'organizationId': orgId,
        'organizationName': orgName,
        'startTime': Timestamp.fromDate(startDateTime),
        'endTime': Timestamp.fromDate(endDateTime),
        'allDay': allDayChecked,
        'location': EventLocation(
          name: locationController.text.trim(),
          address: currentEvent.location.address,
          geo: currentEvent.location.geo,
          isVirtual: virtualChecked,
          meetingUrl: virtualChecked ? meetingLinkController.text.trim() : null,
        ).toMap(),
        'capacity': int.tryParse(capacityController.text.trim()),
        'tags': selectedTags,
        'imageUrl': newImageUrl,
      };

      previousChanges = <String, Object?>{
        'title': currentEvent.title,
        'description': currentEvent.description,
        'category': currentEvent.category,
        'organizationId': currentEvent.organizationId,
        'organizationName': currentEvent.organizationName,
        'startTime': Timestamp.fromDate(currentEvent.startTime),
        'endTime': Timestamp.fromDate(currentEvent.endTime),
        'allDay': currentEvent.allDay,
        'location': currentEvent.location.toMap(),
        'capacity': currentEvent.capacity,
        'tags': List<String>.from(currentEvent.tags),
        if (newImageUrl != null) 'imageUrl': currentEvent.imageUrl,
      };

      final EventVisibility updatedVisibility = isCreator()
          ? (isPublic ? EventVisibility.public : EventVisibility.membersOnly)
          : currentEvent.visibility;

      /// Saves to the event's existing document (same ID, no copies). If the title/times/location changed, attendees calendars get updated too.
      await firestoreService.updateEvent(widget.eventId, changes);
      firestoreUpdated = true;
      if (isCreator() && updatedVisibility != currentEvent.visibility) {
        await firestoreService.setEventVisibility(
          widget.eventId,
          widget.currentUserId,
          updatedVisibility,
        );
        visibilityUpdated = true;
      }

      final bool searchSynced = await updateSearchIndex(
        currentEvent.visibility,
        updatedVisibility,
      );
      if (!searchSynced) {
        await _revertEventChanges(
          previousChanges: previousChanges,
          previousVisibility: currentEvent.visibility,
          visibilityChanged: visibilityUpdated,
        );
        return;
      }

      // Refresh so the page shows what's now saved.
      final Event? saved = await firestoreService.getEvent(widget.eventId);
      if (mounted) {
        setState(() {
          event = saved ?? event;
          selectedImage = null;
        });
      }
      showMessage('Event Updated Successfully!');
    } on Exception catch (e) {
      if (firestoreUpdated) {
        await _revertEventChanges(
          previousChanges: previousChanges,
          previousVisibility: currentEvent.visibility,
          visibilityChanged: visibilityUpdated,
          errorDetail: e.toString(),
        );
      } else {
        showMessage(
          'Event Not Updated: Network error saving event: $e',
          isError: true,
        );
      }
    } on Error catch (e) {
      if (firestoreUpdated) {
        await _revertEventChanges(
          previousChanges: previousChanges,
          previousVisibility: currentEvent.visibility,
          visibilityChanged: visibilityUpdated,
          errorDetail: e.toString(),
        );
      } else {
        showMessage('Event Not Updated: Error saving event: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  /// Updates the event's search entry by its ID (overwrites, no duplicates).
  /// If an event is private, the event is hidden from search results.
  /// Returns true if Algolia succeeded (or no Algolia change was needed), and false if Algolia failed.
  Future<bool> updateSearchIndex(
    EventVisibility previousVisibility,
    EventVisibility updatedVisibility,
  ) async {
    try {
      if (updatedVisibility == EventVisibility.public) {
        final String indexId = await SearchService().createIndex(
          'event',
          titleController.text.trim(),
          descriptionController.text.trim(),
          widget.eventId,
          selectedTags,
          category,
        );
        return indexId.isNotEmpty;
      }
      if (previousVisibility == EventVisibility.public) {
        await SearchService().deleteIndex(widget.eventId);
      }
      return true;
    } on Exception catch (e) {
      debugPrint(
        'Event saved, but the search index was not updated due to Network Error: $e',
      );
      return false;
    } on Error catch (e) {
      debugPrint(
        'Event saved, but the search index was not updated due to Error: $e',
      );
      return false;
    }
  }

  @override
  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    locationController.dispose();
    capacityController.dispose();
    meetingLinkController.dispose();
    multiSelectController.dispose();
    minCapController.dispose();
    // cleanUp throws if nothing was compressed, so ignore that error
    imageService.cleanUp().catchError((Object _) {});
    super.dispose();
  }

  // Form fields (same as the event creation form)

  String? requiredText(String? value) => (value == null || value.trim().isEmpty)
      ? 'You must fill this section out'
      : null;

  Widget buildTitleField() {
    return AppTextField(
      label: 'Event Title',
      controller: titleController,
      validator: requiredText,
    );
  }

  /// Shows the new image if one was picked, otherwise the current one
  Widget displayPicture() {
    if (selectedImage != null) {
      return Image.file(File(selectedImage!.path));
    }
    final String? url = event?.imageUrl;
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
            const Text('Current image could not load.'),
      );
    }
    return const Text('No image. Tap to add one.');
  }

  Widget buildImageGetter() {
    final AppStyle style = context.style;
    return GestureDetector(
      onTap: () async => pickImageFromGalleryAndDisplay(),
      child: Container(
        height: style.s(120),
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.white,
          border: Border.all(color: AppInputColors.border),
          borderRadius: BorderRadius.circular(style.radius),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(style.radius),
          child: displayPicture(),
        ),
      ),
    );
  }

  Widget buildDescriptionField() {
    return AppTextField(
      label: 'Event Description',
      controller: descriptionController,
      maxLines: 4,
      validator: requiredText,
    );
  }

  Widget buildLocationField() {
    return AppTextField(
      label: 'Event Location',
      controller: locationController,
      validator: (String? value) {
        if (!virtualChecked && (value == null || value.trim().isEmpty)) {
          return 'You must fill this section out';
        }
        return null;
      },
    );
  }

  Widget buildDatePicker({required bool isStart}) {
    final DateTime? selected = isStart ? selectedStartDate : selectedEndDate;
    return FormField<DateTime>(
      validator: (DateTime? _) =>
          selected == null ? 'You must fill this out.' : null,
      builder: (FormFieldState<DateTime> state) {
        final String buttonText = selected == null
            ? (isStart ? 'Start Date' : 'End Date')
            : '${selected.month}/${selected.day}/${selected.year}';
        return ElevatedButton(
          onPressed: () async {
            final DateTime? picked = await showDatePicker(
              context: context,
              initialDate: selected ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                if (isStart) {
                  selectedStartDate = picked;
                } else {
                  selectedEndDate = picked;
                }
              });
            }
          },
          child: Text(buttonText),
        );
      },
    );
  }

  Widget buildDateRow() {
    final AppStyle style = context.style;
    return Row(
      children: <Widget>[
        Expanded(child: buildDatePicker(isStart: true)),
        SizedBox(width: style.spaceSmall),
        Expanded(child: buildDatePicker(isStart: false)),
      ],
    );
  }

  ///Builds the checkbox specifying whether the event is an all-day event
  Widget buildAllDayCheckbox() {
    return Expanded(
      child: AppCheckbox(
        label: 'All Day?',
        value: allDayChecked,
        onChanged: (bool value) {
          setState(() {
            allDayChecked = value;
          });
        },
      ),
    );
  }

  Widget buildVirtualCheckbox() {
    return Expanded(
      child: AppCheckbox(
        label: 'Virtual?',
        value: virtualChecked,
        onChanged: (bool value) {
          setState(() {
            virtualChecked = value;
          });
        },
      ),
    );
  }

  ///Builds the virtual event checkbox, the conditional meeting link input field, and the all day checkbox
  Widget buildCheckboxRow() {
    final AppStyle style = context.style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            buildVirtualCheckbox(),
            SizedBox(width: style.spaceSmall),
            buildAllDayCheckbox(),
          ],
        ),
        if (virtualChecked) ...<Widget>[
          SizedBox(height: style.spaceSmall),
          AppTextField(
            label: 'Link - Meeting',
            controller: meetingLinkController,
            isRequired: true,
          ),
        ],
      ],
    );
  }

  Widget buildTimePicker({required bool isStart}) {
    final TimeOfDay? selected = isStart ? selectedStartTime : selectedEndTime;
    return FormField<TimeOfDay>(
      validator: (TimeOfDay? _) => (!allDayChecked && selected == null)
          ? 'You must fill this out.'
          : null,
      builder: (FormFieldState<TimeOfDay> state) {
        final String buttonText = selected == null
            ? (isStart ? 'Start Time' : 'End Time')
            : selected.format(state.context);
        return ElevatedButton(
          onPressed: () async {
            final TimeOfDay? picked = await showTimePicker(
              context: context,
              initialTime: selected ?? TimeOfDay.now(),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                if (isStart) {
                  selectedStartTime = picked;
                } else {
                  selectedEndTime = picked;
                }
              });
            }
          },
          child: Text(buttonText),
        );
      },
    );
  }

  Widget buildTimeRow() {
    if (allDayChecked) return const SizedBox.shrink();
    final AppStyle style = context.style;
    return Row(
      children: <Widget>[
        Expanded(child: buildTimePicker(isStart: true)),
        SizedBox(width: style.spaceSmall),
        Expanded(child: buildTimePicker(isStart: false)),
      ],
    );
  }

  ///Builds the text field for maximum attendee capacity
  Widget buildCapacityField(bool isMin) {
    TextEditingController control = capacityController;
    String label = 'Maxiumum Attendance';
    if (isMin) {
      control = minCapController;
      label = 'Minimum Attendance';
    }
    return AppTextField(
      label: label,
      controller: control,
      keyboardType: TextInputType.number,
      validator: (String? value) {
        if (value == null || value.isEmpty) {
          return null;
        }
        if (int.tryParse(value.trim()) == null) {
          return 'Please enter a valid number';
        }
        return null;
      },
    );
  }

  /// Official club event vs. casual event (only shown to club owners/admins)
  Widget buildEventTypeDropdown() {
    if (!isAdmin()) return const SizedBox.shrink();
    return AppDropdown<String>(
      key: ValueKey<String>(category),
      label: 'Select Event Type',
      value: category,
      options: const <AppDropdownOption<String>>[
        AppDropdownOption<String>(
          'official',
          'Event for Official Organization or Club',
        ),
        AppDropdownOption<String>('casual', 'All Other Events'),
      ],
      onChanged: (String? value) {
        if (value != null) setState(() => category = value);
      },
    );
  }

  /// Which of the user's clubs the event is for (official events only)
  Widget buildClubDropdown() {
    if (category != 'official') return const SizedBox.shrink();
    final String? validClubId =
        adminMemberships.any((Membership m) => m.orgId == selectedClubId)
        ? selectedClubId
        : null;
    return AppDropdown<String>(
      key: ValueKey<String?>(validClubId),
      label: 'Select the Club the Event is for',
      value: validClubId,
      isRequired: true,
      options: <AppDropdownOption<String>>[
        for (final Membership m in adminMemberships)
          AppDropdownOption<String>(m.orgId, m.orgName),
      ],
      onChanged: (String? value) {
        if (value != null) setState(() => selectedClubId = value);
      },
    );
  }

  Widget buildTagsDropdown() {
    final AppStyle style = context.style;
    return MultiDropdown<String>(
      controller: multiSelectController,
      fieldDecoration: FieldDecoration(
        labelText: 'Tags',
        hintText: 'Select Tags',
        labelStyle: const TextStyle(color: AppInputColors.label),
        hintStyle: const TextStyle(color: AppInputColors.hint),
        backgroundColor: AppColors.white,
        borderRadius: style.radius,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.radius),
          borderSide: const BorderSide(color: AppInputColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(style.radius),
          borderSide: const BorderSide(color: AppColors.purple, width: 2),
        ),
      ),
      items: tagService
          .fetchTags()
          .map(
            (String tag) => DropdownItem<String>(
              label: tag,
              value: tag,
              selected: selectedTags.contains(tag),
            ),
          )
          .toList(),
      onSelectionChange: (List<String> selectedItems) {
        setState(() => selectedTags = selectedItems);
      },
    );
  }

  ///Builds the row containing both min and max capacity
  Widget buildCapacityRow() {
    final AppStyle style = context.style;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildCapacityField(true),
        SizedBox(height: style.spaceMedium),
        buildCapacityField(false),
      ],
    );
  }

  ///Builds the row containings the checkboxes for public and private (hopefully)
  Widget buildIsPublicRow() {
    if (!isCreator()) {
      return const SizedBox.shrink();
    }
    return AppCheckbox(
      label: 'Public event (anyone can find it)',
      value: isPublic,
      onChanged: (bool value) {
        setState(() {
          isPublic = value;
        });
      },
    );
  }

  Widget buildSaveButton() {
    return ElevatedButton(
      onPressed: isSaving ? null : () async => submitForm(),
      child: Text(isSaving ? 'Saving...' : 'Save Changes'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (event == null) {
      return const Center(child: Text('Event not found.'));
    }
    if (!canEdit()) {
      return const Center(
        child: Text(
          'Only the event creator, a host, or a club admin can edit this event.',
        ),
      );
    }

    final AppStyle style = context.style;
    final SizedBox gap = SizedBox(height: style.spaceMedium);

    return Form(
      key: eventFormKey,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: style.spaceMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            buildImageGetter(),
            gap,
            buildTitleField(),
            gap,
            buildDescriptionField(),
            gap,
            buildLocationField(),
            SizedBox(height: style.spaceSmall),
            buildCheckboxRow(), //oo i see an issue
            gap,
            buildDateRow(),
            if (!allDayChecked) ...<Widget>[
              SizedBox(height: style.spaceSmall),
              buildTimeRow(),
            ],
            gap,
            buildCapacityRow(),
            if (isAdmin()) ...<Widget>[gap, buildEventTypeDropdown()],
            if (category == 'official') ...<Widget>[gap, buildClubDropdown()],
            gap,
            buildTagsDropdown(),
            if (isCreator()) ...<Widget>[
              SizedBox(height: style.spaceSmall),
              buildIsPublicRow(),
            ],
            SizedBox(height: style.spaceLarge),
            buildSaveButton(), //add protections
          ],
        ),
      ),
    );
  }
}
