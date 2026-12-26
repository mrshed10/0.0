import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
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
/// import 'gen/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Arabic PDF Editor'**
  String get appTitle;

  /// No description provided for @navLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get navLibrary;

  /// No description provided for @navTools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get navTools;

  /// No description provided for @navSignatures.
  ///
  /// In en, this message translates to:
  /// **'Signatures'**
  String get navSignatures;

  /// No description provided for @navFonts.
  ///
  /// In en, this message translates to:
  /// **'Fonts'**
  String get navFonts;

  /// No description provided for @navSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// No description provided for @openPdf.
  ///
  /// In en, this message translates to:
  /// **'Open PDF'**
  String get openPdf;

  /// No description provided for @libraryEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'Your library is empty'**
  String get libraryEmptyTitle;

  /// No description provided for @libraryEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Open a PDF, Word, Excel or PowerPoint file to get started. Files you open appear here with their cover.'**
  String get libraryEmptyBody;

  /// No description provided for @searchFiles.
  ///
  /// In en, this message translates to:
  /// **'Search files'**
  String get searchFiles;

  /// No description provided for @sortRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get sortRecent;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @actionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get actionOpen;

  /// No description provided for @actionEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit & annotate'**
  String get actionEdit;

  /// No description provided for @actionFillForm.
  ///
  /// In en, this message translates to:
  /// **'Fill form'**
  String get actionFillForm;

  /// No description provided for @actionChangeCover.
  ///
  /// In en, this message translates to:
  /// **'Change cover'**
  String get actionChangeCover;

  /// No description provided for @actionResetCover.
  ///
  /// In en, this message translates to:
  /// **'Restore original cover'**
  String get actionResetCover;

  /// No description provided for @actionShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get actionShare;

  /// No description provided for @actionPrint.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get actionPrint;

  /// No description provided for @actionSaveToDevice.
  ///
  /// In en, this message translates to:
  /// **'Save a copy to device'**
  String get actionSaveToDevice;

  /// No description provided for @actionRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get actionRename;

  /// No description provided for @actionRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from library'**
  String get actionRemove;

  /// No description provided for @actionDeleteFile.
  ///
  /// In en, this message translates to:
  /// **'Delete file'**
  String get actionDeleteFile;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get actionAdd;

  /// No description provided for @actionApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get actionApply;

  /// No description provided for @actionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get actionClear;

  /// No description provided for @actionUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get actionUndo;

  /// No description provided for @actionRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get actionRedo;

  /// No description provided for @actionPickFile.
  ///
  /// In en, this message translates to:
  /// **'Choose PDF'**
  String get actionPickFile;

  /// No description provided for @actionPickFiles.
  ///
  /// In en, this message translates to:
  /// **'Choose PDF files'**
  String get actionPickFiles;

  /// No description provided for @actionPickImages.
  ///
  /// In en, this message translates to:
  /// **'Choose images'**
  String get actionPickImages;

  /// No description provided for @actionOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get actionOk;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @actionTools.
  ///
  /// In en, this message translates to:
  /// **'PDF tools'**
  String get actionTools;

  /// No description provided for @pages.
  ///
  /// In en, this message translates to:
  /// **'{count} pages'**
  String pages(int count);

  /// No description provided for @pageOf.
  ///
  /// In en, this message translates to:
  /// **'Page {current} of {total}'**
  String pageOf(int current, int total);

  /// No description provided for @passwordRequired.
  ///
  /// In en, this message translates to:
  /// **'Password required'**
  String get passwordRequired;

  /// No description provided for @passwordPrompt.
  ///
  /// In en, this message translates to:
  /// **'This PDF is protected. Enter its password.'**
  String get passwordPrompt;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @wrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password'**
  String get wrongPassword;

  /// No description provided for @errorOpenFile.
  ///
  /// In en, this message translates to:
  /// **'Could not open the file'**
  String get errorOpenFile;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong: {message}'**
  String errorGeneric(String message);

  /// No description provided for @savedTo.
  ///
  /// In en, this message translates to:
  /// **'Saved: {name}'**
  String savedTo(String name);

  /// No description provided for @saving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get saving;

  /// No description provided for @processing.
  ///
  /// In en, this message translates to:
  /// **'Processing…'**
  String get processing;

  /// No description provided for @fileName.
  ///
  /// In en, this message translates to:
  /// **'File name'**
  String get fileName;

  /// No description provided for @confirmDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete?'**
  String get confirmDeleteTitle;

  /// No description provided for @confirmDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get confirmDeleteBody;

  /// No description provided for @coverUpdated.
  ///
  /// In en, this message translates to:
  /// **'Cover updated'**
  String get coverUpdated;

  /// No description provided for @openResult.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openResult;

  /// No description provided for @toolMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge PDFs'**
  String get toolMerge;

  /// No description provided for @toolMergeDesc.
  ///
  /// In en, this message translates to:
  /// **'Combine several files into one'**
  String get toolMergeDesc;

  /// No description provided for @toolSplit.
  ///
  /// In en, this message translates to:
  /// **'Split / extract pages'**
  String get toolSplit;

  /// No description provided for @toolSplitDesc.
  ///
  /// In en, this message translates to:
  /// **'Split by ranges or extract selected pages'**
  String get toolSplitDesc;

  /// No description provided for @toolOrganize.
  ///
  /// In en, this message translates to:
  /// **'Organize pages'**
  String get toolOrganize;

  /// No description provided for @toolOrganizeDesc.
  ///
  /// In en, this message translates to:
  /// **'Rotate, delete and reorder pages'**
  String get toolOrganizeDesc;

  /// No description provided for @toolCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress PDF'**
  String get toolCompress;

  /// No description provided for @toolCompressDesc.
  ///
  /// In en, this message translates to:
  /// **'Reduce file size'**
  String get toolCompressDesc;

  /// No description provided for @toolUnlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock PDF'**
  String get toolUnlock;

  /// No description provided for @toolUnlockDesc.
  ///
  /// In en, this message translates to:
  /// **'Remove the password (you must know it)'**
  String get toolUnlockDesc;

  /// No description provided for @toolProtect.
  ///
  /// In en, this message translates to:
  /// **'Protect PDF'**
  String get toolProtect;

  /// No description provided for @toolProtectDesc.
  ///
  /// In en, this message translates to:
  /// **'Add a password to a file'**
  String get toolProtectDesc;

  /// No description provided for @toolPageNumbers.
  ///
  /// In en, this message translates to:
  /// **'Page numbers'**
  String get toolPageNumbers;

  /// No description provided for @toolPageNumbersDesc.
  ///
  /// In en, this message translates to:
  /// **'Add numbers with position, size and font'**
  String get toolPageNumbersDesc;

  /// No description provided for @toolWatermark.
  ///
  /// In en, this message translates to:
  /// **'Watermark'**
  String get toolWatermark;

  /// No description provided for @toolWatermarkDesc.
  ///
  /// In en, this message translates to:
  /// **'Text or image with opacity control'**
  String get toolWatermarkDesc;

  /// No description provided for @toolImagesToPdf.
  ///
  /// In en, this message translates to:
  /// **'Images to PDF'**
  String get toolImagesToPdf;

  /// No description provided for @toolImagesToPdfDesc.
  ///
  /// In en, this message translates to:
  /// **'Create a PDF from photos'**
  String get toolImagesToPdfDesc;

  /// No description provided for @toolPdfToImages.
  ///
  /// In en, this message translates to:
  /// **'PDF to images'**
  String get toolPdfToImages;

  /// No description provided for @toolPdfToImagesDesc.
  ///
  /// In en, this message translates to:
  /// **'Export pages as JPG or PNG'**
  String get toolPdfToImagesDesc;

  /// No description provided for @toolCategoryOrganize.
  ///
  /// In en, this message translates to:
  /// **'Organize'**
  String get toolCategoryOrganize;

  /// No description provided for @toolCategoryOptimize.
  ///
  /// In en, this message translates to:
  /// **'Optimize & security'**
  String get toolCategoryOptimize;

  /// No description provided for @toolCategoryEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit & stamp'**
  String get toolCategoryEdit;

  /// No description provided for @toolCategoryConvert.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get toolCategoryConvert;

  /// No description provided for @toolCategoryComingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get toolCategoryComingSoon;

  /// No description provided for @toolOcr.
  ///
  /// In en, this message translates to:
  /// **'Text from image (OCR)'**
  String get toolOcr;

  /// No description provided for @toolCv.
  ///
  /// In en, this message translates to:
  /// **'CV & cover letter'**
  String get toolCv;

  /// No description provided for @toolOffice.
  ///
  /// In en, this message translates to:
  /// **'Word / Excel / PowerPoint'**
  String get toolOffice;

  /// No description provided for @toolCloud.
  ///
  /// In en, this message translates to:
  /// **'Cloud & backup'**
  String get toolCloud;

  /// No description provided for @comingSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming in a future version'**
  String get comingSoon;

  /// No description provided for @selectedFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} files selected'**
  String selectedFiles(int count);

  /// No description provided for @mergeNeedTwo.
  ///
  /// In en, this message translates to:
  /// **'Choose at least two files'**
  String get mergeNeedTwo;

  /// No description provided for @outputName.
  ///
  /// In en, this message translates to:
  /// **'Output file name'**
  String get outputName;

  /// No description provided for @run.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get run;

  /// No description provided for @splitMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get splitMode;

  /// No description provided for @splitModeExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract pages into one file'**
  String get splitModeExtract;

  /// No description provided for @splitModeRanges.
  ///
  /// In en, this message translates to:
  /// **'One file per range'**
  String get splitModeRanges;

  /// No description provided for @splitModeEvery.
  ///
  /// In en, this message translates to:
  /// **'Split every N pages'**
  String get splitModeEvery;

  /// No description provided for @pageRanges.
  ///
  /// In en, this message translates to:
  /// **'Pages (e.g. 1-3, 5, 8-10)'**
  String get pageRanges;

  /// No description provided for @everyN.
  ///
  /// In en, this message translates to:
  /// **'Pages per file'**
  String get everyN;

  /// No description provided for @invalidRanges.
  ///
  /// In en, this message translates to:
  /// **'Invalid page ranges'**
  String get invalidRanges;

  /// No description provided for @filesCreated.
  ///
  /// In en, this message translates to:
  /// **'{count} files created'**
  String filesCreated(int count);

  /// No description provided for @rotateLeft.
  ///
  /// In en, this message translates to:
  /// **'Rotate left'**
  String get rotateLeft;

  /// No description provided for @rotateRight.
  ///
  /// In en, this message translates to:
  /// **'Rotate right'**
  String get rotateRight;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @organizeHint.
  ///
  /// In en, this message translates to:
  /// **'Long-press and drag to reorder. Tap to select.'**
  String get organizeHint;

  /// No description provided for @cannotDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'A PDF must keep at least one page'**
  String get cannotDeleteAll;

  /// No description provided for @compressLevel.
  ///
  /// In en, this message translates to:
  /// **'Compression'**
  String get compressLevel;

  /// No description provided for @compressLossless.
  ///
  /// In en, this message translates to:
  /// **'Lossless (keeps text selectable)'**
  String get compressLossless;

  /// No description provided for @compressStrong.
  ///
  /// In en, this message translates to:
  /// **'Strong (converts pages to images)'**
  String get compressStrong;

  /// No description provided for @imageQuality.
  ///
  /// In en, this message translates to:
  /// **'Image quality'**
  String get imageQuality;

  /// No description provided for @resolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution'**
  String get resolution;

  /// No description provided for @sizeBeforeAfter.
  ///
  /// In en, this message translates to:
  /// **'{before} → {after}'**
  String sizeBeforeAfter(String before, String after);

  /// No description provided for @unlockDone.
  ///
  /// In en, this message translates to:
  /// **'Password removed'**
  String get unlockDone;

  /// No description provided for @notEncrypted.
  ///
  /// In en, this message translates to:
  /// **'This file is not password-protected'**
  String get notEncrypted;

  /// No description provided for @newPassword.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get newPassword;

  /// No description provided for @confirmPassword.
  ///
  /// In en, this message translates to:
  /// **'Confirm password'**
  String get confirmPassword;

  /// No description provided for @passwordsDontMatch.
  ///
  /// In en, this message translates to:
  /// **'Passwords do not match'**
  String get passwordsDontMatch;

  /// No description provided for @position.
  ///
  /// In en, this message translates to:
  /// **'Position'**
  String get position;

  /// No description provided for @posTopLeft.
  ///
  /// In en, this message translates to:
  /// **'Top left'**
  String get posTopLeft;

  /// No description provided for @posTopCenter.
  ///
  /// In en, this message translates to:
  /// **'Top center'**
  String get posTopCenter;

  /// No description provided for @posTopRight.
  ///
  /// In en, this message translates to:
  /// **'Top right'**
  String get posTopRight;

  /// No description provided for @posBottomLeft.
  ///
  /// In en, this message translates to:
  /// **'Bottom left'**
  String get posBottomLeft;

  /// No description provided for @posBottomCenter.
  ///
  /// In en, this message translates to:
  /// **'Bottom center'**
  String get posBottomCenter;

  /// No description provided for @posBottomRight.
  ///
  /// In en, this message translates to:
  /// **'Bottom right'**
  String get posBottomRight;

  /// No description provided for @posCenter.
  ///
  /// In en, this message translates to:
  /// **'Center'**
  String get posCenter;

  /// No description provided for @posTiled.
  ///
  /// In en, this message translates to:
  /// **'Tiled'**
  String get posTiled;

  /// No description provided for @fontSize.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get fontSize;

  /// No description provided for @font.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get font;

  /// No description provided for @color.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get color;

  /// No description provided for @opacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get opacity;

  /// No description provided for @rotation.
  ///
  /// In en, this message translates to:
  /// **'Rotation'**
  String get rotation;

  /// No description provided for @margin.
  ///
  /// In en, this message translates to:
  /// **'Margin'**
  String get margin;

  /// No description provided for @startNumber.
  ///
  /// In en, this message translates to:
  /// **'Start at'**
  String get startNumber;

  /// No description provided for @numberFormat.
  ///
  /// In en, this message translates to:
  /// **'Number style'**
  String get numberFormat;

  /// No description provided for @arabicDigits.
  ///
  /// In en, this message translates to:
  /// **'Arabic-Indic digits (١٢٣)'**
  String get arabicDigits;

  /// No description provided for @skipFirstPage.
  ///
  /// In en, this message translates to:
  /// **'Hide header, footer and number on the first page (cover)'**
  String get skipFirstPage;

  /// No description provided for @watermarkText.
  ///
  /// In en, this message translates to:
  /// **'Watermark text'**
  String get watermarkText;

  /// No description provided for @watermarkType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get watermarkType;

  /// No description provided for @typeText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get typeText;

  /// No description provided for @typeImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get typeImage;

  /// No description provided for @chooseImage.
  ///
  /// In en, this message translates to:
  /// **'Choose image'**
  String get chooseImage;

  /// No description provided for @scale.
  ///
  /// In en, this message translates to:
  /// **'Scale'**
  String get scale;

  /// No description provided for @pageSize.
  ///
  /// In en, this message translates to:
  /// **'Page size'**
  String get pageSize;

  /// No description provided for @pageSizeFit.
  ///
  /// In en, this message translates to:
  /// **'Fit to image'**
  String get pageSizeFit;

  /// No description provided for @imageFormat.
  ///
  /// In en, this message translates to:
  /// **'Image format'**
  String get imageFormat;

  /// No description provided for @imagesExported.
  ///
  /// In en, this message translates to:
  /// **'{count} images exported'**
  String imagesExported(int count);

  /// No description provided for @shareAll.
  ///
  /// In en, this message translates to:
  /// **'Share all'**
  String get shareAll;

  /// No description provided for @allPages.
  ///
  /// In en, this message translates to:
  /// **'All pages'**
  String get allPages;

  /// No description provided for @toolText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get toolText;

  /// No description provided for @toolSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get toolSelect;

  /// No description provided for @toolPan.
  ///
  /// In en, this message translates to:
  /// **'Move & zoom'**
  String get toolPan;

  /// No description provided for @toolHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get toolHighlight;

  /// No description provided for @toolUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get toolUnderline;

  /// No description provided for @toolStrike.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get toolStrike;

  /// No description provided for @toolNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get toolNote;

  /// No description provided for @toolInk.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get toolInk;

  /// No description provided for @toolImage.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get toolImage;

  /// No description provided for @toolSignature.
  ///
  /// In en, this message translates to:
  /// **'Signature'**
  String get toolSignature;

  /// No description provided for @toolEraser.
  ///
  /// In en, this message translates to:
  /// **'Eraser'**
  String get toolEraser;

  /// No description provided for @editText.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get editText;

  /// No description provided for @typeHere.
  ///
  /// In en, this message translates to:
  /// **'Type here…'**
  String get typeHere;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'Write a note…'**
  String get noteHint;

  /// No description provided for @textDirection.
  ///
  /// In en, this message translates to:
  /// **'Direction'**
  String get textDirection;

  /// No description provided for @dirAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get dirAuto;

  /// No description provided for @dirRtl.
  ///
  /// In en, this message translates to:
  /// **'Right-to-left'**
  String get dirRtl;

  /// No description provided for @dirLtr.
  ///
  /// In en, this message translates to:
  /// **'Left-to-right'**
  String get dirLtr;

  /// No description provided for @alignStart.
  ///
  /// In en, this message translates to:
  /// **'Align start'**
  String get alignStart;

  /// No description provided for @alignCenter.
  ///
  /// In en, this message translates to:
  /// **'Align center'**
  String get alignCenter;

  /// No description provided for @alignEnd.
  ///
  /// In en, this message translates to:
  /// **'Align end'**
  String get alignEnd;

  /// No description provided for @bold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get bold;

  /// No description provided for @strokeWidth.
  ///
  /// In en, this message translates to:
  /// **'Thickness'**
  String get strokeWidth;

  /// No description provided for @unsavedChanges.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved changes?'**
  String get unsavedChanges;

  /// No description provided for @discard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get discard;

  /// No description provided for @saveAsNew.
  ///
  /// In en, this message translates to:
  /// **'Save as new file'**
  String get saveAsNew;

  /// No description provided for @overwrite.
  ///
  /// In en, this message translates to:
  /// **'Overwrite original'**
  String get overwrite;

  /// No description provided for @editorSaved.
  ///
  /// In en, this message translates to:
  /// **'Changes saved into the PDF'**
  String get editorSaved;

  /// No description provided for @noSignatures.
  ///
  /// In en, this message translates to:
  /// **'No saved signatures yet'**
  String get noSignatures;

  /// No description provided for @newSignature.
  ///
  /// In en, this message translates to:
  /// **'New signature'**
  String get newSignature;

  /// No description provided for @drawSignature.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get drawSignature;

  /// No description provided for @typeSignature.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get typeSignature;

  /// No description provided for @signatureName.
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get signatureName;

  /// No description provided for @signHere.
  ///
  /// In en, this message translates to:
  /// **'Sign here'**
  String get signHere;

  /// No description provided for @signatureSaved.
  ///
  /// In en, this message translates to:
  /// **'Signature saved'**
  String get signatureSaved;

  /// No description provided for @chooseSignature.
  ///
  /// In en, this message translates to:
  /// **'Choose a signature'**
  String get chooseSignature;

  /// No description provided for @formNoFields.
  ///
  /// In en, this message translates to:
  /// **'This PDF has no fillable form fields'**
  String get formNoFields;

  /// No description provided for @formFlatten.
  ///
  /// In en, this message translates to:
  /// **'Flatten (make values permanent)'**
  String get formFlatten;

  /// No description provided for @formSaved.
  ///
  /// In en, this message translates to:
  /// **'Form saved'**
  String get formSaved;

  /// No description provided for @formFieldsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} fields'**
  String formFieldsCount(int count);

  /// No description provided for @fontsBuiltIn.
  ///
  /// In en, this message translates to:
  /// **'Built-in fonts'**
  String get fontsBuiltIn;

  /// No description provided for @fontsUser.
  ///
  /// In en, this message translates to:
  /// **'My fonts'**
  String get fontsUser;

  /// No description provided for @fontsImport.
  ///
  /// In en, this message translates to:
  /// **'Import font file (.ttf / .otf)'**
  String get fontsImport;

  /// No description provided for @fontsDownloadUrl.
  ///
  /// In en, this message translates to:
  /// **'Download from a direct link'**
  String get fontsDownloadUrl;

  /// No description provided for @fontsBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse trusted font sites'**
  String get fontsBrowse;

  /// No description provided for @fontsUrlHint.
  ///
  /// In en, this message translates to:
  /// **'https://…/font.ttf'**
  String get fontsUrlHint;

  /// No description provided for @fontsImported.
  ///
  /// In en, this message translates to:
  /// **'Font added: {name}'**
  String fontsImported(String name);

  /// No description provided for @fontsInvalid.
  ///
  /// In en, this message translates to:
  /// **'This is not a valid TTF/OTF font'**
  String get fontsInvalid;

  /// No description provided for @fontsPreview.
  ///
  /// In en, this message translates to:
  /// **'بسم الله الرحمن الرحيم — Hello 123'**
  String get fontsPreview;

  /// No description provided for @fontsLicenseNote.
  ///
  /// In en, this message translates to:
  /// **'Make sure you have the right to use and embed any font you import.'**
  String get fontsLicenseNote;

  /// No description provided for @fontsOtfNote.
  ///
  /// In en, this message translates to:
  /// **'OTF fonts use the native engine; TTF is recommended for best compatibility.'**
  String get fontsOtfNote;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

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

  /// No description provided for @settingsDefaultFont.
  ///
  /// In en, this message translates to:
  /// **'Default text font'**
  String get settingsDefaultFont;

  /// No description provided for @settingsArabicEngine.
  ///
  /// In en, this message translates to:
  /// **'Arabic text engine'**
  String get settingsArabicEngine;

  /// No description provided for @engineNative.
  ///
  /// In en, this message translates to:
  /// **'Native (HarfBuzz) – best quality'**
  String get engineNative;

  /// No description provided for @engineCompat.
  ///
  /// In en, this message translates to:
  /// **'Compatibility (built-in shaper)'**
  String get engineCompat;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @aboutDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Developer'**
  String get aboutDeveloper;

  /// No description provided for @developerName.
  ///
  /// In en, this message translates to:
  /// **'Murshed Al-Salehi'**
  String get developerName;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutDescription.
  ///
  /// In en, this message translates to:
  /// **'A professional, offline PDF toolkit built for Arabic: correct letter shaping, right-to-left text and embedded fonts in every file you export.'**
  String get aboutDescription;

  /// No description provided for @aboutPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy: no file is uploaded to any server. No accounts, no ads, no tracking.'**
  String get aboutPrivacy;

  /// No description provided for @aboutLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get aboutLicenses;

  /// No description provided for @printing.
  ///
  /// In en, this message translates to:
  /// **'Preparing to print…'**
  String get printing;

  /// No description provided for @eyedropper.
  ///
  /// In en, this message translates to:
  /// **'Eyedropper'**
  String get eyedropper;

  /// No description provided for @eyedropperHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to pick a color'**
  String get eyedropperHint;

  /// No description provided for @eyedropperFromPage.
  ///
  /// In en, this message translates to:
  /// **'Pick a color from the page'**
  String get eyedropperFromPage;

  /// No description provided for @eyedropperFromImage.
  ///
  /// In en, this message translates to:
  /// **'Pick a color from an image'**
  String get eyedropperFromImage;

  /// No description provided for @useColor.
  ///
  /// In en, this message translates to:
  /// **'Use color'**
  String get useColor;

  /// No description provided for @colorSpectrum.
  ///
  /// In en, this message translates to:
  /// **'Spectrum'**
  String get colorSpectrum;

  /// No description provided for @colorSwatches.
  ///
  /// In en, this message translates to:
  /// **'Swatches'**
  String get colorSwatches;

  /// No description provided for @recentColors.
  ///
  /// In en, this message translates to:
  /// **'Recent colors'**
  String get recentColors;

  /// No description provided for @savedColors.
  ///
  /// In en, this message translates to:
  /// **'Saved colors'**
  String get savedColors;

  /// No description provided for @saveColor.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get saveColor;

  /// No description provided for @savedColorsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Save colors you use often. Long-press a saved color to remove it.'**
  String get savedColorsEmpty;

  /// No description provided for @customColor.
  ///
  /// In en, this message translates to:
  /// **'Custom color'**
  String get customColor;

  /// No description provided for @toolCategoryCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get toolCategoryCreate;

  /// No description provided for @toolCreateDocument.
  ///
  /// In en, this message translates to:
  /// **'Create a document'**
  String get toolCreateDocument;

  /// No description provided for @toolCreateDocumentDesc.
  ///
  /// In en, this message translates to:
  /// **'Write an A4 document in Arabic or English and export it as PDF'**
  String get toolCreateDocumentDesc;

  /// No description provided for @newDocument.
  ///
  /// In en, this message translates to:
  /// **'New document'**
  String get newDocument;

  /// No description provided for @untitledDocument.
  ///
  /// In en, this message translates to:
  /// **'Untitled document'**
  String get untitledDocument;

  /// No description provided for @documentsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No documents yet. Create one to write a letter, report or CV and export it as a PDF.'**
  String get documentsEmpty;

  /// No description provided for @deleteDocumentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this document?'**
  String get deleteDocumentConfirm;

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @exportPdf.
  ///
  /// In en, this message translates to:
  /// **'Export PDF'**
  String get exportPdf;

  /// No description provided for @preview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get preview;

  /// No description provided for @saveToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Save to library'**
  String get saveToLibrary;

  /// No description provided for @rendering.
  ///
  /// In en, this message translates to:
  /// **'Creating PDF…'**
  String get rendering;

  /// No description provided for @pageSetup.
  ///
  /// In en, this message translates to:
  /// **'Page setup'**
  String get pageSetup;

  /// No description provided for @pageSizeA4.
  ///
  /// In en, this message translates to:
  /// **'A4 · 210 × 297 mm'**
  String get pageSizeA4;

  /// No description provided for @marginTopBottom.
  ///
  /// In en, this message translates to:
  /// **'Top/bottom margin'**
  String get marginTopBottom;

  /// No description provided for @marginSides.
  ///
  /// In en, this message translates to:
  /// **'Side margins'**
  String get marginSides;

  /// No description provided for @lineSpacing.
  ///
  /// In en, this message translates to:
  /// **'Line spacing'**
  String get lineSpacing;

  /// No description provided for @defaultDirection.
  ///
  /// In en, this message translates to:
  /// **'Default text direction'**
  String get defaultDirection;

  /// No description provided for @docTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get docTitleHint;

  /// No description provided for @docBodyHint.
  ///
  /// In en, this message translates to:
  /// **'Start writing…'**
  String get docBodyHint;

  /// No description provided for @paragraph.
  ///
  /// In en, this message translates to:
  /// **'Paragraph'**
  String get paragraph;

  /// No description provided for @heading1.
  ///
  /// In en, this message translates to:
  /// **'Heading 1'**
  String get heading1;

  /// No description provided for @heading2.
  ///
  /// In en, this message translates to:
  /// **'Heading 2'**
  String get heading2;

  /// No description provided for @heading3.
  ///
  /// In en, this message translates to:
  /// **'Heading 3'**
  String get heading3;

  /// No description provided for @quote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get quote;

  /// No description provided for @bulletList.
  ///
  /// In en, this message translates to:
  /// **'Bulleted list'**
  String get bulletList;

  /// No description provided for @numberedList.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get numberedList;

  /// No description provided for @blockStyle.
  ///
  /// In en, this message translates to:
  /// **'Paragraph style'**
  String get blockStyle;

  /// No description provided for @italic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get italic;

  /// No description provided for @textColor.
  ///
  /// In en, this message translates to:
  /// **'Text color'**
  String get textColor;

  /// No description provided for @highlightColor.
  ///
  /// In en, this message translates to:
  /// **'Highlight color'**
  String get highlightColor;

  /// No description provided for @chooseColor.
  ///
  /// In en, this message translates to:
  /// **'Choose color…'**
  String get chooseColor;

  /// No description provided for @removeHighlight.
  ///
  /// In en, this message translates to:
  /// **'Remove highlight'**
  String get removeHighlight;

  /// No description provided for @clearFormatting.
  ///
  /// In en, this message translates to:
  /// **'Clear formatting'**
  String get clearFormatting;

  /// No description provided for @alignJustify.
  ///
  /// In en, this message translates to:
  /// **'Justify'**
  String get alignJustify;

  /// No description provided for @insert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get insert;

  /// No description provided for @divider.
  ///
  /// In en, this message translates to:
  /// **'Divider'**
  String get divider;

  /// No description provided for @pageBreak.
  ///
  /// In en, this message translates to:
  /// **'Page break'**
  String get pageBreak;

  /// No description provided for @moveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get moveUp;

  /// No description provided for @moveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get moveDown;

  /// No description provided for @deleteBlock.
  ///
  /// In en, this message translates to:
  /// **'Delete block'**
  String get deleteBlock;

  /// No description provided for @smaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get smaller;

  /// No description provided for @larger.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get larger;

  /// No description provided for @printLayout.
  ///
  /// In en, this message translates to:
  /// **'Print layout (A4)'**
  String get printLayout;

  /// No description provided for @layers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get layers;

  /// No description provided for @addLayer.
  ///
  /// In en, this message translates to:
  /// **'Add layer'**
  String get addLayer;

  /// No description provided for @layerDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Layer'**
  String get layerDefaultName;

  /// No description provided for @renameLayer.
  ///
  /// In en, this message translates to:
  /// **'Rename layer'**
  String get renameLayer;

  /// No description provided for @mergeDown.
  ///
  /// In en, this message translates to:
  /// **'Merge down'**
  String get mergeDown;

  /// No description provided for @deleteLayer.
  ///
  /// In en, this message translates to:
  /// **'Delete layer'**
  String get deleteLayer;

  /// No description provided for @deleteLayerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this layer and everything on it?'**
  String get deleteLayerConfirm;

  /// No description provided for @showLayer.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showLayer;

  /// No description provided for @hideLayer.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideLayer;

  /// No description provided for @lockLayer.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get lockLayer;

  /// No description provided for @unlockLayer.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlockLayer;

  /// No description provided for @layerLocked.
  ///
  /// In en, this message translates to:
  /// **'The active layer is locked or hidden'**
  String get layerLocked;

  /// No description provided for @moveToLayer.
  ///
  /// In en, this message translates to:
  /// **'Move to layer'**
  String get moveToLayer;

  /// No description provided for @activeLayer.
  ///
  /// In en, this message translates to:
  /// **'Active layer'**
  String get activeLayer;

  /// No description provided for @layersHint.
  ///
  /// In en, this message translates to:
  /// **'Edits stay separate from the PDF until you save. Drag to reorder layers.'**
  String get layersHint;

  /// No description provided for @editsRestored.
  ///
  /// In en, this message translates to:
  /// **'Your previous edits were restored'**
  String get editsRestored;

  /// No description provided for @discardEdits.
  ///
  /// In en, this message translates to:
  /// **'Discard all edits'**
  String get discardEdits;

  /// No description provided for @discardEditsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remove all layers and edits for this file? The PDF itself is not changed.'**
  String get discardEditsConfirm;

  /// No description provided for @keepEditable.
  ///
  /// In en, this message translates to:
  /// **'Edits stay saved and editable'**
  String get keepEditable;

  /// No description provided for @toolMarker.
  ///
  /// In en, this message translates to:
  /// **'Marker'**
  String get toolMarker;

  /// No description provided for @toolShape.
  ///
  /// In en, this message translates to:
  /// **'Shapes'**
  String get toolShape;

  /// No description provided for @shapeRect.
  ///
  /// In en, this message translates to:
  /// **'Rectangle'**
  String get shapeRect;

  /// No description provided for @shapeEllipse.
  ///
  /// In en, this message translates to:
  /// **'Ellipse'**
  String get shapeEllipse;

  /// No description provided for @shapeLine.
  ///
  /// In en, this message translates to:
  /// **'Line'**
  String get shapeLine;

  /// No description provided for @shapeArrow.
  ///
  /// In en, this message translates to:
  /// **'Arrow'**
  String get shapeArrow;

  /// No description provided for @fill.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get fill;

  /// No description provided for @noFill.
  ///
  /// In en, this message translates to:
  /// **'No fill'**
  String get noFill;

  /// No description provided for @lineColor.
  ///
  /// In en, this message translates to:
  /// **'Line color'**
  String get lineColor;

  /// No description provided for @dashed.
  ///
  /// In en, this message translates to:
  /// **'Dashed'**
  String get dashed;

  /// No description provided for @eraserObject.
  ///
  /// In en, this message translates to:
  /// **'Whole object'**
  String get eraserObject;

  /// No description provided for @eraserPartial.
  ///
  /// In en, this message translates to:
  /// **'Partial'**
  String get eraserPartial;

  /// No description provided for @eraserSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get eraserSize;

  /// No description provided for @bringToFront.
  ///
  /// In en, this message translates to:
  /// **'Bring to front'**
  String get bringToFront;

  /// No description provided for @sendToBack.
  ///
  /// In en, this message translates to:
  /// **'Send to back'**
  String get sendToBack;

  /// No description provided for @editImage.
  ///
  /// In en, this message translates to:
  /// **'Edit image'**
  String get editImage;

  /// No description provided for @crop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get crop;

  /// No description provided for @perspective.
  ///
  /// In en, this message translates to:
  /// **'Perspective'**
  String get perspective;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @filterOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get filterOriginal;

  /// No description provided for @filterGray.
  ///
  /// In en, this message translates to:
  /// **'Grayscale'**
  String get filterGray;

  /// No description provided for @filterDocument.
  ///
  /// In en, this message translates to:
  /// **'Document'**
  String get filterDocument;

  /// No description provided for @aspectFree.
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get aspectFree;

  /// No description provided for @reset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get reset;

  /// No description provided for @perspectiveHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the four corners onto the edges of the document'**
  String get perspectiveHint;

  /// No description provided for @cropHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the corners or edges to crop'**
  String get cropHint;

  /// No description provided for @insertBlankPage.
  ///
  /// In en, this message translates to:
  /// **'Insert blank page'**
  String get insertBlankPage;

  /// No description provided for @addPagesFromFile.
  ///
  /// In en, this message translates to:
  /// **'Add pages from a file'**
  String get addPagesFromFile;

  /// No description provided for @cropPage.
  ///
  /// In en, this message translates to:
  /// **'Crop page'**
  String get cropPage;

  /// No description provided for @removeCrop.
  ///
  /// In en, this message translates to:
  /// **'Remove crop'**
  String get removeCrop;

  /// No description provided for @applyToSelected.
  ///
  /// In en, this message translates to:
  /// **'Apply to all selected pages'**
  String get applyToSelected;

  /// No description provided for @organizeHint2.
  ///
  /// In en, this message translates to:
  /// **'Tap to select. Long-press and drag to move; selected pages move together.'**
  String get organizeHint2;

  /// No description provided for @selectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectedCount(int count);

  /// No description provided for @blankPage.
  ///
  /// In en, this message translates to:
  /// **'Blank page'**
  String get blankPage;

  /// No description provided for @clearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get clearSelection;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreActions;

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Empty} =1{1 item} other{{count} items}}'**
  String itemsCount(int count);

  /// No description provided for @pageOrientation.
  ///
  /// In en, this message translates to:
  /// **'Orientation'**
  String get pageOrientation;

  /// No description provided for @portrait.
  ///
  /// In en, this message translates to:
  /// **'Portrait'**
  String get portrait;

  /// No description provided for @landscape.
  ///
  /// In en, this message translates to:
  /// **'Landscape'**
  String get landscape;

  /// No description provided for @margins.
  ///
  /// In en, this message translates to:
  /// **'Margins'**
  String get margins;

  /// No description provided for @marginNarrow.
  ///
  /// In en, this message translates to:
  /// **'Narrow'**
  String get marginNarrow;

  /// No description provided for @marginNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get marginNormal;

  /// No description provided for @marginWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get marginWide;

  /// No description provided for @marginCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get marginCustom;

  /// No description provided for @a4Details.
  ///
  /// In en, this message translates to:
  /// **'A4 · {mm} mm · {pt} pt'**
  String a4Details(String mm, String pt);

  /// No description provided for @exportImages300.
  ///
  /// In en, this message translates to:
  /// **'Export as PNG images ({dpi})'**
  String exportImages300(String dpi);

  /// No description provided for @imagesExportedSize.
  ///
  /// In en, this message translates to:
  /// **'{count} images · {size} px each'**
  String imagesExportedSize(int count, String size);

  /// No description provided for @switchToRtl.
  ///
  /// In en, this message translates to:
  /// **'Switch paragraph to Arabic (right-to-left)'**
  String get switchToRtl;

  /// No description provided for @switchToLtr.
  ///
  /// In en, this message translates to:
  /// **'Switch paragraph to English (left-to-right)'**
  String get switchToLtr;

  /// No description provided for @addFonts.
  ///
  /// In en, this message translates to:
  /// **'Add fonts…'**
  String get addFonts;

  /// No description provided for @insertSignature.
  ///
  /// In en, this message translates to:
  /// **'Handwritten signature'**
  String get insertSignature;

  /// No description provided for @printPreviewInfo.
  ///
  /// In en, this message translates to:
  /// **'{pages} · {size}'**
  String printPreviewInfo(String pages, String size);

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @blendMode.
  ///
  /// In en, this message translates to:
  /// **'Blend mode'**
  String get blendMode;

  /// No description provided for @blendNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get blendNormal;

  /// No description provided for @blendMultiply.
  ///
  /// In en, this message translates to:
  /// **'Multiply'**
  String get blendMultiply;

  /// No description provided for @blendScreen.
  ///
  /// In en, this message translates to:
  /// **'Screen'**
  String get blendScreen;

  /// No description provided for @blendOverlay.
  ///
  /// In en, this message translates to:
  /// **'Overlay'**
  String get blendOverlay;

  /// No description provided for @blendDarken.
  ///
  /// In en, this message translates to:
  /// **'Darken'**
  String get blendDarken;

  /// No description provided for @blendLighten.
  ///
  /// In en, this message translates to:
  /// **'Lighten'**
  String get blendLighten;

  /// No description provided for @blendColorDodge.
  ///
  /// In en, this message translates to:
  /// **'Color dodge'**
  String get blendColorDodge;

  /// No description provided for @blendColorBurn.
  ///
  /// In en, this message translates to:
  /// **'Color burn'**
  String get blendColorBurn;

  /// No description provided for @blendHardLight.
  ///
  /// In en, this message translates to:
  /// **'Hard light'**
  String get blendHardLight;

  /// No description provided for @blendSoftLight.
  ///
  /// In en, this message translates to:
  /// **'Soft light'**
  String get blendSoftLight;

  /// No description provided for @blendDifference.
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get blendDifference;

  /// No description provided for @blendExclusion.
  ///
  /// In en, this message translates to:
  /// **'Exclusion'**
  String get blendExclusion;

  /// No description provided for @stepForward.
  ///
  /// In en, this message translates to:
  /// **'Bring forward'**
  String get stepForward;

  /// No description provided for @stepBackward.
  ///
  /// In en, this message translates to:
  /// **'Send backward'**
  String get stepBackward;

  /// No description provided for @textStyle.
  ///
  /// In en, this message translates to:
  /// **'Text style'**
  String get textStyle;

  /// No description provided for @letterSpacing.
  ///
  /// In en, this message translates to:
  /// **'Letter spacing'**
  String get letterSpacing;

  /// No description provided for @letterSpacingHint.
  ///
  /// In en, this message translates to:
  /// **'Large letter spacing can separate joined Arabic letters.'**
  String get letterSpacingHint;

  /// No description provided for @shadow.
  ///
  /// In en, this message translates to:
  /// **'Shadow'**
  String get shadow;

  /// No description provided for @shadowOffset.
  ///
  /// In en, this message translates to:
  /// **'Shadow offset'**
  String get shadowOffset;

  /// No description provided for @brushPressure.
  ///
  /// In en, this message translates to:
  /// **'Pressure brush'**
  String get brushPressure;

  /// No description provided for @brushPressureHint.
  ///
  /// In en, this message translates to:
  /// **'Width follows stylus pressure, or drawing speed with a finger.'**
  String get brushPressureHint;

  /// No description provided for @stylusOnly.
  ///
  /// In en, this message translates to:
  /// **'Stylus only (fingers pan)'**
  String get stylusOnly;

  /// No description provided for @straightenLines.
  ///
  /// In en, this message translates to:
  /// **'Straighten lines'**
  String get straightenLines;

  /// No description provided for @toolMarkup.
  ///
  /// In en, this message translates to:
  /// **'Mark text'**
  String get toolMarkup;

  /// No description provided for @toolStamp.
  ///
  /// In en, this message translates to:
  /// **'Stamp'**
  String get toolStamp;

  /// No description provided for @addStamp.
  ///
  /// In en, this message translates to:
  /// **'Add stamp'**
  String get addStamp;

  /// No description provided for @stampPresets.
  ///
  /// In en, this message translates to:
  /// **'Ready stamps'**
  String get stampPresets;

  /// No description provided for @stampCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom text'**
  String get stampCustom;

  /// No description provided for @stampDate.
  ///
  /// In en, this message translates to:
  /// **'Add today\'s date'**
  String get stampDate;

  /// No description provided for @layerItems.
  ///
  /// In en, this message translates to:
  /// **'Items of this layer on this page'**
  String get layerItems;

  /// No description provided for @noLayerItems.
  ///
  /// In en, this message translates to:
  /// **'No items on this page.'**
  String get noLayerItems;

  /// No description provided for @itemsMoreTools.
  ///
  /// In en, this message translates to:
  /// **'More tools'**
  String get itemsMoreTools;

  /// No description provided for @adjust.
  ///
  /// In en, this message translates to:
  /// **'Adjust'**
  String get adjust;

  /// No description provided for @brightness.
  ///
  /// In en, this message translates to:
  /// **'Brightness'**
  String get brightness;

  /// No description provided for @contrast.
  ///
  /// In en, this message translates to:
  /// **'Contrast'**
  String get contrast;

  /// No description provided for @saturation.
  ///
  /// In en, this message translates to:
  /// **'Saturation'**
  String get saturation;

  /// No description provided for @aspectCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get aspectCustom;

  /// No description provided for @aspectCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom ratio'**
  String get aspectCustomTitle;

  /// No description provided for @ratioWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get ratioWidth;

  /// No description provided for @ratioHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get ratioHeight;

  /// No description provided for @blankCanvas.
  ///
  /// In en, this message translates to:
  /// **'Blank canvas'**
  String get blankCanvas;

  /// No description provided for @blankCanvasHint.
  ///
  /// In en, this message translates to:
  /// **'Start a design from scratch on an empty page of any size.'**
  String get blankCanvasHint;

  /// No description provided for @canvasSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get canvasSize;

  /// No description provided for @canvasSquare.
  ///
  /// In en, this message translates to:
  /// **'Square'**
  String get canvasSquare;

  /// No description provided for @canvasStory.
  ///
  /// In en, this message translates to:
  /// **'Story 9:16'**
  String get canvasStory;

  /// No description provided for @canvasSlide.
  ///
  /// In en, this message translates to:
  /// **'Slide 16:9'**
  String get canvasSlide;

  /// No description provided for @canvasCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom size'**
  String get canvasCustom;

  /// No description provided for @canvasUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get canvasUnit;

  /// No description provided for @unitMm.
  ///
  /// In en, this message translates to:
  /// **'mm'**
  String get unitMm;

  /// No description provided for @unitPx.
  ///
  /// In en, this message translates to:
  /// **'px'**
  String get unitPx;

  /// No description provided for @unitPt.
  ///
  /// In en, this message translates to:
  /// **'pt'**
  String get unitPt;

  /// No description provided for @backgroundColor.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get backgroundColor;

  /// No description provided for @pagesCount.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pagesCount;

  /// No description provided for @createCanvas.
  ///
  /// In en, this message translates to:
  /// **'Create and design'**
  String get createCanvas;

  /// No description provided for @canvasFileName.
  ///
  /// In en, this message translates to:
  /// **'Canvas'**
  String get canvasFileName;

  /// No description provided for @addBlankPageEnd.
  ///
  /// In en, this message translates to:
  /// **'Add a blank page at the end'**
  String get addBlankPageEnd;

  /// No description provided for @pageAdded.
  ///
  /// In en, this message translates to:
  /// **'Page added'**
  String get pageAdded;

  /// No description provided for @perspectivePage.
  ///
  /// In en, this message translates to:
  /// **'Straighten page (perspective)'**
  String get perspectivePage;

  /// No description provided for @exportOptions.
  ///
  /// In en, this message translates to:
  /// **'Export…'**
  String get exportOptions;

  /// No description provided for @exportTitle.
  ///
  /// In en, this message translates to:
  /// **'Export options'**
  String get exportTitle;

  /// No description provided for @exportPdfPrint.
  ///
  /// In en, this message translates to:
  /// **'PDF for print'**
  String get exportPdfPrint;

  /// No description provided for @exportPdfPrintDesc.
  ///
  /// In en, this message translates to:
  /// **'Full quality, text and vectors kept.'**
  String get exportPdfPrintDesc;

  /// No description provided for @exportPdfWeb.
  ///
  /// In en, this message translates to:
  /// **'PDF for web'**
  String get exportPdfWeb;

  /// No description provided for @exportPdfWebDesc.
  ///
  /// In en, this message translates to:
  /// **'Smallest size: pages become compressed images.'**
  String get exportPdfWebDesc;

  /// No description provided for @exportPng.
  ///
  /// In en, this message translates to:
  /// **'PNG images'**
  String get exportPng;

  /// No description provided for @exportPngDesc.
  ///
  /// In en, this message translates to:
  /// **'Lossless, sharp text.'**
  String get exportPngDesc;

  /// No description provided for @exportJpg.
  ///
  /// In en, this message translates to:
  /// **'JPG images'**
  String get exportJpg;

  /// No description provided for @exportJpgDesc.
  ///
  /// In en, this message translates to:
  /// **'Smaller files for sharing.'**
  String get exportJpgDesc;

  /// No description provided for @webQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get webQuality;

  /// No description provided for @exportPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get exportPages;

  /// No description provided for @pagesAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get pagesAll;

  /// No description provided for @pagesCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current page'**
  String get pagesCurrent;

  /// No description provided for @pagesRange.
  ///
  /// In en, this message translates to:
  /// **'Range'**
  String get pagesRange;

  /// No description provided for @pagesRangeHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. 1-3, 5'**
  String get pagesRangeHint;

  /// No description provided for @invalidPageRange.
  ///
  /// In en, this message translates to:
  /// **'Invalid page range'**
  String get invalidPageRange;

  /// No description provided for @exportAction.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportAction;

  /// No description provided for @exportedFile.
  ///
  /// In en, this message translates to:
  /// **'Exported: {size}'**
  String exportedFile(String size);

  /// No description provided for @actionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get actionCopy;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get copied;

  /// No description provided for @colorBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get colorBlack;

  /// No description provided for @colorWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get colorWhite;

  /// No description provided for @toolOcrDesc.
  ///
  /// In en, this message translates to:
  /// **'Offline Arabic & English text recognition'**
  String get toolOcrDesc;

  /// No description provided for @ocrChoosePage.
  ///
  /// In en, this message translates to:
  /// **'Page number'**
  String get ocrChoosePage;

  /// No description provided for @ocrRunning.
  ///
  /// In en, this message translates to:
  /// **'Recognizing text on the device…'**
  String get ocrRunning;

  /// No description provided for @ocrNoText.
  ///
  /// In en, this message translates to:
  /// **'No text was found. Try cropping or straightening the image.'**
  String get ocrNoText;

  /// No description provided for @ocrDocTitle.
  ///
  /// In en, this message translates to:
  /// **'Scanned text'**
  String get ocrDocTitle;

  /// No description provided for @ocrLayerName.
  ///
  /// In en, this message translates to:
  /// **'Scanned text'**
  String get ocrLayerName;

  /// No description provided for @ocrOfflineNote.
  ///
  /// In en, this message translates to:
  /// **'Runs on your device — after a one-time language download, no internet needed. No cloud, no AI writing.'**
  String get ocrOfflineNote;

  /// No description provided for @ocrSource.
  ///
  /// In en, this message translates to:
  /// **'Scanned image'**
  String get ocrSource;

  /// No description provided for @ocrFromGallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get ocrFromGallery;

  /// No description provided for @ocrFromCamera.
  ///
  /// In en, this message translates to:
  /// **'Camera'**
  String get ocrFromCamera;

  /// No description provided for @ocrFromPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF page'**
  String get ocrFromPdf;

  /// No description provided for @ocrCropImage.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get ocrCropImage;

  /// No description provided for @ocrStraighten.
  ///
  /// In en, this message translates to:
  /// **'Straighten (4 corners)'**
  String get ocrStraighten;

  /// No description provided for @ocrLanguage.
  ///
  /// In en, this message translates to:
  /// **'Text language'**
  String get ocrLanguage;

  /// No description provided for @ocrLangArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get ocrLangArabic;

  /// No description provided for @ocrLangEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get ocrLangEnglish;

  /// No description provided for @ocrLangBoth.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get ocrLangBoth;

  /// No description provided for @ocrSingleBlock.
  ///
  /// In en, this message translates to:
  /// **'Single text block'**
  String get ocrSingleBlock;

  /// No description provided for @ocrSingleBlockDesc.
  ///
  /// In en, this message translates to:
  /// **'For a cropped paragraph or one column'**
  String get ocrSingleBlockDesc;

  /// No description provided for @ocrExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract text'**
  String get ocrExtract;

  /// No description provided for @ocrResult.
  ///
  /// In en, this message translates to:
  /// **'Raw text (editable)'**
  String get ocrResult;

  /// No description provided for @ocrConfidence.
  ///
  /// In en, this message translates to:
  /// **'Confidence {value}'**
  String ocrConfidence(String value);

  /// No description provided for @ocrReviewHint.
  ///
  /// In en, this message translates to:
  /// **'Recognition is never perfect: review and correct the text by hand.'**
  String get ocrReviewHint;

  /// No description provided for @ocrToDocument.
  ///
  /// In en, this message translates to:
  /// **'To A4 document'**
  String get ocrToDocument;

  /// No description provided for @ocrToPdfPage.
  ///
  /// In en, this message translates to:
  /// **'To PDF page'**
  String get ocrToPdfPage;

  /// No description provided for @toolRedact.
  ///
  /// In en, this message translates to:
  /// **'Redact'**
  String get toolRedact;

  /// No description provided for @redactHint.
  ///
  /// In en, this message translates to:
  /// **'Drag over text or images to hide them permanently'**
  String get redactHint;

  /// No description provided for @redactConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply redaction?'**
  String get redactConfirmTitle;

  /// No description provided for @redactConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Pages {pages} will be flattened into images so the hidden content is permanently removed and cannot be selected or copied. Text on those pages will no longer be selectable.'**
  String redactConfirmBody(String pages);

  /// No description provided for @redactApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get redactApply;

  /// No description provided for @toolTemplates.
  ///
  /// In en, this message translates to:
  /// **'Design templates'**
  String get toolTemplates;

  /// No description provided for @toolTemplatesDesc.
  ///
  /// In en, this message translates to:
  /// **'Invoice, report, contract, letter, card, poster'**
  String get toolTemplatesDesc;

  /// No description provided for @tplIntro.
  ///
  /// In en, this message translates to:
  /// **'Pick a template: it opens in the layers studio where every text, logo, color and shape can be moved, edited and exported as PDF. The sample text is only a guide — replace it with your own.'**
  String get tplIntro;

  /// No description provided for @tplInvoice.
  ///
  /// In en, this message translates to:
  /// **'Invoice'**
  String get tplInvoice;

  /// No description provided for @tplInvoiceDesc.
  ///
  /// In en, this message translates to:
  /// **'Items table, totals and payment details'**
  String get tplInvoiceDesc;

  /// No description provided for @tplQuote.
  ///
  /// In en, this message translates to:
  /// **'Quotation / proposal'**
  String get tplQuote;

  /// No description provided for @tplQuoteDesc.
  ///
  /// In en, this message translates to:
  /// **'Priced offer with validity and terms'**
  String get tplQuoteDesc;

  /// No description provided for @tplReport.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get tplReport;

  /// No description provided for @tplReportDesc.
  ///
  /// In en, this message translates to:
  /// **'Cover page and structured sections'**
  String get tplReportDesc;

  /// No description provided for @tplContract.
  ///
  /// In en, this message translates to:
  /// **'Contract'**
  String get tplContract;

  /// No description provided for @tplContractDesc.
  ///
  /// In en, this message translates to:
  /// **'Parties, clauses and signature blocks'**
  String get tplContractDesc;

  /// No description provided for @tplLetter.
  ///
  /// In en, this message translates to:
  /// **'Formal letter'**
  String get tplLetter;

  /// No description provided for @tplLetterDesc.
  ///
  /// In en, this message translates to:
  /// **'Letterhead, subject, body and signature'**
  String get tplLetterDesc;

  /// No description provided for @tplBusinessCard.
  ///
  /// In en, this message translates to:
  /// **'Business card'**
  String get tplBusinessCard;

  /// No description provided for @tplBusinessCardDesc.
  ///
  /// In en, this message translates to:
  /// **'85 × 55 mm, front and back'**
  String get tplBusinessCardDesc;

  /// No description provided for @tplPoster.
  ///
  /// In en, this message translates to:
  /// **'Poster'**
  String get tplPoster;

  /// No description provided for @tplPosterDesc.
  ///
  /// In en, this message translates to:
  /// **'A3 event or announcement poster'**
  String get tplPosterDesc;

  /// No description provided for @tplLayerBackground.
  ///
  /// In en, this message translates to:
  /// **'Background & shapes'**
  String get tplLayerBackground;

  /// No description provided for @tplLayerContent.
  ///
  /// In en, this message translates to:
  /// **'Text & logo'**
  String get tplLayerContent;

  /// No description provided for @tplHeadingFont.
  ///
  /// In en, this message translates to:
  /// **'Headings font'**
  String get tplHeadingFont;

  /// No description provided for @tplBodyFont.
  ///
  /// In en, this message translates to:
  /// **'Body font'**
  String get tplBodyFont;

  /// No description provided for @tplOpenInStudio.
  ///
  /// In en, this message translates to:
  /// **'Open in studio'**
  String get tplOpenInStudio;

  /// No description provided for @tplContentLanguage.
  ///
  /// In en, this message translates to:
  /// **'Content language'**
  String get tplContentLanguage;

  /// No description provided for @tplArabicRtl.
  ///
  /// In en, this message translates to:
  /// **'Arabic (RTL)'**
  String get tplArabicRtl;

  /// No description provided for @tplEnglishLtr.
  ///
  /// In en, this message translates to:
  /// **'English (LTR)'**
  String get tplEnglishLtr;

  /// No description provided for @tplAccent.
  ///
  /// In en, this message translates to:
  /// **'Main color'**
  String get tplAccent;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// No description provided for @toolCvDesc.
  ///
  /// In en, this message translates to:
  /// **'ATS-friendly CV builder, written by hand'**
  String get toolCvDesc;

  /// No description provided for @cvDefaultName.
  ///
  /// In en, this message translates to:
  /// **'CV'**
  String get cvDefaultName;

  /// No description provided for @cvNew.
  ///
  /// In en, this message translates to:
  /// **'New CV'**
  String get cvNew;

  /// No description provided for @cvEmpty.
  ///
  /// In en, this message translates to:
  /// **'No CVs yet. Create one: pick a layout and a field, then write your own details. Everything stays on your device.'**
  String get cvEmpty;

  /// No description provided for @cvDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this CV?'**
  String get cvDeleteConfirm;

  /// No description provided for @cvTemplate.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get cvTemplate;

  /// No description provided for @cvSector.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get cvSector;

  /// No description provided for @cvStartWithSample.
  ///
  /// In en, this message translates to:
  /// **'Start with guide content'**
  String get cvStartWithSample;

  /// No description provided for @cvSampleNote.
  ///
  /// In en, this message translates to:
  /// **'Simple sample text that shows what goes where — replace or clear it. No AI writing.'**
  String get cvSampleNote;

  /// No description provided for @cvCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get cvCreate;

  /// No description provided for @cvTplChronological.
  ///
  /// In en, this message translates to:
  /// **'Reverse-chronological'**
  String get cvTplChronological;

  /// No description provided for @cvTplChronologicalDesc.
  ///
  /// In en, this message translates to:
  /// **'Latest job first — the most common layout'**
  String get cvTplChronologicalDesc;

  /// No description provided for @cvTplFunctional.
  ///
  /// In en, this message translates to:
  /// **'Functional'**
  String get cvTplFunctional;

  /// No description provided for @cvTplFunctionalDesc.
  ///
  /// In en, this message translates to:
  /// **'Skills and achievements first; roles listed briefly'**
  String get cvTplFunctionalDesc;

  /// No description provided for @cvTplHybrid.
  ///
  /// In en, this message translates to:
  /// **'Hybrid'**
  String get cvTplHybrid;

  /// No description provided for @cvTplHybridDesc.
  ///
  /// In en, this message translates to:
  /// **'Core skills summary, then detailed experience'**
  String get cvTplHybridDesc;

  /// No description provided for @cvTplAcademic.
  ///
  /// In en, this message translates to:
  /// **'Academic / Biodata'**
  String get cvTplAcademic;

  /// No description provided for @cvTplAcademicDesc.
  ///
  /// In en, this message translates to:
  /// **'Personal details and education first, centered header'**
  String get cvTplAcademicDesc;

  /// No description provided for @cvSectorTech.
  ///
  /// In en, this message translates to:
  /// **'Technology'**
  String get cvSectorTech;

  /// No description provided for @cvSectorEngineering.
  ///
  /// In en, this message translates to:
  /// **'Engineering'**
  String get cvSectorEngineering;

  /// No description provided for @cvSectorManagement.
  ///
  /// In en, this message translates to:
  /// **'Management'**
  String get cvSectorManagement;

  /// No description provided for @cvSectorFinance.
  ///
  /// In en, this message translates to:
  /// **'Finance'**
  String get cvSectorFinance;

  /// No description provided for @cvSectorHealth.
  ///
  /// In en, this message translates to:
  /// **'Healthcare'**
  String get cvSectorHealth;

  /// No description provided for @cvSectorEducation.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get cvSectorEducation;

  /// No description provided for @cvSectorSales.
  ///
  /// In en, this message translates to:
  /// **'Sales'**
  String get cvSectorSales;

  /// No description provided for @cvSectorFreelance.
  ///
  /// In en, this message translates to:
  /// **'Freelance'**
  String get cvSectorFreelance;

  /// No description provided for @cvSecObjective.
  ///
  /// In en, this message translates to:
  /// **'Summary / objective'**
  String get cvSecObjective;

  /// No description provided for @cvSecPersonal.
  ///
  /// In en, this message translates to:
  /// **'Personal details'**
  String get cvSecPersonal;

  /// No description provided for @cvSecExperience.
  ///
  /// In en, this message translates to:
  /// **'Experience'**
  String get cvSecExperience;

  /// No description provided for @cvSecEducation.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get cvSecEducation;

  /// No description provided for @cvSecProjects.
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get cvSecProjects;

  /// No description provided for @cvSecSkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get cvSecSkills;

  /// No description provided for @cvSecCertificates.
  ///
  /// In en, this message translates to:
  /// **'Certificates'**
  String get cvSecCertificates;

  /// No description provided for @cvSecLanguages.
  ///
  /// In en, this message translates to:
  /// **'Languages'**
  String get cvSecLanguages;

  /// No description provided for @cvSecAchievements.
  ///
  /// In en, this message translates to:
  /// **'Achievements'**
  String get cvSecAchievements;

  /// No description provided for @cvSecHobbies.
  ///
  /// In en, this message translates to:
  /// **'Hobbies & interests'**
  String get cvSecHobbies;

  /// No description provided for @cvTabContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get cvTabContent;

  /// No description provided for @cvTabDesign.
  ///
  /// In en, this message translates to:
  /// **'Design'**
  String get cvTabDesign;

  /// No description provided for @cvTabLetter.
  ///
  /// In en, this message translates to:
  /// **'Cover letter'**
  String get cvTabLetter;

  /// No description provided for @cvTabPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get cvTabPreview;

  /// No description provided for @cvTabCv.
  ///
  /// In en, this message translates to:
  /// **'CV'**
  String get cvTabCv;

  /// No description provided for @cvExportCv.
  ///
  /// In en, this message translates to:
  /// **'Export / print CV'**
  String get cvExportCv;

  /// No description provided for @cvExportLetter.
  ///
  /// In en, this message translates to:
  /// **'Export / print cover letter'**
  String get cvExportLetter;

  /// No description provided for @cvExportHint.
  ///
  /// In en, this message translates to:
  /// **'A4 PDF, JPEG/PNG, print or share'**
  String get cvExportHint;

  /// No description provided for @cvExportPrint.
  ///
  /// In en, this message translates to:
  /// **'Export, print, share'**
  String get cvExportPrint;

  /// No description provided for @cvClearContent.
  ///
  /// In en, this message translates to:
  /// **'Clear all content'**
  String get cvClearContent;

  /// No description provided for @cvClearContentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Every text field of the CV and cover letter will be emptied (design, photo and signature are kept).'**
  String get cvClearContentConfirm;

  /// No description provided for @cvClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get cvClear;

  /// No description provided for @cvLoadSample.
  ///
  /// In en, this message translates to:
  /// **'Load guide content for this field'**
  String get cvLoadSample;

  /// No description provided for @cvLoadSampleConfirm.
  ///
  /// In en, this message translates to:
  /// **'Your text will be replaced by the sample guide content.'**
  String get cvLoadSampleConfirm;

  /// No description provided for @cvManualNote.
  ///
  /// In en, this message translates to:
  /// **'You write everything. Sample text is only a guide.'**
  String get cvManualNote;

  /// No description provided for @cvPersonalInfo.
  ///
  /// In en, this message translates to:
  /// **'Name & contact'**
  String get cvPersonalInfo;

  /// No description provided for @cvPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get cvPhoto;

  /// No description provided for @cvRemovePhoto.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get cvRemovePhoto;

  /// No description provided for @cvSignature.
  ///
  /// In en, this message translates to:
  /// **'Signature'**
  String get cvSignature;

  /// No description provided for @cvChangeSignature.
  ///
  /// In en, this message translates to:
  /// **'Change signature'**
  String get cvChangeSignature;

  /// No description provided for @cvFullName.
  ///
  /// In en, this message translates to:
  /// **'Full name'**
  String get cvFullName;

  /// No description provided for @cvJobTitle.
  ///
  /// In en, this message translates to:
  /// **'Job title'**
  String get cvJobTitle;

  /// No description provided for @cvEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get cvEmail;

  /// No description provided for @cvPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get cvPhone;

  /// No description provided for @cvLocation.
  ///
  /// In en, this message translates to:
  /// **'City, country'**
  String get cvLocation;

  /// No description provided for @cvLinks.
  ///
  /// In en, this message translates to:
  /// **'Links (LinkedIn, website…)'**
  String get cvLinks;

  /// No description provided for @cvOnePerLine.
  ///
  /// In en, this message translates to:
  /// **'One item per line'**
  String get cvOnePerLine;

  /// No description provided for @cvLabelValueHint.
  ///
  /// In en, this message translates to:
  /// **'Label: value — one per line'**
  String get cvLabelValueHint;

  /// No description provided for @cvSkillsHint.
  ///
  /// In en, this message translates to:
  /// **'One skill per line, or Group: a, b, c'**
  String get cvSkillsHint;

  /// No description provided for @cvLanguagesHint.
  ///
  /// In en, this message translates to:
  /// **'Language — level, one per line'**
  String get cvLanguagesHint;

  /// No description provided for @cvHideSection.
  ///
  /// In en, this message translates to:
  /// **'Hide section'**
  String get cvHideSection;

  /// No description provided for @cvShowSection.
  ///
  /// In en, this message translates to:
  /// **'Show section'**
  String get cvShowSection;

  /// No description provided for @cvPeriod.
  ///
  /// In en, this message translates to:
  /// **'Period'**
  String get cvPeriod;

  /// No description provided for @cvPlace.
  ///
  /// In en, this message translates to:
  /// **'Place'**
  String get cvPlace;

  /// No description provided for @cvDetails.
  ///
  /// In en, this message translates to:
  /// **'Details / tasks'**
  String get cvDetails;

  /// No description provided for @cvAddEntry.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get cvAddEntry;

  /// No description provided for @cvRole.
  ///
  /// In en, this message translates to:
  /// **'Job title'**
  String get cvRole;

  /// No description provided for @cvCompany.
  ///
  /// In en, this message translates to:
  /// **'Company / employer'**
  String get cvCompany;

  /// No description provided for @cvDegree.
  ///
  /// In en, this message translates to:
  /// **'Degree / major'**
  String get cvDegree;

  /// No description provided for @cvInstitution.
  ///
  /// In en, this message translates to:
  /// **'University / school'**
  String get cvInstitution;

  /// No description provided for @cvProjectName.
  ///
  /// In en, this message translates to:
  /// **'Project name'**
  String get cvProjectName;

  /// No description provided for @cvProjectRole.
  ///
  /// In en, this message translates to:
  /// **'Role / tools'**
  String get cvProjectRole;

  /// No description provided for @cvCertificate.
  ///
  /// In en, this message translates to:
  /// **'Certificate / course'**
  String get cvCertificate;

  /// No description provided for @cvIssuer.
  ///
  /// In en, this message translates to:
  /// **'Issuer'**
  String get cvIssuer;

  /// No description provided for @cvMargins.
  ///
  /// In en, this message translates to:
  /// **'Margins'**
  String get cvMargins;

  /// No description provided for @cvOnePage.
  ///
  /// In en, this message translates to:
  /// **'Fit on one page'**
  String get cvOnePage;

  /// No description provided for @cvOnePageDesc.
  ///
  /// In en, this message translates to:
  /// **'Tightens sizes and spacing automatically'**
  String get cvOnePageDesc;

  /// No description provided for @cvShowPhoto.
  ///
  /// In en, this message translates to:
  /// **'Show photo'**
  String get cvShowPhoto;

  /// No description provided for @cvShowSignature.
  ///
  /// In en, this message translates to:
  /// **'Add signature'**
  String get cvShowSignature;

  /// No description provided for @cvLetterSameStyle.
  ///
  /// In en, this message translates to:
  /// **'Uses the same fonts, colors and header as your CV'**
  String get cvLetterSameStyle;

  /// No description provided for @cvLetterDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get cvLetterDate;

  /// No description provided for @cvLetterRecipient.
  ///
  /// In en, this message translates to:
  /// **'Recipient'**
  String get cvLetterRecipient;

  /// No description provided for @cvLetterSubject.
  ///
  /// In en, this message translates to:
  /// **'Subject'**
  String get cvLetterSubject;

  /// No description provided for @cvLetterGreeting.
  ///
  /// In en, this message translates to:
  /// **'Greeting'**
  String get cvLetterGreeting;

  /// No description provided for @cvLetterBody.
  ///
  /// In en, this message translates to:
  /// **'Letter text'**
  String get cvLetterBody;

  /// No description provided for @cvLetterBodyHint.
  ///
  /// In en, this message translates to:
  /// **'Leave an empty line between paragraphs'**
  String get cvLetterBodyHint;

  /// No description provided for @cvLetterClosing.
  ///
  /// In en, this message translates to:
  /// **'Closing'**
  String get cvLetterClosing;

  /// No description provided for @cvAtsNote.
  ///
  /// In en, this message translates to:
  /// **'ATS-friendly: one column, real selectable text'**
  String get cvAtsNote;

  /// No description provided for @replaceImage.
  ///
  /// In en, this message translates to:
  /// **'Replace image'**
  String get replaceImage;

  /// No description provided for @imageInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get imageInsert;

  /// No description provided for @imageLift.
  ///
  /// In en, this message translates to:
  /// **'Edit page image'**
  String get imageLift;

  /// No description provided for @imageInsertHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the page to add a picture'**
  String get imageInsertHint;

  /// No description provided for @imageLiftHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a box around a picture in the page to move, crop, adjust, replace or delete it'**
  String get imageLiftHint;

  /// No description provided for @imageLifted.
  ///
  /// In en, this message translates to:
  /// **'The picture is now editable. A cover box hides the original underneath.'**
  String get imageLifted;

  /// No description provided for @aboutNoAi.
  ///
  /// In en, this message translates to:
  /// **'Made for people who create by hand: no generative AI, no account, no required cloud service. Everything works offline; cloud backup is optional.'**
  String get aboutNoAi;

  /// No description provided for @aboutOcrEngine.
  ///
  /// In en, this message translates to:
  /// **'Text recognition: Tesseract OCR (Apache 2.0) on the device; language data from tessdata_fast, downloaded once'**
  String get aboutOcrEngine;

  /// No description provided for @cvTabLetterShort.
  ///
  /// In en, this message translates to:
  /// **'Letter'**
  String get cvTabLetterShort;

  /// No description provided for @tplResearchCover.
  ///
  /// In en, this message translates to:
  /// **'Research cover'**
  String get tplResearchCover;

  /// No description provided for @tplResearchCoverDesc.
  ///
  /// In en, this message translates to:
  /// **'University, title, student and supervisor'**
  String get tplResearchCoverDesc;

  /// No description provided for @tplWorksheet.
  ///
  /// In en, this message translates to:
  /// **'Worksheet / quiz'**
  String get tplWorksheet;

  /// No description provided for @tplWorksheetDesc.
  ///
  /// In en, this message translates to:
  /// **'Header, score box, MCQ, true/false, answers'**
  String get tplWorksheetDesc;

  /// No description provided for @tplTimetable.
  ///
  /// In en, this message translates to:
  /// **'Weekly timetable'**
  String get tplTimetable;

  /// No description provided for @tplTimetableDesc.
  ///
  /// In en, this message translates to:
  /// **'5 days × 7 periods with a break, landscape'**
  String get tplTimetableDesc;

  /// No description provided for @tplCertificate.
  ///
  /// In en, this message translates to:
  /// **'Certificate of appreciation'**
  String get tplCertificate;

  /// No description provided for @tplCertificateDesc.
  ///
  /// In en, this message translates to:
  /// **'Editable name, signature line and seal'**
  String get tplCertificateDesc;

  /// No description provided for @tplGroupBusiness.
  ///
  /// In en, this message translates to:
  /// **'Business & personal'**
  String get tplGroupBusiness;

  /// No description provided for @tplGroupEducation.
  ///
  /// In en, this message translates to:
  /// **'Teachers & students'**
  String get tplGroupEducation;

  /// No description provided for @tplCertificateHint.
  ///
  /// In en, this message translates to:
  /// **'Tip: add your saved signature and stamp with the Signature and Stamp tools, then drag them onto the line and the seal circle.'**
  String get tplCertificateHint;

  /// No description provided for @compressUpload.
  ///
  /// In en, this message translates to:
  /// **'Assignment upload (Blackboard, Moodle…)'**
  String get compressUpload;

  /// No description provided for @compressUploadDesc.
  ///
  /// In en, this message translates to:
  /// **'Fits the size limit while staying readable; keeps text selectable whenever possible'**
  String get compressUploadDesc;

  /// No description provided for @compressUploadTarget.
  ///
  /// In en, this message translates to:
  /// **'Maximum file size'**
  String get compressUploadTarget;

  /// No description provided for @compressUploadSuffix.
  ///
  /// In en, this message translates to:
  /// **'for upload'**
  String get compressUploadSuffix;

  /// No description provided for @compressUploadKeptText.
  ///
  /// In en, this message translates to:
  /// **'Text and quality were kept (lossless).'**
  String get compressUploadKeptText;

  /// No description provided for @compressUploadRaster.
  ///
  /// In en, this message translates to:
  /// **'Pages were converted to images at {dpi} DPI to fit the limit; text is readable but no longer selectable.'**
  String compressUploadRaster(int dpi);

  /// No description provided for @compressUploadFits.
  ///
  /// In en, this message translates to:
  /// **'Ready to upload (under {mb} MB)'**
  String compressUploadFits(String mb);

  /// No description provided for @compressUploadTooBig.
  ///
  /// In en, this message translates to:
  /// **'Still above {mb} MB — split the file or choose a larger limit'**
  String compressUploadTooBig(String mb);

  /// No description provided for @ocrPacksTitle.
  ///
  /// In en, this message translates to:
  /// **'OCR language data'**
  String get ocrPacksTitle;

  /// No description provided for @ocrPacksFirstUse.
  ///
  /// In en, this message translates to:
  /// **'Download language data once'**
  String get ocrPacksFirstUse;

  /// No description provided for @ocrPacksExplain.
  ///
  /// In en, this message translates to:
  /// **'To keep the app small, OCR language data is downloaded once on first use and saved on your device. After that, text recognition works fully offline. Only the language file is downloaded — your images and text never leave the device.'**
  String get ocrPacksExplain;

  /// No description provided for @ocrPacksSettingsDesc.
  ///
  /// In en, this message translates to:
  /// **'Download, import or remove Arabic / English data'**
  String get ocrPacksSettingsDesc;

  /// No description provided for @ocrPackInstalled.
  ///
  /// In en, this message translates to:
  /// **'Installed'**
  String get ocrPackInstalled;

  /// No description provided for @ocrPackDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get ocrPackDownload;

  /// No description provided for @ocrPackDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get ocrPackDownloading;

  /// No description provided for @ocrPackImport.
  ///
  /// In en, this message translates to:
  /// **'Import file'**
  String get ocrPackImport;

  /// No description provided for @ocrPackImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose an ara.traineddata or eng.traineddata file.'**
  String get ocrPackImportInvalid;

  /// No description provided for @ocrPackError.
  ///
  /// In en, this message translates to:
  /// **'Download failed ({error}). Check the connection and try again, or import the file.'**
  String ocrPackError(String error);

  /// No description provided for @toolOfficeImport.
  ///
  /// In en, this message translates to:
  /// **'Open Word / Excel / PowerPoint'**
  String get toolOfficeImport;

  /// No description provided for @toolOfficeImportDesc.
  ///
  /// In en, this message translates to:
  /// **'Convert .docx, .xlsx and .pptx to an editable PDF on the device'**
  String get toolOfficeImportDesc;

  /// No description provided for @toolTextExport.
  ///
  /// In en, this message translates to:
  /// **'PDF text to Word / TXT / HTML'**
  String get toolTextExport;

  /// No description provided for @toolTextExportDesc.
  ///
  /// In en, this message translates to:
  /// **'Export the text of a PDF as an editable file'**
  String get toolTextExportDesc;

  /// No description provided for @officePick.
  ///
  /// In en, this message translates to:
  /// **'Choose a Word, Excel or PowerPoint file'**
  String get officePick;

  /// No description provided for @officeFormats.
  ///
  /// In en, this message translates to:
  /// **'DOCX • XLSX • PPTX'**
  String get officeFormats;

  /// No description provided for @officeReading.
  ///
  /// In en, this message translates to:
  /// **'Reading the file…'**
  String get officeReading;

  /// No description provided for @officeLegacy.
  ///
  /// In en, this message translates to:
  /// **'Old Office formats (.doc, .xls, .ppt) are not supported. Open the file in Office or Google apps and save it as .docx, .xlsx or .pptx, then try again.'**
  String get officeLegacy;

  /// No description provided for @officeInvalid.
  ///
  /// In en, this message translates to:
  /// **'This file could not be read. It may be damaged or password-protected.'**
  String get officeInvalid;

  /// No description provided for @officeError.
  ///
  /// In en, this message translates to:
  /// **'Could not open the file: {error}'**
  String officeError(String error);

  /// No description provided for @officePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get officePreview;

  /// No description provided for @officeOpenDoc.
  ///
  /// In en, this message translates to:
  /// **'Open in the document editor'**
  String get officeOpenDoc;

  /// No description provided for @officeOpenStudio.
  ///
  /// In en, this message translates to:
  /// **'Open in the studio'**
  String get officeOpenStudio;

  /// No description provided for @officeLocalNote.
  ///
  /// In en, this message translates to:
  /// **'The file is converted on your device; nothing is uploaded. Word files become an A4 document you can edit; sheets and slides become editable studio pages. Complex layouts are approximated.'**
  String get officeLocalNote;

  /// No description provided for @officeDocSummary.
  ///
  /// In en, this message translates to:
  /// **'{blocks} blocks • {images} images'**
  String officeDocSummary(int blocks, int images);

  /// No description provided for @officeSheetSummary.
  ///
  /// In en, this message translates to:
  /// **'{rows} rows × {cols} columns'**
  String officeSheetSummary(int rows, int cols);

  /// No description provided for @officeSlideSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} slides'**
  String officeSlideSummary(int count);

  /// No description provided for @officeSlideNote.
  ///
  /// In en, this message translates to:
  /// **'Text boxes, shapes, pictures and tables stay movable in the studio.'**
  String get officeSlideNote;

  /// No description provided for @officeTruncated.
  ///
  /// In en, this message translates to:
  /// **'Large sheet: only the first {rows} rows and {cols} columns were imported.'**
  String officeTruncated(int rows, int cols);

  /// No description provided for @officeLayerGrid.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get officeLayerGrid;

  /// No description provided for @officeLayerContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get officeLayerContent;

  /// No description provided for @exportFormatDocx.
  ///
  /// In en, this message translates to:
  /// **'Word document'**
  String get exportFormatDocx;

  /// No description provided for @exportFormatTxt.
  ///
  /// In en, this message translates to:
  /// **'Plain text'**
  String get exportFormatTxt;

  /// No description provided for @exportFormatHtml.
  ///
  /// In en, this message translates to:
  /// **'Web page'**
  String get exportFormatHtml;

  /// No description provided for @exportTextFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get exportTextFormat;

  /// No description provided for @exportTextReading.
  ///
  /// In en, this message translates to:
  /// **'Extracting text…'**
  String get exportTextReading;

  /// No description provided for @exportTextEmpty.
  ///
  /// In en, this message translates to:
  /// **'No text found in this PDF'**
  String get exportTextEmpty;

  /// No description provided for @exportTextEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'It is probably a scanned document. Use “Text from image (OCR)” first, then export.'**
  String get exportTextEmptyHint;

  /// No description provided for @exportTextNote.
  ///
  /// In en, this message translates to:
  /// **'Exports the PDF\'s text layer on the device (Arabic letters are restored to normal characters). Layout, images and fonts are not kept.'**
  String get exportTextNote;

  /// No description provided for @cloudTitle.
  ///
  /// In en, this message translates to:
  /// **'Cloud & backup (optional)'**
  String get cloudTitle;

  /// No description provided for @cloudSettingsDesc.
  ///
  /// In en, this message translates to:
  /// **'Google Drive, Dropbox… through Android\'s file picker. No account needed.'**
  String get cloudSettingsDesc;

  /// No description provided for @cloudIntro.
  ///
  /// In en, this message translates to:
  /// **'Optional. The app works fully offline and has no account. When the Google Drive, Dropbox or OneDrive apps are installed, they appear in Android\'s file picker: you choose what to import or where to save, and the app never sends anything by itself.'**
  String get cloudIntro;

  /// No description provided for @cloudFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get cloudFiles;

  /// No description provided for @cloudImport.
  ///
  /// In en, this message translates to:
  /// **'Import PDFs from the cloud'**
  String get cloudImport;

  /// No description provided for @cloudImportDesc.
  ///
  /// In en, this message translates to:
  /// **'Pick one or more files from Drive, Dropbox or the device'**
  String get cloudImportDesc;

  /// No description provided for @cloudImported.
  ///
  /// In en, this message translates to:
  /// **'{count} files added to the library'**
  String cloudImported(int count);

  /// No description provided for @cloudSave.
  ///
  /// In en, this message translates to:
  /// **'Save a PDF to the cloud'**
  String get cloudSave;

  /// No description provided for @cloudSaveDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose a file from the library, then a Drive or Dropbox folder'**
  String get cloudSaveDesc;

  /// No description provided for @cloudLibraryEmpty.
  ///
  /// In en, this message translates to:
  /// **'The library is empty'**
  String get cloudLibraryEmpty;

  /// No description provided for @cloudBackupSection.
  ///
  /// In en, this message translates to:
  /// **'Backup & sync between devices'**
  String get cloudBackupSection;

  /// No description provided for @cloudBackup.
  ///
  /// In en, this message translates to:
  /// **'Create a full backup'**
  String get cloudBackup;

  /// No description provided for @cloudBackupDesc.
  ///
  /// In en, this message translates to:
  /// **'Library, documents, CVs, edit projects, signatures, fonts and settings in one .zip file'**
  String get cloudBackupDesc;

  /// No description provided for @cloudBackupWorking.
  ///
  /// In en, this message translates to:
  /// **'Creating the backup…'**
  String get cloudBackupWorking;

  /// No description provided for @cloudBackupSummary.
  ///
  /// In en, this message translates to:
  /// **'{files} files • {size}'**
  String cloudBackupSummary(int files, String size);

  /// No description provided for @cloudSaveBackup.
  ///
  /// In en, this message translates to:
  /// **'Save to Drive / Dropbox / device'**
  String get cloudSaveBackup;

  /// No description provided for @cloudSaveBackupDesc.
  ///
  /// In en, this message translates to:
  /// **'Choose the destination in the file picker'**
  String get cloudSaveBackupDesc;

  /// No description provided for @cloudRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore a backup'**
  String get cloudRestore;

  /// No description provided for @cloudRestoreDesc.
  ///
  /// In en, this message translates to:
  /// **'Replaces the data on this device with a backup file'**
  String get cloudRestoreDesc;

  /// No description provided for @cloudRestoreInvalid.
  ///
  /// In en, this message translates to:
  /// **'This is not a valid backup of this app ({error})'**
  String cloudRestoreInvalid(String error);

  /// No description provided for @cloudRestoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace the current data?'**
  String get cloudRestoreConfirmTitle;

  /// No description provided for @cloudRestoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Backup from {date}: {files} files, {size}.\n\nEverything currently in the app on this device will be replaced by the backup.'**
  String cloudRestoreConfirm(String date, int files, String size);

  /// No description provided for @cloudRestoreReady.
  ///
  /// In en, this message translates to:
  /// **'Restore ready'**
  String get cloudRestoreReady;

  /// No description provided for @cloudRestoreReadyDesc.
  ///
  /// In en, this message translates to:
  /// **'The backup will be applied the next time the app starts. Close the app and open it again.'**
  String get cloudRestoreReadyDesc;

  /// No description provided for @cloudLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get cloudLater;

  /// No description provided for @cloudCloseApp.
  ///
  /// In en, this message translates to:
  /// **'Close the app now'**
  String get cloudCloseApp;

  /// No description provided for @cloudSyncTip.
  ///
  /// In en, this message translates to:
  /// **'To move your work between a phone and a tablet: create a backup here and save it to Drive or Dropbox, then on the other device choose “Restore a backup” and pick the same file.'**
  String get cloudSyncTip;

  /// No description provided for @toolCloudDesc.
  ///
  /// In en, this message translates to:
  /// **'Import, save and back up with Drive or Dropbox'**
  String get toolCloudDesc;

  /// No description provided for @legalTerms.
  ///
  /// In en, this message translates to:
  /// **'Terms of Use & Disclaimer'**
  String get legalTerms;

  /// No description provided for @legalPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy Policy'**
  String get legalPrivacy;

  /// No description provided for @consentTitle.
  ///
  /// In en, this message translates to:
  /// **'Before you start'**
  String get consentTitle;

  /// No description provided for @consentLocal.
  ///
  /// In en, this message translates to:
  /// **'This app is a local tool: your files are processed and stay on your device. No account, no ads, no tracking, and nothing is uploaded to any server.'**
  String get consentLocal;

  /// No description provided for @consentResponsibility.
  ///
  /// In en, this message translates to:
  /// **'You alone are fully responsible for the content of the files you edit, create, sign or share, and for having the right to use them.'**
  String get consentResponsibility;

  /// No description provided for @consentProhibited.
  ///
  /// In en, this message translates to:
  /// **'Using the app for forgery (documents, certificates, seals or signatures), infringing the rights of others, or any unlawful purpose is strictly prohibited.'**
  String get consentProhibited;

  /// No description provided for @consentPasswords.
  ///
  /// In en, this message translates to:
  /// **'The unlock tool only works with the file\'s correct password; the app does not crack passwords.'**
  String get consentPasswords;

  /// No description provided for @consentFooter.
  ///
  /// In en, this message translates to:
  /// **'By tapping the button you agree to the Terms of Use and the Privacy Policy. Your agreement is saved on this device only.'**
  String get consentFooter;

  /// No description provided for @consentAccept.
  ///
  /// In en, this message translates to:
  /// **'I agree and continue'**
  String get consentAccept;

  /// No description provided for @unlockLegalNote.
  ///
  /// In en, this message translates to:
  /// **'Unlock works only when you enter the file\'s correct password. Use it only on files you own or are authorized to open; the app does not crack or bypass passwords.'**
  String get unlockLegalNote;

  /// No description provided for @officeChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose file'**
  String get officeChoose;

  /// No description provided for @editTextDirectly.
  ///
  /// In en, this message translates to:
  /// **'Edit text directly'**
  String get editTextDirectly;

  /// No description provided for @openFile.
  ///
  /// In en, this message translates to:
  /// **'Open file'**
  String get openFile;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @formatsTitle.
  ///
  /// In en, this message translates to:
  /// **'Supported formats'**
  String get formatsTitle;

  /// No description provided for @formatsBody.
  ///
  /// In en, this message translates to:
  /// **'PDF, Word (DOCX), Excel (XLSX) and PowerPoint (PPTX) open here. “Edit text directly” opens the text of any of them in the editor; then save or export it as PDF, DOCX, TXT, HTML, XLSX or PPTX. Old formats (DOC, XLS, PPT) must first be saved as DOCX, XLSX or PPTX in Office or Google apps.'**
  String get formatsBody;

  /// No description provided for @exportAs.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportAs;

  /// No description provided for @exportFmtPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF (preview, print, library)'**
  String get exportFmtPdf;

  /// No description provided for @exportFmtPdfDesc.
  ///
  /// In en, this message translates to:
  /// **'Exact A4 layout with fonts and pictures'**
  String get exportFmtPdfDesc;

  /// No description provided for @exportFmtDocxDesc.
  ///
  /// In en, this message translates to:
  /// **'Editable in Word / Google Docs: headings, styles, lists, pictures'**
  String get exportFmtDocxDesc;

  /// No description provided for @exportFmtTxtDesc.
  ///
  /// In en, this message translates to:
  /// **'Plain text only'**
  String get exportFmtTxtDesc;

  /// No description provided for @exportFmtHtmlDesc.
  ///
  /// In en, this message translates to:
  /// **'A web page with styles and pictures'**
  String get exportFmtHtmlDesc;

  /// No description provided for @exportFmtXlsx.
  ///
  /// In en, this message translates to:
  /// **'Excel table'**
  String get exportFmtXlsx;

  /// No description provided for @exportFmtXlsxDesc.
  ///
  /// In en, this message translates to:
  /// **'Each paragraph is a row; separate cells with | or tab. A page break starts a new sheet.'**
  String get exportFmtXlsxDesc;

  /// No description provided for @exportFmtPptx.
  ///
  /// In en, this message translates to:
  /// **'PowerPoint slides'**
  String get exportFmtPptx;

  /// No description provided for @exportFmtPptxDesc.
  ///
  /// In en, this message translates to:
  /// **'Each heading starts a slide; the text below becomes its points, with the first picture'**
  String get exportFmtPptxDesc;

  /// No description provided for @textWrap.
  ///
  /// In en, this message translates to:
  /// **'Text position'**
  String get textWrap;

  /// No description provided for @textAboveImage.
  ///
  /// In en, this message translates to:
  /// **'Text above the picture'**
  String get textAboveImage;

  /// No description provided for @textBelowImage.
  ///
  /// In en, this message translates to:
  /// **'Text below the picture'**
  String get textBelowImage;

  /// No description provided for @textRightOfImage.
  ///
  /// In en, this message translates to:
  /// **'Text to the right of the picture'**
  String get textRightOfImage;

  /// No description provided for @textLeftOfImage.
  ///
  /// In en, this message translates to:
  /// **'Text to the left of the picture'**
  String get textLeftOfImage;

  /// No description provided for @imageDragHint.
  ///
  /// In en, this message translates to:
  /// **'Select a picture, then drag it: sideways to change its side, up or down to move it between paragraphs.'**
  String get imageDragHint;

  /// No description provided for @removeWhiteBg.
  ///
  /// In en, this message translates to:
  /// **'Make white background transparent'**
  String get removeWhiteBg;

  /// No description provided for @removeWhiteBgDesc.
  ///
  /// In en, this message translates to:
  /// **'Removes the paper so only the ink stays'**
  String get removeWhiteBgDesc;

  /// No description provided for @bgSensitivity.
  ///
  /// In en, this message translates to:
  /// **'Sensitivity'**
  String get bgSensitivity;

  /// No description provided for @importSignatureTab.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get importSignatureTab;

  /// No description provided for @importSignatureImage.
  ///
  /// In en, this message translates to:
  /// **'Import from gallery'**
  String get importSignatureImage;

  /// No description provided for @importSignatureHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a photo of your signature on white paper. The white background can be made transparent.'**
  String get importSignatureHint;

  /// No description provided for @stampImage.
  ///
  /// In en, this message translates to:
  /// **'Stamp image from gallery'**
  String get stampImage;

  /// No description provided for @stampDayName.
  ///
  /// In en, this message translates to:
  /// **'Add the day name'**
  String get stampDayName;

  /// No description provided for @stampTime.
  ///
  /// In en, this message translates to:
  /// **'Add the time'**
  String get stampTime;

  /// No description provided for @toolImageCompress.
  ///
  /// In en, this message translates to:
  /// **'Image compressor'**
  String get toolImageCompress;

  /// No description provided for @toolImageCompressDesc.
  ///
  /// In en, this message translates to:
  /// **'Reduce photo size (JPG, PNG, WebP) for website upload limits'**
  String get toolImageCompressDesc;

  /// No description provided for @imgCompressPick.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get imgCompressPick;

  /// No description provided for @imgCompressOther.
  ///
  /// In en, this message translates to:
  /// **'Choose another photo'**
  String get imgCompressOther;

  /// No description provided for @imgCompressNotImage.
  ///
  /// In en, this message translates to:
  /// **'This file is not a supported image'**
  String get imgCompressNotImage;

  /// No description provided for @imgCompressBefore.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get imgCompressBefore;

  /// No description provided for @imgCompressAfter.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get imgCompressAfter;

  /// No description provided for @imgCompressSaved.
  ///
  /// In en, this message translates to:
  /// **'{percent}% smaller'**
  String imgCompressSaved(String percent);

  /// No description provided for @imgCompressNoGain.
  ///
  /// In en, this message translates to:
  /// **'Not smaller than the original'**
  String get imgCompressNoGain;

  /// No description provided for @imgCompressTooSmall.
  ///
  /// In en, this message translates to:
  /// **'Could not reach this size; this is the smallest result.'**
  String get imgCompressTooSmall;

  /// No description provided for @imgCompressFormat.
  ///
  /// In en, this message translates to:
  /// **'Output format'**
  String get imgCompressFormat;

  /// No description provided for @imgCompressPngNote.
  ///
  /// In en, this message translates to:
  /// **'PNG is lossless: size is reduced with a 256-colour palette and smaller dimensions.'**
  String get imgCompressPngNote;

  /// No description provided for @imgCompressTarget.
  ///
  /// In en, this message translates to:
  /// **'Maximum size'**
  String get imgCompressTarget;

  /// No description provided for @imgCompressManual.
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get imgCompressManual;

  /// No description provided for @imgCompressQuality.
  ///
  /// In en, this message translates to:
  /// **'Quality'**
  String get imgCompressQuality;

  /// No description provided for @imgCompressDimensions.
  ///
  /// In en, this message translates to:
  /// **'Dimensions'**
  String get imgCompressDimensions;

  /// No description provided for @cvSectionOptions.
  ///
  /// In en, this message translates to:
  /// **'Section title & font'**
  String get cvSectionOptions;

  /// No description provided for @cvSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Section title'**
  String get cvSectionTitle;

  /// No description provided for @cvSectionTitleReset.
  ///
  /// In en, this message translates to:
  /// **'Default title'**
  String get cvSectionTitleReset;

  /// No description provided for @cvSectionOwnFont.
  ///
  /// In en, this message translates to:
  /// **'Own font for this section'**
  String get cvSectionOwnFont;

  /// No description provided for @cvAddSection.
  ///
  /// In en, this message translates to:
  /// **'Add a section'**
  String get cvAddSection;

  /// No description provided for @cvSectionLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get cvSectionLayout;

  /// No description provided for @cvKindBullets.
  ///
  /// In en, this message translates to:
  /// **'List'**
  String get cvKindBullets;

  /// No description provided for @cvKindText.
  ///
  /// In en, this message translates to:
  /// **'Paragraph'**
  String get cvKindText;

  /// No description provided for @cvKindFields.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get cvKindFields;

  /// No description provided for @cvCustomSection.
  ///
  /// In en, this message translates to:
  /// **'Custom section'**
  String get cvCustomSection;

  /// No description provided for @cvDeleteSection.
  ///
  /// In en, this message translates to:
  /// **'Delete this section?'**
  String get cvDeleteSection;

  /// No description provided for @cvFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get cvFieldLabel;

  /// No description provided for @cvFieldValue.
  ///
  /// In en, this message translates to:
  /// **'Value'**
  String get cvFieldValue;

  /// No description provided for @cvCustomField.
  ///
  /// In en, this message translates to:
  /// **'Custom field'**
  String get cvCustomField;

  /// No description provided for @cvSaveTemplate.
  ///
  /// In en, this message translates to:
  /// **'Save as template file'**
  String get cvSaveTemplate;

  /// No description provided for @cvTemplateWithContent.
  ///
  /// In en, this message translates to:
  /// **'Template with my text'**
  String get cvTemplateWithContent;

  /// No description provided for @cvTemplatePrivacy.
  ///
  /// In en, this message translates to:
  /// **'Photo and signature are never included'**
  String get cvTemplatePrivacy;

  /// No description provided for @cvTemplateLayoutOnly.
  ///
  /// In en, this message translates to:
  /// **'Layout and design only (empty fields)'**
  String get cvTemplateLayoutOnly;

  /// No description provided for @cvImportTemplate.
  ///
  /// In en, this message translates to:
  /// **'Import a CV template'**
  String get cvImportTemplate;

  /// No description provided for @cvImportTemplateHint.
  ///
  /// In en, this message translates to:
  /// **'A template file saved by this app (JSON). It is saved as a new CV you can edit any time.'**
  String get cvImportTemplateHint;

  /// No description provided for @cvTemplateImported.
  ///
  /// In en, this message translates to:
  /// **'Imported: {name}'**
  String cvTemplateImported(String name);

  /// No description provided for @cvTemplateInvalid.
  ///
  /// In en, this message translates to:
  /// **'This file is not a CV template from this app'**
  String get cvTemplateInvalid;

  /// No description provided for @importFromDevice.
  ///
  /// In en, this message translates to:
  /// **'From the device'**
  String get importFromDevice;

  /// No description provided for @importFromLink.
  ///
  /// In en, this message translates to:
  /// **'From a link'**
  String get importFromLink;

  /// No description provided for @importFromLinkNote.
  ///
  /// In en, this message translates to:
  /// **'Downloads only this file, only when you ask'**
  String get importFromLinkNote;

  /// No description provided for @linkInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid https link'**
  String get linkInvalid;

  /// No description provided for @linkTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file is too large'**
  String get linkTooLarge;

  /// No description provided for @linkNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not connect. Check the internet connection.'**
  String get linkNetwork;

  /// No description provided for @linkFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed ({code})'**
  String linkFailed(String code);

  /// No description provided for @linkDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get linkDownloading;

  /// No description provided for @tplMine.
  ///
  /// In en, this message translates to:
  /// **'My templates'**
  String get tplMine;

  /// No description provided for @tplMineEmpty.
  ///
  /// In en, this message translates to:
  /// **'Import your own design (PDF, Word, image or a link) and reuse it any time in the studio.'**
  String get tplMineEmpty;

  /// No description provided for @tplImport.
  ///
  /// In en, this message translates to:
  /// **'Import design template'**
  String get tplImport;

  /// No description provided for @tplImportHint.
  ///
  /// In en, this message translates to:
  /// **'PDF, Word (docx) or an image (JPG, PNG, WebP). It is saved in My templates; each use opens an editable copy.'**
  String get tplImportHint;

  /// No description provided for @tplImported.
  ///
  /// In en, this message translates to:
  /// **'Saved to My templates: {name}'**
  String tplImported(String name);

  /// No description provided for @tplImportUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Unsupported file. Use PDF, docx or an image.'**
  String get tplImportUnsupported;

  /// No description provided for @tplImportEncrypted.
  ///
  /// In en, this message translates to:
  /// **'This PDF is password-protected. Unlock it first.'**
  String get tplImportEncrypted;

  /// No description provided for @tplImportEmpty.
  ///
  /// In en, this message translates to:
  /// **'The file has no pages or content'**
  String get tplImportEmpty;

  /// No description provided for @tplDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this template?'**
  String get tplDeleteConfirm;

  /// No description provided for @errorNoSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough storage on the device. Free some space and try again.'**
  String get errorNoSpace;

  /// No description provided for @errorOffline.
  ///
  /// In en, this message translates to:
  /// **'No internet connection. This step needs internet once; everything else works offline.'**
  String get errorOffline;

  /// No description provided for @errorPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password, or the file is protected.'**
  String get errorPassword;

  /// No description provided for @errorDamaged.
  ///
  /// In en, this message translates to:
  /// **'The file is damaged or not a valid PDF.'**
  String get errorDamaged;

  /// No description provided for @pageTabPaper.
  ///
  /// In en, this message translates to:
  /// **'Paper'**
  String get pageTabPaper;

  /// No description provided for @pageTabMargins.
  ///
  /// In en, this message translates to:
  /// **'Margins'**
  String get pageTabMargins;

  /// No description provided for @pageTabText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get pageTabText;

  /// No description provided for @pageTabDesign.
  ///
  /// In en, this message translates to:
  /// **'Design'**
  String get pageTabDesign;

  /// No description provided for @pageTabHeaderFooter.
  ///
  /// In en, this message translates to:
  /// **'Header & footer'**
  String get pageTabHeaderFooter;

  /// No description provided for @paperGroupIsoA.
  ///
  /// In en, this message translates to:
  /// **'ISO A'**
  String get paperGroupIsoA;

  /// No description provided for @paperGroupIsoB.
  ///
  /// In en, this message translates to:
  /// **'ISO B'**
  String get paperGroupIsoB;

  /// No description provided for @paperGroupIsoC.
  ///
  /// In en, this message translates to:
  /// **'ISO C & envelopes'**
  String get paperGroupIsoC;

  /// No description provided for @paperGroupAnsi.
  ///
  /// In en, this message translates to:
  /// **'North American (ANSI)'**
  String get paperGroupAnsi;

  /// No description provided for @paperGroupPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photos & cards'**
  String get paperGroupPhoto;

  /// No description provided for @paperGroupArch.
  ///
  /// In en, this message translates to:
  /// **'Architectural (ARCH)'**
  String get paperGroupArch;

  /// No description provided for @paperGroupCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom size'**
  String get paperGroupCustom;

  /// No description provided for @paperCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get paperCustom;

  /// No description provided for @paperWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get paperWidth;

  /// No description provided for @paperHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get paperHeight;

  /// No description provided for @paperUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get paperUnit;

  /// No description provided for @paperCustomRange.
  ///
  /// In en, this message translates to:
  /// **'From {min} to {max}. Your last custom size is remembered on this device.'**
  String paperCustomRange(String min, String max);

  /// No description provided for @paperApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get paperApply;

  /// No description provided for @pageDetails.
  ///
  /// In en, this message translates to:
  /// **'{name} · {size} · {pt} pt'**
  String pageDetails(String name, String size, String pt);

  /// No description provided for @marginsFitted.
  ///
  /// In en, this message translates to:
  /// **'Margins were reduced to fit the small page.'**
  String get marginsFitted;

  /// No description provided for @pageColor.
  ///
  /// In en, this message translates to:
  /// **'Page color'**
  String get pageColor;

  /// No description provided for @pageColorWhite.
  ///
  /// In en, this message translates to:
  /// **'White'**
  String get pageColorWhite;

  /// No description provided for @pageBorder.
  ///
  /// In en, this message translates to:
  /// **'Page border'**
  String get pageBorder;

  /// No description provided for @borderNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get borderNone;

  /// No description provided for @borderSingle.
  ///
  /// In en, this message translates to:
  /// **'Single'**
  String get borderSingle;

  /// No description provided for @borderDouble.
  ///
  /// In en, this message translates to:
  /// **'Double'**
  String get borderDouble;

  /// No description provided for @borderDashed.
  ///
  /// In en, this message translates to:
  /// **'Dashed'**
  String get borderDashed;

  /// No description provided for @borderWidth.
  ///
  /// In en, this message translates to:
  /// **'Thickness'**
  String get borderWidth;

  /// No description provided for @borderInset.
  ///
  /// In en, this message translates to:
  /// **'Distance from edge'**
  String get borderInset;

  /// No description provided for @borderColor.
  ///
  /// In en, this message translates to:
  /// **'Border color'**
  String get borderColor;

  /// No description provided for @watermarkNoneHint.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for no watermark.'**
  String get watermarkNoneHint;

  /// No description provided for @watermarkAngle.
  ///
  /// In en, this message translates to:
  /// **'Angle'**
  String get watermarkAngle;

  /// No description provided for @headerText.
  ///
  /// In en, this message translates to:
  /// **'Header text'**
  String get headerText;

  /// No description provided for @footerText.
  ///
  /// In en, this message translates to:
  /// **'Footer text'**
  String get footerText;

  /// No description provided for @insertPageNumber.
  ///
  /// In en, this message translates to:
  /// **'+ Page number'**
  String get insertPageNumber;

  /// No description provided for @insertPageCount.
  ///
  /// In en, this message translates to:
  /// **'+ Page count'**
  String get insertPageCount;

  /// No description provided for @decorTokensHint.
  ///
  /// In en, this message translates to:
  /// **'{a} = page number, {b} = page count.'**
  String decorTokensHint(String a, String b);

  /// No description provided for @decorColor.
  ///
  /// In en, this message translates to:
  /// **'Header & footer color'**
  String get decorColor;

  /// No description provided for @bandTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get bandTop;

  /// No description provided for @bandBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get bandBottom;

  /// No description provided for @docPagesLive.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String docPagesLive(int count);

  /// No description provided for @docPagesCounting.
  ///
  /// In en, this message translates to:
  /// **'Counting pages…'**
  String get docPagesCounting;

  /// No description provided for @docPagesTooltip.
  ///
  /// In en, this message translates to:
  /// **'Pages after automatic layout — tap to preview'**
  String get docPagesTooltip;

  /// No description provided for @caseLower.
  ///
  /// In en, this message translates to:
  /// **'lowercase'**
  String get caseLower;

  /// No description provided for @caseSentence.
  ///
  /// In en, this message translates to:
  /// **'Sentence case'**
  String get caseSentence;

  /// No description provided for @caseTitle.
  ///
  /// In en, this message translates to:
  /// **'Capitalize Each Word'**
  String get caseTitle;

  /// No description provided for @caseToggle.
  ///
  /// In en, this message translates to:
  /// **'tOGGLE cASE'**
  String get caseToggle;

  /// No description provided for @caseUpper.
  ///
  /// In en, this message translates to:
  /// **'UPPERCASE'**
  String get caseUpper;

  /// No description provided for @changeCase.
  ///
  /// In en, this message translates to:
  /// **'Change case'**
  String get changeCase;

  /// No description provided for @columnAfter.
  ///
  /// In en, this message translates to:
  /// **'Column after'**
  String get columnAfter;

  /// No description provided for @columnBefore.
  ///
  /// In en, this message translates to:
  /// **'Column before'**
  String get columnBefore;

  /// No description provided for @cut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get cut;

  /// No description provided for @paste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// No description provided for @deleteColumn.
  ///
  /// In en, this message translates to:
  /// **'Delete column'**
  String get deleteColumn;

  /// No description provided for @deleteRow.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get deleteRow;

  /// No description provided for @docDirectionLtr.
  ///
  /// In en, this message translates to:
  /// **'Document: LTR'**
  String get docDirectionLtr;

  /// No description provided for @docDirectionRtl.
  ///
  /// In en, this message translates to:
  /// **'Document: RTL'**
  String get docDirectionRtl;

  /// No description provided for @docSaved.
  ///
  /// In en, this message translates to:
  /// **'Document saved'**
  String get docSaved;

  /// No description provided for @documentFont.
  ///
  /// In en, this message translates to:
  /// **'Document font'**
  String get documentFont;

  /// No description provided for @editLink.
  ///
  /// In en, this message translates to:
  /// **'Edit link'**
  String get editLink;

  /// No description provided for @fillColor.
  ///
  /// In en, this message translates to:
  /// **'Fill color'**
  String get fillColor;

  /// No description provided for @findArabicHint.
  ///
  /// In en, this message translates to:
  /// **'Arabic search ignores diacritics and alef/yaa forms'**
  String get findArabicHint;

  /// No description provided for @findHint.
  ///
  /// In en, this message translates to:
  /// **'Find in document'**
  String get findHint;

  /// No description provided for @findNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get findNext;

  /// No description provided for @findPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get findPrevious;

  /// No description provided for @findNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get findNoMatches;

  /// No description provided for @findReplace.
  ///
  /// In en, this message translates to:
  /// **'Find & replace'**
  String get findReplace;

  /// No description provided for @footnoteText.
  ///
  /// In en, this message translates to:
  /// **'Footnote text'**
  String get footnoteText;

  /// No description provided for @formatPainter.
  ///
  /// In en, this message translates to:
  /// **'Format painter'**
  String get formatPainter;

  /// No description provided for @formatPainterApply.
  ///
  /// In en, this message translates to:
  /// **'Apply copied format'**
  String get formatPainterApply;

  /// No description provided for @formatPainterHint.
  ///
  /// In en, this message translates to:
  /// **'Format copied. Select text (or put the cursor in a word), then tap the brush again to apply it.'**
  String get formatPainterHint;

  /// No description provided for @gridlines.
  ///
  /// In en, this message translates to:
  /// **'Gridlines'**
  String get gridlines;

  /// No description provided for @headerShade.
  ///
  /// In en, this message translates to:
  /// **'Header shading'**
  String get headerShade;

  /// No description provided for @headingColor.
  ///
  /// In en, this message translates to:
  /// **'Heading color'**
  String get headingColor;

  /// No description provided for @headingColorReset.
  ///
  /// In en, this message translates to:
  /// **'Black headings'**
  String get headingColorReset;

  /// No description provided for @highlightYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow highlight'**
  String get highlightYellow;

  /// No description provided for @insertFootnote.
  ///
  /// In en, this message translates to:
  /// **'Footnote'**
  String get insertFootnote;

  /// No description provided for @insertLink.
  ///
  /// In en, this message translates to:
  /// **'Hyperlink'**
  String get insertLink;

  /// No description provided for @insertShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get insertShape;

  /// No description provided for @insertSymbol.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get insertSymbol;

  /// No description provided for @insertTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get insertTable;

  /// No description provided for @insertTextBox.
  ///
  /// In en, this message translates to:
  /// **'Text box'**
  String get insertTextBox;

  /// No description provided for @insertToc.
  ///
  /// In en, this message translates to:
  /// **'Table of contents'**
  String get insertToc;

  /// No description provided for @linkAddress.
  ///
  /// In en, this message translates to:
  /// **'Address (web, e-mail or phone)'**
  String get linkAddress;

  /// No description provided for @linkOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open the link'**
  String get linkOpenFailed;

  /// No description provided for @linkText.
  ///
  /// In en, this message translates to:
  /// **'Text to display'**
  String get linkText;

  /// No description provided for @matchCase.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get matchCase;

  /// No description provided for @navigationEmpty.
  ///
  /// In en, this message translates to:
  /// **'No headings yet. Use the Heading 1–3 styles to list them here.'**
  String get navigationEmpty;

  /// No description provided for @navigationPane.
  ///
  /// In en, this message translates to:
  /// **'Navigation pane'**
  String get navigationPane;

  /// No description provided for @noBorder.
  ///
  /// In en, this message translates to:
  /// **'No border'**
  String get noBorder;

  /// No description provided for @noShading.
  ///
  /// In en, this message translates to:
  /// **'No shading'**
  String get noShading;

  /// No description provided for @openLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get openLink;

  /// No description provided for @paragraphBorder.
  ///
  /// In en, this message translates to:
  /// **'Borders'**
  String get paragraphBorder;

  /// No description provided for @paragraphSpacing.
  ///
  /// In en, this message translates to:
  /// **'Paragraph spacing'**
  String get paragraphSpacing;

  /// No description provided for @paragraphSpacingPreset.
  ///
  /// In en, this message translates to:
  /// **'Document spacing'**
  String get paragraphSpacingPreset;

  /// No description provided for @readMode.
  ///
  /// In en, this message translates to:
  /// **'Read mode'**
  String get readMode;

  /// No description provided for @removeLink.
  ///
  /// In en, this message translates to:
  /// **'Remove link'**
  String get removeLink;

  /// No description provided for @replaceAll.
  ///
  /// In en, this message translates to:
  /// **'Replace all'**
  String get replaceAll;

  /// No description provided for @replaceHint.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get replaceHint;

  /// No description provided for @replaceOne.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replaceOne;

  /// No description provided for @rowAbove.
  ///
  /// In en, this message translates to:
  /// **'Row above'**
  String get rowAbove;

  /// No description provided for @rowBelow.
  ///
  /// In en, this message translates to:
  /// **'Row below'**
  String get rowBelow;

  /// No description provided for @selectTextFirst.
  ///
  /// In en, this message translates to:
  /// **'Select some text first'**
  String get selectTextFirst;

  /// No description provided for @shading.
  ///
  /// In en, this message translates to:
  /// **'Shading'**
  String get shading;

  /// No description provided for @shapeDiamond.
  ///
  /// In en, this message translates to:
  /// **'Diamond'**
  String get shapeDiamond;

  /// No description provided for @shapeRectangle.
  ///
  /// In en, this message translates to:
  /// **'Rectangle'**
  String get shapeRectangle;

  /// No description provided for @shapeRounded.
  ///
  /// In en, this message translates to:
  /// **'Rounded rectangle'**
  String get shapeRounded;

  /// No description provided for @shapeStar.
  ///
  /// In en, this message translates to:
  /// **'Star'**
  String get shapeStar;

  /// No description provided for @shapeTriangle.
  ///
  /// In en, this message translates to:
  /// **'Triangle'**
  String get shapeTriangle;

  /// No description provided for @shorter.
  ///
  /// In en, this message translates to:
  /// **'Shorter'**
  String get shorter;

  /// No description provided for @taller.
  ///
  /// In en, this message translates to:
  /// **'Taller'**
  String get taller;

  /// No description provided for @thinner.
  ///
  /// In en, this message translates to:
  /// **'Thinner line'**
  String get thinner;

  /// No description provided for @thicker.
  ///
  /// In en, this message translates to:
  /// **'Thicker line'**
  String get thicker;

  /// No description provided for @spaceAfter.
  ///
  /// In en, this message translates to:
  /// **'After paragraph'**
  String get spaceAfter;

  /// No description provided for @spaceBefore.
  ///
  /// In en, this message translates to:
  /// **'Before paragraph'**
  String get spaceBefore;

  /// No description provided for @spacingAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get spacingAuto;

  /// No description provided for @spacingCompact.
  ///
  /// In en, this message translates to:
  /// **'Compact'**
  String get spacingCompact;

  /// No description provided for @spacingNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get spacingNormal;

  /// No description provided for @spacingRelaxed.
  ///
  /// In en, this message translates to:
  /// **'Relaxed'**
  String get spacingRelaxed;

  /// No description provided for @statChars.
  ///
  /// In en, this message translates to:
  /// **'Characters (with spaces)'**
  String get statChars;

  /// No description provided for @statCharsNoSpaces.
  ///
  /// In en, this message translates to:
  /// **'Characters (no spaces)'**
  String get statCharsNoSpaces;

  /// No description provided for @statFootnotes.
  ///
  /// In en, this message translates to:
  /// **'Footnotes'**
  String get statFootnotes;

  /// No description provided for @statPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get statPages;

  /// No description provided for @statParagraphs.
  ///
  /// In en, this message translates to:
  /// **'Paragraphs'**
  String get statParagraphs;

  /// No description provided for @statSelection.
  ///
  /// In en, this message translates to:
  /// **'Words selected'**
  String get statSelection;

  /// No description provided for @statTables.
  ///
  /// In en, this message translates to:
  /// **'Tables'**
  String get statTables;

  /// No description provided for @statWords.
  ///
  /// In en, this message translates to:
  /// **'Words'**
  String get statWords;

  /// No description provided for @styleNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get styleNormal;

  /// No description provided for @styleTitle.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get styleTitle;

  /// No description provided for @subscript.
  ///
  /// In en, this message translates to:
  /// **'Subscript'**
  String get subscript;

  /// No description provided for @superscript.
  ///
  /// In en, this message translates to:
  /// **'Superscript'**
  String get superscript;

  /// No description provided for @symbolsArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get symbolsArabic;

  /// No description provided for @symbolsArrows.
  ///
  /// In en, this message translates to:
  /// **'Arrows'**
  String get symbolsArrows;

  /// No description provided for @symbolsCommon.
  ///
  /// In en, this message translates to:
  /// **'Common'**
  String get symbolsCommon;

  /// No description provided for @symbolsCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get symbolsCurrency;

  /// No description provided for @symbolsMarks.
  ///
  /// In en, this message translates to:
  /// **'Marks'**
  String get symbolsMarks;

  /// No description provided for @symbolsMath.
  ///
  /// In en, this message translates to:
  /// **'Math'**
  String get symbolsMath;

  /// No description provided for @tabFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get tabFile;

  /// No description provided for @tabHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// No description provided for @tabInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get tabInsert;

  /// No description provided for @tabDesign.
  ///
  /// In en, this message translates to:
  /// **'Design'**
  String get tabDesign;

  /// No description provided for @tabLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get tabLayout;

  /// No description provided for @tabReferences.
  ///
  /// In en, this message translates to:
  /// **'References'**
  String get tabReferences;

  /// No description provided for @tabView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get tabView;

  /// No description provided for @tabPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get tabPicture;

  /// No description provided for @tabShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get tabShape;

  /// No description provided for @tabTable.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get tabTable;

  /// No description provided for @tabTextBox.
  ///
  /// In en, this message translates to:
  /// **'Text box'**
  String get tabTextBox;

  /// No description provided for @tabToc.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get tabToc;

  /// No description provided for @tableColumns.
  ///
  /// In en, this message translates to:
  /// **'Columns'**
  String get tableColumns;

  /// No description provided for @tableRows.
  ///
  /// In en, this message translates to:
  /// **'Rows'**
  String get tableRows;

  /// No description provided for @tableHeaderRow.
  ///
  /// In en, this message translates to:
  /// **'Header row'**
  String get tableHeaderRow;

  /// No description provided for @tapInTextFirst.
  ///
  /// In en, this message translates to:
  /// **'Put the cursor in a paragraph first'**
  String get tapInTextFirst;

  /// No description provided for @tocEmpty.
  ///
  /// In en, this message translates to:
  /// **'Headings (Heading 1–3) will appear here with their pages.'**
  String get tocEmpty;

  /// No description provided for @tocTitle.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get tocTitle;

  /// No description provided for @tocTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Contents title'**
  String get tocTitleLabel;

  /// No description provided for @tocUpdated.
  ///
  /// In en, this message translates to:
  /// **'Table of contents updated'**
  String get tocUpdated;

  /// No description provided for @updateToc.
  ///
  /// In en, this message translates to:
  /// **'Update contents'**
  String get updateToc;

  /// No description provided for @webLayout.
  ///
  /// In en, this message translates to:
  /// **'Phone layout'**
  String get webLayout;

  /// No description provided for @wholeWord.
  ///
  /// In en, this message translates to:
  /// **'Whole word'**
  String get wholeWord;

  /// No description provided for @wordCount.
  ///
  /// In en, this message translates to:
  /// **'Word count'**
  String get wordCount;

  /// No description provided for @wrapInline.
  ///
  /// In en, this message translates to:
  /// **'In line with text'**
  String get wrapInline;

  /// No description provided for @zoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get zoomOut;

  /// No description provided for @findPosition.
  ///
  /// In en, this message translates to:
  /// **'{a} of {b}'**
  String findPosition(String a, String b);

  /// No description provided for @points.
  ///
  /// In en, this message translates to:
  /// **'{n} pt'**
  String points(int n);

  /// No description provided for @spacingDefault.
  ///
  /// In en, this message translates to:
  /// **'Document default ({value})'**
  String spacingDefault(String value);

  /// No description provided for @replacedCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing replaced} =1{1 replacement} other{{count} replacements}}'**
  String replacedCount(int count);

  /// No description provided for @toolSpreadsheets.
  ///
  /// In en, this message translates to:
  /// **'Spreadsheets'**
  String get toolSpreadsheets;

  /// No description provided for @toolSpreadsheetsDesc.
  ///
  /// In en, this message translates to:
  /// **'Simple Excel: formulas, formats, sort, filter, export XLSX and PDF'**
  String get toolSpreadsheetsDesc;

  /// No description provided for @newSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'New spreadsheet'**
  String get newSpreadsheet;

  /// No description provided for @openXlsx.
  ///
  /// In en, this message translates to:
  /// **'Open Excel file'**
  String get openXlsx;

  /// No description provided for @untitledSheet.
  ///
  /// In en, this message translates to:
  /// **'Untitled spreadsheet'**
  String get untitledSheet;

  /// No description provided for @sheetDefaultName.
  ///
  /// In en, this message translates to:
  /// **'Sheet{n}'**
  String sheetDefaultName(int n);

  /// No description provided for @sheetNamePrefix.
  ///
  /// In en, this message translates to:
  /// **'Sheet'**
  String get sheetNamePrefix;

  /// No description provided for @sheetsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No spreadsheets yet. Create one, or open an Excel (.xlsx) file to edit it.'**
  String get sheetsEmpty;

  /// No description provided for @sheetSummary.
  ///
  /// In en, this message translates to:
  /// **'{sheets, plural, =1{1 sheet} other{{sheets} sheets}} · {cells} cells'**
  String sheetSummary(int sheets, int cells);

  /// No description provided for @deleteSheetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this spreadsheet?'**
  String get deleteSheetConfirm;

  /// No description provided for @sheetDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete the sheet \"{name}\"?'**
  String sheetDeleteConfirm(String name);

  /// No description provided for @sheetNameTaken.
  ///
  /// In en, this message translates to:
  /// **'Another sheet already has this name'**
  String get sheetNameTaken;

  /// No description provided for @sheetAdd.
  ///
  /// In en, this message translates to:
  /// **'Add sheet'**
  String get sheetAdd;

  /// No description provided for @sheetGoTo.
  ///
  /// In en, this message translates to:
  /// **'Go to cell or range'**
  String get sheetGoTo;

  /// No description provided for @sheetBadReference.
  ///
  /// In en, this message translates to:
  /// **'Not a valid reference (e.g. B7 or A1:C5)'**
  String get sheetBadReference;

  /// No description provided for @sheetNotInList.
  ///
  /// In en, this message translates to:
  /// **'This cell accepts only a value from its list'**
  String get sheetNotInList;

  /// No description provided for @sheetPickValue.
  ///
  /// In en, this message translates to:
  /// **'Choose a value for {cell}'**
  String sheetPickValue(String cell);

  /// No description provided for @sheetCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied {range}'**
  String sheetCopied(String range);

  /// No description provided for @sheetSaved.
  ///
  /// In en, this message translates to:
  /// **'Spreadsheet saved'**
  String get sheetSaved;

  /// No description provided for @sheetExporting.
  ///
  /// In en, this message translates to:
  /// **'Exporting…'**
  String get sheetExporting;

  /// No description provided for @sheetTabFormulas.
  ///
  /// In en, this message translates to:
  /// **'Formulas'**
  String get sheetTabFormulas;

  /// No description provided for @sheetTabData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get sheetTabData;

  /// No description provided for @sheetExportXlsx.
  ///
  /// In en, this message translates to:
  /// **'Export Excel'**
  String get sheetExportXlsx;

  /// No description provided for @sheetPdfAllSheets.
  ///
  /// In en, this message translates to:
  /// **'PDF of all sheets'**
  String get sheetPdfAllSheets;

  /// No description provided for @sheetAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get sheetAutomatic;

  /// No description provided for @sheetNoFill.
  ///
  /// In en, this message translates to:
  /// **'No fill'**
  String get sheetNoFill;

  /// No description provided for @sheetBorders.
  ///
  /// In en, this message translates to:
  /// **'Borders'**
  String get sheetBorders;

  /// No description provided for @sheetHAlign.
  ///
  /// In en, this message translates to:
  /// **'Horizontal alignment'**
  String get sheetHAlign;

  /// No description provided for @sheetVAlign.
  ///
  /// In en, this message translates to:
  /// **'Vertical alignment'**
  String get sheetVAlign;

  /// No description provided for @sheetAlignGeneral.
  ///
  /// In en, this message translates to:
  /// **'General (by value)'**
  String get sheetAlignGeneral;

  /// No description provided for @sheetAlignTop.
  ///
  /// In en, this message translates to:
  /// **'Top'**
  String get sheetAlignTop;

  /// No description provided for @sheetAlignMiddle.
  ///
  /// In en, this message translates to:
  /// **'Middle'**
  String get sheetAlignMiddle;

  /// No description provided for @sheetAlignBottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get sheetAlignBottom;

  /// No description provided for @sheetWrap.
  ///
  /// In en, this message translates to:
  /// **'Wrap text'**
  String get sheetWrap;

  /// No description provided for @sheetMergeCenter.
  ///
  /// In en, this message translates to:
  /// **'Merge & center'**
  String get sheetMergeCenter;

  /// No description provided for @sheetNumberFormat.
  ///
  /// In en, this message translates to:
  /// **'Number format'**
  String get sheetNumberFormat;

  /// No description provided for @sheetFormatGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get sheetFormatGeneral;

  /// No description provided for @sheetFormatNumber.
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get sheetFormatNumber;

  /// No description provided for @sheetFormatCurrency.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get sheetFormatCurrency;

  /// No description provided for @sheetFormatPercent.
  ///
  /// In en, this message translates to:
  /// **'Percent'**
  String get sheetFormatPercent;

  /// No description provided for @sheetFormatDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get sheetFormatDate;

  /// No description provided for @sheetFormatTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get sheetFormatTime;

  /// No description provided for @sheetFormatDateTime.
  ///
  /// In en, this message translates to:
  /// **'Date & time'**
  String get sheetFormatDateTime;

  /// No description provided for @sheetFormatText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get sheetFormatText;

  /// No description provided for @sheetDecimalPlaces.
  ///
  /// In en, this message translates to:
  /// **'Decimal places'**
  String get sheetDecimalPlaces;

  /// No description provided for @sheetThousands.
  ///
  /// In en, this message translates to:
  /// **'Thousands separator'**
  String get sheetThousands;

  /// No description provided for @sheetMoreDecimals.
  ///
  /// In en, this message translates to:
  /// **'Increase decimals'**
  String get sheetMoreDecimals;

  /// No description provided for @sheetFewerDecimals.
  ///
  /// In en, this message translates to:
  /// **'Decrease decimals'**
  String get sheetFewerDecimals;

  /// No description provided for @sheetClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get sheetClear;

  /// No description provided for @sheetClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear all'**
  String get sheetClearAll;

  /// No description provided for @sheetClearContents.
  ///
  /// In en, this message translates to:
  /// **'Clear contents'**
  String get sheetClearContents;

  /// No description provided for @sheetInsertRowAbove.
  ///
  /// In en, this message translates to:
  /// **'Row above'**
  String get sheetInsertRowAbove;

  /// No description provided for @sheetInsertRowBelow.
  ///
  /// In en, this message translates to:
  /// **'Row below'**
  String get sheetInsertRowBelow;

  /// No description provided for @sheetInsertColBefore.
  ///
  /// In en, this message translates to:
  /// **'Column before'**
  String get sheetInsertColBefore;

  /// No description provided for @sheetInsertColAfter.
  ///
  /// In en, this message translates to:
  /// **'Column after'**
  String get sheetInsertColAfter;

  /// No description provided for @sheetDeleteRows.
  ///
  /// In en, this message translates to:
  /// **'Delete rows'**
  String get sheetDeleteRows;

  /// No description provided for @sheetDeleteCols.
  ///
  /// In en, this message translates to:
  /// **'Delete columns'**
  String get sheetDeleteCols;

  /// No description provided for @sheetColumnWidth.
  ///
  /// In en, this message translates to:
  /// **'Column width'**
  String get sheetColumnWidth;

  /// No description provided for @sheetRowHeight.
  ///
  /// In en, this message translates to:
  /// **'Row height'**
  String get sheetRowHeight;

  /// No description provided for @sheetAutoFit.
  ///
  /// In en, this message translates to:
  /// **'Fit width'**
  String get sheetAutoFit;

  /// No description provided for @sheetPoints.
  ///
  /// In en, this message translates to:
  /// **'pt'**
  String get sheetPoints;

  /// No description provided for @sheetSizeRange.
  ///
  /// In en, this message translates to:
  /// **'8 – 600 points; you can also drag the header edge'**
  String get sheetSizeRange;

  /// No description provided for @sheetAutoSum.
  ///
  /// In en, this message translates to:
  /// **'AutoSum'**
  String get sheetAutoSum;

  /// No description provided for @sheetFunctions.
  ///
  /// In en, this message translates to:
  /// **'Functions'**
  String get sheetFunctions;

  /// No description provided for @sheetFunctionsHelp.
  ///
  /// In en, this message translates to:
  /// **'Formulas start with =. Separate arguments with a comma (, or ،). Tap cells while typing a formula to add their references.'**
  String get sheetFunctionsHelp;

  /// No description provided for @sheetShowFormulas.
  ///
  /// In en, this message translates to:
  /// **'Show formulas'**
  String get sheetShowFormulas;

  /// No description provided for @sheetSortAsc.
  ///
  /// In en, this message translates to:
  /// **'Sort A→Z'**
  String get sheetSortAsc;

  /// No description provided for @sheetSortDesc.
  ///
  /// In en, this message translates to:
  /// **'Sort Z→A'**
  String get sheetSortDesc;

  /// No description provided for @sheetSortMerged.
  ///
  /// In en, this message translates to:
  /// **'Unmerge the merged cells across rows before sorting'**
  String get sheetSortMerged;

  /// No description provided for @sheetClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get sheetClearFilters;

  /// No description provided for @sheetFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the filter button in a header cell to choose what to show'**
  String get sheetFilterHint;

  /// No description provided for @sheetFilterTitle.
  ///
  /// In en, this message translates to:
  /// **'Filter: {column}'**
  String sheetFilterTitle(String column);

  /// No description provided for @sheetBlanks.
  ///
  /// In en, this message translates to:
  /// **'(Blanks)'**
  String get sheetBlanks;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchHint;

  /// No description provided for @sheetRemoveDuplicates.
  ///
  /// In en, this message translates to:
  /// **'Remove duplicates'**
  String get sheetRemoveDuplicates;

  /// No description provided for @sheetDuplicatesHelp.
  ///
  /// In en, this message translates to:
  /// **'Rows that repeat an earlier row in the chosen columns are removed.'**
  String get sheetDuplicatesHelp;

  /// No description provided for @sheetHasHeader.
  ///
  /// In en, this message translates to:
  /// **'My data has a header row'**
  String get sheetHasHeader;

  /// No description provided for @sheetColumnN.
  ///
  /// In en, this message translates to:
  /// **'Column {name}'**
  String sheetColumnN(String name);

  /// No description provided for @sheetDuplicatesRemoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No duplicate rows found} =1{1 duplicate row removed} other{{count} duplicate rows removed}}'**
  String sheetDuplicatesRemoved(int count);

  /// No description provided for @sheetValidation.
  ///
  /// In en, this message translates to:
  /// **'Drop-down list'**
  String get sheetValidation;

  /// No description provided for @sheetValidationHelp.
  ///
  /// In en, this message translates to:
  /// **'Allowed values for {range}, one per line:'**
  String sheetValidationHelp(String range);

  /// No description provided for @sheetValidationHint.
  ///
  /// In en, this message translates to:
  /// **'Paid\nPending\nCancelled'**
  String get sheetValidationHint;

  /// No description provided for @sheetFreezeRow.
  ///
  /// In en, this message translates to:
  /// **'Freeze first row'**
  String get sheetFreezeRow;

  /// No description provided for @sheetFreezeCol.
  ///
  /// In en, this message translates to:
  /// **'Freeze first column'**
  String get sheetFreezeCol;

  /// No description provided for @sheetFitWidth.
  ///
  /// In en, this message translates to:
  /// **'Fit to page width'**
  String get sheetFitWidth;

  /// No description provided for @sheetFitWidthHelp.
  ///
  /// In en, this message translates to:
  /// **'Scale all columns down to fit one page across'**
  String get sheetFitWidthHelp;

  /// No description provided for @sheetRepeatHeader.
  ///
  /// In en, this message translates to:
  /// **'Repeat header row'**
  String get sheetRepeatHeader;

  /// No description provided for @sheetRepeatHeaderHelp.
  ///
  /// In en, this message translates to:
  /// **'Print the first row at the top of every page'**
  String get sheetRepeatHeaderHelp;

  /// No description provided for @sheetPrintGridlines.
  ///
  /// In en, this message translates to:
  /// **'Print gridlines'**
  String get sheetPrintGridlines;

  /// No description provided for @sheetPageNumbers.
  ///
  /// In en, this message translates to:
  /// **'Page numbers'**
  String get sheetPageNumbers;

  /// No description provided for @sheetScale.
  ///
  /// In en, this message translates to:
  /// **'Scale {percent}%'**
  String sheetScale(int percent);

  /// No description provided for @fnSum.
  ///
  /// In en, this message translates to:
  /// **'Adds numbers'**
  String get fnSum;

  /// No description provided for @fnAverage.
  ///
  /// In en, this message translates to:
  /// **'Average of numbers'**
  String get fnAverage;

  /// No description provided for @fnCount.
  ///
  /// In en, this message translates to:
  /// **'Counts cells that hold numbers'**
  String get fnCount;

  /// No description provided for @fnCounta.
  ///
  /// In en, this message translates to:
  /// **'Counts cells that are not empty'**
  String get fnCounta;

  /// No description provided for @fnMin.
  ///
  /// In en, this message translates to:
  /// **'Smallest number'**
  String get fnMin;

  /// No description provided for @fnMax.
  ///
  /// In en, this message translates to:
  /// **'Largest number'**
  String get fnMax;

  /// No description provided for @fnIf.
  ///
  /// In en, this message translates to:
  /// **'One value if a condition is true, another if not'**
  String get fnIf;

  /// No description provided for @fnRound.
  ///
  /// In en, this message translates to:
  /// **'Rounds to a number of decimal places'**
  String get fnRound;

  /// No description provided for @fnSumif.
  ///
  /// In en, this message translates to:
  /// **'Adds the cells that meet a condition'**
  String get fnSumif;

  /// No description provided for @fnCountif.
  ///
  /// In en, this message translates to:
  /// **'Counts the cells that meet a condition'**
  String get fnCountif;

  /// No description provided for @fnAverageif.
  ///
  /// In en, this message translates to:
  /// **'Average of the cells that meet a condition'**
  String get fnAverageif;

  /// No description provided for @fnIferror.
  ///
  /// In en, this message translates to:
  /// **'A fallback value when a formula gives an error'**
  String get fnIferror;

  /// No description provided for @fnAbs.
  ///
  /// In en, this message translates to:
  /// **'Absolute value'**
  String get fnAbs;

  /// No description provided for @fnAnd.
  ///
  /// In en, this message translates to:
  /// **'TRUE when all conditions are true'**
  String get fnAnd;

  /// No description provided for @fnOr.
  ///
  /// In en, this message translates to:
  /// **'TRUE when any condition is true'**
  String get fnOr;

  /// No description provided for @fnNot.
  ///
  /// In en, this message translates to:
  /// **'Reverses TRUE and FALSE'**
  String get fnNot;

  /// No description provided for @fnConcat.
  ///
  /// In en, this message translates to:
  /// **'Joins texts'**
  String get fnConcat;

  /// No description provided for @fnToday.
  ///
  /// In en, this message translates to:
  /// **'Today\'s date'**
  String get fnToday;

  /// No description provided for @sheetOpenAgain.
  ///
  /// In en, this message translates to:
  /// **'You edited this file before. Continue with your saved copy, or reload it from the file?'**
  String get sheetOpenAgain;

  /// No description provided for @sheetReloadFile.
  ///
  /// In en, this message translates to:
  /// **'Reload file'**
  String get sheetReloadFile;

  /// No description provided for @sheetContinueEditing.
  ///
  /// In en, this message translates to:
  /// **'Continue editing'**
  String get sheetContinueEditing;

  /// No description provided for @sheetEditSpreadsheet.
  ///
  /// In en, this message translates to:
  /// **'Edit as spreadsheet'**
  String get sheetEditSpreadsheet;

  /// No description provided for @toolPresentations.
  ///
  /// In en, this message translates to:
  /// **'Presentations'**
  String get toolPresentations;

  /// No description provided for @newPresentation.
  ///
  /// In en, this message translates to:
  /// **'New presentation'**
  String get newPresentation;

  /// No description provided for @untitledDeck.
  ///
  /// In en, this message translates to:
  /// **'Untitled presentation'**
  String get untitledDeck;

  /// No description provided for @decksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No presentations yet. Create one or open a PowerPoint (.pptx) file to edit it.'**
  String get decksEmpty;

  /// No description provided for @openPptx.
  ///
  /// In en, this message translates to:
  /// **'Open PowerPoint file'**
  String get openPptx;

  /// No description provided for @deleteDeckConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this presentation?'**
  String get deleteDeckConfirm;

  /// No description provided for @deckEditPresentation.
  ///
  /// In en, this message translates to:
  /// **'Edit presentation'**
  String get deckEditPresentation;

  /// No description provided for @deckTabFormat.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get deckTabFormat;

  /// No description provided for @deckTabArrange.
  ///
  /// In en, this message translates to:
  /// **'Arrange'**
  String get deckTabArrange;

  /// No description provided for @layoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Title slide'**
  String get layoutTitle;

  /// No description provided for @layoutTitleContent.
  ///
  /// In en, this message translates to:
  /// **'Title and content'**
  String get layoutTitleContent;

  /// No description provided for @layoutComparison.
  ///
  /// In en, this message translates to:
  /// **'Comparison'**
  String get layoutComparison;

  /// No description provided for @layoutBlank.
  ///
  /// In en, this message translates to:
  /// **'Blank'**
  String get layoutBlank;

  /// No description provided for @deckChooseLayout.
  ///
  /// In en, this message translates to:
  /// **'Choose a slide layout'**
  String get deckChooseLayout;

  /// No description provided for @hintTitle.
  ///
  /// In en, this message translates to:
  /// **'Double-tap to add a title'**
  String get hintTitle;

  /// No description provided for @hintSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Double-tap to add a subtitle'**
  String get hintSubtitle;

  /// No description provided for @hintBody.
  ///
  /// In en, this message translates to:
  /// **'Double-tap to add text'**
  String get hintBody;

  /// No description provided for @hintColumnHead.
  ///
  /// In en, this message translates to:
  /// **'Double-tap to add a heading'**
  String get hintColumnHead;

  /// No description provided for @deckNewSlide.
  ///
  /// In en, this message translates to:
  /// **'New slide'**
  String get deckNewSlide;

  /// No description provided for @deckDuplicateSlide.
  ///
  /// In en, this message translates to:
  /// **'Duplicate slide'**
  String get deckDuplicateSlide;

  /// No description provided for @deckDeleteSlide.
  ///
  /// In en, this message translates to:
  /// **'Delete slide'**
  String get deckDeleteSlide;

  /// No description provided for @deckChangeLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get deckChangeLayout;

  /// No description provided for @deckLastSlide.
  ///
  /// In en, this message translates to:
  /// **'A presentation needs at least one slide'**
  String get deckLastSlide;

  /// No description provided for @deckSlideDeleted.
  ///
  /// In en, this message translates to:
  /// **'Slide deleted'**
  String get deckSlideDeleted;

  /// No description provided for @deckTextBox.
  ///
  /// In en, this message translates to:
  /// **'Text box'**
  String get deckTextBox;

  /// No description provided for @shapeRoundRect.
  ///
  /// In en, this message translates to:
  /// **'Rounded rectangle'**
  String get shapeRoundRect;

  /// No description provided for @deckPicture.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get deckPicture;

  /// No description provided for @deckReplacePicture.
  ///
  /// In en, this message translates to:
  /// **'Replace picture'**
  String get deckReplacePicture;

  /// No description provided for @deckBorderColor.
  ///
  /// In en, this message translates to:
  /// **'Border colour'**
  String get deckBorderColor;

  /// No description provided for @deckBringForward.
  ///
  /// In en, this message translates to:
  /// **'Bring forward'**
  String get deckBringForward;

  /// No description provided for @deckSendBackward.
  ///
  /// In en, this message translates to:
  /// **'Send backward'**
  String get deckSendBackward;

  /// No description provided for @deckGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get deckGroup;

  /// No description provided for @deckUngroup.
  ///
  /// In en, this message translates to:
  /// **'Ungroup'**
  String get deckUngroup;

  /// No description provided for @deckAlignLeft.
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get deckAlignLeft;

  /// No description provided for @deckAlignHCenter.
  ///
  /// In en, this message translates to:
  /// **'Centre horizontally'**
  String get deckAlignHCenter;

  /// No description provided for @deckAlignRight.
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get deckAlignRight;

  /// No description provided for @deckAlignTop.
  ///
  /// In en, this message translates to:
  /// **'Align top'**
  String get deckAlignTop;

  /// No description provided for @deckAlignVMiddle.
  ///
  /// In en, this message translates to:
  /// **'Centre vertically'**
  String get deckAlignVMiddle;

  /// No description provided for @deckAlignBottom.
  ///
  /// In en, this message translates to:
  /// **'Align bottom'**
  String get deckAlignBottom;

  /// No description provided for @deckDistributeH.
  ///
  /// In en, this message translates to:
  /// **'Distribute horizontally'**
  String get deckDistributeH;

  /// No description provided for @deckDistributeV.
  ///
  /// In en, this message translates to:
  /// **'Distribute vertically'**
  String get deckDistributeV;

  /// No description provided for @deckRotate90.
  ///
  /// In en, this message translates to:
  /// **'Rotate 90°'**
  String get deckRotate90;

  /// No description provided for @deckResetRotation.
  ///
  /// In en, this message translates to:
  /// **'No rotation'**
  String get deckResetRotation;

  /// No description provided for @deckMultiSelect.
  ///
  /// In en, this message translates to:
  /// **'Multi-select'**
  String get deckMultiSelect;

  /// No description provided for @deckMultiHint.
  ///
  /// In en, this message translates to:
  /// **'Tap objects to add them to the selection or remove them'**
  String get deckMultiHint;

  /// No description provided for @deckGroupHint.
  ///
  /// In en, this message translates to:
  /// **'Select two or more objects to group'**
  String get deckGroupHint;

  /// No description provided for @deckDistributeHint.
  ///
  /// In en, this message translates to:
  /// **'Select three or more objects to distribute'**
  String get deckDistributeHint;

  /// No description provided for @deckAlignHint.
  ///
  /// In en, this message translates to:
  /// **'One object aligns to the slide; several align to each other'**
  String get deckAlignHint;

  /// No description provided for @deckBullets.
  ///
  /// In en, this message translates to:
  /// **'Bullets'**
  String get deckBullets;

  /// No description provided for @deckThemeFont.
  ///
  /// In en, this message translates to:
  /// **'Theme font'**
  String get deckThemeFont;

  /// No description provided for @deckTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get deckTheme;

  /// No description provided for @deckThemeOffice.
  ///
  /// In en, this message translates to:
  /// **'Office'**
  String get deckThemeOffice;

  /// No description provided for @deckThemeDesert.
  ///
  /// In en, this message translates to:
  /// **'Desert'**
  String get deckThemeDesert;

  /// No description provided for @deckThemeOcean.
  ///
  /// In en, this message translates to:
  /// **'Ocean'**
  String get deckThemeOcean;

  /// No description provided for @deckThemeForest.
  ///
  /// In en, this message translates to:
  /// **'Forest'**
  String get deckThemeForest;

  /// No description provided for @deckThemeNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get deckThemeNight;

  /// No description provided for @deckThemeRoyal.
  ///
  /// In en, this message translates to:
  /// **'Royal'**
  String get deckThemeRoyal;

  /// No description provided for @deckThemeMint.
  ///
  /// In en, this message translates to:
  /// **'Mint'**
  String get deckThemeMint;

  /// No description provided for @deckThemeCoral.
  ///
  /// In en, this message translates to:
  /// **'Coral'**
  String get deckThemeCoral;

  /// No description provided for @deckThemeCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get deckThemeCustom;

  /// No description provided for @deckThemeColors.
  ///
  /// In en, this message translates to:
  /// **'Theme colours'**
  String get deckThemeColors;

  /// No description provided for @deckThemeHint.
  ///
  /// In en, this message translates to:
  /// **'Theme colours and fonts change on every slide at once'**
  String get deckThemeHint;

  /// No description provided for @deckSlotBg.
  ///
  /// In en, this message translates to:
  /// **'Background 1'**
  String get deckSlotBg;

  /// No description provided for @deckSlotBg2.
  ///
  /// In en, this message translates to:
  /// **'Background 2'**
  String get deckSlotBg2;

  /// No description provided for @deckSlotText.
  ///
  /// In en, this message translates to:
  /// **'Text 1'**
  String get deckSlotText;

  /// No description provided for @deckSlotText2.
  ///
  /// In en, this message translates to:
  /// **'Text 2'**
  String get deckSlotText2;

  /// No description provided for @deckSlotAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent {n}'**
  String deckSlotAccent(int n);

  /// No description provided for @deckBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get deckBackground;

  /// No description provided for @deckBgTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get deckBgTheme;

  /// No description provided for @deckBgSolid.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get deckBgSolid;

  /// No description provided for @deckBgGradient.
  ///
  /// In en, this message translates to:
  /// **'Gradient'**
  String get deckBgGradient;

  /// No description provided for @deckBgImage.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get deckBgImage;

  /// No description provided for @deckGradientAngle.
  ///
  /// In en, this message translates to:
  /// **'Angle'**
  String get deckGradientAngle;

  /// No description provided for @deckBgDim.
  ///
  /// In en, this message translates to:
  /// **'Darken'**
  String get deckBgDim;

  /// No description provided for @deckApplyAll.
  ///
  /// In en, this message translates to:
  /// **'Apply to all slides'**
  String get deckApplyAll;

  /// No description provided for @deckColor1.
  ///
  /// In en, this message translates to:
  /// **'First colour'**
  String get deckColor1;

  /// No description provided for @deckColor2.
  ///
  /// In en, this message translates to:
  /// **'Second colour'**
  String get deckColor2;

  /// No description provided for @deckSlideSize.
  ///
  /// In en, this message translates to:
  /// **'Slide size'**
  String get deckSlideSize;

  /// No description provided for @deckRatioWide.
  ///
  /// In en, this message translates to:
  /// **'Widescreen 16:9'**
  String get deckRatioWide;

  /// No description provided for @deckRatioStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard 4:3'**
  String get deckRatioStandard;

  /// No description provided for @deckRatioCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get deckRatioCustom;

  /// No description provided for @deckWidthCm.
  ///
  /// In en, this message translates to:
  /// **'Width (cm)'**
  String get deckWidthCm;

  /// No description provided for @deckHeightCm.
  ///
  /// In en, this message translates to:
  /// **'Height (cm)'**
  String get deckHeightCm;

  /// No description provided for @exportPptx.
  ///
  /// In en, this message translates to:
  /// **'Export PowerPoint (.pptx)'**
  String get exportPptx;

  /// No description provided for @deckPresent.
  ///
  /// In en, this message translates to:
  /// **'Slide show'**
  String get deckPresent;

  /// No description provided for @deckPresentEnd.
  ///
  /// In en, this message translates to:
  /// **'End of slide show. Tap to exit.'**
  String get deckPresentEnd;

  /// No description provided for @deckNoColor.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get deckNoColor;

  /// No description provided for @deckDirAuto.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get deckDirAuto;

  /// No description provided for @deckDirRtl.
  ///
  /// In en, this message translates to:
  /// **'Right to left'**
  String get deckDirRtl;

  /// No description provided for @deckDirLtr.
  ///
  /// In en, this message translates to:
  /// **'Left to right'**
  String get deckDirLtr;

  /// No description provided for @deckEditText.
  ///
  /// In en, this message translates to:
  /// **'Edit text'**
  String get deckEditText;

  /// No description provided for @deckSlideOf.
  ///
  /// In en, this message translates to:
  /// **'Slide {n} of {total}'**
  String deckSlideOf(int n, int total);

  /// No description provided for @deckSlides.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 slide} other{{count} slides}}'**
  String deckSlides(int count);

  /// No description provided for @toolPresentationsDesc.
  ///
  /// In en, this message translates to:
  /// **'Slides in 16:9 or 4:3 with one theme; export to PDF and PowerPoint'**
  String get toolPresentationsDesc;

  /// No description provided for @libraryCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get libraryCreate;

  /// No description provided for @toolNotebooks.
  ///
  /// In en, this message translates to:
  /// **'Notebooks'**
  String get toolNotebooks;

  /// No description provided for @toolNotebooksDesc.
  ///
  /// In en, this message translates to:
  /// **'Colour sections and pages on ruled, grid or dotted paper'**
  String get toolNotebooksDesc;

  /// No description provided for @newNotebook.
  ///
  /// In en, this message translates to:
  /// **'New notebook'**
  String get newNotebook;

  /// No description provided for @untitledNotebook.
  ///
  /// In en, this message translates to:
  /// **'Untitled notebook'**
  String get untitledNotebook;

  /// No description provided for @notebooksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notebooks yet. Create one to take notes.'**
  String get notebooksEmpty;

  /// No description provided for @deleteNotebookConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this notebook and all its pages?'**
  String get deleteNotebookConfirm;

  /// No description provided for @notebookColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get notebookColor;

  /// No description provided for @newSection.
  ///
  /// In en, this message translates to:
  /// **'New section'**
  String get newSection;

  /// No description provided for @untitledSection.
  ///
  /// In en, this message translates to:
  /// **'Untitled section'**
  String get untitledSection;

  /// No description provided for @deleteSectionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this section and all its pages?'**
  String get deleteSectionConfirm;

  /// No description provided for @newPage.
  ///
  /// In en, this message translates to:
  /// **'New page'**
  String get newPage;

  /// No description provided for @newSubpage.
  ///
  /// In en, this message translates to:
  /// **'Subpage'**
  String get newSubpage;

  /// No description provided for @untitledPage.
  ///
  /// In en, this message translates to:
  /// **'Untitled page'**
  String get untitledPage;

  /// No description provided for @pageMakeSub.
  ///
  /// In en, this message translates to:
  /// **'Make subpage'**
  String get pageMakeSub;

  /// No description provided for @pagePromote.
  ///
  /// In en, this message translates to:
  /// **'Make main page'**
  String get pagePromote;

  /// No description provided for @deletePageConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete this page and its subpages?'**
  String get deletePageConfirm;

  /// No description provided for @sectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pages in this section.'**
  String get sectionEmpty;

  /// No description provided for @paperStyle.
  ///
  /// In en, this message translates to:
  /// **'Paper style'**
  String get paperStyle;

  /// No description provided for @paperBlank.
  ///
  /// In en, this message translates to:
  /// **'Blank'**
  String get paperBlank;

  /// No description provided for @paperRuled.
  ///
  /// In en, this message translates to:
  /// **'Ruled'**
  String get paperRuled;

  /// No description provided for @paperGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get paperGrid;

  /// No description provided for @paperDots.
  ///
  /// In en, this message translates to:
  /// **'Dots'**
  String get paperDots;

  /// No description provided for @spacingWide.
  ///
  /// In en, this message translates to:
  /// **'Wide'**
  String get spacingWide;

  /// No description provided for @spacingCollege.
  ///
  /// In en, this message translates to:
  /// **'College'**
  String get spacingCollege;

  /// No description provided for @spacingNarrow.
  ///
  /// In en, this message translates to:
  /// **'Narrow'**
  String get spacingNarrow;

  /// No description provided for @spacing5mm.
  ///
  /// In en, this message translates to:
  /// **'5 mm'**
  String get spacing5mm;

  /// No description provided for @spacingQuarterIn.
  ///
  /// In en, this message translates to:
  /// **'¼ in'**
  String get spacingQuarterIn;

  /// No description provided for @marginLine.
  ///
  /// In en, this message translates to:
  /// **'Margin line'**
  String get marginLine;

  /// No description provided for @noteTitleHint.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get noteTitleHint;

  /// No description provided for @noteBodyHint.
  ///
  /// In en, this message translates to:
  /// **'Write here…'**
  String get noteBodyHint;

  /// No description provided for @pageDirection.
  ///
  /// In en, this message translates to:
  /// **'Page direction'**
  String get pageDirection;

  /// No description provided for @noteSheets.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 sheet} other{{count} sheets}}'**
  String noteSheets(int count);

  /// No description provided for @noteSheetN.
  ///
  /// In en, this message translates to:
  /// **'Sheet {n}'**
  String noteSheetN(int n);

  /// No description provided for @sectionOptions.
  ///
  /// In en, this message translates to:
  /// **'Section options'**
  String get sectionOptions;

  /// No description provided for @tagTodo.
  ///
  /// In en, this message translates to:
  /// **'To-do'**
  String get tagTodo;

  /// No description provided for @tagImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get tagImportant;

  /// No description provided for @tagQuestion.
  ///
  /// In en, this message translates to:
  /// **'Question'**
  String get tagQuestion;

  /// No description provided for @tagLater.
  ///
  /// In en, this message translates to:
  /// **'Remind later'**
  String get tagLater;

  /// No description provided for @tagClear.
  ///
  /// In en, this message translates to:
  /// **'Remove tags'**
  String get tagClear;

  /// No description provided for @tasksTitle.
  ///
  /// In en, this message translates to:
  /// **'Tasks & tags'**
  String get tasksTitle;

  /// No description provided for @tasksOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get tasksOpen;

  /// No description provided for @tasksDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get tasksDone;

  /// No description provided for @tasksAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get tasksAll;

  /// No description provided for @tasksAllTags.
  ///
  /// In en, this message translates to:
  /// **'All tags'**
  String get tasksAllTags;

  /// No description provided for @tasksAllNotebooks.
  ///
  /// In en, this message translates to:
  /// **'All notebooks'**
  String get tasksAllNotebooks;

  /// No description provided for @tasksAllSections.
  ///
  /// In en, this message translates to:
  /// **'All sections'**
  String get tasksAllSections;

  /// No description provided for @tasksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching tasks or tags.'**
  String get tasksEmpty;

  /// No description provided for @tasksMarkDone.
  ///
  /// In en, this message translates to:
  /// **'Mark done'**
  String get tasksMarkDone;

  /// No description provided for @tasksEmptyParagraph.
  ///
  /// In en, this message translates to:
  /// **'(empty paragraph)'**
  String get tasksEmptyParagraph;

  /// No description provided for @tasksOpenPage.
  ///
  /// In en, this message translates to:
  /// **'Open page'**
  String get tasksOpenPage;

  /// No description provided for @tasksSummary.
  ///
  /// In en, this message translates to:
  /// **'{open} open · {done} done'**
  String tasksSummary(int open, int done);

  /// No description provided for @noteToolType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get noteToolType;

  /// No description provided for @noteToolPen.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get noteToolPen;

  /// No description provided for @noteToolHighlighter.
  ///
  /// In en, this message translates to:
  /// **'Highlighter'**
  String get noteToolHighlighter;

  /// No description provided for @noteToolLasso.
  ///
  /// In en, this message translates to:
  /// **'Lasso select'**
  String get noteToolLasso;

  /// No description provided for @noteInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get noteInsert;

  /// No description provided for @noteInsertPdf.
  ///
  /// In en, this message translates to:
  /// **'PDF to write on'**
  String get noteInsertPdf;

  /// No description provided for @noteInsertImage.
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get noteInsertImage;

  /// No description provided for @noteInsertPdfFailed.
  ///
  /// In en, this message translates to:
  /// **'The file could not be opened. If it has a password, unlock it from the library first.'**
  String get noteInsertPdfFailed;

  /// No description provided for @noteInsertFailed.
  ///
  /// In en, this message translates to:
  /// **'The file could not be inserted.'**
  String get noteInsertFailed;

  /// No description provided for @noteRemovePdf.
  ///
  /// In en, this message translates to:
  /// **'Remove inserted PDF'**
  String get noteRemovePdf;

  /// No description provided for @noteRemovePdfConfirm.
  ///
  /// In en, this message translates to:
  /// **'The pages of “{name}” leave this page with everything written on them. You can undo this.'**
  String noteRemovePdfConfirm(String name);

  /// No description provided for @notePdfPageN.
  ///
  /// In en, this message translates to:
  /// **'{name} — page {n}'**
  String notePdfPageN(String name, int n);

  /// No description provided for @noteEditTable.
  ///
  /// In en, this message translates to:
  /// **'Edit table'**
  String get noteEditTable;

  /// No description provided for @noteSelectionCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item selected} other{{count} items selected}}'**
  String noteSelectionCount(int count);

  /// No description provided for @noteLassoHint.
  ///
  /// In en, this message translates to:
  /// **'Draw around what you want to select, or tap it.'**
  String get noteLassoHint;

  /// No description provided for @noteTwoFingers.
  ///
  /// In en, this message translates to:
  /// **'Drag with two fingers to scroll.'**
  String get noteTwoFingers;

  /// No description provided for @noteClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get noteClearSelection;

  /// No description provided for @exportWordDocx.
  ///
  /// In en, this message translates to:
  /// **'Export to Word'**
  String get exportWordDocx;

  /// No description provided for @noteDocxNotConverted.
  ///
  /// In en, this message translates to:
  /// **'Not shown in Word (export the page to PDF to see it):'**
  String get noteDocxNotConverted;

  /// No description provided for @noteDocxInk.
  ///
  /// In en, this message translates to:
  /// **'{n, plural, =1{1 pen or highlighter stroke} other{{n} pen and highlighter strokes}}'**
  String noteDocxInk(int n);

  /// No description provided for @noteDocxPdf.
  ///
  /// In en, this message translates to:
  /// **'The inserted PDF “{name}” ({pages} p.) and what is written on it'**
  String noteDocxPdf(String name, int pages);

  /// No description provided for @noteDocxTurned.
  ///
  /// In en, this message translates to:
  /// **'{n} turned pictures or tables, placed upright'**
  String noteDocxTurned(int n);

  /// No description provided for @officeTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is over the import limit (100 MB), or its compressed content unpacks to an unreasonable size.'**
  String get officeTooLarge;

  /// No description provided for @incomingTooLarge.
  ///
  /// In en, this message translates to:
  /// **'This file is larger than 1 GB and cannot be opened in the app.'**
  String get incomingTooLarge;

  /// No description provided for @incomingBlocked.
  ///
  /// In en, this message translates to:
  /// **'This file could not be opened: the app only opens files that other apps share securely.'**
  String get incomingBlocked;

  /// No description provided for @linkBlocked.
  ///
  /// In en, this message translates to:
  /// **'This link is not opened: only web (https), e-mail and phone links are allowed.'**
  String get linkBlocked;

  /// No description provided for @linkInsecureTitle.
  ///
  /// In en, this message translates to:
  /// **'Unencrypted link'**
  String get linkInsecureTitle;

  /// No description provided for @linkInsecureBody.
  ///
  /// In en, this message translates to:
  /// **'This link uses plain http, without encryption:\n{url}\n\nOpen it in the browser?'**
  String linkInsecureBody(String url);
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
