import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:multi_dropdown/multi_dropdown.dart';
import '../../models/app_user.dart';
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

///A form for creating an event
class EventCreationForm extends StatefulWidget {
  final String currentUserId;
  const EventCreationForm({
    Key? super.key,
    required String this.currentUserId,
  });

  @override
  EventCreationFormState createState() {
    return EventCreationFormState();
  }
}

///Stores the state and form data for EventCreationForm
class EventCreationFormState extends State<EventCreationForm> {
  ///The key used to validate this form
  final GlobalKey<FormState> eventFormKey = GlobalKey<FormState>();
  ///The service used for image compression and modification
  ImageService imageService = ImageService();
  ///The service used to communicate with Cloud Firestore
  FirestoreService firestoreService = FirestoreService();
  ///The service used to upload the event to the search function
  SearchService searchService = SearchService();
  ///Service used to fetch tags
  TagService tagService = TagService();
  ///The currently signed-in user's profile
  AppUser? currentUser;

  ///The controller for the event title field
  TextEditingController titleController = TextEditingController();
  ///The controller for the event description field
  TextEditingController descriptionController = TextEditingController();
  ///The controller for the event location field
  TextEditingController locationController = TextEditingController();
  ///The controller for the event capacity field
  TextEditingController capacityController = TextEditingController();
  ///The controller for the event minCapacity field
  TextEditingController minCapController = TextEditingController();
  ///The controller for the virtual meeting link field
  TextEditingController meetingLinkController = TextEditingController();
  ///The controller for the event tags dropdown
  MultiSelectController<String> multiSelectController = MultiSelectController<String>();
  
  ///Whether the event is virtual
  bool virtualChecked = false;
  ///Whether the event lasts all day
  bool allDayChecked = false; 
  ///Whether the event is associated with an official club/organization or a casual, unrecognized one
  String category = "casual";
  ///Id for search index of event uploaded
  String searchIndexId = "";
  ///Prevents spam clicking, mostly for image uploading sake, because isSaving covers form submission
  bool submitClicked = false;
  /// Makes the button indicate it is saving, specfically for form uploading
  bool isSaving = false;
  //Whether an event is public or private
  bool isPublic = true;

  ///The selected starting date for the event
  DateTime? selectedStartDate;
  ///The selected ending date for the event
  DateTime? selectedEndDate;
  ///The selected starting time for the event
  TimeOfDay? selectedStartTime;
  ///The selected ending time for the event
  TimeOfDay? selectedEndTime;

  ///The selected organization name
  String? selectedClub;
  ///The selected event category
  String? selectedCategory;
  ///The organizations managed by the current user
  List<String> orgList = <String>[]; 
  ///The current user's organization memberships
  List<Membership> userMemberships = <Membership>[];
  ///The tags selected for this event
  List<String> selectedTags = <String>[];
  
