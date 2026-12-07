import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:multi_dropdown/multi_dropdown.dart';

import '../../models/app_user.dart';
import '../../models/club_options.dart';
import '../../models/organization.dart';
import '../../services/firestore_service.dart';
import '../../services/image_service.dart';
import '../../services/search_service.dart';
import '../../services/tag_service.dart';

/// A form for creating a new club. It has the same fields as the club editing
/// page (club_Editing.dart), starts empty, and makes the current user the
/// club's owner.
class ClubCreateForm extends StatefulWidget {
  final String currentUserId;
  final FirestoreService? firestoreService;
  final ImageService? imageService;
  final ImagePicker? imagePicker;

  /// Called with the new club's ID after it's created (e.g. to open its page).
  final ValueChanged<String>? onCreated;

  const ClubCreateForm({
    Key? super.key,
    required String this.currentUserId,
    FirestoreService? this.firestoreService,
    ImageService? this.imageService,
    ImagePicker? this.imagePicker,
    ValueChanged<String>? this.onCreated,
  });

  @override
  ClubCreateFormState createState() {
    return ClubCreateFormState();
  }
}

class ClubCreateFormState extends State<ClubCreateForm> {
  final GlobalKey<FormState> clubFormKey = GlobalKey<FormState>();
  late ImageService imageService;
  late FirestoreService firestoreService;
  late ImagePicker picker;
  TagService tagService = TagService();

  /// The current user's profile; they become the club's owner
  AppUser? owner;
  bool isLoading = true;
  bool isSaving = false;

  /// Set after the club is created, so the form can't create it twice
  String? createdOrgId;
  String? createdOrgName;

  TextEditingController nameController = TextEditingController();
  TextEditingController descriptionController = TextEditingController();
  TextEditingController contactEmailController = TextEditingController();
  TextEditingController instagramController = TextEditingController();
  TextEditingController discordController = TextEditingController();
  TextEditingController meetingLocationController = TextEditingController();
  MultiSelectController<String> tagsController = MultiSelectController<String>();

  String? selectedCategory;
  List<String> selectedTags = <String>[];
  String? selectedMeetingDay;
  TimeOfDay? selectedMeetingTime;

  bool isPublic = true;
  bool requiresApproval = false;

  XFile? selectedLogo;
  XFile? selectedBanner;

