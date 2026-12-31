// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'ByDerr Beta';

  @override
  String get tagline => 'Chat, map, and business around you.';

  @override
  String get navChat => 'Chat';

  @override
  String get navMap => 'Map';

  @override
  String get navPost => 'Post';

  @override
  String get navCallLog => 'Call log';

  @override
  String get profile => 'Profile';

  @override
  String get settings => 'Settings';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System default';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get signIn => 'Sign in';

  @override
  String get signOut => 'Sign out';

  @override
  String get email => 'Email';

  @override
  String get password => 'Password';

  @override
  String get register => 'Register';

  @override
  String get createAccount => 'Create account';

  @override
  String get savedAccounts => 'Saved accounts';

  @override
  String get signInOther => 'Or sign in with another account';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get close => 'Close';

  @override
  String get back => 'Back';

  @override
  String get retry => 'Retry';

  @override
  String get search => 'Search';

  @override
  String get loading => 'Loading…';

  @override
  String get error => 'Something went wrong';

  @override
  String get connected => 'Connected';

  @override
  String get online => 'Online';

  @override
  String get offline => 'Offline';

  @override
  String get send => 'Send';

  @override
  String get chatEmpty => 'No chats yet';

  @override
  String get messageHint => 'Type a message…';

  @override
  String get myLocation => 'My location';

  @override
  String get directions => 'Directions';

  @override
  String get startNavigation => 'Start';

  @override
  String get stopNavigation => 'Stop navigation';

  @override
  String get arrived => 'You have arrived';

  @override
  String get distance => 'Distance';

  @override
  String get eta => 'Estimated time';

  @override
  String get routeActive => 'Route active';

  @override
  String get calling => 'Calling…';

  @override
  String get ringing => 'Ringing…';

  @override
  String get incomingCall => 'Incoming call';

  @override
  String get outgoingCall => 'Outgoing call';

  @override
  String get accept => 'Accept';

  @override
  String get decline => 'Decline';

  @override
  String get endCall => 'End call';

  @override
  String get mute => 'Mute';

  @override
  String get unmute => 'Unmute';

  @override
  String get speaker => 'Speaker';

  @override
  String get camera => 'Camera';

  @override
  String get participants => 'Participants';

  @override
  String get notifications => 'Notifications';

  @override
  String get checkUpdate => 'Check for updates';

  @override
  String get installUpdate => 'Install update';

  @override
  String get noAccountRegister => 'Don\'t have an account? Register';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get profileTitle => 'Profile';

  @override
  String get sectionDisplay => 'Appearance';

  @override
  String get sectionAccount => 'Account';

  @override
  String get sectionPrivacy => 'Privacy & permissions';

  @override
  String get sectionOther => 'More';

  @override
  String get appVersion => 'App version';

  @override
  String get upToDate => 'The app is up to date.';

  @override
  String get checkingUpdate => 'Checking for updates…';

  @override
  String get readyToInstall => 'Ready to install';

  @override
  String get updateFailed => 'Failed to check for updates.';

  @override
  String get installHint => 'Download and install the latest APK';

  @override
  String get install => 'Install';

  @override
  String get updateBackground =>
      'Update downloading in the background (Wi-Fi only).';

  @override
  String get unknownApps =>
      'Allow “Install unknown apps” for ByDerr Beta, then tap Install again.';

  @override
  String get notificationFeed => 'Notification feed';

  @override
  String get notificationFeedBody =>
      'Messages, likes, comments, and order updates.';

  @override
  String get shareLocation => 'Share location';

  @override
  String get shareLocationBody => 'Map, presence, and group live location.';

  @override
  String get businessSettings => 'Business settings';

  @override
  String get addBusiness => 'Add business account';

  @override
  String get orders => 'Orders';

  @override
  String get logoutTitle => 'Sign out of this account?';

  @override
  String get logoutBody =>
      'The account stays saved on this device, so you can sign in again without a password.';

  @override
  String get active => 'Active';

  @override
  String get inactive => 'Inactive';

  @override
  String get verifyEmailTitle => 'Verify your email';

  @override
  String verifyEmailBody(String email) {
    return 'We sent a verification link to $email. Open it to activate your account.';
  }

  @override
  String get verifyEmailSent =>
      'Verification email sent. Check your inbox and spam folder.';

  @override
  String get verifyEmailCheck => 'I\'ve verified';

  @override
  String get verifyEmailResend => 'Resend email';

  @override
  String get verifyEmailLogout => 'Sign out';

  @override
  String get verifyEmailHint =>
      'The link is valid for 24 hours. After verifying, return to this app.';

  @override
  String get forgotPassword => 'Forgot password?';

  @override
  String get forgotPasswordTitle => 'Reset password';

  @override
  String get forgotPasswordBody =>
      'Enter your account email. We\'ll send a link to set a new password.';

  @override
  String get sendResetLink => 'Send reset link';

  @override
  String get resetLinkSent =>
      'If that email is registered, a reset link is on its way. Check your inbox and spam folder.';

  @override
  String get backToSignIn => 'Back to sign in';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmNewPassword => 'Repeat new password';

  @override
  String get passwordChanged => 'Password changed successfully.';

  @override
  String get passwordChangedFailed =>
      'Could not change the password. Check your connection and try again.';

  @override
  String get passwordTooShort => 'Password must be at least 8 characters.';

  @override
  String get passwordsDoNotMatch => 'Passwords do not match.';

  @override
  String get notVerified => 'Not verified';

  @override
  String get noInternetTitle => 'No internet connection';

  @override
  String get noInternetBody =>
      'Check your Wi-Fi or mobile data, then try again.';

  @override
  String get noInternetRetrying => 'Trying to reconnect automatically…';

  @override
  String get backgroundLocation => 'Share location in background';

  @override
  String get backgroundLocationBody =>
      'Share your location and update it every 5 minutes in the background (±1% battery per hour). Turn off to stop sharing.';

  @override
  String get backgroundLocationDenied =>
      'The \'Allow all the time\' location permission is required for background updates.';

  @override
  String get groupLocationNeedsRealtime =>
      'Turn on Share location in background in Settings first to enable group location sharing.';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get groupMapActiveMembers => 'Active members';

  @override
  String get groupMapNoActiveMembers => 'No member is sharing location yet.';

  @override
  String get groupMapRealtimeOff =>
      'Realtime GPS is off. Group location sharing was stopped automatically.';

  @override
  String get groupMapEnableRealtimeFirst => 'Turn on realtime GPS first';

  @override
  String get groupMapDirections => 'Directions to member';

  @override
  String get location => 'Location';

  @override
  String get currentLocation => 'Current location';

  @override
  String get sendCurrentLocationBody => 'Send your current location point';

  @override
  String get liveLocation => 'Live location';

  @override
  String get shareLiveOneHour => 'Share live · 1 hour';

  @override
  String get shareLiveEightHours => 'Share live · 8 hours';

  @override
  String get liveNeedsRealtime =>
      'Turn on realtime GPS in Settings to share live location.';

  @override
  String liveMembersSharing(String count) {
    return '$count members are sharing live location.';
  }

  @override
  String get liveYouSharing => 'You are sharing live location.';

  @override
  String get liveOnlyGroups =>
      'Live location is only available in group chats.';

  @override
  String get locationShared => 'Location shared.';

  @override
  String get tapToViewMap => 'Tap to view map';

  @override
  String businessInactiveTitle(String name) {
    return '$name is inactive';
  }

  @override
  String get businessInactiveBody =>
      'The 24-hour active period has ended. Activate it again so the business appears and can receive orders.';

  @override
  String get activateBusiness => 'Activate';

  @override
  String get businessNeedsRealtime =>
      'This business uses realtime location. Turn on Share location in background in Settings.';

  @override
  String get businessActivated => 'Business activated.';

  @override
  String get manageCatalog => 'Manage items/services';

  @override
  String get deactivate => 'Turn off';

  @override
  String get businessDeactivated => 'Business turned off.';

  @override
  String get businessToggleOnTitle => 'Activate business?';

  @override
  String businessToggleOnBody(String name) {
    return '$name will appear on the map and can receive orders for 24 hours.';
  }

  @override
  String get businessToggleOffTitle => 'Turn off business?';

  @override
  String businessToggleOffBody(String name) {
    return '$name will be hidden from the map and stop receiving orders.';
  }

  @override
  String get fixedLocation => 'Fixed location';

  @override
  String get realtimeLocation => 'Realtime GPS';

  @override
  String get businessServices => 'Products & services';

  @override
  String get addService => 'Add product/service';

  @override
  String get serviceName => 'Name';

  @override
  String get servicePrice => 'Price';

  @override
  String get discountPrice => 'Discount price (optional)';

  @override
  String get discountTooHigh =>
      'Discount must be lower than the original price.';

  @override
  String get serviceKind => 'Kind';

  @override
  String get serviceDescription => 'Description';

  @override
  String get serviceUnit => 'Unit';

  @override
  String get serviceProduct => 'Product';

  @override
  String get serviceService => 'Service';

  @override
  String get serviceRide => 'Ride';

  @override
  String get emptyServices => 'No products or services yet.';

  @override
  String get editService => 'Edit';

  @override
  String get serviceSaved => 'Product/service saved.';

  @override
  String get serviceDeleted => 'Product/service deleted.';

  @override
  String get driverNoCatalog =>
      'Products and services are only for non-driver businesses. Use the settings button to manage your profile and location.';

  @override
  String get enableStock => 'Enable stock';

  @override
  String get stockQuantity => 'Stock quantity';

  @override
  String get serviceImage => 'Image (optional)';

  @override
  String get chooseImage => 'Choose image';

  @override
  String get removeImage => 'Remove image';

  @override
  String get itemActive => 'Item active';

  @override
  String get stockMinimum => 'Minimum stock';

  @override
  String get stockLabel => 'Stock';

  @override
  String get minOrder => 'Minimum order';

  @override
  String get serviceDuration => 'Service duration (minutes)';

  @override
  String get stopSharing => 'Stop sharing';

  @override
  String get locationUpdate => 'Location updates';

  @override
  String get locationUpdateForeground => 'Only while the app is open';

  @override
  String get locationUpdateAlways => 'Always (every 3 minutes)';

  @override
  String get pinSetupTitle => 'Create a security PIN';

  @override
  String get pinSetupBody =>
      'Create a 6-digit PIN. It is asked when you sign in again without a password.';

  @override
  String get pinLabel => '6-digit PIN';

  @override
  String get pinConfirmLabel => 'Repeat PIN';

  @override
  String get pinMismatch => 'PINs do not match.';

  @override
  String get pinInvalidLength => 'PIN must be 6 digits.';

  @override
  String get pinSave => 'Save PIN';

  @override
  String get pinEnterTitle => 'Enter PIN';

  @override
  String get pinEnterBody =>
      'Enter your 6-digit PIN to sign in to this account.';

  @override
  String get pinWrong => 'Wrong PIN.';

  @override
  String get pinContinue => 'Continue';

  @override
  String get pinDeviceNote =>
      'This PIN is for this account on this device. Other accounts or devices have different PINs.';

  @override
  String get pinForgot => 'Forgot PIN? Sign in with password';

  @override
  String get pinTooMany =>
      'Too many attempts. Please sign in with your password.';

  @override
  String get changePin => 'Change PIN';

  @override
  String get pinChanged => 'PIN updated.';

  @override
  String get pinCurrent => 'Current PIN';

  @override
  String get apiErrorGeneric => 'Something went wrong. Try again.';

  @override
  String get apiErrorNetwork =>
      'Cannot reach the server. Check your internet connection.';

  @override
  String get apiErrorTimeout => 'The server is not responding. Try again.';

  @override
  String get apiErrorTls =>
      'Secure connection failed. Check the device date & time.';

  @override
  String get apiErrorUnauthorized =>
      'Your session has ended. Please sign in again.';

  @override
  String get apiErrorForbidden => 'You do not have permission to do this.';

  @override
  String get apiErrorNotFound => 'Data not found.';

  @override
  String get apiErrorConflict => 'The data already exists or conflicts.';

  @override
  String get apiErrorBusy =>
      'The recipient is busy (in a call or live stream).';

  @override
  String get apiErrorValidation => 'The submitted data is invalid.';

  @override
  String get apiErrorRateLimited => 'Too many attempts. Wait a moment.';

  @override
  String get apiErrorServer =>
      'The server is having problems. Try again later.';

  @override
  String get apiErrorUpload => 'Upload failed. Try again.';

  @override
  String get broadcastTab => 'Offers';

  @override
  String get noBroadcastOffers => 'No offers nearby.';

  @override
  String get holdOffer => 'Hold offer';

  @override
  String get releaseOffer => 'Release';

  @override
  String get acceptOffer => 'Take job';

  @override
  String get heldOffer => 'On hold';

  @override
  String get activeBroadcast => 'Active jobs';

  @override
  String get broadcastHistory => 'History';

  @override
  String get swipeToHold => 'Swipe right to hold';

  @override
  String get statusAssigned => 'Assigned';

  @override
  String get statusToPickup => 'Heading to pickup';

  @override
  String get statusPicked => 'Picked up';

  @override
  String get statusDelivering => 'Delivering';

  @override
  String get broadcastSent => 'Looking for a nearby driver…';

  @override
  String get apiErrorPrepaid =>
      'Delivery orders must be paid by transfer first.';

  @override
  String get apiErrorPaymentRequired => 'Payment has not been confirmed.';

  @override
  String get cart => 'Cart';

  @override
  String get searchItems => 'Search items/services…';

  @override
  String get catalogAll => 'All';

  @override
  String get catalogActive => 'Active';

  @override
  String get catalogOutOfStock => 'Out of stock';

  @override
  String get catalogSort => 'Sort';

  @override
  String get catalogSortNewest => 'Newest';

  @override
  String get catalogSortCheapest => 'Lowest price';

  @override
  String get catalogSortName => 'Name (A–Z)';

  @override
  String get catalogDuplicate => 'Duplicate';

  @override
  String get catalogExportCsv => 'Export CSV';

  @override
  String get catalogImportCsv => 'Import CSV';

  @override
  String get catalogExported => 'Catalog CSV ready to share.';

  @override
  String catalogImportDone(int count) {
    return '$count items imported.';
  }

  @override
  String get catalogImportError => 'Could not read the CSV file.';

  @override
  String catalogItemCount(int count) {
    return '$count items';
  }

  @override
  String catalogLowStock(int count) {
    return '$count left';
  }

  @override
  String get catalogEmptyHint =>
      'Add your first product or service so customers can order.';

  @override
  String get catalogNoMatch => 'No items match this filter.';

  @override
  String get catalogClearFilter => 'Clear filters';

  @override
  String get catalogSectionInfo => 'Basic information';

  @override
  String get catalogSectionPricing => 'Price & stock';

  @override
  String get catalogSectionMedia => 'Photo';

  @override
  String get catalogPreview => 'Customer preview';

  @override
  String get catalogPreviewName => 'Item name';

  @override
  String get catalogSaveAndAdd => 'Save & add another';

  @override
  String get catalogDiscardTitle => 'Discard changes?';

  @override
  String get catalogDiscardBody => 'Your changes to this item will be lost.';

  @override
  String get catalogDiscardConfirm => 'Discard';

  @override
  String get catalogNameRequired => 'Enter a name.';

  @override
  String get catalogPriceRequired => 'Enter a valid price.';

  @override
  String get catalogDiscountShort => 'Discount (optional)';

  @override
  String get catalogPriceInvalid => 'Invalid price.';

  @override
  String get catalogDiscountTooHighShort => 'Discount ≥ price.';

  @override
  String get catalogCategory => 'Category';

  @override
  String get catalogCategoryHint => 'e.g. Food, Drinks';

  @override
  String get catalogSku => 'SKU / code';

  @override
  String get catalogWeight => 'Weight (g)';

  @override
  String get catalogPreviewAction => 'Preview catalog';

  @override
  String get availability => 'Availability';

  @override
  String get availabilityHint => 'Leave empty for every day and all day.';

  @override
  String get everyDay => 'Every day';

  @override
  String get allDay => 'All day';

  @override
  String get openTime => 'Open';

  @override
  String get closeTime => 'Close';

  @override
  String get unavailableNow => 'Closed now';

  @override
  String get openNow => 'Open now';

  @override
  String get optionsTitle => 'Variants / options';

  @override
  String get optionName => 'Option name';

  @override
  String get optionExtra => 'Extra price';

  @override
  String get addOption => 'Add option';

  @override
  String get removeOption => 'Remove option';

  @override
  String get optionLabel => 'Option';

  @override
  String get optionExtraShort => 'Extra';

  @override
  String get timezone => 'Time zone';

  @override
  String get timezoneHint => 'Used for item availability hours.';

  @override
  String get optionGroup => 'Group (e.g. Size)';

  @override
  String get undo => 'Undo';

  @override
  String get catalogAllCategories => 'All categories';

  @override
  String catalogSummary(int items, int active, int closed) {
    return '$items items · $active active · $closed closed';
  }

  @override
  String soldCount(int count) {
    return 'Sold $count';
  }

  @override
  String get postPreview => 'Preview';

  @override
  String get postAudiencePublic => 'Public';

  @override
  String get postAudienceNearby => 'Nearby (2 km)';

  @override
  String get postAudienceContacts => 'Contacts only';

  @override
  String get postAudiencePublicHint =>
      'Anyone using the app can see this post.';

  @override
  String get postAudienceNearbyHint => 'Contacts and accounts within 2 km.';

  @override
  String get postAudienceContactsHint => 'Only your saved contacts.';

  @override
  String get postCover => 'Cover';

  @override
  String get postDiscardTitle => 'Discard post?';

  @override
  String get postDiscardBody => 'Your draft will be lost.';

  @override
  String get postNow => 'Now';

  @override
  String get postAudience => 'Audience';
}
