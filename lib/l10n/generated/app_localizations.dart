import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_fil.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_id.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_ms.dart';
import 'app_localizations_nl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_th.dart';
import 'app_localizations_vi.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('de'),
    Locale('en'),
    Locale('es'),
    Locale('fil'),
    Locale('fr'),
    Locale('hi'),
    Locale('id'),
    Locale('ja'),
    Locale('ko'),
    Locale('ms'),
    Locale('nl'),
    Locale('pt'),
    Locale('th'),
    Locale('vi'),
    Locale('zh'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'ByDerr Beta'**
  String get appName;

  /// No description provided for @tagline.
  ///
  /// In en, this message translates to:
  /// **'Chat, map, and business around you.'**
  String get tagline;

  /// No description provided for @navChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get navChat;

  /// No description provided for @navMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get navMap;

  /// No description provided for @navPost.
  ///
  /// In en, this message translates to:
  /// **'Post'**
  String get navPost;

  /// No description provided for @navCallLog.
  ///
  /// In en, this message translates to:
  /// **'Call log'**
  String get navCallLog;

  /// No description provided for @profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profile;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystem;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @signIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get signIn;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @email.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get email;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @register.
  ///
  /// In en, this message translates to:
  /// **'Register'**
  String get register;

  /// No description provided for @createAccount.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get createAccount;

  /// No description provided for @savedAccounts.
  ///
  /// In en, this message translates to:
  /// **'Saved accounts'**
  String get savedAccounts;

  /// No description provided for @signInOther.
  ///
  /// In en, this message translates to:
  /// **'Or sign in with another account'**
  String get signInOther;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get loading;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get error;

  /// No description provided for @connected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connected;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @offline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offline;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @chatEmpty.
  ///
  /// In en, this message translates to:
  /// **'No chats yet'**
  String get chatEmpty;

  /// No description provided for @messageHint.
  ///
  /// In en, this message translates to:
  /// **'Type a message…'**
  String get messageHint;

  /// No description provided for @myLocation.
  ///
  /// In en, this message translates to:
  /// **'My location'**
  String get myLocation;

  /// No description provided for @directions.
  ///
  /// In en, this message translates to:
  /// **'Directions'**
  String get directions;

  /// No description provided for @startNavigation.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get startNavigation;

  /// No description provided for @stopNavigation.
  ///
  /// In en, this message translates to:
  /// **'Stop navigation'**
  String get stopNavigation;

  /// No description provided for @arrived.
  ///
  /// In en, this message translates to:
  /// **'You have arrived'**
  String get arrived;

  /// No description provided for @distance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get distance;

  /// No description provided for @eta.
  ///
  /// In en, this message translates to:
  /// **'Estimated time'**
  String get eta;

  /// No description provided for @routeActive.
  ///
  /// In en, this message translates to:
  /// **'Route active'**
  String get routeActive;

  /// No description provided for @calling.
  ///
  /// In en, this message translates to:
  /// **'Calling…'**
  String get calling;

  /// No description provided for @ringing.
  ///
  /// In en, this message translates to:
  /// **'Ringing…'**
  String get ringing;

  /// No description provided for @incomingCall.
  ///
  /// In en, this message translates to:
  /// **'Incoming call'**
  String get incomingCall;

  /// No description provided for @outgoingCall.
  ///
  /// In en, this message translates to:
  /// **'Outgoing call'**
  String get outgoingCall;

  /// No description provided for @accept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get accept;

  /// No description provided for @decline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get decline;

  /// No description provided for @endCall.
  ///
  /// In en, this message translates to:
  /// **'End call'**
  String get endCall;

  /// No description provided for @mute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get mute;

  /// No description provided for @unmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// No description provided for @speaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get speaker;

  /// No description provided for @camera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get camera;

  /// No description provided for @participants.
  ///
  /// In en, this message translates to:
  /// **'Participants'**
  String get participants;

  /// No description provided for @notifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notifications;

  /// No description provided for @checkUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get checkUpdate;

  /// No description provided for @installUpdate.
  ///
  /// In en, this message translates to:
  /// **'Install update'**
  String get installUpdate;

  /// No description provided for @noAccountRegister.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Register'**
  String get noAccountRegister;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @sectionDisplay.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get sectionDisplay;

  /// No description provided for @sectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get sectionAccount;

  /// No description provided for @sectionPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy & permissions'**
  String get sectionPrivacy;

  /// No description provided for @sectionOther.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get sectionOther;

  /// No description provided for @appVersion.
  ///
  /// In en, this message translates to:
  /// **'App version'**
  String get appVersion;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'The app is up to date.'**
  String get upToDate;

  /// No description provided for @checkingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Checking for updates…'**
  String get checkingUpdate;

  /// No description provided for @readyToInstall.
  ///
  /// In en, this message translates to:
  /// **'Ready to install'**
  String get readyToInstall;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to check for updates.'**
  String get updateFailed;

  /// No description provided for @installHint.
  ///
  /// In en, this message translates to:
  /// **'Download and install the latest APK'**
  String get installHint;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @updateBackground.
  ///
  /// In en, this message translates to:
  /// **'Update downloading in the background (Wi-Fi only).'**
  String get updateBackground;

  /// No description provided for @unknownApps.
  ///
  /// In en, this message translates to:
  /// **'Allow “Install unknown apps” for ByDerr Beta, then tap Install again.'**
  String get unknownApps;

  /// No description provided for @notificationFeed.
  ///
  /// In en, this message translates to:
  /// **'Notification feed'**
  String get notificationFeed;

  /// No description provided for @notificationFeedBody.
  ///
  /// In en, this message translates to:
  /// **'Messages, likes, comments, and order updates.'**
  String get notificationFeedBody;

  /// No description provided for @shareLocation.
  ///
  /// In en, this message translates to:
  /// **'Share location'**
  String get shareLocation;

  /// No description provided for @shareLocationBody.
  ///
  /// In en, this message translates to:
  /// **'Map, presence, and group live location.'**
  String get shareLocationBody;

  /// No description provided for @businessSettings.
  ///
  /// In en, this message translates to:
  /// **'Business settings'**
  String get businessSettings;

  /// No description provided for @addBusiness.
  ///
  /// In en, this message translates to:
  /// **'Add business account'**
  String get addBusiness;

  /// No description provided for @orders.
  ///
  /// In en, this message translates to:
  /// **'Orders'**
  String get orders;

  /// No description provided for @logoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out of this account?'**
  String get logoutTitle;

  /// No description provided for @logoutBody.
  ///
  /// In en, this message translates to:
  /// **'The account stays saved on this device, so you can sign in again without a password.'**
  String get logoutBody;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @inactive.
  ///
  /// In en, this message translates to:
  /// **'Inactive'**
  String get inactive;

  /// No description provided for @verifyEmailTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get verifyEmailTitle;

  /// No description provided for @verifyEmailBody.
  ///
  /// In en, this message translates to:
  /// **'We sent a verification link to {email}. Open it to activate your account.'**
  String verifyEmailBody(String email);

  /// No description provided for @verifyEmailSent.
  ///
  /// In en, this message translates to:
  /// **'Verification email sent. Check your inbox and spam folder.'**
  String get verifyEmailSent;

  /// No description provided for @verifyEmailCheck.
  ///
  /// In en, this message translates to:
  /// **'I\'ve verified'**
  String get verifyEmailCheck;

  /// No description provided for @verifyEmailResend.
  ///
  /// In en, this message translates to:
  /// **'Resend email'**
  String get verifyEmailResend;

  /// No description provided for @verifyEmailLogout.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get verifyEmailLogout;

  /// No description provided for @verifyEmailHint.
  ///
  /// In en, this message translates to:
  /// **'The link is valid for 24 hours. After verifying, return to this app.'**
  String get verifyEmailHint;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get forgotPassword;

  /// No description provided for @forgotPasswordTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get forgotPasswordTitle;

  /// No description provided for @forgotPasswordBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your account email. We\'ll send a link to set a new password.'**
  String get forgotPasswordBody;

  /// No description provided for @sendResetLink.
  ///
  /// In en, this message translates to:
  /// **'Send reset link'**
  String get sendResetLink;

  /// No description provided for @resetLinkSent.
  ///
  /// In en, this message translates to:
  /// **'If that email is registered, a reset link is on its way. Check your inbox and spam folder.'**
  String get resetLinkSent;

  /// No description provided for @backToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get backToSignIn;

  /// No description provided for @changePassword.
  ///
  /// In en, this message translates to:
  /// **'Change password'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In en, this message translates to:
  /// **'Current password'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmNewPassword.
  ///
  /// In en, this message translates to:
  /// **'Repeat new password'**
  String get confirmNewPassword;

  /// No description provided for @passwordChanged.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully.'**
  String get passwordChanged;

  /// No description provided for @passwordChangedFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change the password. Check your connection and try again.'**
  String get passwordChangedFailed;

  /// No description provided for @passwordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters.'**
  String get passwordTooShort;

  /// No description provided for @passwordsDoNotMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match.'**
  String get passwordsDoNotMatch;

  /// No description provided for @notVerified.
  ///
  /// In en, this message translates to:
  /// **'Not verified'**
  String get notVerified;

  /// No description provided for @noInternetTitle.
  ///
  /// In en, this message translates to:
  /// **'No internet connection'**
  String get noInternetTitle;

  /// No description provided for @noInternetBody.
  ///
  /// In en, this message translates to:
  /// **'Check your Wi-Fi or mobile data, then try again.'**
  String get noInternetBody;

  /// No description provided for @noInternetRetrying.
  ///
  /// In en, this message translates to:
  /// **'Trying to reconnect automatically…'**
  String get noInternetRetrying;

  /// No description provided for @backgroundLocation.
  ///
  /// In en, this message translates to:
  /// **'Share location in background'**
  String get backgroundLocation;

  /// No description provided for @backgroundLocationBody.
  ///
  /// In en, this message translates to:
  /// **'Share your location and update it every 5 minutes in the background (±1% battery per hour). Turn off to stop sharing.'**
  String get backgroundLocationBody;

  /// No description provided for @backgroundLocationDenied.
  ///
  /// In en, this message translates to:
  /// **'The \'Allow all the time\' location permission is required for background updates.'**
  String get backgroundLocationDenied;

  /// No description provided for @groupLocationNeedsRealtime.
  ///
  /// In en, this message translates to:
  /// **'Turn on Share location in background in Settings first to enable group location sharing.'**
  String get groupLocationNeedsRealtime;

  /// No description provided for @openSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Settings'**
  String get openSettings;

  /// No description provided for @groupMapActiveMembers.
  ///
  /// In en, this message translates to:
  /// **'Active members'**
  String get groupMapActiveMembers;

  /// No description provided for @groupMapNoActiveMembers.
  ///
  /// In en, this message translates to:
  /// **'No member is sharing location yet.'**
  String get groupMapNoActiveMembers;

  /// No description provided for @groupMapRealtimeOff.
  ///
  /// In en, this message translates to:
  /// **'Realtime GPS is off. Group location sharing was stopped automatically.'**
  String get groupMapRealtimeOff;

  /// No description provided for @groupMapEnableRealtimeFirst.
  ///
  /// In en, this message translates to:
  /// **'Turn on realtime GPS first'**
  String get groupMapEnableRealtimeFirst;

  /// No description provided for @groupMapDirections.
  ///
  /// In en, this message translates to:
  /// **'Directions to member'**
  String get groupMapDirections;

  /// No description provided for @location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get location;

  /// No description provided for @currentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get currentLocation;

  /// No description provided for @sendCurrentLocationBody.
  ///
  /// In en, this message translates to:
  /// **'Send your current location point'**
  String get sendCurrentLocationBody;

  /// No description provided for @liveLocation.
  ///
  /// In en, this message translates to:
  /// **'Live location'**
  String get liveLocation;

  /// No description provided for @shareLiveOneHour.
  ///
  /// In en, this message translates to:
  /// **'Share live · 1 hour'**
  String get shareLiveOneHour;

  /// No description provided for @shareLiveEightHours.
  ///
  /// In en, this message translates to:
  /// **'Share live · 8 hours'**
  String get shareLiveEightHours;

  /// No description provided for @liveNeedsRealtime.
  ///
  /// In en, this message translates to:
  /// **'Turn on realtime GPS in Settings to share live location.'**
  String get liveNeedsRealtime;

  /// No description provided for @liveMembersSharing.
  ///
  /// In en, this message translates to:
  /// **'{count} members are sharing live location.'**
  String liveMembersSharing(String count);

  /// No description provided for @liveYouSharing.
  ///
  /// In en, this message translates to:
  /// **'You are sharing live location.'**
  String get liveYouSharing;

  /// No description provided for @liveOnlyGroups.
  ///
  /// In en, this message translates to:
  /// **'Live location is only available in group chats.'**
  String get liveOnlyGroups;

  /// No description provided for @locationShared.
  ///
  /// In en, this message translates to:
  /// **'Location shared.'**
  String get locationShared;

  /// No description provided for @tapToViewMap.
  ///
  /// In en, this message translates to:
  /// **'Tap to view map'**
  String get tapToViewMap;

  /// No description provided for @businessInactiveTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} is inactive'**
  String businessInactiveTitle(String name);

  /// No description provided for @businessInactiveBody.
  ///
  /// In en, this message translates to:
  /// **'The 24-hour active period has ended. Activate it again so the business appears and can receive orders.'**
  String get businessInactiveBody;

  /// No description provided for @activateBusiness.
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get activateBusiness;

  /// No description provided for @businessNeedsRealtime.
  ///
  /// In en, this message translates to:
  /// **'This business uses realtime location. Turn on Share location in background in Settings.'**
  String get businessNeedsRealtime;

  /// No description provided for @businessActivated.
  ///
  /// In en, this message translates to:
  /// **'Business activated.'**
  String get businessActivated;

  /// No description provided for @manageCatalog.
  ///
  /// In en, this message translates to:
  /// **'Manage items/services'**
  String get manageCatalog;

  /// No description provided for @deactivate.
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get deactivate;

  /// No description provided for @businessDeactivated.
  ///
  /// In en, this message translates to:
  /// **'Business turned off.'**
  String get businessDeactivated;

  /// No description provided for @businessToggleOnTitle.
  ///
  /// In en, this message translates to:
  /// **'Activate business?'**
  String get businessToggleOnTitle;

  /// No description provided for @businessToggleOnBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will appear on the map and can receive orders for 24 hours.'**
  String businessToggleOnBody(String name);

  /// No description provided for @businessToggleOffTitle.
  ///
  /// In en, this message translates to:
  /// **'Turn off business?'**
  String get businessToggleOffTitle;

  /// No description provided for @businessToggleOffBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will be hidden from the map and stop receiving orders.'**
  String businessToggleOffBody(String name);

  /// No description provided for @fixedLocation.
  ///
  /// In en, this message translates to:
  /// **'Fixed location'**
  String get fixedLocation;

  /// No description provided for @realtimeLocation.
  ///
  /// In en, this message translates to:
  /// **'Realtime GPS'**
  String get realtimeLocation;

  /// No description provided for @businessServices.
  ///
  /// In en, this message translates to:
  /// **'Products & services'**
  String get businessServices;

  /// No description provided for @addService.
  ///
  /// In en, this message translates to:
  /// **'Add product/service'**
  String get addService;

  /// No description provided for @serviceName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get serviceName;

  /// No description provided for @servicePrice.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get servicePrice;

  /// No description provided for @discountPrice.
  ///
  /// In en, this message translates to:
  /// **'Discount price (optional)'**
  String get discountPrice;

  /// No description provided for @discountTooHigh.
  ///
  /// In en, this message translates to:
  /// **'Discount must be lower than the original price.'**
  String get discountTooHigh;

  /// No description provided for @serviceKind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get serviceKind;

  /// No description provided for @serviceDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get serviceDescription;

  /// No description provided for @serviceUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get serviceUnit;

  /// No description provided for @serviceProduct.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get serviceProduct;

  /// No description provided for @serviceService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get serviceService;

  /// No description provided for @serviceRide.
  ///
  /// In en, this message translates to:
  /// **'Ride'**
  String get serviceRide;

  /// No description provided for @emptyServices.
  ///
  /// In en, this message translates to:
  /// **'No products or services yet.'**
  String get emptyServices;

  /// No description provided for @editService.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editService;

  /// No description provided for @serviceSaved.
  ///
  /// In en, this message translates to:
  /// **'Product/service saved.'**
  String get serviceSaved;

  /// No description provided for @serviceDeleted.
  ///
  /// In en, this message translates to:
  /// **'Product/service deleted.'**
  String get serviceDeleted;

  /// No description provided for @driverNoCatalog.
  ///
  /// In en, this message translates to:
  /// **'Products and services are only for non-driver businesses. Use the settings button to manage your profile and location.'**
  String get driverNoCatalog;

  /// No description provided for @enableStock.
  ///
  /// In en, this message translates to:
  /// **'Enable stock'**
  String get enableStock;

  /// No description provided for @stockQuantity.
  ///
  /// In en, this message translates to:
  /// **'Stock quantity'**
  String get stockQuantity;

  /// No description provided for @serviceImage.
  ///
  /// In en, this message translates to:
  /// **'Image (optional)'**
  String get serviceImage;

  /// No description provided for @chooseImage.
  ///
  /// In en, this message translates to:
  /// **'Choose image'**
  String get chooseImage;

  /// No description provided for @removeImage.
  ///
  /// In en, this message translates to:
  /// **'Remove image'**
  String get removeImage;

  /// No description provided for @itemActive.
  ///
  /// In en, this message translates to:
  /// **'Item active'**
  String get itemActive;

  /// No description provided for @stockMinimum.
  ///
  /// In en, this message translates to:
  /// **'Minimum stock'**
  String get stockMinimum;

  /// No description provided for @stockLabel.
  ///
  /// In en, this message translates to:
  /// **'Stock'**
  String get stockLabel;

  /// No description provided for @minOrder.
  ///
  /// In en, this message translates to:
  /// **'Minimum order'**
  String get minOrder;

  /// No description provided for @serviceDuration.
  ///
  /// In en, this message translates to:
  /// **'Service duration (minutes)'**
  String get serviceDuration;

  /// No description provided for @stopSharing.
  ///
  /// In en, this message translates to:
  /// **'Stop sharing'**
  String get stopSharing;

  /// No description provided for @locationUpdate.
  ///
  /// In en, this message translates to:
  /// **'Location updates'**
  String get locationUpdate;

  /// No description provided for @locationUpdateForeground.
  ///
  /// In en, this message translates to:
  /// **'Only while the app is open'**
  String get locationUpdateForeground;

  /// No description provided for @locationUpdateAlways.
  ///
  /// In en, this message translates to:
  /// **'Always (every 3 minutes)'**
  String get locationUpdateAlways;

  /// No description provided for @pinSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Create a security PIN'**
  String get pinSetupTitle;

  /// No description provided for @pinSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Create a 6-digit PIN. It is asked when you sign in again without a password.'**
  String get pinSetupBody;

  /// No description provided for @pinLabel.
  ///
  /// In en, this message translates to:
  /// **'6-digit PIN'**
  String get pinLabel;

  /// No description provided for @pinConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat PIN'**
  String get pinConfirmLabel;

  /// No description provided for @pinMismatch.
  ///
  /// In en, this message translates to:
  /// **'PINs do not match.'**
  String get pinMismatch;

  /// No description provided for @pinInvalidLength.
  ///
  /// In en, this message translates to:
  /// **'PIN must be 6 digits.'**
  String get pinInvalidLength;

  /// No description provided for @pinSave.
  ///
  /// In en, this message translates to:
  /// **'Save PIN'**
  String get pinSave;

  /// No description provided for @pinEnterTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN'**
  String get pinEnterTitle;

  /// No description provided for @pinEnterBody.
  ///
  /// In en, this message translates to:
  /// **'Enter your 6-digit PIN to sign in to this account.'**
  String get pinEnterBody;

  /// No description provided for @pinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN.'**
  String get pinWrong;

  /// No description provided for @pinContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get pinContinue;

  /// No description provided for @pinDeviceNote.
  ///
  /// In en, this message translates to:
  /// **'This PIN is for this account on this device. Other accounts or devices have different PINs.'**
  String get pinDeviceNote;

  /// No description provided for @pinForgot.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN? Sign in with password'**
  String get pinForgot;

  /// No description provided for @pinTooMany.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please sign in with your password.'**
  String get pinTooMany;

  /// No description provided for @changePin.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get changePin;

  /// No description provided for @pinChanged.
  ///
  /// In en, this message translates to:
  /// **'PIN updated.'**
  String get pinChanged;

  /// No description provided for @pinCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current PIN'**
  String get pinCurrent;

  /// No description provided for @apiErrorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get apiErrorGeneric;

  /// No description provided for @apiErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the server. Check your internet connection.'**
  String get apiErrorNetwork;

  /// No description provided for @apiErrorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The server is not responding. Try again.'**
  String get apiErrorTimeout;

  /// No description provided for @apiErrorTls.
  ///
  /// In en, this message translates to:
  /// **'Secure connection failed. Check the device date & time.'**
  String get apiErrorTls;

  /// No description provided for @apiErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session has ended. Please sign in again.'**
  String get apiErrorUnauthorized;

  /// No description provided for @apiErrorForbidden.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission to do this.'**
  String get apiErrorForbidden;

  /// No description provided for @apiErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'Data not found.'**
  String get apiErrorNotFound;

  /// No description provided for @apiErrorConflict.
  ///
  /// In en, this message translates to:
  /// **'The data already exists or conflicts.'**
  String get apiErrorConflict;

  /// No description provided for @apiErrorBusy.
  ///
  /// In en, this message translates to:
  /// **'The recipient is busy (in a call or live stream).'**
  String get apiErrorBusy;

  /// No description provided for @apiErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The submitted data is invalid.'**
  String get apiErrorValidation;

  /// No description provided for @apiErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment.'**
  String get apiErrorRateLimited;

  /// No description provided for @apiErrorServer.
  ///
  /// In en, this message translates to:
  /// **'The server is having problems. Try again later.'**
  String get apiErrorServer;

  /// No description provided for @apiErrorUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload failed. Try again.'**
  String get apiErrorUpload;

  /// No description provided for @broadcastTab.
  ///
  /// In en, this message translates to:
  /// **'Offers'**
  String get broadcastTab;

  /// No description provided for @noBroadcastOffers.
  ///
  /// In en, this message translates to:
  /// **'No offers nearby.'**
  String get noBroadcastOffers;

  /// No description provided for @holdOffer.
  ///
  /// In en, this message translates to:
  /// **'Hold offer'**
  String get holdOffer;

  /// No description provided for @releaseOffer.
  ///
  /// In en, this message translates to:
  /// **'Release'**
  String get releaseOffer;

  /// No description provided for @acceptOffer.
  ///
  /// In en, this message translates to:
  /// **'Take job'**
  String get acceptOffer;

  /// No description provided for @heldOffer.
  ///
  /// In en, this message translates to:
  /// **'On hold'**
  String get heldOffer;

  /// No description provided for @activeBroadcast.
  ///
  /// In en, this message translates to:
  /// **'Active jobs'**
  String get activeBroadcast;

  /// No description provided for @broadcastHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get broadcastHistory;

  /// No description provided for @swipeToHold.
  ///
  /// In en, this message translates to:
  /// **'Swipe right to hold'**
  String get swipeToHold;

  /// No description provided for @statusAssigned.
  ///
  /// In en, this message translates to:
  /// **'Assigned'**
  String get statusAssigned;

  /// No description provided for @statusToPickup.
  ///
  /// In en, this message translates to:
  /// **'Heading to pickup'**
  String get statusToPickup;

  /// No description provided for @statusPicked.
  ///
  /// In en, this message translates to:
  /// **'Picked up'**
  String get statusPicked;

  /// No description provided for @statusDelivering.
  ///
  /// In en, this message translates to:
  /// **'Delivering'**
  String get statusDelivering;

  /// No description provided for @broadcastSent.
  ///
  /// In en, this message translates to:
  /// **'Looking for a nearby driver…'**
  String get broadcastSent;

  /// No description provided for @apiErrorPrepaid.
  ///
  /// In en, this message translates to:
  /// **'Delivery orders must be paid by transfer first.'**
  String get apiErrorPrepaid;

  /// No description provided for @apiErrorPaymentRequired.
  ///
  /// In en, this message translates to:
  /// **'Payment has not been confirmed.'**
  String get apiErrorPaymentRequired;

  /// No description provided for @cart.
  ///
  /// In en, this message translates to:
  /// **'Cart'**
  String get cart;

  /// No description provided for @searchItems.
  ///
  /// In en, this message translates to:
  /// **'Search items/services…'**
  String get searchItems;

  /// No description provided for @catalogAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get catalogAll;

  /// No description provided for @catalogActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get catalogActive;

  /// No description provided for @catalogOutOfStock.
  ///
  /// In en, this message translates to:
  /// **'Out of stock'**
  String get catalogOutOfStock;

  /// No description provided for @catalogSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get catalogSort;

  /// No description provided for @catalogSortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get catalogSortNewest;

  /// No description provided for @catalogSortCheapest.
  ///
  /// In en, this message translates to:
  /// **'Lowest price'**
  String get catalogSortCheapest;

  /// No description provided for @catalogSortName.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get catalogSortName;

  /// No description provided for @catalogDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get catalogDuplicate;

  /// No description provided for @catalogExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export CSV'**
  String get catalogExportCsv;

  /// No description provided for @catalogImportCsv.
  ///
  /// In en, this message translates to:
  /// **'Import CSV'**
  String get catalogImportCsv;

  /// No description provided for @catalogExported.
  ///
  /// In en, this message translates to:
  /// **'Catalog CSV ready to share.'**
  String get catalogExported;

  /// No description provided for @catalogImportDone.
  ///
  /// In en, this message translates to:
  /// **'{count} items imported.'**
  String catalogImportDone(int count);

  /// No description provided for @catalogImportError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the CSV file.'**
  String get catalogImportError;

  /// No description provided for @catalogItemCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String catalogItemCount(int count);

  /// No description provided for @catalogLowStock.
  ///
  /// In en, this message translates to:
  /// **'{count} left'**
  String catalogLowStock(int count);

  /// No description provided for @catalogEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Add your first product or service so customers can order.'**
  String get catalogEmptyHint;

  /// No description provided for @catalogNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No items match this filter.'**
  String get catalogNoMatch;

  /// No description provided for @catalogClearFilter.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get catalogClearFilter;

  /// No description provided for @catalogSectionInfo.
  ///
  /// In en, this message translates to:
  /// **'Basic information'**
  String get catalogSectionInfo;

  /// No description provided for @catalogSectionPricing.
  ///
  /// In en, this message translates to:
  /// **'Price & stock'**
  String get catalogSectionPricing;

  /// No description provided for @catalogSectionMedia.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get catalogSectionMedia;

  /// No description provided for @catalogPreview.
  ///
  /// In en, this message translates to:
  /// **'Customer preview'**
  String get catalogPreview;

  /// No description provided for @catalogPreviewName.
  ///
  /// In en, this message translates to:
  /// **'Item name'**
  String get catalogPreviewName;

  /// No description provided for @catalogSaveAndAdd.
  ///
  /// In en, this message translates to:
  /// **'Save & add another'**
  String get catalogSaveAndAdd;

  /// No description provided for @catalogDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get catalogDiscardTitle;

  /// No description provided for @catalogDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Your changes to this item will be lost.'**
  String get catalogDiscardBody;

  /// No description provided for @catalogDiscardConfirm.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get catalogDiscardConfirm;

  /// No description provided for @catalogNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get catalogNameRequired;

  /// No description provided for @catalogPriceRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid price.'**
  String get catalogPriceRequired;

  /// No description provided for @catalogDiscountShort.
  ///
  /// In en, this message translates to:
  /// **'Discount (optional)'**
  String get catalogDiscountShort;

  /// No description provided for @catalogPriceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid price.'**
  String get catalogPriceInvalid;

  /// No description provided for @catalogDiscountTooHighShort.
  ///
  /// In en, this message translates to:
  /// **'Discount ≥ price.'**
  String get catalogDiscountTooHighShort;

  /// No description provided for @catalogCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get catalogCategory;

  /// No description provided for @catalogCategoryHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Food, Drinks'**
  String get catalogCategoryHint;

  /// No description provided for @catalogSku.
  ///
  /// In en, this message translates to:
  /// **'SKU / code'**
  String get catalogSku;

  /// No description provided for @catalogWeight.
  ///
  /// In en, this message translates to:
  /// **'Weight (g)'**
  String get catalogWeight;

  /// No description provided for @catalogPreviewAction.
  ///
  /// In en, this message translates to:
  /// **'Preview catalog'**
  String get catalogPreviewAction;

  /// No description provided for @availability.
  ///
  /// In en, this message translates to:
  /// **'Availability'**
  String get availability;

  /// No description provided for @availabilityHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for every day and all day.'**
  String get availabilityHint;

  /// No description provided for @everyDay.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get everyDay;

  /// No description provided for @allDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get allDay;

  /// No description provided for @openTime.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openTime;

  /// No description provided for @closeTime.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeTime;

  /// No description provided for @unavailableNow.
  ///
  /// In en, this message translates to:
  /// **'Closed now'**
  String get unavailableNow;

  /// No description provided for @openNow.
  ///
  /// In en, this message translates to:
  /// **'Open now'**
  String get openNow;

  /// No description provided for @optionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Variants / options'**
  String get optionsTitle;

  /// No description provided for @optionName.
  ///
  /// In en, this message translates to:
  /// **'Option name'**
  String get optionName;

  /// No description provided for @optionExtra.
  ///
  /// In en, this message translates to:
  /// **'Extra price'**
  String get optionExtra;

  /// No description provided for @addOption.
  ///
  /// In en, this message translates to:
  /// **'Add option'**
  String get addOption;

  /// No description provided for @removeOption.
  ///
  /// In en, this message translates to:
  /// **'Remove option'**
  String get removeOption;

  /// No description provided for @optionLabel.
  ///
  /// In en, this message translates to:
  /// **'Option'**
  String get optionLabel;

  /// No description provided for @optionExtraShort.
  ///
  /// In en, this message translates to:
  /// **'Extra'**
  String get optionExtraShort;

  /// No description provided for @timezone.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get timezone;

  /// No description provided for @timezoneHint.
  ///
  /// In en, this message translates to:
  /// **'Used for item availability hours.'**
  String get timezoneHint;

  /// No description provided for @optionGroup.
  ///
  /// In en, this message translates to:
  /// **'Group (e.g. Size)'**
  String get optionGroup;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @catalogAllCategories.
  ///
  /// In en, this message translates to:
  /// **'All categories'**
  String get catalogAllCategories;

  /// No description provided for @catalogSummary.
  ///
  /// In en, this message translates to:
  /// **'{items} items · {active} active · {closed} closed'**
  String catalogSummary(int items, int active, int closed);

  /// No description provided for @soldCount.
  ///
  /// In en, this message translates to:
  /// **'Sold {count}'**
  String soldCount(int count);

  /// No description provided for @postPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get postPreview;

  /// No description provided for @postAudiencePublic.
  ///
  /// In en, this message translates to:
  /// **'Public'**
  String get postAudiencePublic;

  /// No description provided for @postAudienceNearby.
  ///
  /// In en, this message translates to:
  /// **'Nearby (2 km)'**
  String get postAudienceNearby;

  /// No description provided for @postAudienceContacts.
  ///
  /// In en, this message translates to:
  /// **'Contacts only'**
  String get postAudienceContacts;

  /// No description provided for @postAudiencePublicHint.
  ///
  /// In en, this message translates to:
  /// **'Anyone using the app can see this post.'**
  String get postAudiencePublicHint;

  /// No description provided for @postAudienceNearbyHint.
  ///
  /// In en, this message translates to:
  /// **'Contacts and accounts within 2 km.'**
  String get postAudienceNearbyHint;

  /// No description provided for @postAudienceContactsHint.
  ///
  /// In en, this message translates to:
  /// **'Only your saved contacts.'**
  String get postAudienceContactsHint;

  /// No description provided for @postCover.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get postCover;

  /// No description provided for @postDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard post?'**
  String get postDiscardTitle;

  /// No description provided for @postDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Your draft will be lost.'**
  String get postDiscardBody;

  /// No description provided for @postNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get postNow;

  /// No description provided for @postAudience.
  ///
  /// In en, this message translates to:
  /// **'Audience'**
  String get postAudience;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'ar',
    'de',
    'en',
    'es',
    'fil',
    'fr',
    'hi',
    'id',
    'ja',
    'ko',
    'ms',
    'nl',
    'pt',
    'th',
    'vi',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'fil':
      return AppLocalizationsFil();
    case 'fr':
      return AppLocalizationsFr();
    case 'hi':
      return AppLocalizationsHi();
    case 'id':
      return AppLocalizationsId();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'ms':
      return AppLocalizationsMs();
    case 'nl':
      return AppLocalizationsNl();
    case 'pt':
      return AppLocalizationsPt();
    case 'th':
      return AppLocalizationsTh();
    case 'vi':
      return AppLocalizationsVi();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
