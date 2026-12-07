import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:multi_dropdown/multi_dropdown.dart';

import '../../models/club_options.dart';
import '../../models/organization.dart';
import '../../services/firestore_service.dart';
import '../../services/image_service.dart';
import '../../services/search_service.dart';
import '../../services/tag_service.dart';

/// A form for editing an existing club. It starts filled in with the club's
/// current info and saves back to the SAME club (same ID, never a copy).
/// Only the club's owner or an admin can edit.
class ClubEditForm extends StatefulWidget {
  final String orgId;
  final String currentUserId;
  final FirestoreService? firestoreService;
  final ImageService? imageService;
  final ImagePicker? imagePicker;

  const ClubEditForm({
    Key? super.key,
    required String this.orgId,
    required String this.currentUserId,
    FirestoreService? this.firestoreService,
    ImageService? this.imageService,
    ImagePicker? this.imagePicker,
  });

  @override
  ClubEditFormState createState() {
    return ClubEditFormState();
  }
}

class ClubEditFormState extends State<ClubEditForm> {
  final GlobalKey<FormState> clubFormKey = GlobalKey<FormState>();
  late ImageService imageService;
  late FirestoreService firestoreService;
  late ImagePicker picker;
  TagService tagService = TagService();

  Organization? organization;
  bool isLoading = true;
  bool isSaving = false;

  TextEditingController nameController = TextEditingController();
  TextEditingController descriptionController = TextEditingController();
  TextEditingController contactEmailController = TextEditingController();
  TextEditingController instagramController = TextEditingController();
  TextEditingController discordController = TextEditingController();
  TextEditingController meetingLocationController = TextEditingController();
  MultiSelectController<String> tagsController = MultiSelectController<String>();

  /// The selected category (from ClubOptions.categories)
  String? selectedCategory;

  /// The selected tags (from TagService, plus any the club already had)
  List<String> selectedTags = <String>[];

  /// The selected meeting day (from ClubOptions.meetingDays)
  String? selectedMeetingDay;

  /// The selected meeting time
  TimeOfDay? selectedMeetingTime;

  /// The saved meeting time text, if it couldn't be read as a time
  String? oldMeetingTimeText;

  bool isPublic = true;
  bool requiresApproval = false;

  /// NEW images picked while editing (null = keep the current image)
  XFile? selectedLogo;
  XFile? selectedBanner;

  void showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool canEdit() {
    final Organization? org = organization;
    if (org == null) return false;
    return org.ownerId == widget.currentUserId ||
        org.adminIds.contains(widget.currentUserId);
  }

