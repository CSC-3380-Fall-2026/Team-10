TigerDen : Team 10

Members
Project Manager: Logan Hebert ([https://github.com/Logan-Hebert]) (SolotheDolphin)
Communications Lead: Kade Whitman ([https://github.com/kmwhitman]) (kmwhitman)
Git Master: James Sigler ([https://github.com/melloon]) (melloon)
Design Lead: Eric Chau ([https://github.com/ericchau01]) (ericchau01)

About Our Software
TigerDen is an app designed to help users find and get involved in events around LSU campus, whether that be through student organizations or person-led events.

Platforms Tested on
•	Android
•	iOS

Important Links

Kanban Board: [https://3380-project.atlassian.net/jira/software/projects/B1/boards/2?filter=&groupBy=none]

Designs: [https://www.figma.com/design/W2Sc5nP9yKgJCXBtLv4Ojg/TigerDen?node-id=0-1&t=FzU4nuiyiyK1d94U-1], [https://docs.google.com/presentation/d/1pbkCFIFGOUXP8h7KKfH0Hi_pWxEmnAihVL3KU8nNoxc/edit]

Styles Guide(s): [https://dart.dev/effective-dart]

Code Standards: [https://lsumail2-my.sharepoint.com/:b:/g/personal/msigle5_lsu_edu/cQr5s_JIYC9TS6B2NIAbH-mbEgUDKtk2nFOe4FrhMcSb1diVRg]

Flutter Documentation: [https://docs.flutter.dev/]

Algolia Documentation: [https://www.algolia.com/doc]

How to Run Dev and Test Environment
Dependencies
•	Flutter 3.47.6
Packages: 
-firebase_core 4.15.0 (connects the app to firebase)
	-firebase_auth 6.7.0 (Login, sign-up, password reset)
	-cloud_firestore 6.10.0 (Database (users, clubs, events, RSVPs))
	-algolia_client_search 1.54.0 (Search)
	-flutter_dotenv 6.0.1 (Reads the API keys from .env)
	-image_picker 1.2.3 (Picking photos for events and clubs)
	-flutter_image_compress 2.5.1 (Shrinking images before upload)
	-http 1.6.0 (Uploading images to ImgBB)
	-path_provider 2.1.6 (Temporary storage for image files)
	-path_provider (Temporary storage for image files)
	-path 1.9.1 (File path helpers for images)
	-multi_dropdown 3.2.2 (Tag selection dropdowns)
	-carousel_slider 5.1.2 (Home page slideshows)
Dev-only packages:
-flutter_lints 6.0.0 (Code style and typing rules for ‘flutter analyze’)
-flutter_test (testing)
•	Dart 3.13.5
•	Android Studio Rabbit 1 (for Android Testing)
•	Xcode 27.0 (for iOS Testing)
•	Firebase CLI (Optional, for Backend Testing)

Downloading Dependencies

Follow the instructions on [https://docs.flutter.dev/install] to install the Flutter SDK, either standalone or through the VS Code extension. This will include the latest version of Dart as well. From there, install either Xcode via the Mac App Store or Android Studio from [https://developer.android.com/studio] to begin setting up testing environments ([https://docs.flutter.dev/platform-integration/android/setup] for Android Studio and [https://docs.flutter.dev/platform-integration/ios/setup] for iOS). If needed, follow the instructions to install Firebase CLI at [https://firebase.google.com/docs/cli].

For the android emulator, after installation, before attempting to run the app:

Go back to the home screen and pick more actions > device manager.
Hit Create Virtual Device and select Medium Phone.
Make sure the API matches the one you have downloaded. 
Choose the recommended system image and hit finish.
Launch it and wait for it to load.

For the iOS Emulator, use Device Hub to create a new iPhone simulator. Testing for this app was done on a simulator of an iPhone 18 Pro running iOS 27.0.

If you run into trouble with android emulator installation or using it: 
If the screen is black for the android emulator, make sure to do a cold boot (3 dots next to the device listing).
Problems with installation:
Click More Actions (three dots) on the welcome screen > SDK Manager.
Select SDK Tools at the top.
Check Show Package Details in the bottom-right corner
Expand NDK (Side by side).
Scroll and check the box for 28.2.13676358

If you encounter java version conflicts, try using this version: https://adoptium.net/download?link=https%3A%2F%2Fgithub.com%2Fadoptium%2Ftemurin17-binaries%2Freleases%2Fdownload%2Fjdk-17.0.20.1%252B1%2FOpenJDK17U-jdk_x64_windows_hotspot_17.0.20.1_1.msi&vendor=Adoptium

Commands

Once your emulator for iOS or Android is set up, clone the repository:
run   ->         git clone https://github.com/CSC-3380-Fall-2026/Team-10.git
 and make sure you're in the directory for the TigerDen project with the command:
cd Team-10/tiger_den

From there, create the .env file (required or the app will not build)
‘copy .env.example .env’

Open ‘.env’ and replace the placeholder values with the Algolia and ImgBB keys provided (Emailed to you by Logan @12/8/26) Without the real keys, the app still runs, but search and image uploads will not work

 Once finished, check to make sure you have all Flutter dependencies by running the following command:
flutter pub get

Once you're sure you have all dependencies, you can then launch the app in the emulator by opening the emulator you plan to use 

Android: Android Studio -> More Actions -> Device Manager -> Press Play button
IOS: Open Device Hub and start your iPhone simulator

and running the command:
flutter run

Once the app has launched, log into the app using:
 Test User 1 
          Username:testuser1@tigerden.dev
          Password: TigerDenTest1! 

To load in testing data, run the command below and press the two buttons to seed the data. This will take a while!

flutter run -t lib/dev/test_search_data_main.dart

After this has finished, reload the app with flutter run to begin exploring the test events and clubs.


SCRIPT/DEMO
If Testing on IOS emulator: Open Device Hub and start your emulator, then run flutter run to build the app.
If Testing on Android Emulator: run 

1. Accounts and login
The app opens on the Login screen. Without logging in, tap Sign Up to see the sign-up form (name, email, password, with validation), then go back.
Tap Forgot Password? to see the reset page, which sends a real reset email. Go back.
Log in with the demo account:
-Username: testuser1@tigerden.dev
-Password: TigerDenTest1!
You will land on the Home screen.

2. Home
Featured Events and Featured Clubs slideshows pull real, public data from the database. Tap a slide to open it.
The bottom bar holds Home, Calendar, and Profile. The search icon (top right of screen) opens search, and the "+" (bottom right) creates new content (clubs and/or events).

3. Search and filters
Tap and search for "TEST". Test clubs and events will appear, showing availability.
Tap the filter button (while searching). Narrow by category (official / casual) and tags (try Music or Volunteer), then tap Apply Filters.
Search "chess" to find the demo club for the next steps.

4. Clubs: View and Join
((Tap ‘Profile’ on the bottom right bar and you should see Events/Clubs you’re currently enrolled in. )) ?
Open Tiger Chess Club to see the banner, logo, category, member count, meeting day, time, location, contact info, and tags.
Tap Join. The member count goes up in real time, and the button changes to "You're a member" with a Leave club option.
Search "A Cappella" and open TEST: Purple Notes A Cappella. It requires approval, so the button says Request to join, and the request shows as pending.

5. Events: View and RSVP
Search "Robot" and open Robot Build Night. It shows the date, time, location, host club, description, tags, and "X going".
Tap RSVP: Going. The count goes up in real time, and says, "It's on your calendar".
Search "Cancelled" and open TEST: Cancelled Food Drive. The RSVP button is disabled, with the reason shown. A full or past event behaves the same way.

6. Calendar
Tap Calendar. RSVP'd events appear on the correct days and times, including the RSVPed Friday Night Blitz.
Tap a day to see its events, then tap one to open its details page.

7. Creating
On Home, tap + → Create Event. Fill in a title, image, date and time, location, capacity, tags, and casual vs. official, plus public or private. Submit, then search for it, and it shows up right away.
Tap + > Create Club. Fill in the logo, banner, category, tags, meeting info, and open vs. approval required. Submit. You're now its owner.

8. Profile: edit and delete
Tap Profile to see your info, your clubs (with your role: Owner, Member, or Pending), and the events you created.
Tap a club you own (Tiger Photography Guild) to open club editing. Change the meeting location and save.
Tap an event you created to open event editing. Change the time and save. The change also shows on the calendar.
Events and clubs will show images on the home screen when you update them with pictures.    
Tap the trash icon on the club or event you created in steps 17 and 18, then confirm. It's removed from your profile and from search. Clubs you're only a member of have no trash icon, because only owners can delete.

9. Staying logged in
Close the app completely and reopen it. You're still logged in.
Profile > Sign Out returns you to the Login screen.

Commands ran for formatting:
dart format lib/models lib/services lib/dev lib/base_designs/input_field_design lib/pages/widgets/club_page.dart lib/pages/widgets/create_menu.dart lib/pages/widgets/event_details_page.dart lib/pages/widgets/club_creation.dart lib/pages/widgets/event_editing.dart

(*EXTRA*)
(This concludes our script/demo. Feel free to mess around with the app as you see fit, testing our implementations)
(Thank you so much for a wonderful year and Merry X-Mas!!!)
                                -Group 10