import 'package:dating/presentation/firebase/call_deeplink_screen.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/screens/BottomNavBar/bottombar.dart';
import 'package:dating/presentation/screens/BottomNavBar/home_screen.dart';
import 'package:dating/presentation/screens/BottomNavBar/notification_page.dart';
import 'package:dating/presentation/screens/BottomNavBar/search_users_screen.dart';
import 'package:dating/presentation/screens/pwa/core_pwa_home_screen.dart';
import 'package:dating/presentation/screens/other/editProfile/editprofile.dart';
import 'package:dating/presentation/screens/other/likeMatch/like_match.dart';
import 'package:dating/presentation/screens/other/premium/plandetials.dart';
import 'package:dating/presentation/screens/other/premium/premium.dart';
import 'package:dating/presentation/screens/other/profileAbout/detailscreen.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:dating/presentation/screens/splash_bording/creat_steps.dart';
import 'package:dating/presentation/screens/auth/login_screen.dart';
import 'package:dating/presentation/screens/splash_bording/onbording_screens.dart';
import 'package:dating/presentation/screens/splash_bording/recover_email.dart';
import 'package:dating/presentation/screens/splash_bording/splash_screen.dart';
import 'package:dating/presentation/screens/other/profileScreen/faqpage.dart';
import 'package:dating/presentation/screens/other/profileScreen/profile_page.dart';
import 'package:dating/presentation/screens/other/profileScreen/two_factor_auth_screen.dart';
import 'package:flutter/cupertino.dart';

class Routes {
  static Route? onGenerateRoute(RouteSettings settings) {
    if (CallSignalHelper.isCallDeepLink(settings.name)) {
      return CupertinoPageRoute(
        settings: settings,
        builder: (context) => CallDeepLinkScreen(
          callTypeHint: CallSignalHelper.parseCallDeepLinkType(settings.name),
        ),
      );
    }
    final parsedPath = Uri.tryParse(settings.name ?? '/')?.path ?? '/';
    final routePath = parsedPath.isEmpty ? '/' : parsedPath;
    switch (routePath) {
      case ProfilePage.profilePageRoute:
        return CupertinoPageRoute(builder: (context) => const ProfilePage());
      case SplashScreen.splashScreenRoute:
        return CupertinoPageRoute(builder: (context) => const CorePwaHomeScreen());
        case OnBoardingScreen.onBoardingScreenRoute:
        return CupertinoPageRoute(builder: (context) => const OnBoardingScreen());

      case AuthScreen.authScreenRoute:
        return CupertinoPageRoute(builder: (context) => const AuthScreen());

      case RecoverEmail.recoverEmailRoute:
        return CupertinoPageRoute(builder: (context) => const RecoverEmail());

      case CreatSteps.creatStepsRoute:
        return CupertinoPageRoute(builder: (context) => const CreatSteps());

      case LoginScreen.loginRoute:
        return CupertinoPageRoute(builder: (context) => const LoginScreen());

      case CorePwaHomeScreen.routeName:
        return CupertinoPageRoute(builder: (context) => const BottomBar());

      case BottomBar.bottomBarRoute:
        return CupertinoPageRoute(builder: (context) => const BottomBar());

      case HomeScreen.homeScrennRoute:
        return CupertinoPageRoute(builder: (context) => const BottomBar());

      case NotificationPage.notificationRoute:
        return CupertinoPageRoute(builder: (context) => const NotificationPage());

      case SearchUsersScreen.searchUsersRoute:
        return CupertinoPageRoute(builder: (context) => const SearchUsersScreen());

      case EditProfile.editProfileRoute:
        return CupertinoPageRoute(builder: (context) => const EditProfile());

      case PremiumScreen.premiumScreenRoute:
        return CupertinoPageRoute(builder: (context) => const PremiumScreen());

      case PlanDetils.planRoutes:
        return CupertinoPageRoute(builder: (context) => const PlanDetils());

      case DetailScreen.detailScreenRoute:
        return CupertinoPageRoute(builder: (context) => const DetailScreen());

      case LikeMatchScreen.likeMatchScreenRoute:
        return CupertinoPageRoute(builder: (context) => const LikeMatchScreen());

      case FaqPage.faqRoute:
        return CupertinoPageRoute(builder: (context) => const FaqPage());

      case TwoFactorAuthScreen.routeName:
        return CupertinoPageRoute(
            builder: (context) => const TwoFactorAuthScreen());

      default:
        return null;
    }
  }
}
