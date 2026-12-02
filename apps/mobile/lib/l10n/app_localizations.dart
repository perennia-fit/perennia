import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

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
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Perennia'**
  String get appTitle;

  /// No description provided for @homeTodayDestination.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get homeTodayDestination;

  /// No description provided for @homeProgressDestination.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get homeProgressDestination;

  /// No description provided for @homeLibraryDestination.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get homeLibraryDestination;

  /// No description provided for @homeProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get homeProgressTitle;

  /// No description provided for @homeBodyTitle.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get homeBodyTitle;

  /// No description provided for @homeHealthMetricsTitle.
  ///
  /// In en, this message translates to:
  /// **'Health metrics'**
  String get homeHealthMetricsTitle;

  /// No description provided for @homeLibraryTitle.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get homeLibraryTitle;

  /// No description provided for @homeLibraryTrainingSection.
  ///
  /// In en, this message translates to:
  /// **'TRAINING'**
  String get homeLibraryTrainingSection;

  /// No description provided for @homeLibraryProtocolsSection.
  ///
  /// In en, this message translates to:
  /// **'PROTOCOLS'**
  String get homeLibraryProtocolsSection;

  /// No description provided for @homeCreateExercise.
  ///
  /// In en, this message translates to:
  /// **'Create exercise'**
  String get homeCreateExercise;

  /// No description provided for @homeCreateExerciseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add an exercise to your User Library'**
  String get homeCreateExerciseSubtitle;

  /// No description provided for @exerciseCatalogCreateExercise.
  ///
  /// In en, this message translates to:
  /// **'Create exercise'**
  String get exerciseCatalogCreateExercise;

  /// No description provided for @exerciseCatalogCreateNamedExercise.
  ///
  /// In en, this message translates to:
  /// **'Create \"{name}\"'**
  String exerciseCatalogCreateNamedExercise(String name);

  /// No description provided for @exerciseCatalogEmptyLibrary.
  ///
  /// In en, this message translates to:
  /// **'No exercises in your library yet'**
  String get exerciseCatalogEmptyLibrary;

  /// No description provided for @exerciseCatalogNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No exercises match your search and filters'**
  String get exerciseCatalogNoMatches;

  /// No description provided for @homeAccountAndAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Account & app'**
  String get homeAccountAndAppTitle;

  /// No description provided for @homeAccountStatusLoading.
  ///
  /// In en, this message translates to:
  /// **'Checking account status'**
  String get homeAccountStatusLoading;

  /// No description provided for @homeAccountStatusUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Account status unavailable'**
  String get homeAccountStatusUnavailable;

  /// No description provided for @homeLocalOnlyStatus.
  ///
  /// In en, this message translates to:
  /// **'Local only'**
  String get homeLocalOnlyStatus;

  /// No description provided for @homeSignInToSync.
  ///
  /// In en, this message translates to:
  /// **'Sign in to sync'**
  String get homeSignInToSync;

  /// No description provided for @homeManageAccountAndSync.
  ///
  /// In en, this message translates to:
  /// **'Manage account and sync'**
  String get homeManageAccountAndSync;

  /// Account & app sheet subtitle when the server rejected this device's session. Local data is kept; tapping opens the sign-in form.
  ///
  /// In en, this message translates to:
  /// **'Sign-in expired. Sign in again to sync.'**
  String get homeSignInExpired;

  /// Tooltip and screen-reader label for the Account & app button while it shows the sign-in-expired dot.
  ///
  /// In en, this message translates to:
  /// **'Account & app: sign-in expired'**
  String get homeAccountAndAppSignInExpiredTooltip;

  /// No description provided for @homeLogAction.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get homeLogAction;

  /// No description provided for @homeLogSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Log for this day'**
  String get homeLogSheetTitle;

  /// No description provided for @homeLogWorkout.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get homeLogWorkout;

  /// No description provided for @homeStartWorkoutFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start workout. Try again.'**
  String get homeStartWorkoutFailed;

  /// No description provided for @homeLogDose.
  ///
  /// In en, this message translates to:
  /// **'Dose'**
  String get homeLogDose;

  /// No description provided for @homeDomainToggleLabel.
  ///
  /// In en, this message translates to:
  /// **'Home domain'**
  String get homeDomainToggleLabel;

  /// No description provided for @homeTrainingDomain.
  ///
  /// In en, this message translates to:
  /// **'Training'**
  String get homeTrainingDomain;

  /// No description provided for @homeNutritionDomain.
  ///
  /// In en, this message translates to:
  /// **'Nutrition'**
  String get homeNutritionDomain;

  /// No description provided for @homeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Home unavailable'**
  String get homeUnavailable;

  /// No description provided for @homeNutritionUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Nutrition Day unavailable'**
  String get homeNutritionUnavailable;

  /// No description provided for @homeStartNewWorkout.
  ///
  /// In en, this message translates to:
  /// **'Start workout'**
  String get homeStartNewWorkout;

  /// No description provided for @homeLoadRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get homeLoadRoutine;

  /// No description provided for @homeAddExercise.
  ///
  /// In en, this message translates to:
  /// **'Add exercise'**
  String get homeAddExercise;

  /// No description provided for @homeSessionHeader.
  ///
  /// In en, this message translates to:
  /// **'Session {time}'**
  String homeSessionHeader(String time);

  /// No description provided for @homeSaveCommentTooltip.
  ///
  /// In en, this message translates to:
  /// **'Save comment'**
  String get homeSaveCommentTooltip;

  /// No description provided for @homeCopyWorkoutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy workout'**
  String get homeCopyWorkoutTooltip;

  /// No description provided for @homeMoveWorkoutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Move workout'**
  String get homeMoveWorkoutTooltip;

  /// No description provided for @homeShareWorkoutTooltip.
  ///
  /// In en, this message translates to:
  /// **'Share workout'**
  String get homeShareWorkoutTooltip;

  /// No description provided for @homeWorkoutCommentLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout comment'**
  String get homeWorkoutCommentLabel;

  /// No description provided for @homeWorkoutSummaryCopied.
  ///
  /// In en, this message translates to:
  /// **'Workout summary copied'**
  String get homeWorkoutSummaryCopied;

  /// No description provided for @homePreviousDayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Previous day'**
  String get homePreviousDayTooltip;

  /// No description provided for @homeNextDayTooltip.
  ///
  /// In en, this message translates to:
  /// **'Next day'**
  String get homeNextDayTooltip;

  /// No description provided for @homeNoExercisesLoggedYet.
  ///
  /// In en, this message translates to:
  /// **'No exercises logged yet'**
  String get homeNoExercisesLoggedYet;

  /// No description provided for @homeNoSetsYet.
  ///
  /// In en, this message translates to:
  /// **'No sets yet'**
  String get homeNoSetsYet;

  /// No description provided for @homeUpNextTitle.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get homeUpNextTitle;

  /// No description provided for @homeUpNextRoutineSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{routineName} · {slotLabel}'**
  String homeUpNextRoutineSubtitle(String routineName, String slotLabel);

  /// No description provided for @homeUpNextStartTooltip.
  ///
  /// In en, this message translates to:
  /// **'Start {templateName}'**
  String homeUpNextStartTooltip(String templateName);

  /// No description provided for @homeUpNextPreviewLabel.
  ///
  /// In en, this message translates to:
  /// **'Preview {templateName}'**
  String homeUpNextPreviewLabel(String templateName);

  /// No description provided for @homeUpNextDoneLabel.
  ///
  /// In en, this message translates to:
  /// **'{templateName}, done'**
  String homeUpNextDoneLabel(String templateName);

  /// No description provided for @homeUpNextStartFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start this session. Try again.'**
  String get homeUpNextStartFailed;

  /// No description provided for @templatePickerPreviewStart.
  ///
  /// In en, this message translates to:
  /// **'Start workout'**
  String get templatePickerPreviewStart;

  /// No description provided for @templatePickerPreviewExercisesHeading.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get templatePickerPreviewExercisesHeading;

  /// No description provided for @templatePickerPreviewEmptyExercises.
  ///
  /// In en, this message translates to:
  /// **'No exercises in this workout yet.'**
  String get templatePickerPreviewEmptyExercises;

  /// No description provided for @routinesSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get routinesSheetTitle;

  /// No description provided for @routinesSheetManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get routinesSheetManage;

  /// No description provided for @routinesSheetEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get routinesSheetEdit;

  /// No description provided for @routinesSheetBack.
  ///
  /// In en, this message translates to:
  /// **'All routines'**
  String get routinesSheetBack;

  /// No description provided for @routinesSheetNext.
  ///
  /// In en, this message translates to:
  /// **'Next: {name}'**
  String routinesSheetNext(String name);

  /// No description provided for @routinesSheetUpNext.
  ///
  /// In en, this message translates to:
  /// **'Up next'**
  String get routinesSheetUpNext;

  /// No description provided for @routinesSheetDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get routinesSheetDone;

  /// No description provided for @routinesSheetWorkoutCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String routinesSheetWorkoutCount(int count);

  /// No description provided for @routinesSheetExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No exercises} =1{1 exercise} other{{count} exercises}}'**
  String routinesSheetExerciseCount(int count);

  /// No description provided for @routinesSheetOtherWorkouts.
  ///
  /// In en, this message translates to:
  /// **'Other saved workouts'**
  String get routinesSheetOtherWorkouts;

  /// No description provided for @routinesSheetNotInRoutine.
  ///
  /// In en, this message translates to:
  /// **'Not in a routine'**
  String get routinesSheetNotInRoutine;

  /// No description provided for @routinesSheetStartTooltip.
  ///
  /// In en, this message translates to:
  /// **'Start {name}'**
  String routinesSheetStartTooltip(String name);

  /// No description provided for @routinesSheetEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No routines yet'**
  String get routinesSheetEmptyTitle;

  /// No description provided for @routinesSheetEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a routine to start its workouts from here.'**
  String get routinesSheetEmptyMessage;

  /// No description provided for @routinesSheetEmptyAction.
  ///
  /// In en, this message translates to:
  /// **'Create a routine'**
  String get routinesSheetEmptyAction;

  /// No description provided for @workoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get workoutTitle;

  /// No description provided for @workoutUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Workout unavailable'**
  String get workoutUnavailable;

  /// No description provided for @workoutSummaryListTitle.
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get workoutSummaryListTitle;

  /// No description provided for @workoutExercisesTitle.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get workoutExercisesTitle;

  /// No description provided for @workoutNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get workoutNotesTitle;

  /// No description provided for @workoutNotesButton.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get workoutNotesButton;

  /// No description provided for @workoutOptionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Workout options'**
  String get workoutOptionsTooltip;

  /// No description provided for @workoutOpenStatus.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get workoutOpenStatus;

  /// No description provided for @workoutFinishedStatus.
  ///
  /// In en, this message translates to:
  /// **'Finished'**
  String get workoutFinishedStatus;

  /// No description provided for @workoutStartedAt.
  ///
  /// In en, this message translates to:
  /// **'Started {time}'**
  String workoutStartedAt(String time);

  /// No description provided for @workoutTimeRange.
  ///
  /// In en, this message translates to:
  /// **'{start}-{end}'**
  String workoutTimeRange(String start, String end);

  /// No description provided for @workoutFinish.
  ///
  /// In en, this message translates to:
  /// **'Finish Workout'**
  String get workoutFinish;

  /// No description provided for @workoutResume.
  ///
  /// In en, this message translates to:
  /// **'Resume Workout'**
  String get workoutResume;

  /// No description provided for @workoutResumed.
  ///
  /// In en, this message translates to:
  /// **'Workout resumed'**
  String get workoutResumed;

  /// The Finish summary's facts line. sets is workoutPerformedSetsOfTotal.
  ///
  /// In en, this message translates to:
  /// **'{duration} · {sets} · {exercises, plural, =1{1 exercise} other{{exercises} exercises}}'**
  String finishSummaryFacts(String duration, String sets, int exercises);

  /// No description provided for @finishSummaryNewBests.
  ///
  /// In en, this message translates to:
  /// **'New bests'**
  String get finishSummaryNewBests;

  /// No description provided for @finishSummaryNoNewBests.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get finishSummaryNoNewBests;

  /// No description provided for @finishSummaryChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes from saved workout'**
  String get finishSummaryChanges;

  /// No description provided for @finishSummaryUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update saved workout'**
  String get finishSummaryUpdate;

  /// No description provided for @finishSummaryUpdated.
  ///
  /// In en, this message translates to:
  /// **'Saved workout updated'**
  String get finishSummaryUpdated;

  /// No description provided for @finishSummaryUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t update. Try again'**
  String get finishSummaryUpdateFailed;

  /// No description provided for @finishSummaryCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy summary'**
  String get finishSummaryCopy;

  /// No description provided for @finishSummaryCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get finishSummaryCopied;

  /// No description provided for @finishSummaryDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get finishSummaryDone;

  /// No description provided for @workoutEditStartTime.
  ///
  /// In en, this message translates to:
  /// **'Edit start time'**
  String get workoutEditStartTime;

  /// No description provided for @workoutEditFinishTime.
  ///
  /// In en, this message translates to:
  /// **'Edit finish time'**
  String get workoutEditFinishTime;

  /// No description provided for @workoutStartTimeUpdated.
  ///
  /// In en, this message translates to:
  /// **'Start time updated'**
  String get workoutStartTimeUpdated;

  /// No description provided for @workoutFinishTimeUpdated.
  ///
  /// In en, this message translates to:
  /// **'Finish time updated'**
  String get workoutFinishTimeUpdated;

  /// No description provided for @workoutStartTimeAfterFinish.
  ///
  /// In en, this message translates to:
  /// **'Start time must be before finish time'**
  String get workoutStartTimeAfterFinish;

  /// No description provided for @workoutFinishTimeBeforeStart.
  ///
  /// In en, this message translates to:
  /// **'Finish time must be after start time'**
  String get workoutFinishTimeBeforeStart;

  /// No description provided for @workoutDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete workout'**
  String get workoutDelete;

  /// No description provided for @workoutDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete workout?'**
  String get workoutDeleteTitle;

  /// No description provided for @workoutDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes the workout and its sets from your log. History can still be recovered from the Activity Log.'**
  String get workoutDeleteMessage;

  /// No description provided for @workoutCopied.
  ///
  /// In en, this message translates to:
  /// **'Workout copied'**
  String get workoutCopied;

  /// No description provided for @workoutMoved.
  ///
  /// In en, this message translates to:
  /// **'Workout moved'**
  String get workoutMoved;

  /// No description provided for @workoutRemoveExerciseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Remove exercise'**
  String get workoutRemoveExerciseTooltip;

  /// No description provided for @workoutReorderExerciseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reorder exercise'**
  String get workoutReorderExerciseTooltip;

  /// No description provided for @workoutLinkSupersetTooltip.
  ///
  /// In en, this message translates to:
  /// **'Link {firstName} and {secondName} as a superset'**
  String workoutLinkSupersetTooltip(String firstName, String secondName);

  /// No description provided for @workoutUnlinkSupersetTooltip.
  ///
  /// In en, this message translates to:
  /// **'Unlink {firstName} and {secondName} from {groupName}'**
  String workoutUnlinkSupersetTooltip(
      String firstName, String secondName, String groupName);

  /// No description provided for @workoutSupersetUpdateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update superset. Try again.'**
  String get workoutSupersetUpdateFailed;

  /// No description provided for @workoutExerciseRemoved.
  ///
  /// In en, this message translates to:
  /// **'Exercise removed'**
  String get workoutExerciseRemoved;

  /// No description provided for @workoutSaveNote.
  ///
  /// In en, this message translates to:
  /// **'Save note'**
  String get workoutSaveNote;

  /// No description provided for @workoutDeleteNote.
  ///
  /// In en, this message translates to:
  /// **'Delete note'**
  String get workoutDeleteNote;

  /// No description provided for @workoutNoteSaved.
  ///
  /// In en, this message translates to:
  /// **'Workout note saved'**
  String get workoutNoteSaved;

  /// No description provided for @workoutNoteDeleted.
  ///
  /// In en, this message translates to:
  /// **'Workout note deleted'**
  String get workoutNoteDeleted;

  /// No description provided for @workoutNoExercises.
  ///
  /// In en, this message translates to:
  /// **'No exercises'**
  String get workoutNoExercises;

  /// No description provided for @workoutOneExercise.
  ///
  /// In en, this message translates to:
  /// **'1 exercise'**
  String get workoutOneExercise;

  /// No description provided for @workoutExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count} exercises'**
  String workoutExerciseCount(int count);

  /// No description provided for @workoutNoSets.
  ///
  /// In en, this message translates to:
  /// **'No sets'**
  String get workoutNoSets;

  /// No description provided for @workoutOneSet.
  ///
  /// In en, this message translates to:
  /// **'1 set'**
  String get workoutOneSet;

  /// No description provided for @workoutSetCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sets'**
  String workoutSetCount(int count);

  /// A Workout Exercise with Sets and no Planned Set left, shown with a check icon.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get workoutExerciseDone;

  /// A Workout Exercise's Performed Sets out of all its Sets, while it still has a Planned Set.
  ///
  /// In en, this message translates to:
  /// **'{performed}/{total} sets'**
  String workoutPerformedSetFraction(int performed, int total);

  /// Performed Sets out of all Sets: Today's Workout tile while the Workout has a Planned Set, and the spoken form of workoutPerformedSetFraction.
  ///
  /// In en, this message translates to:
  /// **'{performed} of {total} sets'**
  String workoutPerformedSetsOfTotal(int performed, int total);

  /// The round an Exercise Group is on, on its first card.
  ///
  /// In en, this message translates to:
  /// **'Round {round} of {total}'**
  String workoutGroupRound(int round, int total);

  /// No description provided for @workoutGroupAllRoundsDone.
  ///
  /// In en, this message translates to:
  /// **'All rounds done'**
  String get workoutGroupAllRoundsDone;

  /// Marks the Current Exercise (or its group's first card) on an open Workout.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get workoutCurrentExercise;

  /// No description provided for @cancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancelAction;

  /// No description provided for @workoutDurationInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get workoutDurationInProgress;

  /// No description provided for @workoutDurationHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String workoutDurationHours(int hours);

  /// No description provided for @workoutDurationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String workoutDurationHoursMinutes(int hours, int minutes);

  /// No description provided for @workoutDurationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String workoutDurationMinutes(int minutes);

  /// No description provided for @workoutDurationSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String workoutDurationSeconds(int seconds);

  /// No description provided for @navSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get navSignIn;

  /// No description provided for @navRecentActivity.
  ///
  /// In en, this message translates to:
  /// **'Recent activity'**
  String get navRecentActivity;

  /// No description provided for @navRoutines.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get navRoutines;

  /// No description provided for @navCompounds.
  ///
  /// In en, this message translates to:
  /// **'Compounds'**
  String get navCompounds;

  /// No description provided for @protocolsDomainTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocols'**
  String get protocolsDomainTitle;

  /// No description provided for @protocolsLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'What you take, when, and for how long'**
  String get protocolsLibrarySubtitle;

  /// No description provided for @compoundsLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Everything you take, and each one\'s history'**
  String get compoundsLibrarySubtitle;

  /// No description provided for @protocolsYourProtocols.
  ///
  /// In en, this message translates to:
  /// **'Your protocols'**
  String get protocolsYourProtocols;

  /// No description provided for @protocolsNewProtocol.
  ///
  /// In en, this message translates to:
  /// **'New protocol'**
  String get protocolsNewProtocol;

  /// No description provided for @protocolsLogDose.
  ///
  /// In en, this message translates to:
  /// **'Log a dose'**
  String get protocolsLogDose;

  /// No description provided for @protocolsLoggedHeading.
  ///
  /// In en, this message translates to:
  /// **'Logged'**
  String get protocolsLoggedHeading;

  /// No description provided for @protocolsNothingToday.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned or logged on this day.'**
  String get protocolsNothingToday;

  /// No description provided for @protocolsIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan what you take'**
  String get protocolsIntroTitle;

  /// No description provided for @protocolsIntroMessage.
  ///
  /// In en, this message translates to:
  /// **'A protocol lists what you take and when. With times set, it can remind you when each dose is due.'**
  String get protocolsIntroMessage;

  /// No description provided for @protocolsLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocols are locked'**
  String get protocolsLockedTitle;

  /// No description provided for @protocolsLockUnavailableTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocols lock unavailable'**
  String get protocolsLockUnavailableTitle;

  /// No description provided for @protocolsLockUnavailableMessage.
  ///
  /// In en, this message translates to:
  /// **'Protocols stay hidden because the device\'s secure storage could not be read.'**
  String get protocolsLockUnavailableMessage;

  /// No description provided for @privacyShowProtocolsOnToday.
  ///
  /// In en, this message translates to:
  /// **'Show Protocols on Today'**
  String get privacyShowProtocolsOnToday;

  /// No description provided for @privacyShowProtocolsOnTodaySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off hides the tab on this device. Protocols stay in Library.'**
  String get privacyShowProtocolsOnTodaySubtitle;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @navBodyTracker.
  ///
  /// In en, this message translates to:
  /// **'Body Tracker'**
  String get navBodyTracker;

  /// No description provided for @navMetrics.
  ///
  /// In en, this message translates to:
  /// **'Metrics'**
  String get navMetrics;

  /// No description provided for @agentKeysSignedOutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in to manage agent keys'**
  String get agentKeysSignedOutTitle;

  /// No description provided for @agentKeysSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get agentKeysSignIn;

  /// No description provided for @agentKeysNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Agent key name'**
  String get agentKeysNameLabel;

  /// No description provided for @agentKeysCreate.
  ///
  /// In en, this message translates to:
  /// **'Create key'**
  String get agentKeysCreate;

  /// No description provided for @agentKeysSecretShownOnceSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Agent API key secret shown once'**
  String get agentKeysSecretShownOnceSemanticLabel;

  /// No description provided for @agentKeysSecretShownOnceTitle.
  ///
  /// In en, this message translates to:
  /// **'Secret shown once'**
  String get agentKeysSecretShownOnceTitle;

  /// No description provided for @agentKeysCopySecretTooltip.
  ///
  /// In en, this message translates to:
  /// **'Copy secret'**
  String get agentKeysCopySecretTooltip;

  /// No description provided for @agentKeysCopiedMessage.
  ///
  /// In en, this message translates to:
  /// **'Agent key copied'**
  String get agentKeysCopiedMessage;

  /// No description provided for @agentKeysSecretWarning.
  ///
  /// In en, this message translates to:
  /// **'Copy it now. It will not be shown again.'**
  String get agentKeysSecretWarning;

  /// No description provided for @agentKeysDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get agentKeysDone;

  /// No description provided for @agentKeysEmpty.
  ///
  /// In en, this message translates to:
  /// **'No agent keys'**
  String get agentKeysEmpty;

  /// No description provided for @agentKeysRevokeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Revoke key'**
  String get agentKeysRevokeTooltip;

  /// No description provided for @agentKeysNeverUsed.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get agentKeysNeverUsed;

  /// No description provided for @agentKeysStarts.
  ///
  /// In en, this message translates to:
  /// **'Starts {start}'**
  String agentKeysStarts(String start);

  /// No description provided for @agentKeysCreated.
  ///
  /// In en, this message translates to:
  /// **'Created {created}'**
  String agentKeysCreated(String created);

  /// No description provided for @agentKeysLastUsed.
  ///
  /// In en, this message translates to:
  /// **'Last used {lastUsed}'**
  String agentKeysLastUsed(String lastUsed);

  /// No description provided for @bodyTrackerTitle.
  ///
  /// In en, this message translates to:
  /// **'Body Tracker'**
  String get bodyTrackerTitle;

  /// No description provided for @bodyTrackerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Body Tracker unavailable'**
  String get bodyTrackerUnavailable;

  /// No description provided for @metricsTitle.
  ///
  /// In en, this message translates to:
  /// **'Metrics'**
  String get metricsTitle;

  /// No description provided for @metricsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Metrics unavailable'**
  String get metricsUnavailable;

  /// No description provided for @metricsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No monitoring readings yet'**
  String get metricsEmpty;

  /// No description provided for @metricsLatestReading.
  ///
  /// In en, this message translates to:
  /// **'Last reading {time}'**
  String metricsLatestReading(String time);

  /// No description provided for @metricsIntegrationProvenance.
  ///
  /// In en, this message translates to:
  /// **'Integration'**
  String get metricsIntegrationProvenance;

  /// No description provided for @metricsManualProvenance.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get metricsManualProvenance;

  /// No description provided for @metricsAgentProvenance.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get metricsAgentProvenance;

  /// No description provided for @metricsSource.
  ///
  /// In en, this message translates to:
  /// **'Source {source}'**
  String metricsSource(String source);

  /// No description provided for @metricsAddMetric.
  ///
  /// In en, this message translates to:
  /// **'Add Metric'**
  String get metricsAddMetric;

  /// No description provided for @metricsAddMetricTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add a Metric'**
  String get metricsAddMetricTooltip;

  /// No description provided for @metricsCreateMetricTitle.
  ///
  /// In en, this message translates to:
  /// **'New Metric'**
  String get metricsCreateMetricTitle;

  /// No description provided for @metricsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get metricsNameLabel;

  /// No description provided for @metricsNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required'**
  String get metricsNameRequired;

  /// No description provided for @metricsUnitLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get metricsUnitLabel;

  /// No description provided for @metricsUnitRequired.
  ///
  /// In en, this message translates to:
  /// **'Unit is required'**
  String get metricsUnitRequired;

  /// No description provided for @metricsUnitHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. ng/dL, kg, bpm'**
  String get metricsUnitHint;

  /// No description provided for @metricsCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get metricsCreate;

  /// No description provided for @metricsMetricCreated.
  ///
  /// In en, this message translates to:
  /// **'Metric created'**
  String get metricsMetricCreated;

  /// No description provided for @metricsLogReadingTooltip.
  ///
  /// In en, this message translates to:
  /// **'Log a reading'**
  String get metricsLogReadingTooltip;

  /// No description provided for @metricsLogReadingTitle.
  ///
  /// In en, this message translates to:
  /// **'Log Reading'**
  String get metricsLogReadingTitle;

  /// No description provided for @metricsValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get metricsValueLabel;

  /// No description provided for @metricsMeasuredAtLabel.
  ///
  /// In en, this message translates to:
  /// **'Measured at'**
  String get metricsMeasuredAtLabel;

  /// No description provided for @metricsCommentLabel.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get metricsCommentLabel;

  /// No description provided for @metricsSaveReading.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get metricsSaveReading;

  /// No description provided for @metricsReadingSaved.
  ///
  /// In en, this message translates to:
  /// **'Reading saved'**
  String get metricsReadingSaved;

  /// No description provided for @metricsInvalidValue.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid number'**
  String get metricsInvalidValue;

  /// No description provided for @metricsInvalidDateTime.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid date and time (yyyy-MM-dd HH:mm)'**
  String get metricsInvalidDateTime;

  /// No description provided for @bodyTrackerNoValueYet.
  ///
  /// In en, this message translates to:
  /// **'No value yet'**
  String get bodyTrackerNoValueYet;

  /// No description provided for @bodyTrackerLatestRecency.
  ///
  /// In en, this message translates to:
  /// **'Last measured {recency}'**
  String bodyTrackerLatestRecency(String recency);

  /// No description provided for @bodyTrackerValueWithUnit.
  ///
  /// In en, this message translates to:
  /// **'{value} {unit}'**
  String bodyTrackerValueWithUnit(String value, String unit);

  /// No description provided for @bodyTrackerValueLabel.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get bodyTrackerValueLabel;

  /// No description provided for @bodyTrackerMeasuredAtLabel.
  ///
  /// In en, this message translates to:
  /// **'Date/time'**
  String get bodyTrackerMeasuredAtLabel;

  /// No description provided for @bodyTrackerCommentLabel.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get bodyTrackerCommentLabel;

  /// No description provided for @bodyTrackerSaveEntry.
  ///
  /// In en, this message translates to:
  /// **'Save entry'**
  String get bodyTrackerSaveEntry;

  /// No description provided for @bodyTrackerUpdateEntry.
  ///
  /// In en, this message translates to:
  /// **'Update entry'**
  String get bodyTrackerUpdateEntry;

  /// No description provided for @bodyTrackerEntrySaved.
  ///
  /// In en, this message translates to:
  /// **'Measurement saved'**
  String get bodyTrackerEntrySaved;

  /// No description provided for @bodyTrackerEntryUpdated.
  ///
  /// In en, this message translates to:
  /// **'Measurement updated'**
  String get bodyTrackerEntryUpdated;

  /// No description provided for @bodyTrackerEntryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Measurement deleted'**
  String get bodyTrackerEntryDeleted;

  /// No description provided for @bodyTrackerHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get bodyTrackerHistoryTitle;

  /// No description provided for @bodyTrackerHistoryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open history'**
  String get bodyTrackerHistoryTooltip;

  /// No description provided for @bodyTrackerHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No measurement history yet'**
  String get bodyTrackerHistoryEmpty;

  /// No description provided for @bodyTrackerHistoryFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Measurement'**
  String get bodyTrackerHistoryFilterLabel;

  /// No description provided for @bodyTrackerHistoryAllMeasurements.
  ///
  /// In en, this message translates to:
  /// **'All measurements'**
  String get bodyTrackerHistoryAllMeasurements;

  /// No description provided for @bodyTrackerProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Progress'**
  String get bodyTrackerProgressTitle;

  /// No description provided for @bodyTrackerProgressTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open progress graph'**
  String get bodyTrackerProgressTooltip;

  /// No description provided for @bodyTrackerProgressEmpty.
  ///
  /// In en, this message translates to:
  /// **'No measurement entries yet'**
  String get bodyTrackerProgressEmpty;

  /// No description provided for @bodyTrackerProgressGraphSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Progress graph, {measurement}, {raw} raw points'**
  String bodyTrackerProgressGraphSemanticLabel(String measurement, int raw);

  /// No description provided for @bodyTrackerProgressGraphHint.
  ///
  /// In en, this message translates to:
  /// **'Tap to inspect a raw graph value'**
  String get bodyTrackerProgressGraphHint;

  /// No description provided for @bodyTrackerProgressTargetLine.
  ///
  /// In en, this message translates to:
  /// **'Target {value} {unit}'**
  String bodyTrackerProgressTargetLine(String value, String unit);

  /// No description provided for @bodyTrackerProgressDownsampled.
  ///
  /// In en, this message translates to:
  /// **'Rendering {rendered} of {raw} raw points'**
  String bodyTrackerProgressDownsampled(int rendered, int raw);

  /// No description provided for @bodyTrackerProgressSelected.
  ///
  /// In en, this message translates to:
  /// **'{measurement}: {value} {unit} on {date}'**
  String bodyTrackerProgressSelected(
      String measurement, String value, String unit, String date);

  /// No description provided for @bodyTrackerManageTooltip.
  ///
  /// In en, this message translates to:
  /// **'Manage measurements'**
  String get bodyTrackerManageTooltip;

  /// No description provided for @bodyTrackerManageTitle.
  ///
  /// In en, this message translates to:
  /// **'Manage measurements'**
  String get bodyTrackerManageTitle;

  /// No description provided for @bodyTrackerAddMeasurement.
  ///
  /// In en, this message translates to:
  /// **'Add measurement'**
  String get bodyTrackerAddMeasurement;

  /// No description provided for @bodyTrackerCreateMeasurementTitle.
  ///
  /// In en, this message translates to:
  /// **'New measurement'**
  String get bodyTrackerCreateMeasurementTitle;

  /// No description provided for @bodyTrackerMeasurementNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get bodyTrackerMeasurementNameLabel;

  /// No description provided for @bodyTrackerMeasurementUnitLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get bodyTrackerMeasurementUnitLabel;

  /// No description provided for @bodyTrackerMeasurementGoalLabel.
  ///
  /// In en, this message translates to:
  /// **'Goal'**
  String get bodyTrackerMeasurementGoalLabel;

  /// No description provided for @bodyTrackerMeasurementEnabledLabel.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get bodyTrackerMeasurementEnabledLabel;

  /// No description provided for @bodyTrackerMeasurementTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Target value'**
  String get bodyTrackerMeasurementTargetLabel;

  /// No description provided for @bodyTrackerMeasurementNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get bodyTrackerMeasurementNameRequired;

  /// No description provided for @bodyTrackerMeasurementTargetRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a non-negative target'**
  String get bodyTrackerMeasurementTargetRequired;

  /// No description provided for @bodyTrackerMeasurementCreated.
  ///
  /// In en, this message translates to:
  /// **'Measurement created'**
  String get bodyTrackerMeasurementCreated;

  /// No description provided for @bodyTrackerMeasurementDeleted.
  ///
  /// In en, this message translates to:
  /// **'Measurement archived'**
  String get bodyTrackerMeasurementDeleted;

  /// No description provided for @bodyTrackerMeasurementReset.
  ///
  /// In en, this message translates to:
  /// **'Measurements reset'**
  String get bodyTrackerMeasurementReset;

  /// No description provided for @bodyTrackerResetMeasurementsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reset measurements'**
  String get bodyTrackerResetMeasurementsTooltip;

  /// No description provided for @bodyTrackerReorderMeasurementTooltip.
  ///
  /// In en, this message translates to:
  /// **'Reorder measurement'**
  String get bodyTrackerReorderMeasurementTooltip;

  /// No description provided for @bodyTrackerDeleteMeasurementTooltip.
  ///
  /// In en, this message translates to:
  /// **'Archive measurement'**
  String get bodyTrackerDeleteMeasurementTooltip;

  /// No description provided for @bodyTrackerDeleteMeasurementTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive measurement?'**
  String get bodyTrackerDeleteMeasurementTitle;

  /// No description provided for @bodyTrackerDeleteMeasurementMessage.
  ///
  /// In en, this message translates to:
  /// **'This measurement will leave Body Tracker, but its entries stay in history.'**
  String get bodyTrackerDeleteMeasurementMessage;

  /// No description provided for @bodyTrackerResetMeasurementsTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset measurements?'**
  String get bodyTrackerResetMeasurementsTitle;

  /// No description provided for @bodyTrackerResetMeasurementsMessage.
  ///
  /// In en, this message translates to:
  /// **'This restores Body Weight and Body Fat, enables them, and archives custom measurements.'**
  String get bodyTrackerResetMeasurementsMessage;

  /// No description provided for @bodyTrackerCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bodyTrackerCancel;

  /// No description provided for @bodyTrackerCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get bodyTrackerCreate;

  /// No description provided for @bodyTrackerArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get bodyTrackerArchive;

  /// No description provided for @bodyTrackerReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get bodyTrackerReset;

  /// No description provided for @bodyTrackerGoalIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase'**
  String get bodyTrackerGoalIncrease;

  /// No description provided for @bodyTrackerGoalDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease'**
  String get bodyTrackerGoalDecrease;

  /// No description provided for @bodyTrackerGoalTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get bodyTrackerGoalTarget;

  /// No description provided for @bodyTrackerDeleteEntryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete measurement entry'**
  String get bodyTrackerDeleteEntryTooltip;

  /// No description provided for @bodyTrackerDeleteEntryTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete measurement entry?'**
  String get bodyTrackerDeleteEntryTitle;

  /// No description provided for @bodyTrackerDeleteEntryMessage.
  ///
  /// In en, this message translates to:
  /// **'This entry will be removed from History.'**
  String get bodyTrackerDeleteEntryMessage;

  /// No description provided for @bodyTrackerDeleteEntryCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bodyTrackerDeleteEntryCancel;

  /// No description provided for @bodyTrackerDeleteEntryConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bodyTrackerDeleteEntryConfirm;

  /// No description provided for @bodyTrackerInvalidValue.
  ///
  /// In en, this message translates to:
  /// **'Enter a non-negative value with up to 5 decimals'**
  String get bodyTrackerInvalidValue;

  /// No description provided for @bodyTrackerInvalidDateTime.
  ///
  /// In en, this message translates to:
  /// **'Use YYYY-MM-DD HH:mm'**
  String get bodyTrackerInvalidDateTime;

  /// No description provided for @bodyTrackerSuspiciousValueTitle.
  ///
  /// In en, this message translates to:
  /// **'Unusual measurement value'**
  String get bodyTrackerSuspiciousValueTitle;

  /// No description provided for @bodyTrackerSuspiciousValueMessage.
  ///
  /// In en, this message translates to:
  /// **'{value} {unit} is outside the usual range. Save it anyway?'**
  String bodyTrackerSuspiciousValueMessage(String value, String unit);

  /// No description provided for @bodyTrackerSuspiciousValueCancel.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get bodyTrackerSuspiciousValueCancel;

  /// No description provided for @bodyTrackerSuspiciousValueConfirm.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get bodyTrackerSuspiciousValueConfirm;

  /// No description provided for @bodyTrackerUnitKilogram.
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get bodyTrackerUnitKilogram;

  /// No description provided for @bodyTrackerUnitPound.
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get bodyTrackerUnitPound;

  /// No description provided for @bodyTrackerUnitCentimeter.
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get bodyTrackerUnitCentimeter;

  /// No description provided for @bodyTrackerUnitInch.
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get bodyTrackerUnitInch;

  /// No description provided for @bodyTrackerUnitPercent.
  ///
  /// In en, this message translates to:
  /// **'%'**
  String get bodyTrackerUnitPercent;

  /// No description provided for @activityUndoSuccess.
  ///
  /// In en, this message translates to:
  /// **'Activity undone'**
  String get activityUndoSuccess;

  /// No description provided for @activityUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Recent activity unavailable'**
  String get activityUnavailable;

  /// No description provided for @activityEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recent activity'**
  String get activityEmpty;

  /// No description provided for @activityChangeCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change} other{{count} changes}}'**
  String activityChangeCount(int count);

  /// No description provided for @activityFeedSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'{summary}, {actor}, {changes}, {timestamp}'**
  String activityFeedSemanticLabel(
      String summary, String actor, String changes, String timestamp);

  /// No description provided for @activityFeedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{actor} - {changes}'**
  String activityFeedSubtitle(String actor, String changes);

  /// No description provided for @activityAgentActor.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get activityAgentActor;

  /// No description provided for @activityAgentActorWithKey.
  ///
  /// In en, this message translates to:
  /// **'Agent key {keyId}'**
  String activityAgentActorWithKey(String keyId);

  /// No description provided for @activityUndoTooltip.
  ///
  /// In en, this message translates to:
  /// **'Undo activity'**
  String get activityUndoTooltip;

  /// No description provided for @activityUndoConflict.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Could not undo 1 changed row: {entityTable} {entityId}} other{Could not undo {count} changed rows: {entityTable} {entityId}}}'**
  String activityUndoConflict(int count, String entityTable, String entityId);

  /// No description provided for @activityUndoGenericConflict.
  ///
  /// In en, this message translates to:
  /// **'Activity could not be undone'**
  String get activityUndoGenericConflict;

  /// Shown when undoing the change that created a Meal is refused because foods were added to that Meal later.
  ///
  /// In en, this message translates to:
  /// **'Can\'t undo: foods were added to this meal afterwards.'**
  String get activityUndoDependentConflict;

  /// Shown when undoing a change to a Purpose is refused because it would bring back a name another active Purpose now holds.
  ///
  /// In en, this message translates to:
  /// **'Can\'t undo: another purpose now has this name.'**
  String get activityUndoDuplicatePurposeNameConflict;

  /// No description provided for @activityRelativeLessThanOneMinuteAgo.
  ///
  /// In en, this message translates to:
  /// **'less than 1 min ago'**
  String get activityRelativeLessThanOneMinuteAgo;

  /// No description provided for @activityRelativeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String activityRelativeMinutesAgo(int count);

  /// No description provided for @activityRelativeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String activityRelativeHoursAgo(int count);

  /// No description provided for @activityRelativeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day ago} other{{count} days ago}}'**
  String activityRelativeDaysAgo(int count);

  /// No description provided for @trainingBackgroundAlertsDenied.
  ///
  /// In en, this message translates to:
  /// **'Background timer alerts are off. In-app countdowns still work while Perennia is open.'**
  String get trainingBackgroundAlertsDenied;

  /// No description provided for @trainingFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Exercise'**
  String get trainingFallbackTitle;

  /// No description provided for @trainingUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Exercise unavailable'**
  String get trainingUnavailable;

  /// No description provided for @trainingOpenNavigationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open navigation'**
  String get trainingOpenNavigationTooltip;

  /// No description provided for @trainingExercisesTitle.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get trainingExercisesTitle;

  /// No description provided for @trainingNoExercisesYet.
  ///
  /// In en, this message translates to:
  /// **'No exercises yet'**
  String get trainingNoExercisesYet;

  /// No description provided for @trainingGroupsTitle.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get trainingGroupsTitle;

  /// No description provided for @trainingCreateGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Create group'**
  String get trainingCreateGroupTooltip;

  /// No description provided for @trainingNoGroupsYet.
  ///
  /// In en, this message translates to:
  /// **'No groups yet'**
  String get trainingNoGroupsYet;

  /// No description provided for @trainingSetCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set} other{{count} sets}}'**
  String trainingSetCount(int count);

  /// No description provided for @trainingOpenExerciseOverviewTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open exercise overview'**
  String get trainingOpenExerciseOverviewTooltip;

  /// No description provided for @trainingGroupExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String trainingGroupExerciseCount(int count);

  /// No description provided for @trainingEditGroupTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit group'**
  String get trainingEditGroupTooltip;

  /// No description provided for @trainingGroupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get trainingGroupNameLabel;

  /// No description provided for @trainingGroupColorLabel.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get trainingGroupColorLabel;

  /// No description provided for @trainingExerciseUngroupedIndicator.
  ///
  /// In en, this message translates to:
  /// **'Exercise is not in a group'**
  String get trainingExerciseUngroupedIndicator;

  /// No description provided for @trainingExerciseGroupIndicator.
  ///
  /// In en, this message translates to:
  /// **'Exercise group {groupName}'**
  String trainingExerciseGroupIndicator(String groupName);

  /// No description provided for @trainingGroupColorIndicator.
  ///
  /// In en, this message translates to:
  /// **'Group color for {groupName}'**
  String trainingGroupColorIndicator(String groupName);

  /// No description provided for @trainingCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get trainingCancel;

  /// No description provided for @trainingSaveGroup.
  ///
  /// In en, this message translates to:
  /// **'Save group'**
  String get trainingSaveGroup;

  /// No description provided for @trainingRestCountdown.
  ///
  /// In en, this message translates to:
  /// **'Rest {remaining}'**
  String trainingRestCountdown(String remaining);

  /// No description provided for @trainingRestStripRemainingLabel.
  ///
  /// In en, this message translates to:
  /// **'Rest, {minutes} minutes {seconds} seconds left'**
  String trainingRestStripRemainingLabel(int minutes, int seconds);

  /// No description provided for @trainingRestStripShorten.
  ///
  /// In en, this message translates to:
  /// **'−15 s'**
  String get trainingRestStripShorten;

  /// No description provided for @trainingRestStripShortenLabel.
  ///
  /// In en, this message translates to:
  /// **'Rest 15 seconds less'**
  String get trainingRestStripShortenLabel;

  /// No description provided for @trainingRestStripLengthen.
  ///
  /// In en, this message translates to:
  /// **'+15 s'**
  String get trainingRestStripLengthen;

  /// No description provided for @trainingRestStripLengthenLabel.
  ///
  /// In en, this message translates to:
  /// **'Rest 15 seconds more'**
  String get trainingRestStripLengthenLabel;

  /// No description provided for @trainingStopRestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Stop rest'**
  String get trainingStopRestTooltip;

  /// No description provided for @trainingStartRest.
  ///
  /// In en, this message translates to:
  /// **'Start rest'**
  String get trainingStartRest;

  /// No description provided for @trainingRestVolumeTitle.
  ///
  /// In en, this message translates to:
  /// **'Alert volume'**
  String get trainingRestVolumeTitle;

  /// The rest strip in the last 10 seconds of a rest longer than 15 seconds, with the remaining time as m:ss.
  ///
  /// In en, this message translates to:
  /// **'Get ready · {time}'**
  String trainingRestGetReady(String time);

  /// No description provided for @trainingRestOver.
  ///
  /// In en, this message translates to:
  /// **'Rest over'**
  String get trainingRestOver;

  /// How long ago the rest ended, as m:ss, beside Rest over on the rest strip.
  ///
  /// In en, this message translates to:
  /// **'+{time}'**
  String trainingRestOverElapsed(String time);

  /// No description provided for @trainingRestNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Rest timer'**
  String get trainingRestNotificationTitle;

  /// No description provided for @trainingRestNotificationCountdown.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get trainingRestNotificationCountdown;

  /// The notification 10 seconds before a rest ends, naming the Set that comes next.
  ///
  /// In en, this message translates to:
  /// **'Get ready · {exercise} · Set {number}'**
  String trainingRestNotificationGetReady(String exercise, int number);

  /// The notification 3 seconds before a rest ends, naming the Set that comes next, with the time as m:ss.
  ///
  /// In en, this message translates to:
  /// **'{exercise} · Set {number} in {time}'**
  String trainingRestNotificationPrepare(
      String exercise, int number, String time);

  /// No description provided for @trainingRestNotificationOver.
  ///
  /// In en, this message translates to:
  /// **'Rest over'**
  String get trainingRestNotificationOver;

  /// No description provided for @trainingPersonalRecordTooltip.
  ///
  /// In en, this message translates to:
  /// **'Personal record'**
  String get trainingPersonalRecordTooltip;

  /// No description provided for @trainingReorderSetLabel.
  ///
  /// In en, this message translates to:
  /// **'Reorder set'**
  String get trainingReorderSetLabel;

  /// No description provided for @trainingDecreaseDimensionTooltip.
  ///
  /// In en, this message translates to:
  /// **'Decrease {dimension}'**
  String trainingDecreaseDimensionTooltip(String dimension);

  /// No description provided for @trainingIncreaseDimensionTooltip.
  ///
  /// In en, this message translates to:
  /// **'Increase {dimension}'**
  String trainingIncreaseDimensionTooltip(String dimension);

  /// No description provided for @trainingCommentLabel.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get trainingCommentLabel;

  /// No description provided for @trainingSideLeft.
  ///
  /// In en, this message translates to:
  /// **'L'**
  String get trainingSideLeft;

  /// No description provided for @trainingSideLeftTooltip.
  ///
  /// In en, this message translates to:
  /// **'Left side'**
  String get trainingSideLeftTooltip;

  /// No description provided for @trainingSideRight.
  ///
  /// In en, this message translates to:
  /// **'R'**
  String get trainingSideRight;

  /// No description provided for @trainingSideRightTooltip.
  ///
  /// In en, this message translates to:
  /// **'Right side'**
  String get trainingSideRightTooltip;

  /// No description provided for @trainingRpeLabel.
  ///
  /// In en, this message translates to:
  /// **'RPE'**
  String get trainingRpeLabel;

  /// No description provided for @trainingCompletedSet.
  ///
  /// In en, this message translates to:
  /// **'Completed set'**
  String get trainingCompletedSet;

  /// No description provided for @trainingSetComplete.
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get trainingSetComplete;

  /// No description provided for @trainingSetInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get trainingSetInProgress;

  /// No description provided for @trainingSetRpe.
  ///
  /// In en, this message translates to:
  /// **'RPE {rpe}'**
  String trainingSetRpe(String rpe);

  /// No description provided for @trainingDurationHoursLabel.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get trainingDurationHoursLabel;

  /// No description provided for @trainingDurationMinutesLabel.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get trainingDurationMinutesLabel;

  /// No description provided for @trainingDurationSecondsLabel.
  ///
  /// In en, this message translates to:
  /// **'Seconds'**
  String get trainingDurationSecondsLabel;

  /// No description provided for @trainingDimensionLoad.
  ///
  /// In en, this message translates to:
  /// **'Load'**
  String get trainingDimensionLoad;

  /// No description provided for @trainingDimensionReps.
  ///
  /// In en, this message translates to:
  /// **'Reps'**
  String get trainingDimensionReps;

  /// No description provided for @trainingDimensionDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get trainingDimensionDuration;

  /// No description provided for @trainingDimensionDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get trainingDimensionDistance;

  /// No description provided for @trainingUnitKilogram.
  ///
  /// In en, this message translates to:
  /// **'kg'**
  String get trainingUnitKilogram;

  /// No description provided for @trainingUnitPound.
  ///
  /// In en, this message translates to:
  /// **'lb'**
  String get trainingUnitPound;

  /// No description provided for @trainingUnitRepetition.
  ///
  /// In en, this message translates to:
  /// **'reps'**
  String get trainingUnitRepetition;

  /// No description provided for @trainingUnitHour.
  ///
  /// In en, this message translates to:
  /// **'h'**
  String get trainingUnitHour;

  /// No description provided for @trainingUnitMinute.
  ///
  /// In en, this message translates to:
  /// **'min'**
  String get trainingUnitMinute;

  /// No description provided for @trainingUnitSecond.
  ///
  /// In en, this message translates to:
  /// **'sec'**
  String get trainingUnitSecond;

  /// No description provided for @trainingUnitKilometer.
  ///
  /// In en, this message translates to:
  /// **'km'**
  String get trainingUnitKilometer;

  /// No description provided for @trainingUnitMile.
  ///
  /// In en, this message translates to:
  /// **'mi'**
  String get trainingUnitMile;

  /// No description provided for @trainingLogSet.
  ///
  /// In en, this message translates to:
  /// **'Log set'**
  String get trainingLogSet;

  /// No description provided for @trainingLogSetOf.
  ///
  /// In en, this message translates to:
  /// **'Log set {number} of {total}'**
  String trainingLogSetOf(int number, int total);

  /// No description provided for @trainingSetLogged.
  ///
  /// In en, this message translates to:
  /// **'Set {number} logged'**
  String trainingSetLogged(int number);

  /// No description provided for @trainingSetLoggedCarried.
  ///
  /// In en, this message translates to:
  /// **'Set {number} logged · {count, plural, =1{1 later set updated} other{{count} later sets updated}}'**
  String trainingSetLoggedCarried(int number, int count);

  /// Notice when Log set or Update is tapped with an empty load field on an exercise that records load. Nothing is written.
  ///
  /// In en, this message translates to:
  /// **'Enter a load'**
  String get trainingEnterLoad;

  /// Shown in place of a Set's load when the Set has none yet (nothing remembered), followed by the weight unit, as in '– kg × 8'.
  ///
  /// In en, this message translates to:
  /// **'–'**
  String get trainingNoLoadPlaceholder;

  /// Screen reader label for the no-load placeholder dash.
  ///
  /// In en, this message translates to:
  /// **'no load yet'**
  String get trainingNoLoadYet;

  /// No description provided for @trainingSetNotLogged.
  ///
  /// In en, this message translates to:
  /// **'Set not logged: {reason}'**
  String trainingSetNotLogged(String reason);

  /// No description provided for @trainingSetNotUpdated.
  ///
  /// In en, this message translates to:
  /// **'Set not updated: {reason}'**
  String trainingSetNotUpdated(String reason);

  /// No description provided for @trainingPlannedSetRemoved.
  ///
  /// In en, this message translates to:
  /// **'Planned set removed'**
  String get trainingPlannedSetRemoved;

  /// No description provided for @trainingSetDeleted.
  ///
  /// In en, this message translates to:
  /// **'Set deleted'**
  String get trainingSetDeleted;

  /// No description provided for @trainingRoundAdded.
  ///
  /// In en, this message translates to:
  /// **'Round added'**
  String get trainingRoundAdded;

  /// No description provided for @trainingUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get trainingUndo;

  /// No description provided for @trainingUndoConflict.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t undo: changed since'**
  String get trainingUndoConflict;

  /// No description provided for @trainingRestAfterLabel.
  ///
  /// In en, this message translates to:
  /// **'Rest after'**
  String get trainingRestAfterLabel;

  /// No description provided for @trainingRestOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get trainingRestOff;

  /// No description provided for @trainingDecreaseRestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Decrease rest'**
  String get trainingDecreaseRestTooltip;

  /// No description provided for @trainingIncreaseRestTooltip.
  ///
  /// In en, this message translates to:
  /// **'Increase rest'**
  String get trainingIncreaseRestTooltip;

  /// No description provided for @trainingContextRoundNext.
  ///
  /// In en, this message translates to:
  /// **'{groupName} · Round {round} of {total} · Next: {exerciseName}'**
  String trainingContextRoundNext(
      String groupName, int round, int total, String exerciseName);

  /// No description provided for @trainingContextRound.
  ///
  /// In en, this message translates to:
  /// **'{groupName} · Round {round} of {total}'**
  String trainingContextRound(String groupName, int round, int total);

  /// No description provided for @trainingContextAllRoundsDone.
  ///
  /// In en, this message translates to:
  /// **'{groupName} · All rounds done'**
  String trainingContextAllRoundsDone(String groupName);

  /// No description provided for @trainingAddSet.
  ///
  /// In en, this message translates to:
  /// **'Add set'**
  String get trainingAddSet;

  /// No description provided for @trainingAddRound.
  ///
  /// In en, this message translates to:
  /// **'Add round'**
  String get trainingAddRound;

  /// No description provided for @trainingNotDone.
  ///
  /// In en, this message translates to:
  /// **'Not done'**
  String get trainingNotDone;

  /// No description provided for @trainingUpdateSet.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get trainingUpdateSet;

  /// No description provided for @trainingDeleteSet.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get trainingDeleteSet;

  /// No description provided for @trainingNextExercise.
  ///
  /// In en, this message translates to:
  /// **'Next: {exerciseName}'**
  String trainingNextExercise(String exerciseName);

  /// No description provided for @trainingScreenMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get trainingScreenMenuTooltip;

  /// No description provided for @trainingExerciseOverviewMenuItem.
  ///
  /// In en, this message translates to:
  /// **'Exercise overview'**
  String get trainingExerciseOverviewMenuItem;

  /// No description provided for @replaceExerciseMenuItem.
  ///
  /// In en, this message translates to:
  /// **'Replace exercise'**
  String get replaceExerciseMenuItem;

  /// No description provided for @replaceExerciseReplaced.
  ///
  /// In en, this message translates to:
  /// **'Replaced'**
  String get replaceExerciseReplaced;

  /// No description provided for @replaceExerciseAlreadyInWorkout.
  ///
  /// In en, this message translates to:
  /// **'Already in this workout'**
  String get replaceExerciseAlreadyInWorkout;

  /// No description provided for @replaceExerciseNotReplaced.
  ///
  /// In en, this message translates to:
  /// **'Exercise not replaced'**
  String get replaceExerciseNotReplaced;

  /// No description provided for @workoutExerciseOptionsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Options for {exerciseName}'**
  String workoutExerciseOptionsTooltip(String exerciseName);

  /// No description provided for @trainingSetRowDoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Set {number}, done, {values}'**
  String trainingSetRowDoneLabel(int number, String values);

  /// No description provided for @trainingSetRowNextLabel.
  ///
  /// In en, this message translates to:
  /// **'Set {number}, next, {values}'**
  String trainingSetRowNextLabel(int number, String values);

  /// No description provided for @trainingSetRowPlannedLabel.
  ///
  /// In en, this message translates to:
  /// **'Set {number}, planned, {values}'**
  String trainingSetRowPlannedLabel(int number, String values);

  /// No description provided for @trainingRemovePlannedSetAction.
  ///
  /// In en, this message translates to:
  /// **'Remove planned set'**
  String get trainingRemovePlannedSetAction;

  /// No description provided for @workoutTemplatesTitle.
  ///
  /// In en, this message translates to:
  /// **'Saved workouts'**
  String get workoutTemplatesTitle;

  /// No description provided for @workoutTemplatesLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reusable plans for one workout'**
  String get workoutTemplatesLibrarySubtitle;

  /// No description provided for @workoutTemplatesNew.
  ///
  /// In en, this message translates to:
  /// **'New saved workout'**
  String get workoutTemplatesNew;

  /// No description provided for @workoutTemplatesCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create saved workout'**
  String get workoutTemplatesCreateTitle;

  /// No description provided for @workoutTemplatesCreate.
  ///
  /// In en, this message translates to:
  /// **'Create saved workout'**
  String get workoutTemplatesCreate;

  /// No description provided for @workoutTemplatesNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout name'**
  String get workoutTemplatesNameLabel;

  /// No description provided for @workoutTemplatesNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Standing notes'**
  String get workoutTemplatesNotesLabel;

  /// No description provided for @workoutTemplatesCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get workoutTemplatesCancel;

  /// No description provided for @workoutTemplatesActiveHeading.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get workoutTemplatesActiveHeading;

  /// No description provided for @workoutTemplatesArchivedHeading.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get workoutTemplatesArchivedHeading;

  /// No description provided for @workoutTemplatesShowArchived.
  ///
  /// In en, this message translates to:
  /// **'Show archived workouts'**
  String get workoutTemplatesShowArchived;

  /// No description provided for @workoutTemplatesHideArchived.
  ///
  /// In en, this message translates to:
  /// **'Hide archived workouts'**
  String get workoutTemplatesHideArchived;

  /// No description provided for @workoutTemplatesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No saved workouts yet'**
  String get workoutTemplatesEmptyTitle;

  /// No description provided for @workoutTemplatesEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a reusable plan for one Workout.'**
  String get workoutTemplatesEmptyMessage;

  /// No description provided for @workoutTemplatesArchivedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No archived workouts.'**
  String get workoutTemplatesArchivedEmpty;

  /// No description provided for @workoutTemplatesExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No exercises} =1{1 exercise} other{{count} exercises}}'**
  String workoutTemplatesExerciseCount(int count);

  /// No description provided for @workoutTemplatesOpenTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String workoutTemplatesOpenTooltip(String name);

  /// No description provided for @workoutTemplatesArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive saved workout'**
  String get workoutTemplatesArchive;

  /// No description provided for @workoutTemplatesArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive saved workout?'**
  String get workoutTemplatesArchiveTitle;

  /// No description provided for @workoutTemplatesArchiveMessage.
  ///
  /// In en, this message translates to:
  /// **'This hides it from active lists and pickers. Logged workouts remain unchanged.'**
  String get workoutTemplatesArchiveMessage;

  /// No description provided for @workoutTemplatesRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore saved workout'**
  String get workoutTemplatesRestore;

  /// No description provided for @workoutTemplatesActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The saved workout could not be updated.'**
  String get workoutTemplatesActionFailed;

  /// No description provided for @workoutTemplatesStartTooltip.
  ///
  /// In en, this message translates to:
  /// **'Start {name}'**
  String workoutTemplatesStartTooltip(String name);

  /// No description provided for @workoutTemplatesStartFailed.
  ///
  /// In en, this message translates to:
  /// **'The Workout could not be started.'**
  String get workoutTemplatesStartFailed;

  /// No description provided for @workoutTemplateEditorTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit saved workout'**
  String get workoutTemplateEditorTitle;

  /// No description provided for @workoutTemplateSaveDetails.
  ///
  /// In en, this message translates to:
  /// **'Save details'**
  String get workoutTemplateSaveDetails;

  /// No description provided for @workoutTemplateDetailsSaved.
  ///
  /// In en, this message translates to:
  /// **'Details saved'**
  String get workoutTemplateDetailsSaved;

  /// No description provided for @workoutTemplateExercisesHeading.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get workoutTemplateExercisesHeading;

  /// No description provided for @workoutTemplateAddExercise.
  ///
  /// In en, this message translates to:
  /// **'Add exercise'**
  String get workoutTemplateAddExercise;

  /// No description provided for @workoutTemplateNoExercises.
  ///
  /// In en, this message translates to:
  /// **'No exercises. Add one to build the plan.'**
  String get workoutTemplateNoExercises;

  /// No description provided for @workoutTemplateExerciseNotes.
  ///
  /// In en, this message translates to:
  /// **'Exercise standing notes'**
  String get workoutTemplateExerciseNotes;

  /// No description provided for @workoutTemplateEditExerciseNotes.
  ///
  /// In en, this message translates to:
  /// **'Edit exercise notes'**
  String get workoutTemplateEditExerciseNotes;

  /// No description provided for @workoutTemplateSaveExerciseNotes.
  ///
  /// In en, this message translates to:
  /// **'Save exercise notes'**
  String get workoutTemplateSaveExerciseNotes;

  /// No description provided for @workoutTemplateRemoveExercise.
  ///
  /// In en, this message translates to:
  /// **'Remove exercise'**
  String get workoutTemplateRemoveExercise;

  /// No description provided for @workoutTemplateRemoveExerciseTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove exercise?'**
  String get workoutTemplateRemoveExerciseTitle;

  /// No description provided for @workoutTemplateRemoveExerciseMessage.
  ///
  /// In en, this message translates to:
  /// **'Its Prescriptions are removed from this plan. Logged Workouts remain unchanged.'**
  String get workoutTemplateRemoveExerciseMessage;

  /// No description provided for @workoutTemplateReorderExercise.
  ///
  /// In en, this message translates to:
  /// **'Reorder exercise'**
  String get workoutTemplateReorderExercise;

  /// No description provided for @workoutTemplatePrescriptionsHeading.
  ///
  /// In en, this message translates to:
  /// **'Prescriptions'**
  String get workoutTemplatePrescriptionsHeading;

  /// No description provided for @workoutTemplateAddPrescription.
  ///
  /// In en, this message translates to:
  /// **'Add Prescription'**
  String get workoutTemplateAddPrescription;

  /// No description provided for @workoutTemplateNoPrescriptions.
  ///
  /// In en, this message translates to:
  /// **'No Prescriptions'**
  String get workoutTemplateNoPrescriptions;

  /// No description provided for @workoutTemplateEditPrescription.
  ///
  /// In en, this message translates to:
  /// **'Edit Prescription'**
  String get workoutTemplateEditPrescription;

  /// No description provided for @workoutTemplatePrescriptionMode.
  ///
  /// In en, this message translates to:
  /// **'Prescription mode'**
  String get workoutTemplatePrescriptionMode;

  /// No description provided for @workoutTemplatePrescriptionFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed values'**
  String get workoutTemplatePrescriptionFixed;

  /// No description provided for @workoutTemplatePrescriptionCopyPrevious.
  ///
  /// In en, this message translates to:
  /// **'Copy previous'**
  String get workoutTemplatePrescriptionCopyPrevious;

  /// Helper text in the Prescription editor when Copy previous is selected: every value of these sets comes from the Last Session, so no target fields are shown.
  ///
  /// In en, this message translates to:
  /// **'Every value from last time'**
  String get prescriptionCopyPreviousHelper;

  /// A Prescription summary with no targets, as in '3 sets'.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set} other{{count} sets}}'**
  String prescriptionSummarySets(int count);

  /// A reps target in a Prescription summary, as in '3 × 8 reps'. reps is the target as entered.
  ///
  /// In en, this message translates to:
  /// **'{reps} reps'**
  String prescriptionSummaryReps(String reps);

  /// No description provided for @workoutTemplatePrescriptionRepeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get workoutTemplatePrescriptionRepeat;

  /// No description provided for @workoutTemplatePrescriptionRestAfter.
  ///
  /// In en, this message translates to:
  /// **'Rest after'**
  String get workoutTemplatePrescriptionRestAfter;

  /// No description provided for @workoutTemplatePrescriptionSeconds.
  ///
  /// In en, this message translates to:
  /// **'sec'**
  String get workoutTemplatePrescriptionSeconds;

  /// No description provided for @workoutTemplateSavePrescription.
  ///
  /// In en, this message translates to:
  /// **'Save Prescription'**
  String get workoutTemplateSavePrescription;

  /// No description provided for @workoutTemplateRemovePrescription.
  ///
  /// In en, this message translates to:
  /// **'Remove Prescription'**
  String get workoutTemplateRemovePrescription;

  /// No description provided for @workoutTemplateReorderPrescription.
  ///
  /// In en, this message translates to:
  /// **'Reorder Prescription'**
  String get workoutTemplateReorderPrescription;

  /// No description provided for @workoutTemplatePrescriptionCompletion.
  ///
  /// In en, this message translates to:
  /// **'Completion'**
  String get workoutTemplatePrescriptionCompletion;

  /// No description provided for @workoutTemplatePrescriptionCopyPreviousSummary.
  ///
  /// In en, this message translates to:
  /// **'Copy previous values'**
  String get workoutTemplatePrescriptionCopyPreviousSummary;

  /// No description provided for @workoutTemplatePrescriptionInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter valid non-negative values, a repeat of at least 1, and optional non-negative rest.'**
  String get workoutTemplatePrescriptionInvalid;

  /// No description provided for @workoutTemplatePrescriptionWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Check Prescription values'**
  String get workoutTemplatePrescriptionWarningTitle;

  /// No description provided for @workoutTemplatePrescriptionSaveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get workoutTemplatePrescriptionSaveAnyway;

  /// No description provided for @workoutTemplateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Saved workout unavailable'**
  String get workoutTemplateUnavailable;

  /// No description provided for @workoutTemplateExercisePickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Add exercise'**
  String get workoutTemplateExercisePickerTitle;

  /// No description provided for @workoutTemplateGroupsHeading.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get workoutTemplateGroupsHeading;

  /// No description provided for @workoutTemplateAddGroup.
  ///
  /// In en, this message translates to:
  /// **'Add Group'**
  String get workoutTemplateAddGroup;

  /// No description provided for @workoutTemplateNoGroups.
  ///
  /// In en, this message translates to:
  /// **'No Groups. Add a superset or circuit to this plan.'**
  String get workoutTemplateNoGroups;

  /// No description provided for @workoutTemplateGroupNeedsExercises.
  ///
  /// In en, this message translates to:
  /// **'Add at least two ungrouped exercises first.'**
  String get workoutTemplateGroupNeedsExercises;

  /// No description provided for @workoutTemplateCreateGroup.
  ///
  /// In en, this message translates to:
  /// **'Create Group'**
  String get workoutTemplateCreateGroup;

  /// No description provided for @workoutTemplateEditGroup.
  ///
  /// In en, this message translates to:
  /// **'Edit Group'**
  String get workoutTemplateEditGroup;

  /// No description provided for @workoutTemplateGroupName.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get workoutTemplateGroupName;

  /// No description provided for @workoutTemplateGroupColor.
  ///
  /// In en, this message translates to:
  /// **'Group color'**
  String get workoutTemplateGroupColor;

  /// No description provided for @workoutTemplateGroupColorPreview.
  ///
  /// In en, this message translates to:
  /// **'Group color preview {color}'**
  String workoutTemplateGroupColorPreview(String color);

  /// No description provided for @workoutTemplateGroupRounds.
  ///
  /// In en, this message translates to:
  /// **'Rounds'**
  String get workoutTemplateGroupRounds;

  /// No description provided for @workoutTemplateGroupRoundsHelp.
  ///
  /// In en, this message translates to:
  /// **'A round is one pass through every exercise in this Group.'**
  String get workoutTemplateGroupRoundsHelp;

  /// No description provided for @workoutTemplateGroupMembers.
  ///
  /// In en, this message translates to:
  /// **'Exercises'**
  String get workoutTemplateGroupMembers;

  /// No description provided for @workoutTemplateSelectedGroupMembers.
  ///
  /// In en, this message translates to:
  /// **'Selected exercises'**
  String get workoutTemplateSelectedGroupMembers;

  /// No description provided for @workoutTemplateAvailableGroupMembers.
  ///
  /// In en, this message translates to:
  /// **'Available exercises'**
  String get workoutTemplateAvailableGroupMembers;

  /// No description provided for @workoutTemplateNoSelectedGroupMembers.
  ///
  /// In en, this message translates to:
  /// **'Select at least two exercises below.'**
  String get workoutTemplateNoSelectedGroupMembers;

  /// No description provided for @workoutTemplateReorderGroupMember.
  ///
  /// In en, this message translates to:
  /// **'Reorder {name}'**
  String workoutTemplateReorderGroupMember(String name);

  /// No description provided for @workoutTemplateGroupMemberActions.
  ///
  /// In en, this message translates to:
  /// **'Group member actions for {name}'**
  String workoutTemplateGroupMemberActions(String name);

  /// No description provided for @workoutTemplateRemoveGroupMember.
  ///
  /// In en, this message translates to:
  /// **'Remove from Group'**
  String get workoutTemplateRemoveGroupMember;

  /// No description provided for @workoutTemplateGroupInOtherGroup.
  ///
  /// In en, this message translates to:
  /// **'In {name}'**
  String workoutTemplateGroupInOtherGroup(String name);

  /// No description provided for @workoutTemplateGroupNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a Group name.'**
  String get workoutTemplateGroupNameRequired;

  /// No description provided for @workoutTemplateGroupColorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a color as #RRGGBB.'**
  String get workoutTemplateGroupColorInvalid;

  /// No description provided for @workoutTemplateGroupRoundsInvalid.
  ///
  /// In en, this message translates to:
  /// **'Rounds must be a whole number of at least 1.'**
  String get workoutTemplateGroupRoundsInvalid;

  /// No description provided for @workoutTemplateGroupMembersInvalid.
  ///
  /// In en, this message translates to:
  /// **'Select at least two exercises.'**
  String get workoutTemplateGroupMembersInvalid;

  /// No description provided for @workoutTemplateSaveGroup.
  ///
  /// In en, this message translates to:
  /// **'Save Group'**
  String get workoutTemplateSaveGroup;

  /// No description provided for @workoutTemplateGroupActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The Group could not be updated.'**
  String get workoutTemplateGroupActionFailed;

  /// No description provided for @workoutTemplateGroupRoundsCount.
  ///
  /// In en, this message translates to:
  /// **'{rounds, plural, =1{1 round} other{{rounds} rounds}}'**
  String workoutTemplateGroupRoundsCount(int rounds);

  /// No description provided for @workoutTemplateGroupMemberCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 exercise} other{{count} exercises}}'**
  String workoutTemplateGroupMemberCount(int count);

  /// No description provided for @workoutTemplateGroupMembership.
  ///
  /// In en, this message translates to:
  /// **'{name} · {rounds, plural, =1{1 round} other{{rounds} rounds}}'**
  String workoutTemplateGroupMembership(String name, int rounds);

  /// No description provided for @workoutTemplateGroupColorIndicator.
  ///
  /// In en, this message translates to:
  /// **'Group color for {name}'**
  String workoutTemplateGroupColorIndicator(String name);

  /// No description provided for @workoutTemplateReorderGroup.
  ///
  /// In en, this message translates to:
  /// **'Reorder Group {name}'**
  String workoutTemplateReorderGroup(String name);

  /// No description provided for @workoutTemplateGroupActions.
  ///
  /// In en, this message translates to:
  /// **'Group actions for {name}'**
  String workoutTemplateGroupActions(String name);

  /// No description provided for @workoutTemplateMoveGroupEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get workoutTemplateMoveGroupEarlier;

  /// No description provided for @workoutTemplateMoveGroupLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get workoutTemplateMoveGroupLater;

  /// No description provided for @workoutTemplateDissolveGroup.
  ///
  /// In en, this message translates to:
  /// **'Dissolve Group'**
  String get workoutTemplateDissolveGroup;

  /// No description provided for @workoutTemplateDissolveGroupTitle.
  ///
  /// In en, this message translates to:
  /// **'Dissolve {name}?'**
  String workoutTemplateDissolveGroupTitle(String name);

  /// No description provided for @workoutTemplateDissolveGroupMessage.
  ///
  /// In en, this message translates to:
  /// **'Exercises and Prescriptions stay in this saved workout.'**
  String get workoutTemplateDissolveGroupMessage;

  /// No description provided for @workoutTemplateDissolveGroupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Group dissolved'**
  String get workoutTemplateDissolveGroupSuccess;

  /// No description provided for @workoutTemplateGroupedExerciseRemoveTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove from {name} first'**
  String workoutTemplateGroupedExerciseRemoveTitle(String name);

  /// No description provided for @workoutTemplateGroupedExerciseRemoveMessage.
  ///
  /// In en, this message translates to:
  /// **'Edit or dissolve the Group before removing this exercise.'**
  String get workoutTemplateGroupedExerciseRemoveMessage;

  /// No description provided for @routinePlansTitle.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get routinePlansTitle;

  /// No description provided for @routinePlansNew.
  ///
  /// In en, this message translates to:
  /// **'New Routine'**
  String get routinePlansNew;

  /// No description provided for @routinePlansCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'Create Routine'**
  String get routinePlansCreateTitle;

  /// No description provided for @routinePlansCreate.
  ///
  /// In en, this message translates to:
  /// **'Create Routine'**
  String get routinePlansCreate;

  /// No description provided for @routinePlansNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Routine name'**
  String get routinePlansNameLabel;

  /// No description provided for @routinePlansNotesLabel.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get routinePlansNotesLabel;

  /// No description provided for @routinePlansNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a Routine name.'**
  String get routinePlansNameRequired;

  /// No description provided for @routinePlansUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Routines unavailable'**
  String get routinePlansUnavailable;

  /// No description provided for @routinePlansActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The Routine could not be updated.'**
  String get routinePlansActionFailed;

  /// No description provided for @routinePlansEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No Routines yet'**
  String get routinePlansEmptyTitle;

  /// No description provided for @routinePlansEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create a Routine to keep the workouts of one plan together.'**
  String get routinePlansEmptyMessage;

  /// No description provided for @routinePlansActiveHeading.
  ///
  /// In en, this message translates to:
  /// **'ACTIVE'**
  String get routinePlansActiveHeading;

  /// No description provided for @routinePlansShowArchived.
  ///
  /// In en, this message translates to:
  /// **'Show archived Routines'**
  String get routinePlansShowArchived;

  /// No description provided for @routinePlansHideArchived.
  ///
  /// In en, this message translates to:
  /// **'Hide archived Routines'**
  String get routinePlansHideArchived;

  /// No description provided for @routinePlansArchivedHeading.
  ///
  /// In en, this message translates to:
  /// **'ARCHIVED'**
  String get routinePlansArchivedHeading;

  /// No description provided for @routinePlansArchivedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No archived Routines'**
  String get routinePlansArchivedEmpty;

  /// No description provided for @routinePlansTemplateCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String routinePlansTemplateCount(int count);

  /// No description provided for @routinePlansArchivedTemplateCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 archived} other{{count} archived}}'**
  String routinePlansArchivedTemplateCount(int count);

  /// No description provided for @routinePlansOpenTooltip.
  ///
  /// In en, this message translates to:
  /// **'Open Routine {name}'**
  String routinePlansOpenTooltip(String name);

  /// No description provided for @routinePlansArchivedTileLabel.
  ///
  /// In en, this message translates to:
  /// **'Archived Routine {name}'**
  String routinePlansArchivedTileLabel(String name);

  /// No description provided for @routinePlansArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive Routine'**
  String get routinePlansArchive;

  /// No description provided for @routinePlansRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore Routine'**
  String get routinePlansRestore;

  /// No description provided for @routinePlansCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get routinePlansCancel;

  /// No description provided for @routinePlansArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive {name}?'**
  String routinePlansArchiveTitle(String name);

  /// No description provided for @routinePlansArchiveMessage.
  ///
  /// In en, this message translates to:
  /// **'Its saved workouts remain unchanged, and the Routine can be restored.'**
  String get routinePlansArchiveMessage;

  /// No description provided for @routinePlansSaveDetails.
  ///
  /// In en, this message translates to:
  /// **'Save Routine'**
  String get routinePlansSaveDetails;

  /// No description provided for @routinePlansTemplatesHeading.
  ///
  /// In en, this message translates to:
  /// **'Workouts'**
  String get routinePlansTemplatesHeading;

  /// No description provided for @routinePlansAddTemplate.
  ///
  /// In en, this message translates to:
  /// **'Add workout'**
  String get routinePlansAddTemplate;

  /// No description provided for @routinePlansNoTemplates.
  ///
  /// In en, this message translates to:
  /// **'No workouts in this Routine yet.'**
  String get routinePlansNoTemplates;

  /// No description provided for @routinePlansTemplateLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout'**
  String get routinePlansTemplateLabel;

  /// No description provided for @routinePlansArchivedTemplateLabel.
  ///
  /// In en, this message translates to:
  /// **'Archived workout'**
  String get routinePlansArchivedTemplateLabel;

  /// No description provided for @routinePlansRestoreTemplate.
  ///
  /// In en, this message translates to:
  /// **'Restore workout'**
  String get routinePlansRestoreTemplate;

  /// No description provided for @routinePlansReorderTemplate.
  ///
  /// In en, this message translates to:
  /// **'Reorder {name}'**
  String routinePlansReorderTemplate(String name);

  /// No description provided for @routinePlansEntryActions.
  ///
  /// In en, this message translates to:
  /// **'Routine entry actions for {name}'**
  String routinePlansEntryActions(String name);

  /// No description provided for @routinePlansMoveEarlier.
  ///
  /// In en, this message translates to:
  /// **'Move earlier'**
  String get routinePlansMoveEarlier;

  /// No description provided for @routinePlansMoveLater.
  ///
  /// In en, this message translates to:
  /// **'Move later'**
  String get routinePlansMoveLater;

  /// No description provided for @routinePlansRemoveReference.
  ///
  /// In en, this message translates to:
  /// **'Remove from Routine'**
  String get routinePlansRemoveReference;

  /// No description provided for @routinePlansRemoveReferenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String routinePlansRemoveReferenceTitle(String name);

  /// No description provided for @routinePlansRemoveReferenceMessage.
  ///
  /// In en, this message translates to:
  /// **'This removes it only from {name}. The saved workout remains available everywhere else.'**
  String routinePlansRemoveReferenceMessage(String name);

  /// No description provided for @routinePlansTemplatePickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Add workout'**
  String get routinePlansTemplatePickerTitle;

  /// No description provided for @routinePlansNoAvailableTemplates.
  ///
  /// In en, this message translates to:
  /// **'Create a saved workout in Library before adding one to this Routine.'**
  String get routinePlansNoAvailableTemplates;

  /// No description provided for @routinePlansCadenceHeading.
  ///
  /// In en, this message translates to:
  /// **'Cadence'**
  String get routinePlansCadenceHeading;

  /// No description provided for @routinePlansCadenceLabel.
  ///
  /// In en, this message translates to:
  /// **'Routine cadence'**
  String get routinePlansCadenceLabel;

  /// No description provided for @routinePlansCadenceNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get routinePlansCadenceNone;

  /// No description provided for @routinePlansCadenceWeekly.
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get routinePlansCadenceWeekly;

  /// No description provided for @routinePlansCadenceRotating.
  ///
  /// In en, this message translates to:
  /// **'Rotating'**
  String get routinePlansCadenceRotating;

  /// No description provided for @routinePlansRotatingWindowLabel.
  ///
  /// In en, this message translates to:
  /// **'Number of positions'**
  String get routinePlansRotatingWindowLabel;

  /// No description provided for @routinePlansRotatingWindowHelp.
  ///
  /// In en, this message translates to:
  /// **'Each position can hold more than one workout.'**
  String get routinePlansRotatingWindowHelp;

  /// No description provided for @routinePlansRotatingWindowError.
  ///
  /// In en, this message translates to:
  /// **'Enter a whole number of 1 or more.'**
  String get routinePlansRotatingWindowError;

  /// No description provided for @routinePlansCadenceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose a valid Cadence.'**
  String get routinePlansCadenceInvalid;

  /// No description provided for @routinePlansSaveCadence.
  ///
  /// In en, this message translates to:
  /// **'Save Cadence'**
  String get routinePlansSaveCadence;

  /// No description provided for @routinePlansCadenceWarningTitle.
  ///
  /// In en, this message translates to:
  /// **'Save a long rotation?'**
  String get routinePlansCadenceWarningTitle;

  /// No description provided for @routinePlansCadenceWarningMessage.
  ///
  /// In en, this message translates to:
  /// **'A rotating Cadence above 31 positions is unusual. You can still save it.'**
  String get routinePlansCadenceWarningMessage;

  /// No description provided for @routinePlansSaveAnyway.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get routinePlansSaveAnyway;

  /// No description provided for @routinePlansMonday.
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get routinePlansMonday;

  /// No description provided for @routinePlansTuesday.
  ///
  /// In en, this message translates to:
  /// **'Tuesday'**
  String get routinePlansTuesday;

  /// No description provided for @routinePlansWednesday.
  ///
  /// In en, this message translates to:
  /// **'Wednesday'**
  String get routinePlansWednesday;

  /// No description provided for @routinePlansThursday.
  ///
  /// In en, this message translates to:
  /// **'Thursday'**
  String get routinePlansThursday;

  /// No description provided for @routinePlansFriday.
  ///
  /// In en, this message translates to:
  /// **'Friday'**
  String get routinePlansFriday;

  /// No description provided for @routinePlansSaturday.
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get routinePlansSaturday;

  /// No description provided for @routinePlansSunday.
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get routinePlansSunday;

  /// No description provided for @routinePlansRotatingSlot.
  ///
  /// In en, this message translates to:
  /// **'Position {slot}'**
  String routinePlansRotatingSlot(int slot);

  /// No description provided for @routinePlansAddTemplateToSlot.
  ///
  /// In en, this message translates to:
  /// **'Add workout to {slot}'**
  String routinePlansAddTemplateToSlot(String slot);

  /// No description provided for @routinePlansDropHere.
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get routinePlansDropHere;

  /// No description provided for @routinePlansRest.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get routinePlansRest;

  /// No description provided for @routinePlansRestSlotLabel.
  ///
  /// In en, this message translates to:
  /// **'{slot}, Rest'**
  String routinePlansRestSlotLabel(String slot);

  /// No description provided for @routinePlansMoveToSlot.
  ///
  /// In en, this message translates to:
  /// **'Move to another slot'**
  String get routinePlansMoveToSlot;

  /// No description provided for @routinePlansMoveToSlotTitle.
  ///
  /// In en, this message translates to:
  /// **'Move {name}'**
  String routinePlansMoveToSlotTitle(String name);

  /// No description provided for @routinePlansCurrentSlot.
  ///
  /// In en, this message translates to:
  /// **'Current slot'**
  String get routinePlansCurrentSlot;

  /// No description provided for @workoutCaptureMenuAction.
  ///
  /// In en, this message translates to:
  /// **'Save for reuse'**
  String get workoutCaptureMenuAction;

  /// No description provided for @workoutCaptureTitle.
  ///
  /// In en, this message translates to:
  /// **'Save workout for reuse'**
  String get workoutCaptureTitle;

  /// No description provided for @workoutCaptureLoading.
  ///
  /// In en, this message translates to:
  /// **'Preparing capture preview'**
  String get workoutCaptureLoading;

  /// No description provided for @workoutCapturePreviewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This workout could not be prepared for capture. Try again.'**
  String get workoutCapturePreviewUnavailable;

  /// No description provided for @workoutCaptureRetry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get workoutCaptureRetry;

  /// No description provided for @workoutCaptureClose.
  ///
  /// In en, this message translates to:
  /// **'Close capture sheet'**
  String get workoutCaptureClose;

  /// No description provided for @workoutCapturePickerClose.
  ///
  /// In en, this message translates to:
  /// **'Close picker'**
  String get workoutCapturePickerClose;

  /// No description provided for @workoutCaptureCountsSemantics.
  ///
  /// In en, this message translates to:
  /// **'Capture preview: {exerciseCount, plural, =0{no exercises} =1{1 exercise} other{{exerciseCount} exercises}}, {setCount, plural, =0{no sets} =1{1 set} other{{setCount} sets}}, and {groupCount, plural, =0{no groups} =1{1 group} other{{groupCount} groups}}.'**
  String workoutCaptureCountsSemantics(
      int exerciseCount, int setCount, int groupCount);

  /// No description provided for @workoutCaptureExerciseCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No exercises} =1{1 exercise} other{{count} exercises}}'**
  String workoutCaptureExerciseCount(int count);

  /// No description provided for @workoutCaptureSetCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No sets} =1{1 set} other{{count} sets}}'**
  String workoutCaptureSetCount(int count);

  /// No description provided for @workoutCaptureGroupCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No groups} =1{1 group} other{{count} groups}}'**
  String workoutCaptureGroupCount(int count);

  /// No description provided for @workoutCaptureNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Workout name'**
  String get workoutCaptureNameLabel;

  /// No description provided for @workoutCaptureNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a workout name.'**
  String get workoutCaptureNameRequired;

  /// No description provided for @workoutCaptureRoutineLabel.
  ///
  /// In en, this message translates to:
  /// **'Add to Routine'**
  String get workoutCaptureRoutineLabel;

  /// No description provided for @workoutCaptureRoutineHelp.
  ///
  /// In en, this message translates to:
  /// **'Optional. Collection Routines append the reference; Cadence Routines require a slot.'**
  String get workoutCaptureRoutineHelp;

  /// No description provided for @workoutCaptureRoutineNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get workoutCaptureRoutineNone;

  /// No description provided for @workoutCaptureRoutinesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading Routines'**
  String get workoutCaptureRoutinesLoading;

  /// No description provided for @workoutCaptureRoutinePickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a Routine'**
  String get workoutCaptureRoutinePickerTitle;

  /// No description provided for @workoutCaptureRoutineUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The selected Routine is no longer available. Choose another Routine or None.'**
  String get workoutCaptureRoutineUnavailable;

  /// No description provided for @workoutCaptureCadenceChanged.
  ///
  /// In en, this message translates to:
  /// **'This Routine\'s Cadence changed. Review the placement and choose an available slot.'**
  String get workoutCaptureCadenceChanged;

  /// No description provided for @workoutCaptureCadenceRoutineOption.
  ///
  /// In en, this message translates to:
  /// **'{name} - choose slot'**
  String workoutCaptureCadenceRoutineOption(String name);

  /// No description provided for @workoutCaptureCollectionRoutineOption.
  ///
  /// In en, this message translates to:
  /// **'{name} - collection'**
  String workoutCaptureCollectionRoutineOption(String name);

  /// No description provided for @workoutCaptureSlotLabel.
  ///
  /// In en, this message translates to:
  /// **'Cadence slot'**
  String get workoutCaptureSlotLabel;

  /// No description provided for @workoutCaptureChooseSlot.
  ///
  /// In en, this message translates to:
  /// **'Choose a slot'**
  String get workoutCaptureChooseSlot;

  /// No description provided for @workoutCaptureSlotRequired.
  ///
  /// In en, this message translates to:
  /// **'Choose a Cadence slot.'**
  String get workoutCaptureSlotRequired;

  /// No description provided for @workoutCaptureSlotPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a Cadence slot'**
  String get workoutCaptureSlotPickerTitle;

  /// No description provided for @workoutCaptureSlotNumberLabel.
  ///
  /// In en, this message translates to:
  /// **'Slot number'**
  String get workoutCaptureSlotNumberLabel;

  /// No description provided for @workoutCaptureSlotRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from 1 to {count} or choose from the list.'**
  String workoutCaptureSlotRange(int count);

  /// No description provided for @workoutCaptureSlotOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Enter an available slot number.'**
  String get workoutCaptureSlotOutOfRange;

  /// No description provided for @workoutCaptureChooseSlotAction.
  ///
  /// In en, this message translates to:
  /// **'Choose slot'**
  String get workoutCaptureChooseSlotAction;

  /// No description provided for @workoutCaptureReferenceNote.
  ///
  /// In en, this message translates to:
  /// **'This creates a new saved workout from what you logged. The logged workout stays unchanged; adding it to a Routine adds only a reference.'**
  String get workoutCaptureReferenceNote;

  /// No description provided for @workoutCaptureErrorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Cannot save yet'**
  String get workoutCaptureErrorsTitle;

  /// No description provided for @workoutCaptureWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'Review before saving'**
  String get workoutCaptureWarningsTitle;

  /// No description provided for @workoutCaptureAcceptWarnings.
  ///
  /// In en, this message translates to:
  /// **'I reviewed these warnings and want to save anyway.'**
  String get workoutCaptureAcceptWarnings;

  /// No description provided for @workoutCaptureSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get workoutCaptureSave;

  /// No description provided for @workoutCaptureSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving...'**
  String get workoutCaptureSaving;

  /// No description provided for @workoutCaptureSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'The saved workout could not be created. Review your choices and try again.'**
  String get workoutCaptureSaveFailed;

  /// No description provided for @workoutCaptureSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved for reuse.'**
  String get workoutCaptureSaved;

  /// No description provided for @workoutUpdateTemplateMenuAction.
  ///
  /// In en, this message translates to:
  /// **'Update saved workout'**
  String get workoutUpdateTemplateMenuAction;

  /// No description provided for @templateUpdatePromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Update \"{name}\"?'**
  String templateUpdatePromptTitle(String name);

  /// No description provided for @templateUpdateDismissAction.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get templateUpdateDismissAction;

  /// No description provided for @templateUpdateConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Update saved workout'**
  String get templateUpdateConfirmAction;

  /// No description provided for @templateUpdateConfirmedMessage.
  ///
  /// In en, this message translates to:
  /// **'Saved workout updated.'**
  String get templateUpdateConfirmedMessage;

  /// No description provided for @templateUpdateNotLinkedMessage.
  ///
  /// In en, this message translates to:
  /// **'This workout didn\'t start from a saved workout.'**
  String get templateUpdateNotLinkedMessage;

  /// No description provided for @templateUpdateGroupsChangedNote.
  ///
  /// In en, this message translates to:
  /// **'Exercise groups changed'**
  String get templateUpdateGroupsChangedNote;

  /// No description provided for @templateUpdateNoChangesNote.
  ///
  /// In en, this message translates to:
  /// **'No changes to update'**
  String get templateUpdateNoChangesNote;

  /// No description provided for @templateChangeAdd.
  ///
  /// In en, this message translates to:
  /// **'Add {exercise}'**
  String templateChangeAdd(String exercise);

  /// No description provided for @templateChangeRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {exercise}'**
  String templateChangeRemove(String exercise);

  /// No description provided for @templateChangeSets.
  ///
  /// In en, this message translates to:
  /// **'{exercise}: sets changed'**
  String templateChangeSets(String exercise);

  /// No description provided for @templateStartNoExercises.
  ///
  /// In en, this message translates to:
  /// **'No exercises'**
  String get templateStartNoExercises;

  /// No description provided for @templateStartEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" has no exercises'**
  String templateStartEmptyTitle(String name);

  /// No description provided for @templateStartEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Starting it opens an empty workout. Add exercises to it to have them load when you start it.'**
  String get templateStartEmptyMessage;

  /// No description provided for @templateStartEmptyConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Start empty workout'**
  String get templateStartEmptyConfirmAction;

  /// No description provided for @workoutTemplateNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'Plan notes'**
  String get workoutTemplateNotesTitle;

  /// No description provided for @workoutTemplateNotesSource.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String workoutTemplateNotesSource(String name);

  /// No description provided for @workoutTemplateNotesShowMore.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get workoutTemplateNotesShowMore;

  /// No description provided for @workoutTemplateNotesShowLess.
  ///
  /// In en, this message translates to:
  /// **'Show less'**
  String get workoutTemplateNotesShowLess;

  /// No description provided for @activityBackupRestoreActor.
  ///
  /// In en, this message translates to:
  /// **'Backup restore'**
  String get activityBackupRestoreActor;

  /// No description provided for @backupRestoreSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get backupRestoreSectionTitle;

  /// No description provided for @backupRestoreDescription.
  ///
  /// In en, this message translates to:
  /// **'Bring in workouts, food, and body readings from a Perennia backup file. Restoring only adds and updates; nothing on this device is erased.'**
  String get backupRestoreDescription;

  /// No description provided for @backupRestoreButton.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get backupRestoreButton;

  /// No description provided for @backupRestoreReadingProgress.
  ///
  /// In en, this message translates to:
  /// **'Reading backup…'**
  String get backupRestoreReadingProgress;

  /// No description provided for @backupRestoreRestoringProgress.
  ///
  /// In en, this message translates to:
  /// **'Restoring…'**
  String get backupRestoreRestoringProgress;

  /// No description provided for @backupRestorePassphraseTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted backup'**
  String get backupRestorePassphraseTitle;

  /// No description provided for @backupRestorePassphraseMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter the passphrase this backup was made with.'**
  String get backupRestorePassphraseMessage;

  /// No description provided for @backupRestorePassphraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Backup passphrase'**
  String get backupRestorePassphraseLabel;

  /// No description provided for @backupRestorePassphraseRejected.
  ///
  /// In en, this message translates to:
  /// **'That passphrase didn\'t unlock this backup.'**
  String get backupRestorePassphraseRejected;

  /// No description provided for @backupRestoreUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get backupRestoreUnlockAction;

  /// No description provided for @backupRestoreCancelAction.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get backupRestoreCancelAction;

  /// No description provided for @backupRestoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get backupRestoreConfirmTitle;

  /// No description provided for @backupRestoreCreatedAt.
  ///
  /// In en, this message translates to:
  /// **'Made {date}'**
  String backupRestoreCreatedAt(String date);

  /// No description provided for @backupRestoreWorkoutCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String backupRestoreWorkoutCount(int count);

  /// No description provided for @backupRestoreSetCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 set} other{{count} sets}}'**
  String backupRestoreSetCount(int count);

  /// No description provided for @backupRestoreFoodEntryCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 food entry} other{{count} food entries}}'**
  String backupRestoreFoodEntryCount(int count);

  /// No description provided for @backupRestoreMetricReadingCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 metric reading} other{{count} metric readings}}'**
  String backupRestoreMetricReadingCount(int count);

  /// No description provided for @backupRestoreMergeExplanation.
  ///
  /// In en, this message translates to:
  /// **'Restoring adds anything this device is missing. Nothing here is erased: when the backup and this device both have the same item, the more recently edited one is kept. You can undo the restore from Recent activity.'**
  String get backupRestoreMergeExplanation;

  /// No description provided for @backupRestoreConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get backupRestoreConfirmAction;

  /// No description provided for @backupRestoreDoneTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup restored'**
  String get backupRestoreDoneTitle;

  /// No description provided for @backupRestoreChangedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new: this device already had everything in the backup.} =1{1 item added or updated.} other{{count} items added or updated.}}'**
  String backupRestoreChangedCount(int count);

  /// No description provided for @backupRestoreUnchangedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item was already up to date.} other{{count} items were already up to date.}}'**
  String backupRestoreUnchangedCount(int count);

  /// No description provided for @backupRestoreDoneAction.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get backupRestoreDoneAction;

  /// No description provided for @backupRestoreFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore this backup'**
  String get backupRestoreFailedTitle;

  /// No description provided for @backupRestoreUnreadableMessage.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a Perennia backup, or it\'s damaged. Nothing on this device was changed.'**
  String get backupRestoreUnreadableMessage;

  /// No description provided for @backupRestoreNewerVersionMessage.
  ///
  /// In en, this message translates to:
  /// **'This backup was made by a newer version of Perennia. Update the app, then try again. Nothing on this device was changed.'**
  String get backupRestoreNewerVersionMessage;

  /// No description provided for @backupSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Backup & restore'**
  String get backupSettingsTitle;

  /// No description provided for @backupSettingsHubSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Back up to a file or restore one'**
  String get backupSettingsHubSubtitle;

  /// No description provided for @backupNowSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Back up'**
  String get backupNowSectionTitle;

  /// No description provided for @backupNowDescription.
  ///
  /// In en, this message translates to:
  /// **'Save your workouts, food, and body readings to a backup file. Keep it somewhere off this phone, like a cloud drive, so you can restore it on a new one.'**
  String get backupNowDescription;

  /// No description provided for @backupNowButton.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backupNowButton;

  /// No description provided for @backupNowProgress.
  ///
  /// In en, this message translates to:
  /// **'Backing up…'**
  String get backupNowProgress;

  /// No description provided for @backupNowSavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Backup saved.'**
  String get backupNowSavedMessage;

  /// No description provided for @backupNowFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the backup'**
  String get backupNowFailedTitle;

  /// No description provided for @backupNowFailedMessage.
  ///
  /// In en, this message translates to:
  /// **'The backup file couldn\'t be written there. Try again, or choose another place.'**
  String get backupNowFailedMessage;

  /// No description provided for @backupNowUnsupportedMessage.
  ///
  /// In en, this message translates to:
  /// **'This device can\'t save a backup file.'**
  String get backupNowUnsupportedMessage;

  /// No description provided for @backupPassphraseLabel.
  ///
  /// In en, this message translates to:
  /// **'Backup passphrase'**
  String get backupPassphraseLabel;

  /// No description provided for @backupPassphraseHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional. When set, backups are encrypted, and restoring one asks for this passphrase. Without it the backup can\'t be opened.'**
  String get backupPassphraseHelper;

  /// No description provided for @autoBackupSwitchTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-backup'**
  String get autoBackupSwitchTitle;

  /// No description provided for @autoBackupChooseFolderButton.
  ///
  /// In en, this message translates to:
  /// **'Choose backup folder'**
  String get autoBackupChooseFolderButton;

  /// No description provided for @autoBackupFolderWarningLabel.
  ///
  /// In en, this message translates to:
  /// **'Auto-backup folder warning'**
  String get autoBackupFolderWarningLabel;

  /// No description provided for @autoBackupGrantPrompt.
  ///
  /// In en, this message translates to:
  /// **'Choose a backup folder again to resume auto-backup.'**
  String get autoBackupGrantPrompt;

  /// No description provided for @startWorkoutSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Start a workout'**
  String get startWorkoutSheetTitle;

  /// No description provided for @startWorkoutFocusSection.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get startWorkoutFocusSection;

  /// No description provided for @startWorkoutEditFocusesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Edit focuses'**
  String get startWorkoutEditFocusesTooltip;

  /// No description provided for @startWorkoutEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty workout'**
  String get startWorkoutEmpty;

  /// No description provided for @startWorkoutEmptySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Start without a focus'**
  String get startWorkoutEmptySubtitle;

  /// No description provided for @startWorkoutFocusTileLabel.
  ///
  /// In en, this message translates to:
  /// **'Start a workout: {focus}'**
  String startWorkoutFocusTileLabel(String focus);

  /// No description provided for @workoutNoFocus.
  ///
  /// In en, this message translates to:
  /// **'No focus'**
  String get workoutNoFocus;

  /// No description provided for @workoutFocusSemanticLabel.
  ///
  /// In en, this message translates to:
  /// **'Focus: {focus}. Change focus'**
  String workoutFocusSemanticLabel(String focus);

  /// No description provided for @workoutChooseFocus.
  ///
  /// In en, this message translates to:
  /// **'Choose a focus'**
  String get workoutChooseFocus;

  /// No description provided for @workoutFocusChanged.
  ///
  /// In en, this message translates to:
  /// **'Focus set to {focus}'**
  String workoutFocusChanged(String focus);

  /// No description provided for @workoutFocusCleared.
  ///
  /// In en, this message translates to:
  /// **'Focus removed'**
  String get workoutFocusCleared;

  /// No description provided for @focusPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get focusPickerTitle;

  /// No description provided for @focusPickerNone.
  ///
  /// In en, this message translates to:
  /// **'No focus'**
  String get focusPickerNone;

  /// No description provided for @focusPickerEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit focuses'**
  String get focusPickerEdit;

  /// No description provided for @focusArchivedName.
  ///
  /// In en, this message translates to:
  /// **'{focus} (archived)'**
  String focusArchivedName(String focus);

  /// No description provided for @focusLibraryYourExercises.
  ///
  /// In en, this message translates to:
  /// **'Recent under {focus}'**
  String focusLibraryYourExercises(String focus);

  /// No description provided for @focusLibraryCatalog.
  ///
  /// In en, this message translates to:
  /// **'More {focus} exercises'**
  String focusLibraryCatalog(String focus);

  /// No description provided for @focusLibraryBrowseAll.
  ///
  /// In en, this message translates to:
  /// **'Browse all {focus} exercises'**
  String focusLibraryBrowseAll(String focus);

  /// No description provided for @focusLibrarySearchAll.
  ///
  /// In en, this message translates to:
  /// **'Search all exercises'**
  String get focusLibrarySearchAll;

  /// No description provided for @focusLibraryAddExerciseTooltip.
  ///
  /// In en, this message translates to:
  /// **'Add {exercise}'**
  String focusLibraryAddExerciseTooltip(String exercise);

  /// No description provided for @focusUseToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get focusUseToday;

  /// No description provided for @focusUseYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get focusUseYesterday;

  /// No description provided for @focusUseWorkoutCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 workout} other{{count} workouts}}'**
  String focusUseWorkoutCount(int count);

  /// No description provided for @focusUseSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{when} · {count}'**
  String focusUseSubtitle(String when, String count);

  /// No description provided for @exerciseCatalogFocusAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get exerciseCatalogFocusAll;

  /// No description provided for @exerciseCatalogFocusFilterLabel.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get exerciseCatalogFocusFilterLabel;

  /// No description provided for @exerciseCatalogInFocus.
  ///
  /// In en, this message translates to:
  /// **'In {focus}'**
  String exerciseCatalogInFocus(String focus);

  /// No description provided for @exerciseCatalogOtherExercises.
  ///
  /// In en, this message translates to:
  /// **'Other exercises'**
  String get exerciseCatalogOtherExercises;

  /// No description provided for @focusManagerTitle.
  ///
  /// In en, this message translates to:
  /// **'Focuses'**
  String get focusManagerTitle;

  /// No description provided for @focusManagerLibrarySubtitle.
  ///
  /// In en, this message translates to:
  /// **'What you train, for starting a workout'**
  String get focusManagerLibrarySubtitle;

  /// No description provided for @focusManagerAdd.
  ///
  /// In en, this message translates to:
  /// **'Add focus'**
  String get focusManagerAdd;

  /// No description provided for @focusManagerNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get focusManagerNameLabel;

  /// No description provided for @focusManagerRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get focusManagerRename;

  /// No description provided for @focusManagerArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get focusManagerArchive;

  /// No description provided for @focusManagerSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get focusManagerSave;

  /// No description provided for @focusManagerReorderHint.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to reorder.'**
  String get focusManagerReorderHint;

  /// No description provided for @focusManagerArchiveTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive {focus}?'**
  String focusManagerArchiveTitle(String focus);

  /// No description provided for @focusColorMenu.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get focusColorMenu;

  /// No description provided for @focusColorDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Color for {name}'**
  String focusColorDialogTitle(String name);

  /// No description provided for @focusColorBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get focusColorBack;

  /// No description provided for @focusColorCardio.
  ///
  /// In en, this message translates to:
  /// **'Cardio'**
  String get focusColorCardio;

  /// No description provided for @focusColorCore.
  ///
  /// In en, this message translates to:
  /// **'Core'**
  String get focusColorCore;

  /// No description provided for @focusColorShoulders.
  ///
  /// In en, this message translates to:
  /// **'Shoulders'**
  String get focusColorShoulders;

  /// No description provided for @focusColorArms.
  ///
  /// In en, this message translates to:
  /// **'Arms'**
  String get focusColorArms;

  /// No description provided for @focusColorLegs.
  ///
  /// In en, this message translates to:
  /// **'Legs'**
  String get focusColorLegs;

  /// No description provided for @focusColorChest.
  ///
  /// In en, this message translates to:
  /// **'Chest'**
  String get focusColorChest;

  /// No description provided for @focusManagerArchiveBody.
  ///
  /// In en, this message translates to:
  /// **'Workouts already logged under it keep it. It stops being offered when you start a workout.'**
  String get focusManagerArchiveBody;

  /// No description provided for @focusManagerDuplicateName.
  ///
  /// In en, this message translates to:
  /// **'A focus with that name already exists.'**
  String get focusManagerDuplicateName;

  /// No description provided for @focusManagerEmptyName.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get focusManagerEmptyName;

  /// No description provided for @focusManagerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No focuses. Add one to start workouts from it.'**
  String get focusManagerEmpty;

  /// No description provided for @exerciseEditorFocusesLabel.
  ///
  /// In en, this message translates to:
  /// **'Focuses'**
  String get exerciseEditorFocusesLabel;

  /// No description provided for @exerciseEditorFocusesHelp.
  ///
  /// In en, this message translates to:
  /// **'Offered first when you start a workout under one of these.'**
  String get exerciseEditorFocusesHelp;

  /// No description provided for @workoutTemplateFocusLabel.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get workoutTemplateFocusLabel;

  /// No description provided for @homeSessionHeaderWithFocus.
  ///
  /// In en, this message translates to:
  /// **'{focus} · {time}'**
  String homeSessionHeaderWithFocus(String focus, String time);

  /// No description provided for @focusLibraryHeading.
  ///
  /// In en, this message translates to:
  /// **'Add your first exercise'**
  String get focusLibraryHeading;

  /// No description provided for @focusLibraryStaples.
  ///
  /// In en, this message translates to:
  /// **'{focus} staples'**
  String focusLibraryStaples(String focus);

  /// No description provided for @focusManagerSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the focus. Try again.'**
  String get focusManagerSaveFailed;

  /// No description provided for @protocolEditorNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New Protocol'**
  String get protocolEditorNewTitle;

  /// No description provided for @protocolEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Protocol'**
  String get protocolEditorEditTitle;

  /// No description provided for @protocolEditorNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get protocolEditorNameLabel;

  /// No description provided for @protocolEditorStartDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Start date'**
  String get protocolEditorStartDateLabel;

  /// No description provided for @protocolEditorPeriodHeading.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get protocolEditorPeriodHeading;

  /// No description provided for @protocolEditorUntilLabel.
  ///
  /// In en, this message translates to:
  /// **'Until an end date'**
  String get protocolEditorUntilLabel;

  /// No description provided for @protocolEditorOngoing.
  ///
  /// In en, this message translates to:
  /// **'Ongoing, with no end date'**
  String get protocolEditorOngoing;

  /// No description provided for @protocolEditorEndDateLabel.
  ///
  /// In en, this message translates to:
  /// **'End date'**
  String get protocolEditorEndDateLabel;

  /// No description provided for @protocolEditorDoseCountButton.
  ///
  /// In en, this message translates to:
  /// **'Set the end date from a number of doses'**
  String get protocolEditorDoseCountButton;

  /// No description provided for @protocolEditorDoseCountTitle.
  ///
  /// In en, this message translates to:
  /// **'End after a number of doses'**
  String get protocolEditorDoseCountTitle;

  /// No description provided for @protocolEditorDoseCountMemberLabel.
  ///
  /// In en, this message translates to:
  /// **'Count the doses of'**
  String get protocolEditorDoseCountMemberLabel;

  /// No description provided for @protocolEditorDoseCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Number of doses'**
  String get protocolEditorDoseCountLabel;

  /// No description provided for @protocolEditorDoseCountResult.
  ///
  /// In en, this message translates to:
  /// **'Ends {date}'**
  String protocolEditorDoseCountResult(String date);

  /// No description provided for @protocolEditorDoseCountUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable for this Schedule'**
  String get protocolEditorDoseCountUnavailable;

  /// No description provided for @protocolEditorDoseCountRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from {min} to {max}'**
  String protocolEditorDoseCountRange(int min, int max);

  /// No description provided for @protocolEditorDoseCountApply.
  ///
  /// In en, this message translates to:
  /// **'Set end date'**
  String get protocolEditorDoseCountApply;

  /// No description provided for @protocolEditorCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get protocolEditorCancel;

  /// No description provided for @protocolEditorCycleLabel.
  ///
  /// In en, this message translates to:
  /// **'Cycle'**
  String get protocolEditorCycleLabel;

  /// No description provided for @protocolEditorCycleSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Days on, then days off, repeating'**
  String get protocolEditorCycleSubtitle;

  /// No description provided for @protocolEditorCycleOnDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Days on'**
  String get protocolEditorCycleOnDaysLabel;

  /// No description provided for @protocolEditorCycleOffDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Days off'**
  String get protocolEditorCycleOffDaysLabel;

  /// No description provided for @protocolEditorCycleAnchorLabel.
  ///
  /// In en, this message translates to:
  /// **'Cycle counted from'**
  String get protocolEditorCycleAnchorLabel;

  /// No description provided for @protocolEditorAnchorIsStart.
  ///
  /// In en, this message translates to:
  /// **'{date} (the start date)'**
  String protocolEditorAnchorIsStart(String date);

  /// No description provided for @protocolEditorPausesHeading.
  ///
  /// In en, this message translates to:
  /// **'Pauses'**
  String get protocolEditorPausesHeading;

  /// No description provided for @protocolEditorPausesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Pauses'**
  String get protocolEditorPausesEmpty;

  /// No description provided for @protocolEditorAddPause.
  ///
  /// In en, this message translates to:
  /// **'Add a Pause'**
  String get protocolEditorAddPause;

  /// No description provided for @protocolEditorRemovePause.
  ///
  /// In en, this message translates to:
  /// **'Remove Pause'**
  String get protocolEditorRemovePause;

  /// No description provided for @protocolEditorDateRange.
  ///
  /// In en, this message translates to:
  /// **'{from} – {to}'**
  String protocolEditorDateRange(String from, String to);

  /// No description provided for @protocolEditorCompoundsHeading.
  ///
  /// In en, this message translates to:
  /// **'Compounds'**
  String get protocolEditorCompoundsHeading;

  /// No description provided for @protocolEditorScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'{compound} Schedule'**
  String protocolEditorScheduleTitle(String compound);

  /// No description provided for @protocolEditorScheduleCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Current Schedule applies from {date}'**
  String protocolEditorScheduleCurrentVersion(String date);

  /// No description provided for @protocolEditorRuleTimed.
  ///
  /// In en, this message translates to:
  /// **'At set times'**
  String get protocolEditorRuleTimed;

  /// No description provided for @protocolEditorRuleUntimed.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get protocolEditorRuleUntimed;

  /// No description provided for @protocolEditorRuleAsNeeded.
  ///
  /// In en, this message translates to:
  /// **'As needed'**
  String get protocolEditorRuleAsNeeded;

  /// No description provided for @protocolEditorRuleNone.
  ///
  /// In en, this message translates to:
  /// **'No schedule'**
  String get protocolEditorRuleNone;

  /// No description provided for @protocolEditorDaysDaily.
  ///
  /// In en, this message translates to:
  /// **'Every day'**
  String get protocolEditorDaysDaily;

  /// No description provided for @protocolEditorDaysWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get protocolEditorDaysWeekdays;

  /// No description provided for @protocolEditorDaysEveryN.
  ///
  /// In en, this message translates to:
  /// **'Every N days'**
  String get protocolEditorDaysEveryN;

  /// No description provided for @protocolEditorEveryNLabel.
  ///
  /// In en, this message translates to:
  /// **'Every how many days'**
  String get protocolEditorEveryNLabel;

  /// No description provided for @protocolEditorEveryNAnchorLabel.
  ///
  /// In en, this message translates to:
  /// **'Counted from'**
  String get protocolEditorEveryNAnchorLabel;

  /// No description provided for @protocolEditorTimesHeading.
  ///
  /// In en, this message translates to:
  /// **'Times'**
  String get protocolEditorTimesHeading;

  /// No description provided for @protocolEditorAddTime.
  ///
  /// In en, this message translates to:
  /// **'Add a time'**
  String get protocolEditorAddTime;

  /// No description provided for @protocolEditorRemoveTime.
  ///
  /// In en, this message translates to:
  /// **'Remove {time}'**
  String protocolEditorRemoveTime(String time);

  /// No description provided for @protocolEditorUntimedCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Doses a day'**
  String get protocolEditorUntimedCountLabel;

  /// No description provided for @protocolEditorPlannedAmountLabel.
  ///
  /// In en, this message translates to:
  /// **'Planned amount'**
  String get protocolEditorPlannedAmountLabel;

  /// No description provided for @protocolEditorUnitLabel.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get protocolEditorUnitLabel;

  /// No description provided for @protocolEditorRouteLabel.
  ///
  /// In en, this message translates to:
  /// **'Route'**
  String get protocolEditorRouteLabel;

  /// No description provided for @protocolEditorTargetOutcomesHeading.
  ///
  /// In en, this message translates to:
  /// **'Target outcomes (optional)'**
  String get protocolEditorTargetOutcomesHeading;

  /// No description provided for @protocolEditorTargetOutcomesHelp.
  ///
  /// In en, this message translates to:
  /// **'Which Metrics or performance to correlate — seeds the later Effect view; no analysis happens here.'**
  String get protocolEditorTargetOutcomesHelp;

  /// No description provided for @protocolEditorPerformance.
  ///
  /// In en, this message translates to:
  /// **'Performance'**
  String get protocolEditorPerformance;

  /// No description provided for @protocolEditorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get protocolEditorSave;

  /// No description provided for @protocolEditorArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get protocolEditorArchive;

  /// No description provided for @protocolEditorDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get protocolEditorDelete;

  /// No description provided for @protocolArchiveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Archive {name}?'**
  String protocolArchiveConfirmTitle(String name);

  /// No description provided for @protocolArchiveConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Doses you logged stay in your history. From tomorrow it plans nothing, and today\'s doses you haven\'t logged are no longer expected.'**
  String get protocolArchiveConfirmMessage;

  /// No description provided for @protocolDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String protocolDeleteConfirmTitle(String name);

  /// No description provided for @protocolDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been logged for this Protocol, so it is removed completely. You can still recover it from the Activity Log.'**
  String get protocolDeleteConfirmMessage;

  /// No description provided for @protocolOnlyArchivable.
  ///
  /// In en, this message translates to:
  /// **'Something was logged for this Protocol, so it can only be archived.'**
  String get protocolOnlyArchivable;

  /// No description provided for @protocolEditorNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Name is required.'**
  String get protocolEditorNameRequired;

  /// No description provided for @protocolEditorCompoundRequired.
  ///
  /// In en, this message translates to:
  /// **'A Protocol requires at least one Compound.'**
  String get protocolEditorCompoundRequired;

  /// No description provided for @protocolEditorFixIssues.
  ///
  /// In en, this message translates to:
  /// **'Fix the marked fields to save.'**
  String get protocolEditorFixIssues;

  /// No description provided for @protocolEditorSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the Protocol: {error}'**
  String protocolEditorSaveFailed(String error);

  /// No description provided for @protocolEditorDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the Protocol: {error}'**
  String protocolEditorDeleteFailed(String error);

  /// No description provided for @protocolEditorArchiveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not archive the Protocol: {error}'**
  String protocolEditorArchiveFailed(String error);

  /// No description provided for @protocolEditorCompoundFallback.
  ///
  /// In en, this message translates to:
  /// **'Compound'**
  String get protocolEditorCompoundFallback;

  /// No description provided for @protocolPlanIssueTimesFormat.
  ///
  /// In en, this message translates to:
  /// **'Each time must be HH:MM, from 00:00 to 23:59.'**
  String get protocolPlanIssueTimesFormat;

  /// No description provided for @protocolPlanIssueTimesCount.
  ///
  /// In en, this message translates to:
  /// **'Plan 1 to {max} times a day.'**
  String protocolPlanIssueTimesCount(int max);

  /// No description provided for @protocolPlanIssueTimesDistinct.
  ///
  /// In en, this message translates to:
  /// **'The same time is planned twice.'**
  String get protocolPlanIssueTimesDistinct;

  /// No description provided for @protocolPlanIssueUntimedCount.
  ///
  /// In en, this message translates to:
  /// **'Plan 1 to {max} doses a day.'**
  String protocolPlanIssueUntimedCount(int max);

  /// No description provided for @protocolPlanIssueWeekdaysValid.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one weekday.'**
  String get protocolPlanIssueWeekdaysValid;

  /// No description provided for @protocolPlanIssueEveryNRange.
  ///
  /// In en, this message translates to:
  /// **'Every N days takes a number from {min} to {max}.'**
  String protocolPlanIssueEveryNRange(int min, int max);

  /// No description provided for @protocolPlanIssueAnchorDate.
  ///
  /// In en, this message translates to:
  /// **'Choose a real date to count from.'**
  String get protocolPlanIssueAnchorDate;

  /// No description provided for @protocolPlanIssueAmountRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a planned amount, unit and route that a Dose could log.'**
  String get protocolPlanIssueAmountRequired;

  /// No description provided for @protocolPlanIssueAmountAbsent.
  ///
  /// In en, this message translates to:
  /// **'As needed and No schedule carry no amount, unit or route.'**
  String get protocolPlanIssueAmountAbsent;

  /// No description provided for @protocolPlanIssueCycleLengths.
  ///
  /// In en, this message translates to:
  /// **'A cycle is 1 to {max} days on and 1 to {max} days off.'**
  String protocolPlanIssueCycleLengths(int max);

  /// No description provided for @protocolPlanIssueBoundsOrder.
  ///
  /// In en, this message translates to:
  /// **'The end date can\'t be before the start date.'**
  String get protocolPlanIssueBoundsOrder;

  /// No description provided for @protocolPlanIssuePauseCount.
  ///
  /// In en, this message translates to:
  /// **'A Protocol holds at most {max} Pauses.'**
  String protocolPlanIssuePauseCount(int max);

  /// No description provided for @protocolPlanIssuePauseOrder.
  ///
  /// In en, this message translates to:
  /// **'A Pause can\'t end before it starts.'**
  String get protocolPlanIssuePauseOrder;

  /// No description provided for @protocolPlanIssuePauseBounds.
  ///
  /// In en, this message translates to:
  /// **'Each Pause must fall within the Protocol\'s dates.'**
  String get protocolPlanIssuePauseBounds;

  /// No description provided for @protocolPlanIssuePauseOverlap.
  ///
  /// In en, this message translates to:
  /// **'Two Pauses can\'t overlap.'**
  String get protocolPlanIssuePauseOverlap;

  /// No description provided for @protocolPlanIssueTimesMany.
  ///
  /// In en, this message translates to:
  /// **'More than {count} times a day is unusual. Check the times before saving.'**
  String protocolPlanIssueTimesMany(int count);

  /// No description provided for @effectPlanBreaksCountedAsDuring.
  ///
  /// In en, this message translates to:
  /// **'Off-cycle and paused days are counted as during.'**
  String get effectPlanBreaksCountedAsDuring;

  /// No description provided for @plannedListRowLogged.
  ///
  /// In en, this message translates to:
  /// **'Logged'**
  String get plannedListRowLogged;

  /// No description provided for @plannedListRowPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get plannedListRowPending;

  /// No description provided for @plannedListRowNotLogged.
  ///
  /// In en, this message translates to:
  /// **'Not logged'**
  String get plannedListRowNotLogged;

  /// No description provided for @plannedListRowSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get plannedListRowSkipped;

  /// No description provided for @plannedListAnyTime.
  ///
  /// In en, this message translates to:
  /// **'Any time'**
  String get plannedListAnyTime;

  /// No description provided for @plannedListLogAll.
  ///
  /// In en, this message translates to:
  /// **'Log all planned'**
  String get plannedListLogAll;

  /// No description provided for @logDoseDateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get logDoseDateLabel;

  /// No description provided for @logDoseSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get logDoseSkip;

  /// No description provided for @logDoseUnskip.
  ///
  /// In en, this message translates to:
  /// **'Undo skip'**
  String get logDoseUnskip;

  /// No description provided for @dayStatusNotPlanned.
  ///
  /// In en, this message translates to:
  /// **'Not planned'**
  String get dayStatusNotPlanned;

  /// No description provided for @dayStatusPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get dayStatusPaused;

  /// No description provided for @dayStatusOffCycle.
  ///
  /// In en, this message translates to:
  /// **'Off cycle'**
  String get dayStatusOffCycle;

  /// No description provided for @dayStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get dayStatusPending;

  /// No description provided for @dayStatusLogged.
  ///
  /// In en, this message translates to:
  /// **'Logged'**
  String get dayStatusLogged;

  /// No description provided for @dayStatusPartlyLogged.
  ///
  /// In en, this message translates to:
  /// **'Partly logged'**
  String get dayStatusPartlyLogged;

  /// No description provided for @dayStatusNotLogged.
  ///
  /// In en, this message translates to:
  /// **'Not logged'**
  String get dayStatusNotLogged;

  /// No description provided for @dayStatusSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get dayStatusSkipped;

  /// No description provided for @notPlannedReasonNotScheduledToday.
  ///
  /// In en, this message translates to:
  /// **'Not scheduled that day'**
  String get notPlannedReasonNotScheduledToday;

  /// No description provided for @notPlannedReasonAsNeeded.
  ///
  /// In en, this message translates to:
  /// **'As needed'**
  String get notPlannedReasonAsNeeded;

  /// No description provided for @notPlannedReasonNoSchedule.
  ///
  /// In en, this message translates to:
  /// **'No schedule'**
  String get notPlannedReasonNoSchedule;

  /// No description provided for @notPlannedReasonRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed'**
  String get notPlannedReasonRemoved;

  /// No description provided for @notPlannedReasonOutside.
  ///
  /// In en, this message translates to:
  /// **'Outside the Protocol\'s dates'**
  String get notPlannedReasonOutside;

  /// No description provided for @consistencyButton.
  ///
  /// In en, this message translates to:
  /// **'Consistency'**
  String get consistencyButton;

  /// No description provided for @consistencyScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Consistency · {name}'**
  String consistencyScreenTitle(String name);

  /// No description provided for @consistencyRangeDays.
  ///
  /// In en, this message translates to:
  /// **'{count} days'**
  String consistencyRangeDays(int count);

  /// No description provided for @consistencyRangeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get consistencyRangeCustom;

  /// No description provided for @consistencyPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get consistencyPlanned;

  /// No description provided for @consistencyExtra.
  ///
  /// In en, this message translates to:
  /// **'Extra'**
  String get consistencyExtra;

  /// No description provided for @consistencyExtraCount.
  ///
  /// In en, this message translates to:
  /// **'{count} extra'**
  String consistencyExtraCount(int count);

  /// No description provided for @consistencySkippedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} skipped}}'**
  String consistencySkippedCount(int count);

  /// No description provided for @consistencyNotInProtocol.
  ///
  /// In en, this message translates to:
  /// **'Not in a Protocol, so its days have no Day Status. Its Doses are listed by date.'**
  String get consistencyNotInProtocol;

  /// No description provided for @consistencyNoDoses.
  ///
  /// In en, this message translates to:
  /// **'No Doses logged in this range.'**
  String get consistencyNoDoses;

  /// No description provided for @consistencyLoadError.
  ///
  /// In en, this message translates to:
  /// **'Could not load this range.'**
  String get consistencyLoadError;

  /// No description provided for @consistencyChartEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned or logged in this range.'**
  String get consistencyChartEmpty;

  /// No description provided for @consistencyChartLoggedLegend.
  ///
  /// In en, this message translates to:
  /// **'Logged Dose'**
  String get consistencyChartLoggedLegend;

  /// No description provided for @consistencyChartExtraLegend.
  ///
  /// In en, this message translates to:
  /// **'Extra Dose'**
  String get consistencyChartExtraLegend;

  /// No description provided for @consistencyChartPlannedLegend.
  ///
  /// In en, this message translates to:
  /// **'Planned time'**
  String get consistencyChartPlannedLegend;

  /// No description provided for @consistencyChartSemantics.
  ///
  /// In en, this message translates to:
  /// **'Dose times against planned times, {from} – {to}'**
  String consistencyChartSemantics(String from, String to);

  /// No description provided for @protocolReminderTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocols'**
  String get protocolReminderTitle;

  /// No description provided for @protocolReminderBody.
  ///
  /// In en, this message translates to:
  /// **'Planned for {time}'**
  String protocolReminderBody(String time);

  /// No description provided for @protocolReminderChannelName.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get protocolReminderChannelName;

  /// No description provided for @protocolRemindersSwitchLabel.
  ///
  /// In en, this message translates to:
  /// **'Reminders'**
  String get protocolRemindersSwitchLabel;

  /// No description provided for @protocolRemindersSwitchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A notification at each planned time'**
  String get protocolRemindersSwitchSubtitle;

  /// No description provided for @protocolRemindersPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off for Perennia'**
  String get protocolRemindersPermissionDenied;

  /// No description provided for @protocolRemindersOpenSettings.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get protocolRemindersOpenSettings;

  /// No description provided for @protocolRemindersScheduledThrough.
  ///
  /// In en, this message translates to:
  /// **'Reminders scheduled through {date}'**
  String protocolRemindersScheduledThrough(String date);

  /// No description provided for @protocolRemindersBanner.
  ///
  /// In en, this message translates to:
  /// **'Reminders are off on this device'**
  String get protocolRemindersBanner;

  /// No description provided for @protocolRemindersAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get protocolRemindersAllow;

  /// No description provided for @protocolRemindersSettingsTile.
  ///
  /// In en, this message translates to:
  /// **'Protocol reminders'**
  String get protocolRemindersSettingsTile;

  /// No description provided for @protocolRemindersSettingsTileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reminders on this device and notification permission'**
  String get protocolRemindersSettingsTileSubtitle;

  /// No description provided for @protocolRemindersSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocol reminders'**
  String get protocolRemindersSettingsTitle;

  /// No description provided for @protocolRemindersDeviceSwitch.
  ///
  /// In en, this message translates to:
  /// **'Reminders on this device'**
  String get protocolRemindersDeviceSwitch;

  /// No description provided for @protocolRemindersDeviceSwitchSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applies to this device only'**
  String get protocolRemindersDeviceSwitchSubtitle;

  /// No description provided for @protocolRemindersPermissionLabel.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get protocolRemindersPermissionLabel;

  /// No description provided for @protocolRemindersPermissionGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get protocolRemindersPermissionGranted;

  /// No description provided for @protocolRemindersPermissionNotDetermined.
  ///
  /// In en, this message translates to:
  /// **'Not asked yet'**
  String get protocolRemindersPermissionNotDetermined;

  /// No description provided for @protocolRemindersPermissionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Not available on this device'**
  String get protocolRemindersPermissionUnsupported;

  /// No description provided for @progressPeriodWeeks4.
  ///
  /// In en, this message translates to:
  /// **'4 wk'**
  String get progressPeriodWeeks4;

  /// No description provided for @progressPeriodWeeks12.
  ///
  /// In en, this message translates to:
  /// **'12 wk'**
  String get progressPeriodWeeks12;

  /// No description provided for @progressPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'1 yr'**
  String get progressPeriodYear;

  /// No description provided for @progressRoutinesAction.
  ///
  /// In en, this message translates to:
  /// **'Routines'**
  String get progressRoutinesAction;

  /// No description provided for @progressCardUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Unavailable right now'**
  String get progressCardUnavailable;

  /// No description provided for @progressFocusesAction.
  ///
  /// In en, this message translates to:
  /// **'Focuses'**
  String get progressFocusesAction;

  /// No description provided for @progressThisWeekTitle.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get progressThisWeekTitle;

  /// No description provided for @progressThisWeekEmpty.
  ///
  /// In en, this message translates to:
  /// **'Plan your week with a Routine'**
  String get progressThisWeekEmpty;

  /// No description provided for @progressThisWeekNothingLogged.
  ///
  /// In en, this message translates to:
  /// **'Nothing logged yet this week'**
  String get progressThisWeekNothingLogged;

  /// No description provided for @progressThisWeekComparing.
  ///
  /// In en, this message translates to:
  /// **'Comparing {names}'**
  String progressThisWeekComparing(String names);

  /// No description provided for @progressThisWeekComparingWeeklyOnly.
  ///
  /// In en, this message translates to:
  /// **'Comparing {names}. Weekly Routines only.'**
  String progressThisWeekComparingWeeklyOnly(String names);

  /// No description provided for @progressThisWeekWeeklyOnly.
  ///
  /// In en, this message translates to:
  /// **'Weekly Routines only.'**
  String get progressThisWeekWeeklyOnly;

  /// No description provided for @progressThisWeekSemantics.
  ///
  /// In en, this message translates to:
  /// **'This week: {days}.'**
  String progressThisWeekSemantics(String days);

  /// No description provided for @progressThisWeekDaySemantics.
  ///
  /// In en, this message translates to:
  /// **'{weekday} {status}'**
  String progressThisWeekDaySemantics(String weekday, String status);

  /// No description provided for @progressStatusDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get progressStatusDone;

  /// No description provided for @progressStatusPartlyDone.
  ///
  /// In en, this message translates to:
  /// **'Partly done'**
  String get progressStatusPartlyDone;

  /// No description provided for @progressStatusDoneDifferently.
  ///
  /// In en, this message translates to:
  /// **'Done differently'**
  String get progressStatusDoneDifferently;

  /// No description provided for @progressStatusNotDone.
  ///
  /// In en, this message translates to:
  /// **'Not done'**
  String get progressStatusNotDone;

  /// No description provided for @progressStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get progressStatusPending;

  /// No description provided for @progressStatusPlanned.
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get progressStatusPlanned;

  /// No description provided for @progressStatusTrained.
  ///
  /// In en, this message translates to:
  /// **'Trained'**
  String get progressStatusTrained;

  /// No description provided for @progressStatusRest.
  ///
  /// In en, this message translates to:
  /// **'Rest'**
  String get progressStatusRest;

  /// No description provided for @progressStatusNoPlan.
  ///
  /// In en, this message translates to:
  /// **'No plan'**
  String get progressStatusNoPlan;

  /// A Training Day Status as read inside a sentence, keyed by its wire value.
  ///
  /// In en, this message translates to:
  /// **'{status, select, done{done} partly_done{partly done} done_differently{done differently} not_done{not done} pending{pending} planned{planned} trained{trained} rest{rest} no_plan{no plan} other{}}'**
  String progressStatusSpoken(String status);

  /// No description provided for @progressCountDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} done}}'**
  String progressCountDone(int count);

  /// No description provided for @progressCountPartlyDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} partly done}}'**
  String progressCountPartlyDone(int count);

  /// No description provided for @progressCountDoneDifferently.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} done differently}}'**
  String progressCountDoneDifferently(int count);

  /// No description provided for @progressCountNotDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} not done}}'**
  String progressCountNotDone(int count);

  /// No description provided for @progressCountTrained.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} trained}}'**
  String progressCountTrained(int count);

  /// No description provided for @progressTrainedDaysTitle.
  ///
  /// In en, this message translates to:
  /// **'Trained days'**
  String get progressTrainedDaysTitle;

  /// No description provided for @progressTrainedDaysCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 trained day} other{{count} trained days}}'**
  String progressTrainedDaysCount(int count);

  /// No description provided for @progressTrainedDaysSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 trained day in the last {weeks} weeks.} other{{count} trained days in the last {weeks} weeks.}}'**
  String progressTrainedDaysSemantics(int count, int weeks);

  /// No description provided for @progressTrainedDaysEmpty.
  ///
  /// In en, this message translates to:
  /// **'Logged workouts show here'**
  String get progressTrainedDaysEmpty;

  /// No description provided for @progressFocusTimeTitle.
  ///
  /// In en, this message translates to:
  /// **'Time by Focus'**
  String get progressFocusTimeTitle;

  /// No description provided for @progressFocusTimeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Finished workouts show here'**
  String get progressFocusTimeEmpty;

  /// No description provided for @progressFocusTimeNoFocus.
  ///
  /// In en, this message translates to:
  /// **'No Focus'**
  String get progressFocusTimeNoFocus;

  /// A Focus that has not reached this device yet.
  ///
  /// In en, this message translates to:
  /// **'Focus'**
  String get progressFocusTimeUnknownFocus;

  /// No description provided for @progressFocusTimeAxisHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h'**
  String progressFocusTimeAxisHours(int hours);

  /// No description provided for @progressFocusTimeEntry.
  ///
  /// In en, this message translates to:
  /// **'{name} {duration}'**
  String progressFocusTimeEntry(String name, String duration);

  /// No description provided for @progressFocusTimeSemantics.
  ///
  /// In en, this message translates to:
  /// **'Time by Focus, this week: {entries}'**
  String progressFocusTimeSemantics(String entries);

  /// No description provided for @progressHoursSpoken.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour} other{{count} hours}}'**
  String progressHoursSpoken(int count);

  /// No description provided for @progressMinutesSpoken.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute} other{{count} minutes}}'**
  String progressMinutesSpoken(int count);

  /// No description provided for @progressHoursMinutesSpoken.
  ///
  /// In en, this message translates to:
  /// **'{hours} {minutes}'**
  String progressHoursMinutesSpoken(String hours, String minutes);

  /// No description provided for @progressProtocolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Protocols'**
  String get progressProtocolsTitle;

  /// No description provided for @progressProtocolsUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get progressProtocolsUnlock;

  /// No description provided for @progressProtocolsAll.
  ///
  /// In en, this message translates to:
  /// **'All protocols'**
  String get progressProtocolsAll;

  /// No description provided for @progressProtocolsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No protocol days in this period'**
  String get progressProtocolsEmpty;

  /// No description provided for @progressCountLogged.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} logged}}'**
  String progressCountLogged(int count);

  /// No description provided for @progressCountPartlyLogged.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} partly logged}}'**
  String progressCountPartlyLogged(int count);

  /// No description provided for @progressCountNotLogged.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} not logged}}'**
  String progressCountNotLogged(int count);

  /// No description provided for @progressCountPaused.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} paused}}'**
  String progressCountPaused(int count);

  /// No description provided for @progressCountSkipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} skipped}}'**
  String progressCountSkipped(int count);

  /// No description provided for @progressKeyExercisesTitle.
  ///
  /// In en, this message translates to:
  /// **'Key exercises'**
  String get progressKeyExercisesTitle;

  /// No description provided for @progressKeyExercisesEmpty.
  ///
  /// In en, this message translates to:
  /// **'Mark exercises as favorites to chart them here'**
  String get progressKeyExercisesEmpty;

  /// No description provided for @progressKeyExercisesNoCharted.
  ///
  /// In en, this message translates to:
  /// **'Your favorites have no charted records'**
  String get progressKeyExercisesNoCharted;

  /// No description provided for @progressKeyExercisesNoSessions.
  ///
  /// In en, this message translates to:
  /// **'No sessions this period'**
  String get progressKeyExercisesNoSessions;

  /// The estimated one-rep max measure's label.
  ///
  /// In en, this message translates to:
  /// **'e1RM'**
  String get progressMeasureEstimatedOneRepMax;

  /// No description provided for @progressMeasureMaxLoad.
  ///
  /// In en, this message translates to:
  /// **'heaviest'**
  String get progressMeasureMaxLoad;

  /// No description provided for @progressMeasureMaxReps.
  ///
  /// In en, this message translates to:
  /// **'most reps'**
  String get progressMeasureMaxReps;

  /// No description provided for @progressMeasureMaxDuration.
  ///
  /// In en, this message translates to:
  /// **'longest'**
  String get progressMeasureMaxDuration;

  /// No description provided for @progressMeasureMinDuration.
  ///
  /// In en, this message translates to:
  /// **'shortest'**
  String get progressMeasureMinDuration;

  /// No description provided for @progressMeasureMaxDistance.
  ///
  /// In en, this message translates to:
  /// **'farthest'**
  String get progressMeasureMaxDistance;

  /// No description provided for @progressMeasureFastestPace.
  ///
  /// In en, this message translates to:
  /// **'fastest pace'**
  String get progressMeasureFastestPace;

  /// No description provided for @progressBest.
  ///
  /// In en, this message translates to:
  /// **'Best {value}'**
  String progressBest(String value);

  /// A higher-is-better measure beat the best before the period by {difference}.
  ///
  /// In en, this message translates to:
  /// **'↑ {difference} on before'**
  String progressComparisonHigher(String difference);

  /// No description provided for @progressComparisonFaster.
  ///
  /// In en, this message translates to:
  /// **'{difference} faster than before'**
  String progressComparisonFaster(String difference);

  /// No description provided for @progressComparisonShorter.
  ///
  /// In en, this message translates to:
  /// **'{difference} shorter than before'**
  String progressComparisonShorter(String difference);

  /// No description provided for @progressComparisonSame.
  ///
  /// In en, this message translates to:
  /// **'Same as before'**
  String get progressComparisonSame;

  /// No description provided for @progressComparisonBestBefore.
  ///
  /// In en, this message translates to:
  /// **'Best before {value}'**
  String progressComparisonBestBefore(String value);

  /// The exercise has no point before the period.
  ///
  /// In en, this message translates to:
  /// **'First sessions'**
  String get progressComparisonFirst;

  /// No description provided for @progressNewBestOn.
  ///
  /// In en, this message translates to:
  /// **'New best on {date}'**
  String progressNewBestOn(String date);

  /// No description provided for @progressNewBestsTitle.
  ///
  /// In en, this message translates to:
  /// **'New bests'**
  String get progressNewBestsTitle;

  /// No description provided for @progressNewBestsTitleCount.
  ///
  /// In en, this message translates to:
  /// **'New bests · {count}'**
  String progressNewBestsTitleCount(int count);

  /// No description provided for @progressNewBestsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No new bests in this period'**
  String get progressNewBestsEmpty;

  /// No description provided for @progressNewBestRow.
  ///
  /// In en, this message translates to:
  /// **'{exercise} · {value}'**
  String progressNewBestRow(String exercise, String value);

  /// An estimated one-rep max New Best's value.
  ///
  /// In en, this message translates to:
  /// **'e1RM {value}'**
  String progressNewBestEstimated(String value);

  /// No description provided for @progressValueKilograms.
  ///
  /// In en, this message translates to:
  /// **'{value} kg'**
  String progressValueKilograms(String value);

  /// No description provided for @progressValuePounds.
  ///
  /// In en, this message translates to:
  /// **'{value} lb'**
  String progressValuePounds(String value);

  /// No description provided for @progressValueReps.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 rep} other{{count} reps}}'**
  String progressValueReps(int count);

  /// No description provided for @progressValueKilometers.
  ///
  /// In en, this message translates to:
  /// **'{value} km'**
  String progressValueKilometers(String value);

  /// No description provided for @progressValueMiles.
  ///
  /// In en, this message translates to:
  /// **'{value} mi'**
  String progressValueMiles(String value);

  /// No description provided for @progressValuePacePerKilometer.
  ///
  /// In en, this message translates to:
  /// **'{pace} /km'**
  String progressValuePacePerKilometer(String pace);

  /// No description provided for @progressValuePacePerMile.
  ///
  /// In en, this message translates to:
  /// **'{pace} /mi'**
  String progressValuePacePerMile(String pace);

  /// No description provided for @progressValueSeconds.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String progressValueSeconds(int seconds);

  /// No description provided for @progressBodyTitle.
  ///
  /// In en, this message translates to:
  /// **'Body'**
  String get progressBodyTitle;

  /// No description provided for @progressBodyTrackerAction.
  ///
  /// In en, this message translates to:
  /// **'Body Tracker'**
  String get progressBodyTrackerAction;

  /// No description provided for @progressBodyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Log a measurement to see its trend'**
  String get progressBodyEmpty;

  /// Under the Body card's title: how the Trend shown beside each measurement is smoothed.
  ///
  /// In en, this message translates to:
  /// **'Smoothed over about 10 days'**
  String get progressBodyTrendHint;

  /// The Trend rose over the period by {change}, a value with its unit.
  ///
  /// In en, this message translates to:
  /// **'↑ {change}'**
  String progressBodyChangeUp(String change);

  /// The Trend fell over the period by {change}, a value with its unit.
  ///
  /// In en, this message translates to:
  /// **'↓ {change}'**
  String progressBodyChangeDown(String change);

  /// The Trend's change over the period rounds to 0.0.
  ///
  /// In en, this message translates to:
  /// **'No change'**
  String get progressBodyNoChange;

  /// No description provided for @progressBodyChartSemantics.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{name}: 1 reading and its trend in this period} other{{name}: {count} readings and their trend in this period}}'**
  String progressBodyChartSemantics(int count, String name);

  /// The Log sheet item that opens the Meal screen for the selected day.
  ///
  /// In en, this message translates to:
  /// **'Meal'**
  String get homeLogMeal;

  /// The Nutrition Day button that opens the Meal screen for that day.
  ///
  /// In en, this message translates to:
  /// **'Log meal'**
  String get nutritionLogMeal;

  /// Screen reader label of a Meal card on the Nutrition Day; tapping the card opens the Meal screen. The type may carry the 'add foods' hint.
  ///
  /// In en, this message translates to:
  /// **'{time}, {type}. Open meal'**
  String nutritionMealCardSemantics(String time, String type);

  /// The Meal screen's app bar title.
  ///
  /// In en, this message translates to:
  /// **'Meal'**
  String get mealScreenTitle;

  /// The Meal screen header's time while a new Meal on today has no chosen time: it is logged at the time of the first write.
  ///
  /// In en, this message translates to:
  /// **'now'**
  String get mealHeaderNow;

  /// The Meal screen header on a new Meal on a past day before a time is chosen.
  ///
  /// In en, this message translates to:
  /// **'Choose time'**
  String get mealHeaderChooseTime;

  /// Appended to a saved Meal's header and card when the Meal has no Food Entries.
  ///
  /// In en, this message translates to:
  /// **'add foods'**
  String get mealHeaderAddFoods;

  /// Shown in place of a Meal's clock time when only its date is known (an imported date-only Meal).
  ///
  /// In en, this message translates to:
  /// **'time not recorded'**
  String get mealTimeNotRecorded;

  /// The Meal screen header: the Meal's time (or 'now') and its Meal Type.
  ///
  /// In en, this message translates to:
  /// **'{time} · {type}'**
  String mealHeaderLabel(String time, String type);

  /// Screen reader label of the Meal screen header button.
  ///
  /// In en, this message translates to:
  /// **'{time}, {type}. Change time or meal type'**
  String mealHeaderSemantics(String time, String type);

  /// Time-shift button: sets the Meal's time to 15 minutes before now.
  ///
  /// In en, this message translates to:
  /// **'−15 min'**
  String get mealTimeShift15;

  /// Time-shift button: sets the Meal's time to 30 minutes before now.
  ///
  /// In en, this message translates to:
  /// **'−30 min'**
  String get mealTimeShift30;

  /// Time-shift button: sets the Meal's time to 1 hour before now.
  ///
  /// In en, this message translates to:
  /// **'−1 h'**
  String get mealTimeShift60;

  /// Screen reader label of the −15 min time-shift button.
  ///
  /// In en, this message translates to:
  /// **'15 minutes ago'**
  String get mealTimeShift15Semantics;

  /// Screen reader label of the −30 min time-shift button.
  ///
  /// In en, this message translates to:
  /// **'30 minutes ago'**
  String get mealTimeShift30Semantics;

  /// Screen reader label of the −1 h time-shift button.
  ///
  /// In en, this message translates to:
  /// **'1 hour ago'**
  String get mealTimeShift60Semantics;

  /// The Meal time sheet's date row label.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get mealTimeSheetDate;

  /// The Meal time sheet's time row label.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get mealTimeSheetTime;

  /// The Meal time sheet's Meal Type list heading.
  ///
  /// In en, this message translates to:
  /// **'Meal type'**
  String get mealTimeSheetType;

  /// Saves a new Meal with its time and Meal Type and no Food Entries.
  ///
  /// In en, this message translates to:
  /// **'Add foods later'**
  String get mealAddFoodsLater;

  /// Heading of the Meal screen's list of meals the user repeats.
  ///
  /// In en, this message translates to:
  /// **'Your meals'**
  String get mealYourMeals;

  /// Recent-Meal shortcut on a new Meal screen: opens the Meal logged in the last 30 minutes.
  ///
  /// In en, this message translates to:
  /// **'Add to {time} · {type}'**
  String mealAddToRecent(String time, String type);

  /// Undo bar message after a Your meals row logs the Meal again.
  ///
  /// In en, this message translates to:
  /// **'Meal logged'**
  String get mealLogged;

  /// The Undo bar action on the Meal screen.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get mealUndo;

  /// Undo bar message after a Food Entry is removed from a Meal.
  ///
  /// In en, this message translates to:
  /// **'Food removed'**
  String get mealFoodRemoved;

  /// Undo bar message after a Food Entry's Portion is changed.
  ///
  /// In en, this message translates to:
  /// **'Portion updated'**
  String get mealPortionUpdated;

  /// Overflow menu item that archives the Meal and its Food Entries.
  ///
  /// In en, this message translates to:
  /// **'Delete meal'**
  String get mealDelete;

  /// Title of the Delete meal confirmation.
  ///
  /// In en, this message translates to:
  /// **'Delete this meal?'**
  String get mealDeleteConfirmTitle;

  /// Body of the Delete meal confirmation.
  ///
  /// In en, this message translates to:
  /// **'The meal and its foods are removed from the day.'**
  String get mealDeleteConfirmBody;

  /// Confirms Delete meal.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get mealDeleteConfirmAction;

  /// Title of the confirmation shown when a chosen Meal time is more than 5 minutes ahead of now.
  ///
  /// In en, this message translates to:
  /// **'Time is in the future'**
  String get mealFutureTimeTitle;

  /// Body of the future-time confirmation, naming the chosen time.
  ///
  /// In en, this message translates to:
  /// **'Save {time} anyway?'**
  String mealFutureTimeBody(String time);

  /// Confirms a Meal time in the future.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get mealFutureTimeConfirm;

  /// Tooltip and screen reader label of a Food Entry's remove button on the Meal screen.
  ///
  /// In en, this message translates to:
  /// **'Remove {food}'**
  String mealRemoveEntry(String food);

  /// No description provided for @compoundListViewByDay.
  ///
  /// In en, this message translates to:
  /// **'View by day'**
  String get compoundListViewByDay;

  /// No description provided for @compoundListSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search compounds'**
  String get compoundListSearchHint;

  /// No description provided for @compoundListEmpty.
  ///
  /// In en, this message translates to:
  /// **'No compounds yet.'**
  String get compoundListEmpty;

  /// No description provided for @compoundListNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No compounds match your search.'**
  String get compoundListNoMatches;

  /// No description provided for @compoundListFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get compoundListFavorites;

  /// No description provided for @compoundListRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get compoundListRecent;

  /// No description provided for @compoundListAll.
  ///
  /// In en, this message translates to:
  /// **'All compounds'**
  String get compoundListAll;

  /// No description provided for @compoundListAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a compound'**
  String get compoundListAdd;

  /// No description provided for @compoundListRemoveFavorite.
  ///
  /// In en, this message translates to:
  /// **'Remove favorite'**
  String get compoundListRemoveFavorite;

  /// No description provided for @compoundListAddFavorite.
  ///
  /// In en, this message translates to:
  /// **'Add favorite'**
  String get compoundListAddFavorite;

  /// Accessibility action on a Compound row that opens the Compound editor, the same as a long-press.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get compoundListEditAction;

  /// No description provided for @compoundEditorNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New compound'**
  String get compoundEditorNewTitle;

  /// No description provided for @compoundEditorEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit compound'**
  String get compoundEditorEditTitle;

  /// No description provided for @compoundEditorName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get compoundEditorName;

  /// No description provided for @compoundEditorStrength.
  ///
  /// In en, this message translates to:
  /// **'Strength (optional, e.g. 5 mg/capsule)'**
  String get compoundEditorStrength;

  /// No description provided for @compoundEditorDefaultUnit.
  ///
  /// In en, this message translates to:
  /// **'Default unit'**
  String get compoundEditorDefaultUnit;

  /// No description provided for @compoundEditorDefaultRoute.
  ///
  /// In en, this message translates to:
  /// **'Default route'**
  String get compoundEditorDefaultRoute;

  /// No description provided for @compoundEditorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get compoundEditorSave;

  /// No description provided for @compoundEditorArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get compoundEditorArchive;

  /// Inline error on the Compound editor's name field when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get compoundEditorNameRequired;

  /// Inline error on the Compound editor's strength field when it doesn't parse.
  ///
  /// In en, this message translates to:
  /// **'Use the form 5 mg/capsule'**
  String get compoundEditorStrengthInvalid;

  /// Title of the confirmation before archiving a Compound.
  ///
  /// In en, this message translates to:
  /// **'Archive {name}?'**
  String compoundArchiveTitle(String name);

  /// Body of the archive confirmation for a Compound that one or more active Protocols hold.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{name} is in 1 active Protocol. Archiving hides it from the list and the picker; the Protocol keeps it.} other{{name} is in {count} active Protocols. Archiving hides it from the list and the picker; the Protocols keep it.}}'**
  String compoundArchiveInProtocols(int count, String name);

  /// Body of the archive confirmation for a Compound no active Protocol holds.
  ///
  /// In en, this message translates to:
  /// **'Archiving hides {name} from the list and the picker. Its logged Doses stay.'**
  String compoundArchiveUnused(String name);

  /// Confirms archiving a Compound.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get compoundArchiveConfirm;

  /// Tooltip of the Compound list's app bar overflow menu.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get compoundListMenuTooltip;

  /// Label above the Compound editor's Purpose chips.
  ///
  /// In en, this message translates to:
  /// **'Purposes'**
  String get compoundEditorPurposes;

  /// Screen reader label of the row of Purpose filter chips on the Compound list and in the Compound picker.
  ///
  /// In en, this message translates to:
  /// **'Filter by purpose'**
  String get purposeFilterLabel;

  /// The filter chip that clears the Purpose filter.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get purposeFilterAll;

  /// Shown when no Compound carries the selected Purpose. It never names the Purpose.
  ///
  /// In en, this message translates to:
  /// **'No compounds with this purpose.'**
  String get purposeFilterEmpty;

  /// Title of the screen that manages Purposes, and the Compound list's menu item that opens it.
  ///
  /// In en, this message translates to:
  /// **'Purposes'**
  String get purposeManagerTitle;

  /// No description provided for @purposeManagerAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a Purpose'**
  String get purposeManagerAdd;

  /// Tooltip of the menu on a row of the Purpose manager. It never names the Purpose.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get purposeManagerRowMenuTooltip;

  /// No description provided for @purposeManagerNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get purposeManagerNameLabel;

  /// No description provided for @purposeManagerRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get purposeManagerRename;

  /// No description provided for @purposeManagerArchive.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get purposeManagerArchive;

  /// No description provided for @purposeManagerSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get purposeManagerSave;

  /// No description provided for @purposeManagerReorderHint.
  ///
  /// In en, this message translates to:
  /// **'Press and hold to reorder.'**
  String get purposeManagerReorderHint;

  /// Body of the dialog confirming a Purpose's archive. Its title is the Purpose's name alone: a Purpose's name is never combined with a verb in one string.
  ///
  /// In en, this message translates to:
  /// **'Archive this purpose? Compounds keep the tag; it stops showing.'**
  String get purposeManagerArchiveBody;

  /// No description provided for @purposeManagerNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name.'**
  String get purposeManagerNameRequired;

  /// No description provided for @purposeManagerDuplicateName.
  ///
  /// In en, this message translates to:
  /// **'A purpose with that name already exists.'**
  String get purposeManagerDuplicateName;

  /// No description provided for @purposeManagerSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the purpose. Try again.'**
  String get purposeManagerSaveFailed;

  /// No description provided for @purposeManagerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No purposes. Add one to filter compounds by it.'**
  String get purposeManagerEmpty;

  /// Title of the sheet that picks a Protocol's Compounds.
  ///
  /// In en, this message translates to:
  /// **'Add Compounds'**
  String get compoundPickerTitle;

  /// Closes the Compound picker with its selection, when none of the listed Compounds is selected.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get compoundPickerDone;

  /// Closes the Compound picker with its selection, with the number of listed Compounds selected.
  ///
  /// In en, this message translates to:
  /// **'Done · {count}'**
  String compoundPickerDoneCount(int count);

  /// Row pinned above the Compound picker's list while the search is empty: opens the Compound editor to create one.
  ///
  /// In en, this message translates to:
  /// **'New compound'**
  String get compoundPickerNew;

  /// Row pinned above the Compound picker's list: creates a Compound with the name the user searched for.
  ///
  /// In en, this message translates to:
  /// **'Create \"{name}\"'**
  String compoundPickerCreate(String name);

  /// Button under a Protocol's member rows that opens the Compound picker.
  ///
  /// In en, this message translates to:
  /// **'Add Compounds'**
  String get protocolEditorAddCompounds;

  /// Marks a Protocol member row whose Compound is archived.
  ///
  /// In en, this message translates to:
  /// **'Archived'**
  String get protocolEditorMemberArchived;

  /// Tooltip of a Protocol member row's remove button.
  ///
  /// In en, this message translates to:
  /// **'Remove {compound}'**
  String protocolEditorRemoveMember(String compound);

  /// Under a Protocol member row after a save attempt, when that member's Schedule has issues.
  ///
  /// In en, this message translates to:
  /// **'Fix this Schedule'**
  String get protocolEditorFixSchedule;

  /// In a Protocol member row's Schedule summary, where the planned amount goes when it is empty.
  ///
  /// In en, this message translates to:
  /// **'Add an amount'**
  String get protocolScheduleSummaryAddAmount;

  /// In a Schedule summary: the days of a Schedule planned every N days.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every day} other{Every {count} days}}'**
  String protocolScheduleSummaryEveryNDays(int count);

  /// In a Schedule summary: how many untimed doses an Any time Schedule plans each day.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 a day} other{{count} a day}}'**
  String protocolScheduleSummaryPerDay(int count);

  /// In a Schedule summary: a planned amount in tablets, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} tablet} other{{amount} tablets}}'**
  String protocolScheduleSummaryTablets(num count, String amount);

  /// In a Schedule summary: a planned amount in capsules, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} capsule} other{{amount} capsules}}'**
  String protocolScheduleSummaryCapsules(num count, String amount);

  /// In a Schedule summary: a planned amount in drops, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} drop} other{{amount} drops}}'**
  String protocolScheduleSummaryDrops(num count, String amount);

  /// In a Schedule summary: a planned amount in sprays, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} spray} other{{amount} sprays}}'**
  String protocolScheduleSummarySprays(num count, String amount);

  /// In a Schedule summary: a planned amount in puffs, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} puff} other{{amount} puffs}}'**
  String protocolScheduleSummaryPuffs(num count, String amount);

  /// In a Schedule summary: a planned amount in patches, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} patch} other{{amount} patches}}'**
  String protocolScheduleSummaryPatches(num count, String amount);

  /// In a Schedule summary: a planned amount in units, as the user entered it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{amount} unit} other{{amount} units}}'**
  String protocolScheduleSummaryUnits(num count, String amount);

  /// Heading of the Protocol editor's section for its start, end, cycle and Pauses.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get protocolEditorWhenHeading;

  /// In the When section's summary: the Protocol's start date.
  ///
  /// In en, this message translates to:
  /// **'Starts {date}'**
  String protocolEditorPeriodStarts(String date);

  /// In the When section's summary: the Protocol has no end date.
  ///
  /// In en, this message translates to:
  /// **'Ongoing'**
  String get protocolEditorPeriodOngoing;

  /// In the When section's summary, after the start date: the Protocol's end date.
  ///
  /// In en, this message translates to:
  /// **'until {date}'**
  String protocolEditorPeriodUntil(String date);

  /// The When section's summary for a Protocol whose end date has passed.
  ///
  /// In en, this message translates to:
  /// **'Ended {date}'**
  String protocolEditorPeriodEnded(String date);

  /// In the When section's summary: the Protocol's cycle, in days.
  ///
  /// In en, this message translates to:
  /// **'{onDays} on, {offDays} off'**
  String protocolEditorPeriodCycle(int onDays, int offDays);

  /// In the When section's summary: how many Pauses the Protocol has.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Pause} other{{count} Pauses}}'**
  String protocolEditorPeriodPauses(int count);

  /// Dialog on leaving a new Protocol that has unsaved values.
  ///
  /// In en, this message translates to:
  /// **'Discard this Protocol?'**
  String get protocolEditorDiscardNewTitle;

  /// Dialog on leaving a saved Protocol's editor with unsaved changes.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get protocolEditorDiscardChangesTitle;

  /// Discard dialog button that returns to the Protocol editor as it was.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get protocolEditorKeepEditing;

  /// Discard dialog button that closes the Protocol editor without saving.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get protocolEditorDiscard;

  /// Account & app sheet tile that opens the User Profile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get navProfile;

  /// Profile screen title.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// Disclosure line under the Profile title in Local-only Mode.
  ///
  /// In en, this message translates to:
  /// **'Stored on this phone and in its backups. If you sign in, it syncs to your account, where the server\'s operator and any agent you connect can read it.'**
  String get profileDisclosureLocalOnly;

  /// Disclosure line under the Profile title in Synced Mode.
  ///
  /// In en, this message translates to:
  /// **'Synced to {host}. The server\'s operator and any agent you connect can read it. Change history on the server is kept for up to 180 days.'**
  String profileDisclosureSynced(String host);

  /// Extra line in the Health & limitations and General Notes editors.
  ///
  /// In en, this message translates to:
  /// **'Agent activity history shows that this section changed, not the text.'**
  String get profileAgentHistoryLine;

  /// Extra line in the Health & limitations editor.
  ///
  /// In en, this message translates to:
  /// **'Medications and supplements belong in Protocols.'**
  String get profileHealthMedicationsLine;

  /// A User Profile field or section with no value.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get profileNotSet;

  /// The explicit none choice in a User Profile section.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get profileNone;

  /// Save button in a User Profile editor sheet.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get profileSave;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'About you'**
  String get profileSectionAboutYou;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'Training Goals'**
  String get profileSectionTrainingGoals;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'Experience'**
  String get profileSectionExperience;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'Training setup'**
  String get profileSectionTrainingSetup;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'Health & limitations'**
  String get profileSectionHealth;

  /// User Profile section title.
  ///
  /// In en, this message translates to:
  /// **'General Notes'**
  String get profileSectionGeneralNotes;

  /// One field on a Profile card.
  ///
  /// In en, this message translates to:
  /// **'{label}: {value}'**
  String profileFieldValue(String label, String value);

  /// User Profile field label. It names the field's purpose, which is why the choices are Female, Male and Not set.
  ///
  /// In en, this message translates to:
  /// **'Sex used for default reference ranges'**
  String get profileFieldSex;

  /// User Profile field label.
  ///
  /// In en, this message translates to:
  /// **'Birth year'**
  String get profileFieldBirthYear;

  /// User Profile field label on a card.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get profileFieldHeight;

  /// About you editor: height in centimetres.
  ///
  /// In en, this message translates to:
  /// **'Height (cm)'**
  String get profileFieldHeightCentimetres;

  /// About you editor: the feet part of a height.
  ///
  /// In en, this message translates to:
  /// **'Height (ft)'**
  String get profileFieldHeightFeet;

  /// About you editor: the inches part of a height.
  ///
  /// In en, this message translates to:
  /// **'Inches'**
  String get profileFieldHeightInches;

  /// User Profile field label.
  ///
  /// In en, this message translates to:
  /// **'Equipment'**
  String get profileFieldEquipment;

  /// User Profile field label.
  ///
  /// In en, this message translates to:
  /// **'Days per week'**
  String get profileFieldDaysPerWeek;

  /// User Profile field label on a card.
  ///
  /// In en, this message translates to:
  /// **'Session length'**
  String get profileFieldSessionLength;

  /// Training setup editor: usual session length.
  ///
  /// In en, this message translates to:
  /// **'Session length (minutes)'**
  String get profileFieldSessionMinutes;

  /// A height on a Profile card, metric.
  ///
  /// In en, this message translates to:
  /// **'{value} cm'**
  String profileHeightCentimetresValue(String value);

  /// A height on a Profile card, imperial.
  ///
  /// In en, this message translates to:
  /// **'{feet} ft {inches} in'**
  String profileHeightFeetInchesValue(String feet, String inches);

  /// A session length on a Profile card.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String profileSessionMinutesValue(int minutes);

  /// Tooltip on the days-per-week stepper's minus button.
  ///
  /// In en, this message translates to:
  /// **'Fewer days per week'**
  String get profileDaysPerWeekDecrease;

  /// Tooltip on the days-per-week stepper's plus button.
  ///
  /// In en, this message translates to:
  /// **'More days per week'**
  String get profileDaysPerWeekIncrease;

  /// Counter under a User Profile free-text field. Counts UTF-16 code units, as the validator does.
  ///
  /// In en, this message translates to:
  /// **'{count} / {limit}'**
  String profileCharacterCount(int count, int limit);

  /// What a screen reader says for the free-text counter.
  ///
  /// In en, this message translates to:
  /// **'{count} of {limit} characters'**
  String profileCharacterCountSemantics(int count, int limit);

  /// About you: sex used for default reference ranges.
  ///
  /// In en, this message translates to:
  /// **'Female'**
  String get profileSexFemale;

  /// About you: sex used for default reference ranges.
  ///
  /// In en, this message translates to:
  /// **'Male'**
  String get profileSexMale;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Longevity'**
  String get profileGoalLongevity;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Strength'**
  String get profileGoalStrength;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Muscle gain'**
  String get profileGoalMuscleGain;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Body composition'**
  String get profileGoalBodyComposition;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Endurance performance'**
  String get profileGoalEndurance;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'Mobility'**
  String get profileGoalMobility;

  /// Training Goal chip.
  ///
  /// In en, this message translates to:
  /// **'General fitness'**
  String get profileGoalGeneralFitness;

  /// Experience level.
  ///
  /// In en, this message translates to:
  /// **'Beginner'**
  String get profileLevelBeginner;

  /// Experience level.
  ///
  /// In en, this message translates to:
  /// **'Intermediate'**
  String get profileLevelIntermediate;

  /// Experience level.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get profileLevelAdvanced;

  /// What the Beginner level means.
  ///
  /// In en, this message translates to:
  /// **'Under a year of regular training in this Focus.'**
  String get profileLevelBeginnerMeaning;

  /// What the Intermediate level means.
  ///
  /// In en, this message translates to:
  /// **'One to three years.'**
  String get profileLevelIntermediateMeaning;

  /// What the Advanced level means.
  ///
  /// In en, this message translates to:
  /// **'More than three years.'**
  String get profileLevelAdvancedMeaning;

  /// Title of the dialog that confirms a soft validation warning.
  ///
  /// In en, this message translates to:
  /// **'Check this value'**
  String get profileWarningTitle;

  /// Soft-warning dialog button that returns to the field.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get profileWarningEdit;

  /// Soft-warning dialog button that saves the value.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get profileWarningSaveAnyway;

  /// Validation rule birth_year.future.
  ///
  /// In en, this message translates to:
  /// **'Birth year can\'t be in the future.'**
  String get profileValidationBirthYearFuture;

  /// Validation rule birth_year.too_old.
  ///
  /// In en, this message translates to:
  /// **'Birth year can\'t be more than 130 years ago.'**
  String get profileValidationBirthYearTooOld;

  /// Validation rule birth_year.improbable_age.
  ///
  /// In en, this message translates to:
  /// **'That makes you {age}. Check the birth year.'**
  String profileValidationBirthYearImprobable(int age);

  /// Validation rule height.non_positive.
  ///
  /// In en, this message translates to:
  /// **'Height must be more than zero.'**
  String get profileValidationHeightNonPositive;

  /// Validation rule height.too_tall.
  ///
  /// In en, this message translates to:
  /// **'Height must be 300 cm (118.1 in) or less.'**
  String get profileValidationHeightTooTall;

  /// Validation rule height.unit.
  ///
  /// In en, this message translates to:
  /// **'Height must be in cm or in.'**
  String get profileValidationHeightUnit;

  /// Validation rule height.improbable.
  ///
  /// In en, this message translates to:
  /// **'A height of {height} is unusual. Check it.'**
  String profileValidationHeightImprobable(String height);

  /// Validation rule days_per_week.range.
  ///
  /// In en, this message translates to:
  /// **'Days per week must be 1 to 7.'**
  String get profileValidationDaysPerWeekRange;

  /// Validation rule session_minutes.range.
  ///
  /// In en, this message translates to:
  /// **'Session length must be 1 to 600 minutes.'**
  String get profileValidationSessionMinutesRange;

  /// Validation rule session_minutes.improbable.
  ///
  /// In en, this message translates to:
  /// **'Sessions over 4 hours are unusual. Check the length.'**
  String get profileValidationSessionMinutesImprobable;

  /// Validation rule goals.unknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown Training Goal.'**
  String get profileValidationGoalsUnknown;

  /// Validation rules goals.duplicate and equipment.duplicate.
  ///
  /// In en, this message translates to:
  /// **'Each item can appear once.'**
  String get profileValidationDuplicate;

  /// Validation rule equipment.invalid.
  ///
  /// In en, this message translates to:
  /// **'Equipment ids must be 1 to 64 characters.'**
  String get profileValidationEquipmentInvalid;

  /// Validation rule levels.unknown_level.
  ///
  /// In en, this message translates to:
  /// **'Level must be Beginner, Intermediate or Advanced.'**
  String get profileValidationLevelsUnknownLevel;

  /// Validation rule levels.invalid_focus.
  ///
  /// In en, this message translates to:
  /// **'Each level needs a Focus.'**
  String get profileValidationLevelsInvalidFocus;

  /// Validation rule levels.duplicate_focus.
  ///
  /// In en, this message translates to:
  /// **'Each Focus can have one level.'**
  String get profileValidationLevelsDuplicateFocus;

  /// Validation rule text.too_long.
  ///
  /// In en, this message translates to:
  /// **'Keep this under {limit} characters.'**
  String profileValidationTextTooLong(int limit);

  /// Validation rule sex.unknown.
  ///
  /// In en, this message translates to:
  /// **'Sex must be Female, Male or Not set.'**
  String get profileValidationSexUnknown;

  /// Title of onboarding screen 1.
  ///
  /// In en, this message translates to:
  /// **'About you'**
  String get onboardingTitleAboutYou;

  /// Title of onboarding screen 2.
  ///
  /// In en, this message translates to:
  /// **'Training Goals and Experience'**
  String get onboardingTitleGoalsExperience;

  /// Title of onboarding screen 3.
  ///
  /// In en, this message translates to:
  /// **'Training setup'**
  String get onboardingTitleTrainingSetup;

  /// App bar action that leaves onboarding from any screen and saves nothing on that screen.
  ///
  /// In en, this message translates to:
  /// **'Skip all'**
  String get onboardingSkipAll;

  /// Bottom action that moves to the next onboarding screen and saves nothing on this one.
  ///
  /// In en, this message translates to:
  /// **'Skip this'**
  String get onboardingSkipThis;

  /// Bottom action that saves what was entered on an onboarding screen and moves on.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// The Next action on the last onboarding screen.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get onboardingDone;

  /// Tooltip of the back arrow on onboarding screens 2 and 3.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get onboardingBack;

  /// Link on onboarding screen 1 that opens the sign-in screen.
  ///
  /// In en, this message translates to:
  /// **'Already use Perennia? Sign in'**
  String get onboardingSignInLink;

  /// Label of the unit system control on onboarding screen 1.
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get onboardingUnitsLabel;

  /// Label of the week start day control on onboarding screen 1.
  ///
  /// In en, this message translates to:
  /// **'Week starts'**
  String get onboardingWeekStartLabel;

  /// App bar title on onboarding screens: where the user is in the flow.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {total}'**
  String onboardingStepOf(int step, int total);

  /// Lead under the title of onboarding screen 1: what the screen is for.
  ///
  /// In en, this message translates to:
  /// **'Perennia uses these to pick default reference ranges for your Metrics, and an agent you connect can read them. Every field is optional, and you can change them later in Account & app, Profile.'**
  String get onboardingLeadAboutYou;

  /// Lead under the title of onboarding screen 2: what the screen is for.
  ///
  /// In en, this message translates to:
  /// **'Logging works the same whatever you pick. This tells an agent you connect what you are working toward and what you already train, so its suggestions fit you.'**
  String get onboardingLeadGoalsExperience;

  /// Lead under the title of onboarding screen 3: what the screen is for.
  ///
  /// In en, this message translates to:
  /// **'What you can train with and how much time you usually have, so an agent suggests workouts you can actually do.'**
  String get onboardingLeadTrainingSetup;

  /// Question under the Training Goals subheading on onboarding screen 2.
  ///
  /// In en, this message translates to:
  /// **'What are you training for? Pick any that apply.'**
  String get onboardingGoalsQuestion;

  /// Question at the top of the Experience fields, in onboarding and the Profile editor.
  ///
  /// In en, this message translates to:
  /// **'Which kinds of training do you do? Pick each one, then your level in it.'**
  String get profileExperienceQuestion;

  /// Prompt under a Focus the user selected but has not given a level yet.
  ///
  /// In en, this message translates to:
  /// **'Pick a level'**
  String get profileExperiencePickLevel;

  /// Error when Next or Save is tapped while a selected Focus has no level.
  ///
  /// In en, this message translates to:
  /// **'Pick a level for {focus}, or unselect it.'**
  String profileExperienceMissingLevel(String focus);

  /// Experience option that stores an empty list: the user has no experience in any Focus.
  ///
  /// In en, this message translates to:
  /// **'New to all of these'**
  String get profileExperienceNone;

  /// What the starter Weights Focus covers, shown in the Experience fields.
  ///
  /// In en, this message translates to:
  /// **'Barbells, dumbbells and machines, for strength and muscle.'**
  String get profileFocusDescriptionWeights;

  /// What the starter Endurance Focus covers, shown in the Experience fields.
  ///
  /// In en, this message translates to:
  /// **'Running, cycling, rowing, swimming and other cardio, steady or in intervals.'**
  String get profileFocusDescriptionEndurance;

  /// What the starter Functional Focus covers, shown in the Experience fields.
  ///
  /// In en, this message translates to:
  /// **'Mixed strength and conditioning: CrossFit-style workouts, HYROX-style races, kettlebell flows.'**
  String get profileFocusDescriptionFunctional;

  /// What the starter Calisthenics Focus covers, shown in the Experience fields.
  ///
  /// In en, this message translates to:
  /// **'Bodyweight strength and skills: pull-ups, dips, push-ups, L-sits.'**
  String get profileFocusDescriptionCalisthenics;

  /// What the starter Mobility Focus covers, shown in the Experience fields.
  ///
  /// In en, this message translates to:
  /// **'Stretching, yoga and mobility flows.'**
  String get profileFocusDescriptionMobility;

  /// Label of the equipment preset chips in the Training setup fields.
  ///
  /// In en, this message translates to:
  /// **'Where do you train?'**
  String get profileEquipmentWhere;

  /// Equipment preset: a typical commercial gym.
  ///
  /// In en, this message translates to:
  /// **'Gym'**
  String get profileEquipmentPresetGym;

  /// Equipment preset: a home setup.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get profileEquipmentPresetHome;

  /// Equipment preset that stores an empty equipment list. Also how the Profile screen shows that list.
  ///
  /// In en, this message translates to:
  /// **'Bodyweight only'**
  String get profileEquipmentPresetBodyweightOnly;

  /// Heading of an equipment chip group.
  ///
  /// In en, this message translates to:
  /// **'Free weights'**
  String get profileEquipmentGroupFreeWeights;

  /// Heading of an equipment chip group.
  ///
  /// In en, this message translates to:
  /// **'Racks, benches and machines'**
  String get profileEquipmentGroupRacksMachines;

  /// Heading of an equipment chip group.
  ///
  /// In en, this message translates to:
  /// **'Conditioning'**
  String get profileEquipmentGroupConditioning;

  /// Heading of an equipment chip group.
  ///
  /// In en, this message translates to:
  /// **'Accessories'**
  String get profileEquipmentGroupAccessories;

  /// Heading of the group that holds stored equipment ids outside the registry.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get profileEquipmentGroupOther;

  /// Title of the Lab Test picker sheet opened from a result row of the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Choose a Lab Test'**
  String get labTestPickerTitle;

  /// Title of the read-only Lab Test picker that lists every Lab Test in the catalogue.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Perennia recognises 1 lab test} other{Perennia recognises {count} lab tests}}'**
  String labTestPickerRecognisedTitle(int count);

  /// Hint of the Lab Test picker's search field, which matches names and other names.
  ///
  /// In en, this message translates to:
  /// **'Search lab tests'**
  String get labTestPickerSearchHint;

  /// Shown in the Lab Test picker when the search matches no Lab Test.
  ///
  /// In en, this message translates to:
  /// **'No lab tests match your search.'**
  String get labTestPickerEmpty;

  /// Title of the lab entry sheet, where one collection's lab results are entered.
  ///
  /// In en, this message translates to:
  /// **'Add results'**
  String get labEntryTitle;

  /// Label above the required collection date field of the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Collection date'**
  String get labEntryDateLabel;

  /// Shown in the collection date field before a date is chosen.
  ///
  /// In en, this message translates to:
  /// **'Choose a date'**
  String get labEntryDatePrompt;

  /// Label above the optional collection time field of the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Collection time (optional)'**
  String get labEntryTimeLabel;

  /// Shown in the collection time field before a time is chosen.
  ///
  /// In en, this message translates to:
  /// **'Add a time'**
  String get labEntryTimePrompt;

  /// Tooltip and screen-reader label of the button that removes the collection time.
  ///
  /// In en, this message translates to:
  /// **'Clear time'**
  String get labEntryClearTime;

  /// Label above the optional lab name field of the lab entry sheet. The lab, never the patient.
  ///
  /// In en, this message translates to:
  /// **'Lab name (optional)'**
  String get labEntryLabNameLabel;

  /// Label above the Final | Interim choice of the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Report status'**
  String get labEntryReportStatusLabel;

  /// Report status choice: the lab printed the results as final.
  ///
  /// In en, this message translates to:
  /// **'Final'**
  String get labEntryReportStatusFinal;

  /// Report status choice: the lab printed the results as interim.
  ///
  /// In en, this message translates to:
  /// **'Interim'**
  String get labEntryReportStatusInterim;

  /// Switch on the lab entry sheet: the report says the sample was fasting.
  ///
  /// In en, this message translates to:
  /// **'Fasting'**
  String get labEntryFasting;

  /// Heading of one result row card in the lab entry sheet, numbered from 1.
  ///
  /// In en, this message translates to:
  /// **'Result {number}'**
  String labEntryRowTitle(int number);

  /// Label above a result row's Lab Test chooser.
  ///
  /// In en, this message translates to:
  /// **'Lab Test'**
  String get labEntryLabTestLabel;

  /// Shown in a result row's Lab Test chooser before a Lab Test is chosen.
  ///
  /// In en, this message translates to:
  /// **'Choose a Lab Test'**
  String get labEntryLabTestPrompt;

  /// Label above a result row's comparator chooser (none, <, ≤, >, ≥).
  ///
  /// In en, this message translates to:
  /// **'Comparator'**
  String get labEntryComparatorLabel;

  /// Comparator choice for a plain number with no comparator.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get labEntryComparatorNone;

  /// Screen-reader label of the < comparator choice.
  ///
  /// In en, this message translates to:
  /// **'Less than'**
  String get labEntryComparatorLt;

  /// Screen-reader label of the ≤ comparator choice.
  ///
  /// In en, this message translates to:
  /// **'Less than or equal to'**
  String get labEntryComparatorLe;

  /// Screen-reader label of the > comparator choice.
  ///
  /// In en, this message translates to:
  /// **'Greater than'**
  String get labEntryComparatorGt;

  /// Screen-reader label of the ≥ comparator choice.
  ///
  /// In en, this message translates to:
  /// **'Greater than or equal to'**
  String get labEntryComparatorGe;

  /// Label above a result row's value field.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get labEntryValueLabel;

  /// Label above a result row's fixed unit, which is the Lab Test's unit and can't be edited.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get labEntryUnitLabel;

  /// Label above a result row's field for the range text as the lab printed it. Also names the field in a too-long message.
  ///
  /// In en, this message translates to:
  /// **'Printed range'**
  String get labEntryPrintedRangeLabel;

  /// Label above a result row's field for the flag as the lab printed it (for example H or +). Also names the field in a too-long message.
  ///
  /// In en, this message translates to:
  /// **'Printed flag'**
  String get labEntryPrintedFlagLabel;

  /// Names the lab name field in a too-long message.
  ///
  /// In en, this message translates to:
  /// **'Lab name'**
  String get labEntryLabNameField;

  /// Tooltip and screen-reader label of the button that removes a result row from the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Remove result'**
  String get labEntryRemoveRow;

  /// Button that adds an empty result row to the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Add result'**
  String get labEntryAddRow;

  /// Saves the lab entry sheet's collection.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get labEntrySave;

  /// Title of the dialog listing every soft warning of one lab entry Save.
  ///
  /// In en, this message translates to:
  /// **'Check before saving'**
  String get labEntryWarningTitle;

  /// One warning in the lab entry warning dialog: the Lab Test's name, then the warning.
  ///
  /// In en, this message translates to:
  /// **'{name}: {message}'**
  String labEntryWarningLine(String name, String message);

  /// Closes the lab entry warning dialog without saving.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get labEntryWarningCancel;

  /// Saves the collection despite the warnings listed in the dialog.
  ///
  /// In en, this message translates to:
  /// **'Save anyway'**
  String get labEntryWarningSaveAnyway;

  /// Lab validation (lab_collected_missing): no collection date.
  ///
  /// In en, this message translates to:
  /// **'Give the collection date.'**
  String get labIssueCollectedMissing;

  /// Lab validation (lab_collected_invalid).
  ///
  /// In en, this message translates to:
  /// **'Collection date must be YYYY-MM-DD or YYYY-MM-DDTHH:mm.'**
  String get labIssueCollectedInvalid;

  /// Lab validation (lab_collected_future).
  ///
  /// In en, this message translates to:
  /// **'Collection date can\'t be more than one day in the future.'**
  String get labIssueCollectedFuture;

  /// Lab validation (lab_time_anchor_mismatch). Not expected from the app's own entry.
  ///
  /// In en, this message translates to:
  /// **'timeAnchor.localDateTime must match lab.collected.'**
  String get labIssueTimeAnchorMismatch;

  /// Lab validation (lab_unit_not_accepted), listing the Lab Test's unit then its other spellings.
  ///
  /// In en, this message translates to:
  /// **'Unit not accepted. Use {units}.'**
  String labIssueUnitNotAccepted(String units);

  /// Lab validation (lab_value_invalid).
  ///
  /// In en, this message translates to:
  /// **'Enter a number, optionally after <, <=, > or >=.'**
  String get labIssueValueInvalid;

  /// Lab validation (lab_value_out_of_bounds), with the Lab Test's hard bounds and unit.
  ///
  /// In en, this message translates to:
  /// **'Value must be between {min} and {max} {unit}.'**
  String labIssueValueOutOfBounds(String min, String max, String unit);

  /// Lab validation warning (lab_value_implausible).
  ///
  /// In en, this message translates to:
  /// **'Value is unusual for this Lab Test. Check it before saving.'**
  String get labIssueValueImplausible;

  /// Lab validation (lab_text_too_long), naming the field.
  ///
  /// In en, this message translates to:
  /// **'{field} is too long.'**
  String labIssueTextTooLong(String field);

  /// Lab validation (lab_report_status_invalid).
  ///
  /// In en, this message translates to:
  /// **'Report status must be final or interim.'**
  String get labIssueReportStatusInvalid;

  /// Lab validation (lab_fasting_invalid).
  ///
  /// In en, this message translates to:
  /// **'Fasting must be true or empty.'**
  String get labIssueFastingInvalid;

  /// Lab validation (lab_test_unknown) in the app: a result row has no Lab Test.
  ///
  /// In en, this message translates to:
  /// **'Choose a Lab Test.'**
  String get labIssueTestUnknown;

  /// Lab validation (lab_result_repeated): the same Lab Test on two rows.
  ///
  /// In en, this message translates to:
  /// **'This Lab Test is already in this collection.'**
  String get labIssueResultRepeated;

  /// Lab validation warning (lab_result_replaces).
  ///
  /// In en, this message translates to:
  /// **'This replaces a saved result for the same collection.'**
  String get labIssueResultReplaces;

  /// Shown for a lab validation rule this screen has no message for.
  ///
  /// In en, this message translates to:
  /// **'Check this field.'**
  String get labIssueFallback;

  /// App bar title of the Lab Results screen.
  ///
  /// In en, this message translates to:
  /// **'Lab results'**
  String get labResultsTitle;

  /// Heading of the lock screen shown when Lab results are opened while the Protocols lock is on.
  ///
  /// In en, this message translates to:
  /// **'Lab results are locked'**
  String get labResultsLockedTitle;

  /// Line under the Lab results lock heading, above the unlock buttons.
  ///
  /// In en, this message translates to:
  /// **'Lab results use the Protocols lock. Unlock to view them.'**
  String get labResultsLockedMessage;

  /// Fixed line on the Lab Results screen saying which Profile fields the general ranges use. Not dismissible.
  ///
  /// In en, this message translates to:
  /// **'General ranges use your sex and birth year from Profile.'**
  String get labResultsProfileLine;

  /// Link under the general-ranges line that opens the Profile screen.
  ///
  /// In en, this message translates to:
  /// **'Open Profile'**
  String get labResultsProfileLink;

  /// Button on the Lab Results screen that opens the lab entry sheet.
  ///
  /// In en, this message translates to:
  /// **'Add results'**
  String get labResultsAddResults;

  /// Empty state of the Lab Results screen.
  ///
  /// In en, this message translates to:
  /// **'No lab results yet.'**
  String get labResultsEmpty;

  /// Shown on the Lab Results screen when its data fails to load.
  ///
  /// In en, this message translates to:
  /// **'Lab results couldn\'t be loaded.'**
  String get labResultsUnavailable;

  /// Heading of the Lab Results section for Lab Tests this version of the app does not recognise.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get labResultsOtherPanel;

  /// Subtitle of a Lab Test row on the Lab Results screen: the latest result as entered with its unit, and its collection date.
  ///
  /// In en, this message translates to:
  /// **'{value} · {date}'**
  String labResultsLatest(String value, String date);

  /// Subtitle of the Lab results row on Progress while the Protocols lock is open: how many Lab Tests have results.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No results yet} =1{1 lab test} other{{count} lab tests}}'**
  String labResultsProgressCount(int count);

  /// A lab result as entered, comparator included, followed by its unit as entered.
  ///
  /// In en, this message translates to:
  /// **'{entered} {unit}'**
  String labResultValue(String entered, String unit);

  /// Screen reader label for a lab result printed as a limit, with the comparator in words: less than 1 mg/L.
  ///
  /// In en, this message translates to:
  /// **'{comparator} {number} {unit}'**
  String labResultLimitSemantics(String comparator, String number, String unit);

  /// Comparator < read aloud in a lab result.
  ///
  /// In en, this message translates to:
  /// **'less than'**
  String get labResultComparatorLtWords;

  /// Comparator <= read aloud in a lab result.
  ///
  /// In en, this message translates to:
  /// **'less than or equal to'**
  String get labResultComparatorLeWords;

  /// Comparator > read aloud in a lab result.
  ///
  /// In en, this message translates to:
  /// **'greater than'**
  String get labResultComparatorGtWords;

  /// Comparator >= read aloud in a lab result.
  ///
  /// In en, this message translates to:
  /// **'greater than or equal to'**
  String get labResultComparatorGeWords;

  /// The reference range as the lab printed it.
  ///
  /// In en, this message translates to:
  /// **'Lab range {range}'**
  String labResultLabRange(String range);

  /// The guideline target the lab printed, for a Lab Test whose printed range is a target rather than a reference range.
  ///
  /// In en, this message translates to:
  /// **'Target {range}'**
  String labResultTarget(String range);

  /// The general (default) range for a result with no printed range.
  ///
  /// In en, this message translates to:
  /// **'General range {low}–{high} {unit}'**
  String labResultGeneralRange(String low, String high, String unit);

  /// A general range with only an upper limit.
  ///
  /// In en, this message translates to:
  /// **'General range below {high} {unit}'**
  String labResultGeneralRangeBelow(String high, String unit);

  /// A general range with only a lower limit.
  ///
  /// In en, this message translates to:
  /// **'General range above {low} {unit}'**
  String labResultGeneralRangeAbove(String low, String unit);

  /// Line under a general range naming the publication it comes from and its year. Shown on one line; screen readers read the full title.
  ///
  /// In en, this message translates to:
  /// **'Source: {source}, {year}'**
  String labResultGeneralRangeSource(String source, String year);

  /// Where a result sits against the range the lab printed. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Below the lab\'s range'**
  String get labResultPositionBelowPrinted;

  /// Where a result sits against the range the lab printed. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Within the lab\'s range'**
  String get labResultPositionWithinPrinted;

  /// Where a result sits against the range the lab printed. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Above the lab\'s range'**
  String get labResultPositionAbovePrinted;

  /// Where a result sits against the general range. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Below the general range'**
  String get labResultPositionBelowGeneral;

  /// Where a result sits against the general range. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Within the general range'**
  String get labResultPositionWithinGeneral;

  /// Where a result sits against the general range. Never say normal or abnormal.
  ///
  /// In en, this message translates to:
  /// **'Above the general range'**
  String get labResultPositionAboveGeneral;

  /// The flag the lab printed next to a result, as printed (H, L, +).
  ///
  /// In en, this message translates to:
  /// **'Lab flag: {flag}'**
  String labResultFlag(String flag);

  /// Marks a lab result the lab reported as interim rather than final.
  ///
  /// In en, this message translates to:
  /// **'Interim'**
  String get labResultInterim;

  /// Screen reader label for the Interim marker of a lab result.
  ///
  /// In en, this message translates to:
  /// **'Interim result'**
  String get labResultInterimSemantics;

  /// Marks a lab result whose sample was taken fasting.
  ///
  /// In en, this message translates to:
  /// **'Fasting'**
  String get labResultFasting;

  /// Tooltip of the button that archives one lab result.
  ///
  /// In en, this message translates to:
  /// **'Archive result'**
  String get labResultArchive;

  /// Confirmation before archiving a lab result; count is how many saved copies (an interim and its final, or copies from two devices) are archived together.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Archive this result?} other{Archive this result? {count} saved copies will be archived.}}'**
  String labResultArchiveConfirm(int count);

  /// Snack bar shown after a lab result is archived. Names no Lab Test or value.
  ///
  /// In en, this message translates to:
  /// **'Result archived'**
  String get labResultArchived;

  /// Snack bar action that undoes archiving a lab result.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get labResultArchiveUndo;

  /// Cancels archiving a lab result.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get labResultArchiveCancel;

  /// Confirms archiving a lab result.
  ///
  /// In en, this message translates to:
  /// **'Archive'**
  String get labResultArchiveConfirmAction;

  /// Shown on a Lab Test detail screen with no results left.
  ///
  /// In en, this message translates to:
  /// **'No results for this lab test.'**
  String get labTestDetailEmpty;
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
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