  Future<void> loadInitialData() async {
    try {
      final Organization? org = await firestoreService.getOrganization(widget.orgId);
      if (!mounted) return;
      setState(() {
        organization = org;
        if (org != null) fillForm(org);
        isLoading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
      showMessage('Failed to fetch club details: $e');
    } on Error catch (e) {
      if (!mounted) return;
      setState(() {
        isLoading = false;
      });
      showMessage('Error loading club: $e');
    }
  }

  /// Puts the club's current values into the form fields
  void fillForm(Organization org) {
    nameController.text = org.name;
    descriptionController.text = org.description;
    selectedCategory = org.category.isEmpty ? null : org.category;
    selectedTags = List<String>.from(org.tags);
    contactEmailController.text = org.contactEmail ?? '';
    instagramController.text = org.socialLinks['instagram'] ?? '';
    discordController.text = org.socialLinks['discord'] ?? '';
    final String? day = org.meetingInfo['day'];
    selectedMeetingDay = (day == null || day.isEmpty) ? null : day;
    final String? time = org.meetingInfo['time'];
    selectedMeetingTime = ClubOptions.parseTime(time);
    oldMeetingTimeText =
        (selectedMeetingTime == null && time != null && time.isNotEmpty)
            ? time
            : null;
    meetingLocationController.text = org.meetingInfo['location'] ?? '';
    isPublic = org.isPublic;
    requiresApproval = org.requiresApproval;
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
    } on Exception catch (e) {
      showMessage('Failed to access or convert image: $e');
    } on Error catch (e) {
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

  Future<void> submitForm() async {
    if (isSaving) return;
    if (!clubFormKey.currentState!.validate()) {
      showMessage('Form validation failed');
      return;
    }
    if (organization == null || !canEdit()) {
      showMessage('You do not have permission to edit this club.');
      return;
    }

    setState(() {
      isSaving = true;
    });
    try {
      String? newLogoUrl;
      String? newBannerUrl;
      try{
        if (selectedLogo != null) {
          newLogoUrl = await imageService.uploadImageToImgbb(selectedLogo);
          if (newLogoUrl == null) {
            showMessage('Logo upload failed. Club not saved.');
            return;
          }
        }
        if (selectedBanner != null) {
          newBannerUrl = await imageService.uploadImageToImgbb(selectedBanner);
          if (newBannerUrl == null) {
            showMessage('Banner upload failed. Club not saved.');
            return;
          }
        }
      } on Exception catch(e){
        String text = e.toString();
        showMessage('Image Failed to Upload: $text');
      }
      final String email = contactEmailController.text.trim();
      final String? meetingTime = selectedMeetingTime != null
          ? ClubOptions.formatTime(selectedMeetingTime!)
          : oldMeetingTimeText;
      final Map<String, Object?> changes = <String, Object?>{
        'name': nameController.text.trim(),
        'description': descriptionController.text.trim(),
        'category': selectedCategory ?? '',
        'tags': selectedTags,
        'contactEmail': email.isEmpty ? null : email,
        'socialLinks': nonBlank(<String, String?>{
          'instagram': instagramController.text,
          'discord': discordController.text,
        }),
        'meetingInfo': nonBlank(<String, String?>{
          'day': selectedMeetingDay,
          'time': meetingTime,
          'location': meetingLocationController.text,
        }),
        'isPublic': isPublic,
        'requiresApproval': requiresApproval,
        'logoUrl': ?newLogoUrl,
        'bannerUrl': ?newBannerUrl,
      };
      // Saves to the club's existing document (same ID, no copies). If the
      // name changed, its events and members' club lists get the new name too.
      await firestoreService.updateOrganization(widget.orgId, changes);
      await updateSearchIndex(changes);

      // Refresh so the page shows what's now saved (e.g. the new logo).
      final Organization? saved = await firestoreService.getOrganization(widget.orgId);
      if (mounted) {
        setState(() {
          organization = saved ?? organization;
          selectedLogo = null;
          selectedBanner = null;
        });
      }
      showMessage('Club Updated Successfully!');
    } on Exception catch (e) {
      showMessage('Club Not Updated: Network issue while saving club: $e');
    } on Error catch (e) {
      showMessage('Club Not Updated: Error saving club: $e');
    }finally {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  /// Updates the club's search entry so search shows the new name,
  /// description and tags. Uses the club's ID, so it overwrites the old
  /// entry instead of adding a second one. If search isn't set up (e.g. no
  /// Algolia keys in .env), the club is still saved and this is skipped.
  Future<void> updateSearchIndex(Map<String, Object?> changes) async {
    try {
      await SearchService().createIndex(
        'club',
        changes['name'] as String,
        changes['description'] as String,
        widget.orgId,
        List<String>.from(changes['tags'] as List<Object?>),
        'official',
      );
    } on Exception catch (e) {
      debugPrint('Issue connecting to search. Club saved, but the search index was not updated: $e');
    } on Error catch (e) {
      debugPrint('Club saved, but the search index was not updated: $e');
    }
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
    imageService.cleanUp().catchError((Error _) {});
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Form fields
  // ---------------------------------------------------------------------------

  /// A tap-to-pick image box: shows the new image if one was picked,
  /// otherwise the club's current image (like the event pages).
  Widget buildImagePicker({
    required String label,
    required String? currentUrl,
    required XFile? selected,
    required bool isLogo,
  }) {
    Widget preview;
    if (selected != null) {
      preview = Image.file(File(selected.path), fit: BoxFit.contain);
    } else if (currentUrl != null && currentUrl.isNotEmpty) {
      preview = Image.network(
        currentUrl,
        fit: BoxFit.contain,
        errorBuilder: (BuildContext _, Object _, StackTrace? _) => Text('Current $label could not load.'),
      );
    } else {
      preview = Text('No $label. Tap to add one. (Optional)');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Center(child: Text(label)),
        GestureDetector(
          onTap: () async => pickImage(isLogo: isLogo),
          child: Container(
            height: 100,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(border: Border.all(color: Theme.of(context).primaryColor)),
            child: preview,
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

  /// Category dropdown 
  Widget buildCategoryDropdown() {
    final List<String> options = ClubOptions.withCurrent(ClubOptions.categories, selectedCategory);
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
              for (final String c in options)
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

  /// Tags multiselect
  Widget buildTagsDropdown() {
    final List<String> options = ClubOptions.withAll(tagService.fetchTags(), selectedTags);
    return MultiDropdown<String>(
      controller: tagsController,
      fieldDecoration: FieldDecoration(hintText: 'Select Tags'),
      items: options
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

  ///Builds meeting dropdown for the days
  Widget buildMeetingDay(List<String> days){
    return DropdownMenu<String>(
      expandedInsets: EdgeInsets.zero,
      initialSelection: selectedMeetingDay,
      label: const Text('Meeting Day'),
      onSelected: (String? value) =>
        setState(() => selectedMeetingDay = value),
      dropdownMenuEntries: <DropdownMenuEntry<String>>[
        for (final String d in days) DropdownMenuEntry<String>(value: d, label: d),
      ],
    );
  }

  /// Meeting day dropdown, meeting time picker, and meeting location
  Widget buildMeetingInfoFields() {
    final List<String> days = ClubOptions.withCurrent(ClubOptions.meetingDays, selectedMeetingDay);
    final String timeText = selectedMeetingTime != null
        ? ClubOptions.formatTime(selectedMeetingTime!)
        : (oldMeetingTimeText ?? 'Meeting Time');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // buildMeetingDay(days),
        Row(
          children: <Widget>[
            Expanded(flex: 14, child: buildMeetingDay(days)), //if u think this looks bad u can move buildMeetingday() up, delete this expanded, and then delete the 2 flex: # below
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
                    setState(() {
                      selectedMeetingTime = picked;
                      oldMeetingTimeText = null;
                    });
                  }
                },
                child: Text(timeText),
              ),
            ),
            if (selectedMeetingTime != null || oldMeetingTimeText != null)
              Expanded(
                flex: 5, 
                child: TextButton(
                  onPressed: () => setState(() {
                    selectedMeetingTime = null;
                    oldMeetingTimeText = null;
                  }),
                  child: const Text('Clear time'),
                ),
              ),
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

  Widget buildSaveButton() {
    return ElevatedButton(
      onPressed: isSaving ? null : () async { await submitForm(); },
      child: Text(isSaving ? 'Saving...' : 'Save Changes'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (organization == null) {
      return const Center(child: Text('Club not found.'));
    }
    if (!canEdit()) {
      return const Center(
          child: Text('Only the club owner or an admin can edit this club.'));
    }
    return Form(
      key: clubFormKey,
      child: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            buildImagePicker(
              label: 'Logo',
              currentUrl: organization!.logoUrl,
              selected: selectedLogo,
              isLogo: true,
            ),
            buildImagePicker(
              label: 'Banner',
              currentUrl: organization!.bannerUrl,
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
            buildSaveButton(),
          ],
        ),
      ),
    );
  }
}