  ///The image selected for the event
  XFile? selectedImage;
  ///The image URL from the selected image
  String? selectedImageUrl;
  ///The image picker used to select an event image
  ImagePicker picker = ImagePicker();
  ///Selects an image from the device gallery, compresses it, renames it, and displays it
  Future<void> pickImageFromGalleryAndDisplay() async {
    XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) {return;}
    XFile? compressedImage = await imageService.compressFile(image);
    int fileLength = -1;
    if (compressedImage != null) {fileLength = await compressedImage!.length();
      if (fileLength < 100000) {
        setState(() {
          selectedImage = compressedImage;
        });
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Compressed size: $fileLength bytes. File too large to upload.'),
              duration: Duration(seconds: 2),
              ),
          );
        }
      }
    }
  }

  ///Displays the selected picture on the screen
  Widget displayPicture() {
    return selectedImage == null
        ? Text('No image selected.')
        : Image.file(File(selectedImage!.path));
  }

  ///Returns whether the current user is an officer or owner of an organization
  bool isAdmin(){
    for (final Membership m in userMemberships) {
      if (m.role == OrgRole.owner || m.role == OrgRole.admin) {
        return true;
      }
    }
    return false;
  }

  ///Retrieves the list of organizations the current user manages
  List<String> retrieveAdminClubs(){
    List<String> adminClubs = <String>[];
    for (final Membership m in userMemberships) {
      if (m.role == OrgRole.owner || m.role == OrgRole.admin) {
        adminClubs.add(m.orgName);
      }
    }
    return adminClubs;
  }

  ///Loads the initial user profile and organization memberships from the database
  Future<void> loadInitialData() async {
    try {
      final AppUser? user = await firestoreService.getUser(widget.currentUserId);
      final List<Membership> membershipsSnap = await firestoreService.streamMyMemberships(widget.currentUserId).first;
      if (mounted) {
        setState(() {
          currentUser = user;
          userMemberships = membershipsSnap;
          orgList = retrieveAdminClubs();
        });
      }
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load profile or memberships due to a connection issue: $e')),
        );
      }
    } on Error catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading initial data: $e')),
        );
      }
    }
  }

  ///Initializes and fetches starting data
  @override
  void initState() {
    super.initState();
    loadInitialData();
  }

  ///Shows a status notification to the user.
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

  ///Deletes the newly created event from Firebase if Algolia search indexing
  ///failed, keeping Firebase and Algolia in sync and notifying the user.
  Future<void> _revertCreatedEvent(
    String eventId, {
    String? errorDetail,
  }) async {
    try {
      await firestoreService.deleteEvent(eventId);
      final String detail = errorDetail == null ? '' : ' ($errorDetail)';
      showMessage(
        'Failed to upload event to search$detail. '
        'The event was removed from Firebase to keep search in sync. '
        'Please try again.',
        isError: true,
      );
    } on Object catch (rollbackError) {
      showMessage(
        'Event was saved to Firebase, failed to upload to search, '
        'and could not be removed automatically: $rollbackError',
        isError: true,
      );
    }
  }

  ///Validates the input fields and uploads the new event to Firestore
  Future<void> submitForm() async {
    if (!eventFormKey.currentState!.validate()) {
      showMessage('Form validation failed', isError: true);
      return;
    }
    if (currentUser == null) {
      showMessage(
        'User profile not loaded yet. Please wait.',
        isError: true,
      );
      return;
    }
    if (isSaving) return;
    setState(() {
      isSaving = true;
    });
    String? fireUploadID;
    searchIndexId = '';
    try {
      final DateTime startDate = selectedStartDate ?? DateTime.now();
      final DateTime endDate = selectedEndDate ?? startDate;
      
      final TimeOfDay? startTime = selectedStartTime;
      final DateTime startDateTime = DateTime(
        startDate.year,
        startDate.month,
        startDate.day,
        allDayChecked ? 0 : (startTime != null ? startTime.hour : 0),
        allDayChecked ? 0 : (startTime != null ? startTime.minute : 0),
      );

      final TimeOfDay? endTime = selectedEndTime;
      final DateTime endDateTime = DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
        allDayChecked ? 23 : (endTime != null ? endTime.hour : 23),
        allDayChecked ? 59 : (endTime != null ? endTime.minute : 59),
      );

      String? targetOrgId;
      if (category == "official" && selectedClub != null) {
        Membership match = userMemberships.first; 
        for (final Membership m in userMemberships) {
          if (m.orgName == selectedClub) {
            match = m;
            break;
          }
        }
        targetOrgId = match.orgId;
      }
      final Event newEvent = Event(
        id: '', 
        organizationId: targetOrgId,
        createdBy: currentUser!.id,
        title: titleController.text.trim(),
        description: descriptionController.text.trim(),
        category: category,
        startTime: startDateTime,
        endTime: endDateTime,
        allDay: allDayChecked,
        location: EventLocation(
          name: locationController.text.trim(),
          isVirtual: virtualChecked,
          meetingUrl: virtualChecked ? meetingLinkController.text.trim() : null,
        ),
        capacity: int.tryParse(capacityController.text.trim()),
        minCapacity: int.tryParse(minCapController.text.trim()),
        tags: selectedTags,
        imageUrl: selectedImageUrl,
        visibility: isPublic ? EventVisibility.public : EventVisibility.membersOnly,
        status: EventStatus.scheduled,
      );
      
      fireUploadID = await firestoreService.createEvent(newEvent);
      if (isPublic) {
        final String indexId = await searchService.createIndex(
          "event",
          titleController.text.trim(),
          descriptionController.text.trim(),
          fireUploadID,
          selectedTags,
          category,
        );
        if (indexId.isEmpty) {
          await _revertCreatedEvent(fireUploadID);
          return;
        }
        searchIndexId = indexId;
      }
      
      showMessage('Event Created Successfully!');
    } on Exception catch (e) { 
      if (searchIndexId.isNotEmpty) {
        await searchService.deleteIndex(searchIndexId);
      }
      if (fireUploadID != null) {
        await _revertCreatedEvent(fireUploadID, errorDetail: e.toString());
      } else {
        showMessage(
          'Event Not Created: Network error creating event: $e',
          isError: true,
        );
      }
    } on Error catch (e) { 
      if (searchIndexId.isNotEmpty) {
        await searchService.deleteIndex(searchIndexId);
      }
      if (fireUploadID != null) {
        await _revertCreatedEvent(fireUploadID, errorDetail: e.toString());
      } else {
        showMessage(
          'Event Not Created: Error creating event: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          isSaving = false;
          submitClicked = false;
        });
      }
    }
  }

  ///Disposes text and dropdown controllers when finished
  ///implemented when exiting page
  @override
  void dispose() { 
    titleController.dispose();
    descriptionController.dispose();
    locationController.dispose();
    capacityController.dispose();
    minCapController.dispose();
    meetingLinkController.dispose();
    multiSelectController.dispose();
    imageService.cleanUp();
    super.dispose();
  }

  ///Builds the text field for the event title
  Widget buildTitleField() {
    return AppTextField(
      label: 'Event Title',
      controller: titleController,
      validator: (String? value) {
        if (value == null || value.trim().isEmpty) {
          return 'You must fill this section out';
        }
        return null;
      },
    );
  }

  ///Builds the image selection field
  Widget buildImageGetter() {
    final AppStyle style = context.style;
    return GestureDetector(
      onTap: () async { await pickImageFromGalleryAndDisplay(); },
      child: Container(
        height: style.s(120),
        width: double.infinity,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.white, border: Border.all(color: AppInputColors.border), borderRadius: BorderRadius.circular(style.radius),),
        child: ClipRRect(borderRadius: BorderRadius.circular(style.radius), child: displayPicture(),
        ),
      ),
    );
  }

  ///Builds the text field for the event description
  Widget buildDescriptionField() {
    return AppTextField(
      label: 'Event Description',
      controller: descriptionController,
      maxLines: 4,
      validator: (String? value) {
        if (value == null || value.trim().isEmpty) {
          return 'You must fill this section out';
        }
        return null;
      },
    );
  }

  ///Builds the text field for the event location
  Widget buildLocationField() {
    return AppTextField(
      label: 'Event Location',
      controller: locationController,
      keyboardType: TextInputType.streetAddress,
      validator: (String? value) {
        if ((value == null || value.trim().isEmpty) && !virtualChecked) {
          return 'You must fill this section out';
        }
        return null;
      },
    );
  }

  ///Builds the start date picker field
  Widget buildStartDatePicker() {
    return FormField<DateTime>(
      validator: (DateTime? value) {
        if (selectedStartDate == null) {
          return 'You must fill the start date out.';
        }
        return null;
      },
      builder: (FormFieldState<DateTime> state) {
        String buttonText;
        if (selectedStartDate == null) {
          buttonText = 'Start Date';
        } else {
          buttonText = "${selectedStartDate!.month}/${selectedStartDate!.day}/${selectedStartDate!.year}";
        }
        return ElevatedButton(
          onPressed: () async {
            final DateTime? picked = await showDatePicker(
              context: context,
              initialDate: selectedStartDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                selectedStartDate = picked;
              });
            }
          },
          child: Text(buttonText),
        );
      },
    );
  }

  ///Builds the end date picker field
  Widget buildEndDatePicker() {
    return FormField<DateTime>(
      validator: (DateTime? value) {
        if (selectedEndDate == null) {
          return 'You must fill the end date out.';
        }
        return null;
      },
      builder: (FormFieldState<DateTime> state) {
        String buttonText;
        if (selectedEndDate == null) {
          buttonText = 'End Date';
        } else {
          buttonText = "${selectedEndDate!.month}/${selectedEndDate!.day}/${selectedEndDate!.year}";
        }
        return ElevatedButton(
          onPressed: () async {
            final DateTime? picked = await showDatePicker(
              context: context,
              initialDate: selectedEndDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                selectedEndDate = picked;
              });
            }
          },
          child: Text(buttonText),
        );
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

  ///Builds the row containing both start and end date pickers
  Widget buildDateRow() {
    final AppStyle style = context.style;
    return Row(
      children: <Widget>[
        Expanded(
          child: buildStartDatePicker(),
        ),
        SizedBox(width: style.spaceSmall),
        Expanded(
          child: buildEndDatePicker(),
        ),
      ],
    );
  }

  ///Builds the checkbox specifying whether the event is an all-day event
  Widget buildAllDayCheckbox() {
    return Expanded(
      child: AppCheckbox(
        label: 'All Day?',
        value: allDayChecked,
        onChanged: (bool value){
          setState((){
            allDayChecked = value;
          });
        }),
    );
  }

  ///Builds the start time picker field
  Widget buildStartTimePicker() {
    return FormField<TimeOfDay>(
      validator: (TimeOfDay? value) {
        if (!allDayChecked && selectedStartTime == null) {
          return 'You must fill the start time out.';
        }
        return null;
      },
      builder: (FormFieldState<TimeOfDay> state) {
        String buttonText;
        if (selectedStartTime == null) {
          buttonText = 'Start Time';
        } else {
          buttonText = selectedStartTime!.format(state.context);
        }

        return ElevatedButton(
          onPressed: () async {
            final TimeOfDay? picked = await showTimePicker(
              context: context,
              initialTime: selectedStartTime ?? TimeOfDay.now(),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                selectedStartTime = picked;
              });
            }
          },
          child: Text(buttonText),
        );
      },
    );
  }

  ///Builds the end time picker field
  Widget buildEndTimePicker() {
    return FormField<TimeOfDay>(
      validator: (TimeOfDay? value) {
        if (!allDayChecked && selectedEndTime == null) {
          return 'You must fill the end time out.';
        }
        return null;
      },
      builder: (FormFieldState<TimeOfDay> state) {
        String buttonText;
        if (selectedEndTime == null) {
          buttonText = 'End Time';
        } else {
          buttonText = selectedEndTime!.format(state.context);
        }
        return ElevatedButton(
          onPressed: () async {
            final TimeOfDay? picked = await showTimePicker(
              context: context,
              initialTime: selectedEndTime ?? TimeOfDay.now(),
            );
            if (picked != null) {
              state.didChange(picked);
              setState(() {
                selectedEndTime = picked;
              });
            }
          },
          child: Text(buttonText),
        );
      },
    );
  }

  ///Builds the row containing the start and end time pickers when not an all-day event
  Widget buildTimeRow() {
    if (allDayChecked) {
      return const SizedBox.shrink();
    }
    final AppStyle style = context.style;
    return Row(
      children: <Widget>[
        Expanded(
          child: buildStartTimePicker(),
        ),
        SizedBox(width: style.spaceSmall),
        Expanded(
          child: buildEndTimePicker(),
        ),
      ],
    );
  }

  ///Builds the text field for maximum attendee capacity
  Widget buildCapacityField(bool isMin) {
    TextEditingController control = capacityController;
    String label = 'Maxiumum Attendance';
    if(isMin){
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

  Widget buildVirtualCheckbox(){
    return Expanded(
      child: AppCheckbox(
        label: 'Virtual?',
        value: virtualChecked,
        onChanged: (bool value){
          setState((){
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
      children: <Widget> [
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
            label: 'Virtual Meeting Link',
            controller: meetingLinkController,
            keyboardType: TextInputType.url,
            validator: (String? value) {
              if (virtualChecked && (value == null || value.trim().isEmpty)) {
                return 'You must fill this section out';
              }
              return null;
            },
          ),
      ],
      ],
    );
  }

  ///Builds the dropdown to toggle between official organization events and other events
  Widget buildEventTypeDropdown() {
    if (!isAdmin()) {
      return const SizedBox.shrink();
    }
    return AppDropdown<String>(
      key: ValueKey<String?>(selectedCategory),
      label: 'Select Event Type',
      value: selectedCategory,
      options: const <AppDropdownOption<String>>[
        AppDropdownOption<String>(
          'official',
          'Event for Official Organization or Club',
        ),
        AppDropdownOption<String>(
          'casual',
          'All Other Events',
        ),
      ],
      onChanged: (String? value) {
        if (value != null){
          setState(() {
            selectedCategory = value;
            if(value == 'official'){
              category = "official";
            } else {
              category = "casual";
            }
          });
        }
      },
    );
  }

  ///Builds the dropdown allowing selection among the organizations the user manages
  Widget buildClubDropdown() {
    if (category == "casual") {
      return const SizedBox.shrink();
    }
    final String? validClub =
        orgList.contains(selectedClub) ? selectedClub : null;
    return AppDropdown<String>(
      key: ValueKey<String?>(validClub),
      label: 'Select the Club the Event is for',
      value: validClub,
      options: <AppDropdownOption<String>>[
        for (final String value in orgList)
          AppDropdownOption<String>(value, value),
      ],
      onChanged: (String? value) {
        if (value != null){
          setState(() {
            selectedClub = value;
          });
        }
      },
    );
  }

  ///Builds the multi-select dropdown for tags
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
      items: tagService.fetchTags().map((String item) => DropdownItem<String>(
        label: item, 
        value: item,)).toList(),
      onSelectionChange: (List<String> selectedItems) {
        setState(() {
          selectedTags = selectedItems;
        });
      },
    );
  }

  ///Checkbox for if a event is public or private.
  Widget buildIsPublicRow() {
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

  ///Builds the form 
  @override
  Widget build(BuildContext context) {
    final AppStyle style = context.style;
    final SizedBox gap = SizedBox(height: style.spaceMedium);
    return Form(
      key: eventFormKey,
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(vertical: style.spaceMedium),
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
            buildCheckboxRow(), 
            gap,
            buildDateRow(),
            if (!allDayChecked) ...<Widget>[
            SizedBox(height: style.spaceSmall),
            buildTimeRow(),
            ],
            gap,
            buildCapacityRow(),
            if (isAdmin()) ...<Widget>[
              gap,
              buildEventTypeDropdown(),
            ],
            if (category != 'casual') ...<Widget>[
              gap,
              buildClubDropdown(),
            ],
            gap,
            buildTagsDropdown(),
            SizedBox(height: style.spaceSmall),
            buildIsPublicRow(),
            SizedBox(height: style.spaceLarge),
            ElevatedButton(
              onPressed: () async {
                if(!submitClicked){
                  Set<FormFieldState<Object?>> validations = eventFormKey.currentState!.validateGranularly();
                    if (validations != null && validations.isNotEmpty) {
                      String err = validations.first.errorText ?? 'Form validation failed for unknown reason.';
                      if(mounted){
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Form Validation Failed: $err')),
                        );
                      }
                      return;
                    }
                  try {
                    ///put loading thing here?
                    submitClicked = true;
                    if(mounted){
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Uploading...')),
                      );
                    }
                    if (selectedImage != null) {
                      debugPrint("Awaiting Image Upload");
                      bool errPrinted = false;
                      try{
                        selectedImageUrl = await imageService.uploadImageToImgbb(selectedImage!);
                      } on Exception catch(e){
                        String text = e.toString();
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Image Failed to Upload: $text')));
                        errPrinted = true;
                      }
                      debugPrint("Image tried uploading.");
                      if (selectedImageUrl == null && !errPrinted) {
                        if (mounted){
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('ImageURL is null.')),
                          );
                        }
                      }
                    }
                    debugPrint("Awaiting Upload");
                    await submitForm();
                    
                    if (mounted){
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Event Uploaded Successfully.')),
                      );
                    }        
                    debugPrint("Event Tried Uploading");
                  } on Exception catch (e) {
                    isSaving = false;
                    submitClicked = false;
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to Upload Form due to a connection issue: $e')),
                      );
                    }
                  } on Error catch (e) {
                    isSaving = false;
                    submitClicked = false;
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to Upload Form: $e')),
                      );
                    }
                  }
                } else {
                  if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Still uploading form. Image Uploading Can Take a Long Time.')),
                      );
                    }
                }
              },
              child: Text(isSaving ? 'Creating...' : 'Create Event'),
            ),
          ],
        ),
      ),
    );
  }
}


///Things to add: way to go back maybe?? like cancel? idk
