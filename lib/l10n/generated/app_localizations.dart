import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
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

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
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
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @relayCopyDeviceCode.
  ///
  /// In en, this message translates to:
  /// **'Copy device code'**
  String get relayCopyDeviceCode;

  /// No description provided for @relayPairingUpdates.
  ///
  /// In en, this message translates to:
  /// **'This window updates after you approve the device.'**
  String get relayPairingUpdates;

  /// No description provided for @relayLoadingComputers.
  ///
  /// In en, this message translates to:
  /// **'Loading computers…'**
  String get relayLoadingComputers;

  /// No description provided for @accountConnection.
  ///
  /// In en, this message translates to:
  /// **'Current connection'**
  String get accountConnection;

  /// No description provided for @accountAndConnection.
  ///
  /// In en, this message translates to:
  /// **'Account and connection'**
  String get accountAndConnection;

  /// No description provided for @accountSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get accountSignIn;

  /// No description provided for @accountSignedIn.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get accountSignedIn;

  /// No description provided for @accountSignedOut.
  ///
  /// In en, this message translates to:
  /// **'Signed out'**
  String get accountSignedOut;

  /// No description provided for @accountThisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get accountThisComputer;

  /// No description provided for @accountCurrentComputer.
  ///
  /// In en, this message translates to:
  /// **'Current computer'**
  String get accountCurrentComputer;

  /// No description provided for @accountNoComputer.
  ///
  /// In en, this message translates to:
  /// **'No computer connected'**
  String get accountNoComputer;

  /// No description provided for @accountConnectionOptions.
  ///
  /// In en, this message translates to:
  /// **'View connection options'**
  String get accountConnectionOptions;

  /// No description provided for @accountConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get accountConnected;

  /// No description provided for @accountConnectionPrompt.
  ///
  /// In en, this message translates to:
  /// **'Sign in to choose an authorized computer.'**
  String get accountConnectionPrompt;

  /// No description provided for @accountConnectionMethod.
  ///
  /// In en, this message translates to:
  /// **'Connection method'**
  String get accountConnectionMethod;

  /// No description provided for @accountLocalConnection.
  ///
  /// In en, this message translates to:
  /// **'Local connection'**
  String get accountLocalConnection;

  /// No description provided for @accountDirectConnection.
  ///
  /// In en, this message translates to:
  /// **'Direct connection'**
  String get accountDirectConnection;

  /// No description provided for @accountRelayConnection.
  ///
  /// In en, this message translates to:
  /// **'Account connection'**
  String get accountRelayConnection;

  /// No description provided for @accountNoConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection'**
  String get accountNoConnection;

  /// No description provided for @accountLabel.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get accountLabel;

  /// No description provided for @accountComputerAddress.
  ///
  /// In en, this message translates to:
  /// **'Computer address'**
  String get accountComputerAddress;

  /// No description provided for @accountSwitchComputer.
  ///
  /// In en, this message translates to:
  /// **'Switch computer'**
  String get accountSwitchComputer;

  /// No description provided for @accountUseAddress.
  ///
  /// In en, this message translates to:
  /// **'Use computer address'**
  String get accountUseAddress;

  /// No description provided for @mobileAdbChoose.
  ///
  /// In en, this message translates to:
  /// **'Select ADB phone'**
  String get mobileAdbChoose;

  /// No description provided for @mobileAdbNone.
  ///
  /// In en, this message translates to:
  /// **'No phone'**
  String get mobileAdbNone;

  /// No description provided for @mobileAdbThisPhone.
  ///
  /// In en, this message translates to:
  /// **'This phone'**
  String get mobileAdbThisPhone;

  /// No description provided for @mobileAdbEmpty.
  ///
  /// In en, this message translates to:
  /// **'No phones available. Connect another phone to this Bridge and enable sharing on its remote debugging screen.'**
  String get mobileAdbEmpty;

  /// No description provided for @mobileAdbShare.
  ///
  /// In en, this message translates to:
  /// **'Share with authorized clients of this Bridge'**
  String get mobileAdbShare;

  /// No description provided for @mobileAdbChat.
  ///
  /// In en, this message translates to:
  /// **'Chat with an agent about this phone'**
  String get mobileAdbChat;

  /// No description provided for @mobileAdbPromptToggle.
  ///
  /// In en, this message translates to:
  /// **'Include ADB phone'**
  String get mobileAdbPromptToggle;

  /// No description provided for @mobileAdbChatTask.
  ///
  /// In en, this message translates to:
  /// **'Inspect and describe the current screen on this phone.'**
  String get mobileAdbChatTask;

  /// No description provided for @mobileAdbHttpTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect over HTTP?'**
  String get mobileAdbHttpTitle;

  /// No description provided for @mobileAdbHttpNotice.
  ///
  /// In en, this message translates to:
  /// **'{origin} uses an unencrypted connection. Others on the network could read or tamper with Bridge credentials, pairing codes and screenshots. Continue only on a trusted network or encrypted VPN.'**
  String mobileAdbHttpNotice(String origin);

  /// No description provided for @mobileAdbHttpAllow.
  ///
  /// In en, this message translates to:
  /// **'Use HTTP for this session'**
  String get mobileAdbHttpAllow;

  /// No description provided for @mobileAdbOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Developer options'**
  String get mobileAdbOpenSettings;

  /// No description provided for @mobileAdbPairSteps.
  ///
  /// In en, this message translates to:
  /// **'1. Tap Open Developer options. If both apps do not appear side by side, open Recents, tap the icon above the Settings card, choose Split screen, then select Omni Code.\n2. In Wireless debugging, select Pair device with pairing code and keep the dialog open.\n3. Enter the port after the colon and the six-digit code from the dialog, then tap Pair. After pairing, enter the connection port.'**
  String get mobileAdbPairSteps;

  /// No description provided for @mobileAdbConnectSteps.
  ///
  /// In en, this message translates to:
  /// **'For a new Bridge, enable First-time pairing above.\nIf already paired, enter the number after the colon in IP address & port on the Wireless debugging screen. Tap Start remote debugging to let the Bridge control this phone. Leaving this page ends the session.'**
  String get mobileAdbConnectSteps;

  /// No description provided for @mobileAdbSettingsFallback.
  ///
  /// In en, this message translates to:
  /// **'Search for Developer options in Settings. If it is hidden, tap Build number seven times in About phone.'**
  String get mobileAdbSettingsFallback;

  /// No description provided for @mobileAdbAuthDenied.
  ///
  /// In en, this message translates to:
  /// **'Bridge denied the connection. For a direct connection, request device access on the home screen and approve it on the Bridge host. For Relay, check the device’s Relay authorization.'**
  String get mobileAdbAuthDenied;

  /// No description provided for @mobileAdbTitle.
  ///
  /// In en, this message translates to:
  /// **'Android remote debugging'**
  String get mobileAdbTitle;

  /// No description provided for @mobileAdbInstructions.
  ///
  /// In en, this message translates to:
  /// **'Connect to Wi-Fi. Open Developer options below, turn on Wireless debugging, then tap its name to view its details.'**
  String get mobileAdbInstructions;

  /// No description provided for @mobileAdbPairNew.
  ///
  /// In en, this message translates to:
  /// **'First-time pairing'**
  String get mobileAdbPairNew;

  /// No description provided for @mobileAdbPairPort.
  ///
  /// In en, this message translates to:
  /// **'Port in the pairing dialog'**
  String get mobileAdbPairPort;

  /// No description provided for @mobileAdbConnectPort.
  ///
  /// In en, this message translates to:
  /// **'Connection port on the Wireless debugging screen'**
  String get mobileAdbConnectPort;

  /// No description provided for @mobileAdbCode.
  ///
  /// In en, this message translates to:
  /// **'Six-digit pairing code'**
  String get mobileAdbCode;

  /// No description provided for @mobileAdbStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get mobileAdbStop;

  /// No description provided for @mobileAdbPair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get mobileAdbPair;

  /// No description provided for @mobileAdbStart.
  ///
  /// In en, this message translates to:
  /// **'Start remote debugging'**
  String get mobileAdbStart;

  /// No description provided for @mobileAdbCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture screen'**
  String get mobileAdbCapture;

  /// No description provided for @mobileAdbInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the port and pairing code.'**
  String get mobileAdbInvalid;

  /// No description provided for @mobileAdbOpening.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get mobileAdbOpening;

  /// No description provided for @mobileAdbPaired.
  ///
  /// In en, this message translates to:
  /// **'Paired. Enter the connection port on the Wireless debugging screen.'**
  String get mobileAdbPaired;

  /// No description provided for @mobileAdbClosed.
  ///
  /// In en, this message translates to:
  /// **'Connection closed.'**
  String get mobileAdbClosed;

  /// No description provided for @mobileAdbStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped.'**
  String get mobileAdbStopped;

  /// No description provided for @mobileAdbConnected.
  ///
  /// In en, this message translates to:
  /// **'Bridge connected to {device}'**
  String mobileAdbConnected(String device);

  /// No description provided for @mobileAdbFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed: {error}'**
  String mobileAdbFailed(String error);

  /// No description provided for @deviceAccessBackgroundRelayRequest.
  ///
  /// In en, this message translates to:
  /// **'Open Omni Code to review pending Relay access requests.'**
  String get deviceAccessBackgroundRelayRequest;

  /// No description provided for @deviceAccessBackgroundRequest.
  ///
  /// In en, this message translates to:
  /// **'Open Omni Code to review a pending direct access request.'**
  String get deviceAccessBackgroundRequest;

  /// No description provided for @directScanAmbiguous.
  ///
  /// In en, this message translates to:
  /// **'More than one Bridge address is visible. Point the camera at just the target device’s code.'**
  String get directScanAmbiguous;

  /// No description provided for @deviceAccessAllowDirect.
  ///
  /// In en, this message translates to:
  /// **'Allow direct access'**
  String get deviceAccessAllowDirect;

  /// No description provided for @deviceAccessAllowRelay.
  ///
  /// In en, this message translates to:
  /// **'Allow Relay access'**
  String get deviceAccessAllowRelay;

  /// No description provided for @deviceAccessRejectRequest.
  ///
  /// In en, this message translates to:
  /// **'Reject request'**
  String get deviceAccessRejectRequest;

  /// No description provided for @deviceAccessNotProvided.
  ///
  /// In en, this message translates to:
  /// **'Not provided'**
  String get deviceAccessNotProvided;

  /// No description provided for @deviceAccessNewRelayRequest.
  ///
  /// In en, this message translates to:
  /// **'{device} is requesting Relay access to {service}.'**
  String deviceAccessNewRelayRequest(String device, String service);

  /// No description provided for @deviceAccessNewRequest.
  ///
  /// In en, this message translates to:
  /// **'{device} is requesting direct access to this device.'**
  String deviceAccessNewRequest(String device);

  /// No description provided for @deviceAccessRequestMissing.
  ///
  /// In en, this message translates to:
  /// **'This request is no longer in this device’s records.'**
  String get deviceAccessRequestMissing;

  /// No description provided for @directCodeNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Could not read this device’s network addresses. Retry, or enter the Bridge address on the requesting device.'**
  String get directCodeNetworkError;

  /// No description provided for @directReapply.
  ///
  /// In en, this message translates to:
  /// **'Request access again'**
  String get directReapply;

  /// No description provided for @deviceAccessRemoved.
  ///
  /// In en, this message translates to:
  /// **'Authorization removed'**
  String get deviceAccessRemoved;

  /// No description provided for @deviceAccessLocalSection.
  ///
  /// In en, this message translates to:
  /// **'Local access'**
  String get deviceAccessLocalSection;

  /// No description provided for @deviceAccessOsUser.
  ///
  /// In en, this message translates to:
  /// **'Uses the current operating system user’s permissions. No device pairing required.'**
  String get deviceAccessOsUser;

  /// No description provided for @deviceAccessLegacyDirect.
  ///
  /// In en, this message translates to:
  /// **'Legacy direct authorization for this client'**
  String get deviceAccessLegacyDirect;

  /// No description provided for @deviceAccessOtherSection.
  ///
  /// In en, this message translates to:
  /// **'Remote authorizations'**
  String get deviceAccessOtherSection;

  /// No description provided for @deviceAccessRevokeAll.
  ///
  /// In en, this message translates to:
  /// **'Revoke all remote authorizations'**
  String get deviceAccessRevokeAll;

  /// No description provided for @deviceAccessBulkWarning.
  ///
  /// In en, this message translates to:
  /// **'Revoke these {count} removable direct and Relay authorizations for remote access? Local access, pending requests and device bans are unchanged.'**
  String deviceAccessBulkWarning(int count);

  /// No description provided for @deviceAccessBulkResult.
  ///
  /// In en, this message translates to:
  /// **'Revocation confirmed: {confirmed}. Not confirmed: {remaining}.'**
  String deviceAccessBulkResult(int confirmed, int remaining);

  /// No description provided for @deviceAccessApprovedResult.
  ///
  /// In en, this message translates to:
  /// **'Approved {device} · {target}.'**
  String deviceAccessApprovedResult(String device, String target);

  /// No description provided for @deviceAccessRejectedResult.
  ///
  /// In en, this message translates to:
  /// **'Rejected the request from {device} · {target}.'**
  String deviceAccessRejectedResult(String device, String target);

  /// No description provided for @deviceAccessIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Device ID'**
  String get deviceAccessIdentifier;

  /// No description provided for @deviceAccessTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Access target'**
  String get deviceAccessTargetLabel;

  /// No description provided for @deviceAccessThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get deviceAccessThisDevice;

  /// No description provided for @deviceAccessScopeTitle.
  ///
  /// In en, this message translates to:
  /// **'Access after approval'**
  String get deviceAccessScopeTitle;

  /// No description provided for @deviceAccessQueueDeadline.
  ///
  /// In en, this message translates to:
  /// **'Due {time}'**
  String deviceAccessQueueDeadline(String time);

  /// No description provided for @deviceAccessRelayAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow {device} to access {service} through Relay?'**
  String deviceAccessRelayAllow(String device, String service);

  /// No description provided for @directSubmitRequest.
  ///
  /// In en, this message translates to:
  /// **'Request access to this Bridge'**
  String get directSubmitRequest;

  /// No description provided for @directSwitchSeparate.
  ///
  /// In en, this message translates to:
  /// **'Save or discard approval settings before changing Bridge.'**
  String get directSwitchSeparate;

  /// No description provided for @directScanTitle.
  ///
  /// In en, this message translates to:
  /// **'Scan connection QR code'**
  String get directScanTitle;

  /// No description provided for @directScanGuide.
  ///
  /// In en, this message translates to:
  /// **'Scan the code displayed on the target computer. This only fills in its Bridge address.'**
  String get directScanGuide;

  /// No description provided for @directScanInvalid.
  ///
  /// In en, this message translates to:
  /// **'Not a Bridge address. Scan a connection QR code or enter the address manually.'**
  String get directScanInvalid;

  /// No description provided for @directScanManual.
  ///
  /// In en, this message translates to:
  /// **'Enter address manually'**
  String get directScanManual;

  /// No description provided for @directScanDenied.
  ///
  /// In en, this message translates to:
  /// **'Camera permission was denied. You can still enter the address manually.'**
  String get directScanDenied;

  /// No description provided for @directScanUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Camera unavailable. Enter the Bridge address manually.'**
  String get directScanUnavailable;

  /// No description provided for @directCodePortError.
  ///
  /// In en, this message translates to:
  /// **'Enter a port between 1 and 65535.'**
  String get directCodePortError;

  /// No description provided for @directConnectionCode.
  ///
  /// In en, this message translates to:
  /// **'Show connection QR code'**
  String get directConnectionCode;

  /// No description provided for @directConnectHere.
  ///
  /// In en, this message translates to:
  /// **'Connect to this computer'**
  String get directConnectHere;

  /// No description provided for @directCodeGuide.
  ///
  /// In en, this message translates to:
  /// **'Choose the address reachable from the requesting device and check the Bridge port. Scan the code or enter the address. Scanning does not grant access or submit a request.'**
  String get directCodeGuide;

  /// No description provided for @directCodeNetwork.
  ///
  /// In en, this message translates to:
  /// **'Network address'**
  String get directCodeNetwork;

  /// No description provided for @directCodePort.
  ///
  /// In en, this message translates to:
  /// **'Bridge port'**
  String get directCodePort;

  /// No description provided for @directCodeNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'No local IPv4 address available. Connect to the network and retry, or enter the Bridge address on the requesting device.'**
  String get directCodeNoNetwork;

  /// No description provided for @deviceAccessRequestedAt.
  ///
  /// In en, this message translates to:
  /// **'Requested at'**
  String get deviceAccessRequestedAt;

  /// No description provided for @deviceAccessEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable direct access'**
  String get deviceAccessEnable;

  /// No description provided for @deviceAccessDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable direct access'**
  String get deviceAccessDisable;

  /// No description provided for @deviceAccessRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove authorization'**
  String get deviceAccessRemove;

  /// No description provided for @deviceAccessDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get deviceAccessDisabled;

  /// No description provided for @deviceAccessEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get deviceAccessEnabled;

  /// No description provided for @deviceAccessGrantTarget.
  ///
  /// In en, this message translates to:
  /// **'{device} · Direct → this computer'**
  String deviceAccessGrantTarget(String device);

  /// No description provided for @deviceAccessRemoveHint.
  ///
  /// In en, this message translates to:
  /// **'A new approval will be required. Other connection methods, projects and accepted tasks are unaffected.'**
  String get deviceAccessRemoveHint;

  /// No description provided for @deviceAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Device access'**
  String get deviceAccessTitle;

  /// No description provided for @deviceAccessLocal.
  ///
  /// In en, this message translates to:
  /// **'Manage access to this computer and its Relay service'**
  String get deviceAccessLocal;

  /// No description provided for @deviceAccessRelayUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Relay records could not be refreshed. Refresh to check the service.'**
  String get deviceAccessRelayUnavailable;

  /// No description provided for @deviceAccessRelayScope.
  ///
  /// In en, this message translates to:
  /// **'This device will be able to view current and future projects available to its identity on this service, read sessions, and start tasks. This does not grant direct access or permission to manage devices.'**
  String get deviceAccessRelayScope;

  /// No description provided for @deviceAccessPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get deviceAccessPending;

  /// No description provided for @deviceAccessRecords.
  ///
  /// In en, this message translates to:
  /// **'Authorizations'**
  String get deviceAccessRecords;

  /// No description provided for @deviceAccessNoPending.
  ///
  /// In en, this message translates to:
  /// **'No pending requests'**
  String get deviceAccessNoPending;

  /// No description provided for @deviceAccessNoPendingHint.
  ///
  /// In en, this message translates to:
  /// **'New device access requests will appear here.'**
  String get deviceAccessNoPendingHint;

  /// No description provided for @deviceAccessNoGrants.
  ///
  /// In en, this message translates to:
  /// **'No authorized devices'**
  String get deviceAccessNoGrants;

  /// No description provided for @deviceAccessDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get deviceAccessDirect;

  /// No description provided for @deviceAccessUnknownDevice.
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get deviceAccessUnknownDevice;

  /// No description provided for @deviceAccessScope.
  ///
  /// In en, this message translates to:
  /// **'This device will be able to view current and future projects available to its identity on this computer, read sessions, and start tasks. It will not be able to manage device access.'**
  String get deviceAccessScope;

  /// No description provided for @deviceAccessAllowPrompt.
  ///
  /// In en, this message translates to:
  /// **'Allow {device} to access this computer directly?'**
  String deviceAccessAllowPrompt(String device);

  /// No description provided for @directRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Direct access request'**
  String get directRequestTitle;

  /// No description provided for @directRequestPending.
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get directRequestPending;

  /// No description provided for @directRequestApproved.
  ///
  /// In en, this message translates to:
  /// **'Approved'**
  String get directRequestApproved;

  /// No description provided for @directRequestRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get directRequestRejected;

  /// No description provided for @directRequestExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get directRequestExpired;

  /// No description provided for @directRequestWithdrawn.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn'**
  String get directRequestWithdrawn;

  /// No description provided for @directRequestWithdraw.
  ///
  /// In en, this message translates to:
  /// **'Withdraw request'**
  String get directRequestWithdraw;

  /// No description provided for @directRequestUnknown.
  ///
  /// In en, this message translates to:
  /// **'Status not confirmed. Refresh to check.'**
  String get directRequestUnknown;

  /// No description provided for @directRequestDeadline.
  ///
  /// In en, this message translates to:
  /// **'Expires at'**
  String get directRequestDeadline;

  /// No description provided for @approvalMode.
  ///
  /// In en, this message translates to:
  /// **'Approval mode'**
  String get approvalMode;

  /// No description provided for @approvalModeManual.
  ///
  /// In en, this message translates to:
  /// **'Manual approval'**
  String get approvalModeManual;

  /// No description provided for @approvalModeSmart.
  ///
  /// In en, this message translates to:
  /// **'Smart approval'**
  String get approvalModeSmart;

  /// No description provided for @approvalModeAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto approve'**
  String get approvalModeAuto;

  /// No description provided for @approvalModeManualDescription.
  ///
  /// In en, this message translates to:
  /// **'Ask you to approve tool requests.'**
  String get approvalModeManualDescription;

  /// No description provided for @approvalModeSmartDescription.
  ///
  /// In en, this message translates to:
  /// **'Use rules and configured AI review; ask when uncertain.'**
  String get approvalModeSmartDescription;

  /// No description provided for @approvalModeAutoDescription.
  ///
  /// In en, this message translates to:
  /// **'Approve all supported tool requests, including high-risk actions.'**
  String get approvalModeAutoDescription;

  /// No description provided for @approvalModeSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save approval mode. Please try again.'**
  String get approvalModeSaveFailed;

  /// No description provided for @recentSessionsScope.
  ///
  /// In en, this message translates to:
  /// **'Recent session scope'**
  String get recentSessionsScope;

  /// No description provided for @recentSessionsCurrentProject.
  ///
  /// In en, this message translates to:
  /// **'Current project'**
  String get recentSessionsCurrentProject;

  /// No description provided for @recentSessionsAllProjects.
  ///
  /// In en, this message translates to:
  /// **'All projects'**
  String get recentSessionsAllProjects;

  /// No description provided for @acceptanceRequestTimedOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Acceptance service timed out'**
  String get acceptanceRequestTimedOutTitle;

  /// No description provided for @acceptanceRequestTimedOutHint.
  ///
  /// In en, this message translates to:
  /// **'The service did not respond within 10 minutes. The task may still be running. Refresh its status before starting again.'**
  String get acceptanceRequestTimedOutHint;

  /// No description provided for @acceptanceRequestFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the acceptance request'**
  String get acceptanceRequestFailedTitle;

  /// No description provided for @acceptanceRequestFailedHint.
  ///
  /// In en, this message translates to:
  /// **'Check your connection to Bridge, then refresh the status and try again. Existing acceptance records are preserved.'**
  String get acceptanceRequestFailedHint;

  /// No description provided for @acceptanceRefreshStatus.
  ///
  /// In en, this message translates to:
  /// **'Refresh status'**
  String get acceptanceRefreshStatus;

  /// No description provided for @acceptanceRetryRun.
  ///
  /// In en, this message translates to:
  /// **'Retry acceptance'**
  String get acceptanceRetryRun;

  /// No description provided for @acceptanceErrorDetails.
  ///
  /// In en, this message translates to:
  /// **'View error details'**
  String get acceptanceErrorDetails;

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Omni Code'**
  String get appTitle;

  /// No description provided for @settingsConnectionCategory.
  ///
  /// In en, this message translates to:
  /// **'Connection & devices'**
  String get settingsConnectionCategory;

  /// No description provided for @settingsConnectionCategoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Direct connection, Relay, device access'**
  String get settingsConnectionCategoryDescription;

  /// No description provided for @settingsPreferencesCategory.
  ///
  /// In en, this message translates to:
  /// **'Client preferences'**
  String get settingsPreferencesCategory;

  /// No description provided for @settingsPreferencesCategoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Language, appearance, notifications and replies'**
  String get settingsPreferencesCategoryDescription;

  /// No description provided for @settingsToolsCategory.
  ///
  /// In en, this message translates to:
  /// **'Agents & tools'**
  String get settingsToolsCategory;

  /// No description provided for @settingsToolsCategoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Models, extensions, approvals and task analysis'**
  String get settingsToolsCategoryDescription;

  /// No description provided for @settingsSpeechCategory.
  ///
  /// In en, this message translates to:
  /// **'Speech & acceptance'**
  String get settingsSpeechCategory;

  /// No description provided for @settingsSpeechCategoryDescription.
  ///
  /// In en, this message translates to:
  /// **'Speech services and application acceptance'**
  String get settingsSpeechCategoryDescription;

  /// No description provided for @settingsDiagnosticsCategory.
  ///
  /// In en, this message translates to:
  /// **'Updates & diagnostics'**
  String get settingsDiagnosticsCategory;

  /// No description provided for @settingsDiagnosticsCategoryDescription.
  ///
  /// In en, this message translates to:
  /// **'App updates, diagnostics and privacy'**
  String get settingsDiagnosticsCategoryDescription;

  /// No description provided for @settingsPreferencesScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to this client. Preferences save automatically.'**
  String get settingsPreferencesScope;

  /// No description provided for @settingsBridgeConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsBridgeConnected;

  /// No description provided for @settingsBridgeUnverified.
  ///
  /// In en, this message translates to:
  /// **'Connection unverified'**
  String get settingsBridgeUnverified;

  /// No description provided for @settingsApprovalPending.
  ///
  /// In en, this message translates to:
  /// **'Bridge did not confirm the write. Check which settings took effect on the original Bridge before retrying.'**
  String get settingsApprovalPending;

  /// No description provided for @settingsApprovalCheck.
  ///
  /// In en, this message translates to:
  /// **'Check saved settings'**
  String get settingsApprovalCheck;

  /// No description provided for @settingsApprovalRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry approval settings'**
  String get settingsApprovalRetry;

  /// No description provided for @settingsApprovalDraftTargetChanged.
  ///
  /// In en, this message translates to:
  /// **'This draft belongs to a different Bridge connection. Reload approval settings before editing this Bridge.'**
  String get settingsApprovalDraftTargetChanged;

  /// No description provided for @settingsApprovalReload.
  ///
  /// In en, this message translates to:
  /// **'Reload approval settings'**
  String get settingsApprovalReload;

  /// No description provided for @settingsApprovalPolicyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Could not verify the approval policy on this Bridge. Reload before editing.'**
  String get settingsApprovalPolicyUnavailable;

  /// No description provided for @settingsApprovalLocalCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Bridge saved the approval settings. The client copy could not be saved.'**
  String get settingsApprovalLocalCopyFailed;

  /// No description provided for @settingsApprovalRetryLocal.
  ///
  /// In en, this message translates to:
  /// **'Retry saving client copy'**
  String get settingsApprovalRetryLocal;

  /// No description provided for @settingsDiagnosticDetails.
  ///
  /// In en, this message translates to:
  /// **'Diagnostics and error details'**
  String get settingsDiagnosticDetails;

  /// No description provided for @settingsDiagnosticRecheck.
  ///
  /// In en, this message translates to:
  /// **'Recheck Bridge connection'**
  String get settingsDiagnosticRecheck;

  /// No description provided for @settingsLastError.
  ///
  /// In en, this message translates to:
  /// **'Last settings error (UTC)'**
  String get settingsLastError;

  /// No description provided for @settingsDiagnosticCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy diagnostics summary'**
  String get settingsDiagnosticCopy;

  /// No description provided for @settingsDiagnosticConnectionMode.
  ///
  /// In en, this message translates to:
  /// **'Connection mode'**
  String get settingsDiagnosticConnectionMode;

  /// No description provided for @settingsDiagnosticReachable.
  ///
  /// In en, this message translates to:
  /// **'Status reachable'**
  String get settingsDiagnosticReachable;

  /// No description provided for @settingsDiagnosticUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Status unavailable'**
  String get settingsDiagnosticUnavailable;

  /// No description provided for @settingsDiagnosticUnchecked.
  ///
  /// In en, this message translates to:
  /// **'Not checked'**
  String get settingsDiagnosticUnchecked;

  /// No description provided for @settingsDiagnosticDirect.
  ///
  /// In en, this message translates to:
  /// **'Direct'**
  String get settingsDiagnosticDirect;

  /// No description provided for @settingsDiagnosticBridgeVersion.
  ///
  /// In en, this message translates to:
  /// **'Bridge version'**
  String get settingsDiagnosticBridgeVersion;

  /// No description provided for @settingsDiagnosticConnectionError.
  ///
  /// In en, this message translates to:
  /// **'Bridge connection failed. Check that the Bridge is online and review its address and access status.'**
  String get settingsDiagnosticConnectionError;

  /// No description provided for @settingsDiagnosticUpdateError.
  ///
  /// In en, this message translates to:
  /// **'The update could not be completed. Check the release channel and try again.'**
  String get settingsDiagnosticUpdateError;

  /// No description provided for @settingsDiagnosticSaveError.
  ///
  /// In en, this message translates to:
  /// **'The settings operation failed. Review the setting and try again.'**
  String get settingsDiagnosticSaveError;

  /// No description provided for @settingsRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Recover client settings'**
  String get settingsRecoveryTitle;

  /// No description provided for @settingsRecoveryDescription.
  ///
  /// In en, this message translates to:
  /// **'This client could not read its saved settings. Restore the previous backup or reset this client\'s settings to their defaults.'**
  String get settingsRecoveryDescription;

  /// No description provided for @settingsRecoveryRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore backup'**
  String get settingsRecoveryRestore;

  /// No description provided for @settingsRecoveryReset.
  ///
  /// In en, this message translates to:
  /// **'Reset client settings'**
  String get settingsRecoveryReset;

  /// No description provided for @settingsRecoveryUnavailable.
  ///
  /// In en, this message translates to:
  /// **'No readable backup is available.'**
  String get settingsRecoveryUnavailable;

  /// No description provided for @settingsRecoveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Client settings could not be recovered. You can try again.'**
  String get settingsRecoveryFailed;

  /// No description provided for @settingsCompatibilityTitle.
  ///
  /// In en, this message translates to:
  /// **'Bridge version is incompatible'**
  String get settingsCompatibilityTitle;

  /// No description provided for @settingsCompatibilityDetails.
  ///
  /// In en, this message translates to:
  /// **'This Bridge can be inspected, but configuration, device access changes, and task requests are paused until you update.'**
  String get settingsCompatibilityDetails;

  /// No description provided for @settingsCompatibilityUpdate.
  ///
  /// In en, this message translates to:
  /// **'Open update options'**
  String get settingsCompatibilityUpdate;

  /// No description provided for @settingsDirectAddress.
  ///
  /// In en, this message translates to:
  /// **'Direct connection address'**
  String get settingsDirectAddress;

  /// No description provided for @settingsRegenerateClientId.
  ///
  /// In en, this message translates to:
  /// **'Regenerate client ID'**
  String get settingsRegenerateClientId;

  /// No description provided for @settingsRegenerateClientIdWarning.
  ///
  /// In en, this message translates to:
  /// **'This client will receive a new ID. A remote direct connection may need to be authorized again.'**
  String get settingsRegenerateClientIdWarning;

  /// No description provided for @settingsNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get settingsNotifications;

  /// No description provided for @settingsNotificationsSummary.
  ///
  /// In en, this message translates to:
  /// **'Choose which session and device alerts to receive.'**
  String get settingsNotificationsSummary;

  /// No description provided for @settingsNotificationInput.
  ///
  /// In en, this message translates to:
  /// **'Input required'**
  String get settingsNotificationInput;

  /// No description provided for @settingsNotificationReplies.
  ///
  /// In en, this message translates to:
  /// **'Replies and completion'**
  String get settingsNotificationReplies;

  /// No description provided for @settingsNotificationFailures.
  ///
  /// In en, this message translates to:
  /// **'Task failures'**
  String get settingsNotificationFailures;

  /// No description provided for @settingsNotificationDeviceAccess.
  ///
  /// In en, this message translates to:
  /// **'Device access requests'**
  String get settingsNotificationDeviceAccess;

  /// No description provided for @settingsNotificationSyncPending.
  ///
  /// In en, this message translates to:
  /// **'Saved on this client. Push settings still need to sync to this Bridge.'**
  String get settingsNotificationSyncPending;

  /// No description provided for @settingsNotificationTargetUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This session is unavailable on the current Bridge. Check the connection and your access.'**
  String get settingsNotificationTargetUnavailable;

  /// No description provided for @settingsDefaultSessionOptions.
  ///
  /// In en, this message translates to:
  /// **'Default agent and model'**
  String get settingsDefaultSessionOptions;

  /// No description provided for @settingsUseSessionOptions.
  ///
  /// In en, this message translates to:
  /// **'Use this selection'**
  String get settingsUseSessionOptions;

  /// No description provided for @settingsConfirmSessionOptions.
  ///
  /// In en, this message translates to:
  /// **'Confirm the recommended agent and model for this session.'**
  String get settingsConfirmSessionOptions;

  /// No description provided for @settingsSessionOptionsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The saved agent or model is unavailable. Choose a replacement to keep this draft.'**
  String get settingsSessionOptionsUnavailable;

  /// No description provided for @settingsNoAvailableAgent.
  ///
  /// In en, this message translates to:
  /// **'Set up an available agent for this Bridge before continuing.'**
  String get settingsNoAvailableAgent;

  /// No description provided for @settingsDefaultSessionOptionsScope.
  ///
  /// In en, this message translates to:
  /// **'Applies to new sessions on the current Bridge.'**
  String get settingsDefaultSessionOptionsScope;

  /// No description provided for @settingsDefaultSessionOptionsUnset.
  ///
  /// In en, this message translates to:
  /// **'Choose an agent and model'**
  String get settingsDefaultSessionOptionsUnset;

  /// No description provided for @settingsDefaultSessionOptionsTargetChanged.
  ///
  /// In en, this message translates to:
  /// **'The Bridge changed. Open the settings again to choose defaults for the current Bridge.'**
  String get settingsDefaultSessionOptionsTargetChanged;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @assistantSection.
  ///
  /// In en, this message translates to:
  /// **'Assistant'**
  String get assistantSection;

  /// No description provided for @automaticTaskAnalysis.
  ///
  /// In en, this message translates to:
  /// **'Automatically analyze tasks'**
  String get automaticTaskAnalysis;

  /// No description provided for @automaticTaskAnalysisHelp.
  ///
  /// In en, this message translates to:
  /// **'Bridge identifies tasks after replies finish, even when the app is closed. Turning this off also hides task lists.'**
  String get automaticTaskAnalysisHelp;

  /// No description provided for @taskAnalysisPrompt.
  ///
  /// In en, this message translates to:
  /// **'Task analysis prompt'**
  String get taskAnalysisPrompt;

  /// No description provided for @taskAnalysisPromptHelp.
  ///
  /// In en, this message translates to:
  /// **'Only development tasks are identified by default. Customize which requests count as tasks.'**
  String get taskAnalysisPromptHelp;

  /// No description provided for @taskAnalysisPromptEditorHelp.
  ///
  /// In en, this message translates to:
  /// **'This prompt is saved on the current Bridge and shared by all clients. The next analysis will reassess existing tasks using these rules. Save an empty prompt to restore the default.'**
  String get taskAnalysisPromptEditorHelp;

  /// No description provided for @taskAnalysisPromptReset.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get taskAnalysisPromptReset;

  /// No description provided for @taskAnalysisPromptLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading task analysis prompt…'**
  String get taskAnalysisPromptLoading;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get saving;

  /// No description provided for @systemSection.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get systemSection;

  /// No description provided for @languageSection.
  ///
  /// In en, this message translates to:
  /// **'Language and appearance'**
  String get languageSection;

  /// No description provided for @languageLabel.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get languageLabel;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get languageChinese;

  /// No description provided for @bridgeSection.
  ///
  /// In en, this message translates to:
  /// **'Bridge'**
  String get bridgeSection;

  /// No description provided for @bridgeUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Bridge URL'**
  String get bridgeUrlLabel;

  /// No description provided for @bridgeHelp.
  ///
  /// In en, this message translates to:
  /// **'Use 127.0.0.1:8787 with adb reverse. For LAN access, enter your computer IP. The server can allow requests by token and client ID.'**
  String get bridgeHelp;

  /// No description provided for @appUpdateSection.
  ///
  /// In en, this message translates to:
  /// **'App Update'**
  String get appUpdateSection;

  /// No description provided for @updateManifestUrlLabel.
  ///
  /// In en, this message translates to:
  /// **'Manifest URL'**
  String get updateManifestUrlLabel;

  /// No description provided for @updateTargetVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Target version'**
  String get updateTargetVersionLabel;

  /// No description provided for @updateTargetVersionHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional. Enter a release version like 0.2.1 to download that specific GitHub release instead of the latest one.'**
  String get updateTargetVersionHelp;

  /// No description provided for @checkingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Checking...'**
  String get checkingUpdate;

  /// No description provided for @checkAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Check app update'**
  String get checkAppUpdate;

  /// No description provided for @updateHelp.
  ///
  /// In en, this message translates to:
  /// **'By default, updates are checked from the official GitHub release manifest. You can override it with a custom manifest URL, including a self-hosted Bridge manifest. When a new version is found, the system opens the download link and handles installation.'**
  String get updateHelp;

  /// No description provided for @speechSection.
  ///
  /// In en, this message translates to:
  /// **'Speech'**
  String get speechSection;

  /// No description provided for @ttsProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'TTS Provider'**
  String get ttsProviderLabel;

  /// No description provided for @asrProviderLabel.
  ///
  /// In en, this message translates to:
  /// **'ASR Provider'**
  String get asrProviderLabel;

  /// No description provided for @bridgeCloudProxy.
  ///
  /// In en, this message translates to:
  /// **'Bridge / Cloud relay'**
  String get bridgeCloudProxy;

  /// No description provided for @apiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get apiKey;

  /// No description provided for @appId.
  ///
  /// In en, this message translates to:
  /// **'App ID'**
  String get appId;

  /// No description provided for @secretId.
  ///
  /// In en, this message translates to:
  /// **'Secret ID'**
  String get secretId;

  /// No description provided for @secretKey.
  ///
  /// In en, this message translates to:
  /// **'Secret Key'**
  String get secretKey;

  /// No description provided for @baseUrl.
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get baseUrl;

  /// No description provided for @aiApprovalSection.
  ///
  /// In en, this message translates to:
  /// **'AI Approval'**
  String get aiApprovalSection;

  /// No description provided for @enableAiApproval.
  ///
  /// In en, this message translates to:
  /// **'Enable AI-assisted approval'**
  String get enableAiApproval;

  /// No description provided for @enableAiApprovalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use a configured model to approve low-risk commands'**
  String get enableAiApprovalSubtitle;

  /// No description provided for @aiApprovalModel.
  ///
  /// In en, this message translates to:
  /// **'Approval model'**
  String get aiApprovalModel;

  /// No description provided for @aiApprovalProvider.
  ///
  /// In en, this message translates to:
  /// **'Approval model provider'**
  String get aiApprovalProvider;

  /// No description provided for @loadingApprovalModels.
  ///
  /// In en, this message translates to:
  /// **'Loading models...'**
  String get loadingApprovalModels;

  /// No description provided for @approvalModelsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load models; configured defaults are shown'**
  String get approvalModelsLoadFailed;

  /// No description provided for @noApprovalModels.
  ///
  /// In en, this message translates to:
  /// **'No models returned by this provider'**
  String get noApprovalModels;

  /// No description provided for @loadingModelProviders.
  ///
  /// In en, this message translates to:
  /// **'Loading configured models...'**
  String get loadingModelProviders;

  /// No description provided for @noConfiguredModels.
  ///
  /// In en, this message translates to:
  /// **'Configure and enable a model provider first'**
  String get noConfiguredModels;

  /// No description provided for @modelProvidersLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load configured models'**
  String get modelProvidersLoadFailed;

  /// No description provided for @selectAiApprovalModel.
  ///
  /// In en, this message translates to:
  /// **'Select an approval model'**
  String get selectAiApprovalModel;

  /// No description provided for @aiApprovalMaxRisk.
  ///
  /// In en, this message translates to:
  /// **'Highest auto-approval risk'**
  String get aiApprovalMaxRisk;

  /// No description provided for @aiApprovalHelp.
  ///
  /// In en, this message translates to:
  /// **'Saved settings sync to the current Bridge. Keeping Low is recommended. High-risk commands, failed calls, or hard-blocked rules still fall back to manual approval on the phone.'**
  String get aiApprovalHelp;

  /// No description provided for @aiApprovalPrompt.
  ///
  /// In en, this message translates to:
  /// **'Global approval prompt'**
  String get aiApprovalPrompt;

  /// No description provided for @aiApprovalPromptHint.
  ///
  /// In en, this message translates to:
  /// **'Add organization-wide approval guidance'**
  String get aiApprovalPromptHint;

  /// No description provided for @aiApprovalPromptEntrySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Edit the instructions used for automatic approval decisions'**
  String get aiApprovalPromptEntrySubtitle;

  /// No description provided for @projectAiApprovalPrompt.
  ///
  /// In en, this message translates to:
  /// **'Project approval prompt'**
  String get projectAiApprovalPrompt;

  /// No description provided for @projectAiApprovalPromptHint.
  ///
  /// In en, this message translates to:
  /// **'Add approval guidance for this project'**
  String get projectAiApprovalPromptHint;

  /// No description provided for @alwaysAllowedCommands.
  ///
  /// In en, this message translates to:
  /// **'Always allowed commands'**
  String get alwaysAllowedCommands;

  /// No description provided for @alwaysAllow.
  ///
  /// In en, this message translates to:
  /// **'Always allow'**
  String get alwaysAllow;

  /// No description provided for @autoApprovalAiReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'AI recommends your review'**
  String get autoApprovalAiReviewTitle;

  /// No description provided for @autoApprovalRiskThresholdTitle.
  ///
  /// In en, this message translates to:
  /// **'Risk exceeds the automatic approval limit'**
  String get autoApprovalRiskThresholdTitle;

  /// No description provided for @autoApprovalHardBlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Blocked by a safety rule'**
  String get autoApprovalHardBlockTitle;

  /// No description provided for @autoApprovalReviewFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic review was unavailable'**
  String get autoApprovalReviewFailedTitle;

  /// No description provided for @autoApprovalHardBlockReason.
  ///
  /// In en, this message translates to:
  /// **'This command affects a protected or project-external resource, so it needs your confirmation.'**
  String get autoApprovalHardBlockReason;

  /// No description provided for @autoApprovalReviewFailedReason.
  ///
  /// In en, this message translates to:
  /// **'The approval model could not complete its review, so this request was sent to you instead.'**
  String get autoApprovalReviewFailedReason;

  /// No description provided for @projectApprovalSettingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Project approval settings saved'**
  String get projectApprovalSettingsSaved;

  /// No description provided for @riskLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get riskLow;

  /// No description provided for @riskMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get riskMedium;

  /// No description provided for @riskHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get riskHigh;

  /// No description provided for @autoSpeakReplies.
  ///
  /// In en, this message translates to:
  /// **'Auto-play agent replies'**
  String get autoSpeakReplies;

  /// No description provided for @autoSpeakRepliesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start playback automatically after the AI reply finishes'**
  String get autoSpeakRepliesSubtitle;

  /// No description provided for @speechPlaybackPrompt.
  ///
  /// In en, this message translates to:
  /// **'Optimize replies for speech playback'**
  String get speechPlaybackPrompt;

  /// No description provided for @trimAsrSilence.
  ///
  /// In en, this message translates to:
  /// **'Trim silence before upload'**
  String get trimAsrSilence;

  /// No description provided for @trimAsrSilenceHelp.
  ///
  /// In en, this message translates to:
  /// **'Detect speech locally for live recognition and recorded transcription. Keep short pauses and send about one second of silence at longer pauses.'**
  String get trimAsrSilenceHelp;

  /// No description provided for @speechPlaybackPromptSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When a reply will be spoken aloud, ask the agent to avoid hard-to-read-aloud content unless you explicitly request it.'**
  String get speechPlaybackPromptSubtitle;

  /// No description provided for @compressReplies.
  ///
  /// In en, this message translates to:
  /// **'Compress AI replies'**
  String get compressReplies;

  /// No description provided for @compressRepliesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'When enabled, new sessions ask the AI to summarize what it did briefly'**
  String get compressRepliesSubtitle;

  /// No description provided for @compressReplyMaxChars.
  ///
  /// In en, this message translates to:
  /// **'Compressed reply max chars'**
  String get compressReplyMaxChars;

  /// No description provided for @settingsReplyLimitValue.
  ///
  /// In en, this message translates to:
  /// **'{count} characters'**
  String settingsReplyLimitValue(int count);

  /// No description provided for @settingsReplyLimitInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a positive whole number.'**
  String get settingsReplyLimitInvalid;

  /// No description provided for @settingsSaved.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get settingsSaved;

  /// No description provided for @connectingBridge.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connectingBridge;

  /// No description provided for @settingsReconnectBridge.
  ///
  /// In en, this message translates to:
  /// **'Reconnect to Bridge'**
  String get settingsReconnectBridge;

  /// No description provided for @settingsSavedBridgeConnected.
  ///
  /// In en, this message translates to:
  /// **'Settings saved. Connected to Bridge.'**
  String get settingsSavedBridgeConnected;

  /// No description provided for @settingsSavedBridgeAuthorizationRequired.
  ///
  /// In en, this message translates to:
  /// **'Bridge URL saved. Authorize this device on the home screen.'**
  String get settingsSavedBridgeAuthorizationRequired;

  /// No description provided for @settingsSavedBridgeConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'Bridge URL saved, but the connection failed: {error}'**
  String settingsSavedBridgeConnectionFailed(Object error);

  /// No description provided for @bridgeConnectionTimedOut.
  ///
  /// In en, this message translates to:
  /// **'Connection timed out. Check the Bridge URL and your network, then save to retry.'**
  String get bridgeConnectionTimedOut;

  /// No description provided for @settingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save settings: {error}'**
  String settingsSaveFailed(Object error);

  /// No description provided for @alreadyLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'Already up to date: {version}'**
  String alreadyLatestVersion(Object version);

  /// No description provided for @newVersionFound.
  ///
  /// In en, this message translates to:
  /// **'New version {versionName}'**
  String newVersionFound(Object versionName);

  /// No description provided for @targetVersionReady.
  ///
  /// In en, this message translates to:
  /// **'Version {versionName} is ready'**
  String targetVersionReady(Object versionName);

  /// No description provided for @targetVersionNotFound.
  ///
  /// In en, this message translates to:
  /// **'Version {version} could not be found or downloaded'**
  String targetVersionNotFound(Object version);

  /// No description provided for @targetVersionDowngradeWarning.
  ///
  /// In en, this message translates to:
  /// **'If this is an older version than the one currently installed, Android may block the install as a downgrade.'**
  String get targetVersionDowngradeWarning;

  /// No description provided for @currentVersion.
  ///
  /// In en, this message translates to:
  /// **'Current version: {version}'**
  String currentVersion(Object version);

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @downloadingUpdate.
  ///
  /// In en, this message translates to:
  /// **'Downloading update'**
  String get downloadingUpdate;

  /// No description provided for @downloadedBytes.
  ///
  /// In en, this message translates to:
  /// **'Downloaded {received}'**
  String downloadedBytes(Object received);

  /// No description provided for @downloadProgress.
  ///
  /// In en, this message translates to:
  /// **'{received} / {total}'**
  String downloadProgress(Object received, Object total);

  /// No description provided for @homeManageByProject.
  ///
  /// In en, this message translates to:
  /// **'Manage Codex by project'**
  String get homeManageByProject;

  /// No description provided for @homeBridgeAddress.
  ///
  /// In en, this message translates to:
  /// **'Current Bridge: {address}'**
  String homeBridgeAddress(Object address);

  /// No description provided for @homeIntro.
  ///
  /// In en, this message translates to:
  /// **'Open a project first, then choose an existing session or start a new Codex session under that project.'**
  String get homeIntro;

  /// No description provided for @projectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projectsTitle;

  /// No description provided for @selectProject.
  ///
  /// In en, this message translates to:
  /// **'Select project'**
  String get selectProject;

  /// No description provided for @createProject.
  ///
  /// In en, this message translates to:
  /// **'Create project'**
  String get createProject;

  /// No description provided for @createNewProject.
  ///
  /// In en, this message translates to:
  /// **'Create new project'**
  String get createNewProject;

  /// No description provided for @newProject.
  ///
  /// In en, this message translates to:
  /// **'New project'**
  String get newProject;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @changeBridge.
  ///
  /// In en, this message translates to:
  /// **'Change Bridge'**
  String get changeBridge;

  /// No description provided for @editMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get editMessage;

  /// No description provided for @withdrawMessage.
  ///
  /// In en, this message translates to:
  /// **'Withdraw'**
  String get withdrawMessage;

  /// No description provided for @removeMessage.
  ///
  /// In en, this message translates to:
  /// **'Remove message'**
  String get removeMessage;

  /// No description provided for @projectCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sessions'**
  String projectCount(int count);

  /// No description provided for @sessionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sessions'**
  String sessionCount(int count);

  /// No description provided for @projectsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} projects'**
  String projectsCount(int count);

  /// No description provided for @projectUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String projectUpdatedAt(Object time);

  /// No description provided for @loadProjectsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load projects: {error}'**
  String loadProjectsFailed(Object error);

  /// No description provided for @noProjectsYet.
  ///
  /// In en, this message translates to:
  /// **'No projects yet'**
  String get noProjectsYet;

  /// No description provided for @noProjectsHelp.
  ///
  /// In en, this message translates to:
  /// **'Create a project first, fill in the local code directory, then start or resume a Codex session inside it.'**
  String get noProjectsHelp;

  /// No description provided for @projectName.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get projectName;

  /// No description provided for @localPath.
  ///
  /// In en, this message translates to:
  /// **'Local directory path'**
  String get localPath;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @projectIntro.
  ///
  /// In en, this message translates to:
  /// **'Open any session to continue the existing context, or create a new Codex session under this project.'**
  String get projectIntro;

  /// No description provided for @homePrompt.
  ///
  /// In en, this message translates to:
  /// **'Remote agent cockpit'**
  String get homePrompt;

  /// No description provided for @homeCreateProjectHint.
  ///
  /// In en, this message translates to:
  /// **'Add local codebase'**
  String get homeCreateProjectHint;

  /// No description provided for @homeBrowseProjects.
  ///
  /// In en, this message translates to:
  /// **'Browse all'**
  String get homeBrowseProjects;

  /// No description provided for @searchSessions.
  ///
  /// In en, this message translates to:
  /// **'Search session title or summary'**
  String get searchSessions;

  /// No description provided for @searchProjects.
  ///
  /// In en, this message translates to:
  /// **'Search project name or path'**
  String get searchProjects;

  /// No description provided for @noSearchResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'No matches found'**
  String get noSearchResultsTitle;

  /// No description provided for @noSearchResultsBody.
  ///
  /// In en, this message translates to:
  /// **'Try a different project name, path, session title, or summary.'**
  String get noSearchResultsBody;

  /// No description provided for @themeSection.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeSection;

  /// No description provided for @themeFollowSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get themeFollowSystem;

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

  /// No description provided for @sessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get sessionsTitle;

  /// No description provided for @recentSessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent sessions'**
  String get recentSessionsTitle;

  /// No description provided for @loadSessionsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load sessions: {error}'**
  String loadSessionsFailed(Object error);

  /// No description provided for @sessionUpdatedAtWithAgent.
  ///
  /// In en, this message translates to:
  /// **'{agent} · Updated {time}'**
  String sessionUpdatedAtWithAgent(Object agent, Object time);

  /// No description provided for @forkedFromSession.
  ///
  /// In en, this message translates to:
  /// **'Forked from {source}'**
  String forkedFromSession(Object source);

  /// No description provided for @loadMoreSessions.
  ///
  /// In en, this message translates to:
  /// **'Load more ({count})'**
  String loadMoreSessions(int count);

  /// Label for loading more recent sessions without showing a count.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMoreSessionsLabel;

  /// No description provided for @newSession.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get newSession;

  /// No description provided for @sessionStatusIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get sessionStatusIdle;

  /// No description provided for @sessionStatusRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get sessionStatusRunning;

  /// No description provided for @sessionStatusAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get sessionStatusAwaitingApproval;

  /// No description provided for @sessionStatusInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Interrupted'**
  String get sessionStatusInterrupted;

  /// No description provided for @sessionStatusWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get sessionStatusWaiting;

  /// No description provided for @sessionStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get sessionStatusFailed;

  /// No description provided for @noSessionsYet.
  ///
  /// In en, this message translates to:
  /// **'No sessions in this project yet'**
  String get noSessionsYet;

  /// No description provided for @noSessionsHelp.
  ///
  /// In en, this message translates to:
  /// **'After starting a Codex session, you can return to this project and reopen the same conversation later.'**
  String get noSessionsHelp;

  /// No description provided for @noSessionsMatched.
  ///
  /// In en, this message translates to:
  /// **'No matching sessions. Try a different keyword.'**
  String get noSessionsMatched;

  /// No description provided for @sessionTitleOptional.
  ///
  /// In en, this message translates to:
  /// **'Session title (optional)'**
  String get sessionTitleOptional;

  /// No description provided for @agentLabel.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get agentLabel;

  /// No description provided for @agentInstalledStatus.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get agentInstalledStatus;

  /// No description provided for @agentNotInstalledStatus.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get agentNotInstalledStatus;

  /// No description provided for @installAgent.
  ///
  /// In en, this message translates to:
  /// **'Install agent'**
  String get installAgent;

  /// No description provided for @installingAgent.
  ///
  /// In en, this message translates to:
  /// **'Installing...'**
  String get installingAgent;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @creatingSession.
  ///
  /// In en, this message translates to:
  /// **'Creating session...'**
  String get creatingSession;

  /// No description provided for @waitingApprovalProcessing.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval processing...'**
  String get waitingApprovalProcessing;

  /// No description provided for @waitingApprovalListening.
  ///
  /// In en, this message translates to:
  /// **'Listening for approval...'**
  String get waitingApprovalListening;

  /// No description provided for @connectHeader.
  ///
  /// In en, this message translates to:
  /// **'Connect Bridge'**
  String get connectHeader;

  /// No description provided for @connectPrompt.
  ///
  /// In en, this message translates to:
  /// **'Connect your Bridge to get started.'**
  String get connectPrompt;

  /// No description provided for @connectWelcomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Omni Code'**
  String get connectWelcomeTitle;

  /// No description provided for @connectWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Run the Bridge service on your computer, then authorize this device to open projects and continue sessions.'**
  String get connectWelcomeBody;

  /// No description provided for @connectDesktopWelcomeBody.
  ///
  /// In en, this message translates to:
  /// **'Install Bridge on this computer, or connect to a Bridge that is already running.'**
  String get connectDesktopWelcomeBody;

  /// No description provided for @connectExistingBridgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to an existing Bridge'**
  String get connectExistingBridgeTitle;

  /// No description provided for @connectExistingBridgeBody.
  ///
  /// In en, this message translates to:
  /// **'Enter the address of a Bridge running on this or another computer, then authorize this device.'**
  String get connectExistingBridgeBody;

  /// No description provided for @localBridgeTitle.
  ///
  /// In en, this message translates to:
  /// **'Run Bridge on this computer'**
  String get localBridgeTitle;

  /// No description provided for @localBridgeBody.
  ///
  /// In en, this message translates to:
  /// **'Download, install, start, and connect in one click. Bridge starts automatically when you sign in and keeps running after you close the client.'**
  String get localBridgeBody;

  /// No description provided for @localBridgeInstallAction.
  ///
  /// In en, this message translates to:
  /// **'Install and enable auto-start'**
  String get localBridgeInstallAction;

  /// No description provided for @localBridgeChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking this computer…'**
  String get localBridgeChecking;

  /// No description provided for @localBridgeDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading Bridge…'**
  String get localBridgeDownloading;

  /// No description provided for @localBridgeInstalling.
  ///
  /// In en, this message translates to:
  /// **'Verifying and installing…'**
  String get localBridgeInstalling;

  /// No description provided for @localBridgeConfiguring.
  ///
  /// In en, this message translates to:
  /// **'Configuring auto-start…'**
  String get localBridgeConfiguring;

  /// No description provided for @localBridgeStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting Bridge…'**
  String get localBridgeStarting;

  /// No description provided for @localBridgeAuthorizing.
  ///
  /// In en, this message translates to:
  /// **'Authorizing and connecting…'**
  String get localBridgeAuthorizing;

  /// No description provided for @localBridgeExistingError.
  ///
  /// In en, this message translates to:
  /// **'A service is already using local port 8787. Use “Connect to an existing Bridge” below to avoid a duplicate installation.'**
  String get localBridgeExistingError;

  /// No description provided for @localBridgeIncompatibleError.
  ///
  /// In en, this message translates to:
  /// **'This Bridge version is incompatible with the client. Update Bridge to a compatible release, or continue with Agent.'**
  String get localBridgeIncompatibleError;

  /// No description provided for @localBridgeNoCompatibleRelease.
  ///
  /// In en, this message translates to:
  /// **'GitHub has no Bridge release that meets the minimum version requirement of {version}.'**
  String localBridgeNoCompatibleRelease(String version);

  /// No description provided for @localBridgeVersionCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the installed Bridge version using --version.'**
  String get localBridgeVersionCheckFailed;

  /// No description provided for @localBridgeVersionTooOld.
  ///
  /// In en, this message translates to:
  /// **'The installed Bridge is older than {version}. Update Bridge and try again.'**
  String localBridgeVersionTooOld(String version);

  /// No description provided for @localBridgeWorkspaceAgentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The running Bridge does not support the /workspace-agent endpoint. Restart Bridge if you have already updated it.'**
  String get localBridgeWorkspaceAgentUnavailable;

  /// No description provided for @localBridgeDownloadError.
  ///
  /// In en, this message translates to:
  /// **'Could not download a Bridge release for this computer. Check your connection to GitHub and retry.'**
  String get localBridgeDownloadError;

  /// No description provided for @localBridgeVerifyError.
  ///
  /// In en, this message translates to:
  /// **'The download failed verification or has no checksum and was not run. Retry the download.'**
  String get localBridgeVerifyError;

  /// No description provided for @localBridgeInstallError.
  ///
  /// In en, this message translates to:
  /// **'Installation did not finish. Check your home directory permissions and system compatibility, then retry.'**
  String get localBridgeInstallError;

  /// No description provided for @localBridgeStartupError.
  ///
  /// In en, this message translates to:
  /// **'Bridge has not started successfully. Check the logs in .omni-code-bridge in your home directory and startup permissions, then retry.'**
  String get localBridgeStartupError;

  /// No description provided for @localBridgeAuthError.
  ///
  /// In en, this message translates to:
  /// **'Bridge is installed, but local authorization did not finish. Retry or use “Connect to an existing Bridge”.'**
  String get localBridgeAuthError;

  /// No description provided for @localBridgeUnsupportedError.
  ///
  /// In en, this message translates to:
  /// **'Automatic installation is not supported on this system or processor. Connect to an existing Bridge.'**
  String get localBridgeUnsupportedError;

  /// No description provided for @localBridgeBusyError.
  ///
  /// In en, this message translates to:
  /// **'Another window is installing Bridge. Wait for it to finish, then retry.'**
  String get localBridgeBusyError;

  /// No description provided for @bridgeAgentContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue with Agent'**
  String get bridgeAgentContinue;

  /// No description provided for @bridgeAgentTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent-assisted Bridge setup'**
  String get bridgeAgentTitle;

  /// No description provided for @bridgeAgentIntro.
  ///
  /// In en, this message translates to:
  /// **'Use your configured model to analyze the failure and local diagnostics and help finish installation. Repair commands are shown for you to run before they execute.'**
  String get bridgeAgentIntro;

  /// No description provided for @bridgeAgentConfigureModel.
  ///
  /// In en, this message translates to:
  /// **'Configure assistant model'**
  String get bridgeAgentConfigureModel;

  /// No description provided for @bridgeAgentSaveAndContinue.
  ///
  /// In en, this message translates to:
  /// **'Save and continue'**
  String get bridgeAgentSaveAndContinue;

  /// No description provided for @bridgeAgentInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Enter an HTTP or HTTPS API address without credentials, query parameters, or fragments.'**
  String get bridgeAgentInvalidUrl;

  /// No description provided for @bridgeAgentChooseModel.
  ///
  /// In en, this message translates to:
  /// **'Choose assistant model'**
  String get bridgeAgentChooseModel;

  /// No description provided for @bridgeAgentInitialRequest.
  ///
  /// In en, this message translates to:
  /// **'Analyze the failed installation. Help me install and start the local Bridge, enable startup at sign-in, and connect this desktop client.'**
  String get bridgeAgentInitialRequest;

  /// No description provided for @bridgeAgentModelRequired.
  ///
  /// In en, this message translates to:
  /// **'No usable model is configured. Enter the API address, credentials, and a specific model. Setup assistance continues after you save.'**
  String get bridgeAgentModelRequired;

  /// No description provided for @bridgeAgentSaveError.
  ///
  /// In en, this message translates to:
  /// **'Could not save the model configuration. Check local settings storage permissions and retry.'**
  String get bridgeAgentSaveError;

  /// No description provided for @bridgeAgentAuthError.
  ///
  /// In en, this message translates to:
  /// **'The model endpoint rejected the request. Check the API key, account permissions, and API format.'**
  String get bridgeAgentAuthError;

  /// No description provided for @bridgeAgentRateLimit.
  ///
  /// In en, this message translates to:
  /// **'The model endpoint is rate limited. Retry later or choose another model.'**
  String get bridgeAgentRateLimit;

  /// No description provided for @bridgeAgentTurnLimit.
  ///
  /// In en, this message translates to:
  /// **'This turn reached the automatic step limit. Add more information to continue with the agent.'**
  String get bridgeAgentTurnLimit;

  /// No description provided for @bridgeAgentRequestError.
  ///
  /// In en, this message translates to:
  /// **'The model request did not finish. Check your connection, API address, model name, and API format, then retry.'**
  String get bridgeAgentRequestError;

  /// No description provided for @bridgeAgentRunCommand.
  ///
  /// In en, this message translates to:
  /// **'Run this command'**
  String get bridgeAgentRunCommand;

  /// No description provided for @bridgeAgentDeclineCommand.
  ///
  /// In en, this message translates to:
  /// **'Do not run'**
  String get bridgeAgentDeclineCommand;

  /// No description provided for @bridgeAgentMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Add environment details or tell the agent what to do next…'**
  String get bridgeAgentMessageHint;

  /// No description provided for @bridgeAgentActionDone.
  ///
  /// In en, this message translates to:
  /// **'The local action finished.'**
  String get bridgeAgentActionDone;

  /// No description provided for @bridgeAgentCommandSkipped.
  ///
  /// In en, this message translates to:
  /// **'Command skipped. The agent will consider another approach.'**
  String get bridgeAgentCommandSkipped;

  /// No description provided for @bridgeAgentActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The local action did not finish. The agent will use the failure details to continue.'**
  String get bridgeAgentActionFailed;

  /// No description provided for @connectBridgeHint.
  ///
  /// In en, this message translates to:
  /// **'Use your computer IP if the phone is on the same LAN.'**
  String get connectBridgeHint;

  /// No description provided for @connectDownloadTitle.
  ///
  /// In en, this message translates to:
  /// **'Download Bridge service'**
  String get connectDownloadTitle;

  /// No description provided for @connectDownloadBody.
  ///
  /// In en, this message translates to:
  /// **'Get the service from GitHub on the computer that hosts your local projects.'**
  String get connectDownloadBody;

  /// No description provided for @connectDownloadRepo.
  ///
  /// In en, this message translates to:
  /// **'github.com/omni-stream-ai/omni-code-bridge'**
  String get connectDownloadRepo;

  /// No description provided for @authorizeThisDevice.
  ///
  /// In en, this message translates to:
  /// **'Authorize this device'**
  String get authorizeThisDevice;

  /// No description provided for @connectNextStep.
  ///
  /// In en, this message translates to:
  /// **'Next: approval screen'**
  String get connectNextStep;

  /// No description provided for @backToWelcome.
  ///
  /// In en, this message translates to:
  /// **'Back to welcome'**
  String get backToWelcome;

  /// No description provided for @waitingApprovalHeader.
  ///
  /// In en, this message translates to:
  /// **'Authorization'**
  String get waitingApprovalHeader;

  /// No description provided for @waitingApprovalHeaderSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Approve this device on your Bridge host.'**
  String get waitingApprovalHeaderSubtitle;

  /// No description provided for @turnPausedWaiting.
  ///
  /// In en, this message translates to:
  /// **'This turn is paused and waiting for follow-up results...'**
  String get turnPausedWaiting;

  /// No description provided for @speechReadyStatus.
  ///
  /// In en, this message translates to:
  /// **'Voice transcription ready'**
  String get speechReadyStatus;

  /// No description provided for @waitingProcessApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting to process approval...'**
  String get waitingProcessApproval;

  /// No description provided for @stopReply.
  ///
  /// In en, this message translates to:
  /// **'Stop reply'**
  String get stopReply;

  /// No description provided for @sessionStopPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the stop to be confirmed'**
  String get sessionStopPending;

  /// No description provided for @sessionStopRejected.
  ///
  /// In en, this message translates to:
  /// **'Could not stop this turn'**
  String get sessionStopRejected;

  /// No description provided for @sessionReplyRecordIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some of the execution record may be missing'**
  String get sessionReplyRecordIncomplete;

  /// No description provided for @openVisualization.
  ///
  /// In en, this message translates to:
  /// **'Open visualization'**
  String get openVisualization;

  /// No description provided for @sessionCompletedWithoutFinalReply.
  ///
  /// In en, this message translates to:
  /// **'Completed without a final reply'**
  String get sessionCompletedWithoutFinalReply;

  /// No description provided for @sessionAnswerPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your answer to be confirmed'**
  String get sessionAnswerPending;

  /// No description provided for @sessionAnswerRejected.
  ///
  /// In en, this message translates to:
  /// **'The answer was not accepted'**
  String get sessionAnswerRejected;

  /// No description provided for @sessionTerminalBusy.
  ///
  /// In en, this message translates to:
  /// **'This session is open in the terminal'**
  String get sessionTerminalBusy;

  /// No description provided for @sessionTerminalBusyDetail.
  ///
  /// In en, this message translates to:
  /// **'Input unlocks when the terminal closes this session.'**
  String get sessionTerminalBusyDetail;

  /// No description provided for @sessionFork.
  ///
  /// In en, this message translates to:
  /// **'Fork'**
  String get sessionFork;

  /// No description provided for @sessionForkFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not fork this session: {error}'**
  String sessionForkFailed(String error);

  /// No description provided for @messageInputHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a task, for example: Help me inspect why the latest build failed'**
  String get messageInputHint;

  /// No description provided for @stopVoice.
  ///
  /// In en, this message translates to:
  /// **'Stop voice'**
  String get stopVoice;

  /// No description provided for @voiceInput.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get voiceInput;

  /// No description provided for @keyboardInput.
  ///
  /// In en, this message translates to:
  /// **'Keyboard input'**
  String get keyboardInput;

  /// No description provided for @voiceHoldToTalk.
  ///
  /// In en, this message translates to:
  /// **'Hold to talk'**
  String get voiceHoldToTalk;

  /// No description provided for @voiceHoldRecording.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get voiceHoldRecording;

  /// No description provided for @voiceHoldSlideUpHint.
  ///
  /// In en, this message translates to:
  /// **'Slide up for text or cancel'**
  String get voiceHoldSlideUpHint;

  /// No description provided for @voiceHoldReleaseHint.
  ///
  /// In en, this message translates to:
  /// **'Release left for text, right to cancel'**
  String get voiceHoldReleaseHint;

  /// No description provided for @voiceHoldReleaseToText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get voiceHoldReleaseToText;

  /// No description provided for @voiceHoldReleaseCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get voiceHoldReleaseCancel;

  /// No description provided for @voiceChatTitle.
  ///
  /// In en, this message translates to:
  /// **'Voice chat'**
  String get voiceChatTitle;

  /// No description provided for @callModeListening.
  ///
  /// In en, this message translates to:
  /// **'Go ahead, I\'m listening'**
  String get callModeListening;

  /// No description provided for @callModePreparingListening.
  ///
  /// In en, this message translates to:
  /// **'Preparing microphone'**
  String get callModePreparingListening;

  /// No description provided for @callModeSpeaking.
  ///
  /// In en, this message translates to:
  /// **'Replying out loud'**
  String get callModeSpeaking;

  /// No description provided for @callModeWorking.
  ///
  /// In en, this message translates to:
  /// **'Thinking through your request'**
  String get callModeWorking;

  /// No description provided for @callModeIdleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Speak naturally. I will listen, send, and read the reply back.'**
  String get callModeIdleSubtitle;

  /// No description provided for @callModePreparingListeningLabel.
  ///
  /// In en, this message translates to:
  /// **'Preparing to listen'**
  String get callModePreparingListeningLabel;

  /// No description provided for @callModePreparingListeningDetail.
  ///
  /// In en, this message translates to:
  /// **'Microphone and speech recognition are starting. Speech may not be captured yet.'**
  String get callModePreparingListeningDetail;

  /// No description provided for @callModeListeningReadyLabel.
  ///
  /// In en, this message translates to:
  /// **'Listening now'**
  String get callModeListeningReadyLabel;

  /// No description provided for @callModeListeningReadyDetail.
  ///
  /// In en, this message translates to:
  /// **'Start speaking whenever you\'re ready. Live transcription will show up here.'**
  String get callModeListeningReadyDetail;

  /// No description provided for @callModeWaitingWakeWordLabel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for wake word'**
  String get callModeWaitingWakeWordLabel;

  /// No description provided for @callModeWaitingWakeWordDetail.
  ///
  /// In en, this message translates to:
  /// **'Put the configured wake word at the start or end of the utterance. Middle matches are ignored.'**
  String get callModeWaitingWakeWordDetail;

  /// No description provided for @callModeWakeWordDetectedLabel.
  ///
  /// In en, this message translates to:
  /// **'Wake word detected'**
  String get callModeWakeWordDetectedLabel;

  /// No description provided for @callModeWakeWordDetectedDetail.
  ///
  /// In en, this message translates to:
  /// **'I am listening. The next utterance will be captured and sent.'**
  String get callModeWakeWordDetectedDetail;

  /// No description provided for @callModeWakeWordAck.
  ///
  /// In en, this message translates to:
  /// **'I am listening'**
  String get callModeWakeWordAck;

  /// No description provided for @callModeCommandAccepted.
  ///
  /// In en, this message translates to:
  /// **'Let me think'**
  String get callModeCommandAccepted;

  /// No description provided for @callModeRejectedSpeakerTranscript.
  ///
  /// In en, this message translates to:
  /// **'{transcript} (not selected speaker)'**
  String callModeRejectedSpeakerTranscript(String transcript);

  /// No description provided for @callModeRejectedWakeWordTranscript.
  ///
  /// In en, this message translates to:
  /// **'{transcript} (wake word not matched)'**
  String callModeRejectedWakeWordTranscript(String transcript);

  /// No description provided for @callModeSpeechDetectedLabel.
  ///
  /// In en, this message translates to:
  /// **'Speech detected'**
  String get callModeSpeechDetectedLabel;

  /// No description provided for @callModeSpeechDetectedDetail.
  ///
  /// In en, this message translates to:
  /// **'Keep talking naturally. The current utterance is still being captured.'**
  String get callModeSpeechDetectedDetail;

  /// No description provided for @callModeWaitingForPauseLabel.
  ///
  /// In en, this message translates to:
  /// **'Waiting for you to finish'**
  String get callModeWaitingForPauseLabel;

  /// No description provided for @callModeWaitingForPauseDetail.
  ///
  /// In en, this message translates to:
  /// **'After a short pause, this utterance will be sent automatically.'**
  String get callModeWaitingForPauseDetail;

  /// No description provided for @callModeOpenChatHistory.
  ///
  /// In en, this message translates to:
  /// **'Open chat history'**
  String get callModeOpenChatHistory;

  /// No description provided for @showCallModeSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Show subtitles'**
  String get showCallModeSubtitles;

  /// No description provided for @hideCallModeSubtitles.
  ///
  /// In en, this message translates to:
  /// **'Hide subtitles'**
  String get hideCallModeSubtitles;

  /// No description provided for @startCallMode.
  ///
  /// In en, this message translates to:
  /// **'Start call mode'**
  String get startCallMode;

  /// No description provided for @stopCallMode.
  ///
  /// In en, this message translates to:
  /// **'Stop call mode'**
  String get stopCallMode;

  /// No description provided for @callModeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Call mode is unavailable until speech services finish initializing.'**
  String get callModeUnavailable;

  /// No description provided for @callModeRequiresStreamingAsr.
  ///
  /// In en, this message translates to:
  /// **'Call mode requires Omni Bridge Local or a realtime ASR plugin.'**
  String get callModeRequiresStreamingAsr;

  /// No description provided for @callModeSection.
  ///
  /// In en, this message translates to:
  /// **'Call settings'**
  String get callModeSection;

  /// No description provided for @callModeAllowInterruptionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Allow speaking over replies'**
  String get callModeAllowInterruptionsLabel;

  /// No description provided for @callModeAllowInterruptionsHelp.
  ///
  /// In en, this message translates to:
  /// **'When enabled, speaking again during call mode will stop the current spoken reply and take over the turn.'**
  String get callModeAllowInterruptionsHelp;

  /// No description provided for @callModeSpeechPauseLabel.
  ///
  /// In en, this message translates to:
  /// **'Speech pause detection'**
  String get callModeSpeechPauseLabel;

  /// No description provided for @callModeSpeechPauseHelp.
  ///
  /// In en, this message translates to:
  /// **'How many milliseconds of silence to wait before sending the current utterance. Recommended range: 600-2400 ms.'**
  String get callModeSpeechPauseHelp;

  /// No description provided for @callModeSpeechPauseRangeError.
  ///
  /// In en, this message translates to:
  /// **'Enter a value from {min} to {max} ms.'**
  String callModeSpeechPauseRangeError(int min, int max);

  /// No description provided for @callModeSpeechPauseBridgeOnlyHint.
  ///
  /// In en, this message translates to:
  /// **'This pause setting currently applies precisely to Omni Bridge Local realtime call mode. Other ASR providers may keep their own built-in pause behavior.'**
  String get callModeSpeechPauseBridgeOnlyHint;

  /// No description provided for @callModeWakeWordLabel.
  ///
  /// In en, this message translates to:
  /// **'Require wake word'**
  String get callModeWakeWordLabel;

  /// No description provided for @callModeWakeWordHelp.
  ///
  /// In en, this message translates to:
  /// **'When enabled, Omni Bridge Local uses its local keyword detector before accepting realtime speech. Unsupported phrases are rejected with a setup error.'**
  String get callModeWakeWordHelp;

  /// No description provided for @callModeWakeWordsLabel.
  ///
  /// In en, this message translates to:
  /// **'Wake words'**
  String get callModeWakeWordsLabel;

  /// No description provided for @callModeWakeWordsHelp.
  ///
  /// In en, this message translates to:
  /// **'Separate multiple phrases with commas. English phrases and numbered pinyin such as ou1 mi3 are converted to model tokens. Direct Chinese characters are not supported.'**
  String get callModeWakeWordsHelp;

  /// No description provided for @callModeWakeWordsEmptyError.
  ///
  /// In en, this message translates to:
  /// **'Enter at least one wake word.'**
  String get callModeWakeWordsEmptyError;

  /// No description provided for @callModeWakeWordsUnsupportedError.
  ///
  /// In en, this message translates to:
  /// **'\"{wakeWord}\" is not supported by the local wake-word model. Use an English phrase, numbered pinyin, or model token sequence such as \"{example}\".'**
  String callModeWakeWordsUnsupportedError(String wakeWord, String example);

  /// No description provided for @callModeWakeWordModelUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The current speech model does not support wake words. Wake word detection has been automatically disabled.'**
  String get callModeWakeWordModelUnsupported;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @imageAttachment.
  ///
  /// In en, this message translates to:
  /// **'Upload file or image'**
  String get imageAttachment;

  /// No description provided for @previewImage.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get previewImage;

  /// No description provided for @imagePreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Image preview'**
  String get imagePreviewTitle;

  /// No description provided for @imagePreviewLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load image preview'**
  String get imagePreviewLoadFailed;

  /// No description provided for @imagePreviewBgDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get imagePreviewBgDark;

  /// No description provided for @imagePreviewBgLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get imagePreviewBgLight;

  /// No description provided for @imagePreviewBgChecker.
  ///
  /// In en, this message translates to:
  /// **'Checker'**
  String get imagePreviewBgChecker;

  /// No description provided for @agentAwaitingPermission.
  ///
  /// In en, this message translates to:
  /// **'{agent} is waiting for permission'**
  String agentAwaitingPermission(Object agent);

  /// No description provided for @desktopOnlyApproval.
  ///
  /// In en, this message translates to:
  /// **'This request can currently only be handled on desktop.'**
  String get desktopOnlyApproval;

  /// No description provided for @approve.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get approve;

  /// No description provided for @approveForSession.
  ///
  /// In en, this message translates to:
  /// **'Allow for this session'**
  String get approveForSession;

  /// No description provided for @reject.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get reject;

  /// No description provided for @processing.
  ///
  /// In en, this message translates to:
  /// **'Processing...'**
  String get processing;

  /// No description provided for @toolActivity.
  ///
  /// In en, this message translates to:
  /// **'Tool activity'**
  String get toolActivity;

  /// No description provided for @working.
  ///
  /// In en, this message translates to:
  /// **'Working...'**
  String get working;

  /// No description provided for @stopPlayback.
  ///
  /// In en, this message translates to:
  /// **'Stop playback'**
  String get stopPlayback;

  /// No description provided for @playback.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get playback;

  /// No description provided for @createSessionFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create session: {error}'**
  String createSessionFailed(Object error);

  /// No description provided for @loadMessagesFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load messages: {error}'**
  String loadMessagesFailed(Object error);

  /// No description provided for @restoreSessionFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to restore session: {error}'**
  String restoreSessionFailed(Object error);

  /// No description provided for @approvalSubmitFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to submit approval: {error}'**
  String approvalSubmitFailed(Object error);

  /// No description provided for @approvalAccepted.
  ///
  /// In en, this message translates to:
  /// **'Approval granted'**
  String get approvalAccepted;

  /// No description provided for @approvalAcceptedForSession.
  ///
  /// In en, this message translates to:
  /// **'Similar future requests are allowed in this session'**
  String get approvalAcceptedForSession;

  /// No description provided for @approvalAlwaysAllow.
  ///
  /// In en, this message translates to:
  /// **'This kind of request is always allowed'**
  String get approvalAlwaysAllow;

  /// No description provided for @approvalRejected.
  ///
  /// In en, this message translates to:
  /// **'Approval rejected'**
  String get approvalRejected;

  /// No description provided for @approvalCancelled.
  ///
  /// In en, this message translates to:
  /// **'Approval cancelled'**
  String get approvalCancelled;

  /// No description provided for @microphonePermissionMissing.
  ///
  /// In en, this message translates to:
  /// **'This device does not have microphone permission'**
  String get microphonePermissionMissing;

  /// No description provided for @recordingInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Recording init timed out or failed: {error}'**
  String recordingInitFailed(Object error);

  /// No description provided for @ttsFailed.
  ///
  /// In en, this message translates to:
  /// **'TTS failed: {error}'**
  String ttsFailed(Object error);

  /// No description provided for @ttsAudioLinkUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The speech service did not return a usable audio link. Try generating the audio again.'**
  String get ttsAudioLinkUnavailable;

  /// No description provided for @ttsAudioDataMissing.
  ///
  /// In en, this message translates to:
  /// **'The speech service did not return audio data. Try generating the audio again.'**
  String get ttsAudioDataMissing;

  /// No description provided for @doubaoTtsVoiceResourceMismatch.
  ///
  /// In en, this message translates to:
  /// **'This voice ID does not match the selected model. Enter a voice ID supported by that model in the Doubao Speech settings.'**
  String get doubaoTtsVoiceResourceMismatch;

  /// No description provided for @ttsAudioDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not download the generated audio (HTTP {statusCode}). Try generating it again.'**
  String ttsAudioDownloadFailed(int statusCode);

  /// No description provided for @ttsInitFailed.
  ///
  /// In en, this message translates to:
  /// **'TTS init timed out or failed: {error}'**
  String ttsInitFailed(Object error);

  /// No description provided for @reinitializingRecording.
  ///
  /// In en, this message translates to:
  /// **'Reinitializing recording...'**
  String get reinitializingRecording;

  /// No description provided for @recordingInProgress.
  ///
  /// In en, this message translates to:
  /// **'Recording. Tap once to stop and transcribe...'**
  String get recordingInProgress;

  /// No description provided for @startRecordingFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start recording: {error}'**
  String startRecordingFailed(Object error);

  /// No description provided for @stopRecordingFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to stop recording: {error}'**
  String stopRecordingFailed(Object error);

  /// No description provided for @uploadingAudio.
  ///
  /// In en, this message translates to:
  /// **'Uploading audio and transcribing...'**
  String get uploadingAudio;

  /// No description provided for @recordingFileMissing.
  ///
  /// In en, this message translates to:
  /// **'No recording file was produced'**
  String get recordingFileMissing;

  /// No description provided for @voiceTranscriptionComplete.
  ///
  /// In en, this message translates to:
  /// **'Voice transcription complete'**
  String get voiceTranscriptionComplete;

  /// No description provided for @voiceTranscriptionFailed.
  ///
  /// In en, this message translates to:
  /// **'Voice transcription failed: {error}'**
  String voiceTranscriptionFailed(Object error);

  /// No description provided for @voiceTokenPlanStreamingUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Token Plan does not support streaming speech recognition yet. Use non-realtime transcription in the Qwen Speech settings instead.'**
  String get voiceTokenPlanStreamingUnsupported;

  /// No description provided for @voiceHarnessMcpStreamingUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The Harness MCP benefit only covers text-to-speech. Use Token Plan or the Workspace API for streaming recognition.'**
  String get voiceHarnessMcpStreamingUnsupported;

  /// No description provided for @voiceHarnessMcpAsrUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The Harness MCP benefit only covers text-to-speech. Switch to Token Plan or the Workspace API for recorded-speech transcription.'**
  String get voiceHarnessMcpAsrUnsupported;

  /// No description provided for @voiceHarnessMcpKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'The Harness MCP benefit requires an API key starting with sk-. sk-sp- keys are not supported.'**
  String get voiceHarnessMcpKeyRequired;

  /// No description provided for @voiceMcpApiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Fill in a DashScope API key starting with sk- in the Qwen Speech plugin first.'**
  String get voiceMcpApiKeyRequired;

  /// No description provided for @voiceMcpFailed.
  ///
  /// In en, this message translates to:
  /// **'MCP speech request failed: {error}'**
  String voiceMcpFailed(Object error);

  /// No description provided for @reinitializingTts.
  ///
  /// In en, this message translates to:
  /// **'Reinitializing TTS...'**
  String get reinitializingTts;

  /// No description provided for @requestingTts.
  ///
  /// In en, this message translates to:
  /// **'Requesting TTS playback...'**
  String get requestingTts;

  /// No description provided for @ttsPlaybackFailed.
  ///
  /// In en, this message translates to:
  /// **'TTS playback failed: {error}'**
  String ttsPlaybackFailed(Object error);

  /// No description provided for @sessionStillCreating.
  ///
  /// In en, this message translates to:
  /// **'The session is still being created. Please wait.'**
  String get sessionStillCreating;

  /// No description provided for @sessionStillRunning.
  ///
  /// In en, this message translates to:
  /// **'This session is still processing. Wait for this turn to finish before sending again.'**
  String get sessionStillRunning;

  /// No description provided for @messageInputRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter text or use voice recognition first'**
  String get messageInputRequired;

  /// No description provided for @sendFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed: {error}'**
  String sendFailed(Object error);

  /// No description provided for @replyStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped this reply'**
  String get replyStopped;

  /// No description provided for @allToolActivity.
  ///
  /// In en, this message translates to:
  /// **'All tool activity'**
  String get allToolActivity;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @minimizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Minimize window'**
  String get minimizeWindow;

  /// No description provided for @maximizeWindow.
  ///
  /// In en, this message translates to:
  /// **'Maximize window'**
  String get maximizeWindow;

  /// No description provided for @restoreWindow.
  ///
  /// In en, this message translates to:
  /// **'Restore window'**
  String get restoreWindow;

  /// No description provided for @toolActivityDetail.
  ///
  /// In en, this message translates to:
  /// **'Tool activity detail'**
  String get toolActivityDetail;

  /// No description provided for @detailType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get detailType;

  /// No description provided for @detailPhase.
  ///
  /// In en, this message translates to:
  /// **'Phase'**
  String get detailPhase;

  /// No description provided for @detailContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get detailContent;

  /// No description provided for @detailItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get detailItems;

  /// No description provided for @detailExtra.
  ///
  /// In en, this message translates to:
  /// **'Extra'**
  String get detailExtra;

  /// No description provided for @detailRawContent.
  ///
  /// In en, this message translates to:
  /// **'Raw content'**
  String get detailRawContent;

  /// No description provided for @toolKindCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get toolKindCommand;

  /// No description provided for @toolKindFile.
  ///
  /// In en, this message translates to:
  /// **'File change'**
  String get toolKindFile;

  /// No description provided for @toolKindTodo.
  ///
  /// In en, this message translates to:
  /// **'Todo'**
  String get toolKindTodo;

  /// No description provided for @toolKindPlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get toolKindPlan;

  /// No description provided for @toolKindSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get toolKindSearch;

  /// No description provided for @toolKindFetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch'**
  String get toolKindFetch;

  /// No description provided for @toolKindReasoning.
  ///
  /// In en, this message translates to:
  /// **'Reasoning'**
  String get toolKindReasoning;

  /// No description provided for @toolKindThread.
  ///
  /// In en, this message translates to:
  /// **'Thread status'**
  String get toolKindThread;

  /// No description provided for @toolKindTurn.
  ///
  /// In en, this message translates to:
  /// **'Turn status'**
  String get toolKindTurn;

  /// No description provided for @toolKindApproval.
  ///
  /// In en, this message translates to:
  /// **'Approval'**
  String get toolKindApproval;

  /// No description provided for @toolKindDebug.
  ///
  /// In en, this message translates to:
  /// **'Debug event'**
  String get toolKindDebug;

  /// No description provided for @toolPrimaryCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get toolPrimaryCommand;

  /// No description provided for @toolSecondaryResult.
  ///
  /// In en, this message translates to:
  /// **'Result'**
  String get toolSecondaryResult;

  /// No description provided for @toolExitCode.
  ///
  /// In en, this message translates to:
  /// **'Exit code {code}'**
  String toolExitCode(Object code);

  /// No description provided for @toolPrimaryFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get toolPrimaryFile;

  /// No description provided for @toolSecondaryOtherFiles.
  ///
  /// In en, this message translates to:
  /// **'Other files'**
  String get toolSecondaryOtherFiles;

  /// No description provided for @toolMoreFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} more files not expanded'**
  String toolMoreFiles(Object count);

  /// No description provided for @toolPrimaryTodoItems.
  ///
  /// In en, this message translates to:
  /// **'Items'**
  String get toolPrimaryTodoItems;

  /// No description provided for @toolSecondaryOtherItems.
  ///
  /// In en, this message translates to:
  /// **'Other items'**
  String get toolSecondaryOtherItems;

  /// No description provided for @toolPrimarySteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get toolPrimarySteps;

  /// No description provided for @toolSecondaryOtherSteps.
  ///
  /// In en, this message translates to:
  /// **'Other steps'**
  String get toolSecondaryOtherSteps;

  /// No description provided for @toolPrimaryIdentifier.
  ///
  /// In en, this message translates to:
  /// **'Identifier'**
  String get toolPrimaryIdentifier;

  /// No description provided for @toolSecondaryDetail.
  ///
  /// In en, this message translates to:
  /// **'Detail'**
  String get toolSecondaryDetail;

  /// No description provided for @phaseRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get phaseRunning;

  /// No description provided for @phaseCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get phaseCompleted;

  /// No description provided for @phaseStarted.
  ///
  /// In en, this message translates to:
  /// **'Started'**
  String get phaseStarted;

  /// No description provided for @draftPending.
  ///
  /// In en, this message translates to:
  /// **'Pending sync'**
  String get draftPending;

  /// No description provided for @draftQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get draftQueued;

  /// No description provided for @sendToCurrentTurn.
  ///
  /// In en, this message translates to:
  /// **'Add to current reply'**
  String get sendToCurrentTurn;

  /// No description provided for @steeringAwaitingConfirmation.
  ///
  /// In en, this message translates to:
  /// **'Addition awaiting confirmation'**
  String get steeringAwaitingConfirmation;

  /// No description provided for @steeringNotAccepted.
  ///
  /// In en, this message translates to:
  /// **'Addition was not delivered'**
  String get steeringNotAccepted;

  /// No description provided for @steeringQueueInstead.
  ///
  /// In en, this message translates to:
  /// **'Send as next turn'**
  String get steeringQueueInstead;

  /// No description provided for @draftQueuedDescription.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the agent to receive this message'**
  String get draftQueuedDescription;

  /// No description provided for @draftFailed.
  ///
  /// In en, this message translates to:
  /// **'Send failed, tap to retry'**
  String get draftFailed;

  /// No description provided for @whisperApiKeyRequired.
  ///
  /// In en, this message translates to:
  /// **'Fill in the Whisper/OpenAI API key in settings first'**
  String get whisperApiKeyRequired;

  /// No description provided for @whisperAsrRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Whisper ASR request failed ({statusCode}): {body}'**
  String whisperAsrRequestFailed(Object statusCode, Object body);

  /// No description provided for @whisperAsrMissingText.
  ///
  /// In en, this message translates to:
  /// **'Whisper ASR response is missing text'**
  String get whisperAsrMissingText;

  /// No description provided for @updateManifestUrlRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the manifest URL first'**
  String get updateManifestUrlRequired;

  /// No description provided for @updateManifestUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'Manifest URL is invalid'**
  String get updateManifestUrlInvalid;

  /// No description provided for @updateCheckHttpFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed: HTTP {statusCode}'**
  String updateCheckHttpFailed(Object statusCode);

  /// No description provided for @updateManifestMustBeJson.
  ///
  /// In en, this message translates to:
  /// **'Update manifest must be a JSON object'**
  String get updateManifestMustBeJson;

  /// No description provided for @updateCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Update check failed: {error}'**
  String updateCheckFailed(Object error);

  /// No description provided for @apkUrlInvalid.
  ///
  /// In en, this message translates to:
  /// **'APK download URL is invalid'**
  String get apkUrlInvalid;

  /// No description provided for @apkDownloadIncomplete.
  ///
  /// In en, this message translates to:
  /// **'The update download is incomplete. Download it again.'**
  String get apkDownloadIncomplete;

  /// No description provided for @apkInstallerOpened.
  ///
  /// In en, this message translates to:
  /// **'Download complete. Finish installing in Android’s system installer.'**
  String get apkInstallerOpened;

  /// No description provided for @apkDownloadHttpFailed.
  ///
  /// In en, this message translates to:
  /// **'APK download failed: HTTP {statusCode}'**
  String apkDownloadHttpFailed(Object statusCode);

  /// No description provided for @cannotOpenInstaller.
  ///
  /// In en, this message translates to:
  /// **'Unable to open system installer'**
  String get cannotOpenInstaller;

  /// No description provided for @apkInstallPermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Allow Omni Code to install apps in Android settings, then retry using the downloaded update.'**
  String get apkInstallPermissionRequired;

  /// No description provided for @apkInvalidPackage.
  ///
  /// In en, this message translates to:
  /// **'The downloaded package could not be read or belongs to another app.'**
  String get apkInvalidPackage;

  /// No description provided for @updateManifestMissingVersionName.
  ///
  /// In en, this message translates to:
  /// **'Update manifest is missing version_name'**
  String get updateManifestMissingVersionName;

  /// No description provided for @updateManifestInvalidVersionCode.
  ///
  /// In en, this message translates to:
  /// **'Update manifest version_code is invalid'**
  String get updateManifestInvalidVersionCode;

  /// No description provided for @updateManifestMissingApkUrl.
  ///
  /// In en, this message translates to:
  /// **'Update manifest is missing apk_url or apk_urls'**
  String get updateManifestMissingApkUrl;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @waitingApprovalTitle.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get waitingApprovalTitle;

  /// No description provided for @waitingApprovalBody.
  ///
  /// In en, this message translates to:
  /// **'Approve this request on the Bridge host. The app continues automatically after approval.'**
  String get waitingApprovalBody;

  /// No description provided for @waitingApprovalInstallHint.
  ///
  /// In en, this message translates to:
  /// **'If the Bridge service is not running yet, download it from GitHub and start it first.'**
  String get waitingApprovalInstallHint;

  /// No description provided for @waitingApprovalDownloadBridge.
  ///
  /// In en, this message translates to:
  /// **'Download Bridge service on GitHub'**
  String get waitingApprovalDownloadBridge;

  /// No description provided for @waitingApprovalRunCommand.
  ///
  /// In en, this message translates to:
  /// **'Run this command on the Bridge host:'**
  String get waitingApprovalRunCommand;

  /// No description provided for @waitingApprovalRequestAgain.
  ///
  /// In en, this message translates to:
  /// **'Request again'**
  String get waitingApprovalRequestAgain;

  /// No description provided for @voiceInputInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Voice input init timed out or failed: {error}'**
  String voiceInputInitFailed(Object error);

  /// No description provided for @startVoiceInputFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to start voice input: {error}'**
  String startVoiceInputFailed(Object error);

  /// No description provided for @stopVoiceInputFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to stop voice input: {error}'**
  String stopVoiceInputFailed(Object error);

  /// No description provided for @voiceInputInProgress.
  ///
  /// In en, this message translates to:
  /// **'Listening. Tap once to stop and transcribe...'**
  String get voiceInputInProgress;

  /// No description provided for @reinitializingVoiceInput.
  ///
  /// In en, this message translates to:
  /// **'Reinitializing voice input...'**
  String get reinitializingVoiceInput;

  /// No description provided for @voiceTranscriptionNoResult.
  ///
  /// In en, this message translates to:
  /// **'No speech was recognized'**
  String get voiceTranscriptionNoResult;

  /// No description provided for @speechSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get speechSystem;

  /// No description provided for @omniBridgeLocal.
  ///
  /// In en, this message translates to:
  /// **'Omni Bridge Local'**
  String get omniBridgeLocal;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @refreshing.
  ///
  /// In en, this message translates to:
  /// **'Refreshing...'**
  String get refreshing;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @speechSystemPreferredHelp.
  ///
  /// In en, this message translates to:
  /// **'System is used by default when available. Switch to cloud providers if you need a fallback.'**
  String get speechSystemPreferredHelp;

  /// No description provided for @systemTtsUnavailableOnLinux.
  ///
  /// In en, this message translates to:
  /// **'Linux system TTS requires speech-dispatcher (spd-say) or espeak-ng. Install one and retry, or switch to a cloud provider.'**
  String get systemTtsUnavailableOnLinux;

  /// No description provided for @systemAsrUnavailableOnLinux.
  ///
  /// In en, this message translates to:
  /// **'System ASR is not available on Linux yet. Choose a cloud provider to enable voice input.'**
  String get systemAsrUnavailableOnLinux;

  /// No description provided for @systemAsrMacosPermissionHint.
  ///
  /// In en, this message translates to:
  /// **'System ASR on macOS requires microphone and speech recognition permissions.'**
  String get systemAsrMacosPermissionHint;

  /// No description provided for @systemSpeechUnavailable.
  ///
  /// In en, this message translates to:
  /// **'System speech is unavailable on this device. Switch providers in Settings to use cloud speech.'**
  String get systemSpeechUnavailable;

  /// No description provided for @localBridgeSpeechSection.
  ///
  /// In en, this message translates to:
  /// **'Local Bridge Speech'**
  String get localBridgeSpeechSection;

  /// No description provided for @localBridgeModelsSection.
  ///
  /// In en, this message translates to:
  /// **'Local Bridge Models'**
  String get localBridgeModelsSection;

  /// No description provided for @localBridgeSpeechIntro.
  ///
  /// In en, this message translates to:
  /// **'Use the local Bridge to run offline ASR, TTS, VAD, and model downloads on your own machine.'**
  String get localBridgeSpeechIntro;

  /// No description provided for @localBridgeModelsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Local Bridge model status has not loaded yet.'**
  String get localBridgeModelsUnavailable;

  /// No description provided for @bridgeDetails.
  ///
  /// In en, this message translates to:
  /// **'Bridge details'**
  String get bridgeDetails;

  /// No description provided for @localBridgeModelRoot.
  ///
  /// In en, this message translates to:
  /// **'Model root'**
  String get localBridgeModelRoot;

  /// No description provided for @localBridgeDownloadTasksSection.
  ///
  /// In en, this message translates to:
  /// **'Download tasks'**
  String get localBridgeDownloadTasksSection;

  /// No description provided for @localBridgeTtsVoiceLabel.
  ///
  /// In en, this message translates to:
  /// **'TTS voice'**
  String get localBridgeTtsVoiceLabel;

  /// No description provided for @localBridgeTtsVoiceField.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get localBridgeTtsVoiceField;

  /// No description provided for @localBridgeTtsVoiceHelp.
  ///
  /// In en, this message translates to:
  /// **'Used for local Bridge reply playback, auto-play, and call mode spoken replies.'**
  String get localBridgeTtsVoiceHelp;

  /// No description provided for @localBridgeTtsStreamingLabel.
  ///
  /// In en, this message translates to:
  /// **'Stream Bridge Local TTS'**
  String get localBridgeTtsStreamingLabel;

  /// No description provided for @localBridgeTtsStreamingHelp.
  ///
  /// In en, this message translates to:
  /// **'Starts playback while the local Bridge is still generating speech. Disable this if you prefer full audio to be generated before playback begins.'**
  String get localBridgeTtsStreamingHelp;

  /// No description provided for @localBridgeTtsVoiceOption.
  ///
  /// In en, this message translates to:
  /// **'Voice {voice}'**
  String localBridgeTtsVoiceOption(Object voice);

  /// No description provided for @localBridgeTtsVoiceDefault.
  ///
  /// In en, this message translates to:
  /// **'Voice {voice} (Default)'**
  String localBridgeTtsVoiceDefault(Object voice);

  /// No description provided for @localBridgeTtsNamedVoiceDefault.
  ///
  /// In en, this message translates to:
  /// **'{voice} (Default)'**
  String localBridgeTtsNamedVoiceDefault(Object voice);

  /// No description provided for @localBridgeTtsVoiceId.
  ///
  /// In en, this message translates to:
  /// **'ID {voice}'**
  String localBridgeTtsVoiceId(Object voice);

  /// No description provided for @speechVoiceLanguageChinese.
  ///
  /// In en, this message translates to:
  /// **'Chinese'**
  String get speechVoiceLanguageChinese;

  /// No description provided for @speechVoiceLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get speechVoiceLanguageEnglish;

  /// No description provided for @speechVoiceLanguageChineseEnglish.
  ///
  /// In en, this message translates to:
  /// **'Chinese + English'**
  String get speechVoiceLanguageChineseEnglish;

  /// No description provided for @speechVoiceLanguageJapanese.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get speechVoiceLanguageJapanese;

  /// No description provided for @speechVoiceLanguageSpanish.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get speechVoiceLanguageSpanish;

  /// No description provided for @speechVoiceLanguageFrench.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get speechVoiceLanguageFrench;

  /// No description provided for @speechVoiceLanguageHindi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get speechVoiceLanguageHindi;

  /// No description provided for @speechVoiceLanguageItalian.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get speechVoiceLanguageItalian;

  /// No description provided for @speechVoiceLanguagePortugueseBr.
  ///
  /// In en, this message translates to:
  /// **'Portuguese (BR)'**
  String get speechVoiceLanguagePortugueseBr;

  /// No description provided for @speechVoiceLanguageUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown language'**
  String get speechVoiceLanguageUnknown;

  /// No description provided for @speechVoiceAccentAmericanEnglish.
  ///
  /// In en, this message translates to:
  /// **'American English'**
  String get speechVoiceAccentAmericanEnglish;

  /// No description provided for @speechVoiceAccentBritishEnglish.
  ///
  /// In en, this message translates to:
  /// **'British English'**
  String get speechVoiceAccentBritishEnglish;

  /// No description provided for @speechVoiceAccentBrazilianPortuguese.
  ///
  /// In en, this message translates to:
  /// **'Brazilian Portuguese'**
  String get speechVoiceAccentBrazilianPortuguese;

  /// No description provided for @speechVoiceGenderFemale.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get speechVoiceGenderFemale;

  /// No description provided for @speechVoiceGenderMale.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get speechVoiceGenderMale;

  /// No description provided for @bridgeLocalTtsHelp.
  ///
  /// In en, this message translates to:
  /// **'Uses the bridge-local /v1/audio/speech endpoint and the selected TTS model below.'**
  String get bridgeLocalTtsHelp;

  /// No description provided for @bridgeLocalAsrHelp.
  ///
  /// In en, this message translates to:
  /// **'Uses the bridge-local /v1/audio/transcriptions endpoint for recorded voice input.'**
  String get bridgeLocalAsrHelp;

  /// No description provided for @speechNotSelected.
  ///
  /// In en, this message translates to:
  /// **'Not selected'**
  String get speechNotSelected;

  /// No description provided for @speechInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get speechInstalled;

  /// No description provided for @speechNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get speechNotInstalled;

  /// No description provided for @speechDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get speechDownload;

  /// No description provided for @speechDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading...'**
  String get speechDownloading;

  /// No description provided for @speechDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get speechDelete;

  /// No description provided for @speechInstalledModels.
  ///
  /// In en, this message translates to:
  /// **'Installed models'**
  String get speechInstalledModels;

  /// No description provided for @speechNoInstalledModels.
  ///
  /// In en, this message translates to:
  /// **'No installed models yet.'**
  String get speechNoInstalledModels;

  /// No description provided for @speechModelKindAsr.
  ///
  /// In en, this message translates to:
  /// **'ASR'**
  String get speechModelKindAsr;

  /// No description provided for @speechModelKindTts.
  ///
  /// In en, this message translates to:
  /// **'TTS'**
  String get speechModelKindTts;

  /// No description provided for @speechModelKindVad.
  ///
  /// In en, this message translates to:
  /// **'VAD'**
  String get speechModelKindVad;

  /// No description provided for @speechRuntimeStreaming.
  ///
  /// In en, this message translates to:
  /// **'Streaming'**
  String get speechRuntimeStreaming;

  /// No description provided for @speechRuntimeOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get speechRuntimeOffline;

  /// No description provided for @speechProfileBatchAsrTitle.
  ///
  /// In en, this message translates to:
  /// **'Batch ASR'**
  String get speechProfileBatchAsrTitle;

  /// No description provided for @speechProfileRealtimeAsrTitle.
  ///
  /// In en, this message translates to:
  /// **'Realtime ASR'**
  String get speechProfileRealtimeAsrTitle;

  /// No description provided for @speechProfileTtsTitle.
  ///
  /// In en, this message translates to:
  /// **'TTS'**
  String get speechProfileTtsTitle;

  /// No description provided for @speechDownloadStatusQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get speechDownloadStatusQueued;

  /// No description provided for @speechDownloadStatusDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get speechDownloadStatusDownloading;

  /// No description provided for @speechDownloadStatusExtracting.
  ///
  /// In en, this message translates to:
  /// **'Extracting'**
  String get speechDownloadStatusExtracting;

  /// No description provided for @speechDownloadStatusVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying'**
  String get speechDownloadStatusVerifying;

  /// No description provided for @speechDownloadStatusCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get speechDownloadStatusCompleted;

  /// No description provided for @speechDownloadStatusFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get speechDownloadStatusFailed;

  /// No description provided for @speechActiveDownloadsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 active download} other{{count} active downloads}}'**
  String speechActiveDownloadsCount(int count);

  /// No description provided for @speechDownloadProgressPercent.
  ///
  /// In en, this message translates to:
  /// **'{percent}% complete'**
  String speechDownloadProgressPercent(int percent);

  /// No description provided for @speechLocalModelsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to load local speech models: {error}'**
  String speechLocalModelsLoadFailed(Object error);

  /// No description provided for @speechModelDownloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed for {modelId}: {error}'**
  String speechModelDownloadFailed(Object modelId, Object error);

  /// No description provided for @appDownloadSection.
  ///
  /// In en, this message translates to:
  /// **'App Download'**
  String get appDownloadSection;

  /// No description provided for @appDownloadHelp.
  ///
  /// In en, this message translates to:
  /// **'Download the latest release from GitHub.'**
  String get appDownloadHelp;

  /// No description provided for @openGithubReleases.
  ///
  /// In en, this message translates to:
  /// **'Open GitHub Releases'**
  String get openGithubReleases;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out and reauthorize?'**
  String get signOutConfirmTitle;

  /// No description provided for @signOutConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This clears the current device authorization and returns you to the welcome screen. You will need to reconnect Bridge and authorize this device again.'**
  String get signOutConfirmBody;

  /// No description provided for @sessionFailedGeneric.
  ///
  /// In en, this message translates to:
  /// **'Session failed'**
  String get sessionFailedGeneric;

  /// No description provided for @modelProvidersSection.
  ///
  /// In en, this message translates to:
  /// **'MODEL PROVIDERS'**
  String get modelProvidersSection;

  /// No description provided for @modelProvidersHelp.
  ///
  /// In en, this message translates to:
  /// **'Configure LLM providers for agents'**
  String get modelProvidersHelp;

  /// No description provided for @addProvider.
  ///
  /// In en, this message translates to:
  /// **'Add Provider'**
  String get addProvider;

  /// No description provided for @editProvider.
  ///
  /// In en, this message translates to:
  /// **'Edit Provider'**
  String get editProvider;

  /// No description provided for @deleteProvider.
  ///
  /// In en, this message translates to:
  /// **'Delete Provider'**
  String get deleteProvider;

  /// No description provided for @providerName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get providerName;

  /// No description provided for @providerNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. My OpenAI'**
  String get providerNameHint;

  /// No description provided for @providerBaseUrl.
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get providerBaseUrl;

  /// No description provided for @providerBaseUrlHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. https://api.openai.com/v1'**
  String get providerBaseUrlHint;

  /// No description provided for @providerApiKey.
  ///
  /// In en, this message translates to:
  /// **'API Key'**
  String get providerApiKey;

  /// No description provided for @providerModel.
  ///
  /// In en, this message translates to:
  /// **'Model (required)'**
  String get providerModel;

  /// No description provided for @providerModelHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a model ID'**
  String get providerModelHint;

  /// No description provided for @providerSelectModel.
  ///
  /// In en, this message translates to:
  /// **'Choose model from API'**
  String get providerSelectModel;

  /// No description provided for @providerSearchModels.
  ///
  /// In en, this message translates to:
  /// **'Search model IDs'**
  String get providerSearchModels;

  /// No description provided for @providerModelsEmpty.
  ///
  /// In en, this message translates to:
  /// **'The provider returned no models. Enter a model ID manually.'**
  String get providerModelsEmpty;

  /// No description provided for @providerModelsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load models. Check the provider settings or enter a model ID manually.'**
  String get providerModelsLoadFailed;

  /// No description provided for @providerModelsNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching models'**
  String get providerModelsNoMatches;

  /// No description provided for @providerFormat.
  ///
  /// In en, this message translates to:
  /// **'API Format'**
  String get providerFormat;

  /// No description provided for @providerEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get providerEnabled;

  /// No description provided for @providerPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get providerPriority;

  /// No description provided for @providerPriorityHelp.
  ///
  /// In en, this message translates to:
  /// **'Lower number = higher priority'**
  String get providerPriorityHelp;

  /// No description provided for @providerAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get providerAuto;

  /// No description provided for @providerDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get providerDefault;

  /// No description provided for @providerOverride.
  ///
  /// In en, this message translates to:
  /// **'Provider Override'**
  String get providerOverride;

  /// No description provided for @noProvidersYet.
  ///
  /// In en, this message translates to:
  /// **'No providers configured'**
  String get noProvidersYet;

  /// No description provided for @noProvidersHelp.
  ///
  /// In en, this message translates to:
  /// **'Add a provider to use custom LLM endpoints'**
  String get noProvidersHelp;

  /// No description provided for @providerSaved.
  ///
  /// In en, this message translates to:
  /// **'Provider saved'**
  String get providerSaved;

  /// No description provided for @providerDeleted.
  ///
  /// In en, this message translates to:
  /// **'Provider deleted'**
  String get providerDeleted;

  /// No description provided for @providerSessionLabel.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get providerSessionLabel;

  /// No description provided for @providerOverrideFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save provider selection'**
  String get providerOverrideFailed;

  /// No description provided for @reasoningEffortDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get reasoningEffortDefault;

  /// No description provided for @reasoningEffortLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get reasoningEffortLow;

  /// No description provided for @reasoningEffortMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get reasoningEffortMedium;

  /// No description provided for @reasoningEffortHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get reasoningEffortHigh;

  /// No description provided for @reasoningEffortXhigh.
  ///
  /// In en, this message translates to:
  /// **'XHigh'**
  String get reasoningEffortXhigh;

  /// No description provided for @reasoningEffortMax.
  ///
  /// In en, this message translates to:
  /// **'Max'**
  String get reasoningEffortMax;

  /// No description provided for @reasoningEffortOverride.
  ///
  /// In en, this message translates to:
  /// **'Reasoning Effort'**
  String get reasoningEffortOverride;

  /// No description provided for @reasoningEffortSessionLabel.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort'**
  String get reasoningEffortSessionLabel;

  /// No description provided for @reasoningEffortOverrideFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save reasoning effort'**
  String get reasoningEffortOverrideFailed;

  /// No description provided for @modelDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get modelDefault;

  /// No description provided for @modelSessionLabel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get modelSessionLabel;

  /// No description provided for @modelOverrideFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save model selection'**
  String get modelOverrideFailed;

  /// No description provided for @copySessionId.
  ///
  /// In en, this message translates to:
  /// **'Copy {agent} ID'**
  String copySessionId(Object agent);

  /// No description provided for @copyResumeCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy resume command'**
  String get copyResumeCommand;

  /// No description provided for @desktopSessionOverview.
  ///
  /// In en, this message translates to:
  /// **'Session overview'**
  String get desktopSessionOverview;

  /// No description provided for @desktopSessionOverviewSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep status, context, and actions visible without leaving the conversation.'**
  String get desktopSessionOverviewSubtitle;

  /// No description provided for @desktopSessionUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get desktopSessionUpdated;

  /// No description provided for @desktopSessionStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get desktopSessionStatus;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @fieldRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required'**
  String get fieldRequired;

  /// No description provided for @unknownRoute.
  ///
  /// In en, this message translates to:
  /// **'Unknown route: {route}'**
  String unknownRoute(Object route);

  /// No description provided for @recentProjectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent projects'**
  String get recentProjectsTitle;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @subtitles.
  ///
  /// In en, this message translates to:
  /// **'Subtitles'**
  String get subtitles;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @hold.
  ///
  /// In en, this message translates to:
  /// **'Hold'**
  String get hold;

  /// No description provided for @microphone.
  ///
  /// In en, this message translates to:
  /// **'Microphone'**
  String get microphone;

  /// No description provided for @end.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get end;

  /// No description provided for @openNavigation.
  ///
  /// In en, this message translates to:
  /// **'Open navigation'**
  String get openNavigation;

  /// No description provided for @providerOrder.
  ///
  /// In en, this message translates to:
  /// **'Provider order'**
  String get providerOrder;

  /// No description provided for @configured.
  ///
  /// In en, this message translates to:
  /// **'Configured'**
  String get configured;

  /// No description provided for @enabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get enabled;

  /// No description provided for @defaultLabel.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultLabel;

  /// No description provided for @none.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get none;

  /// No description provided for @projectDesk.
  ///
  /// In en, this message translates to:
  /// **'Project desk'**
  String get projectDesk;

  /// No description provided for @allSessions.
  ///
  /// In en, this message translates to:
  /// **'All sessions'**
  String get allSessions;

  /// No description provided for @inMotion.
  ///
  /// In en, this message translates to:
  /// **'In motion'**
  String get inMotion;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @projectContext.
  ///
  /// In en, this message translates to:
  /// **'Project context'**
  String get projectContext;

  /// No description provided for @rootPath.
  ///
  /// In en, this message translates to:
  /// **'Root path'**
  String get rootPath;

  /// No description provided for @branch.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get branch;

  /// No description provided for @gitState.
  ///
  /// In en, this message translates to:
  /// **'Git state'**
  String get gitState;

  /// No description provided for @statusMix.
  ///
  /// In en, this message translates to:
  /// **'Status mix'**
  String get statusMix;

  /// No description provided for @approvals.
  ///
  /// In en, this message translates to:
  /// **'Approvals'**
  String get approvals;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @projectNotesNoActiveSessions.
  ///
  /// In en, this message translates to:
  /// **'No active sessions yet. Start a new one to turn this project into a working desk.'**
  String get projectNotesNoActiveSessions;

  /// No description provided for @projectNotesWaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'There are sessions waiting on approval. Review them before starting parallel work.'**
  String get projectNotesWaitingApproval;

  /// No description provided for @projectNotesActiveWork.
  ///
  /// In en, this message translates to:
  /// **'This project has active work in motion. Keep recent sessions concise and easy to scan.'**
  String get projectNotesActiveWork;

  /// No description provided for @projectNotesQuiet.
  ///
  /// In en, this message translates to:
  /// **'The current session mix is quiet. Use this space to restart stalled threads or begin a focused run.'**
  String get projectNotesQuiet;

  /// No description provided for @sessionOptions.
  ///
  /// In en, this message translates to:
  /// **'Session options'**
  String get sessionOptions;

  /// No description provided for @collapseSessionDetails.
  ///
  /// In en, this message translates to:
  /// **'Collapse session details'**
  String get collapseSessionDetails;

  /// No description provided for @customModel.
  ///
  /// In en, this message translates to:
  /// **'Custom model'**
  String get customModel;

  /// No description provided for @files.
  ///
  /// In en, this message translates to:
  /// **'files'**
  String get files;

  /// No description provided for @scrollToLatest.
  ///
  /// In en, this message translates to:
  /// **'Scroll to latest'**
  String get scrollToLatest;

  /// No description provided for @project.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get project;

  /// No description provided for @path.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get path;

  /// No description provided for @gitSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Git snapshot'**
  String get gitSnapshot;

  /// No description provided for @summary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summary;

  /// No description provided for @projectContextUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Project context is unavailable.'**
  String get projectContextUnavailable;

  /// No description provided for @clientId.
  ///
  /// In en, this message translates to:
  /// **'Client ID'**
  String get clientId;

  /// No description provided for @replyBehaviorSection.
  ///
  /// In en, this message translates to:
  /// **'Notifications and replies'**
  String get replyBehaviorSection;

  /// No description provided for @currentVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Current version'**
  String get currentVersionLabel;

  /// No description provided for @updateManifest.
  ///
  /// In en, this message translates to:
  /// **'Update manifest'**
  String get updateManifest;

  /// No description provided for @atAGlance.
  ///
  /// In en, this message translates to:
  /// **'At a glance'**
  String get atAGlance;

  /// No description provided for @workspaceNote.
  ///
  /// In en, this message translates to:
  /// **'Workspace note'**
  String get workspaceNote;

  /// No description provided for @threads.
  ///
  /// In en, this message translates to:
  /// **'Threads'**
  String get threads;

  /// No description provided for @active.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get active;

  /// No description provided for @review.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get review;

  /// No description provided for @newLabel.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get newLabel;

  /// No description provided for @inFocus.
  ///
  /// In en, this message translates to:
  /// **'In focus'**
  String get inFocus;

  /// No description provided for @upNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get upNext;

  /// No description provided for @threadsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} threads'**
  String threadsCount(int count);

  /// No description provided for @nothingUrgentWaiting.
  ///
  /// In en, this message translates to:
  /// **'Nothing urgent is waiting right now.'**
  String get nothingUrgentWaiting;

  /// No description provided for @visibleProjectsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} visible'**
  String visibleProjectsCount(int count);

  /// No description provided for @authorizationNeeded.
  ///
  /// In en, this message translates to:
  /// **'Authorization needed'**
  String get authorizationNeeded;

  /// No description provided for @connectedBridge.
  ///
  /// In en, this message translates to:
  /// **'Connected • {address}'**
  String connectedBridge(Object address);

  /// No description provided for @status.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get status;

  /// No description provided for @collapseStatus.
  ///
  /// In en, this message translates to:
  /// **'Collapse status'**
  String get collapseStatus;

  /// No description provided for @pendingApprovals.
  ///
  /// In en, this message translates to:
  /// **'Pending approvals'**
  String get pendingApprovals;

  /// No description provided for @waitingActionsNeedReview.
  ///
  /// In en, this message translates to:
  /// **'{count} waiting actions need review'**
  String waitingActionsNeedReview(int count);

  /// No description provided for @noApprovalsWaiting.
  ///
  /// In en, this message translates to:
  /// **'No approvals are waiting right now'**
  String get noApprovalsWaiting;

  /// No description provided for @bridgeStatus.
  ///
  /// In en, this message translates to:
  /// **'Bridge status'**
  String get bridgeStatus;

  /// No description provided for @voiceDevice.
  ///
  /// In en, this message translates to:
  /// **'Voice / device'**
  String get voiceDevice;

  /// No description provided for @activeSessionsMicrophoneReady.
  ///
  /// In en, this message translates to:
  /// **'{count} active sessions • microphone ready'**
  String activeSessionsMicrophoneReady(int count);

  /// No description provided for @microphoneReadySystemSpeechAvailable.
  ///
  /// In en, this message translates to:
  /// **'Microphone ready • system speech available'**
  String get microphoneReadySystemSpeechAvailable;

  /// No description provided for @projectsOverview.
  ///
  /// In en, this message translates to:
  /// **'Projects overview'**
  String get projectsOverview;

  /// No description provided for @activeProjectsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} active projects'**
  String activeProjectsCount(int count);

  /// No description provided for @quickActions.
  ///
  /// In en, this message translates to:
  /// **'Quick actions'**
  String get quickActions;

  /// No description provided for @quickActionsBody.
  ///
  /// In en, this message translates to:
  /// **'Open projects or adjust settings'**
  String get quickActionsBody;

  /// No description provided for @pluginManifest.
  ///
  /// In en, this message translates to:
  /// **'Plugin manifest'**
  String get pluginManifest;

  /// No description provided for @importLabel.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get importLabel;

  /// No description provided for @systemDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get systemDefault;

  /// No description provided for @systemDefaultCapabilitySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use the built-in behavior for this capability.'**
  String get systemDefaultCapabilitySubtitle;

  /// No description provided for @chooseSpeechCapabilityProvider.
  ///
  /// In en, this message translates to:
  /// **'Choose system default or pick a plugin for this capability.'**
  String get chooseSpeechCapabilityProvider;

  /// No description provided for @savingPluginSettings.
  ///
  /// In en, this message translates to:
  /// **'Saving plugin settings...'**
  String get savingPluginSettings;

  /// No description provided for @savedToSettings.
  ///
  /// In en, this message translates to:
  /// **'Saved to settings.'**
  String get savedToSettings;

  /// No description provided for @pluginSettingsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to save plugin settings.\n\nRaw error:\n{error}'**
  String pluginSettingsSaveFailed(Object error);

  /// No description provided for @fillRequiredPluginSettings.
  ///
  /// In en, this message translates to:
  /// **'Fill in the required settings below before using this plugin.'**
  String get fillRequiredPluginSettings;

  /// No description provided for @defaultTtsTestText.
  ///
  /// In en, this message translates to:
  /// **'Hello from Omni Code speech settings.'**
  String get defaultTtsTestText;

  /// No description provided for @systemTtsTestUnavailable.
  ///
  /// In en, this message translates to:
  /// **'System TTS test is not available on this platform. Choose a TTS plugin to test playback here.'**
  String get systemTtsTestUnavailable;

  /// No description provided for @startingPlaybackTest.
  ///
  /// In en, this message translates to:
  /// **'Starting playback test...'**
  String get startingPlaybackTest;

  /// No description provided for @playbackStartedSuccessfully.
  ///
  /// In en, this message translates to:
  /// **'Playback started successfully.'**
  String get playbackStartedSuccessfully;

  /// No description provided for @testTts.
  ///
  /// In en, this message translates to:
  /// **'Test TTS'**
  String get testTts;

  /// No description provided for @systemDefaultTtsCannotBeTested.
  ///
  /// In en, this message translates to:
  /// **'System default TTS cannot be tested on this platform.'**
  String get systemDefaultTtsCannotBeTested;

  /// No description provided for @ttsTestUsesCurrentConfiguration.
  ///
  /// In en, this message translates to:
  /// **'TTS test uses your current saved speech configuration.'**
  String get ttsTestUsesCurrentConfiguration;

  /// No description provided for @testText.
  ///
  /// In en, this message translates to:
  /// **'Test text'**
  String get testText;

  /// No description provided for @playing.
  ///
  /// In en, this message translates to:
  /// **'Playing...'**
  String get playing;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @batchAsrAuthOrParameterError.
  ///
  /// In en, this message translates to:
  /// **'Authentication or parameter error. Check that APPID and API Key (Access Token) are correct.\n\nRaw error:\n{error}'**
  String batchAsrAuthOrParameterError(Object error);

  /// No description provided for @batchAsrAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed. Check that the API Key is correct and enabled for this service.\n\nRaw error:\n{error}'**
  String batchAsrAuthenticationFailed(Object error);

  /// No description provided for @batchAsrAccessDenied.
  ///
  /// In en, this message translates to:
  /// **'Access denied. Check that the API Key has permission for the selected Resource ID.\n\nRaw error:\n{error}'**
  String batchAsrAccessDenied(Object error);

  /// No description provided for @microphonePermissionRequired.
  ///
  /// In en, this message translates to:
  /// **'Microphone permission is required.'**
  String get microphonePermissionRequired;

  /// No description provided for @linuxRecordingToolsMissing.
  ///
  /// In en, this message translates to:
  /// **'Linux recording tools are missing or unavailable ({tools}).\nOn Debian or Ubuntu, run {installCommand}. On NixOS, use the Nix package or launch from nix develop. Restart the app and try again.'**
  String linuxRecordingToolsMissing(String tools, String installCommand);

  /// No description provided for @recordingStartedSpeakThenStop.
  ///
  /// In en, this message translates to:
  /// **'Recording started. Speak a short sentence, then stop.'**
  String get recordingStartedSpeakThenStop;

  /// No description provided for @transcribingRecordedAudio.
  ///
  /// In en, this message translates to:
  /// **'Transcribing recorded audio...'**
  String get transcribingRecordedAudio;

  /// No description provided for @transcriptionSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Transcription succeeded.'**
  String get transcriptionSucceeded;

  /// No description provided for @transcriptionSucceededWithText.
  ///
  /// In en, this message translates to:
  /// **'Transcription succeeded: {text}'**
  String transcriptionSucceededWithText(Object text);

  /// No description provided for @testBatchAsr.
  ///
  /// In en, this message translates to:
  /// **'Test Batch ASR'**
  String get testBatchAsr;

  /// No description provided for @batchAsrTestDescription.
  ///
  /// In en, this message translates to:
  /// **'Batch ASR test records a short clip, then transcribes it with your current saved speech configuration.'**
  String get batchAsrTestDescription;

  /// No description provided for @record.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get record;

  /// No description provided for @transcribing.
  ///
  /// In en, this message translates to:
  /// **'Transcribing...'**
  String get transcribing;

  /// No description provided for @stopAndTranscribe.
  ///
  /// In en, this message translates to:
  /// **'Stop & Transcribe'**
  String get stopAndTranscribe;

  /// No description provided for @recordingSpeakThenStop.
  ///
  /// In en, this message translates to:
  /// **'Recording... speak a short sentence, then stop.'**
  String get recordingSpeakThenStop;

  /// No description provided for @realtimeAsrAuthenticationRejected.
  ///
  /// In en, this message translates to:
  /// **'The current service rejected realtime speech authentication. Check the selected plugin credentials, especially API Key and Resource ID.\n\nRaw error:\n{error}'**
  String realtimeAsrAuthenticationRejected(Object error);

  /// No description provided for @realtimeAsrAccessRefused.
  ///
  /// In en, this message translates to:
  /// **'The current service refused realtime speech access. Check that the API Key is enabled for the selected Volcengine speech resource, and that Resource ID exactly matches the purchased duration or concurrent edition.\n\nRaw error:\n{error}'**
  String realtimeAsrAccessRefused(Object error);

  /// No description provided for @realtimeAsrStartFailed.
  ///
  /// In en, this message translates to:
  /// **'The current service could not start realtime speech. This usually means the selected plugin is not exposing a valid realtime websocket endpoint.\n\nRaw error:\n{error}'**
  String realtimeAsrStartFailed(Object error);

  /// No description provided for @startingRealtimeSpeechTest.
  ///
  /// In en, this message translates to:
  /// **'Starting realtime speech test...'**
  String get startingRealtimeSpeechTest;

  /// No description provided for @realtimeTranscriptReceived.
  ///
  /// In en, this message translates to:
  /// **'Realtime transcript received.'**
  String get realtimeTranscriptReceived;

  /// No description provided for @realtimeSpeechComingThrough.
  ///
  /// In en, this message translates to:
  /// **'Realtime speech is coming through.'**
  String get realtimeSpeechComingThrough;

  /// No description provided for @realtimeSpeechComingThroughWithText.
  ///
  /// In en, this message translates to:
  /// **'Realtime speech is coming through: {text}'**
  String realtimeSpeechComingThroughWithText(Object text);

  /// No description provided for @listeningSpeakShortSentence.
  ///
  /// In en, this message translates to:
  /// **'Listening now. Speak a short sentence.'**
  String get listeningSpeakShortSentence;

  /// No description provided for @testRealtimeAsr.
  ///
  /// In en, this message translates to:
  /// **'Test Realtime ASR'**
  String get testRealtimeAsr;

  /// No description provided for @realtimeAsrSystemTestDescription.
  ///
  /// In en, this message translates to:
  /// **'Realtime ASR test uses the current saved system speech input.'**
  String get realtimeAsrSystemTestDescription;

  /// No description provided for @realtimeAsrPluginTestDescription.
  ///
  /// In en, this message translates to:
  /// **'Realtime ASR test uses the current saved plugin configuration.'**
  String get realtimeAsrPluginTestDescription;

  /// No description provided for @starting.
  ///
  /// In en, this message translates to:
  /// **'Starting...'**
  String get starting;

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @use.
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get use;

  /// No description provided for @test.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get test;

  /// No description provided for @uninstall.
  ///
  /// In en, this message translates to:
  /// **'Uninstall'**
  String get uninstall;

  /// No description provided for @install.
  ///
  /// In en, this message translates to:
  /// **'Install'**
  String get install;

  /// No description provided for @getApiKey.
  ///
  /// In en, this message translates to:
  /// **'Get API key'**
  String get getApiKey;

  /// No description provided for @startService.
  ///
  /// In en, this message translates to:
  /// **'Start Service'**
  String get startService;

  /// No description provided for @stopService.
  ///
  /// In en, this message translates to:
  /// **'Stop Service'**
  String get stopService;

  /// No description provided for @sentAsXApiKey.
  ///
  /// In en, this message translates to:
  /// **'Sent using the plugin authentication configuration.'**
  String get sentAsXApiKey;

  /// No description provided for @targetSpeakerOnly.
  ///
  /// In en, this message translates to:
  /// **'Target speaker only'**
  String get targetSpeakerOnly;

  /// No description provided for @speakerName.
  ///
  /// In en, this message translates to:
  /// **'Speaker name'**
  String get speakerName;

  /// No description provided for @myVoice.
  ///
  /// In en, this message translates to:
  /// **'My voice'**
  String get myVoice;

  /// No description provided for @speaker.
  ///
  /// In en, this message translates to:
  /// **'Speaker'**
  String get speaker;

  /// No description provided for @enrollSpeakerBeforeFiltering.
  ///
  /// In en, this message translates to:
  /// **'Enroll a speaker on the bridge before enabling filtering.'**
  String get enrollSpeakerBeforeFiltering;

  /// No description provided for @batchAsrIgnoresUnmatchedSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Batch ASR will ignore speech that does not match the selected voiceprint.'**
  String get batchAsrIgnoresUnmatchedSpeaker;

  /// No description provided for @voiceprintModelInstalled.
  ///
  /// In en, this message translates to:
  /// **'Voiceprint model installed'**
  String get voiceprintModelInstalled;

  /// No description provided for @voiceprintModelRequired.
  ///
  /// In en, this message translates to:
  /// **'Voiceprint model is required'**
  String get voiceprintModelRequired;

  /// No description provided for @savingSpeaker.
  ///
  /// In en, this message translates to:
  /// **'Saving speaker'**
  String get savingSpeaker;

  /// No description provided for @finishEnrollment.
  ///
  /// In en, this message translates to:
  /// **'Finish enrollment'**
  String get finishEnrollment;

  /// No description provided for @recordEnrollmentSample.
  ///
  /// In en, this message translates to:
  /// **'Record enrollment sample'**
  String get recordEnrollmentSample;

  /// No description provided for @speechRoutingSystemDefaultIntro.
  ///
  /// In en, this message translates to:
  /// **'Speech uses the system by default. Install a plugin only for the capabilities that need a custom service.'**
  String get speechRoutingSystemDefaultIntro;

  /// No description provided for @realtimeAsrRouteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Mic streaming, live transcripts, and interrupt detection.'**
  String get realtimeAsrRouteSubtitle;

  /// No description provided for @realtimeAsrRouteFooter.
  ///
  /// In en, this message translates to:
  /// **'Good default for on-device dictation and interruption handling.'**
  String get realtimeAsrRouteFooter;

  /// No description provided for @batchAsrRouteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recorded clips, uploads, and non-realtime recognition.'**
  String get batchAsrRouteSubtitle;

  /// No description provided for @batchAsrRouteFooter.
  ///
  /// In en, this message translates to:
  /// **'Useful for cloud transcription providers or higher-accuracy offline jobs.'**
  String get batchAsrRouteFooter;

  /// No description provided for @ttsRouteSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reply playback, voice output, and spoken call-mode responses.'**
  String get ttsRouteSubtitle;

  /// No description provided for @ttsRouteFooter.
  ///
  /// In en, this message translates to:
  /// **'Use a plugin when you want a cloud voice or a local TTS service.'**
  String get ttsRouteFooter;

  /// No description provided for @systemRealtimeAsrTestUnavailable.
  ///
  /// In en, this message translates to:
  /// **'System realtime ASR cannot be tested on this platform. Choose a realtime ASR plugin to test here.'**
  String get systemRealtimeAsrTestUnavailable;

  /// No description provided for @systemBatchAsrTestUnavailable.
  ///
  /// In en, this message translates to:
  /// **'System default does not provide batch ASR testing. Choose a batch ASR plugin to test transcription here.'**
  String get systemBatchAsrTestUnavailable;

  /// No description provided for @selectedPluginNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'The selected plugin is not installed, so it cannot be tested.'**
  String get selectedPluginNotInstalled;

  /// No description provided for @selectedPluginMissingCapabilityConfig.
  ///
  /// In en, this message translates to:
  /// **'The selected plugin does not expose {capability} configuration, so it cannot be tested.'**
  String selectedPluginMissingCapabilityConfig(Object capability);

  /// No description provided for @expectedTtsEndpoint.
  ///
  /// In en, this message translates to:
  /// **'an OpenAI-compatible TTS endpoint'**
  String get expectedTtsEndpoint;

  /// No description provided for @expectedTranscriptionEndpoint.
  ///
  /// In en, this message translates to:
  /// **'an OpenAI-compatible transcription endpoint'**
  String get expectedTranscriptionEndpoint;

  /// No description provided for @expectedRealtimeWebsocketEndpoint.
  ///
  /// In en, this message translates to:
  /// **'a realtime websocket endpoint'**
  String get expectedRealtimeWebsocketEndpoint;

  /// No description provided for @currentSelectionMissingExpectedEndpoint.
  ///
  /// In en, this message translates to:
  /// **'The current selection does not expose {expected}, so testing is unavailable.'**
  String currentSelectionMissingExpectedEndpoint(Object expected);

  /// No description provided for @currentSelectionMissingRequiredSetting.
  ///
  /// In en, this message translates to:
  /// **'The current selection is missing {setting}, so testing is unavailable.'**
  String currentSelectionMissingRequiredSetting(Object setting);

  /// No description provided for @currentSelectionMissingRealtimeWebsocketUrl.
  ///
  /// In en, this message translates to:
  /// **'The current selection is missing a realtime websocket URL, so testing is unavailable.'**
  String get currentSelectionMissingRealtimeWebsocketUrl;

  /// No description provided for @currentSelectionInvalidRealtimeWebsocketUrl.
  ///
  /// In en, this message translates to:
  /// **'The current selection has an invalid realtime websocket URL, so testing is unavailable.'**
  String get currentSelectionInvalidRealtimeWebsocketUrl;

  /// No description provided for @currentSelectionNonStreamingEndpoint.
  ///
  /// In en, this message translates to:
  /// **'The current selection points to a non-streaming endpoint, so testing is unavailable. Configure a realtime websocket URL first.'**
  String get currentSelectionNonStreamingEndpoint;

  /// No description provided for @installedAndReady.
  ///
  /// In en, this message translates to:
  /// **'Installed and ready to use.'**
  String get installedAndReady;

  /// No description provided for @installBeforeSelectingPlugin.
  ///
  /// In en, this message translates to:
  /// **'Install first before selecting this plugin.'**
  String get installBeforeSelectingPlugin;

  /// No description provided for @fillRequiredPluginSettingsBeforeTesting.
  ///
  /// In en, this message translates to:
  /// **'Fill in the required settings before testing.'**
  String get fillRequiredPluginSettingsBeforeTesting;

  /// No description provided for @commandSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Command succeeded: {command}'**
  String commandSucceeded(Object command);

  /// No description provided for @commandFailed.
  ///
  /// In en, this message translates to:
  /// **'Command failed ({exitCode}): {stderr}'**
  String commandFailed(int exitCode, Object stderr);

  /// No description provided for @missingKey.
  ///
  /// In en, this message translates to:
  /// **'Missing key'**
  String get missingKey;

  /// No description provided for @keySaved.
  ///
  /// In en, this message translates to:
  /// **'Key saved'**
  String get keySaved;

  /// No description provided for @pluginApiKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'{pluginName} · API Key'**
  String pluginApiKeyTitle(Object pluginName);

  /// No description provided for @savePluginSettings.
  ///
  /// In en, this message translates to:
  /// **'Save plugin settings'**
  String get savePluginSettings;

  /// No description provided for @saveAndUse.
  ///
  /// In en, this message translates to:
  /// **'Save and use'**
  String get saveAndUse;

  /// No description provided for @additionalPluginSettings.
  ///
  /// In en, this message translates to:
  /// **'Additional plugin settings'**
  String get additionalPluginSettings;

  /// No description provided for @bridgeErrorWithStatus.
  ///
  /// In en, this message translates to:
  /// **'Bridge error ({status}): {error}'**
  String bridgeErrorWithStatus(Object status, Object error);

  /// No description provided for @noEnrollmentAudioRecorded.
  ///
  /// In en, this message translates to:
  /// **'No enrollment audio was recorded.'**
  String get noEnrollmentAudioRecorded;

  /// No description provided for @defaultSpeakerName.
  ///
  /// In en, this message translates to:
  /// **'Speaker {index}'**
  String defaultSpeakerName(int index);

  /// No description provided for @gitClean.
  ///
  /// In en, this message translates to:
  /// **'clean'**
  String get gitClean;

  /// No description provided for @gitDirty.
  ///
  /// In en, this message translates to:
  /// **'dirty'**
  String get gitDirty;

  /// No description provided for @gitStaged.
  ///
  /// In en, this message translates to:
  /// **'staged'**
  String get gitStaged;

  /// No description provided for @gitChanged.
  ///
  /// In en, this message translates to:
  /// **'changed'**
  String get gitChanged;

  /// No description provided for @gitUntracked.
  ///
  /// In en, this message translates to:
  /// **'untracked'**
  String get gitUntracked;

  /// No description provided for @gitAhead.
  ///
  /// In en, this message translates to:
  /// **'ahead {count}'**
  String gitAhead(int count);

  /// No description provided for @gitBehind.
  ///
  /// In en, this message translates to:
  /// **'behind {count}'**
  String gitBehind(int count);

  /// No description provided for @gitChangedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changed'**
  String gitChangedCount(int count);

  /// No description provided for @gitStagedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} staged'**
  String gitStagedCount(int count);

  /// No description provided for @gitUnstagedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} modified'**
  String gitUnstagedCount(int count);

  /// No description provided for @notificationSound.
  ///
  /// In en, this message translates to:
  /// **'Notification sound'**
  String get notificationSound;

  /// No description provided for @notificationSoundAll.
  ///
  /// In en, this message translates to:
  /// **'All notifications'**
  String get notificationSoundAll;

  /// No description provided for @notificationSoundImportantOnly.
  ///
  /// In en, this message translates to:
  /// **'Important only'**
  String get notificationSoundImportantOnly;

  /// No description provided for @notificationSoundMuted.
  ///
  /// In en, this message translates to:
  /// **'Muted'**
  String get notificationSoundMuted;

  /// No description provided for @errorReportingTitle.
  ///
  /// In en, this message translates to:
  /// **'Error diagnostics'**
  String get errorReportingTitle;

  /// No description provided for @errorReportingDescription.
  ///
  /// In en, this message translates to:
  /// **'Upload anonymous diagnostics when the app encounters an error to help us identify issues and improve stability. Conversations, input text, and credentials are never included.'**
  String get errorReportingDescription;

  /// No description provided for @agentPluginsTitle.
  ///
  /// In en, this message translates to:
  /// **'{agent} marketplace'**
  String agentPluginsTitle(String agent);

  /// No description provided for @agentPluginsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No installed plugins.'**
  String get agentPluginsEmpty;

  /// No description provided for @agentPluginsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Browse the marketplace to find a plugin to install.'**
  String get agentPluginsEmptyBody;

  /// No description provided for @agentPluginsUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Update Bridge to manage these plugins.'**
  String get agentPluginsUnsupported;

  /// No description provided for @agentPluginsPartial.
  ///
  /// In en, this message translates to:
  /// **'Some marketplaces could not be read.'**
  String get agentPluginsPartial;

  /// No description provided for @agentPluginsBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse plugins'**
  String get agentPluginsBrowse;

  /// No description provided for @agentPluginsSearch.
  ///
  /// In en, this message translates to:
  /// **'Search plugins'**
  String get agentPluginsSearch;

  /// No description provided for @agentPluginsMarketSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by name or source'**
  String get agentPluginsMarketSearch;

  /// No description provided for @agentPluginsNoAvailable.
  ///
  /// In en, this message translates to:
  /// **'No matching marketplace plugins.'**
  String get agentPluginsNoAvailable;

  /// No description provided for @agentPluginsMarketEmpty.
  ///
  /// In en, this message translates to:
  /// **'No plugins available to install'**
  String get agentPluginsMarketEmpty;

  /// No description provided for @agentPluginConfirm.
  ///
  /// In en, this message translates to:
  /// **'Apply this change to {plugin} in {agent} on the connected computer. The change applies to the user account.'**
  String agentPluginConfirm(String plugin, String agent);

  /// No description provided for @agentPluginNeedsAuth.
  ///
  /// In en, this message translates to:
  /// **'Finish authorizing this plugin in {agent}.'**
  String agentPluginNeedsAuth(String agent);

  /// No description provided for @agentPluginNativeManagement.
  ///
  /// In en, this message translates to:
  /// **'Managed by {agent}'**
  String agentPluginNativeManagement(String agent);

  /// No description provided for @agentPluginRequestFailed.
  ///
  /// In en, this message translates to:
  /// **'Plugin request failed. {detail}'**
  String agentPluginRequestFailed(String detail);

  /// No description provided for @agentPluginEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get agentPluginEnable;

  /// No description provided for @agentPluginDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get agentPluginDisable;

  /// No description provided for @agentPluginUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get agentPluginUpdate;

  /// No description provided for @agentPluginUserScope.
  ///
  /// In en, this message translates to:
  /// **'User'**
  String get agentPluginUserScope;

  /// No description provided for @agentPluginProjectScope.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get agentPluginProjectScope;

  /// No description provided for @agentPluginLocalScope.
  ///
  /// In en, this message translates to:
  /// **'Local to project'**
  String get agentPluginLocalScope;

  /// No description provided for @agentPluginManagedScope.
  ///
  /// In en, this message translates to:
  /// **'Managed'**
  String get agentPluginManagedScope;

  /// No description provided for @pluginCenterTitle.
  ///
  /// In en, this message translates to:
  /// **'Plugins'**
  String get pluginCenterTitle;

  /// No description provided for @pluginCenterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pluginCenterAll;

  /// No description provided for @pluginCenterVoice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get pluginCenterVoice;

  /// No description provided for @pluginCenterDirectory.
  ///
  /// In en, this message translates to:
  /// **'Plugin directory'**
  String get pluginCenterDirectory;

  /// No description provided for @pluginCenterBack.
  ///
  /// In en, this message translates to:
  /// **'Back to plugins'**
  String get pluginCenterBack;

  /// No description provided for @pluginCenterViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all {count}'**
  String pluginCenterViewAll(int count);

  /// No description provided for @pluginCenterInstalledCount.
  ///
  /// In en, this message translates to:
  /// **'Installed {count}'**
  String pluginCenterInstalledCount(int count);

  /// No description provided for @pluginCenterResultCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 result} other{{count} results}}'**
  String pluginCenterResultCount(int count);

  /// No description provided for @pluginCenterSearchEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Try a shorter keyword or search by plugin name or source.'**
  String get pluginCenterSearchEmptyBody;

  /// No description provided for @pluginCenterSearchIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Some plugins could not be searched ({sources}).'**
  String pluginCenterSearchIncomplete(String sources);

  /// No description provided for @speechPluginsTitle.
  ///
  /// In en, this message translates to:
  /// **'Speech plugins'**
  String get speechPluginsTitle;

  /// No description provided for @speechPluginConfigurationTitle.
  ///
  /// In en, this message translates to:
  /// **'Speech plugin settings'**
  String get speechPluginConfigurationTitle;

  /// No description provided for @speechPluginUseFor.
  ///
  /// In en, this message translates to:
  /// **'Use plugin for'**
  String get speechPluginUseFor;

  /// No description provided for @speechPluginCatalogFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the speech plugin catalog.'**
  String get speechPluginCatalogFailed;

  /// No description provided for @speechPluginInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not install the speech plugin.'**
  String get speechPluginInstallFailed;

  /// No description provided for @pluginUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This plugin is no longer available.'**
  String get pluginUnavailable;

  /// No description provided for @pluginDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get pluginDisabled;

  /// No description provided for @piPluginsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pi plugins'**
  String get piPluginsTitle;

  /// No description provided for @piPluginsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Install and control extensions loaded by Pi sessions'**
  String get piPluginsSubtitle;

  /// No description provided for @piPluginEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Pi plugins installed'**
  String get piPluginEmpty;

  /// No description provided for @piPluginEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Install an extension from a package, link, or file.'**
  String get piPluginEmptyBody;

  /// No description provided for @piPluginAdd.
  ///
  /// In en, this message translates to:
  /// **'Install plugin'**
  String get piPluginAdd;

  /// No description provided for @piPluginSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get piPluginSource;

  /// No description provided for @piPluginSourceNpm.
  ///
  /// In en, this message translates to:
  /// **'npm package'**
  String get piPluginSourceNpm;

  /// No description provided for @piPluginSourceUrl.
  ///
  /// In en, this message translates to:
  /// **'Direct URL'**
  String get piPluginSourceUrl;

  /// No description provided for @piPluginSourceGit.
  ///
  /// In en, this message translates to:
  /// **'Git repository'**
  String get piPluginSourceGit;

  /// No description provided for @piPluginSourceUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload file'**
  String get piPluginSourceUpload;

  /// No description provided for @piPluginSourceLocal.
  ///
  /// In en, this message translates to:
  /// **'Bridge local path'**
  String get piPluginSourceLocal;

  /// No description provided for @piPluginId.
  ///
  /// In en, this message translates to:
  /// **'Plugin ID (optional)'**
  String get piPluginId;

  /// No description provided for @piPluginChecksum.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 (recommended)'**
  String get piPluginChecksum;

  /// No description provided for @piPluginScope.
  ///
  /// In en, this message translates to:
  /// **'Scope'**
  String get piPluginScope;

  /// No description provided for @piPluginGlobal.
  ///
  /// In en, this message translates to:
  /// **'All projects'**
  String get piPluginGlobal;

  /// No description provided for @piPluginSelectProject.
  ///
  /// In en, this message translates to:
  /// **'Select at least one project.'**
  String get piPluginSelectProject;

  /// No description provided for @piPluginInvalidConfig.
  ///
  /// In en, this message translates to:
  /// **'Configuration must be a valid JSON object.'**
  String get piPluginInvalidConfig;

  /// No description provided for @piPluginMissingSource.
  ///
  /// In en, this message translates to:
  /// **'Enter a source or upload a file.'**
  String get piPluginMissingSource;

  /// No description provided for @piPluginTargetChanged.
  ///
  /// In en, this message translates to:
  /// **'The Bridge changed. Review the plugin on the current Bridge and try again.'**
  String get piPluginTargetChanged;

  /// No description provided for @piPluginAlreadyInstalled.
  ///
  /// In en, this message translates to:
  /// **'The original installation succeeded. Close this form and edit the installed plugin to apply your changes.'**
  String get piPluginAlreadyInstalled;

  /// No description provided for @piPluginSelectedProjects.
  ///
  /// In en, this message translates to:
  /// **'Selected projects'**
  String get piPluginSelectedProjects;

  /// No description provided for @piPluginConfig.
  ///
  /// In en, this message translates to:
  /// **'Configuration (JSON)'**
  String get piPluginConfig;

  /// No description provided for @piPluginValidate.
  ///
  /// In en, this message translates to:
  /// **'Validate'**
  String get piPluginValidate;

  /// No description provided for @piPluginValidationFailed.
  ///
  /// In en, this message translates to:
  /// **'Validation failed'**
  String get piPluginValidationFailed;

  /// No description provided for @piPluginLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load Pi plugins: {error}'**
  String piPluginLoadFailed(Object error);

  /// No description provided for @piPluginOperationFailed.
  ///
  /// In en, this message translates to:
  /// **'Plugin operation failed: {error}'**
  String piPluginOperationFailed(Object error);

  /// No description provided for @piPluginPermissionWarning.
  ///
  /// In en, this message translates to:
  /// **'Extensions run on the Bridge host with Pi\'s permissions. Only install code you trust.'**
  String get piPluginPermissionWarning;

  /// No description provided for @piPluginRemoveConfirm.
  ///
  /// In en, this message translates to:
  /// **'Uninstall {name}?'**
  String piPluginRemoveConfirm(Object name);

  /// No description provided for @piPluginNextTurnHint.
  ///
  /// In en, this message translates to:
  /// **'Changes apply to the next Pi turn.'**
  String get piPluginNextTurnHint;

  /// No description provided for @gitUntrackedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} untracked'**
  String gitUntrackedCount(int count);

  /// No description provided for @acceptanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Application acceptance'**
  String get acceptanceTitle;

  /// No description provided for @acceptancePlugin.
  ///
  /// In en, this message translates to:
  /// **'x11box acceptance plugin'**
  String get acceptancePlugin;

  /// No description provided for @acceptancePluginDescription.
  ///
  /// In en, this message translates to:
  /// **'Install an isolated desktop on your Bridge server to test applications and control them remotely.'**
  String get acceptancePluginDescription;

  /// No description provided for @acceptanceInstall.
  ///
  /// In en, this message translates to:
  /// **'Install environment'**
  String get acceptanceInstall;

  /// No description provided for @acceptanceStart.
  ///
  /// In en, this message translates to:
  /// **'Start acceptance'**
  String get acceptanceStart;

  /// No description provided for @acceptancePlanTitle.
  ///
  /// In en, this message translates to:
  /// **'Test cases'**
  String get acceptancePlanTitle;

  /// No description provided for @acceptancePlanHint.
  ///
  /// In en, this message translates to:
  /// **'Review what to test. Edit the cases or discuss changes with the Agent. Environment setup and execution start only after confirmation.'**
  String get acceptancePlanHint;

  /// No description provided for @acceptancePlanApproved.
  ///
  /// In en, this message translates to:
  /// **'Confirmed. Acceptance will follow these test cases.'**
  String get acceptancePlanApproved;

  /// No description provided for @acceptancePlanWaiting.
  ///
  /// In en, this message translates to:
  /// **'Review test cases'**
  String get acceptancePlanWaiting;

  /// No description provided for @acceptancePlanGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating test cases'**
  String get acceptancePlanGenerating;

  /// No description provided for @acceptancePlanRetry.
  ///
  /// In en, this message translates to:
  /// **'Regenerate test cases'**
  String get acceptancePlanRetry;

  /// No description provided for @acceptancePlanRevising.
  ///
  /// In en, this message translates to:
  /// **'The Agent is updating the test cases…'**
  String get acceptancePlanRevising;

  /// No description provided for @acceptancePlanConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm cases and run'**
  String get acceptancePlanConfirm;

  /// No description provided for @acceptancePlanEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit case'**
  String get acceptancePlanEdit;

  /// No description provided for @acceptancePlanDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete case'**
  String get acceptancePlanDelete;

  /// No description provided for @acceptancePlanAdd.
  ///
  /// In en, this message translates to:
  /// **'Add case'**
  String get acceptancePlanAdd;

  /// No description provided for @acceptancePlanCaseTitle.
  ///
  /// In en, this message translates to:
  /// **'Case title'**
  String get acceptancePlanCaseTitle;

  /// No description provided for @acceptancePlanSteps.
  ///
  /// In en, this message translates to:
  /// **'Steps'**
  String get acceptancePlanSteps;

  /// No description provided for @acceptancePlanStepsHint.
  ///
  /// In en, this message translates to:
  /// **'One step per line'**
  String get acceptancePlanStepsHint;

  /// No description provided for @acceptancePlanStepsLimit.
  ///
  /// In en, this message translates to:
  /// **'Use 1 to 12 steps, up to 1000 characters each'**
  String get acceptancePlanStepsLimit;

  /// No description provided for @acceptancePlanExpected.
  ///
  /// In en, this message translates to:
  /// **'Expected result'**
  String get acceptancePlanExpected;

  /// No description provided for @acceptancePlanRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get acceptancePlanRequired;

  /// No description provided for @acceptancePlanChat.
  ///
  /// In en, this message translates to:
  /// **'Discuss cases with the Agent'**
  String get acceptancePlanChat;

  /// No description provided for @acceptancePlanMessageHint.
  ///
  /// In en, this message translates to:
  /// **'For example: add a failed login case and skip payments for now…'**
  String get acceptancePlanMessageHint;

  /// No description provided for @acceptanceCreating.
  ///
  /// In en, this message translates to:
  /// **'Preparing acceptance'**
  String get acceptanceCreating;

  /// No description provided for @acceptanceCreatingHint.
  ///
  /// In en, this message translates to:
  /// **'Reading requirements and preparing the project. Please wait…'**
  String get acceptanceCreatingHint;

  /// No description provided for @acceptanceRequirementsInput.
  ///
  /// In en, this message translates to:
  /// **'Acceptance focus (optional)'**
  String get acceptanceRequirementsInput;

  /// No description provided for @acceptanceRequirementsHint.
  ///
  /// In en, this message translates to:
  /// **'Add specific behaviors to check or narrow the scope. Leave empty to use the conversation\'s requirements.'**
  String get acceptanceRequirementsHint;

  /// No description provided for @acceptanceSessionScopeHint.
  ///
  /// In en, this message translates to:
  /// **'The agent reviews the conversation\'s user requests and follows later corrections to build the checklist.'**
  String get acceptanceSessionScopeHint;

  /// No description provided for @acceptanceRequirementsTitle.
  ///
  /// In en, this message translates to:
  /// **'Acceptance requirements'**
  String get acceptanceRequirementsTitle;

  /// No description provided for @acceptanceRequirementSources.
  ///
  /// In en, this message translates to:
  /// **'Based on {count} user messages'**
  String acceptanceRequirementSources(int count);

  /// No description provided for @acceptanceRemoteDesktop.
  ///
  /// In en, this message translates to:
  /// **'Open remote desktop'**
  String get acceptanceRemoteDesktop;

  /// No description provided for @acceptanceEmpty.
  ///
  /// In en, this message translates to:
  /// **'No acceptance runs yet'**
  String get acceptanceEmpty;

  /// No description provided for @acceptanceProject.
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get acceptanceProject;

  /// No description provided for @acceptanceCommand.
  ///
  /// In en, this message translates to:
  /// **'Application launch command'**
  String get acceptanceCommand;

  /// No description provided for @acceptanceCommitHint.
  ///
  /// In en, this message translates to:
  /// **'The environment uses the project’s latest committed version. Commit your changes before starting.'**
  String get acceptanceCommitHint;

  /// No description provided for @acceptanceSize.
  ///
  /// In en, this message translates to:
  /// **'Window size'**
  String get acceptanceSize;

  /// No description provided for @acceptanceTakeControl.
  ///
  /// In en, this message translates to:
  /// **'Open remote desktop'**
  String get acceptanceTakeControl;

  /// No description provided for @acceptanceSwitchLandscape.
  ///
  /// In en, this message translates to:
  /// **'Switch to landscape'**
  String get acceptanceSwitchLandscape;

  /// No description provided for @acceptanceSwitchPortrait.
  ///
  /// In en, this message translates to:
  /// **'Switch to portrait'**
  String get acceptanceSwitchPortrait;

  /// No description provided for @acceptanceOrientationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not change screen orientation'**
  String get acceptanceOrientationFailed;

  /// No description provided for @acceptanceReleaseControl.
  ///
  /// In en, this message translates to:
  /// **'Return control to automation'**
  String get acceptanceReleaseControl;

  /// No description provided for @acceptanceCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture screenshot'**
  String get acceptanceCapture;

  /// No description provided for @acceptanceStop.
  ///
  /// In en, this message translates to:
  /// **'Stop acceptance'**
  String get acceptanceStop;

  /// No description provided for @acceptancePass.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get acceptancePass;

  /// No description provided for @acceptanceFail.
  ///
  /// In en, this message translates to:
  /// **'Report issues'**
  String get acceptanceFail;

  /// No description provided for @acceptanceNotes.
  ///
  /// In en, this message translates to:
  /// **'Acceptance notes'**
  String get acceptanceNotes;

  /// No description provided for @acceptanceEvidence.
  ///
  /// In en, this message translates to:
  /// **'Evidence'**
  String get acceptanceEvidence;

  /// No description provided for @acceptanceNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Not installed'**
  String get acceptanceNotInstalled;

  /// No description provided for @acceptanceChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking environment'**
  String get acceptanceChecking;

  /// No description provided for @acceptancePreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing environment'**
  String get acceptancePreparing;

  /// No description provided for @acceptanceVerifying.
  ///
  /// In en, this message translates to:
  /// **'Verifying desktop'**
  String get acceptanceVerifying;

  /// No description provided for @acceptanceReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get acceptanceReady;

  /// No description provided for @acceptanceFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get acceptanceFailed;

  /// No description provided for @acceptanceStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get acceptanceStarting;

  /// No description provided for @acceptanceRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get acceptanceRunning;

  /// No description provided for @acceptanceStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping'**
  String get acceptanceStopping;

  /// No description provided for @acceptanceCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get acceptanceCompleted;

  /// No description provided for @acceptanceOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the remote desktop. Check the Bridge address and device proxy settings.'**
  String get acceptanceOpenFailed;

  /// No description provided for @acceptanceUninstallHint.
  ///
  /// In en, this message translates to:
  /// **'Stop active acceptance runs and uninstall the plugin. Saved evidence and reports are retained.'**
  String get acceptanceUninstallHint;

  /// No description provided for @acceptanceDownload.
  ///
  /// In en, this message translates to:
  /// **'Download evidence'**
  String get acceptanceDownload;

  /// No description provided for @acceptanceHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent runs'**
  String get acceptanceHistory;

  /// No description provided for @acceptanceChecks.
  ///
  /// In en, this message translates to:
  /// **'Checks'**
  String get acceptanceChecks;

  /// No description provided for @acceptanceDetails.
  ///
  /// In en, this message translates to:
  /// **'Run details'**
  String get acceptanceDetails;

  /// No description provided for @acceptanceReview.
  ///
  /// In en, this message translates to:
  /// **'Confirm result'**
  String get acceptanceReview;

  /// No description provided for @acceptanceReviewHint.
  ///
  /// In en, this message translates to:
  /// **'Review the checks and evidence before confirming.'**
  String get acceptanceReviewHint;

  /// No description provided for @acceptanceSuggestedPass.
  ///
  /// In en, this message translates to:
  /// **'Agent recommends passing'**
  String get acceptanceSuggestedPass;

  /// No description provided for @acceptanceSuggestedFail.
  ///
  /// In en, this message translates to:
  /// **'Agent recommends changes'**
  String get acceptanceSuggestedFail;

  /// No description provided for @acceptanceAutomationFailed.
  ///
  /// In en, this message translates to:
  /// **'Agent failed; remote desktop is still available'**
  String get acceptanceAutomationFailed;

  /// No description provided for @acceptanceAutomationFailedHint.
  ///
  /// In en, this message translates to:
  /// **'Automatic judgment stopped, but the acceptance container and remote desktop are still running. You can inspect, operate, or stop this run.'**
  String get acceptanceAutomationFailedHint;

  /// No description provided for @acceptanceAwaitingReview.
  ///
  /// In en, this message translates to:
  /// **'Awaiting your confirmation'**
  String get acceptanceAwaitingReview;

  /// No description provided for @acceptanceNoEvidence.
  ///
  /// In en, this message translates to:
  /// **'Screenshots and reports will appear here.'**
  String get acceptanceNoEvidence;

  /// No description provided for @acceptanceScreenshot.
  ///
  /// In en, this message translates to:
  /// **'Screenshot'**
  String get acceptanceScreenshot;

  /// No description provided for @acceptanceRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get acceptanceRecording;

  /// No description provided for @acceptanceReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get acceptanceReport;

  /// No description provided for @acceptanceDesktopPreview.
  ///
  /// In en, this message translates to:
  /// **'Remote desktop'**
  String get acceptanceDesktopPreview;

  /// No description provided for @acceptancePreviewHint.
  ///
  /// In en, this message translates to:
  /// **'Open the desktop to inspect and interact with the app.'**
  String get acceptancePreviewHint;

  /// No description provided for @acceptanceCheckPassed.
  ///
  /// In en, this message translates to:
  /// **'Passed'**
  String get acceptanceCheckPassed;

  /// No description provided for @acceptanceCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get acceptanceCheckFailed;

  /// No description provided for @acceptanceCheckPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get acceptanceCheckPending;

  /// No description provided for @acceptanceCheckRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get acceptanceCheckRunning;

  /// No description provided for @acceptanceCheckBlocked.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get acceptanceCheckBlocked;

  /// No description provided for @acceptanceCommandAuto.
  ///
  /// In en, this message translates to:
  /// **'Leave blank for the Agent to choose how to launch the web or desktop app.'**
  String get acceptanceCommandAuto;

  /// No description provided for @acceptanceReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay acceptance video'**
  String get acceptanceReplay;

  /// No description provided for @acceptanceRecordingPending.
  ///
  /// In en, this message translates to:
  /// **'The operation video will appear after the automatic checks finish. Screenshots supplement the video.'**
  String get acceptanceRecordingPending;

  /// No description provided for @acceptanceExportEvidence.
  ///
  /// In en, this message translates to:
  /// **'Generate video and report'**
  String get acceptanceExportEvidence;

  /// No description provided for @acceptanceInitialFrame.
  ///
  /// In en, this message translates to:
  /// **'Initial screen'**
  String get acceptanceInitialFrame;

  /// No description provided for @acceptanceCheckFrame.
  ///
  /// In en, this message translates to:
  /// **'Check screenshot'**
  String get acceptanceCheckFrame;

  /// No description provided for @acceptanceVideoError.
  ///
  /// In en, this message translates to:
  /// **'Could not play the recording.'**
  String get acceptanceVideoError;

  /// No description provided for @acceptanceVideoPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get acceptanceVideoPlay;

  /// No description provided for @acceptanceVideoPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get acceptanceVideoPause;

  /// No description provided for @acceptanceVideoReplay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get acceptanceVideoReplay;

  /// No description provided for @acceptanceEnvironmentTitle.
  ///
  /// In en, this message translates to:
  /// **'Project environment'**
  String get acceptanceEnvironmentTitle;

  /// No description provided for @acceptanceEnvironmentHint.
  ///
  /// In en, this message translates to:
  /// **'The environment is prepared when you next open this project. Verified images and launch settings are reused.'**
  String get acceptanceEnvironmentHint;

  /// No description provided for @acceptanceEnvironmentAuto.
  ///
  /// In en, this message translates to:
  /// **'Let the Agent prepare it'**
  String get acceptanceEnvironmentAuto;

  /// No description provided for @acceptanceEnvironmentAutoHint.
  ///
  /// In en, this message translates to:
  /// **'The Agent reads the project to choose SDK versions, system dependencies and how to launch the app.'**
  String get acceptanceEnvironmentAutoHint;

  /// No description provided for @acceptanceEnvironmentBase.
  ///
  /// In en, this message translates to:
  /// **'Use the base environment'**
  String get acceptanceEnvironmentBase;

  /// No description provided for @acceptanceEnvironmentBaseHint.
  ///
  /// In en, this message translates to:
  /// **'Use the installed x11box image without adding project SDKs.'**
  String get acceptanceEnvironmentBaseHint;

  /// No description provided for @acceptanceEnvironmentDockerfile.
  ///
  /// In en, this message translates to:
  /// **'Custom Dockerfile'**
  String get acceptanceEnvironmentDockerfile;

  /// No description provided for @acceptanceEnvironmentDockerfileHint.
  ///
  /// In en, this message translates to:
  /// **'Extend x11box using the template below. Build context contains the committed project. Keep the x11box user and desktop services.'**
  String get acceptanceEnvironmentDockerfileHint;

  /// No description provided for @acceptanceEnvironmentImage.
  ///
  /// In en, this message translates to:
  /// **'Existing compatible image'**
  String get acceptanceEnvironmentImage;

  /// No description provided for @acceptanceEnvironmentImageHint.
  ///
  /// In en, this message translates to:
  /// **'Select a prepared image or enter a local/registry image name. It must include working x11box desktop and control services.'**
  String get acceptanceEnvironmentImageHint;

  /// No description provided for @acceptanceEnvironmentImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Image name or digest'**
  String get acceptanceEnvironmentImageLabel;

  /// No description provided for @acceptanceEnvironmentAvailable.
  ///
  /// In en, this message translates to:
  /// **'Prepared images'**
  String get acceptanceEnvironmentAvailable;

  /// No description provided for @acceptanceEnvironmentSave.
  ///
  /// In en, this message translates to:
  /// **'Save environment settings'**
  String get acceptanceEnvironmentSave;

  /// No description provided for @acceptanceEnvironmentSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved. These settings apply the next time you open the project.'**
  String get acceptanceEnvironmentSaved;

  /// No description provided for @acceptanceEnvironmentRebuild.
  ///
  /// In en, this message translates to:
  /// **'Prepare a fresh environment next time'**
  String get acceptanceEnvironmentRebuild;

  /// No description provided for @acceptanceEnvironmentRebuildHint.
  ///
  /// In en, this message translates to:
  /// **'The next run will prepare and verify a new environment. Existing runs keep their current image.'**
  String get acceptanceEnvironmentRebuildHint;

  /// No description provided for @acceptanceEnvironmentIdentifying.
  ///
  /// In en, this message translates to:
  /// **'Agent is identifying dependencies'**
  String get acceptanceEnvironmentIdentifying;

  /// No description provided for @acceptanceEnvironmentBuilding.
  ///
  /// In en, this message translates to:
  /// **'Preparing the project image'**
  String get acceptanceEnvironmentBuilding;

  /// No description provided for @acceptanceEnvironmentLogs.
  ///
  /// In en, this message translates to:
  /// **'Environment build logs'**
  String get acceptanceEnvironmentLogs;

  /// No description provided for @acceptanceEnvironmentRecipe.
  ///
  /// In en, this message translates to:
  /// **'Environment Dockerfile'**
  String get acceptanceEnvironmentRecipe;

  /// No description provided for @acceptanceEnvironmentReused.
  ///
  /// In en, this message translates to:
  /// **'Reused a verified environment'**
  String get acceptanceEnvironmentReused;

  /// No description provided for @acceptanceEnvironmentPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting to prepare the project environment'**
  String get acceptanceEnvironmentPending;

  /// No description provided for @acceptanceEnvironmentRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter an image name or Dockerfile.'**
  String get acceptanceEnvironmentRequired;

  /// No description provided for @acceptanceEnvironmentTargetChanged.
  ///
  /// In en, this message translates to:
  /// **'The Bridge changed. Reopen this project’s environment on the current Bridge to continue.'**
  String get acceptanceEnvironmentTargetChanged;

  /// No description provided for @acceptanceFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Fullscreen desktop'**
  String get acceptanceFullscreen;

  /// No description provided for @acceptanceExitFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Exit fullscreen'**
  String get acceptanceExitFullscreen;

  /// No description provided for @acceptanceIntro.
  ///
  /// In en, this message translates to:
  /// **'Acceptance workflow'**
  String get acceptanceIntro;

  /// No description provided for @acceptanceIntroHint.
  ///
  /// In en, this message translates to:
  /// **'Review the test plan, watch the app run, and confirm the result.'**
  String get acceptanceIntroHint;

  /// No description provided for @acceptanceEntryHint.
  ///
  /// In en, this message translates to:
  /// **'Test plans · Live desktop · Evidence replay'**
  String get acceptanceEntryHint;

  /// No description provided for @acceptanceStagePlan.
  ///
  /// In en, this message translates to:
  /// **'Plan'**
  String get acceptanceStagePlan;

  /// No description provided for @acceptanceStageEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Prepare'**
  String get acceptanceStageEnvironment;

  /// No description provided for @acceptanceStageRun.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get acceptanceStageRun;

  /// No description provided for @acceptanceStageReview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get acceptanceStageReview;

  /// No description provided for @acceptanceAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Launch options'**
  String get acceptanceAdvanced;

  /// No description provided for @acceptanceAdvancedHint.
  ///
  /// In en, this message translates to:
  /// **'Launch settings are detected automatically'**
  String get acceptanceAdvancedHint;

  /// No description provided for @acceptanceEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Start your first acceptance run. Plans and results will appear here.'**
  String get acceptanceEmptyHint;

  /// No description provided for @acceptanceEnvironmentOverview.
  ///
  /// In en, this message translates to:
  /// **'A workspace ready for your app'**
  String get acceptanceEnvironmentOverview;

  /// No description provided for @acceptanceDeviceMobile.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get acceptanceDeviceMobile;

  /// No description provided for @acceptanceDeviceTablet.
  ///
  /// In en, this message translates to:
  /// **'Tablet'**
  String get acceptanceDeviceTablet;

  /// No description provided for @acceptanceDeviceLaptop.
  ///
  /// In en, this message translates to:
  /// **'Laptop'**
  String get acceptanceDeviceLaptop;

  /// No description provided for @acceptanceDeviceDesktop.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get acceptanceDeviceDesktop;

  /// No description provided for @executionStarting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for task to start'**
  String get executionStarting;

  /// No description provided for @executionThinking.
  ///
  /// In en, this message translates to:
  /// **'Processing'**
  String get executionThinking;

  /// No description provided for @executionRunningCommand.
  ///
  /// In en, this message translates to:
  /// **'Command running'**
  String get executionRunningCommand;

  /// No description provided for @executionAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get executionAwaitingApproval;

  /// No description provided for @executionRetrying.
  ///
  /// In en, this message translates to:
  /// **'Retrying connection'**
  String get executionRetrying;

  /// No description provided for @executionWaitingForTool.
  ///
  /// In en, this message translates to:
  /// **'Waiting for tool results'**
  String get executionWaitingForTool;

  /// No description provided for @executionBackground.
  ///
  /// In en, this message translates to:
  /// **'Waiting for background work'**
  String get executionBackground;

  /// No description provided for @executionUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Execution status unconfirmed'**
  String get executionUnconfirmed;

  /// No description provided for @executionNoProgressMinutes.
  ///
  /// In en, this message translates to:
  /// **'No new progress for {minutes} min'**
  String executionNoProgressMinutes(int minutes);

  /// No description provided for @executionNoProgressSeconds.
  ///
  /// In en, this message translates to:
  /// **'No new progress for {seconds}s'**
  String executionNoProgressSeconds(int seconds);

  /// No description provided for @executionRecentProgress.
  ///
  /// In en, this message translates to:
  /// **'Recent progress received'**
  String get executionRecentProgress;

  /// No description provided for @executionLongWait.
  ///
  /// In en, this message translates to:
  /// **'No recent progress'**
  String get executionLongWait;

  /// No description provided for @executionStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'Execution status'**
  String get executionStatusTitle;

  /// No description provided for @executionCheck.
  ///
  /// In en, this message translates to:
  /// **'Check status'**
  String get executionCheck;

  /// No description provided for @executionChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking status'**
  String get executionChecking;

  /// No description provided for @executionCheckUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Live status checks are unavailable. The saved session state has been refreshed.'**
  String get executionCheckUnavailable;

  /// No description provided for @executionCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Unable to confirm execution status. You can check again or keep waiting.'**
  String get executionCheckFailed;

  /// No description provided for @executionProviderApproval.
  ///
  /// In en, this message translates to:
  /// **'The agent is waiting for approval. Check pending requests.'**
  String get executionProviderApproval;

  /// No description provided for @executionProviderInput.
  ///
  /// In en, this message translates to:
  /// **'The agent is waiting for your input. Check pending questions.'**
  String get executionProviderInput;

  /// No description provided for @executionProviderIdle.
  ///
  /// In en, this message translates to:
  /// **'The agent is idle, but this turn has no completion result. You can stop and continue.'**
  String get executionProviderIdle;

  /// No description provided for @executionProviderError.
  ///
  /// In en, this message translates to:
  /// **'The agent encountered an error. You can stop and continue.'**
  String get executionProviderError;

  /// No description provided for @executionCheckTimeout.
  ///
  /// In en, this message translates to:
  /// **'The status check did not respond in time. You can check again.'**
  String get executionCheckTimeout;

  /// No description provided for @executionKeepWaiting.
  ///
  /// In en, this message translates to:
  /// **'Keep waiting'**
  String get executionKeepWaiting;

  /// No description provided for @executionStopContinue.
  ///
  /// In en, this message translates to:
  /// **'Stop this turn and continue'**
  String get executionStopContinue;

  /// No description provided for @executionRecovering.
  ///
  /// In en, this message translates to:
  /// **'Continuing task'**
  String get executionRecovering;

  /// No description provided for @executionRecoveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not continue the task. Check its current status before trying again.'**
  String get executionRecoveryFailed;

  /// No description provided for @executionContinueMessage.
  ///
  /// In en, this message translates to:
  /// **'Continue the unfinished task. First check existing execution results and active processes, then resume the remaining steps without repeating completed operations.'**
  String get executionContinueMessage;

  /// No description provided for @relayTitle.
  ///
  /// In en, this message translates to:
  /// **'Relay remote access'**
  String get relayTitle;

  /// No description provided for @relayConnectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote connection'**
  String get relayConnectionTitle;

  /// No description provided for @relayConnectionOptions.
  ///
  /// In en, this message translates to:
  /// **'Connection options'**
  String get relayConnectionOptions;

  /// No description provided for @relayConnectComputer.
  ///
  /// In en, this message translates to:
  /// **'Connect to a remote computer'**
  String get relayConnectComputer;

  /// No description provided for @relayUseDirect.
  ///
  /// In en, this message translates to:
  /// **'Switch to direct connection'**
  String get relayUseDirect;

  /// No description provided for @relayUse.
  ///
  /// In en, this message translates to:
  /// **'Connect through Relay'**
  String get relayUse;

  /// No description provided for @relayUrl.
  ///
  /// In en, this message translates to:
  /// **'Relay URL'**
  String get relayUrl;

  /// No description provided for @relayDeviceName.
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get relayDeviceName;

  /// No description provided for @relayLogin.
  ///
  /// In en, this message translates to:
  /// **'Sign in to Relay'**
  String get relayLogin;

  /// No description provided for @relayRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh services'**
  String get relayRefresh;

  /// No description provided for @relayLogout.
  ///
  /// In en, this message translates to:
  /// **'Sign out of Relay'**
  String get relayLogout;

  /// No description provided for @relayVerify.
  ///
  /// In en, this message translates to:
  /// **'Open the Relay website, sign in with the same account and approve this device code.'**
  String get relayVerify;

  /// No description provided for @relayOpenLogin.
  ///
  /// In en, this message translates to:
  /// **'Open sign-in page'**
  String get relayOpenLogin;

  /// No description provided for @relayNoServices.
  ///
  /// In en, this message translates to:
  /// **'No Omni Code services. Enable remote access on the serving computer first.'**
  String get relayNoServices;

  /// No description provided for @relayOnline.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get relayOnline;

  /// No description provided for @relayOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get relayOffline;

  /// No description provided for @relayConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get relayConnect;

  /// No description provided for @relayRequestAccess.
  ///
  /// In en, this message translates to:
  /// **'Request access'**
  String get relayRequestAccess;

  /// No description provided for @relayHost.
  ///
  /// In en, this message translates to:
  /// **'Let other devices access this computer'**
  String get relayHost;

  /// No description provided for @relayHostHint.
  ///
  /// In en, this message translates to:
  /// **'Manage Bridge through a direct connection. Once enabled, Bridge connects to Relay automatically.'**
  String get relayHostHint;

  /// No description provided for @relayServiceName.
  ///
  /// In en, this message translates to:
  /// **'Service name'**
  String get relayServiceName;

  /// No description provided for @relayConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting'**
  String get relayConnecting;

  /// No description provided for @relayDisabled.
  ///
  /// In en, this message translates to:
  /// **'Remote access disabled'**
  String get relayDisabled;

  /// No description provided for @relayLoginEnable.
  ///
  /// In en, this message translates to:
  /// **'Sign in and enable remote access'**
  String get relayLoginEnable;

  /// No description provided for @relayEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable remote access to this computer'**
  String get relayEnable;

  /// No description provided for @relayDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable remote access'**
  String get relayDisable;

  /// No description provided for @relayDevices.
  ///
  /// In en, this message translates to:
  /// **'Manage remote devices'**
  String get relayDevices;

  /// No description provided for @relayPolicy.
  ///
  /// In en, this message translates to:
  /// **'New device policy'**
  String get relayPolicy;

  /// No description provided for @relayPolicyAuto.
  ///
  /// In en, this message translates to:
  /// **'Allow the same account automatically'**
  String get relayPolicyAuto;

  /// No description provided for @relayPolicyApproval.
  ///
  /// In en, this message translates to:
  /// **'Approve each device'**
  String get relayPolicyApproval;

  /// No description provided for @relayApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get relayApprove;

  /// No description provided for @relayRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get relayRevoke;

  /// No description provided for @relayKick.
  ///
  /// In en, this message translates to:
  /// **'Require new login'**
  String get relayKick;

  /// No description provided for @relayBan.
  ///
  /// In en, this message translates to:
  /// **'Ban'**
  String get relayBan;

  /// No description provided for @relayUnban.
  ///
  /// In en, this message translates to:
  /// **'Unban'**
  String get relayUnban;

  /// No description provided for @relayLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Relay login expired. Sign in again.'**
  String get relayLoginRequired;

  /// No description provided for @relayFailure.
  ///
  /// In en, this message translates to:
  /// **'Relay operation failed: {error}'**
  String relayFailure(String error);

  /// No description provided for @acceptanceBuildTitle.
  ///
  /// In en, this message translates to:
  /// **'Build & dependencies'**
  String get acceptanceBuildTitle;

  /// No description provided for @acceptanceBuildHint.
  ///
  /// In en, this message translates to:
  /// **'Identify the projects involved in this request, including multiple projects when needed. Edit each project\'s configuration; unknown values stay empty. Commands and output paths are relative to the project root.'**
  String get acceptanceBuildHint;

  /// No description provided for @acceptanceBuildRequirements.
  ///
  /// In en, this message translates to:
  /// **'Current acceptance requirements'**
  String get acceptanceBuildRequirements;

  /// No description provided for @acceptanceBuildContextHint.
  ///
  /// In en, this message translates to:
  /// **'Agent uses this conversation and these requirements to identify related projects. You can also select multiple projects manually.'**
  String get acceptanceBuildContextHint;

  /// No description provided for @acceptanceBuildRelatedProjects.
  ///
  /// In en, this message translates to:
  /// **'Related projects (select multiple)'**
  String get acceptanceBuildRelatedProjects;

  /// No description provided for @acceptanceBuildTargetDetails.
  ///
  /// In en, this message translates to:
  /// **'Project configuration to edit'**
  String get acceptanceBuildTargetDetails;

  /// No description provided for @acceptanceBuildTarget.
  ///
  /// In en, this message translates to:
  /// **'Acceptance target'**
  String get acceptanceBuildTarget;

  /// No description provided for @acceptanceBuildTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a project to fill its configuration'**
  String get acceptanceBuildTargetHint;

  /// No description provided for @acceptanceBuildLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language / framework'**
  String get acceptanceBuildLanguage;

  /// No description provided for @acceptanceBuildManager.
  ///
  /// In en, this message translates to:
  /// **'Package manager'**
  String get acceptanceBuildManager;

  /// No description provided for @acceptanceBuildInstall.
  ///
  /// In en, this message translates to:
  /// **'Install dependencies'**
  String get acceptanceBuildInstall;

  /// No description provided for @acceptanceBuildCommand.
  ///
  /// In en, this message translates to:
  /// **'Build command'**
  String get acceptanceBuildCommand;

  /// No description provided for @acceptanceBuildStart.
  ///
  /// In en, this message translates to:
  /// **'Start command'**
  String get acceptanceBuildStart;

  /// No description provided for @acceptanceBuildOutput.
  ///
  /// In en, this message translates to:
  /// **'Output directory'**
  String get acceptanceBuildOutput;

  /// No description provided for @acceptanceBuildEmpty.
  ///
  /// In en, this message translates to:
  /// **'Not detected — enter a value'**
  String get acceptanceBuildEmpty;

  /// No description provided for @acceptanceBuildAgent.
  ///
  /// In en, this message translates to:
  /// **'Identify again with Agent'**
  String get acceptanceBuildAgent;

  /// No description provided for @acceptanceBuildDetecting.
  ///
  /// In en, this message translates to:
  /// **'Agent is analyzing the requirements, related projects and build configuration…'**
  String get acceptanceBuildDetecting;

  /// No description provided for @acceptanceBuildProposal.
  ///
  /// In en, this message translates to:
  /// **'Review detected configuration'**
  String get acceptanceBuildProposal;

  /// No description provided for @acceptanceBuildApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to form'**
  String get acceptanceBuildApply;

  /// No description provided for @acceptanceBuildEvidence.
  ///
  /// In en, this message translates to:
  /// **'Detected project files'**
  String get acceptanceBuildEvidence;

  /// No description provided for @acceptanceBuildReview.
  ///
  /// In en, this message translates to:
  /// **'Review and save configuration to continue'**
  String get acceptanceBuildReview;

  /// No description provided for @desktopShortcutsTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard shortcuts'**
  String get desktopShortcutsTitle;

  /// No description provided for @desktopShortcutsHelp.
  ///
  /// In en, this message translates to:
  /// **'Customize desktop shortcuts. Changes take effect immediately and are saved automatically.'**
  String get desktopShortcutsHelp;

  /// No description provided for @shortcutSearch.
  ///
  /// In en, this message translates to:
  /// **'Open search'**
  String get shortcutSearch;

  /// No description provided for @shortcutNewWindow.
  ///
  /// In en, this message translates to:
  /// **'New window'**
  String get shortcutNewWindow;

  /// No description provided for @shortcutNewSession.
  ///
  /// In en, this message translates to:
  /// **'New session'**
  String get shortcutNewSession;

  /// No description provided for @shortcutPreviousSession.
  ///
  /// In en, this message translates to:
  /// **'Previous recent session'**
  String get shortcutPreviousSession;

  /// No description provided for @shortcutNextSession.
  ///
  /// In en, this message translates to:
  /// **'Next recent session'**
  String get shortcutNextSession;

  /// No description provided for @shortcutSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get shortcutSettings;

  /// No description provided for @shortcutHome.
  ///
  /// In en, this message translates to:
  /// **'Go to home'**
  String get shortcutHome;

  /// No description provided for @shortcutProjects.
  ///
  /// In en, this message translates to:
  /// **'Open projects'**
  String get shortcutProjects;

  /// No description provided for @shortcutToggleNavigation.
  ///
  /// In en, this message translates to:
  /// **'Toggle navigation sidebar'**
  String get shortcutToggleNavigation;

  /// No description provided for @shortcutEnterZenMode.
  ///
  /// In en, this message translates to:
  /// **'Enter Zen Mode'**
  String get shortcutEnterZenMode;

  /// No description provided for @shortcutExitZenMode.
  ///
  /// In en, this message translates to:
  /// **'Exit Zen Mode'**
  String get shortcutExitZenMode;

  /// No description provided for @shortcutGoBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get shortcutGoBack;

  /// No description provided for @shortcutChange.
  ///
  /// In en, this message translates to:
  /// **'Change shortcut'**
  String get shortcutChange;

  /// No description provided for @shortcutDisabled.
  ///
  /// In en, this message translates to:
  /// **'Disabled'**
  String get shortcutDisabled;

  /// No description provided for @shortcutDisable.
  ///
  /// In en, this message translates to:
  /// **'Disable shortcut'**
  String get shortcutDisable;

  /// No description provided for @shortcutReset.
  ///
  /// In en, this message translates to:
  /// **'Restore default'**
  String get shortcutReset;

  /// No description provided for @shortcutResetAll.
  ///
  /// In en, this message translates to:
  /// **'Restore all defaults'**
  String get shortcutResetAll;

  /// No description provided for @shortcutRecordHelp.
  ///
  /// In en, this message translates to:
  /// **'Press a key combination. Use Ctrl, Alt or Cmd/Meta with a key, or a function key (F1–F24). Escape cancels.'**
  String get shortcutRecordHelp;

  /// No description provided for @shortcutInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use a modifier with a key, or a function key (F1–F24).'**
  String get shortcutInvalid;

  /// No description provided for @shortcutConflict.
  ///
  /// In en, this message translates to:
  /// **'This shortcut is already assigned to {action}.'**
  String shortcutConflict(String action);

  /// No description provided for @desktopWindowFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open a new window: {error}'**
  String desktopWindowFailed(String error);

  /// No description provided for @shortcutSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search tasks, projects and sessions…'**
  String get shortcutSearchHint;

  /// No description provided for @shortcutConversationSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search projects and sessions…'**
  String get shortcutConversationSearchHint;

  /// No description provided for @acceptanceVideoLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading acceptance recording…'**
  String get acceptanceVideoLoading;

  /// No description provided for @acceptanceVideoBack.
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get acceptanceVideoBack;

  /// No description provided for @acceptanceVideoForward.
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get acceptanceVideoForward;

  /// No description provided for @acceptanceBuildNext.
  ///
  /// In en, this message translates to:
  /// **'Next: review configuration'**
  String get acceptanceBuildNext;

  /// No description provided for @acceptanceBuildContinue.
  ///
  /// In en, this message translates to:
  /// **'Save and continue'**
  String get acceptanceBuildContinue;

  /// No description provided for @acceptanceDesktopConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the acceptance desktop…'**
  String get acceptanceDesktopConnecting;

  /// No description provided for @shortcutsHeroTitle.
  ///
  /// In en, this message translates to:
  /// **'Make the workspace feel familiar'**
  String get shortcutsHeroTitle;

  /// No description provided for @shortcutsAutoSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved automatically'**
  String get shortcutsAutoSaved;

  /// No description provided for @shortcutsEditHint.
  ///
  /// In en, this message translates to:
  /// **'Click a key combination to change it. Your choices are kept after restarting.'**
  String get shortcutsEditHint;

  /// No description provided for @shortcutsGroupCreate.
  ///
  /// In en, this message translates to:
  /// **'Search & create'**
  String get shortcutsGroupCreate;

  /// No description provided for @shortcutsGroupNavigate.
  ///
  /// In en, this message translates to:
  /// **'Workspace navigation'**
  String get shortcutsGroupNavigate;

  /// No description provided for @shortcutCustomized.
  ///
  /// In en, this message translates to:
  /// **'Customized'**
  String get shortcutCustomized;

  /// No description provided for @shortcutPressKeys.
  ///
  /// In en, this message translates to:
  /// **'Press your new shortcut'**
  String get shortcutPressKeys;

  /// No description provided for @shortcutGuide.
  ///
  /// In en, this message translates to:
  /// **'Shortcut guide'**
  String get shortcutGuide;

  /// No description provided for @shortcutSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get shortcutSelect;

  /// No description provided for @shortcutOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get shortcutOpen;

  /// No description provided for @shortcutSearchEntry.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get shortcutSearchEntry;

  /// No description provided for @relayAccessAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get relayAccessAllowed;

  /// No description provided for @relayAccessApprovalRequired.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get relayAccessApprovalRequired;

  /// No description provided for @relayAccessPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get relayAccessPending;

  /// No description provided for @relayAccessRevoked.
  ///
  /// In en, this message translates to:
  /// **'Access revoked'**
  String get relayAccessRevoked;

  /// No description provided for @relayAccessBanned.
  ///
  /// In en, this message translates to:
  /// **'Device banned'**
  String get relayAccessBanned;

  /// No description provided for @relayAccessLoginRequired.
  ///
  /// In en, this message translates to:
  /// **'Sign in again'**
  String get relayAccessLoginRequired;

  /// No description provided for @relayCheckConnection.
  ///
  /// In en, this message translates to:
  /// **'Check Relay sign-in, service status and access in Settings.'**
  String get relayCheckConnection;

  /// No description provided for @projectRuntimeTitle.
  ///
  /// In en, this message translates to:
  /// **'Project runtimes'**
  String get projectRuntimeTitle;

  /// No description provided for @projectRuntimeEntryHint.
  ///
  /// In en, this message translates to:
  /// **'Start subprojects on the server or in Docker, and view their status and Agent leases'**
  String get projectRuntimeEntryHint;

  /// No description provided for @projectRuntimeHint.
  ///
  /// In en, this message translates to:
  /// **'Each subproject remembers its location and defaults to the Bridge server. Docker uses frozen source and the configured acceptance image. Running means the process or container is alive; check application readiness separately. Agents can query and exclusively lease a running environment.'**
  String get projectRuntimeHint;

  /// No description provided for @projectRuntimeConfigure.
  ///
  /// In en, this message translates to:
  /// **'Configure project environment'**
  String get projectRuntimeConfigure;

  /// No description provided for @projectRuntimeAddTarget.
  ///
  /// In en, this message translates to:
  /// **'Add subproject'**
  String get projectRuntimeAddTarget;

  /// No description provided for @projectRuntimeEditTarget.
  ///
  /// In en, this message translates to:
  /// **'Edit settings'**
  String get projectRuntimeEditTarget;

  /// No description provided for @projectRuntimeRenameTarget.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get projectRuntimeRenameTarget;

  /// No description provided for @projectRuntimeDeleteTarget.
  ///
  /// In en, this message translates to:
  /// **'Delete subproject'**
  String get projectRuntimeDeleteTarget;

  /// No description provided for @projectRuntimeDeleteAfterStop.
  ///
  /// In en, this message translates to:
  /// **'Stop before deleting'**
  String get projectRuntimeDeleteAfterStop;

  /// No description provided for @projectRuntimeTargetActions.
  ///
  /// In en, this message translates to:
  /// **'Subproject actions'**
  String get projectRuntimeTargetActions;

  /// No description provided for @projectRuntimeTargetName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get projectRuntimeTargetName;

  /// No description provided for @projectRuntimeTargetDirectory.
  ///
  /// In en, this message translates to:
  /// **'Subproject directory'**
  String get projectRuntimeTargetDirectory;

  /// No description provided for @projectRuntimeTargetDirectoryHint.
  ///
  /// In en, this message translates to:
  /// **'An existing directory relative to the project root, such as backend. Use . for the root.'**
  String get projectRuntimeTargetDirectoryHint;

  /// No description provided for @projectRuntimeTargetCommandsHint.
  ///
  /// In en, this message translates to:
  /// **'Commands run from the project root. Changes to a running service apply on its next start.'**
  String get projectRuntimeTargetCommandsHint;

  /// No description provided for @projectRuntimeTargetRequired.
  ///
  /// In en, this message translates to:
  /// **'This field is required.'**
  String get projectRuntimeTargetRequired;

  /// No description provided for @projectRuntimeTargetRestoreDefaults.
  ///
  /// In en, this message translates to:
  /// **'Restore detected values'**
  String get projectRuntimeTargetRestoreDefaults;

  /// No description provided for @projectRuntimeTargetDefaultsRestored.
  ///
  /// In en, this message translates to:
  /// **'Detected values filled in. Save to apply them.'**
  String get projectRuntimeTargetDefaultsRestored;

  /// No description provided for @projectRuntimeTargetNoDefaults.
  ///
  /// In en, this message translates to:
  /// **'The scanner found no default settings for this subproject. Your draft is still available.'**
  String get projectRuntimeTargetNoDefaults;

  /// No description provided for @projectRuntimeDeleteTargetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String projectRuntimeDeleteTargetConfirm(String name);

  /// No description provided for @projectRuntimeDeleteTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Remove this runtime configuration and exclude it from automatic detection. Source files are kept. You can add the directory again manually.'**
  String get projectRuntimeDeleteTargetHint;

  /// No description provided for @projectRuntimeAutoConfigure.
  ///
  /// In en, this message translates to:
  /// **'Detect start commands'**
  String get projectRuntimeAutoConfigure;

  /// No description provided for @projectRuntimeCommandSummary.
  ///
  /// In en, this message translates to:
  /// **'{ready} of {total} subprojects have a start command'**
  String projectRuntimeCommandSummary(int ready, int total);

  /// No description provided for @projectRuntimeAgentDetect.
  ///
  /// In en, this message translates to:
  /// **'Detect with Agent'**
  String get projectRuntimeAgentDetect;

  /// No description provided for @projectRuntimeAgentDiscuss.
  ///
  /// In en, this message translates to:
  /// **'Discuss commands'**
  String get projectRuntimeAgentDiscuss;

  /// No description provided for @projectRuntimeAgentTitle.
  ///
  /// In en, this message translates to:
  /// **'Runtime commands'**
  String get projectRuntimeAgentTitle;

  /// No description provided for @projectRuntimeAgentGuide.
  ///
  /// In en, this message translates to:
  /// **'Tell Agent which project or command to review. You can review its suggestions before applying them.'**
  String get projectRuntimeAgentGuide;

  /// No description provided for @projectRuntimeAgentPrompt.
  ///
  /// In en, this message translates to:
  /// **'e.g. Use make dev to start the API'**
  String get projectRuntimeAgentPrompt;

  /// No description provided for @projectRuntimeAgentSend.
  ///
  /// In en, this message translates to:
  /// **'Send to Agent'**
  String get projectRuntimeAgentSend;

  /// No description provided for @projectRuntimeAgentApply.
  ///
  /// In en, this message translates to:
  /// **'Apply changes'**
  String get projectRuntimeAgentApply;

  /// No description provided for @projectRuntimeAgentNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Agent proposed no command changes.'**
  String get projectRuntimeAgentNoChanges;

  /// No description provided for @projectRuntimeAgentReconnect.
  ///
  /// In en, this message translates to:
  /// **'The Bridge connection changed. Reopen the discussion to continue.'**
  String get projectRuntimeAgentReconnect;

  /// No description provided for @projectRuntimeDetectOrStart.
  ///
  /// In en, this message translates to:
  /// **'Detect or start'**
  String get projectRuntimeDetectOrStart;

  /// No description provided for @projectRuntimeStatusStale.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh runtimes'**
  String get projectRuntimeStatusStale;

  /// No description provided for @projectRuntimeAutoConfiguring.
  ///
  /// In en, this message translates to:
  /// **'Identifying subproject settings from project files; Agent will fill unresolved settings if needed…'**
  String get projectRuntimeAutoConfiguring;

  /// No description provided for @projectRuntimeAutoConfigured.
  ///
  /// In en, this message translates to:
  /// **'Saved settings for {total} subprojects; {ready} have a start command.'**
  String projectRuntimeAutoConfigured(int total, int ready);

  /// No description provided for @projectRuntimeStartRequired.
  ///
  /// In en, this message translates to:
  /// **'No start command is configured. Detect one or enter it manually.'**
  String get projectRuntimeStartRequired;

  /// No description provided for @projectRuntimeConfigHint.
  ///
  /// In en, this message translates to:
  /// **'Subproject settings are shared by manual runs and acceptance. Commands run from the project root. Host runs execute only the start command; image settings below apply to Docker.'**
  String get projectRuntimeConfigHint;

  /// No description provided for @projectRuntimeBuildTitle.
  ///
  /// In en, this message translates to:
  /// **'Subproject build and start settings'**
  String get projectRuntimeBuildTitle;

  /// No description provided for @projectRuntimeBuildHint.
  ///
  /// In en, this message translates to:
  /// **'Select subprojects and edit their install, build, and start commands. Saved settings can be used for manual runs and acceptance.'**
  String get projectRuntimeBuildHint;

  /// No description provided for @projectRuntimeLocation.
  ///
  /// In en, this message translates to:
  /// **'Next run location (saved automatically)'**
  String get projectRuntimeLocation;

  /// No description provided for @projectRuntimeHost.
  ///
  /// In en, this message translates to:
  /// **'Bridge server'**
  String get projectRuntimeHost;

  /// No description provided for @projectRuntimeDocker.
  ///
  /// In en, this message translates to:
  /// **'Acceptance Docker environment'**
  String get projectRuntimeDocker;

  /// No description provided for @projectRuntimeStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get projectRuntimeStarting;

  /// No description provided for @projectRuntimeRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get projectRuntimeRunning;

  /// No description provided for @projectRuntimeStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping'**
  String get projectRuntimeStopping;

  /// No description provided for @projectRuntimeStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get projectRuntimeStopped;

  /// No description provided for @projectRuntimeFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get projectRuntimeFailed;

  /// No description provided for @projectRuntimeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get projectRuntimeUnknown;

  /// No description provided for @projectRuntimeStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get projectRuntimeStart;

  /// No description provided for @projectRuntimeStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get projectRuntimeStop;

  /// No description provided for @projectRuntimeLogs.
  ///
  /// In en, this message translates to:
  /// **'Runtime logs'**
  String get projectRuntimeLogs;

  /// No description provided for @projectRuntimeNoLogs.
  ///
  /// In en, this message translates to:
  /// **'No logs yet'**
  String get projectRuntimeNoLogs;

  /// No description provided for @projectRuntimeDesktop.
  ///
  /// In en, this message translates to:
  /// **'View Docker desktop'**
  String get projectRuntimeDesktop;

  /// No description provided for @projectRuntimeEmpty.
  ///
  /// In en, this message translates to:
  /// **'No subprojects yet. Detect them or add one manually.'**
  String get projectRuntimeEmpty;

  /// No description provided for @projectRuntimeAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available for an Agent to lease'**
  String get projectRuntimeAvailable;

  /// No description provided for @projectRuntimeOccupied.
  ///
  /// In en, this message translates to:
  /// **'Leased by Agent: {session}'**
  String projectRuntimeOccupied(String session);

  /// No description provided for @projectRuntimeCurrentLocation.
  ///
  /// In en, this message translates to:
  /// **'Current location: {location}'**
  String projectRuntimeCurrentLocation(String location);

  /// No description provided for @projectRuntimeSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Frozen source revision: {revision}'**
  String projectRuntimeSnapshot(String revision);

  /// No description provided for @acceptanceRepairTitle.
  ///
  /// In en, this message translates to:
  /// **'Repair history'**
  String get acceptanceRepairTitle;

  /// No description provided for @acceptanceRepairHint.
  ///
  /// In en, this message translates to:
  /// **'Automatic repair has paused. Continue with Agent or adjust the configuration, then retry with the original test cases.'**
  String get acceptanceRepairHint;

  /// No description provided for @acceptanceRepairActive.
  ///
  /// In en, this message translates to:
  /// **'Agent is using the errors below to repair the environment. You can continue the conversation after automatic repair stops.'**
  String get acceptanceRepairActive;

  /// No description provided for @acceptanceRepairChat.
  ///
  /// In en, this message translates to:
  /// **'Continue repair with Agent'**
  String get acceptanceRepairChat;

  /// No description provided for @acceptanceRepairStartup.
  ///
  /// In en, this message translates to:
  /// **'Edit startup configuration'**
  String get acceptanceRepairStartup;

  /// No description provided for @acceptanceRepairEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Edit environment and retry'**
  String get acceptanceRepairEnvironment;

  /// No description provided for @acceptanceRepairRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry after repair'**
  String get acceptanceRepairRetry;

  /// No description provided for @acceptanceRepairStartupJson.
  ///
  /// In en, this message translates to:
  /// **'Startup configuration (JSON)'**
  String get acceptanceRepairStartupJson;

  /// No description provided for @acceptanceRepairInvalidStartup.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid JSON object for the startup configuration.'**
  String get acceptanceRepairInvalidStartup;

  /// No description provided for @acceptanceAnalysisTitle.
  ///
  /// In en, this message translates to:
  /// **'Analyze acceptance results'**
  String get acceptanceAnalysisTitle;

  /// No description provided for @acceptanceAnalysisHint.
  ///
  /// In en, this message translates to:
  /// **'Ask Agent to analyze the verdict, checks, errors, and evidence references.'**
  String get acceptanceAnalysisHint;

  /// No description provided for @acceptanceAnalyzeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Analyze in current session'**
  String get acceptanceAnalyzeCurrent;

  /// No description provided for @acceptanceAnalyzeNew.
  ///
  /// In en, this message translates to:
  /// **'Analyze in new session'**
  String get acceptanceAnalyzeNew;

  /// No description provided for @acceptanceAnalysisNoSession.
  ///
  /// In en, this message translates to:
  /// **'This run has no source session. You can analyze it in a new session.'**
  String get acceptanceAnalysisNoSession;

  /// No description provided for @sessionReplyUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unable to retrieve the reply'**
  String get sessionReplyUnavailable;

  /// No description provided for @sessionFetchingReply.
  ///
  /// In en, this message translates to:
  /// **'Retrieving the reply…'**
  String get sessionFetchingReply;

  /// No description provided for @sessionReplyRetryCountdown.
  ///
  /// In en, this message translates to:
  /// **'Retrying automatically in {seconds}s'**
  String sessionReplyRetryCountdown(int seconds);

  /// No description provided for @sessionRetryFetchNow.
  ///
  /// In en, this message translates to:
  /// **'Retry now'**
  String get sessionRetryFetchNow;

  /// No description provided for @sessionRemoveAttachment.
  ///
  /// In en, this message translates to:
  /// **'Remove attachment'**
  String get sessionRemoveAttachment;

  /// No description provided for @sessionReplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Reply failed'**
  String get sessionReplyFailed;

  /// No description provided for @sessionRetryReply.
  ///
  /// In en, this message translates to:
  /// **'Retry reply'**
  String get sessionRetryReply;

  /// No description provided for @sessionOutboxDeliveryUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unable to confirm delivery. Check the original task.'**
  String get sessionOutboxDeliveryUnconfirmed;

  /// No description provided for @sessionOutboxAttachmentFailures.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, one{1 attachment failed} other{{count} attachments failed}}'**
  String sessionOutboxAttachmentFailures(int count);

  /// No description provided for @callMute.
  ///
  /// In en, this message translates to:
  /// **'Mute microphone'**
  String get callMute;

  /// No description provided for @callUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute microphone'**
  String get callUnmute;

  /// No description provided for @callMuted.
  ///
  /// In en, this message translates to:
  /// **'Microphone muted'**
  String get callMuted;

  /// No description provided for @callReceived.
  ///
  /// In en, this message translates to:
  /// **'Received.'**
  String get callReceived;

  /// No description provided for @callDetailsInChat.
  ///
  /// In en, this message translates to:
  /// **'I’ve left the details in the conversation.'**
  String get callDetailsInChat;

  /// No description provided for @callConnectionFailed.
  ///
  /// In en, this message translates to:
  /// **'The voice call stopped. Check your microphone and voice settings, or continue by typing.'**
  String get callConnectionFailed;

  /// No description provided for @callReplyFrequency.
  ///
  /// In en, this message translates to:
  /// **'Spoken replies'**
  String get callReplyFrequency;

  /// No description provided for @callReplyAll.
  ///
  /// In en, this message translates to:
  /// **'All replies'**
  String get callReplyAll;

  /// No description provided for @callReplyResults.
  ///
  /// In en, this message translates to:
  /// **'Acknowledgment and results'**
  String get callReplyResults;

  /// No description provided for @callReplyFrequencyHelp.
  ///
  /// In en, this message translates to:
  /// **'Progress stays visible in the conversation.'**
  String get callReplyFrequencyHelp;

  /// No description provided for @callRealtimeModel.
  ///
  /// In en, this message translates to:
  /// **'Realtime voice model'**
  String get callRealtimeModel;

  /// No description provided for @callRealtimeModelHelp.
  ///
  /// In en, this message translates to:
  /// **'Sends microphone audio and short announcements to the configured provider. Available in desktop and mobile apps.'**
  String get callRealtimeModelHelp;

  /// No description provided for @callRealtimeEndpoint.
  ///
  /// In en, this message translates to:
  /// **'Realtime WebSocket URL'**
  String get callRealtimeEndpoint;

  /// No description provided for @callRealtimeModelName.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get callRealtimeModelName;

  /// No description provided for @callRealtimeVoiceName.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get callRealtimeVoiceName;

  /// No description provided for @callRealtimeApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get callRealtimeApiKey;

  /// No description provided for @callRealtimeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a secure WebSocket URL, model, voice, and API key.'**
  String get callRealtimeInvalid;

  /// No description provided for @callRealtimeTest.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get callRealtimeTest;

  /// No description provided for @callRealtimeTestSucceeded.
  ///
  /// In en, this message translates to:
  /// **'Realtime model connected.'**
  String get callRealtimeTestSucceeded;

  /// No description provided for @callRealtimeTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the realtime model. Check the endpoint and credentials.'**
  String get callRealtimeTestFailed;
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
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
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
