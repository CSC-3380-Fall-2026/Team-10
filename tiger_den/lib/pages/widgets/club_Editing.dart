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

import '../../base_designs/input_field_design/app_checkbox.dart';
import '../../base_designs/input_field_design/app_dropdown.dart';
import '../../base_designs/input_field_design/app_text_field.dart';
import '../../base_designs/input_field_design/input_decoration.dart';
import '../../base_designs/sitewide/design_main.dart';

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

  /// Reverts Firebase club edits if syncing the Algolia search index failed, keeping Firebase and Algolia in sync and notifying the user.
  Future<void> _revertClubChanges({
    required Map<String, Object?> previousChanges,
    String? errorDetail,
  }) async {
    try {
      await firestoreService.updateOrganization(widget.orgId, previousChanges);
      final String detail = errorDetail == null ? '' : ' ($errorDetail)';
      showMessage(
        'Failed to update search index$detail. '
        'Club changes were reverted in Firebase to keep search in sync. '
        'Please try again.',
        isError: true,
      );
    } on Object catch (rollbackError) {
      showMessage(
        'Club changes were saved to Firebase, failed to update search, '
        'and could not be reverted automatically: $rollbackError',
        isError: true,
      );
    }
  }

  Future<void> submitForm() async {
    if (isSaving) return;
    if (!clubFormKey.currentState!.validate()) {
      showMessage('Form validation failed', isError: true);
      return;
    }
    final Organization? currentOrg = organization;
    if (currentOrg == null || !canEdit()) {
      showMessage('You do not have permission to edit this club.', isError: true);
      return;
    }

    setState(() {
      isSaving = true;
    });
    bool firestoreUpdated = false;
    Map<String, Object?> previousChanges = <String, Object?>{};
    try {
      String? newLogoUrl;
      String? newBannerUrl;
      try {
        if (selectedLogo != null) {
          newLogoUrl = await imageService.uploadImageToImgbb(selectedLogo);
          if (newLogoUrl == null) {
            showMessage('Logo upload failed. Club not saved.', isError: true);
            return;
          }
        }
        if (selectedBanner != null) {
          newBannerUrl = await imageService.uploadImageToImgbb(selectedBanner);
          if (newBannerUrl == null) {
            showMessage('Banner upload failed. Club not saved.', isError: true);
            return;
          }
        }
      } on Exception catch (e) {
        final String text = e.toString();
        showMessage('Image Failed to Upload: $text', isError: true);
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
      previousChanges = <String, Object?>{
        'name': currentOrg.name,
        'description': currentOrg.description,
        'category': currentOrg.category,
        'tags': List<String>.from(currentOrg.tags),
        'contactEmail': currentOrg.contactEmail,
        'socialLinks': Map<String, String>.from(currentOrg.socialLinks),
        'meetingInfo': Map<String, String>.from(currentOrg.meetingInfo),
        'isPublic': currentOrg.isPublic,
        'requiresApproval': currentOrg.requiresApproval,
        if (newLogoUrl != null) 'logoUrl': currentOrg.logoUrl,
        if (newBannerUrl != null) 'bannerUrl': currentOrg.bannerUrl,
      };
      // Saves to the club's existing document (same ID, no copies). If the name changed, its events and members' club lists get the new name too.
      await firestoreService.updateOrganization(widget.orgId, changes);
      firestoreUpdated = true;

      final bool searchSynced = await updateSearchIndex(
        changes: changes,
        wasPublic: currentOrg.isPublic,
        nowPublic: isPublic,
      );
      if (!searchSynced) {
        await _revertClubChanges(previousChanges: previousChanges);
        return;
      }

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
      if (firestoreUpdated) {
        await _revertClubChanges(
          previousChanges: previousChanges,
          errorDetail: e.toString(),
        );
      } else {
        showMessage('Club Not Created: Error with with network: $e', isError: true);
      }
    } on Error catch (e) {
      if (firestoreUpdated) {
        await _revertClubChanges(
          previousChanges: previousChanges,
          errorDetail: e.toString(),
        );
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

  /// Updates or removes the club's search entry by its ID so search matches
  /// the saved club (overwrites, no duplicates). Returns true if Algolia
  /// succeeded (or no Algolia change was needed), and false if Algolia failed.
  Future<bool> updateSearchIndex({
    required Map<String, Object?> changes,
    required bool wasPublic,
    required bool nowPublic,
  }) async {
    try {
      if (nowPublic) {
        final String indexId = await SearchService().createIndex(
          'club',
          changes['name'] as String,
          changes['description'] as String,
          widget.orgId,
          List<String>.from(changes['tags'] as List<Object?>),
          'official',
        );
        return indexId.isNotEmpty;
      }
      if (wasPublic) {
        await SearchService().deleteIndex(widget.orgId);
      }
      return true;
    } on Exception catch (e) {
      debugPrint('Network Error: Club created, but it was not added to search: $e');
      return false;
    } on Error catch (e) {
      debugPrint('Club saved, but the search index was not updated: $e');
      return false;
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
    imageService.cleanUp().catchError((Object _) {});
    super.dispose();
  }

  // Form fields

  /// A tap-to-pick image box: shows the new image if one was picked,
  /// otherwise the club's current image (like the event pages).
  Widget buildImagePicker({
    required String label,
    required String? currentUrl,
    required XFile? selected,
    required bool isLogo,
  }) {
    final AppStyle style = context.style;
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
        Center(child: Text(label, style: style.textTheme.labelLarge)),
        SizedBox(height: style.spaceExtraSmall),        GestureDetector(
          onTap: () async => pickImage(isLogo: isLogo),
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
              child: preview,
            ),
          ),
        ),
      ],
    );
  }

  Widget buildNameField() {
    return AppTextField(
      label: 'Club Name',
      controller: nameController,
      validator: (String? value) {
        if (value == null || value.trim().isEmpty) {
          return 'This section must be filled out.';
        }
        return null;
      },
    );
  }

  Widget buildDescriptionField() {
    return AppTextField(
      label: 'Club Description',
      controller: descriptionController,
      maxLines: 4,
    );
  }

  /// Category dropdown 
  Widget buildCategoryDropdown() {
    final List<String> options =
        ClubOptions.withCurrent(ClubOptions.categories, selectedCategory);
    return AppDropdown<String>(
      key: ValueKey<String?>(selectedCategory),
      label: 'Category',
      value: selectedCategory,
      isRequired: true,
      options: <AppDropdownOption<String>>[
        for (final String c in options) AppDropdownOption<String>(c, c),
      ],
      onChanged: (String? value) {
        if (value != null) {
          setState(() => selectedCategory = value);
        }
      },
    );
  }

  /// Tags multiselect
  Widget buildTagsDropdown() {
    final AppStyle style = context.style;
    final List<String> options = ClubOptions.withAll(tagService.fetchTags(), selectedTags);
    return MultiDropdown<String>(
      controller: tagsController,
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
    return AppTextField(
      label: 'Contact Email',
      controller: contactEmailController,
      keyboardType: TextInputType.emailAddress,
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
    final AppStyle style = context.style;
    return Column(
      children: <Widget>[
        AppTextField(
          label: 'Instagram Link',
          controller: instagramController,
        ),
        SizedBox(height: style.spaceMedium),
        AppTextField(
          label: 'Discord Link',
          controller: discordController,
        ),
      ],
    );
  }

  ///Builds meeting dropdown for the days
  Widget buildMeetingDay(List<String> days){
    return AppDropdown<String>(
      key: ValueKey<String?>(selectedMeetingDay),
      label: 'Meeting Day',
      value: selectedMeetingDay,
      options: <AppDropdownOption<String>>[
        for (final String d in days) AppDropdownOption<String>(d, d),
       ],
      onChanged: (String? value) => setState(() => selectedMeetingDay = value),
    );
  }

  /// Meeting day dropdown, meeting time picker, and meeting location
  Widget buildMeetingInfoFields() {
    final AppStyle style = context.style;
    final List<String> days =
        ClubOptions.withCurrent(ClubOptions.meetingDays, selectedMeetingDay);
    final String timeText = selectedMeetingTime != null
        ? ClubOptions.formatTime(selectedMeetingTime!)
        : (oldMeetingTimeText ?? 'Meeting Time');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        buildMeetingDay(days),
        SizedBox(height: style.spaceMedium),
        Row(
          children: <Widget>[
            Expanded(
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
            if (selectedMeetingTime != null || oldMeetingTimeText != null) ...<Widget>[
              SizedBox(width: style.spaceSmall),
              TextButton(
                onPressed: () => setState(() {
                  selectedMeetingTime = null;
                  oldMeetingTimeText = null;
                }),
                child: const Text('Clear time'),
              ),
            ],
          ],
        ),
        SizedBox(height: style.spaceMedium),
        AppTextField(
          label: 'Meeting Location',          
          controller: meetingLocationController,
        ),
      ],
    );
  }

  Widget buildIsPublicRow() {
    return AppCheckbox(
      label: 'Public club (anyone can find it)',
      value: isPublic,
      onChanged: (bool value) {
        setState(() {
          isPublic = value;
        });
      }, 
    );
  }

  Widget buildRequiresApprovalRow() {
    return AppCheckbox(
      label: 'Joining requires approval',
      value: requiresApproval,
      onChanged: (bool value) {
        setState(() {
          requiresApproval = value;
        });
      },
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

    final AppStyle style = context.style;
    final SizedBox gap = SizedBox(height: style.spaceMedium);
    
    return Form(
      key: clubFormKey,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: style.spaceMedium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            buildImagePicker(
              label: 'Logo',
              currentUrl: organization!.logoUrl,
              selected: selectedLogo,
              isLogo: true,
            ),
            gap,
            buildImagePicker(
              label: 'Banner',
              currentUrl: organization!.bannerUrl,
              selected: selectedBanner,
              isLogo: false,
            ),
            gap,
            buildNameField(),
            gap,
            buildDescriptionField(),
            gap,
            buildCategoryDropdown(),
            gap,
            buildTagsDropdown(),
            gap,
            buildContactEmailField(),
            gap,
            buildSocialLinksFields(),
            gap,
            buildMeetingInfoFields(),
            SizedBox(height: style.spaceSmall),
            buildIsPublicRow(),
            buildRequiresApprovalRow(),
            SizedBox(height: style.spaceLarge),
            buildSaveButton(),
          ],
        ),
      ),
    );
  }
}
