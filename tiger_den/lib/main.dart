import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:tiger_den/pages/widgets/forgot_password_page.dart';
// import 'package:model2vec/model2vec.dart';
import 'base_designs/sitewide/design_main.dart';
import 'firebase_options.dart';
import '/pages/widgets/event_creation_ui.dart';
import 'pages/widgets/login_page.dart';
import 'services/image_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
// import '../test/search_service_test.dart';
import 'pages/widgets/home_page.dart';
import 'pages/widgets/forgot_password_page.dart';
import 'pages/widgets/calendar.dart';
import 'pages/entire_screen/auth_gate.dart';
import 'pages/entire_screen/search_page.dart';
import 'pages/widgets/filter_widget.dart';
import 'pages/widgets/profile_page.dart';

// import 'page'


void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
  options: DefaultFirebaseOptions.currentPlatform,
  );
  
  try {
  await dotenv.load(fileName: ".env");
  } on Exception catch (e) {
    debugPrint("Error, improper .env: $e");
  } on Error catch (e) {
    debugPrint("Error loading .env file: $e");
  }
 

  // runForgotPassword();
  // runImageTest(); 
  // runEventCreationForm();
  runHomePage();
  // runProfilePage();
  // runCalendarW();

}

//run app for login and signup page
void runLoginPage() {
  runApp(
    const TigerDenApp(
      home: HomePage(),
    ),
  );
}

void runForgotPassword() {
  runApp(
    const TigerDenApp(
      home: HomePage(),
      initialPublicPage: ForgotPasswordPage(),
      initialPublicRouteName: AuthRoutes.forgotPassword,
    ),
  );
}

///run app for eventcreation form.
void runEventCreationForm() {
  runApp(
    const TigerDenApp(
      home: Scaffold(
        body: SafeArea(
          child: EventCreationForm(currentUserId: "test_user_a"),
        ),
      ),
    ),
  );
}

void runHomePage() {
  runApp(
    const TigerDenApp(
      debugShowCheckedModeBanner: true,
      home: HomePage(),
    ),
  );
}

//Launches directly to profile page, but page should also be accessible from runHomePage()
void runProfilePage() {
  runApp(
    const TigerDenApp(
      debugShowCheckedModeBanner: true,
      home: ProfilePage(),
    ),
  );
}

void runSearchPage() {
  runApp(
    const TigerDenApp(
      debugShowCheckedModeBanner: true,
      home: SearchPage(),
    ),
  );
}

void runCalendarW() {
  runApp(
    const TigerDenApp(
      home: Calendar(),
    ),
  );
}

//Page switcher that should work to switch between the pages easier, use openPage("page_name") in main to open any page.
void openPage(String pageName) {
  if (pageName == 'login') {
    runLoginPage();
    return;
  }
  if (pageName == 'forgot_password') {
    runForgotPassword();
    return;
  }

  Widget page;
  switch (pageName) {
    case 'profile':
      page = const ProfilePage();
      break;
    case 'search':
      page = const SearchPage();
      break;
    case 'calendar':
      page = const Calendar();
      break;
    case 'create_event':
      page = const Scaffold(
        body: SafeArea(
          child: EventCreationForm(currentUserId: 'test_user_a'),
        ),
      );
      break;
    case 'home':
    default:
      page = const HomePage();
      break;
  }
  runApp(
    TigerDenApp(
      home: page,
    ),
  );
}
