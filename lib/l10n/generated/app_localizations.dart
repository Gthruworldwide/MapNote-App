import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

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
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'MapNote'**
  String get appTitle;

  /// No description provided for @betaBadge.
  ///
  /// In en, this message translates to:
  /// **'BETA'**
  String get betaBadge;

  /// No description provided for @placesTitle.
  ///
  /// In en, this message translates to:
  /// **'My Places'**
  String get placesTitle;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name or notes'**
  String get searchHint;

  /// No description provided for @addPlace.
  ///
  /// In en, this message translates to:
  /// **'Save current location'**
  String get addPlace;

  /// No description provided for @addPlaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Save Location'**
  String get addPlaceTitle;

  /// No description provided for @editPlaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Location'**
  String get editPlaceTitle;

  /// No description provided for @fieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get fieldName;

  /// No description provided for @fieldNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. John\'s House'**
  String get fieldNameHint;

  /// No description provided for @fieldNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get fieldNotes;

  /// No description provided for @fieldNotesHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Gate 3, second floor'**
  String get fieldNotesHint;

  /// No description provided for @locationCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Coordinates'**
  String get locationCoordinates;

  /// No description provided for @latitude.
  ///
  /// In en, this message translates to:
  /// **'Latitude'**
  String get latitude;

  /// No description provided for @longitude.
  ///
  /// In en, this message translates to:
  /// **'Longitude'**
  String get longitude;

  /// No description provided for @currentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get currentLocation;

  /// No description provided for @fetchingLocation.
  ///
  /// In en, this message translates to:
  /// **'Getting your location…'**
  String get fetchingLocation;

  /// No description provided for @nameRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a name'**
  String get nameRequired;

  /// No description provided for @pasteFromClipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste location from clipboard'**
  String get pasteFromClipboard;

  /// No description provided for @clipboardNoLocation.
  ///
  /// In en, this message translates to:
  /// **'No coordinates found in the clipboard'**
  String get clipboardNoLocation;

  /// No description provided for @clipboardPasted.
  ///
  /// In en, this message translates to:
  /// **'Location pasted from clipboard'**
  String get clipboardPasted;

  /// No description provided for @locationModeCurrentGps.
  ///
  /// In en, this message translates to:
  /// **'Current GPS location'**
  String get locationModeCurrentGps;

  /// No description provided for @locationModeManual.
  ///
  /// In en, this message translates to:
  /// **'Custom coordinates'**
  String get locationModeManual;

  /// No description provided for @customCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Custom coordinates'**
  String get customCoordinates;

  /// No description provided for @coordinateRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter a value'**
  String get coordinateRequired;

  /// No description provided for @coordinateInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid number'**
  String get coordinateInvalid;

  /// No description provided for @latitudeRange.
  ///
  /// In en, this message translates to:
  /// **'Latitude must be between -90 and 90'**
  String get latitudeRange;

  /// No description provided for @longitudeRange.
  ///
  /// In en, this message translates to:
  /// **'Longitude must be between -180 and 180'**
  String get longitudeRange;

  /// No description provided for @plusCode.
  ///
  /// In en, this message translates to:
  /// **'Plus Code'**
  String get plusCode;

  /// No description provided for @plusCodeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 8FVC9G8F+6W'**
  String get plusCodeHint;

  /// No description provided for @shareNoLocation.
  ///
  /// In en, this message translates to:
  /// **'No location found in the shared text'**
  String get shareNoLocation;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @navigate.
  ///
  /// In en, this message translates to:
  /// **'Navigate'**
  String get navigate;

  /// No description provided for @openInGoogleMaps.
  ///
  /// In en, this message translates to:
  /// **'Open in Google Maps'**
  String get openInGoogleMaps;

  /// No description provided for @openInWaze.
  ///
  /// In en, this message translates to:
  /// **'Open in Waze'**
  String get openInWaze;

  /// No description provided for @copyCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Copy coordinates'**
  String get copyCoordinates;

  /// No description provided for @coordinatesCopied.
  ///
  /// In en, this message translates to:
  /// **'Coordinates copied to clipboard'**
  String get coordinatesCopied;

  /// No description provided for @placeSaved.
  ///
  /// In en, this message translates to:
  /// **'Location saved'**
  String get placeSaved;

  /// No description provided for @placeDeleted.
  ///
  /// In en, this message translates to:
  /// **'Location deleted'**
  String get placeDeleted;

  /// No description provided for @placeDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Place details'**
  String get placeDetailsTitle;

  /// No description provided for @deletePlaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete place?'**
  String get deletePlaceTitle;

  /// No description provided for @deletePlaceMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be removed from this device and from your next backup.'**
  String deletePlaceMessage(String name);

  /// No description provided for @createdAt.
  ///
  /// In en, this message translates to:
  /// **'Saved {date}'**
  String createdAt(String date);

  /// No description provided for @emptyPlacesTitle.
  ///
  /// In en, this message translates to:
  /// **'No saved places yet'**
  String get emptyPlacesTitle;

  /// No description provided for @emptyPlacesMessage.
  ///
  /// In en, this message translates to:
  /// **'Tap + in the top bar to save your current location.'**
  String get emptyPlacesMessage;

  /// No description provided for @noSearchResults.
  ///
  /// In en, this message translates to:
  /// **'No places match your search.'**
  String get noSearchResults;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @sectionLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get sectionLanguage;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageArabic.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get languageArabic;

  /// No description provided for @selectLanguage.
  ///
  /// In en, this message translates to:
  /// **'Select language'**
  String get selectLanguage;

  /// No description provided for @preferredNavApp.
  ///
  /// In en, this message translates to:
  /// **'Preferred navigation app'**
  String get preferredNavApp;

  /// No description provided for @preferredNavAppSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Which app opens when you tap Navigate'**
  String get preferredNavAppSubtitle;

  /// No description provided for @navAppSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get navAppSystem;

  /// No description provided for @navAppGoogleMaps.
  ///
  /// In en, this message translates to:
  /// **'Google Maps'**
  String get navAppGoogleMaps;

  /// No description provided for @navAppWaze.
  ///
  /// In en, this message translates to:
  /// **'Waze'**
  String get navAppWaze;

  /// No description provided for @sectionLocationServices.
  ///
  /// In en, this message translates to:
  /// **'Location services'**
  String get sectionLocationServices;

  /// No description provided for @sectionPreferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get sectionPreferences;

  /// No description provided for @settingsAccountSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in, sync places, and manage cloud backup'**
  String get settingsAccountSubtitle;

  /// No description provided for @settingsLocationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Location permission, tracking, and Smart AutoMotion'**
  String get settingsLocationSubtitle;

  /// No description provided for @settingsPreferencesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Smart Insights, Cloud AI suggestions, and app behavior'**
  String get settingsPreferencesSubtitle;

  /// No description provided for @fontScale.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontScale;

  /// No description provided for @fontScaleSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get fontScaleSmall;

  /// No description provided for @fontScaleStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get fontScaleStandard;

  /// No description provided for @fontScaleLarge.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get fontScaleLarge;

  /// No description provided for @fontScaleExtraLarge.
  ///
  /// In en, this message translates to:
  /// **'Extra large'**
  String get fontScaleExtraLarge;

  /// No description provided for @hapticFeedback.
  ///
  /// In en, this message translates to:
  /// **'Haptic feedback'**
  String get hapticFeedback;

  /// No description provided for @uiDensityCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact UI density'**
  String get uiDensityCompact;

  /// No description provided for @sectionAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get sectionAccount;

  /// No description provided for @sectionSecurityVault.
  ///
  /// In en, this message translates to:
  /// **'Security Vault'**
  String get sectionSecurityVault;

  /// No description provided for @signInWithGoogle.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google'**
  String get signInWithGoogle;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {email}'**
  String signedInAs(String email);

  /// No description provided for @notSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Not signed in'**
  String get notSignedIn;

  /// No description provided for @syncSignInRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in with Google to sync'**
  String get syncSignInRequired;

  /// No description provided for @sectionSync.
  ///
  /// In en, this message translates to:
  /// **'Sync & backup'**
  String get sectionSync;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncInProgress.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncInProgress;

  /// No description provided for @syncComplete.
  ///
  /// In en, this message translates to:
  /// **'Sync complete'**
  String get syncComplete;

  /// No description provided for @syncSkipped.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync'**
  String get syncSkipped;

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed: {error}'**
  String syncFailed(String error);

  /// No description provided for @signInFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed: {error}'**
  String signInFailed(String error);

  /// No description provided for @lastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synced: {date}'**
  String lastSynced(String date);

  /// No description provided for @neverSynced.
  ///
  /// In en, this message translates to:
  /// **'Never synced'**
  String get neverSynced;

  /// No description provided for @localOverridesCloud.
  ///
  /// In en, this message translates to:
  /// **'Local and cloud changes are merged place by place; conflicting edits wait for your decision.'**
  String get localOverridesCloud;

  /// No description provided for @syncStatusIdle.
  ///
  /// In en, this message translates to:
  /// **'Ready to sync'**
  String get syncStatusIdle;

  /// No description provided for @syncStatusSuccess.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get syncStatusSuccess;

  /// No description provided for @syncStatusError.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get syncStatusError;

  /// No description provided for @syncStatusConflict.
  ///
  /// In en, this message translates to:
  /// **'Conflicts need your decision'**
  String get syncStatusConflict;

  /// No description provided for @syncBackupCorrupted.
  ///
  /// In en, this message translates to:
  /// **'The cloud backup file is corrupted or outdated.'**
  String get syncBackupCorrupted;

  /// No description provided for @syncBackupInvalid.
  ///
  /// In en, this message translates to:
  /// **'The cloud backup could not be read. You can replace it with a fresh backup from this device.'**
  String get syncBackupInvalid;

  /// No description provided for @syncReplaceCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Replace backup'**
  String get syncReplaceCloudBackup;

  /// No description provided for @syncReplaceCloudBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace cloud backup?'**
  String get syncReplaceCloudBackupTitle;

  /// No description provided for @syncReplaceCloudBackupMessage.
  ///
  /// In en, this message translates to:
  /// **'This will upload the places from this device and replace the corrupted or outdated Google Drive backup. Local data on this device will not be deleted.'**
  String get syncReplaceCloudBackupMessage;

  /// No description provided for @syncCloudBackupReplaced.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup replaced with local data'**
  String get syncCloudBackupReplaced;

  /// No description provided for @syncConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Resolve sync conflicts'**
  String get syncConflictTitle;

  /// No description provided for @syncConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'These places changed on both this device and Google Drive. Choose what to keep for each one.'**
  String get syncConflictMessage;

  /// No description provided for @syncConflictKeepLocal.
  ///
  /// In en, this message translates to:
  /// **'Keep local'**
  String get syncConflictKeepLocal;

  /// No description provided for @syncConflictUseCloud.
  ///
  /// In en, this message translates to:
  /// **'Use cloud'**
  String get syncConflictUseCloud;

  /// No description provided for @syncConflictMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get syncConflictMerge;

  /// No description provided for @syncConflictResolved.
  ///
  /// In en, this message translates to:
  /// **'Conflict resolved'**
  String get syncConflictResolved;

  /// No description provided for @syncConflictPlaceLabel.
  ///
  /// In en, this message translates to:
  /// **'Local: {local} / Cloud: {cloud}'**
  String syncConflictPlaceLabel(String local, String cloud);

  /// No description provided for @restoreFromDrive.
  ///
  /// In en, this message translates to:
  /// **'Restore from Google Drive'**
  String get restoreFromDrive;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore from Google Drive?'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This merges the Google Drive backup with the places on this device. Conflicting edits will ask for your decision.'**
  String get restoreConfirmMessage;

  /// No description provided for @restoreComplete.
  ///
  /// In en, this message translates to:
  /// **'Restore complete'**
  String get restoreComplete;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Restore failed: {error}'**
  String restoreFailed(String error);

  /// No description provided for @recoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Recovery file (.mapnote)'**
  String get recoveryTitle;

  /// No description provided for @recoverySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Export or import a checksum-verified backup of your places.'**
  String get recoverySubtitle;

  /// No description provided for @recoveryExport.
  ///
  /// In en, this message translates to:
  /// **'Export backup'**
  String get recoveryExport;

  /// No description provided for @recoveryExportDone.
  ///
  /// In en, this message translates to:
  /// **'Backup copied to clipboard'**
  String get recoveryExportDone;

  /// No description provided for @recoveryImport.
  ///
  /// In en, this message translates to:
  /// **'Import backup'**
  String get recoveryImport;

  /// No description provided for @recoveryImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import .mapnote backup'**
  String get recoveryImportTitle;

  /// No description provided for @recoveryImportMessage.
  ///
  /// In en, this message translates to:
  /// **'Paste the .mapnote backup below. Records are merged with your existing places; nothing is silently overwritten.'**
  String get recoveryImportMessage;

  /// No description provided for @recoveryPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Paste .mapnote contents here'**
  String get recoveryPasteHint;

  /// No description provided for @recoveryImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'This backup is invalid or damaged.'**
  String get recoveryImportInvalid;

  /// No description provided for @recoveryImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} records'**
  String recoveryImported(int count);

  /// No description provided for @editionFeatureUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This feature is not available in this edition.'**
  String get editionFeatureUnavailable;

  /// No description provided for @welcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to MapNote'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Save your favourite places and track your trips'**
  String get welcomeSubtitle;

  /// No description provided for @welcomeEditionWork.
  ///
  /// In en, this message translates to:
  /// **'Work Edition'**
  String get welcomeEditionWork;

  /// No description provided for @welcomeEditionWorkSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Focus on saving and organizing places'**
  String get welcomeEditionWorkSubtitle;

  /// No description provided for @welcomeEditionAutoMotion.
  ///
  /// In en, this message translates to:
  /// **'AutoMotion Edition'**
  String get welcomeEditionAutoMotion;

  /// No description provided for @welcomeEditionAutoMotionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Track drives, runs and stops with AutoMotion'**
  String get welcomeEditionAutoMotionSubtitle;

  /// No description provided for @welcomeFeatureBumpDetection.
  ///
  /// In en, this message translates to:
  /// **'Automatic bump & pothole detection'**
  String get welcomeFeatureBumpDetection;

  /// No description provided for @welcomeFeatureVoiceRadar.
  ///
  /// In en, this message translates to:
  /// **'Smart voice radar alerts'**
  String get welcomeFeatureVoiceRadar;

  /// No description provided for @welcomeFeatureSecureSync.
  ///
  /// In en, this message translates to:
  /// **'Secure cloud sync'**
  String get welcomeFeatureSecureSync;

  /// No description provided for @welcomeFeatureSavePlaces.
  ///
  /// In en, this message translates to:
  /// **'Save and organise places in one tap'**
  String get welcomeFeatureSavePlaces;

  /// No description provided for @welcomeFeatureOfflineFirst.
  ///
  /// In en, this message translates to:
  /// **'Works offline-first'**
  String get welcomeFeatureOfflineFirst;

  /// No description provided for @welcomeExitApp.
  ///
  /// In en, this message translates to:
  /// **'Exit App'**
  String get welcomeExitApp;

  /// No description provided for @welcomeAuthOffline.
  ///
  /// In en, this message translates to:
  /// **'You\'re offline. Check your connection and try again.'**
  String get welcomeAuthOffline;

  /// No description provided for @welcomeAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Sign-in failed. Please try again.'**
  String get welcomeAuthFailed;

  /// No description provided for @welcomeGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get Started'**
  String get welcomeGetStarted;

  /// No description provided for @locationPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Location permission needed'**
  String get locationPermissionTitle;

  /// No description provided for @locationPermissionMessage.
  ///
  /// In en, this message translates to:
  /// **'MapNote needs access to your location to save places.'**
  String get locationPermissionMessage;

  /// No description provided for @locationServicesDisabled.
  ///
  /// In en, this message translates to:
  /// **'Please enable location services on your device.'**
  String get locationServicesDisabled;

  /// No description provided for @locationUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not determine your location. Please try again.'**
  String get locationUnavailable;

  /// No description provided for @openAppSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openAppSettings;

  /// No description provided for @locationStatusGps.
  ///
  /// In en, this message translates to:
  /// **'GPS'**
  String get locationStatusGps;

  /// No description provided for @locationStatusPermission.
  ///
  /// In en, this message translates to:
  /// **'Permission'**
  String get locationStatusPermission;

  /// No description provided for @locationGpsOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get locationGpsOn;

  /// No description provided for @locationGpsOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get locationGpsOff;

  /// No description provided for @locationPermissionGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get locationPermissionGranted;

  /// No description provided for @locationPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Denied'**
  String get locationPermissionDenied;

  /// No description provided for @locationPermissionDeniedForever.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get locationPermissionDeniedForever;

  /// No description provided for @locationPermissionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not requested'**
  String get locationPermissionUnknown;

  /// No description provided for @manageLocation.
  ///
  /// In en, this message translates to:
  /// **'Manage location'**
  String get manageLocation;

  /// No description provided for @dailyGpsSection.
  ///
  /// In en, this message translates to:
  /// **'Daily GPS tracking'**
  String get dailyGpsSection;

  /// No description provided for @dailyGpsToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable daily GPS tracking'**
  String get dailyGpsToggle;

  /// No description provided for @dailyGpsToggleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Records distance and max speed while the app is open'**
  String get dailyGpsToggleSubtitle;

  /// No description provided for @dailyGpsPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'Location access is needed for tracking. Turn on GPS and allow location access, then re-enable tracking.'**
  String get dailyGpsPermissionHint;

  /// No description provided for @dailyDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance today'**
  String get dailyDistance;

  /// No description provided for @dailyMaxSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max speed'**
  String get dailyMaxSpeed;

  /// No description provided for @dailyTrackingActive.
  ///
  /// In en, this message translates to:
  /// **'Tracking'**
  String get dailyTrackingActive;

  /// No description provided for @dailyTrackingPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get dailyTrackingPaused;

  /// No description provided for @dailyGpsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GPS unavailable — check location settings'**
  String get dailyGpsUnavailable;

  /// No description provided for @kmUnit.
  ///
  /// In en, this message translates to:
  /// **'km'**
  String get kmUnit;

  /// No description provided for @kmhUnit.
  ///
  /// In en, this message translates to:
  /// **'km/h'**
  String get kmhUnit;

  /// No description provided for @autoMotionSection.
  ///
  /// In en, this message translates to:
  /// **'AutoMotion'**
  String get autoMotionSection;

  /// No description provided for @autoMotionToggle.
  ///
  /// In en, this message translates to:
  /// **'Enable AutoMotion'**
  String get autoMotionToggle;

  /// No description provided for @autoMotionToggleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Automatically records distance and max speed while the app is open'**
  String get autoMotionToggleSubtitle;

  /// No description provided for @autoMotionPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'Location access is needed for AutoMotion. Turn on GPS and allow location access, then re-enable AutoMotion.'**
  String get autoMotionPermissionHint;

  /// No description provided for @autoMotionDistance.
  ///
  /// In en, this message translates to:
  /// **'Today\'s distance'**
  String get autoMotionDistance;

  /// No description provided for @autoMotionMaxSpeed.
  ///
  /// In en, this message translates to:
  /// **'Max speed today'**
  String get autoMotionMaxSpeed;

  /// No description provided for @autoMotionActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get autoMotionActive;

  /// No description provided for @autoMotionPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get autoMotionPaused;

  /// No description provided for @autoMotionDashboardTitle.
  ///
  /// In en, this message translates to:
  /// **'AutoMotion Dashboard'**
  String get autoMotionDashboardTitle;

  /// No description provided for @autoMotionDriverMode.
  ///
  /// In en, this message translates to:
  /// **'Driver mode'**
  String get autoMotionDriverMode;

  /// No description provided for @autoMotionCurrentSpeed.
  ///
  /// In en, this message translates to:
  /// **'Current speed'**
  String get autoMotionCurrentSpeed;

  /// No description provided for @autoMotionToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get autoMotionToday;

  /// No description provided for @autoMotionHistory.
  ///
  /// In en, this message translates to:
  /// **'Trip history'**
  String get autoMotionHistory;

  /// No description provided for @autoMotionHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No motion recorded yet'**
  String get autoMotionHistoryEmpty;

  /// No description provided for @autoMotionHistoryEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Days with recorded motion will appear here.'**
  String get autoMotionHistoryEmptyHint;

  /// No description provided for @autoMotionActivityBreakdown.
  ///
  /// In en, this message translates to:
  /// **'Activity breakdown'**
  String get autoMotionActivityBreakdown;

  /// No description provided for @autoMotionActivityBreakdownToday.
  ///
  /// In en, this message translates to:
  /// **'Today\'s activity'**
  String get autoMotionActivityBreakdownToday;

  /// No description provided for @autoMotionActivityBreakdownEmpty.
  ///
  /// In en, this message translates to:
  /// **'No mode data recorded yet.'**
  String get autoMotionActivityBreakdownEmpty;

  /// No description provided for @autoMotionModeWalk.
  ///
  /// In en, this message translates to:
  /// **'Walk'**
  String get autoMotionModeWalk;

  /// No description provided for @autoMotionModeRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get autoMotionModeRun;

  /// No description provided for @autoMotionModeVehicle.
  ///
  /// In en, this message translates to:
  /// **'Vehicle'**
  String get autoMotionModeVehicle;

  /// No description provided for @autoMotionAggregates.
  ///
  /// In en, this message translates to:
  /// **'Period aggregates'**
  String get autoMotionAggregates;

  /// No description provided for @autoMotionLast7Days.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get autoMotionLast7Days;

  /// No description provided for @autoMotionLast30Days.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get autoMotionLast30Days;

  /// No description provided for @autoMotionDaysRecorded.
  ///
  /// In en, this message translates to:
  /// **'{count} days recorded'**
  String autoMotionDaysRecorded(int count);

  /// Headline total for a period: raw recorded GPS distance, including any distance no travel mode could claim.
  ///
  /// In en, this message translates to:
  /// **'Total GPS distance: {distance}'**
  String autoMotionTotalGpsDistance(String distance);

  /// Distance in a period assigned to a measured walk, run or vehicle mode.
  ///
  /// In en, this message translates to:
  /// **'Attributed to modes: {distance}'**
  String autoMotionAttributedDistance(String distance);

  /// Raw GPS distance left after the measured mode breakdown; never silently dropped.
  ///
  /// In en, this message translates to:
  /// **'Unattributed GPS: {distance}'**
  String autoMotionUnattributedGps(String distance);

  /// No description provided for @autoMotionCustomRange.
  ///
  /// In en, this message translates to:
  /// **'Custom range'**
  String get autoMotionCustomRange;

  /// No description provided for @customDateRange.
  ///
  /// In en, this message translates to:
  /// **'Custom date range'**
  String get customDateRange;

  /// No description provided for @exportMotionData.
  ///
  /// In en, this message translates to:
  /// **'Export motion data'**
  String get exportMotionData;

  /// No description provided for @releaseChannel.
  ///
  /// In en, this message translates to:
  /// **'v1.0.7-beta'**
  String get releaseChannel;

  /// No description provided for @exportFormatCsv.
  ///
  /// In en, this message translates to:
  /// **'CSV'**
  String get exportFormatCsv;

  /// No description provided for @exportFormatJson.
  ///
  /// In en, this message translates to:
  /// **'JSON'**
  String get exportFormatJson;

  /// No description provided for @zeroCoordinatesNotice.
  ///
  /// In en, this message translates to:
  /// **'Export contains no location coordinates.'**
  String get zeroCoordinatesNotice;

  /// No description provided for @clearTileCache.
  ///
  /// In en, this message translates to:
  /// **'Clear tile cache'**
  String get clearTileCache;

  /// No description provided for @clearTileCacheSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Removes downloaded map tiles. Saved places are never affected.'**
  String get clearTileCacheSubtitle;

  /// No description provided for @tileCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Tile cache cleared'**
  String get tileCacheCleared;

  /// No description provided for @smartBatterySaver.
  ///
  /// In en, this message translates to:
  /// **'Smart battery saver'**
  String get smartBatterySaver;

  /// No description provided for @smartBatterySaverDesc.
  ///
  /// In en, this message translates to:
  /// **'Reduce GPS polling when stationary.'**
  String get smartBatterySaverDesc;

  /// No description provided for @stationaryModeActive.
  ///
  /// In en, this message translates to:
  /// **'Stationary mode active'**
  String get stationaryModeActive;

  /// No description provided for @autoMotionSelectRange.
  ///
  /// In en, this message translates to:
  /// **'Select date range'**
  String get autoMotionSelectRange;

  /// No description provided for @autoMotionExport.
  ///
  /// In en, this message translates to:
  /// **'Export data'**
  String get autoMotionExport;

  /// No description provided for @autoMotionExportCsv.
  ///
  /// In en, this message translates to:
  /// **'Export as CSV'**
  String get autoMotionExportCsv;

  /// No description provided for @autoMotionExportJson.
  ///
  /// In en, this message translates to:
  /// **'Export as JSON'**
  String get autoMotionExportJson;

  /// No description provided for @autoMotionExportCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy to clipboard'**
  String get autoMotionExportCopy;

  /// No description provided for @autoMotionExportCopied.
  ///
  /// In en, this message translates to:
  /// **'Report copied to clipboard'**
  String get autoMotionExportCopied;

  /// No description provided for @autoMotionExportEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recorded days in this range.'**
  String get autoMotionExportEmpty;

  /// No description provided for @autoMotionRangeLabel.
  ///
  /// In en, this message translates to:
  /// **'{from} – {to}'**
  String autoMotionRangeLabel(String from, String to);

  /// No description provided for @autoMotionQualityGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get autoMotionQualityGood;

  /// No description provided for @autoMotionQualityFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get autoMotionQualityFair;

  /// No description provided for @autoMotionQualityPoor.
  ///
  /// In en, this message translates to:
  /// **'Poor'**
  String get autoMotionQualityPoor;

  /// No description provided for @autoMotionViewDetails.
  ///
  /// In en, this message translates to:
  /// **'View details'**
  String get autoMotionViewDetails;

  /// No description provided for @autoMotionRoute.
  ///
  /// In en, this message translates to:
  /// **'Today\'s route'**
  String get autoMotionRoute;

  /// No description provided for @autoMotionRouteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No route recorded yet — turn on tracking and drive or walk to see it drawn here.'**
  String get autoMotionRouteEmpty;

  /// No description provided for @routeMapAttribution.
  ///
  /// In en, this message translates to:
  /// **'© OpenStreetMap contributors'**
  String get routeMapAttribution;

  /// No description provided for @routeMilestonesTitle.
  ///
  /// In en, this message translates to:
  /// **'Route milestones'**
  String get routeMilestonesTitle;

  /// No description provided for @routeMilestonesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No timed milestones on this route yet — timed stops appear here as the trip is recorded.'**
  String get routeMilestonesEmpty;

  /// No description provided for @milestoneTripStart.
  ///
  /// In en, this message translates to:
  /// **'Trip start'**
  String get milestoneTripStart;

  /// No description provided for @milestoneStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get milestoneStop;

  /// No description provided for @milestoneTripEnd.
  ///
  /// In en, this message translates to:
  /// **'Trip end'**
  String get milestoneTripEnd;

  /// No description provided for @autoMotionEvents.
  ///
  /// In en, this message translates to:
  /// **'Driving events'**
  String get autoMotionEvents;

  /// No description provided for @autoMotionEventsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No harsh maneuvers detected on this trip.'**
  String get autoMotionEventsEmpty;

  /// No description provided for @autoMotionEventsMore.
  ///
  /// In en, this message translates to:
  /// **'{count} more'**
  String autoMotionEventsMore(int count);

  /// No description provided for @harshAcceleration.
  ///
  /// In en, this message translates to:
  /// **'Harsh acceleration'**
  String get harshAcceleration;

  /// No description provided for @harshBraking.
  ///
  /// In en, this message translates to:
  /// **'Hard braking'**
  String get harshBraking;

  /// No description provided for @sharpTurn.
  ///
  /// In en, this message translates to:
  /// **'Sharp turn'**
  String get sharpTurn;

  /// No description provided for @smoothness.
  ///
  /// In en, this message translates to:
  /// **'Smoothness'**
  String get smoothness;

  /// No description provided for @speedBump.
  ///
  /// In en, this message translates to:
  /// **'Speed bump'**
  String get speedBump;

  /// No description provided for @pothole.
  ///
  /// In en, this message translates to:
  /// **'Pothole'**
  String get pothole;

  /// No description provided for @mps2Unit.
  ///
  /// In en, this message translates to:
  /// **'m/s²'**
  String get mps2Unit;

  /// No description provided for @autoMotionEventMarkers.
  ///
  /// In en, this message translates to:
  /// **'Event markers on route'**
  String get autoMotionEventMarkers;

  /// No description provided for @motionSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Trip driving score'**
  String get motionSummaryTitle;

  /// No description provided for @motionSummaryScore.
  ///
  /// In en, this message translates to:
  /// **'{score} / 100'**
  String motionSummaryScore(int score);

  /// No description provided for @motionSummaryEvents.
  ///
  /// In en, this message translates to:
  /// **'{count} events'**
  String motionSummaryEvents(int count);

  /// No description provided for @motionSummaryClean.
  ///
  /// In en, this message translates to:
  /// **'Clean trip — no harsh maneuvers.'**
  String get motionSummaryClean;

  /// No description provided for @motionSummaryExpand.
  ///
  /// In en, this message translates to:
  /// **'Show motion summary'**
  String get motionSummaryExpand;

  /// No description provided for @motionSummaryCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide motion summary'**
  String get motionSummaryCollapse;

  /// No description provided for @scoreExcellent.
  ///
  /// In en, this message translates to:
  /// **'Excellent'**
  String get scoreExcellent;

  /// No description provided for @scoreGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get scoreGood;

  /// No description provided for @scoreFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get scoreFair;

  /// No description provided for @scorePoor.
  ///
  /// In en, this message translates to:
  /// **'Poor'**
  String get scorePoor;

  /// Accessibility label for the eco-driving card, built from localized fragments rather than concatenated English.
  ///
  /// In en, this message translates to:
  /// **'{title}, score: {score} out of 100, {feedback}, {quality}'**
  String ecoScoreSemantics(
    String title,
    int score,
    String feedback,
    String quality,
  );

  /// No description provided for @ecoScoreOutOf100.
  ///
  /// In en, this message translates to:
  /// **'Eco-driving score: {score} out of 100'**
  String ecoScoreOutOf100(int score);

  /// No description provided for @effectiveGForceReading.
  ///
  /// In en, this message translates to:
  /// **'Effective G-Force: {value} G'**
  String effectiveGForceReading(String value);

  /// No description provided for @maxLateralGForceReading.
  ///
  /// In en, this message translates to:
  /// **'Max lateral G: {value} G'**
  String maxLateralGForceReading(String value);

  /// No description provided for @routeQualityGood.
  ///
  /// In en, this message translates to:
  /// **'GPS: Good'**
  String get routeQualityGood;

  /// No description provided for @routeQualityFair.
  ///
  /// In en, this message translates to:
  /// **'GPS: Fair'**
  String get routeQualityFair;

  /// No description provided for @routeQualityNeedsImprovement.
  ///
  /// In en, this message translates to:
  /// **'GPS: Needs improvement'**
  String get routeQualityNeedsImprovement;

  /// No description provided for @locationChipServiceOff.
  ///
  /// In en, this message translates to:
  /// **'Location off — tap to enable'**
  String get locationChipServiceOff;

  /// No description provided for @locationChipPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Location permission needed — tap to allow'**
  String get locationChipPermissionDenied;

  /// No description provided for @locationChipDeniedForever.
  ///
  /// In en, this message translates to:
  /// **'Location blocked — tap to open settings'**
  String get locationChipDeniedForever;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @version.
  ///
  /// In en, this message translates to:
  /// **'v1.0.7-beta'**
  String get version;

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'MapNote saves your favourite places offline and syncs them to your private Google Drive. Navigation opens in the maps app you already use. Channel: beta.'**
  String get aboutDescription;

  /// No description provided for @addLocation.
  ///
  /// In en, this message translates to:
  /// **'Add location'**
  String get addLocation;

  /// No description provided for @addCurrentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current Location'**
  String get addCurrentLocation;

  /// No description provided for @addCurrentLocationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use your device\'s GPS position'**
  String get addCurrentLocationSubtitle;

  /// No description provided for @aiSmartPaste.
  ///
  /// In en, this message translates to:
  /// **'AI Smart Paste'**
  String get aiSmartPaste;

  /// No description provided for @aiSmartPasteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Paste a Google Maps link or coordinates'**
  String get aiSmartPasteSubtitle;

  /// No description provided for @enterCoordinates.
  ///
  /// In en, this message translates to:
  /// **'Enter Coordinates'**
  String get enterCoordinates;

  /// No description provided for @enterCoordinatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Type latitude and longitude manually'**
  String get enterCoordinatesSubtitle;

  /// No description provided for @pinnedLabel.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get pinnedLabel;

  /// No description provided for @lockedLabel.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get lockedLabel;

  /// No description provided for @pinToTop.
  ///
  /// In en, this message translates to:
  /// **'Pin to top'**
  String get pinToTop;

  /// No description provided for @unpinFromTop.
  ///
  /// In en, this message translates to:
  /// **'Unpin from top'**
  String get unpinFromTop;

  /// No description provided for @pinnedToTop.
  ///
  /// In en, this message translates to:
  /// **'Pinned to top'**
  String get pinnedToTop;

  /// No description provided for @unpinnedFromTop.
  ///
  /// In en, this message translates to:
  /// **'Removed from top'**
  String get unpinnedFromTop;

  /// No description provided for @shareQr.
  ///
  /// In en, this message translates to:
  /// **'Share QR code'**
  String get shareQr;

  /// No description provided for @addToHomeScreen.
  ///
  /// In en, this message translates to:
  /// **'Add shortcut to home screen'**
  String get addToHomeScreen;

  /// No description provided for @lockLocation.
  ///
  /// In en, this message translates to:
  /// **'Lock location'**
  String get lockLocation;

  /// No description provided for @unlockLocation.
  ///
  /// In en, this message translates to:
  /// **'Unlock location'**
  String get unlockLocation;

  /// No description provided for @locationLocked.
  ///
  /// In en, this message translates to:
  /// **'Location locked'**
  String get locationLocked;

  /// No description provided for @locationUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Location unlocked'**
  String get locationUnlocked;

  /// No description provided for @hideLocation.
  ///
  /// In en, this message translates to:
  /// **'Hide location'**
  String get hideLocation;

  /// No description provided for @unhideLocation.
  ///
  /// In en, this message translates to:
  /// **'Unhide location'**
  String get unhideLocation;

  /// No description provided for @locationHidden.
  ///
  /// In en, this message translates to:
  /// **'Location hidden'**
  String get locationHidden;

  /// No description provided for @locationUnhidden.
  ///
  /// In en, this message translates to:
  /// **'Location unhidden'**
  String get locationUnhidden;

  /// No description provided for @unlockToContinue.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to continue'**
  String get unlockToContinue;

  /// No description provided for @unlockToNavigate.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to navigate'**
  String get unlockToNavigate;

  /// No description provided for @unlockToEdit.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to edit'**
  String get unlockToEdit;

  /// No description provided for @unlockToUnlock.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to unlock'**
  String get unlockToUnlock;

  /// No description provided for @unlockToShareQr.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to share'**
  String get unlockToShareQr;

  /// No description provided for @unlockToOpenVault.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to open the Hidden Vault'**
  String get unlockToOpenVault;

  /// No description provided for @verifyToChangeVaultPin.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to change the vault PIN'**
  String get verifyToChangeVaultPin;

  /// No description provided for @authenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get authenticationFailed;

  /// No description provided for @biometricsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Biometric authentication isn\'t available on this device'**
  String get biometricsUnavailable;

  /// No description provided for @noDeviceSecurityWarning.
  ///
  /// In en, this message translates to:
  /// **'No lock screen or biometrics on this device, so verification was skipped.'**
  String get noDeviceSecurityWarning;

  /// No description provided for @sectionPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy & security'**
  String get sectionPrivacy;

  /// No description provided for @sectionPrivacyData.
  ///
  /// In en, this message translates to:
  /// **'Privacy & Data'**
  String get sectionPrivacyData;

  /// No description provided for @sectionPrivacyDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Review and manage your data'**
  String get sectionPrivacyDataSubtitle;

  /// No description provided for @sectionAppLock.
  ///
  /// In en, this message translates to:
  /// **'App Lock'**
  String get sectionAppLock;

  /// No description provided for @sessionTimeoutMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 minute} other{{minutes} minutes}}'**
  String sessionTimeoutMinutes(int minutes);

  /// No description provided for @exportMotionDataSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Export your motion data and trip history'**
  String get exportMotionDataSubtitle;

  /// No description provided for @exportStarted.
  ///
  /// In en, this message translates to:
  /// **'Export started ({format})'**
  String exportStarted(String format);

  /// No description provided for @deleteLocalData.
  ///
  /// In en, this message translates to:
  /// **'Delete local data'**
  String get deleteLocalData;

  /// No description provided for @deleteLocalDataConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This will remove all places and motion history from this device. Places in the encrypted vault will be preserved.'**
  String get deleteLocalDataConfirmation;

  /// No description provided for @deleteLocalDataSuccess.
  ///
  /// In en, this message translates to:
  /// **'Local data deleted'**
  String get deleteLocalDataSuccess;

  /// No description provided for @deleteCloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Delete cloud backup'**
  String get deleteCloudBackup;

  /// No description provided for @deleteCloudBackupConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This will remove your Google Drive backup. Local places will remain on this device.'**
  String get deleteCloudBackupConfirmation;

  /// No description provided for @deleteCloudBackupPending.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup deletion pending'**
  String get deleteCloudBackupPending;

  /// No description provided for @disconnectGoogle.
  ///
  /// In en, this message translates to:
  /// **'Disconnect Google'**
  String get disconnectGoogle;

  /// No description provided for @disconnectGoogleConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Google account (does not delete local places)'**
  String get disconnectGoogleConfirmation;

  /// No description provided for @disconnectGoogleSuccess.
  ///
  /// In en, this message translates to:
  /// **'Google account disconnected'**
  String get disconnectGoogleSuccess;

  /// No description provided for @globalDataReset.
  ///
  /// In en, this message translates to:
  /// **'Global Data Reset'**
  String get globalDataReset;

  /// No description provided for @globalDataResetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete all local data, cloud backups, and synced account data, then sign out.'**
  String get globalDataResetSubtitle;

  /// No description provided for @globalDataResetConfirmation.
  ///
  /// In en, this message translates to:
  /// **'This will permanently delete all MapNote data from this device, Google Drive backups, and your synced Supabase account data. This cannot be undone.'**
  String get globalDataResetConfirmation;

  /// No description provided for @globalDataResetConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Delete everything'**
  String get globalDataResetConfirmButton;

  /// No description provided for @globalDataResetDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting all data...'**
  String get globalDataResetDeleting;

  /// No description provided for @globalDataResetSuccess.
  ///
  /// In en, this message translates to:
  /// **'All data was deleted. You can start fresh.'**
  String get globalDataResetSuccess;

  /// No description provided for @globalDataResetFailure.
  ///
  /// In en, this message translates to:
  /// **'Global reset failed: {error}'**
  String globalDataResetFailure(String error);

  /// No description provided for @globalDataResetSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Data to be permanently deleted'**
  String get globalDataResetSummaryTitle;

  /// No description provided for @globalDataResetSummaryPlaces.
  ///
  /// In en, this message translates to:
  /// **'Saved places: {count}'**
  String globalDataResetSummaryPlaces(int count);

  /// No description provided for @globalDataResetSummaryQuickNotes.
  ///
  /// In en, this message translates to:
  /// **'Quick notes: {count}'**
  String globalDataResetSummaryQuickNotes(int count);

  /// No description provided for @globalDataResetSummaryLocalHive.
  ///
  /// In en, this message translates to:
  /// **'Local Hive records: {count}'**
  String globalDataResetSummaryLocalHive(int count);

  /// No description provided for @globalDataResetSummaryDrive.
  ///
  /// In en, this message translates to:
  /// **'Google Drive backups: {value}'**
  String globalDataResetSummaryDrive(String value);

  /// No description provided for @globalDataResetSummarySupabase.
  ///
  /// In en, this message translates to:
  /// **'Supabase cloud records: {value}'**
  String globalDataResetSummarySupabase(String value);

  /// No description provided for @globalDataResetExportFirst.
  ///
  /// In en, this message translates to:
  /// **'Export JSON backup first'**
  String get globalDataResetExportFirst;

  /// No description provided for @globalDataResetExportDone.
  ///
  /// In en, this message translates to:
  /// **'Backup JSON exported.'**
  String get globalDataResetExportDone;

  /// No description provided for @globalDataResetTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type {word} to confirm'**
  String globalDataResetTypeToConfirm(String word);

  /// No description provided for @globalDataResetTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Type confirmation word'**
  String get globalDataResetTypeHint;

  /// No description provided for @globalDataResetConfirmWord.
  ///
  /// In en, this message translates to:
  /// **'DELETE'**
  String get globalDataResetConfirmWord;

  /// No description provided for @globalDataResetCountdown.
  ///
  /// In en, this message translates to:
  /// **'Wait {seconds}s'**
  String globalDataResetCountdown(int seconds);

  /// No description provided for @globalDataResetFinalButton.
  ///
  /// In en, this message translates to:
  /// **'Confirm Permanent Wipe'**
  String get globalDataResetFinalButton;

  /// No description provided for @diagnostics.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics'**
  String get diagnostics;

  /// No description provided for @diagnosticsReport.
  ///
  /// In en, this message translates to:
  /// **'Copyable report with scrubbed PII'**
  String get diagnosticsReport;

  /// No description provided for @hiddenVault.
  ///
  /// In en, this message translates to:
  /// **'Hidden Vault'**
  String get hiddenVault;

  /// No description provided for @hiddenVaultSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No hidden locations} =1{1 hidden location} other{{count} hidden locations}}'**
  String hiddenVaultSubtitle(int count);

  /// No description provided for @hiddenVaultEmpty.
  ///
  /// In en, this message translates to:
  /// **'No hidden locations'**
  String get hiddenVaultEmpty;

  /// No description provided for @hiddenVaultEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Locations you hide will appear here, protected by your device lock.'**
  String get hiddenVaultEmptyMessage;

  /// No description provided for @vaultProtectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Vault protection'**
  String get vaultProtectionTitle;

  /// No description provided for @vaultProtectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'How long the Hidden Vault stays unlocked, and whether it locks when the screen does.'**
  String get vaultProtectionSubtitle;

  /// No description provided for @sessionTimeoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-lock after inactivity'**
  String get sessionTimeoutTitle;

  /// No description provided for @sessionTimeoutSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The vault re-locks after this long without use.'**
  String get sessionTimeoutSubtitle;

  /// No description provided for @lockOnDeviceLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Lock when the device locks'**
  String get lockOnDeviceLockTitle;

  /// No description provided for @lockOnDeviceLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ends the vault session as soon as the screen locks, with no grace period.'**
  String get lockOnDeviceLockSubtitle;

  /// No description provided for @vaultDimmingNotice.
  ///
  /// In en, this message translates to:
  /// **'For your privacy, the screen dims while the device is resting unattended.'**
  String get vaultDimmingNotice;

  /// No description provided for @sessionTimeoutUpdated.
  ///
  /// In en, this message translates to:
  /// **'Auto-lock timeout updated'**
  String get sessionTimeoutUpdated;

  /// No description provided for @lockOnDeviceLockUpdated.
  ///
  /// In en, this message translates to:
  /// **'Device-lock protection updated'**
  String get lockOnDeviceLockUpdated;

  /// No description provided for @qrCodeTitle.
  ///
  /// In en, this message translates to:
  /// **'Share via QR code'**
  String get qrCodeTitle;

  /// No description provided for @qrCodeHint.
  ///
  /// In en, this message translates to:
  /// **'Scan to open this location in a maps app'**
  String get qrCodeHint;

  /// No description provided for @copyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get copyLink;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied to clipboard'**
  String get linkCopied;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @shortcutRequested.
  ///
  /// In en, this message translates to:
  /// **'Follow the on-screen prompt to add the shortcut'**
  String get shortcutRequested;

  /// No description provided for @shortcutUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Home screen shortcuts aren\'t supported on this device'**
  String get shortcutUnsupported;

  /// No description provided for @shortcutUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t add the shortcut'**
  String get shortcutUnavailable;

  /// No description provided for @sectionSmartInsights.
  ///
  /// In en, this message translates to:
  /// **'Smart insights'**
  String get sectionSmartInsights;

  /// No description provided for @smartInsightsTitle.
  ///
  /// In en, this message translates to:
  /// **'Smart Insights'**
  String get smartInsightsTitle;

  /// No description provided for @smartInsightsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh alerts'**
  String get smartInsightsRefresh;

  /// No description provided for @smartInsightsDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get smartInsightsDismiss;

  /// No description provided for @smartInsightsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Everything looks good — no alerts right now.'**
  String get smartInsightsEmpty;

  /// No description provided for @smartInsightsEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Smart Insights only appears when something needs attention.'**
  String get smartInsightsEmptyHint;

  /// No description provided for @smartInsightsEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable Smart Insights'**
  String get smartInsightsEnable;

  /// No description provided for @smartInsightsEnableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Show actionable status alerts on the Home screen'**
  String get smartInsightsEnableSubtitle;

  /// No description provided for @smartInsightsCloudAi.
  ///
  /// In en, this message translates to:
  /// **'Cloud AI suggestions'**
  String get smartInsightsCloudAi;

  /// No description provided for @smartInsightsCloudAiSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Let Google Gemini add optional tips. Only anonymous counts are sent — never your places, notes or coordinates.'**
  String get smartInsightsCloudAiSubtitle;

  /// No description provided for @geocodingCloudUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Cloud address service unavailable, using local lookup'**
  String get geocodingCloudUnavailable;

  /// No description provided for @geocodingNotFound.
  ///
  /// In en, this message translates to:
  /// **'No address found for this location'**
  String get geocodingNotFound;

  /// No description provided for @cloudGeocodingTitle.
  ///
  /// In en, this message translates to:
  /// **'Enhanced Address Lookup (Geoapify)'**
  String get cloudGeocodingTitle;

  /// No description provided for @cloudGeocodingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use cloud geocoding for richer place names when online'**
  String get cloudGeocodingSubtitle;

  /// No description provided for @weather_unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get weather_unknown;

  /// No description provided for @weather_title.
  ///
  /// In en, this message translates to:
  /// **'Weather'**
  String get weather_title;

  /// No description provided for @weather_loading.
  ///
  /// In en, this message translates to:
  /// **'Loading weather...'**
  String get weather_loading;

  /// No description provided for @weather_unavailable.
  ///
  /// In en, this message translates to:
  /// **'Weather unavailable'**
  String get weather_unavailable;

  /// No description provided for @weather_active_alert.
  ///
  /// In en, this message translates to:
  /// **'Active alert: {category}'**
  String weather_active_alert(Object category);

  /// No description provided for @insightNotSignedInTitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud backup is off'**
  String get insightNotSignedInTitle;

  /// No description provided for @insightNotSignedInBody.
  ///
  /// In en, this message translates to:
  /// **'You\'re not signed in. Sign in with Google to back up your saved places.'**
  String get insightNotSignedInBody;

  /// No description provided for @insightTrackingPausedTitle.
  ///
  /// In en, this message translates to:
  /// **'Location tracking is paused'**
  String get insightTrackingPausedTitle;

  /// No description provided for @insightTrackingPausedBody.
  ///
  /// In en, this message translates to:
  /// **'AutoMotion and GPS tracking are off. Turn them on to record distance and routes.'**
  String get insightTrackingPausedBody;

  /// No description provided for @insightWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Save your first place'**
  String get insightWelcomeTitle;

  /// No description provided for @insightWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Tap the + button to save where you are right now.'**
  String get insightWelcomeBody;

  /// No description provided for @insightNearbyDuplicatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Group nearby places'**
  String get insightNearbyDuplicatesTitle;

  /// No description provided for @insightNearbyDuplicatesBody.
  ///
  /// In en, this message translates to:
  /// **'{count} saved places are clustered within a few metres of each other. Consider grouping or renaming them.'**
  String insightNearbyDuplicatesBody(int count);

  /// No description provided for @insightUnorganizedTitle.
  ///
  /// In en, this message translates to:
  /// **'Add details to your places'**
  String get insightUnorganizedTitle;

  /// No description provided for @insightUnorganizedBody.
  ///
  /// In en, this message translates to:
  /// **'{count} places have no notes. Add a note so you can recognise them later.'**
  String insightUnorganizedBody(int count);

  /// No description provided for @insightSyncIssuesTitle.
  ///
  /// In en, this message translates to:
  /// **'A sync didn\'t finish'**
  String get insightSyncIssuesTitle;

  /// No description provided for @insightSyncIssuesBody.
  ///
  /// In en, this message translates to:
  /// **'{count} recent syncs didn\'t complete. Check your connection and try again.'**
  String insightSyncIssuesBody(int count);

  /// No description provided for @insightNetworkWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Possible weak network'**
  String get insightNetworkWarningTitle;

  /// No description provided for @insightNetworkWarningBody.
  ///
  /// In en, this message translates to:
  /// **'Sync has failed several times recently. Wait for a stable connection before the next backup.'**
  String get insightNetworkWarningBody;

  /// No description provided for @insightParseIssuesTitle.
  ///
  /// In en, this message translates to:
  /// **'Some locations couldn\'t be read'**
  String get insightParseIssuesTitle;

  /// No description provided for @insightParseIssuesBody.
  ///
  /// In en, this message translates to:
  /// **'{count} pasted locations couldn\'t be parsed. Try pasting the full Google Maps link.'**
  String insightParseIssuesBody(int count);

  /// No description provided for @insightStaleBackupTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup overdue'**
  String get insightStaleBackupTitle;

  /// No description provided for @insightStaleBackupBody.
  ///
  /// In en, this message translates to:
  /// **'Your last backup was {days} days ago. Sync now to keep your places safe.'**
  String insightStaleBackupBody(int days);

  /// No description provided for @insightStaleBackupNeverBody.
  ///
  /// In en, this message translates to:
  /// **'You haven\'t backed up yet. Sync now to keep your places safe.'**
  String get insightStaleBackupNeverBody;

  /// No description provided for @insightPinFavoritesTitle.
  ///
  /// In en, this message translates to:
  /// **'Pin your favourites'**
  String get insightPinFavoritesTitle;

  /// No description provided for @insightPinFavoritesBody.
  ///
  /// In en, this message translates to:
  /// **'You have {count} saved places and none pinned. Long-press a place to pin it to the top.'**
  String insightPinFavoritesBody(int count);

  /// No description provided for @insightOptimizationTitle.
  ///
  /// In en, this message translates to:
  /// **'Keep MapNote tidy'**
  String get insightOptimizationTitle;

  /// No description provided for @insightOptimizationBody.
  ///
  /// In en, this message translates to:
  /// **'A large list loads slower. Review duplicate or unused places and remove what you no longer need.'**
  String get insightOptimizationBody;

  /// No description provided for @insightMotionSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Your motion today'**
  String get insightMotionSummaryTitle;

  /// Today's measured motion, without a step count (the device has no step sensor).
  ///
  /// In en, this message translates to:
  /// **'You covered {walking} walking and {running} running, plus {vehicle} by vehicle.'**
  String insightMotionSummaryBody(
    String walking,
    String running,
    String vehicle,
  );

  /// Today's measured motion, including the step count read from the hardware step counter.
  ///
  /// In en, this message translates to:
  /// **'You covered {walking} walking and {running} running, plus {vehicle} by vehicle, on {steps} counted steps.'**
  String insightMotionSummaryBodySteps(
    String walking,
    String running,
    String vehicle,
    int steps,
  );

  /// No description provided for @insightActionSyncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get insightActionSyncNow;

  /// No description provided for @coordinateDetails.
  ///
  /// In en, this message translates to:
  /// **'Latitude & longitude'**
  String get coordinateDetails;

  /// No description provided for @aiSmartPasteTooltip.
  ///
  /// In en, this message translates to:
  /// **'AI Smart Paste'**
  String get aiSmartPasteTooltip;

  /// No description provided for @categoryWork.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get categoryWork;

  /// No description provided for @categoryHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get categoryHome;

  /// No description provided for @categoryGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get categoryGeneral;

  /// No description provided for @plusCodeDetected.
  ///
  /// In en, this message translates to:
  /// **'Plus Code detected in the clipboard'**
  String get plusCodeDetected;

  /// No description provided for @plusCodeImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get plusCodeImport;

  /// No description provided for @plusCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid Plus Code'**
  String get plusCodeInvalid;

  /// No description provided for @plusCodeOrCoordinatesRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a Plus Code, or latitude and longitude'**
  String get plusCodeOrCoordinatesRequired;

  /// No description provided for @plusCodeShortNeedsReference.
  ///
  /// In en, this message translates to:
  /// **'This short Plus Code needs a nearby location. Enable GPS, or paste the full code.'**
  String get plusCodeShortNeedsReference;

  /// No description provided for @foundPlace.
  ///
  /// In en, this message translates to:
  /// **'Found: {name}'**
  String foundPlace(String name);

  /// No description provided for @autoFillNameNotes.
  ///
  /// In en, this message translates to:
  /// **'Auto-fill Name & Notes'**
  String get autoFillNameNotes;

  /// No description provided for @dismissSuggestion.
  ///
  /// In en, this message translates to:
  /// **'Dismiss suggestion'**
  String get dismissSuggestion;

  /// No description provided for @suggestionTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby place'**
  String get suggestionTitle;

  /// No description provided for @routePreview.
  ///
  /// In en, this message translates to:
  /// **'Route preview'**
  String get routePreview;

  /// No description provided for @currentLocationMarker.
  ///
  /// In en, this message translates to:
  /// **'Current location'**
  String get currentLocationMarker;

  /// No description provided for @savedLocationMarker.
  ///
  /// In en, this message translates to:
  /// **'Saved place'**
  String get savedLocationMarker;

  /// No description provided for @distanceAway.
  ///
  /// In en, this message translates to:
  /// **'{distance} away'**
  String distanceAway(String distance);

  /// No description provided for @distanceAndDirectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Distance & direction'**
  String get distanceAndDirectionTitle;

  /// No description provided for @distanceUnknown.
  ///
  /// In en, this message translates to:
  /// **'Distance unavailable'**
  String get distanceUnknown;

  /// No description provided for @directionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Direction unavailable'**
  String get directionUnknown;

  /// No description provided for @accountAndBackup.
  ///
  /// In en, this message translates to:
  /// **'Account & Cloud Backup'**
  String get accountAndBackup;

  /// No description provided for @sectionLocationTracking.
  ///
  /// In en, this message translates to:
  /// **'Location & Tracking'**
  String get sectionLocationTracking;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About MapNote'**
  String get aboutTitle;

  /// No description provided for @bousla.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get bousla;

  /// No description provided for @compass.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get compass;

  /// No description provided for @smartAutoMotionTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable Smart AutoMotion'**
  String get smartAutoMotionTitle;

  /// No description provided for @smartAutoMotionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Fuses GPS and motion sensors to track distance & speed while saving battery'**
  String get smartAutoMotionSubtitle;

  /// No description provided for @compassTitle.
  ///
  /// In en, this message translates to:
  /// **'Compass'**
  String get compassTitle;

  /// No description provided for @mapPreview.
  ///
  /// In en, this message translates to:
  /// **'Map preview'**
  String get mapPreview;

  /// No description provided for @enableLocationForRoute.
  ///
  /// In en, this message translates to:
  /// **'Turn on location to see your distance'**
  String get enableLocationForRoute;

  /// No description provided for @qiblaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No GPS fix available'**
  String get qiblaUnavailable;

  /// No description provided for @qiblaDirectionAbbrev.
  ///
  /// In en, this message translates to:
  /// **'e.g. SE'**
  String get qiblaDirectionAbbrev;

  /// No description provided for @qiblaAligned.
  ///
  /// In en, this message translates to:
  /// **'Aligned with Qibla'**
  String get qiblaAligned;

  /// No description provided for @compassNorth.
  ///
  /// In en, this message translates to:
  /// **'North'**
  String get compassNorth;

  /// No description provided for @headingInstruction.
  ///
  /// In en, this message translates to:
  /// **'Adjust phone direction to see Qibla'**
  String get headingInstruction;

  /// No description provided for @compassCalculating.
  ///
  /// In en, this message translates to:
  /// **'Calculating...'**
  String get compassCalculating;

  /// No description provided for @savedPlacesVault.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Vault'**
  String get savedPlacesVault;

  /// No description provided for @savedPlacesVaultSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Biometric-protected places, encrypted with AES-256'**
  String get savedPlacesVaultSubtitle;

  /// No description provided for @savedPlacesVaultLocked.
  ///
  /// In en, this message translates to:
  /// **'Vault locked'**
  String get savedPlacesVaultLocked;

  /// No description provided for @savedPlacesVaultLockedMessage.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to read the places kept in the encrypted vault.'**
  String get savedPlacesVaultLockedMessage;

  /// No description provided for @savedPlacesVaultUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock vault'**
  String get savedPlacesVaultUnlock;

  /// No description provided for @savedPlacesVaultLock.
  ///
  /// In en, this message translates to:
  /// **'Lock vault'**
  String get savedPlacesVaultLock;

  /// No description provided for @savedPlacesVaultEmpty.
  ///
  /// In en, this message translates to:
  /// **'No encrypted places yet'**
  String get savedPlacesVaultEmpty;

  /// No description provided for @savedPlacesVaultEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Move a saved place into the vault to protect it behind your device lock.'**
  String get savedPlacesVaultEmptyMessage;

  /// No description provided for @savedPlacesVaultUnlocked.
  ///
  /// In en, this message translates to:
  /// **'Vault unlocked'**
  String get savedPlacesVaultUnlocked;

  /// No description provided for @savedPlacesVaultUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t verify your identity'**
  String get savedPlacesVaultUnavailable;

  /// No description provided for @moveToEncryptedVault.
  ///
  /// In en, this message translates to:
  /// **'Move to encrypted vault'**
  String get moveToEncryptedVault;

  /// No description provided for @moveToEncryptedVaultDone.
  ///
  /// In en, this message translates to:
  /// **'Moved to the encrypted vault'**
  String get moveToEncryptedVaultDone;

  /// No description provided for @restoreFromEncryptedVault.
  ///
  /// In en, this message translates to:
  /// **'Move back to saved places'**
  String get restoreFromEncryptedVault;

  /// No description provided for @restoreFromEncryptedVaultDone.
  ///
  /// In en, this message translates to:
  /// **'Moved back to saved places'**
  String get restoreFromEncryptedVaultDone;

  /// No description provided for @unlockToOpenSavedPlacesVault.
  ///
  /// In en, this message translates to:
  /// **'Verify to open the encrypted vault'**
  String get unlockToOpenSavedPlacesVault;

  /// No description provided for @unlockToMoveToEncryptedVault.
  ///
  /// In en, this message translates to:
  /// **'Verify to move the place into the encrypted vault'**
  String get unlockToMoveToEncryptedVault;

  /// No description provided for @enterPin.
  ///
  /// In en, this message translates to:
  /// **'Enter PIN'**
  String get enterPin;

  /// No description provided for @vaultPinLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get vaultPinLabel;

  /// No description provided for @vaultPinConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm PIN'**
  String get vaultPinConfirmLabel;

  /// No description provided for @vaultPinHint.
  ///
  /// In en, this message translates to:
  /// **'Use 4 to 12 digits. The PIN unlocks the encrypted vault when biometrics are not available.'**
  String get vaultPinHint;

  /// No description provided for @vaultPinTooShort.
  ///
  /// In en, this message translates to:
  /// **'Use at least 4 digits.'**
  String get vaultPinTooShort;

  /// No description provided for @vaultPinMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two PINs don\'t match.'**
  String get vaultPinMismatch;

  /// No description provided for @vaultPinRejected.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN.'**
  String get vaultPinRejected;

  /// No description provided for @vaultPinLockedOut.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in a few minutes.'**
  String get vaultPinLockedOut;

  /// No description provided for @vaultPinSet.
  ///
  /// In en, this message translates to:
  /// **'Vault PIN set.'**
  String get vaultPinSet;

  /// No description provided for @vaultPinUpdatedWithoutVerification.
  ///
  /// In en, this message translates to:
  /// **'Verification was skipped; the vault PIN was updated.'**
  String get vaultPinUpdatedWithoutVerification;

  /// No description provided for @vaultPinRemovedWithoutVerification.
  ///
  /// In en, this message translates to:
  /// **'Verification was skipped; the vault PIN was removed.'**
  String get vaultPinRemovedWithoutVerification;

  /// No description provided for @vaultPinChanged.
  ///
  /// In en, this message translates to:
  /// **'Vault PIN changed.'**
  String get vaultPinChanged;

  /// No description provided for @vaultPinRemoved.
  ///
  /// In en, this message translates to:
  /// **'Vault PIN removed.'**
  String get vaultPinRemoved;

  /// No description provided for @vaultPinNotSet.
  ///
  /// In en, this message translates to:
  /// **'No PIN set'**
  String get vaultPinNotSet;

  /// No description provided for @usePinInstead.
  ///
  /// In en, this message translates to:
  /// **'Use PIN'**
  String get usePinInstead;

  /// No description provided for @changeVaultPin.
  ///
  /// In en, this message translates to:
  /// **'Vault PIN'**
  String get changeVaultPin;

  /// No description provided for @changeVaultPinSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set a PIN to open the encrypted vault when biometrics are not available.'**
  String get changeVaultPinSubtitle;

  /// No description provided for @removeVaultPin.
  ///
  /// In en, this message translates to:
  /// **'Remove PIN'**
  String get removeVaultPin;

  /// No description provided for @biometricVaultEnabled.
  ///
  /// In en, this message translates to:
  /// **'Biometric vault'**
  String get biometricVaultEnabled;

  /// No description provided for @biometricVaultEnabledSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep places in an AES-256 encrypted vault, behind your biometrics or a PIN.'**
  String get biometricVaultEnabledSubtitle;

  /// No description provided for @suggestedPlaceLinks.
  ///
  /// In en, this message translates to:
  /// **'Places you may want to link'**
  String get suggestedPlaceLinks;

  /// No description provided for @suggestedPlaceLinksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Based on today\'s stops'**
  String get suggestedPlaceLinksSubtitle;

  /// No description provided for @suggestedPlaceOpenAction.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get suggestedPlaceOpenAction;

  /// No description provided for @suggestedPlaceSaveAction.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get suggestedPlaceSaveAction;

  /// No description provided for @suggestedPlaceStopDetails.
  ///
  /// In en, this message translates to:
  /// **'Stopped for {minutes} min'**
  String suggestedPlaceStopDetails(int minutes);

  /// No description provided for @suggestedPlaceNearSaved.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is {distance} m away'**
  String suggestedPlaceNearSaved(String name, int distance);

  /// No description provided for @suggestedPlaceNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No saved place nearby'**
  String get suggestedPlaceNoMatch;

  /// No description provided for @suggestedPlaceLinked.
  ///
  /// In en, this message translates to:
  /// **'Linked to {name}'**
  String suggestedPlaceLinked(String name);

  /// No description provided for @suggestedPlaceSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to your places'**
  String get suggestedPlaceSaved;

  /// No description provided for @suggestedPlaceLinkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t link the place'**
  String get suggestedPlaceLinkFailed;

  /// No description provided for @motionHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Motion history'**
  String get motionHistoryTitle;

  /// No description provided for @motionHistorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Trips, walks, runs and stops recorded for this day'**
  String get motionHistorySubtitle;

  /// No description provided for @motionTypeDrive.
  ///
  /// In en, this message translates to:
  /// **'Drive'**
  String get motionTypeDrive;

  /// No description provided for @motionTypeWalk.
  ///
  /// In en, this message translates to:
  /// **'Walk'**
  String get motionTypeWalk;

  /// No description provided for @motionTypeRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get motionTypeRun;

  /// No description provided for @motionTypeStopover.
  ///
  /// In en, this message translates to:
  /// **'Stopover'**
  String get motionTypeStopover;

  /// No description provided for @motionHistoryToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get motionHistoryToday;

  /// No description provided for @motionHistoryYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get motionHistoryYesterday;

  /// No description provided for @motionHistoryPickDate.
  ///
  /// In en, this message translates to:
  /// **'Pick a day'**
  String get motionHistoryPickDate;

  /// No description provided for @motionHistoryPreviousDay.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get motionHistoryPreviousDay;

  /// No description provided for @motionHistoryNextDay.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get motionHistoryNextDay;

  /// No description provided for @motionHistoryViewTimeline.
  ///
  /// In en, this message translates to:
  /// **'Timeline'**
  String get motionHistoryViewTimeline;

  /// No description provided for @motionHistoryViewMap.
  ///
  /// In en, this message translates to:
  /// **'Map'**
  String get motionHistoryViewMap;

  /// No description provided for @motionHistoryViewAreas.
  ///
  /// In en, this message translates to:
  /// **'Areas'**
  String get motionHistoryViewAreas;

  /// No description provided for @areaTimelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Area timeline'**
  String get areaTimelineTitle;

  /// No description provided for @areaTimelineEmpty.
  ///
  /// In en, this message translates to:
  /// **'No areas recorded for this day yet.'**
  String get areaTimelineEmpty;

  /// No description provided for @areaTimelineLoading.
  ///
  /// In en, this message translates to:
  /// **'Resolving visited areas...'**
  String get areaTimelineLoading;

  /// No description provided for @motionHistoryTotalDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get motionHistoryTotalDistance;

  /// No description provided for @motionHistoryDriveTime.
  ///
  /// In en, this message translates to:
  /// **'Drive time'**
  String get motionHistoryDriveTime;

  /// No description provided for @motionHistoryStopoverTime.
  ///
  /// In en, this message translates to:
  /// **'Idle time'**
  String get motionHistoryStopoverTime;

  /// No description provided for @motionHistoryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No motion recorded'**
  String get motionHistoryEmptyTitle;

  /// No description provided for @motionHistoryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing was recorded for this day. Turn on AutoMotion, then drive or walk to build a timeline.'**
  String get motionHistoryEmptyBody;

  /// No description provided for @motionHistoryNoRoute.
  ///
  /// In en, this message translates to:
  /// **'No route to draw for this day.'**
  String get motionHistoryNoRoute;

  /// No description provided for @motionHistoryShowOnMap.
  ///
  /// In en, this message translates to:
  /// **'Show on map'**
  String get motionHistoryShowOnMap;

  /// No description provided for @motionHistoryDriveStats.
  ///
  /// In en, this message translates to:
  /// **'{distance} km · {duration}'**
  String motionHistoryDriveStats(String distance, String duration);

  /// No description provided for @motionHistoryAverageSpeed.
  ///
  /// In en, this message translates to:
  /// **'Avg {speed} km/h'**
  String motionHistoryAverageSpeed(String speed);

  /// Measured step count, read from the hardware step counter. Never shown with an approximation mark.
  ///
  /// In en, this message translates to:
  /// **'{distance} m · {steps} steps'**
  String motionHistoryStepStats(String distance, int steps);

  /// No description provided for @motionHistorySteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get motionHistorySteps;

  /// No description provided for @motionHistoryModeBreakdownHint.
  ///
  /// In en, this message translates to:
  /// **'Walk and run distances are measured by the step counter; vehicle distance comes from GPS.'**
  String get motionHistoryModeBreakdownHint;

  /// No description provided for @motionHistoryStopoverStats.
  ///
  /// In en, this message translates to:
  /// **'Stopped for {duration}'**
  String motionHistoryStopoverStats(String duration);

  /// No description provided for @motionSavePlace.
  ///
  /// In en, this message translates to:
  /// **'Save place'**
  String get motionSavePlace;

  /// No description provided for @visitHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Visit History'**
  String get visitHistoryTitle;

  /// No description provided for @visitHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recorded visits yet'**
  String get visitHistoryEmpty;

  /// No description provided for @visitHistoryCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 recorded visit} other{{count} recorded visits}}'**
  String visitHistoryCount(int count);

  /// No description provided for @visitHistoryLastVisited.
  ///
  /// In en, this message translates to:
  /// **'Last visited {date}'**
  String visitHistoryLastVisited(String date);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String durationMinutes(int minutes);

  /// No description provided for @durationZero.
  ///
  /// In en, this message translates to:
  /// **'0 min'**
  String get durationZero;

  /// No description provided for @durationLessThanMinute.
  ///
  /// In en, this message translates to:
  /// **'less than a minute'**
  String get durationLessThanMinute;

  /// No description provided for @antiGravityTitle.
  ///
  /// In en, this message translates to:
  /// **'Anti-Gravity Engine'**
  String get antiGravityTitle;

  /// No description provided for @antiGravitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Kinematic force compensation & telemetry visualizer'**
  String get antiGravitySubtitle;

  /// No description provided for @maneuverHarshBraking.
  ///
  /// In en, this message translates to:
  /// **'Harsh Braking'**
  String get maneuverHarshBraking;

  /// No description provided for @maneuverHarshAccel.
  ///
  /// In en, this message translates to:
  /// **'Harsh Acceleration'**
  String get maneuverHarshAccel;

  /// No description provided for @maneuverSharpTurn.
  ///
  /// In en, this message translates to:
  /// **'Sharp Turn'**
  String get maneuverSharpTurn;

  /// No description provided for @telemetrySpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get telemetrySpeed;

  /// No description provided for @netForce.
  ///
  /// In en, this message translates to:
  /// **'Net Force'**
  String get netForce;

  /// No description provided for @apparentWeight.
  ///
  /// In en, this message translates to:
  /// **'Apparent Weight'**
  String get apparentWeight;

  /// No description provided for @telemetryGForce.
  ///
  /// In en, this message translates to:
  /// **'Effective G-Force'**
  String get telemetryGForce;

  /// No description provided for @contactsPermissionTitle.
  ///
  /// In en, this message translates to:
  /// **'Contacts permission needed'**
  String get contactsPermissionTitle;

  /// No description provided for @contactsPermissionNeeded.
  ///
  /// In en, this message translates to:
  /// **'MapNote needs access to your contacts to let you link them to saved places.'**
  String get contactsPermissionNeeded;

  /// No description provided for @contactsPermissionDeniedPermanently.
  ///
  /// In en, this message translates to:
  /// **'Contacts permission was permanently denied. You can change this in your device settings.'**
  String get contactsPermissionDeniedPermanently;

  /// No description provided for @contactPickerFeatureNotReady.
  ///
  /// In en, this message translates to:
  /// **'Contact picker feature is not ready yet.'**
  String get contactPickerFeatureNotReady;

  /// No description provided for @unlinkContactFeatureNotReady.
  ///
  /// In en, this message translates to:
  /// **'Unlink contact feature is not ready yet.'**
  String get unlinkContactFeatureNotReady;

  /// No description provided for @allow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @linkedContact.
  ///
  /// In en, this message translates to:
  /// **'Linked contact: {name}'**
  String linkedContact(String name);

  /// No description provided for @unlinkContact.
  ///
  /// In en, this message translates to:
  /// **'Unlink'**
  String get unlinkContact;

  /// No description provided for @linkContact.
  ///
  /// In en, this message translates to:
  /// **'Link contact'**
  String get linkContact;

  /// No description provided for @offlineMapRegionSelection.
  ///
  /// In en, this message translates to:
  /// **'Offline Map Region'**
  String get offlineMapRegionSelection;

  /// No description provided for @minLatitude.
  ///
  /// In en, this message translates to:
  /// **'Min Latitude'**
  String get minLatitude;

  /// No description provided for @maxLatitude.
  ///
  /// In en, this message translates to:
  /// **'Max Latitude'**
  String get maxLatitude;

  /// No description provided for @latitudeHint.
  ///
  /// In en, this message translates to:
  /// **'Min latitude (e.g. 30.05)'**
  String get latitudeHint;

  /// No description provided for @minLongitude.
  ///
  /// In en, this message translates to:
  /// **'Min Longitude'**
  String get minLongitude;

  /// No description provided for @maxLongitude.
  ///
  /// In en, this message translates to:
  /// **'Max Longitude'**
  String get maxLongitude;

  /// No description provided for @longitudeHint.
  ///
  /// In en, this message translates to:
  /// **'Min longitude (e.g. 31.22)'**
  String get longitudeHint;

  /// No description provided for @minZoom.
  ///
  /// In en, this message translates to:
  /// **'Min Zoom'**
  String get minZoom;

  /// No description provided for @maxZoom.
  ///
  /// In en, this message translates to:
  /// **'Max Zoom'**
  String get maxZoom;

  /// No description provided for @zoomHint.
  ///
  /// In en, this message translates to:
  /// **'Zoom level (0-20)'**
  String get zoomHint;

  /// No description provided for @startDownload.
  ///
  /// In en, this message translates to:
  /// **'Start Download'**
  String get startDownload;

  /// No description provided for @shareViaWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Send via WhatsApp'**
  String get shareViaWhatsApp;

  /// No description provided for @searchContact.
  ///
  /// In en, this message translates to:
  /// **'Search Contact'**
  String get searchContact;

  /// No description provided for @proposeManagerUpdateTitle.
  ///
  /// In en, this message translates to:
  /// **'Propose Manager Update'**
  String get proposeManagerUpdateTitle;

  /// No description provided for @proposeManagerUpdate.
  ///
  /// In en, this message translates to:
  /// **'Propose Manager Update'**
  String get proposeManagerUpdate;

  /// No description provided for @updateProposalSubmitted.
  ///
  /// In en, this message translates to:
  /// **'Update proposal submitted'**
  String get updateProposalSubmitted;

  /// No description provided for @managerName.
  ///
  /// In en, this message translates to:
  /// **'Manager Name'**
  String get managerName;

  /// No description provided for @managerPhone.
  ///
  /// In en, this message translates to:
  /// **'Manager Phone'**
  String get managerPhone;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @currentUserName.
  ///
  /// In en, this message translates to:
  /// **'Current User'**
  String get currentUserName;

  /// No description provided for @shareViaSystem.
  ///
  /// In en, this message translates to:
  /// **'Share via system'**
  String get shareViaSystem;

  /// No description provided for @sendToDriver.
  ///
  /// In en, this message translates to:
  /// **'Send to driver'**
  String get sendToDriver;

  /// No description provided for @submitStationUpdate.
  ///
  /// In en, this message translates to:
  /// **'Submit Station Update / إرسال تعديل المحطة'**
  String get submitStationUpdate;

  /// No description provided for @submittingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Submitting update...'**
  String get submittingUpdate;

  /// No description provided for @updateSuccess.
  ///
  /// In en, this message translates to:
  /// **'Update proposal submitted successfully'**
  String get updateSuccess;

  /// No description provided for @updateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to submit update proposal'**
  String get updateFailed;

  /// No description provided for @stationManagersTitle.
  ///
  /// In en, this message translates to:
  /// **'Station manager'**
  String get stationManagersTitle;

  /// No description provided for @callManager.
  ///
  /// In en, this message translates to:
  /// **'Call manager'**
  String get callManager;

  /// No description provided for @messageManagerOnWhatsApp.
  ///
  /// In en, this message translates to:
  /// **'Message on WhatsApp'**
  String get messageManagerOnWhatsApp;

  /// No description provided for @managerPhoneMissing.
  ///
  /// In en, this message translates to:
  /// **'No phone number on file yet'**
  String get managerPhoneMissing;

  /// No description provided for @managerContactUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No app on this device can handle that'**
  String get managerContactUnavailable;

  /// Pre-filled WhatsApp message sent to a station manager from the place detail screen.
  ///
  /// In en, this message translates to:
  /// **'Hello {name}, regarding {station}.'**
  String managerWhatsAppMessage(String name, String station);

  /// No description provided for @adminApprovalTitle.
  ///
  /// In en, this message translates to:
  /// **'Admin Approval'**
  String get adminApprovalTitle;

  /// No description provided for @noPendingUpdates.
  ///
  /// In en, this message translates to:
  /// **'No pending updates'**
  String get noPendingUpdates;

  /// No description provided for @proposalForStation.
  ///
  /// In en, this message translates to:
  /// **'Proposal for Station {stationId}'**
  String proposalForStation(Object stationId);

  /// No description provided for @currentManager.
  ///
  /// In en, this message translates to:
  /// **'Current Manager: {name}'**
  String currentManager(Object name);

  /// No description provided for @currentManagerPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone: {phone}'**
  String currentManagerPhone(Object phone);

  /// No description provided for @proposedManager.
  ///
  /// In en, this message translates to:
  /// **'Proposed Manager: {name}'**
  String proposedManager(Object name);

  /// No description provided for @proposedManagerPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone: {phone}'**
  String proposedManagerPhone(Object phone);

  /// No description provided for @submittedBy.
  ///
  /// In en, this message translates to:
  /// **'Submitted by: {name}'**
  String submittedBy(Object name);

  /// No description provided for @submittedAt.
  ///
  /// In en, this message translates to:
  /// **'Submitted on: {date}'**
  String submittedAt(Object date);

  /// No description provided for @adminPinRequired.
  ///
  /// In en, this message translates to:
  /// **'Admin PIN required'**
  String get adminPinRequired;

  /// No description provided for @pin.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pin;

  /// No description provided for @incorrectPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN'**
  String get incorrectPin;

  /// No description provided for @incorrectPinAttempt.
  ///
  /// In en, this message translates to:
  /// **'The PIN you entered is incorrect. Please try again.'**
  String get incorrectPinAttempt;

  /// No description provided for @logout.
  ///
  /// In en, this message translates to:
  /// **'Log out'**
  String get logout;

  /// No description provided for @wrongPin.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN.'**
  String get wrongPin;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @unknownManager.
  ///
  /// In en, this message translates to:
  /// **'No manager'**
  String get unknownManager;

  /// No description provided for @unknownPhone.
  ///
  /// In en, this message translates to:
  /// **'No phone'**
  String get unknownPhone;

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// No description provided for @resetPin.
  ///
  /// In en, this message translates to:
  /// **'Reset PIN'**
  String get resetPin;

  /// No description provided for @incompleteProposal.
  ///
  /// In en, this message translates to:
  /// **'Incomplete proposal'**
  String get incompleteProposal;

  /// No description provided for @dismissProposal.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismissProposal;

  /// No description provided for @proposalDismissed.
  ///
  /// In en, this message translates to:
  /// **'Proposal dismissed'**
  String get proposalDismissed;

  /// No description provided for @dismissFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to dismiss proposal'**
  String get dismissFailed;

  /// No description provided for @incompleteNewStation.
  ///
  /// In en, this message translates to:
  /// **'Incomplete new station proposal'**
  String get incompleteNewStation;

  /// No description provided for @missingStation.
  ///
  /// In en, this message translates to:
  /// **'Missing station reference'**
  String get missingStation;

  /// No description provided for @proposalApproved.
  ///
  /// In en, this message translates to:
  /// **'Proposal approved successfully'**
  String get proposalApproved;

  /// No description provided for @proposalRejected.
  ///
  /// In en, this message translates to:
  /// **'Proposal rejected'**
  String get proposalRejected;

  /// No description provided for @approveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to approve proposal'**
  String get approveFailed;

  /// No description provided for @rejectFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to reject proposal'**
  String get rejectFailed;

  /// No description provided for @newStationApproved.
  ///
  /// In en, this message translates to:
  /// **'New station approved successfully'**
  String get newStationApproved;

  /// No description provided for @adminPinHint.
  ///
  /// In en, this message translates to:
  /// **'1991'**
  String get adminPinHint;

  /// No description provided for @newStationTitle.
  ///
  /// In en, this message translates to:
  /// **'New station: {name}'**
  String newStationTitle(String name);

  /// No description provided for @proposalIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Proposal ID: {id}'**
  String proposalIdLabel(String id);

  /// No description provided for @proposalRole.
  ///
  /// In en, this message translates to:
  /// **'Role: {role}'**
  String proposalRole(String role);

  /// No description provided for @proposalLocation.
  ///
  /// In en, this message translates to:
  /// **'Location: {lat}, {lng}'**
  String proposalLocation(String lat, String lng);

  /// No description provided for @proposalCity.
  ///
  /// In en, this message translates to:
  /// **'City: {city}'**
  String proposalCity(String city);

  /// No description provided for @unknownStation.
  ///
  /// In en, this message translates to:
  /// **'Unknown station'**
  String get unknownStation;

  /// No description provided for @roleManager.
  ///
  /// In en, this message translates to:
  /// **'Manager'**
  String get roleManager;

  /// No description provided for @roleSupervisor.
  ///
  /// In en, this message translates to:
  /// **'Supervisor'**
  String get roleSupervisor;

  /// No description provided for @roleSupport.
  ///
  /// In en, this message translates to:
  /// **'Support'**
  String get roleSupport;

  /// No description provided for @roleStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff'**
  String get roleStaff;

  /// No description provided for @vibePositive.
  ///
  /// In en, this message translates to:
  /// **'Positive'**
  String get vibePositive;

  /// No description provided for @vibeNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral'**
  String get vibeNeutral;

  /// No description provided for @vibeNegative.
  ///
  /// In en, this message translates to:
  /// **'Negative'**
  String get vibeNegative;

  /// No description provided for @selectCategory.
  ///
  /// In en, this message translates to:
  /// **'Select Category'**
  String get selectCategory;

  /// No description provided for @categoryAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get categoryAuto;

  /// No description provided for @categoryAutoDetected.
  ///
  /// In en, this message translates to:
  /// **'Detected automatically — tap to change'**
  String get categoryAutoDetected;

  /// No description provided for @categoryLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get categoryLocked;

  /// No description provided for @categoryRestaurant.
  ///
  /// In en, this message translates to:
  /// **'Restaurant'**
  String get categoryRestaurant;

  /// No description provided for @categoryCafe.
  ///
  /// In en, this message translates to:
  /// **'Café'**
  String get categoryCafe;

  /// No description provided for @categoryShopping.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get categoryShopping;

  /// No description provided for @categoryFitnessHealth.
  ///
  /// In en, this message translates to:
  /// **'Fitness & Health'**
  String get categoryFitnessHealth;

  /// No description provided for @categoryOutdoorsTravel.
  ///
  /// In en, this message translates to:
  /// **'Outdoors & Travel'**
  String get categoryOutdoorsTravel;

  /// No description provided for @vibeTitle.
  ///
  /// In en, this message translates to:
  /// **'Vibe'**
  String get vibeTitle;

  /// No description provided for @textSize.
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// No description provided for @workInsightsStations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No stations} =1{1 station} other{{count} stations}}'**
  String workInsightsStations(int count);

  /// No description provided for @workInsightsManagers.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No manager contacts on file} =1{1 manager contact on file} other{{count} manager contacts on file}}'**
  String workInsightsManagers(int count);

  /// No description provided for @workInsightsMissingContacts.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{All stations have a phone number} =1{1 station missing a phone number} other{{count} stations missing a phone number}}'**
  String workInsightsMissingContacts(int count);

  /// No description provided for @workInsightsWorkTagged.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No #work-tagged places} =1{1 #work-tagged place} other{{count} #work-tagged places}}'**
  String workInsightsWorkTagged(int count);

  /// No description provided for @workInsightsTip.
  ///
  /// In en, this message translates to:
  /// **'Tag a place with #work in its name or notes to track operations. Submit contact updates from the station screen for admin approval.'**
  String get workInsightsTip;

  /// No description provided for @workInsightsNothingMissing.
  ///
  /// In en, this message translates to:
  /// **'Every station has a contact on file.'**
  String get workInsightsNothingMissing;

  /// No description provided for @workInsightsPendingApprovals.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No pending admin approvals} =1{1 pending admin approval} other{{count} pending admin approvals}}'**
  String workInsightsPendingApprovals(int count);

  /// No description provided for @workInsightsStationsMissingContactsLabel.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No stations missing manager details} =1{1 station missing manager contact details} other{{count} stations missing manager contact details}}'**
  String workInsightsStationsMissingContactsLabel(int count);

  /// No description provided for @stationContactDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Add / propose a contact'**
  String get stationContactDialogTitle;

  /// No description provided for @stationContactImportTab.
  ///
  /// In en, this message translates to:
  /// **'Import from team contacts'**
  String get stationContactImportTab;

  /// No description provided for @stationContactNewEntryTab.
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get stationContactNewEntryTab;

  /// No description provided for @stationContactNoTeamContacts.
  ///
  /// In en, this message translates to:
  /// **'No contacts saved in the work team yet'**
  String get stationContactNoTeamContacts;

  /// No description provided for @stationContactChooseFromPhone.
  ///
  /// In en, this message translates to:
  /// **'Choose from phone contacts'**
  String get stationContactChooseFromPhone;

  /// No description provided for @stationContactFullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get stationContactFullName;

  /// No description provided for @stationContactPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get stationContactPhone;

  /// No description provided for @stationContactRole.
  ///
  /// In en, this message translates to:
  /// **'Role / tag'**
  String get stationContactRole;

  /// No description provided for @stationContactNameAndPhoneRequired.
  ///
  /// In en, this message translates to:
  /// **'Please enter both the name and phone number'**
  String get stationContactNameAndPhoneRequired;

  /// No description provided for @stationContactSaved.
  ///
  /// In en, this message translates to:
  /// **'Contact saved and updated successfully'**
  String get stationContactSaved;

  /// No description provided for @stationContactProposalSent.
  ///
  /// In en, this message translates to:
  /// **'Proposal sent to the admin for approval'**
  String get stationContactProposalSent;

  /// No description provided for @stationContactSaveError.
  ///
  /// In en, this message translates to:
  /// **'Error saving contact: {error}'**
  String stationContactSaveError(String error);

  /// No description provided for @stationContactPermissionSettings.
  ///
  /// In en, this message translates to:
  /// **'Please grant contacts access to import numbers automatically'**
  String get stationContactPermissionSettings;

  /// No description provided for @stationContactRoleManager.
  ///
  /// In en, this message translates to:
  /// **'🏢 Station manager'**
  String get stationContactRoleManager;

  /// No description provided for @stationContactRoleSupervisor.
  ///
  /// In en, this message translates to:
  /// **'👷 Station supervisor'**
  String get stationContactRoleSupervisor;

  /// No description provided for @stationContactRoleSupport.
  ///
  /// In en, this message translates to:
  /// **'🎧 Support / operations'**
  String get stationContactRoleSupport;

  /// No description provided for @stationContactRoleStaff.
  ///
  /// In en, this message translates to:
  /// **'💼 Company staff'**
  String get stationContactRoleStaff;

  /// No description provided for @stationContactsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Contacts and officials'**
  String get stationContactsSectionTitle;

  /// No description provided for @stationContactAdd.
  ///
  /// In en, this message translates to:
  /// **'Add / propose a contact'**
  String get stationContactAdd;

  /// No description provided for @stationContactDeleted.
  ///
  /// In en, this message translates to:
  /// **'Contact deleted successfully'**
  String get stationContactDeleted;

  /// No description provided for @stationShareFormattedText.
  ///
  /// In en, this message translates to:
  /// **'⛽ *Fuel station details - Manex*\n📍 *Station:* {stationName} ({stationId})\n🗺️ *Location link (Google Maps):*\n{mapLink}'**
  String stationShareFormattedText(
    String stationName,
    String stationId,
    String mapLink,
  );

  /// No description provided for @stationShareWhatsappDriver.
  ///
  /// In en, this message translates to:
  /// **'Share via WhatsApp'**
  String get stationShareWhatsappDriver;

  /// No description provided for @stationCopyFormattedText.
  ///
  /// In en, this message translates to:
  /// **'Copy full formatted text'**
  String get stationCopyFormattedText;

  /// No description provided for @stationFormattedTextCopied.
  ///
  /// In en, this message translates to:
  /// **'Station details copied as formatted text'**
  String get stationFormattedTextCopied;

  /// No description provided for @stationCopyGoogleMapsLink.
  ///
  /// In en, this message translates to:
  /// **'Copy Google Maps link only'**
  String get stationCopyGoogleMapsLink;

  /// No description provided for @stationGoogleMapsLinkCopied.
  ///
  /// In en, this message translates to:
  /// **'Google Maps link copied'**
  String get stationGoogleMapsLinkCopied;

  /// No description provided for @pasteAndSearch.
  ///
  /// In en, this message translates to:
  /// **'Paste & search'**
  String get pasteAndSearch;

  /// No description provided for @stationNewProposalSubmitted.
  ///
  /// In en, this message translates to:
  /// **'New station proposal submitted for review'**
  String get stationNewProposalSubmitted;

  /// No description provided for @stationProposalSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to submit station proposal: {error}'**
  String stationProposalSubmitFailed(String error);

  /// No description provided for @stationLatitudeHint.
  ///
  /// In en, this message translates to:
  /// **'30.044400'**
  String get stationLatitudeHint;

  /// No description provided for @stationLongitudeHint.
  ///
  /// In en, this message translates to:
  /// **'31.235700'**
  String get stationLongitudeHint;

  /// No description provided for @stationCustomPlacePrivate.
  ///
  /// In en, this message translates to:
  /// **'Custom places are private and cannot be submitted.'**
  String get stationCustomPlacePrivate;

  /// No description provided for @stationOnlyDefaultSubmittable.
  ///
  /// In en, this message translates to:
  /// **'Only default stations can be submitted for update.'**
  String get stationOnlyDefaultSubmittable;

  /// No description provided for @stationSupportDispatchTitle.
  ///
  /// In en, this message translates to:
  /// **'Support Dispatch Assistant'**
  String get stationSupportDispatchTitle;

  /// No description provided for @stationSupportDispatchPrompt.
  ///
  /// In en, this message translates to:
  /// **'Select a station to find alternatives'**
  String get stationSupportDispatchPrompt;

  /// No description provided for @adminApprovalReviewPending.
  ///
  /// In en, this message translates to:
  /// **'Review pending station updates'**
  String get adminApprovalReviewPending;

  /// No description provided for @adminApprovalError.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {error}'**
  String adminApprovalError(String error);

  /// No description provided for @nearbyStationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Nearby stations'**
  String get nearbyStationsTitle;

  /// No description provided for @nearbyStationDistance.
  ///
  /// In en, this message translates to:
  /// **' - {distance} km'**
  String nearbyStationDistance(String distance);

  /// No description provided for @forgottenGemTitle.
  ///
  /// In en, this message translates to:
  /// **'Forgotten Gem'**
  String get forgottenGemTitle;

  /// No description provided for @forgottenGemBody.
  ///
  /// In en, this message translates to:
  /// **'\"{placeName}\" is one of your favorite spots, and you haven\'t visited in {days} days.'**
  String forgottenGemBody(String placeName, int days);

  /// No description provided for @explorationRadiusTitle.
  ///
  /// In en, this message translates to:
  /// **'Exploration Radius'**
  String get explorationRadiusTitle;

  /// No description provided for @explorationRadiusBody.
  ///
  /// In en, this message translates to:
  /// **'Your spatial footprint spans a radius of {radiusKm} km.'**
  String explorationRadiusBody(String radiusKm);

  /// No description provided for @movementPaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Movement Pace'**
  String get movementPaceTitle;

  /// No description provided for @movementPaceBody.
  ///
  /// In en, this message translates to:
  /// **'Today {activePercent}% of your movement ({activeKm} km) was active mobility ({steps} steps).'**
  String movementPaceBody(int activePercent, String activeKm, int steps);

  /// No description provided for @emojiPickTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick an emoji'**
  String get emojiPickTitle;

  /// No description provided for @quickNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick notes'**
  String get quickNotesTitle;

  /// No description provided for @quickNoteRefueled.
  ///
  /// In en, this message translates to:
  /// **'⛽ Refueled'**
  String get quickNoteRefueled;

  /// No description provided for @quickNoteCoffee.
  ///
  /// In en, this message translates to:
  /// **'☕ Coffee stop'**
  String get quickNoteCoffee;

  /// No description provided for @quickNoteMetContact.
  ///
  /// In en, this message translates to:
  /// **'🤝 Met contact'**
  String get quickNoteMetContact;

  /// No description provided for @quickNoteHeavyTraffic.
  ///
  /// In en, this message translates to:
  /// **'🚦 Heavy traffic'**
  String get quickNoteHeavyTraffic;

  /// No description provided for @quickNoteParkedHere.
  ///
  /// In en, this message translates to:
  /// **'🅿️ Parked here'**
  String get quickNoteParkedHere;

  /// No description provided for @quickNotePinnedHere.
  ///
  /// In en, this message translates to:
  /// **'📍 Pinned here'**
  String get quickNotePinnedHere;

  /// No description provided for @quickNoteAdded.
  ///
  /// In en, this message translates to:
  /// **'Saved: {note}'**
  String quickNoteAdded(String note);

  /// No description provided for @exitCockpit.
  ///
  /// In en, this message translates to:
  /// **'Exit Cockpit'**
  String get exitCockpit;

  /// No description provided for @cockpitRadarButton.
  ///
  /// In en, this message translates to:
  /// **'Radar'**
  String get cockpitRadarButton;

  /// No description provided for @cockpitQuickPin.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get cockpitQuickPin;

  /// No description provided for @cockpitRadarSaved.
  ///
  /// In en, this message translates to:
  /// **'Speed camera saved'**
  String get cockpitRadarSaved;

  /// No description provided for @cockpitRadarAhead.
  ///
  /// In en, this message translates to:
  /// **'Radar ahead'**
  String get cockpitRadarAhead;

  /// No description provided for @moodTitle.
  ///
  /// In en, this message translates to:
  /// **'How was this place?'**
  String get moodTitle;

  /// No description provided for @moodSmooth.
  ///
  /// In en, this message translates to:
  /// **'😍 Smooth'**
  String get moodSmooth;

  /// No description provided for @moodOkay.
  ///
  /// In en, this message translates to:
  /// **'😐 Okay'**
  String get moodOkay;

  /// No description provided for @moodCrowded.
  ///
  /// In en, this message translates to:
  /// **'😤 Crowded'**
  String get moodCrowded;

  /// No description provided for @dailyStoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Your day story'**
  String get dailyStoryTitle;

  /// No description provided for @weatherCareTitle.
  ///
  /// In en, this message translates to:
  /// **'Driving care'**
  String get weatherCareTitle;

  /// No description provided for @weatherCareRainImminent.
  ///
  /// In en, this message translates to:
  /// **'🌧️ Rain is close — check your wipers and keep a safe distance.'**
  String get weatherCareRainImminent;

  /// No description provided for @weatherCareFog.
  ///
  /// In en, this message translates to:
  /// **'🌫️ Fog ahead — slow down and turn on your fog lights.'**
  String get weatherCareFog;

  /// No description provided for @weatherCareHeat.
  ///
  /// In en, this message translates to:
  /// **'☀️ {temp}° scorching heat — check radiator water and tire pressure.'**
  String weatherCareHeat(String temp);

  /// No description provided for @weatherCareRainWind.
  ///
  /// In en, this message translates to:
  /// **'🌧️ Rain or strong wind — drive gently and leave extra space.'**
  String get weatherCareRainWind;

  /// No description provided for @weatherCareCold.
  ///
  /// In en, this message translates to:
  /// **'❄️ {temp}° chilly weather — warm up the car and watch for slippery roads.'**
  String weatherCareCold(String temp);

  /// No description provided for @weatherCareSevere.
  ///
  /// In en, this message translates to:
  /// **'⚠️ Weather alert: {desc}. Stay safe and avoid risky roads.'**
  String weatherCareSevere(String desc);

  /// No description provided for @weatherCareFogInline.
  ///
  /// In en, this message translates to:
  /// **'🌫️ {temp} Foggy ahead — slow down and turn on your fog lights.'**
  String weatherCareFogInline(String temp);

  /// No description provided for @weatherCareRainInline.
  ///
  /// In en, this message translates to:
  /// **'🌧️ {temp} Rainy vibes — check your wipers and keep a safe distance.'**
  String weatherCareRainInline(String temp);

  /// No description provided for @weatherCareHeatInline.
  ///
  /// In en, this message translates to:
  /// **'☀️ {temp} Very hot — check radiator water and tire pressure.'**
  String weatherCareHeatInline(String temp);

  /// No description provided for @weatherCareNiceInline.
  ///
  /// In en, this message translates to:
  /// **'🌤️ {temp} Nice weather — perfect for a smooth drive.'**
  String weatherCareNiceInline(String temp);

  /// No description provided for @weatherDrivingFriendly.
  ///
  /// In en, this message translates to:
  /// **'🌤️ {temp} Nice weather — suitable for driving'**
  String weatherDrivingFriendly(String temp);

  /// No description provided for @weatherCareRainSoon.
  ///
  /// In en, this message translates to:
  /// **'Rain coming soon — {details}. Check your wipers and leave space.'**
  String weatherCareRainSoon(String details);

  /// No description provided for @liveAreaTitle.
  ///
  /// In en, this message translates to:
  /// **'Current area'**
  String get liveAreaTitle;

  /// No description provided for @liveAreaUnknown.
  ///
  /// In en, this message translates to:
  /// **'Finding your area...'**
  String get liveAreaUnknown;

  /// No description provided for @liveAreaWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for location to detect your current area.'**
  String get liveAreaWaiting;

  /// No description provided for @liveAreaStay.
  ///
  /// In en, this message translates to:
  /// **'⏱️ Here for {duration} (since {time})'**
  String liveAreaStay(String duration, String time);

  /// No description provided for @minutesShort.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesShort(int minutes);

  /// No description provided for @hoursMinutesShort.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min'**
  String hoursMinutesShort(int hours, int minutes);

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @liveAreaQuickNote.
  ///
  /// In en, this message translates to:
  /// **'Quick note for this place'**
  String get liveAreaQuickNote;

  /// No description provided for @liveAreaSavePlace.
  ///
  /// In en, this message translates to:
  /// **'Save this place'**
  String get liveAreaSavePlace;

  /// No description provided for @liveTelemetryHeavyTraffic.
  ///
  /// In en, this message translates to:
  /// **'🚦 Heavy traffic'**
  String get liveTelemetryHeavyTraffic;

  /// No description provided for @liveTelemetryTurnRight.
  ///
  /// In en, this message translates to:
  /// **'↪️ Right turn'**
  String get liveTelemetryTurnRight;

  /// No description provided for @liveTelemetryTurnLeft.
  ///
  /// In en, this message translates to:
  /// **'↩️ Left turn'**
  String get liveTelemetryTurnLeft;

  /// No description provided for @liveTelemetryUTurn.
  ///
  /// In en, this message translates to:
  /// **'🔄 U-turn'**
  String get liveTelemetryUTurn;

  /// No description provided for @liveTelemetryParkedCar.
  ///
  /// In en, this message translates to:
  /// **'🅿️ Parked car'**
  String get liveTelemetryParkedCar;

  /// No description provided for @liveTelemetryEcoIndex.
  ///
  /// In en, this message translates to:
  /// **'Eco index'**
  String get liveTelemetryEcoIndex;

  /// No description provided for @liveTelemetryDrivingScore.
  ///
  /// In en, this message translates to:
  /// **'Driving score'**
  String get liveTelemetryDrivingScore;

  /// No description provided for @roadAlertSpeedBump.
  ///
  /// In en, this message translates to:
  /// **'⚠️ Speed bump in {dist}m'**
  String roadAlertSpeedBump(int dist);

  /// No description provided for @roadAlertRoundabout.
  ///
  /// In en, this message translates to:
  /// **'🔄 Roundabout in {dist}m'**
  String roadAlertRoundabout(int dist);

  /// No description provided for @roadAlertPothole.
  ///
  /// In en, this message translates to:
  /// **'🕳️ Pothole in {dist}m'**
  String roadAlertPothole(int dist);

  /// No description provided for @roadAlertSpeedCamera.
  ///
  /// In en, this message translates to:
  /// **'📷 Speed camera in {dist}m'**
  String roadAlertSpeedCamera(int dist);

  /// No description provided for @roadAlertPlaceAhead.
  ///
  /// In en, this message translates to:
  /// **'{emoji} {name} ahead in {dist}m'**
  String roadAlertPlaceAhead(String emoji, String name, int dist);

  /// No description provided for @roadAlertFatigue.
  ///
  /// In en, this message translates to:
  /// **'☕ Driving 90m+ — take a coffee break'**
  String get roadAlertFatigue;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