  void showMessage(String text, {bool isError = false}) {
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration:
            isError ? const Duration(seconds: 6) : const Duration(seconds: 4),
      ),
    );
  }

  /// Loads the current user's profile (needed to make them the owner)
  Future<void> loadInitialData() async {
    try {
      final AppUser? user = await firestoreService.getUser(widget.currentUserId);
      if (!mounted) return;
      setState(() {
        owner = user;
        isLoading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
      showMessage('Error loading your profile: $e', isError: true);
    }
  }

  @override
  void initState() {
    super.initState();
    imageService = widget.imageService ?? ImageService();
    firestoreService = widget.firestoreService ?? FirestoreService();
    picker = widget.imagePicker ?? ImagePicker();
    loadInitialData();
  }

  /// Picks an image from the gallery and compresses it with ImageService
  Future<void> pickImage({required bool isLogo}) async {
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
      setState(() {
        if (isLogo) {
          selectedLogo = compressed;
        } else {
          selectedBanner = compressed;
        }
      });
    } on Object catch (e) {
      showMessage('Could not pick image: $e');
    }
  }

  Map<String, String> nonBlank(Map<String, String?> fields) {
    final Map<String, String> result = <String, String>{};
    fields.forEach((String key, String? value) {
      final String text = value?.trim() ?? '';
      if (text.isNotEmpty) result[key] = text;
    });
    return result;
  }

  /// Deletes the newly created club from Firebase if Algolia search indexing
  /// failed, keeping Firebase and Algolia in sync and notifying the user.
  Future<void> _revertCreatedClub(
    String orgId,
    String ownerId, {
    String? errorDetail,
  }) async {
    try {
      await firestoreService.deleteOrganization(orgId, ownerId);
      final String detail = errorDetail == null ? '' : ' ($errorDetail)';
      showMessage(
        'Failed to upload club to search$detail. '
        'The club was removed from Firebase to keep search in sync. '
        'Please try again.',
        isError: true,
      );
    } on Object catch (rollbackError) {
      showMessage(
        'Club was saved to Firebase, failed to upload to search, '
        'and could not be removed automatically: $rollbackError',
        isError: true,
      );
    }
  }

  /// Validates the form and creates the club in Firestore
  Future<void> submitForm() async {
    if (isSaving || createdOrgId != null) return; // never create twice
    if (!clubFormKey.currentState!.validate()) {
      showMessage('Form validation failed', isError: true);
      return;
    }
    final AppUser? creator = owner;
    if (creator == null) {
      showMessage(
        'Your profile isn\'t loaded, so the club can\'t be created.',
        isError: true,
      );
      return;
    }

    setState(() {
      isSaving = true;
    });
    String? newId;
    try {
      String? logoUrl;
      String? bannerUrl;
      try {
        if (selectedLogo != null) {
          logoUrl = await imageService.uploadImageToImgbb(selectedLogo);
          if (logoUrl == null) {
            showMessage('Logo upload failed. Club not created.', isError: true);
            return;
          }
        }
        if (selectedBanner != null) {
          bannerUrl = await imageService.uploadImageToImgbb(selectedBanner);
          if (bannerUrl == null) {
            showMessage('Banner upload failed. Club not created.', isError: true);
            return;
          }
        }
      } on Exception catch (e) {
        final String text = e.toString();
        showMessage('Image Failed to Upload: $text', isError: true);
      }
      final String email = contactEmailController.text.trim();
      final Organization newClub = Organization(
        id: '', // Firestore picks the ID
        name: nameController.text.trim(),
        ownerId: creator.id,
        description: descriptionController.text.trim(),
        category: selectedCategory ?? '',
        tags: selectedTags,
        logoUrl: logoUrl,
        bannerUrl: bannerUrl,
        contactEmail: email.isEmpty ? null : email,
        socialLinks: nonBlank(<String, String?>{
          'instagram': instagramController.text,
          'discord': discordController.text,
        }),
        meetingInfo: nonBlank(<String, String?>{
          'day': selectedMeetingDay,
          'time': selectedMeetingTime == null
              ? null
              : ClubOptions.formatTime(selectedMeetingTime!),
          'location': meetingLocationController.text,
        }),
        isPublic: isPublic,
        requiresApproval: requiresApproval,
      );

      // Creates the club AND makes the creator its owner (in the club's
      // members list and in their "My Clubs" list), all in one step.
      newId = await firestoreService.createOrganization(newClub, creator);
      if (newClub.isPublic) {
        final bool searchSynced = await addToSearchIndex(newId, newClub);
        if (!searchSynced) {
          await _revertCreatedClub(newId, creator.id);
          return;
        }
      }

      if (mounted) {
        setState(() {
          createdOrgId = newId;
          createdOrgName = newClub.name;
        });
      }
      showMessage('Club Created Successfully!');
      widget.onCreated?.call(newId);
    } on Object catch (e) {
      if (newId != null) {
        await _revertCreatedClub(newId, creator.id, errorDetail: e.toString());
      } else {
        showMessage('Club Not Created: Error saving club: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  /// Adds the new club to search. Returns true if indexing succeeded,
  /// or false if Algolia failed.
  Future<bool> addToSearchIndex(String orgId, Organization club) async {
    try {
      final String indexId = await SearchService().createIndex(
        'club',
        club.name,
        club.description,
        orgId,
        club.tags,
        'official',
      );
      return indexId.isNotEmpty;
    } on Object catch (e) {
      debugPrint('Club created, but it was not added to search: $e');
      return false;
    }
  }

  /// Empties the form so another club can be created
  void resetForm() {
    setState(() {
      createdOrgId = null;
      createdOrgName = null;
      nameController.clear();
      descriptionController.clear();
      contactEmailController.clear();
      instagramController.clear();
      discordController.clear();
      meetingLocationController.clear();
      // A fresh controller, since the old tag dropdown is no longer on screen
      tagsController.dispose();
      tagsController = MultiSelectController<String>();
      selectedCategory = null;
      selectedTags = <String>[];
      selectedMeetingDay = null;
      selectedMeetingTime = null;
      isPublic = true;
      requiresApproval = false;
      selectedLogo = null;
      selectedBanner = null;
    });
  }

  @override
  void dispose() {
    nameController.dispose();
    descriptionController.dispose();
    contactEmailController.dispose();
    instagramController.dispose();
    discordController.dispose();
    meetingLocationController.dispose();
    tagsController.dispose();
    //cleanUp throws if nothing was compressed, so ignore that error
    imageService.cleanUp().catchError((Object _) {});
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Form fields (same as the club editing page)
  // ---------------------------------------------------------------------------

  /// A tap-to-pick image box that shows a preview (like the event pages)
  Widget buildImagePicker({
    required String label,
    required XFile? selected,
    required bool isLogo,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Center(child: Text(label)),
        GestureDetector(
          onTap: () async => pickImage(isLogo: isLogo), 
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).primaryColor)),
            height: 100,
            width: double.infinity,
            alignment: Alignment.center,
            child: selected == null
                ? Text('No $label. Tap to add one. (Optional)')
                : Image.file(File(selected.path), fit: BoxFit.contain),
          ),
        ),
      ],
    );
  }

  Widget buildNameField() {
    return TextFormField(
      controller: nameController,
      decoration: const InputDecoration(
        labelText: 'Club Name',
        border: UnderlineInputBorder(),
      ),
      validator: (String? value) {
        if (value == null || value.trim().isEmpty) {
          return 'This section must be filled out.';
        }
        return null;
      },
    );
  }

  Widget buildDescriptionField() {
    return TextFormField(
      controller: descriptionController,
      decoration: const InputDecoration(
        labelText: 'Club Description',
        border: UnderlineInputBorder(),
      ),
    );
  }

  /// Category dropdown (required)
  Widget buildCategoryDropdown() {
    return FormField<String>(
      validator: (String? _) =>
          selectedCategory == null ? 'Select a category for this club' : null,
      builder: (FormFieldState<String> state) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DropdownMenu<String>(
            expandedInsets: EdgeInsets.zero,
            initialSelection: selectedCategory,
            label: const Text('Category'),
            onSelected: (String? value) {
              if (value != null) {
                state.didChange(value);
                setState(() => selectedCategory = value);
              }
            },
            dropdownMenuEntries: <DropdownMenuEntry<String>>[
              for (final String c in ClubOptions.categories)
                DropdownMenuEntry<String>(value: c, label: c),
            ],
          ),
          if (state.hasError)
            Text(state.errorText!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    );
  }

  /// Tags multi-select, using the same TagService list as events
  Widget buildTagsDropdown() {
    return MultiDropdown<String>(
      controller: tagsController,
      fieldDecoration: FieldDecoration(hintText: 'Select Tags'),
      items: tagService
          .fetchTags()
          .map((String tag) => DropdownItem<String>(
                label: tag,
                value: tag,
                selected: selectedTags.contains(tag),
              ))
          .toList(),
      onSelectionChange: (List<String> selectedItems) {
        setState(() => selectedTags = selectedItems);
      },
    );
  }

  Widget buildContactEmailField() {
    return TextFormField(
      controller: contactEmailController,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(
        labelText: 'Contact Email',
        border: UnderlineInputBorder(),
      ),
      validator: (String? value) {
        final String text = value?.trim() ?? '';
        if (text.isEmpty) return null; //optional
        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
          return 'Please enter a valid email address';
        }
        return null;
      },
    );
  }

  Widget buildSocialLinksFields() {
    return Column(
      children: <Widget>[
        TextFormField(
          controller: instagramController,
          decoration: const InputDecoration(labelText: 'Instagram Link'),
        ),
        TextFormField(
          controller: discordController,
          decoration: const InputDecoration(labelText: 'Discord Link'),
        ),
      ],
    );
  }


  /// Meeting day dropdown
  Widget buildMeetingday(){
    return DropdownMenu<String>(
      expandedInsets: EdgeInsets.zero,
      initialSelection: selectedMeetingDay,
      label: const Text('Meeting Day'),
      onSelected: (String? value) =>
        setState(() => selectedMeetingDay = value),
      dropdownMenuEntries: <DropdownMenuEntry<String>>[
        for (final String d in ClubOptions.meetingDays)
          DropdownMenuEntry<String>(value: d, label: d),
      ],
    );
  }
  /// Meeting day dropdown, meeting time picker, and meeting location
  Widget buildMeetingInfoFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // buildMeetingday(),
        Row(
          children: <Widget>[
            Expanded(flex: 14, child: buildMeetingday()), //if u think this looks bad u can move buildMeetingday() up, delete this expanded, and then delete the 2 flex: # below
            Expanded(
              flex: 12,
              child: ElevatedButton(
                onPressed: () async {
                  final TimeOfDay? picked = await showTimePicker(
                    context: context,
                    initialTime: selectedMeetingTime ??
                        const TimeOfDay(hour: 18, minute: 0),
                  );
                  if (picked != null) {
                    setState(() => selectedMeetingTime = picked);
                  }
                },
                child: Text(selectedMeetingTime == null
                    ? 'Meeting Time'
                    : ClubOptions.formatTime(selectedMeetingTime!),
                    ),
              ),
            ),
            if(selectedMeetingTime != null)
              Expanded(
                flex: 5,
                child: TextButton(
                  onPressed: () => setState(() => selectedMeetingTime = null),
                  child: const Text('Clear time'),
                ),
              )
          ],
        ),
        TextFormField(
          controller: meetingLocationController,
          decoration: const InputDecoration(labelText: 'Meeting Location'),
        ),
      ],
    );
  }

  Widget buildIsPublicRow() {
    return Row(
      children: <Widget>[
        Checkbox(
          value: isPublic,
          onChanged: (bool? value) {
            setState(() {
              isPublic = value ?? true;
            });
          },
        ),
        const Text('Public club (anyone can find it)'),
      ],
    );
  }

  Widget buildRequiresApprovalRow() {
    return Row(
      children: <Widget>[
        Checkbox(
          value: requiresApproval,
          onChanged: (bool? value) {
            setState(() {
              requiresApproval = value ?? false;
            });
          },
        ),
        const Text('Joining requires approval'),
      ],
    );
  }

  Widget buildCreateButton() {
    return ElevatedButton(
      onPressed: isSaving ? null : () async { await submitForm(); },
      child: Text(isSaving ? 'Creating...' : 'Create Club'),
    );
  }

  /// Shown after the club is created, instead of the form
  Widget buildCreatedView() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('"$createdOrgName" was created!'),
          const SizedBox(height: 4),
          const Text('You are its owner.'),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: resetForm,
            child: const Text('Create another club'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (owner == null) {
      return const Center(
          child: Text('Your profile could not be loaded, so you can\'t '
              'create a club yet.'));
    }
    if (createdOrgId != null) {
      return buildCreatedView();
    }
    return Form(
      key: clubFormKey,
      child: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            buildImagePicker(
              label: 'Logo',
              selected: selectedLogo,
              isLogo: true,
            ),
            buildImagePicker(
              label: 'Banner',
              selected: selectedBanner,
              isLogo: false,
            ),
            buildNameField(),
            buildDescriptionField(),
            buildCategoryDropdown(),
            buildTagsDropdown(),
            buildContactEmailField(),
            buildSocialLinksFields(),
            buildMeetingInfoFields(),
            buildIsPublicRow(),
            buildRequiresApprovalRow(),
            buildCreateButton(),
          ],
        ),
      ),
    );
  }
}
