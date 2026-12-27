import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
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
/// import 'l10n/app_localizations.dart';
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
    Locale('bn'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SAIC CAMPUS'**
  String get appTitle;

  /// No description provided for @foundationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Architecture & Foundation Shell'**
  String get foundationSubtitle;

  /// No description provided for @placeholderThemeNotice.
  ///
  /// In en, this message translates to:
  /// **'Neutral placeholder theme pending official SAIC Institute brand assets.'**
  String get placeholderThemeNotice;

  /// No description provided for @defaultTimezoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Default Timezone: Asia/Dhaka'**
  String get defaultTimezoneLabel;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageBangla.
  ///
  /// In en, this message translates to:
  /// **'বাংলা'**
  String get languageBangla;

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get loginTitle;

  /// No description provided for @loginSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Student & Teacher Academic Portal'**
  String get loginSubtitle;

  /// No description provided for @emailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email Address'**
  String get emailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @fullNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Full Name'**
  String get fullNameLabel;

  /// No description provided for @phoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone Number'**
  String get phoneLabel;

  /// No description provided for @studentIdLabel.
  ///
  /// In en, this message translates to:
  /// **'Student ID Number'**
  String get studentIdLabel;

  /// No description provided for @signInButton.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInButton;

  /// No description provided for @registerStudentLink.
  ///
  /// In en, this message translates to:
  /// **'New student? Register & verify College ID'**
  String get registerStudentLink;

  /// No description provided for @registrationTitle.
  ///
  /// In en, this message translates to:
  /// **'Student Registration'**
  String get registrationTitle;

  /// No description provided for @programLabel.
  ///
  /// In en, this message translates to:
  /// **'Program'**
  String get programLabel;

  /// No description provided for @departmentLabel.
  ///
  /// In en, this message translates to:
  /// **'Department'**
  String get departmentLabel;

  /// No description provided for @sessionLabel.
  ///
  /// In en, this message translates to:
  /// **'Academic Session'**
  String get sessionLabel;

  /// No description provided for @termLabel.
  ///
  /// In en, this message translates to:
  /// **'Term / Semester'**
  String get termLabel;

  /// No description provided for @batchLabel.
  ///
  /// In en, this message translates to:
  /// **'Batch'**
  String get batchLabel;

  /// No description provided for @sectionLabel.
  ///
  /// In en, this message translates to:
  /// **'Section'**
  String get sectionLabel;

  /// No description provided for @collegeIdSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'College ID Card Upload'**
  String get collegeIdSectionTitle;

  /// No description provided for @attachCollegeIdButton.
  ///
  /// In en, this message translates to:
  /// **'Attach College ID Image'**
  String get attachCollegeIdButton;

  /// No description provided for @collegeIdAttachedLabel.
  ///
  /// In en, this message translates to:
  /// **'College ID image attached'**
  String get collegeIdAttachedLabel;

  /// No description provided for @submitRegistrationButton.
  ///
  /// In en, this message translates to:
  /// **'Submit for Verification'**
  String get submitRegistrationButton;

  /// No description provided for @verificationPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification Pending'**
  String get verificationPendingTitle;

  /// No description provided for @verificationPendingBody.
  ///
  /// In en, this message translates to:
  /// **'Your account and College ID submission are awaiting review by SAIC Administration.'**
  String get verificationPendingBody;

  /// No description provided for @verificationUnderReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Under Admin Review'**
  String get verificationUnderReviewTitle;

  /// No description provided for @verificationUnderReviewBody.
  ///
  /// In en, this message translates to:
  /// **'An administrator is currently verifying your College ID card details.'**
  String get verificationUnderReviewBody;

  /// No description provided for @verificationRejectedTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification Rejected'**
  String get verificationRejectedTitle;

  /// No description provided for @verificationSuspendedTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Restricted'**
  String get verificationSuspendedTitle;

  /// No description provided for @rejectionReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason:'**
  String get rejectionReasonLabel;

  /// No description provided for @resubmitButton.
  ///
  /// In en, this message translates to:
  /// **'Resubmit Verification'**
  String get resubmitButton;

  /// No description provided for @refreshStatusButton.
  ///
  /// In en, this message translates to:
  /// **'Refresh Status'**
  String get refreshStatusButton;

  /// No description provided for @signOutButton.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOutButton;

  /// No description provided for @studentHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Student Portal'**
  String get studentHomeTitle;

  /// No description provided for @verifiedBadge.
  ///
  /// In en, this message translates to:
  /// **'Verified Student'**
  String get verifiedBadge;

  /// No description provided for @teacherHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Teacher Portal'**
  String get teacherHomeTitle;

  /// No description provided for @assignedClassesTitle.
  ///
  /// In en, this message translates to:
  /// **'Assigned Classes'**
  String get assignedClassesTitle;

  /// No description provided for @noClassesAssigned.
  ///
  /// In en, this message translates to:
  /// **'No classes have been assigned to your account yet.'**
  String get noClassesAssigned;

  /// No description provided for @teacherPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Setup Pending'**
  String get teacherPendingTitle;

  /// No description provided for @teacherPendingBody.
  ///
  /// In en, this message translates to:
  /// **'Your teacher account invitation has been created. Please check your email for the invitation link to set your password and activate your account.'**
  String get teacherPendingBody;

  /// No description provided for @homeTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get homeTabLabel;

  /// No description provided for @routineTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get routineTabLabel;

  /// No description provided for @materialsTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Materials'**
  String get materialsTabLabel;

  /// No description provided for @academicsTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Academics'**
  String get academicsTabLabel;

  /// No description provided for @settingsTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTabLabel;

  /// No description provided for @noticesTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Notices'**
  String get noticesTabLabel;

  /// No description provided for @classesTabLabel.
  ///
  /// In en, this message translates to:
  /// **'My Classes'**
  String get classesTabLabel;

  /// No description provided for @profileTabLabel.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTabLabel;

  /// No description provided for @digitalIdDrawerLabel.
  ///
  /// In en, this message translates to:
  /// **'Digital ID card'**
  String get digitalIdDrawerLabel;

  /// No description provided for @securityDrawerLabel.
  ///
  /// In en, this message translates to:
  /// **'Security & verification'**
  String get securityDrawerLabel;

  /// No description provided for @notificationsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTooltip;

  /// No description provided for @greetingMorning.
  ///
  /// In en, this message translates to:
  /// **'Good morning,'**
  String get greetingMorning;

  /// No description provided for @greetingAfternoon.
  ///
  /// In en, this message translates to:
  /// **'Good afternoon,'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In en, this message translates to:
  /// **'Good evening,'**
  String get greetingEvening;

  /// No description provided for @retryButton.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retryButton;

  /// No description provided for @cancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelButton;

  /// No description provided for @signOutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out of SAIC CAMPUS?'**
  String get signOutConfirmTitle;

  /// No description provided for @signOutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need to sign in again to access your academic portal.'**
  String get signOutConfirmMessage;

  /// No description provided for @phase4ScheduledBadge.
  ///
  /// In en, this message translates to:
  /// **'Phase 4'**
  String get phase4ScheduledBadge;

  /// No description provided for @phase5ScheduledBadge.
  ///
  /// In en, this message translates to:
  /// **'Phase 5'**
  String get phase5ScheduledBadge;

  /// No description provided for @phase6ScheduledBadge.
  ///
  /// In en, this message translates to:
  /// **'Phase 6'**
  String get phase6ScheduledBadge;

  /// No description provided for @academicDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Academic Profile'**
  String get academicDetailsTitle;

  /// No description provided for @accountSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Settings'**
  String get accountSettingsTitle;

  /// No description provided for @languagePreferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languagePreferenceLabel;

  /// No description provided for @themePreferenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get themePreferenceLabel;

  /// No description provided for @themeSystemLabel.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystemLabel;

  /// No description provided for @themeLightLabel.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLightLabel;

  /// No description provided for @themeDarkLabel.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDarkLabel;

  /// No description provided for @accountStatusLabel.
  ///
  /// In en, this message translates to:
  /// **'Account Status'**
  String get accountStatusLabel;

  /// No description provided for @emailAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get emailAddressLabel;

  /// No description provided for @privacyIdNotice.
  ///
  /// In en, this message translates to:
  /// **'College ID documents remain strictly private and are never exposed on profile screens.'**
  String get privacyIdNotice;

  /// No description provided for @todayScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Schedule'**
  String get todayScheduleTitle;

  /// No description provided for @nextClassTitle.
  ///
  /// In en, this message translates to:
  /// **'Next Upcoming Class'**
  String get nextClassTitle;

  /// No description provided for @attendanceOverviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Attendance Overview'**
  String get attendanceOverviewTitle;

  /// No description provided for @recentNoticesTitle.
  ///
  /// In en, this message translates to:
  /// **'Recent Notices'**
  String get recentNoticesTitle;

  /// No description provided for @upcomingExamsTitle.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Exams & Assessments'**
  String get upcomingExamsTitle;

  /// No description provided for @pendingAssignmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending Assignments'**
  String get pendingAssignmentsTitle;

  /// No description provided for @enrolledSubjectsTitle.
  ///
  /// In en, this message translates to:
  /// **'Enrolled Subjects'**
  String get enrolledSubjectsTitle;

  /// No description provided for @quickActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Quick Navigation'**
  String get quickActionsTitle;

  /// No description provided for @noEnrolledSubjectsBody.
  ///
  /// In en, this message translates to:
  /// **'No active subject offerings are published for your section yet.'**
  String get noEnrolledSubjectsBody;

  /// No description provided for @routineEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Routine Published Yet'**
  String get routineEmptyTitle;

  /// No description provided for @routineEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Daily and weekly timetables will appear here once class routine management launches in Phase 4.'**
  String get routineEmptyBody;

  /// No description provided for @dailyViewLabel.
  ///
  /// In en, this message translates to:
  /// **'Daily'**
  String get dailyViewLabel;

  /// No description provided for @weeklyViewLabel.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get weeklyViewLabel;

  /// No description provided for @todayButtonLabel.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get todayButtonLabel;

  /// No description provided for @studyMaterialsTitle.
  ///
  /// In en, this message translates to:
  /// **'Study Materials'**
  String get studyMaterialsTitle;

  /// No description provided for @allSubjectsFilter.
  ///
  /// In en, this message translates to:
  /// **'All Subjects'**
  String get allSubjectsFilter;

  /// No description provided for @materialsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Study Materials Yet'**
  String get materialsEmptyTitle;

  /// No description provided for @materialsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Subject PDFs, lecture notes, and reference links uploaded by faculty will appear here starting in Phase 5.'**
  String get materialsEmptyBody;

  /// No description provided for @noticesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notices & Announcements'**
  String get noticesTitle;

  /// No description provided for @noticesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Notices Published'**
  String get noticesEmptyTitle;

  /// No description provided for @noticesEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Institutional announcements and department notices will appear here starting in Phase 5.'**
  String get noticesEmptyBody;

  /// No description provided for @routineUnavailableDesc.
  ///
  /// In en, this message translates to:
  /// **'Class routine publishing activates in Phase 4. Review your active subjects below.'**
  String get routineUnavailableDesc;

  /// No description provided for @attendanceUnavailableDesc.
  ///
  /// In en, this message translates to:
  /// **'Subject-wise attendance tracking and eligibility overview activate in Phase 4.'**
  String get attendanceUnavailableDesc;

  /// No description provided for @noticesUnavailableDesc.
  ///
  /// In en, this message translates to:
  /// **'Official college and department notices activate in Phase 5.'**
  String get noticesUnavailableDesc;

  /// No description provided for @examsUnavailableDesc.
  ///
  /// In en, this message translates to:
  /// **'Examination schedules and configurable grading views activate in Phase 6.'**
  String get examsUnavailableDesc;

  /// No description provided for @assignmentsUnavailableDesc.
  ///
  /// In en, this message translates to:
  /// **'Assignment tasks and submission deadlines activate in Phase 5.'**
  String get assignmentsUnavailableDesc;

  /// No description provided for @creditHoursShort.
  ///
  /// In en, this message translates to:
  /// **'Credits'**
  String get creditHoursShort;

  /// No description provided for @teacherSummaryTitle.
  ///
  /// In en, this message translates to:
  /// **'Teaching Summary'**
  String get teacherSummaryTitle;

  /// No description provided for @assignedSubjectsCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Assigned Subjects'**
  String get assignedSubjectsCountLabel;

  /// No description provided for @assignedSectionsCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Assigned Sections'**
  String get assignedSectionsCountLabel;

  /// No description provided for @designationLabel.
  ///
  /// In en, this message translates to:
  /// **'Designation'**
  String get designationLabel;

  /// No description provided for @todayTeachingScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Today\'s Teaching Schedule'**
  String get todayTeachingScheduleTitle;

  /// No description provided for @teacherRoutineEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Your assigned teaching timetable will appear here once routine scheduling activates in Phase 4.'**
  String get teacherRoutineEmptyBody;

  /// No description provided for @teacherMyClassesTitle.
  ///
  /// In en, this message translates to:
  /// **'My Assigned Classes'**
  String get teacherMyClassesTitle;

  /// No description provided for @classDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Class Roster & Details'**
  String get classDetailsTitle;

  /// No description provided for @verifiedStudentsLabel.
  ///
  /// In en, this message translates to:
  /// **'Verified Students'**
  String get verifiedStudentsLabel;

  /// No description provided for @noEnrolledStudentsBody.
  ///
  /// In en, this message translates to:
  /// **'No verified students are enrolled in this section yet.'**
  String get noEnrolledStudentsBody;

  /// No description provided for @rosterPermissionNotice.
  ///
  /// In en, this message translates to:
  /// **'Your account does not currently have attendance.read permission to view student rosters.'**
  String get rosterPermissionNotice;

  /// No description provided for @viewRosterLabel.
  ///
  /// In en, this message translates to:
  /// **'View Class Roster'**
  String get viewRosterLabel;

  /// No description provided for @notificationsSheetBody.
  ///
  /// In en, this message translates to:
  /// **'Push notifications and real-time alert feeds are scheduled for a later phase.'**
  String get notificationsSheetBody;

  /// No description provided for @markAttendanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Mark Class Attendance'**
  String get markAttendanceTitle;

  /// No description provided for @submitAttendanceButton.
  ///
  /// In en, this message translates to:
  /// **'Submit Attendance'**
  String get submitAttendanceButton;

  /// No description provided for @attendanceSubmittedMessage.
  ///
  /// In en, this message translates to:
  /// **'Attendance session saved successfully.'**
  String get attendanceSubmittedMessage;

  /// No description provided for @attendanceNoSessionsBody.
  ///
  /// In en, this message translates to:
  /// **'No attendance sessions have been recorded for your enrollment yet.'**
  String get attendanceNoSessionsBody;

  /// No description provided for @overallAttendanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Overall Attendance'**
  String get overallAttendanceLabel;

  /// No description provided for @assignmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Assignments'**
  String get assignmentsTitle;

  /// No description provided for @submitAssignmentButton.
  ///
  /// In en, this message translates to:
  /// **'Submit Assignment'**
  String get submitAssignmentButton;

  /// No description provided for @assignmentSubmittedMessage.
  ///
  /// In en, this message translates to:
  /// **'Assignment submitted successfully.'**
  String get assignmentSubmittedMessage;

  /// No description provided for @noAssignmentsBody.
  ///
  /// In en, this message translates to:
  /// **'No published assignments yet.'**
  String get noAssignmentsBody;

  /// No description provided for @examResultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Exam Results'**
  String get examResultsTitle;

  /// No description provided for @noResultsPublishedBody.
  ///
  /// In en, this message translates to:
  /// **'No published exam results are available yet.'**
  String get noResultsPublishedBody;

  /// No description provided for @gradingNotConfiguredLabel.
  ///
  /// In en, this message translates to:
  /// **'Marks only (grading scale not configured)'**
  String get gradingNotConfiguredLabel;

  /// No description provided for @downloadMaterialButton.
  ///
  /// In en, this message translates to:
  /// **'Get Download Link'**
  String get downloadMaterialButton;

  /// No description provided for @enterMarksButton.
  ///
  /// In en, this message translates to:
  /// **'Enter Marks'**
  String get enterMarksButton;

  /// No description provided for @saveMarksButton.
  ///
  /// In en, this message translates to:
  /// **'Save Marks'**
  String get saveMarksButton;

  /// No description provided for @marksSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Exam marks saved successfully.'**
  String get marksSavedMessage;

  /// No description provided for @teacherMaterialsTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage Study Materials'**
  String get teacherMaterialsTitle;

  /// No description provided for @uploadMaterialButton.
  ///
  /// In en, this message translates to:
  /// **'Upload Material'**
  String get uploadMaterialButton;

  /// No description provided for @materialUploadedMessage.
  ///
  /// In en, this message translates to:
  /// **'Study material uploaded successfully.'**
  String get materialUploadedMessage;

  /// No description provided for @materialStatusUpdatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Material status updated.'**
  String get materialStatusUpdatedMessage;

  /// No description provided for @teacherAssignmentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage Assignments'**
  String get teacherAssignmentsTitle;

  /// No description provided for @createAssignmentButton.
  ///
  /// In en, this message translates to:
  /// **'Create Assignment'**
  String get createAssignmentButton;

  /// No description provided for @assignmentCreatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Assignment created successfully.'**
  String get assignmentCreatedMessage;

  /// No description provided for @publishButton.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get publishButton;

  /// No description provided for @archiveButton.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get archiveButton;

  /// No description provided for @viewSubmissionsButton.
  ///
  /// In en, this message translates to:
  /// **'Submissions'**
  String get viewSubmissionsButton;

  /// No description provided for @gradeSubmissionButton.
  ///
  /// In en, this message translates to:
  /// **'Grade'**
  String get gradeSubmissionButton;

  /// No description provided for @submissionGradedMessage.
  ///
  /// In en, this message translates to:
  /// **'Submission graded successfully.'**
  String get submissionGradedMessage;

  /// No description provided for @attachFileButton.
  ///
  /// In en, this message translates to:
  /// **'Attach File'**
  String get attachFileButton;

  /// No description provided for @noSubmissionsBody.
  ///
  /// In en, this message translates to:
  /// **'No student submissions yet.'**
  String get noSubmissionsBody;

  /// No description provided for @examScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Exam Schedule'**
  String get examScheduleTitle;

  /// No description provided for @examScheduleEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'No published exam schedule is available yet.'**
  String get examScheduleEmptyBody;

  /// No description provided for @venueLabel.
  ///
  /// In en, this message translates to:
  /// **'Venue'**
  String get venueLabel;

  /// No description provided for @teacherDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Teacher Directory'**
  String get teacherDirectoryTitle;

  /// No description provided for @teacherDirectoryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'No faculty profiles match your search.'**
  String get teacherDirectoryEmptyBody;

  /// No description provided for @searchTeachersHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name, designation, or department...'**
  String get searchTeachersHint;

  /// No description provided for @offlineCachedBanner.
  ///
  /// In en, this message translates to:
  /// **'Showing offline cached data. Pull to refresh when connected.'**
  String get offlineCachedBanner;

  /// No description provided for @editPhoneButton.
  ///
  /// In en, this message translates to:
  /// **'Update Phone'**
  String get editPhoneButton;

  /// No description provided for @phoneUpdatedMessage.
  ///
  /// In en, this message translates to:
  /// **'Phone number updated successfully.'**
  String get phoneUpdatedMessage;

  /// No description provided for @changePasswordButton.
  ///
  /// In en, this message translates to:
  /// **'Change Password'**
  String get changePasswordButton;

  /// No description provided for @currentPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Current Password'**
  String get currentPasswordLabel;

  /// No description provided for @newPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'New Password'**
  String get newPasswordLabel;

  /// No description provided for @passwordChangedMessage.
  ///
  /// In en, this message translates to:
  /// **'Password changed successfully.'**
  String get passwordChangedMessage;

  /// No description provided for @openAttachmentButton.
  ///
  /// In en, this message translates to:
  /// **'Open Attachment'**
  String get openAttachmentButton;

  /// No description provided for @returnForRevisionButton.
  ///
  /// In en, this message translates to:
  /// **'Return for Revision'**
  String get returnForRevisionButton;

  /// No description provided for @markUnderReviewButton.
  ///
  /// In en, this message translates to:
  /// **'Under Review'**
  String get markUnderReviewButton;

  /// No description provided for @revisionFeedbackHint.
  ///
  /// In en, this message translates to:
  /// **'Enter revision feedback for student...'**
  String get revisionFeedbackHint;

  /// No description provided for @classCancelledLabel.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get classCancelledLabel;

  /// No description provided for @classRescheduledLabel.
  ///
  /// In en, this message translates to:
  /// **'Rescheduled'**
  String get classRescheduledLabel;

  /// No description provided for @notificationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationsTitle;

  /// No description provided for @notificationsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No notifications yet'**
  String get notificationsEmptyTitle;

  /// No description provided for @notificationsEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Updates about notices, assignments, routine changes, and results will appear here.'**
  String get notificationsEmptyBody;

  /// No description provided for @markAllReadButton.
  ///
  /// In en, this message translates to:
  /// **'Mark all read'**
  String get markAllReadButton;

  /// No description provided for @notificationPreferencesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notification Preferences'**
  String get notificationPreferencesTitle;

  /// No description provided for @pushNotificationsLabel.
  ///
  /// In en, this message translates to:
  /// **'Push notifications'**
  String get pushNotificationsLabel;

  /// No description provided for @inAppNotificationsLabel.
  ///
  /// In en, this message translates to:
  /// **'In-app notifications'**
  String get inAppNotificationsLabel;

  /// No description provided for @pushPermissionDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Push notifications are disabled'**
  String get pushPermissionDeniedTitle;

  /// No description provided for @pushPermissionDeniedBody.
  ///
  /// In en, this message translates to:
  /// **'Enable notifications in your device settings to receive real-time alerts. In-app notifications will still appear here.'**
  String get pushPermissionDeniedBody;

  /// No description provided for @pushNotConfiguredBody.
  ///
  /// In en, this message translates to:
  /// **'Push delivery is not configured on this build. In-app notifications remain active.'**
  String get pushNotConfiguredBody;

  /// No description provided for @categoryNotice.
  ///
  /// In en, this message translates to:
  /// **'Notices'**
  String get categoryNotice;

  /// No description provided for @categoryAssignment.
  ///
  /// In en, this message translates to:
  /// **'Assignments'**
  String get categoryAssignment;

  /// No description provided for @categoryAttendance.
  ///
  /// In en, this message translates to:
  /// **'Attendance'**
  String get categoryAttendance;

  /// No description provided for @categoryResult.
  ///
  /// In en, this message translates to:
  /// **'Results'**
  String get categoryResult;

  /// No description provided for @categoryRoutine.
  ///
  /// In en, this message translates to:
  /// **'Class Routine'**
  String get categoryRoutine;

  /// No description provided for @categoryVerification.
  ///
  /// In en, this message translates to:
  /// **'Account Verification'**
  String get categoryVerification;

  /// No description provided for @categorySystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get categorySystem;

  /// No description provided for @preferencesSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Notification preferences saved.'**
  String get preferencesSavedMessage;

  /// No description provided for @portalTagline.
  ///
  /// In en, this message translates to:
  /// **'Learn • Manage • Grow'**
  String get portalTagline;

  /// No description provided for @teacherPortalTagline.
  ///
  /// In en, this message translates to:
  /// **'Teach • Guide • Inspire'**
  String get teacherPortalTagline;

  /// No description provided for @viewAllLabel.
  ///
  /// In en, this message translates to:
  /// **'View All'**
  String get viewAllLabel;

  /// No description provided for @quickRoutineSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View Class Routine'**
  String get quickRoutineSubtitle;

  /// No description provided for @quickAttendanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Check Your Attendance'**
  String get quickAttendanceSubtitle;

  /// No description provided for @quickAssignmentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View & Submit'**
  String get quickAssignmentsSubtitle;

  /// No description provided for @quickResultsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Check Your Results'**
  String get quickResultsSubtitle;

  /// No description provided for @quickExamsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Upcoming Exams'**
  String get quickExamsSubtitle;

  /// No description provided for @quickTeachersSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Find Your Teachers'**
  String get quickTeachersSubtitle;

  /// No description provided for @verifiedFacultyBadge.
  ///
  /// In en, this message translates to:
  /// **'Verified Faculty'**
  String get verifiedFacultyBadge;

  /// No description provided for @authPersonalDetails.
  ///
  /// In en, this message translates to:
  /// **'Personal details'**
  String get authPersonalDetails;

  /// No description provided for @authAccountDetails.
  ///
  /// In en, this message translates to:
  /// **'Account details'**
  String get authAccountDetails;

  /// No description provided for @authAcademicDetails.
  ///
  /// In en, this message translates to:
  /// **'Academic details'**
  String get authAcademicDetails;

  /// No description provided for @authShowPassword.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get authShowPassword;

  /// No description provided for @authHidePassword.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get authHidePassword;

  /// No description provided for @authIdRequirements.
  ///
  /// In en, this message translates to:
  /// **'Choose a clear JPG, PNG or WebP image up to 5 MB.'**
  String get authIdRequirements;

  /// No description provided for @authImagePreview.
  ///
  /// In en, this message translates to:
  /// **'College ID preview'**
  String get authImagePreview;

  /// No description provided for @authSubmitting.
  ///
  /// In en, this message translates to:
  /// **'Submitting…'**
  String get authSubmitting;

  /// No description provided for @authTeacherRegistration.
  ///
  /// In en, this message translates to:
  /// **'Teacher registration'**
  String get authTeacherRegistration;

  /// No description provided for @authTeacherId.
  ///
  /// In en, this message translates to:
  /// **'Unique Teacher ID (optional)'**
  String get authTeacherId;

  /// No description provided for @authTeacherIdHint.
  ///
  /// In en, this message translates to:
  /// **'Generated if left blank'**
  String get authTeacherIdHint;

  /// No description provided for @authOptionalPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone number (optional)'**
  String get authOptionalPhone;

  /// No description provided for @authDesignation.
  ///
  /// In en, this message translates to:
  /// **'Designation'**
  String get authDesignation;

  /// No description provided for @authQualification.
  ///
  /// In en, this message translates to:
  /// **'Qualification (optional)'**
  String get authQualification;

  /// No description provided for @authInstitution.
  ///
  /// In en, this message translates to:
  /// **'College / Institution'**
  String get authInstitution;

  /// No description provided for @authCampusBranch.
  ///
  /// In en, this message translates to:
  /// **'Campus branch'**
  String get authCampusBranch;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get authPasswordHint;

  /// No description provided for @authTeacherReceived.
  ///
  /// In en, this message translates to:
  /// **'Registration received'**
  String get authTeacherReceived;

  /// No description provided for @authTeacherReview.
  ///
  /// In en, this message translates to:
  /// **'Your registration is awaiting admin confirmation. You will receive an email when your account is active.'**
  String get authTeacherReview;

  /// No description provided for @authBackToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Back to sign in'**
  String get authBackToSignIn;

  /// No description provided for @authRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authRecoveryTitle;

  /// No description provided for @authRecoveryIntro.
  ///
  /// In en, this message translates to:
  /// **'Enter your registered email to receive a 6-digit code, then set a new password.'**
  String get authRecoveryIntro;

  /// No description provided for @authRegisteredEmail.
  ///
  /// In en, this message translates to:
  /// **'Registered email'**
  String get authRegisteredEmail;

  /// No description provided for @authResetCode.
  ///
  /// In en, this message translates to:
  /// **'6-digit reset code'**
  String get authResetCode;

  /// No description provided for @authSendCode.
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get authSendCode;

  /// No description provided for @authResendCode.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get authResendCode;

  /// No description provided for @authConfirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm new password'**
  String get authConfirmPassword;

  /// No description provided for @authResendWait.
  ///
  /// In en, this message translates to:
  /// **'Resend available in'**
  String get authResendWait;

  /// No description provided for @authAutoFill.
  ///
  /// In en, this message translates to:
  /// **'Auto-fill'**
  String get authAutoFill;

  /// No description provided for @authRememberMe.
  ///
  /// In en, this message translates to:
  /// **'Remember me'**
  String get authRememberMe;

  /// No description provided for @authAssignedTeacherId.
  ///
  /// In en, this message translates to:
  /// **'Assigned teacher ID'**
  String get authAssignedTeacherId;

  /// No description provided for @authIdRequired.
  ///
  /// In en, this message translates to:
  /// **'Attach a College ID image before submitting.'**
  String get authIdRequired;

  /// No description provided for @authTeacherSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit teacher registration'**
  String get authTeacherSubmit;

  /// No description provided for @campusMessagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Campus messages'**
  String get campusMessagesTitle;

  /// No description provided for @campusSearchContacts.
  ///
  /// In en, this message translates to:
  /// **'Search by ID or name'**
  String get campusSearchContacts;

  /// No description provided for @campusNoContacts.
  ///
  /// In en, this message translates to:
  /// **'No contacts found. Try another search.'**
  String get campusNoContacts;

  /// No description provided for @campusNoMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Write a message to start.'**
  String get campusNoMessages;

  /// No description provided for @campusWriteMessage.
  ///
  /// In en, this message translates to:
  /// **'Write a message'**
  String get campusWriteMessage;

  /// No description provided for @campusSendMessage.
  ///
  /// In en, this message translates to:
  /// **'Send message'**
  String get campusSendMessage;

  /// No description provided for @campusMessageFailed.
  ///
  /// In en, this message translates to:
  /// **'Message could not be sent. Your draft is preserved. Check your connection and retry.'**
  String get campusMessageFailed;

  /// No description provided for @studentUpcomingWork.
  ///
  /// In en, this message translates to:
  /// **'Upcoming work'**
  String get studentUpcomingWork;

  /// No description provided for @studentDueLabel.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get studentDueLabel;

  /// No description provided for @studentSelectDate.
  ///
  /// In en, this message translates to:
  /// **'Select date'**
  String get studentSelectDate;

  /// No description provided for @studentSubmissionNotes.
  ///
  /// In en, this message translates to:
  /// **'Submission notes'**
  String get studentSubmissionNotes;

  /// No description provided for @studentMaxMarks.
  ///
  /// In en, this message translates to:
  /// **'Maximum marks'**
  String get studentMaxMarks;

  /// No description provided for @studentFeedbackLabel.
  ///
  /// In en, this message translates to:
  /// **'Feedback'**
  String get studentFeedbackLabel;

  /// No description provided for @studentUnreadLabel.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get studentUnreadLabel;

  /// No description provided for @studentInstitutionResults.
  ///
  /// In en, this message translates to:
  /// **'Institutional results'**
  String get studentInstitutionResults;

  /// No description provided for @studentExternalResults.
  ///
  /// In en, this message translates to:
  /// **'External board result'**
  String get studentExternalResults;

  /// No description provided for @studentRecentAttendance.
  ///
  /// In en, this message translates to:
  /// **'Recent attendance records'**
  String get studentRecentAttendance;

  /// No description provided for @studentPresent.
  ///
  /// In en, this message translates to:
  /// **'Present'**
  String get studentPresent;

  /// No description provided for @studentLate.
  ///
  /// In en, this message translates to:
  /// **'Late'**
  String get studentLate;

  /// No description provided for @studentAbsent.
  ///
  /// In en, this message translates to:
  /// **'Absent'**
  String get studentAbsent;

  /// No description provided for @studentExcused.
  ///
  /// In en, this message translates to:
  /// **'Excused'**
  String get studentExcused;

  /// No description provided for @guideStudentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Guide students'**
  String get guideStudentsTitle;

  /// No description provided for @guideAddStudent.
  ///
  /// In en, this message translates to:
  /// **'Add student information'**
  String get guideAddStudent;

  /// No description provided for @guideRollLabel.
  ///
  /// In en, this message translates to:
  /// **'College student ID / roll'**
  String get guideRollLabel;

  /// No description provided for @guideCreateAccount.
  ///
  /// In en, this message translates to:
  /// **'Also create a verified student account'**
  String get guideCreateAccount;

  /// No description provided for @guideInitialPassword.
  ///
  /// In en, this message translates to:
  /// **'Initial password (minimum 8 characters)'**
  String get guideInitialPassword;

  /// No description provided for @guidePreRegistered.
  ///
  /// In en, this message translates to:
  /// **'Pre-registered students'**
  String get guidePreRegistered;

  /// No description provided for @guideActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get guideActive;

  /// No description provided for @guideWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting'**
  String get guideWaiting;

  /// No description provided for @guideSaveStudent.
  ///
  /// In en, this message translates to:
  /// **'Save student'**
  String get guideSaveStudent;

  /// No description provided for @guideRequiredFields.
  ///
  /// In en, this message translates to:
  /// **'Enter the roll, name and a complete cohort.'**
  String get guideRequiredFields;

  /// No description provided for @guideSaved.
  ///
  /// In en, this message translates to:
  /// **'Student record saved for roll auto-fill.'**
  String get guideSaved;

  /// No description provided for @guideAccountCreated.
  ///
  /// In en, this message translates to:
  /// **'Student account created and verified.'**
  String get guideAccountCreated;

  /// No description provided for @teacherReviewed.
  ///
  /// In en, this message translates to:
  /// **'Reviewed submissions'**
  String get teacherReviewed;

  /// No description provided for @academicFileRequirements.
  ///
  /// In en, this message translates to:
  /// **'PDF, JPG, PNG, WebP, DOCX, PPTX or XLSX · up to 25 MB'**
  String get academicFileRequirements;

  /// No description provided for @idCardQrTitle.
  ///
  /// In en, this message translates to:
  /// **'Verification QR'**
  String get idCardQrTitle;

  /// No description provided for @idCardQrHint.
  ///
  /// In en, this message translates to:
  /// **'Show this code at campus desk or library for quick identity verification.'**
  String get idCardQrHint;

  /// No description provided for @idCardEmergencyTitle.
  ///
  /// In en, this message translates to:
  /// **'Campus Emergency & Policy'**
  String get idCardEmergencyTitle;

  /// No description provided for @idCardFlipHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to flip card'**
  String get idCardFlipHint;

  /// No description provided for @homeUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up Next'**
  String get homeUpNext;

  /// No description provided for @homeClassInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress now'**
  String get homeClassInProgress;

  /// No description provided for @homeStartsIn.
  ///
  /// In en, this message translates to:
  /// **'Starts in {time}'**
  String homeStartsIn(String time);

  /// No description provided for @homeAttendanceWarning.
  ///
  /// In en, this message translates to:
  /// **'Your attendance is below 75%. Please attend upcoming classes to stay eligible.'**
  String get homeAttendanceWarning;

  /// No description provided for @homeNoClassesToday.
  ///
  /// In en, this message translates to:
  /// **'No scheduled classes left today.'**
  String get homeNoClassesToday;

  /// No description provided for @campusServicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Campus Services'**
  String get campusServicesTitle;

  /// No description provided for @servicesFees.
  ///
  /// In en, this message translates to:
  /// **'Tuition & Fees'**
  String get servicesFees;

  /// No description provided for @servicesLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library Loans'**
  String get servicesLibrary;

  /// No description provided for @servicesTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport Routes'**
  String get servicesTransport;

  /// No description provided for @servicesRequests.
  ///
  /// In en, this message translates to:
  /// **'Requests & Leave'**
  String get servicesRequests;

  /// No description provided for @securityTitle.
  ///
  /// In en, this message translates to:
  /// **'Account Security'**
  String get securityTitle;

  /// No description provided for @securityActiveSessions.
  ///
  /// In en, this message translates to:
  /// **'Active Sessions'**
  String get securityActiveSessions;

  /// No description provided for @securityBiometric.
  ///
  /// In en, this message translates to:
  /// **'Biometric Sign-In'**
  String get securityBiometric;

  /// No description provided for @securityTwoFactor.
  ///
  /// In en, this message translates to:
  /// **'Two-Factor Authentication (2FA)'**
  String get securityTwoFactor;

  /// No description provided for @securityEmailVerification.
  ///
  /// In en, this message translates to:
  /// **'Email Verification'**
  String get securityEmailVerification;

  /// No description provided for @feesTotalBilled.
  ///
  /// In en, this message translates to:
  /// **'Total Billed'**
  String get feesTotalBilled;

  /// No description provided for @feesTotalPaid.
  ///
  /// In en, this message translates to:
  /// **'Total Paid'**
  String get feesTotalPaid;

  /// No description provided for @feesTotalDue.
  ///
  /// In en, this message translates to:
  /// **'Balance Due'**
  String get feesTotalDue;

  /// No description provided for @feesUnpaidInvoices.
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get feesUnpaidInvoices;

  /// No description provided for @feesFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get feesFilterAll;

  /// No description provided for @feesFilterUnpaid.
  ///
  /// In en, this message translates to:
  /// **'Due'**
  String get feesFilterUnpaid;

  /// No description provided for @feesFilterPaid.
  ///
  /// In en, this message translates to:
  /// **'Paid'**
  String get feesFilterPaid;

  /// No description provided for @feesNoInvoicesTitle.
  ///
  /// In en, this message translates to:
  /// **'No fee invoices yet'**
  String get feesNoInvoicesTitle;

  /// No description provided for @feesNoInvoicesDesc.
  ///
  /// In en, this message translates to:
  /// **'Your semester tuition and fee invoices will appear here once issued by accounts.'**
  String get feesNoInvoicesDesc;

  /// No description provided for @feesLineItems.
  ///
  /// In en, this message translates to:
  /// **'Fee Breakdown'**
  String get feesLineItems;

  /// No description provided for @feesPayments.
  ///
  /// In en, this message translates to:
  /// **'Payment Receipts'**
  String get feesPayments;

  /// No description provided for @feesDueDate.
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get feesDueDate;

  /// No description provided for @libraryMyLoans.
  ///
  /// In en, this message translates to:
  /// **'My Loans'**
  String get libraryMyLoans;

  /// No description provided for @libraryCatalog.
  ///
  /// In en, this message translates to:
  /// **'Book Catalog'**
  String get libraryCatalog;

  /// No description provided for @libraryActiveLoans.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get libraryActiveLoans;

  /// No description provided for @libraryOverdue.
  ///
  /// In en, this message translates to:
  /// **'Overdue'**
  String get libraryOverdue;

  /// No description provided for @libraryReturned.
  ///
  /// In en, this message translates to:
  /// **'Returned'**
  String get libraryReturned;

  /// No description provided for @libraryFines.
  ///
  /// In en, this message translates to:
  /// **'Fines'**
  String get libraryFines;

  /// No description provided for @librarySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search title, author, or ISBN...'**
  String get librarySearchHint;

  /// No description provided for @libraryNoLoansTitle.
  ///
  /// In en, this message translates to:
  /// **'No borrowed books'**
  String get libraryNoLoansTitle;

  /// No description provided for @libraryNoLoansDesc.
  ///
  /// In en, this message translates to:
  /// **'Books issued to your student account will appear here with due dates.'**
  String get libraryNoLoansDesc;

  /// No description provided for @libraryNoCatalogTitle.
  ///
  /// In en, this message translates to:
  /// **'No matching books'**
  String get libraryNoCatalogTitle;

  /// No description provided for @libraryNoCatalogDesc.
  ///
  /// In en, this message translates to:
  /// **'Try a different keyword or clear your search filter.'**
  String get libraryNoCatalogDesc;

  /// No description provided for @libraryAvailableCopies.
  ///
  /// In en, this message translates to:
  /// **'{available} of {total} available'**
  String libraryAvailableCopies(int available, int total);

  /// No description provided for @transportMyRoute.
  ///
  /// In en, this message translates to:
  /// **'My Assigned Route'**
  String get transportMyRoute;

  /// No description provided for @transportNoAssignmentTitle.
  ///
  /// In en, this message translates to:
  /// **'No transport route assigned'**
  String get transportNoAssignmentTitle;

  /// No description provided for @transportNoAssignmentDesc.
  ///
  /// In en, this message translates to:
  /// **'Contact the campus transport office to enroll in a bus route. Available routes are listed below.'**
  String get transportNoAssignmentDesc;

  /// No description provided for @transportAllRoutes.
  ///
  /// In en, this message translates to:
  /// **'Campus Bus Routes'**
  String get transportAllRoutes;

  /// No description provided for @transportPickupStops.
  ///
  /// In en, this message translates to:
  /// **'Pickup Stops'**
  String get transportPickupStops;

  /// No description provided for @transportDriver.
  ///
  /// In en, this message translates to:
  /// **'Driver'**
  String get transportDriver;

  /// No description provided for @transportVehicle.
  ///
  /// In en, this message translates to:
  /// **'Vehicle'**
  String get transportVehicle;

  /// No description provided for @transportMonthlyFee.
  ///
  /// In en, this message translates to:
  /// **'Monthly Fee'**
  String get transportMonthlyFee;

  /// No description provided for @transportNoRoutesTitle.
  ///
  /// In en, this message translates to:
  /// **'No bus routes published'**
  String get transportNoRoutesTitle;

  /// No description provided for @transportNoRoutesDesc.
  ///
  /// In en, this message translates to:
  /// **'Campus transport routes and schedules will appear here once published.'**
  String get transportNoRoutesDesc;

  /// No description provided for @requestsLeaveTab.
  ///
  /// In en, this message translates to:
  /// **'Leave Requests'**
  String get requestsLeaveTab;

  /// No description provided for @requestsCorrectionsTab.
  ///
  /// In en, this message translates to:
  /// **'Attendance Corrections'**
  String get requestsCorrectionsTab;

  /// No description provided for @requestsNewLeave.
  ///
  /// In en, this message translates to:
  /// **'Apply for Leave'**
  String get requestsNewLeave;

  /// No description provided for @requestsLeaveType.
  ///
  /// In en, this message translates to:
  /// **'Leave Type'**
  String get requestsLeaveType;

  /// No description provided for @requestsFromDate.
  ///
  /// In en, this message translates to:
  /// **'From Date'**
  String get requestsFromDate;

  /// No description provided for @requestsToDate.
  ///
  /// In en, this message translates to:
  /// **'To Date'**
  String get requestsToDate;

  /// No description provided for @requestsReason.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get requestsReason;

  /// No description provided for @requestsReasonHint.
  ///
  /// In en, this message translates to:
  /// **'Briefly explain why you need leave...'**
  String get requestsReasonHint;

  /// No description provided for @requestsSubmit.
  ///
  /// In en, this message translates to:
  /// **'Submit Request'**
  String get requestsSubmit;

  /// No description provided for @requestsCancelLeave.
  ///
  /// In en, this message translates to:
  /// **'Cancel Request'**
  String get requestsCancelLeave;

  /// No description provided for @requestsCancelConfirm.
  ///
  /// In en, this message translates to:
  /// **'Cancel this pending leave request?'**
  String get requestsCancelConfirm;

  /// No description provided for @requestsNoLeavesTitle.
  ///
  /// In en, this message translates to:
  /// **'No leave requests'**
  String get requestsNoLeavesTitle;

  /// No description provided for @requestsNoLeavesDesc.
  ///
  /// In en, this message translates to:
  /// **'Tap Apply for Leave to submit an absence request for review.'**
  String get requestsNoLeavesDesc;

  /// No description provided for @requestsNoCorrectionsTitle.
  ///
  /// In en, this message translates to:
  /// **'No attendance corrections'**
  String get requestsNoCorrectionsTitle;

  /// No description provided for @requestsNoCorrectionsDesc.
  ///
  /// In en, this message translates to:
  /// **'Attendance correction requests submitted on your behalf will appear here.'**
  String get requestsNoCorrectionsDesc;

  /// No description provided for @requestsReviewNote.
  ///
  /// In en, this message translates to:
  /// **'Reviewer note'**
  String get requestsReviewNote;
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
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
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
