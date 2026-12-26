// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Arabic PDF Editor';

  @override
  String get navLibrary => 'Library';

  @override
  String get navTools => 'Tools';

  @override
  String get navSignatures => 'Signatures';

  @override
  String get navFonts => 'Fonts';

  @override
  String get navSettings => 'Settings';

  @override
  String get openPdf => 'Open PDF';

  @override
  String get libraryEmptyTitle => 'Your library is empty';

  @override
  String get libraryEmptyBody =>
      'Open a PDF, Word, Excel or PowerPoint file to get started. Files you open appear here with their cover.';

  @override
  String get searchFiles => 'Search files';

  @override
  String get sortRecent => 'Recent';

  @override
  String get sortName => 'Name';

  @override
  String get actionOpen => 'Open';

  @override
  String get actionEdit => 'Edit & annotate';

  @override
  String get actionFillForm => 'Fill form';

  @override
  String get actionChangeCover => 'Change cover';

  @override
  String get actionResetCover => 'Restore original cover';

  @override
  String get actionShare => 'Share';

  @override
  String get actionPrint => 'Print';

  @override
  String get actionSaveToDevice => 'Save a copy to device';

  @override
  String get actionRename => 'Rename';

  @override
  String get actionRemove => 'Remove from library';

  @override
  String get actionDeleteFile => 'Delete file';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionSave => 'Save';

  @override
  String get actionDone => 'Done';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionAdd => 'Add';

  @override
  String get actionApply => 'Apply';

  @override
  String get actionClear => 'Clear';

  @override
  String get actionUndo => 'Undo';

  @override
  String get actionRedo => 'Redo';

  @override
  String get actionPickFile => 'Choose PDF';

  @override
  String get actionPickFiles => 'Choose PDF files';

  @override
  String get actionPickImages => 'Choose images';

  @override
  String get actionOk => 'OK';

  @override
  String get actionClose => 'Close';

  @override
  String get actionTools => 'PDF tools';

  @override
  String pages(int count) {
    return '$count pages';
  }

  @override
  String pageOf(int current, int total) {
    return 'Page $current of $total';
  }

  @override
  String get passwordRequired => 'Password required';

  @override
  String get passwordPrompt => 'This PDF is protected. Enter its password.';

  @override
  String get password => 'Password';

  @override
  String get wrongPassword => 'Wrong password';

  @override
  String get errorOpenFile => 'Could not open the file';

  @override
  String errorGeneric(String message) {
    return 'Something went wrong: $message';
  }

  @override
  String savedTo(String name) {
    return 'Saved: $name';
  }

  @override
  String get saving => 'Saving…';

  @override
  String get processing => 'Processing…';

  @override
  String get fileName => 'File name';

  @override
  String get confirmDeleteTitle => 'Delete?';

  @override
  String get confirmDeleteBody => 'This cannot be undone.';

  @override
  String get coverUpdated => 'Cover updated';

  @override
  String get openResult => 'Open';

  @override
  String get toolMerge => 'Merge PDFs';

  @override
  String get toolMergeDesc => 'Combine several files into one';

  @override
  String get toolSplit => 'Split / extract pages';

  @override
  String get toolSplitDesc => 'Split by ranges or extract selected pages';

  @override
  String get toolOrganize => 'Organize pages';

  @override
  String get toolOrganizeDesc => 'Rotate, delete and reorder pages';

  @override
  String get toolCompress => 'Compress PDF';

  @override
  String get toolCompressDesc => 'Reduce file size';

  @override
  String get toolUnlock => 'Unlock PDF';

  @override
  String get toolUnlockDesc => 'Remove the password (you must know it)';

  @override
  String get toolProtect => 'Protect PDF';

  @override
  String get toolProtectDesc => 'Add a password to a file';

  @override
  String get toolPageNumbers => 'Page numbers';

  @override
  String get toolPageNumbersDesc => 'Add numbers with position, size and font';

  @override
  String get toolWatermark => 'Watermark';

  @override
  String get toolWatermarkDesc => 'Text or image with opacity control';

  @override
  String get toolImagesToPdf => 'Images to PDF';

  @override
  String get toolImagesToPdfDesc => 'Create a PDF from photos';

  @override
  String get toolPdfToImages => 'PDF to images';

  @override
  String get toolPdfToImagesDesc => 'Export pages as JPG or PNG';

  @override
  String get toolCategoryOrganize => 'Organize';

  @override
  String get toolCategoryOptimize => 'Optimize & security';

  @override
  String get toolCategoryEdit => 'Edit & stamp';

  @override
  String get toolCategoryConvert => 'Convert';

  @override
  String get toolCategoryComingSoon => 'Coming soon';

  @override
  String get toolOcr => 'Text from image (OCR)';

  @override
  String get toolCv => 'CV & cover letter';

  @override
  String get toolOffice => 'Word / Excel / PowerPoint';

  @override
  String get toolCloud => 'Cloud & backup';

  @override
  String get comingSoon => 'Coming in a future version';

  @override
  String selectedFiles(int count) {
    return '$count files selected';
  }

  @override
  String get mergeNeedTwo => 'Choose at least two files';

  @override
  String get outputName => 'Output file name';

  @override
  String get run => 'Start';

  @override
  String get splitMode => 'Mode';

  @override
  String get splitModeExtract => 'Extract pages into one file';

  @override
  String get splitModeRanges => 'One file per range';

  @override
  String get splitModeEvery => 'Split every N pages';

  @override
  String get pageRanges => 'Pages (e.g. 1-3, 5, 8-10)';

  @override
  String get everyN => 'Pages per file';

  @override
  String get invalidRanges => 'Invalid page ranges';

  @override
  String filesCreated(int count) {
    return '$count files created';
  }

  @override
  String get rotateLeft => 'Rotate left';

  @override
  String get rotateRight => 'Rotate right';

  @override
  String get selectAll => 'Select all';

  @override
  String get organizeHint => 'Long-press and drag to reorder. Tap to select.';

  @override
  String get cannotDeleteAll => 'A PDF must keep at least one page';

  @override
  String get compressLevel => 'Compression';

  @override
  String get compressLossless => 'Lossless (keeps text selectable)';

  @override
  String get compressStrong => 'Strong (converts pages to images)';

  @override
  String get imageQuality => 'Image quality';

  @override
  String get resolution => 'Resolution';

  @override
  String sizeBeforeAfter(String before, String after) {
    return '$before → $after';
  }

  @override
  String get unlockDone => 'Password removed';

  @override
  String get notEncrypted => 'This file is not password-protected';

  @override
  String get newPassword => 'New password';

  @override
  String get confirmPassword => 'Confirm password';

  @override
  String get passwordsDontMatch => 'Passwords do not match';

  @override
  String get position => 'Position';

  @override
  String get posTopLeft => 'Top left';

  @override
  String get posTopCenter => 'Top center';

  @override
  String get posTopRight => 'Top right';

  @override
  String get posBottomLeft => 'Bottom left';

  @override
  String get posBottomCenter => 'Bottom center';

  @override
  String get posBottomRight => 'Bottom right';

  @override
  String get posCenter => 'Center';

  @override
  String get posTiled => 'Tiled';

  @override
  String get fontSize => 'Font size';

  @override
  String get font => 'Font';

  @override
  String get color => 'Color';

  @override
  String get opacity => 'Opacity';

  @override
  String get rotation => 'Rotation';

  @override
  String get margin => 'Margin';

  @override
  String get startNumber => 'Start at';

  @override
  String get numberFormat => 'Number style';

  @override
  String get arabicDigits => 'Arabic-Indic digits (١٢٣)';

  @override
  String get skipFirstPage =>
      'Hide header, footer and number on the first page (cover)';

  @override
  String get watermarkText => 'Watermark text';

  @override
  String get watermarkType => 'Type';

  @override
  String get typeText => 'Text';

  @override
  String get typeImage => 'Image';

  @override
  String get chooseImage => 'Choose image';

  @override
  String get scale => 'Scale';

  @override
  String get pageSize => 'Page size';

  @override
  String get pageSizeFit => 'Fit to image';

  @override
  String get imageFormat => 'Image format';

  @override
  String imagesExported(int count) {
    return '$count images exported';
  }

  @override
  String get shareAll => 'Share all';

  @override
  String get allPages => 'All pages';

  @override
  String get toolText => 'Text';

  @override
  String get toolSelect => 'Select';

  @override
  String get toolPan => 'Move & zoom';

  @override
  String get toolHighlight => 'Highlight';

  @override
  String get toolUnderline => 'Underline';

  @override
  String get toolStrike => 'Strikethrough';

  @override
  String get toolNote => 'Note';

  @override
  String get toolInk => 'Draw';

  @override
  String get toolImage => 'Image';

  @override
  String get toolSignature => 'Signature';

  @override
  String get toolEraser => 'Eraser';

  @override
  String get editText => 'Edit text';

  @override
  String get typeHere => 'Type here…';

  @override
  String get noteHint => 'Write a note…';

  @override
  String get textDirection => 'Direction';

  @override
  String get dirAuto => 'Auto';

  @override
  String get dirRtl => 'Right-to-left';

  @override
  String get dirLtr => 'Left-to-right';

  @override
  String get alignStart => 'Align start';

  @override
  String get alignCenter => 'Align center';

  @override
  String get alignEnd => 'Align end';

  @override
  String get bold => 'Bold';

  @override
  String get strokeWidth => 'Thickness';

  @override
  String get unsavedChanges => 'Discard unsaved changes?';

  @override
  String get discard => 'Discard';

  @override
  String get saveAsNew => 'Save as new file';

  @override
  String get overwrite => 'Overwrite original';

  @override
  String get editorSaved => 'Changes saved into the PDF';

  @override
  String get noSignatures => 'No saved signatures yet';

  @override
  String get newSignature => 'New signature';

  @override
  String get drawSignature => 'Draw';

  @override
  String get typeSignature => 'Type';

  @override
  String get signatureName => 'Your name';

  @override
  String get signHere => 'Sign here';

  @override
  String get signatureSaved => 'Signature saved';

  @override
  String get chooseSignature => 'Choose a signature';

  @override
  String get formNoFields => 'This PDF has no fillable form fields';

  @override
  String get formFlatten => 'Flatten (make values permanent)';

  @override
  String get formSaved => 'Form saved';

  @override
  String formFieldsCount(int count) {
    return '$count fields';
  }

  @override
  String get fontsBuiltIn => 'Built-in fonts';

  @override
  String get fontsUser => 'My fonts';

  @override
  String get fontsImport => 'Import font file (.ttf / .otf)';

  @override
  String get fontsDownloadUrl => 'Download from a direct link';

  @override
  String get fontsBrowse => 'Browse trusted font sites';

  @override
  String get fontsUrlHint => 'https://…/font.ttf';

  @override
  String fontsImported(String name) {
    return 'Font added: $name';
  }

  @override
  String get fontsInvalid => 'This is not a valid TTF/OTF font';

  @override
  String get fontsPreview => 'بسم الله الرحمن الرحيم — Hello 123';

  @override
  String get fontsLicenseNote =>
      'Make sure you have the right to use and embed any font you import.';

  @override
  String get fontsOtfNote =>
      'OTF fonts use the native engine; TTF is recommended for best compatibility.';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsLanguageSystem => 'System default';

  @override
  String get settingsTheme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsDefaultFont => 'Default text font';

  @override
  String get settingsArabicEngine => 'Arabic text engine';

  @override
  String get engineNative => 'Native (HarfBuzz) – best quality';

  @override
  String get engineCompat => 'Compatibility (built-in shaper)';

  @override
  String get settingsAbout => 'About';

  @override
  String get aboutDeveloper => 'Developer';

  @override
  String get developerName => 'Murshed Al-Salehi';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get aboutDescription =>
      'A professional, offline PDF toolkit built for Arabic: correct letter shaping, right-to-left text and embedded fonts in every file you export.';

  @override
  String get aboutPrivacy =>
      'Privacy: no file is uploaded to any server. No accounts, no ads, no tracking.';

  @override
  String get aboutLicenses => 'Open-source licenses';

  @override
  String get printing => 'Preparing to print…';

  @override
  String get eyedropper => 'Eyedropper';

  @override
  String get eyedropperHint => 'Drag to pick a color';

  @override
  String get eyedropperFromPage => 'Pick a color from the page';

  @override
  String get eyedropperFromImage => 'Pick a color from an image';

  @override
  String get useColor => 'Use color';

  @override
  String get colorSpectrum => 'Spectrum';

  @override
  String get colorSwatches => 'Swatches';

  @override
  String get recentColors => 'Recent colors';

  @override
  String get savedColors => 'Saved colors';

  @override
  String get saveColor => 'Save';

  @override
  String get savedColorsEmpty =>
      'Save colors you use often. Long-press a saved color to remove it.';

  @override
  String get customColor => 'Custom color';

  @override
  String get toolCategoryCreate => 'Create';

  @override
  String get toolCreateDocument => 'Create a document';

  @override
  String get toolCreateDocumentDesc =>
      'Write an A4 document in Arabic or English and export it as PDF';

  @override
  String get newDocument => 'New document';

  @override
  String get untitledDocument => 'Untitled document';

  @override
  String get documentsEmpty =>
      'No documents yet. Create one to write a letter, report or CV and export it as a PDF.';

  @override
  String get deleteDocumentConfirm => 'Delete this document?';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get exportPdf => 'Export PDF';

  @override
  String get preview => 'Preview';

  @override
  String get saveToLibrary => 'Save to library';

  @override
  String get rendering => 'Creating PDF…';

  @override
  String get pageSetup => 'Page setup';

  @override
  String get pageSizeA4 => 'A4 · 210 × 297 mm';

  @override
  String get marginTopBottom => 'Top/bottom margin';

  @override
  String get marginSides => 'Side margins';

  @override
  String get lineSpacing => 'Line spacing';

  @override
  String get defaultDirection => 'Default text direction';

  @override
  String get docTitleHint => 'Title';

  @override
  String get docBodyHint => 'Start writing…';

  @override
  String get paragraph => 'Paragraph';

  @override
  String get heading1 => 'Heading 1';

  @override
  String get heading2 => 'Heading 2';

  @override
  String get heading3 => 'Heading 3';

  @override
  String get quote => 'Quote';

  @override
  String get bulletList => 'Bulleted list';

  @override
  String get numberedList => 'Numbered list';

  @override
  String get blockStyle => 'Paragraph style';

  @override
  String get italic => 'Italic';

  @override
  String get textColor => 'Text color';

  @override
  String get highlightColor => 'Highlight color';

  @override
  String get chooseColor => 'Choose color…';

  @override
  String get removeHighlight => 'Remove highlight';

  @override
  String get clearFormatting => 'Clear formatting';

  @override
  String get alignJustify => 'Justify';

  @override
  String get insert => 'Insert';

  @override
  String get divider => 'Divider';

  @override
  String get pageBreak => 'Page break';

  @override
  String get moveUp => 'Move up';

  @override
  String get moveDown => 'Move down';

  @override
  String get deleteBlock => 'Delete block';

  @override
  String get smaller => 'Smaller';

  @override
  String get larger => 'Larger';

  @override
  String get printLayout => 'Print layout (A4)';

  @override
  String get layers => 'Layers';

  @override
  String get addLayer => 'Add layer';

  @override
  String get layerDefaultName => 'Layer';

  @override
  String get renameLayer => 'Rename layer';

  @override
  String get mergeDown => 'Merge down';

  @override
  String get deleteLayer => 'Delete layer';

  @override
  String get deleteLayerConfirm => 'Delete this layer and everything on it?';

  @override
  String get showLayer => 'Show';

  @override
  String get hideLayer => 'Hide';

  @override
  String get lockLayer => 'Lock';

  @override
  String get unlockLayer => 'Unlock';

  @override
  String get layerLocked => 'The active layer is locked or hidden';

  @override
  String get moveToLayer => 'Move to layer';

  @override
  String get activeLayer => 'Active layer';

  @override
  String get layersHint =>
      'Edits stay separate from the PDF until you save. Drag to reorder layers.';

  @override
  String get editsRestored => 'Your previous edits were restored';

  @override
  String get discardEdits => 'Discard all edits';

  @override
  String get discardEditsConfirm =>
      'Remove all layers and edits for this file? The PDF itself is not changed.';

  @override
  String get keepEditable => 'Edits stay saved and editable';

  @override
  String get toolMarker => 'Marker';

  @override
  String get toolShape => 'Shapes';

  @override
  String get shapeRect => 'Rectangle';

  @override
  String get shapeEllipse => 'Ellipse';

  @override
  String get shapeLine => 'Line';

  @override
  String get shapeArrow => 'Arrow';

  @override
  String get fill => 'Fill';

  @override
  String get noFill => 'No fill';

  @override
  String get lineColor => 'Line color';

  @override
  String get dashed => 'Dashed';

  @override
  String get eraserObject => 'Whole object';

  @override
  String get eraserPartial => 'Partial';

  @override
  String get eraserSize => 'Size';

  @override
  String get bringToFront => 'Bring to front';

  @override
  String get sendToBack => 'Send to back';

  @override
  String get editImage => 'Edit image';

  @override
  String get crop => 'Crop';

  @override
  String get perspective => 'Perspective';

  @override
  String get filter => 'Filter';

  @override
  String get filterOriginal => 'Original';

  @override
  String get filterGray => 'Grayscale';

  @override
  String get filterDocument => 'Document';

  @override
  String get aspectFree => 'Free';

  @override
  String get reset => 'Reset';

  @override
  String get perspectiveHint =>
      'Drag the four corners onto the edges of the document';

  @override
  String get cropHint => 'Drag the corners or edges to crop';

  @override
  String get insertBlankPage => 'Insert blank page';

  @override
  String get addPagesFromFile => 'Add pages from a file';

  @override
  String get cropPage => 'Crop page';

  @override
  String get removeCrop => 'Remove crop';

  @override
  String get applyToSelected => 'Apply to all selected pages';

  @override
  String get organizeHint2 =>
      'Tap to select. Long-press and drag to move; selected pages move together.';

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get blankPage => 'Blank page';

  @override
  String get clearSelection => 'Clear selection';

  @override
  String get moreActions => 'More';

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'Empty',
    );
    return '$_temp0';
  }

  @override
  String get pageOrientation => 'Orientation';

  @override
  String get portrait => 'Portrait';

  @override
  String get landscape => 'Landscape';

  @override
  String get margins => 'Margins';

  @override
  String get marginNarrow => 'Narrow';

  @override
  String get marginNormal => 'Normal';

  @override
  String get marginWide => 'Wide';

  @override
  String get marginCustom => 'Custom';

  @override
  String a4Details(String mm, String pt) {
    return 'A4 · $mm mm · $pt pt';
  }

  @override
  String exportImages300(String dpi) {
    return 'Export as PNG images ($dpi)';
  }

  @override
  String imagesExportedSize(int count, String size) {
    return '$count images · $size px each';
  }

  @override
  String get switchToRtl => 'Switch paragraph to Arabic (right-to-left)';

  @override
  String get switchToLtr => 'Switch paragraph to English (left-to-right)';

  @override
  String get addFonts => 'Add fonts…';

  @override
  String get insertSignature => 'Handwritten signature';

  @override
  String printPreviewInfo(String pages, String size) {
    return '$pages · $size';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get blendMode => 'Blend mode';

  @override
  String get blendNormal => 'Normal';

  @override
  String get blendMultiply => 'Multiply';

  @override
  String get blendScreen => 'Screen';

  @override
  String get blendOverlay => 'Overlay';

  @override
  String get blendDarken => 'Darken';

  @override
  String get blendLighten => 'Lighten';

  @override
  String get blendColorDodge => 'Color dodge';

  @override
  String get blendColorBurn => 'Color burn';

  @override
  String get blendHardLight => 'Hard light';

  @override
  String get blendSoftLight => 'Soft light';

  @override
  String get blendDifference => 'Difference';

  @override
  String get blendExclusion => 'Exclusion';

  @override
  String get stepForward => 'Bring forward';

  @override
  String get stepBackward => 'Send backward';

  @override
  String get textStyle => 'Text style';

  @override
  String get letterSpacing => 'Letter spacing';

  @override
  String get letterSpacingHint =>
      'Large letter spacing can separate joined Arabic letters.';

  @override
  String get shadow => 'Shadow';

  @override
  String get shadowOffset => 'Shadow offset';

  @override
  String get brushPressure => 'Pressure brush';

  @override
  String get brushPressureHint =>
      'Width follows stylus pressure, or drawing speed with a finger.';

  @override
  String get stylusOnly => 'Stylus only (fingers pan)';

  @override
  String get straightenLines => 'Straighten lines';

  @override
  String get toolMarkup => 'Mark text';

  @override
  String get toolStamp => 'Stamp';

  @override
  String get addStamp => 'Add stamp';

  @override
  String get stampPresets => 'Ready stamps';

  @override
  String get stampCustom => 'Custom text';

  @override
  String get stampDate => 'Add today\'s date';

  @override
  String get layerItems => 'Items of this layer on this page';

  @override
  String get noLayerItems => 'No items on this page.';

  @override
  String get itemsMoreTools => 'More tools';

  @override
  String get adjust => 'Adjust';

  @override
  String get brightness => 'Brightness';

  @override
  String get contrast => 'Contrast';

  @override
  String get saturation => 'Saturation';

  @override
  String get aspectCustom => 'Custom';

  @override
  String get aspectCustomTitle => 'Custom ratio';

  @override
  String get ratioWidth => 'Width';

  @override
  String get ratioHeight => 'Height';

  @override
  String get blankCanvas => 'Blank canvas';

  @override
  String get blankCanvasHint =>
      'Start a design from scratch on an empty page of any size.';

  @override
  String get canvasSize => 'Size';

  @override
  String get canvasSquare => 'Square';

  @override
  String get canvasStory => 'Story 9:16';

  @override
  String get canvasSlide => 'Slide 16:9';

  @override
  String get canvasCustom => 'Custom size';

  @override
  String get canvasUnit => 'Unit';

  @override
  String get unitMm => 'mm';

  @override
  String get unitPx => 'px';

  @override
  String get unitPt => 'pt';

  @override
  String get backgroundColor => 'Background';

  @override
  String get pagesCount => 'Pages';

  @override
  String get createCanvas => 'Create and design';

  @override
  String get canvasFileName => 'Canvas';

  @override
  String get addBlankPageEnd => 'Add a blank page at the end';

  @override
  String get pageAdded => 'Page added';

  @override
  String get perspectivePage => 'Straighten page (perspective)';

  @override
  String get exportOptions => 'Export…';

  @override
  String get exportTitle => 'Export options';

  @override
  String get exportPdfPrint => 'PDF for print';

  @override
  String get exportPdfPrintDesc => 'Full quality, text and vectors kept.';

  @override
  String get exportPdfWeb => 'PDF for web';

  @override
  String get exportPdfWebDesc =>
      'Smallest size: pages become compressed images.';

  @override
  String get exportPng => 'PNG images';

  @override
  String get exportPngDesc => 'Lossless, sharp text.';

  @override
  String get exportJpg => 'JPG images';

  @override
  String get exportJpgDesc => 'Smaller files for sharing.';

  @override
  String get webQuality => 'Quality';

  @override
  String get exportPages => 'Pages';

  @override
  String get pagesAll => 'All';

  @override
  String get pagesCurrent => 'Current page';

  @override
  String get pagesRange => 'Range';

  @override
  String get pagesRangeHint => 'e.g. 1-3, 5';

  @override
  String get invalidPageRange => 'Invalid page range';

  @override
  String get exportAction => 'Export';

  @override
  String exportedFile(String size) {
    return 'Exported: $size';
  }

  @override
  String get actionCopy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get colorBlack => 'Black';

  @override
  String get colorWhite => 'White';

  @override
  String get toolOcrDesc => 'Offline Arabic & English text recognition';

  @override
  String get ocrChoosePage => 'Page number';

  @override
  String get ocrRunning => 'Recognizing text on the device…';

  @override
  String get ocrNoText =>
      'No text was found. Try cropping or straightening the image.';

  @override
  String get ocrDocTitle => 'Scanned text';

  @override
  String get ocrLayerName => 'Scanned text';

  @override
  String get ocrOfflineNote =>
      'Runs on your device — after a one-time language download, no internet needed. No cloud, no AI writing.';

  @override
  String get ocrSource => 'Scanned image';

  @override
  String get ocrFromGallery => 'Gallery';

  @override
  String get ocrFromCamera => 'Camera';

  @override
  String get ocrFromPdf => 'PDF page';

  @override
  String get ocrCropImage => 'Crop';

  @override
  String get ocrStraighten => 'Straighten (4 corners)';

  @override
  String get ocrLanguage => 'Text language';

  @override
  String get ocrLangArabic => 'Arabic';

  @override
  String get ocrLangEnglish => 'English';

  @override
  String get ocrLangBoth => 'Both';

  @override
  String get ocrSingleBlock => 'Single text block';

  @override
  String get ocrSingleBlockDesc => 'For a cropped paragraph or one column';

  @override
  String get ocrExtract => 'Extract text';

  @override
  String get ocrResult => 'Raw text (editable)';

  @override
  String ocrConfidence(String value) {
    return 'Confidence $value';
  }

  @override
  String get ocrReviewHint =>
      'Recognition is never perfect: review and correct the text by hand.';

  @override
  String get ocrToDocument => 'To A4 document';

  @override
  String get ocrToPdfPage => 'To PDF page';

  @override
  String get toolRedact => 'Redact';

  @override
  String get redactHint => 'Drag over text or images to hide them permanently';

  @override
  String get redactConfirmTitle => 'Apply redaction?';

  @override
  String redactConfirmBody(String pages) {
    return 'Pages $pages will be flattened into images so the hidden content is permanently removed and cannot be selected or copied. Text on those pages will no longer be selectable.';
  }

  @override
  String get redactApply => 'Apply';

  @override
  String get toolTemplates => 'Design templates';

  @override
  String get toolTemplatesDesc =>
      'Invoice, report, contract, letter, card, poster';

  @override
  String get tplIntro =>
      'Pick a template: it opens in the layers studio where every text, logo, color and shape can be moved, edited and exported as PDF. The sample text is only a guide — replace it with your own.';

  @override
  String get tplInvoice => 'Invoice';

  @override
  String get tplInvoiceDesc => 'Items table, totals and payment details';

  @override
  String get tplQuote => 'Quotation / proposal';

  @override
  String get tplQuoteDesc => 'Priced offer with validity and terms';

  @override
  String get tplReport => 'Report';

  @override
  String get tplReportDesc => 'Cover page and structured sections';

  @override
  String get tplContract => 'Contract';

  @override
  String get tplContractDesc => 'Parties, clauses and signature blocks';

  @override
  String get tplLetter => 'Formal letter';

  @override
  String get tplLetterDesc => 'Letterhead, subject, body and signature';

  @override
  String get tplBusinessCard => 'Business card';

  @override
  String get tplBusinessCardDesc => '85 × 55 mm, front and back';

  @override
  String get tplPoster => 'Poster';

  @override
  String get tplPosterDesc => 'A3 event or announcement poster';

  @override
  String get tplLayerBackground => 'Background & shapes';

  @override
  String get tplLayerContent => 'Text & logo';

  @override
  String get tplHeadingFont => 'Headings font';

  @override
  String get tplBodyFont => 'Body font';

  @override
  String get tplOpenInStudio => 'Open in studio';

  @override
  String get tplContentLanguage => 'Content language';

  @override
  String get tplArabicRtl => 'Arabic (RTL)';

  @override
  String get tplEnglishLtr => 'English (LTR)';

  @override
  String get tplAccent => 'Main color';

  @override
  String get rename => 'Rename';

  @override
  String get toolCvDesc => 'ATS-friendly CV builder, written by hand';

  @override
  String get cvDefaultName => 'CV';

  @override
  String get cvNew => 'New CV';

  @override
  String get cvEmpty =>
      'No CVs yet. Create one: pick a layout and a field, then write your own details. Everything stays on your device.';

  @override
  String get cvDeleteConfirm => 'Delete this CV?';

  @override
  String get cvTemplate => 'Layout';

  @override
  String get cvSector => 'Field';

  @override
  String get cvStartWithSample => 'Start with guide content';

  @override
  String get cvSampleNote =>
      'Simple sample text that shows what goes where — replace or clear it. No AI writing.';

  @override
  String get cvCreate => 'Create';

  @override
  String get cvTplChronological => 'Reverse-chronological';

  @override
  String get cvTplChronologicalDesc =>
      'Latest job first — the most common layout';

  @override
  String get cvTplFunctional => 'Functional';

  @override
  String get cvTplFunctionalDesc =>
      'Skills and achievements first; roles listed briefly';

  @override
  String get cvTplHybrid => 'Hybrid';

  @override
  String get cvTplHybridDesc => 'Core skills summary, then detailed experience';

  @override
  String get cvTplAcademic => 'Academic / Biodata';

  @override
  String get cvTplAcademicDesc =>
      'Personal details and education first, centered header';

  @override
  String get cvSectorTech => 'Technology';

  @override
  String get cvSectorEngineering => 'Engineering';

  @override
  String get cvSectorManagement => 'Management';

  @override
  String get cvSectorFinance => 'Finance';

  @override
  String get cvSectorHealth => 'Healthcare';

  @override
  String get cvSectorEducation => 'Education';

  @override
  String get cvSectorSales => 'Sales';

  @override
  String get cvSectorFreelance => 'Freelance';

  @override
  String get cvSecObjective => 'Summary / objective';

  @override
  String get cvSecPersonal => 'Personal details';

  @override
  String get cvSecExperience => 'Experience';

  @override
  String get cvSecEducation => 'Education';

  @override
  String get cvSecProjects => 'Projects';

  @override
  String get cvSecSkills => 'Skills';

  @override
  String get cvSecCertificates => 'Certificates';

  @override
  String get cvSecLanguages => 'Languages';

  @override
  String get cvSecAchievements => 'Achievements';

  @override
  String get cvSecHobbies => 'Hobbies & interests';

  @override
  String get cvTabContent => 'Content';

  @override
  String get cvTabDesign => 'Design';

  @override
  String get cvTabLetter => 'Cover letter';

  @override
  String get cvTabPreview => 'Preview';

  @override
  String get cvTabCv => 'CV';

  @override
  String get cvExportCv => 'Export / print CV';

  @override
  String get cvExportLetter => 'Export / print cover letter';

  @override
  String get cvExportHint => 'A4 PDF, JPEG/PNG, print or share';

  @override
  String get cvExportPrint => 'Export, print, share';

  @override
  String get cvClearContent => 'Clear all content';

  @override
  String get cvClearContentConfirm =>
      'Every text field of the CV and cover letter will be emptied (design, photo and signature are kept).';

  @override
  String get cvClear => 'Clear';

  @override
  String get cvLoadSample => 'Load guide content for this field';

  @override
  String get cvLoadSampleConfirm =>
      'Your text will be replaced by the sample guide content.';

  @override
  String get cvManualNote =>
      'You write everything. Sample text is only a guide.';

  @override
  String get cvPersonalInfo => 'Name & contact';

  @override
  String get cvPhoto => 'Photo';

  @override
  String get cvRemovePhoto => 'Remove photo';

  @override
  String get cvSignature => 'Signature';

  @override
  String get cvChangeSignature => 'Change signature';

  @override
  String get cvFullName => 'Full name';

  @override
  String get cvJobTitle => 'Job title';

  @override
  String get cvEmail => 'Email';

  @override
  String get cvPhone => 'Phone';

  @override
  String get cvLocation => 'City, country';

  @override
  String get cvLinks => 'Links (LinkedIn, website…)';

  @override
  String get cvOnePerLine => 'One item per line';

  @override
  String get cvLabelValueHint => 'Label: value — one per line';

  @override
  String get cvSkillsHint => 'One skill per line, or Group: a, b, c';

  @override
  String get cvLanguagesHint => 'Language — level, one per line';

  @override
  String get cvHideSection => 'Hide section';

  @override
  String get cvShowSection => 'Show section';

  @override
  String get cvPeriod => 'Period';

  @override
  String get cvPlace => 'Place';

  @override
  String get cvDetails => 'Details / tasks';

  @override
  String get cvAddEntry => 'Add';

  @override
  String get cvRole => 'Job title';

  @override
  String get cvCompany => 'Company / employer';

  @override
  String get cvDegree => 'Degree / major';

  @override
  String get cvInstitution => 'University / school';

  @override
  String get cvProjectName => 'Project name';

  @override
  String get cvProjectRole => 'Role / tools';

  @override
  String get cvCertificate => 'Certificate / course';

  @override
  String get cvIssuer => 'Issuer';

  @override
  String get cvMargins => 'Margins';

  @override
  String get cvOnePage => 'Fit on one page';

  @override
  String get cvOnePageDesc => 'Tightens sizes and spacing automatically';

  @override
  String get cvShowPhoto => 'Show photo';

  @override
  String get cvShowSignature => 'Add signature';

  @override
  String get cvLetterSameStyle =>
      'Uses the same fonts, colors and header as your CV';

  @override
  String get cvLetterDate => 'Date';

  @override
  String get cvLetterRecipient => 'Recipient';

  @override
  String get cvLetterSubject => 'Subject';

  @override
  String get cvLetterGreeting => 'Greeting';

  @override
  String get cvLetterBody => 'Letter text';

  @override
  String get cvLetterBodyHint => 'Leave an empty line between paragraphs';

  @override
  String get cvLetterClosing => 'Closing';

  @override
  String get cvAtsNote => 'ATS-friendly: one column, real selectable text';

  @override
  String get replaceImage => 'Replace image';

  @override
  String get imageInsert => 'Insert';

  @override
  String get imageLift => 'Edit page image';

  @override
  String get imageInsertHint => 'Tap the page to add a picture';

  @override
  String get imageLiftHint =>
      'Drag a box around a picture in the page to move, crop, adjust, replace or delete it';

  @override
  String get imageLifted =>
      'The picture is now editable. A cover box hides the original underneath.';

  @override
  String get aboutNoAi =>
      'Made for people who create by hand: no generative AI, no account, no required cloud service. Everything works offline; cloud backup is optional.';

  @override
  String get aboutOcrEngine =>
      'Text recognition: Tesseract OCR (Apache 2.0) on the device; language data from tessdata_fast, downloaded once';

  @override
  String get cvTabLetterShort => 'Letter';

  @override
  String get tplResearchCover => 'Research cover';

  @override
  String get tplResearchCoverDesc =>
      'University, title, student and supervisor';

  @override
  String get tplWorksheet => 'Worksheet / quiz';

  @override
  String get tplWorksheetDesc => 'Header, score box, MCQ, true/false, answers';

  @override
  String get tplTimetable => 'Weekly timetable';

  @override
  String get tplTimetableDesc => '5 days × 7 periods with a break, landscape';

  @override
  String get tplCertificate => 'Certificate of appreciation';

  @override
  String get tplCertificateDesc => 'Editable name, signature line and seal';

  @override
  String get tplGroupBusiness => 'Business & personal';

  @override
  String get tplGroupEducation => 'Teachers & students';

  @override
  String get tplCertificateHint =>
      'Tip: add your saved signature and stamp with the Signature and Stamp tools, then drag them onto the line and the seal circle.';

  @override
  String get compressUpload => 'Assignment upload (Blackboard, Moodle…)';

  @override
  String get compressUploadDesc =>
      'Fits the size limit while staying readable; keeps text selectable whenever possible';

  @override
  String get compressUploadTarget => 'Maximum file size';

  @override
  String get compressUploadSuffix => 'for upload';

  @override
  String get compressUploadKeptText => 'Text and quality were kept (lossless).';

  @override
  String compressUploadRaster(int dpi) {
    return 'Pages were converted to images at $dpi DPI to fit the limit; text is readable but no longer selectable.';
  }

  @override
  String compressUploadFits(String mb) {
    return 'Ready to upload (under $mb MB)';
  }

  @override
  String compressUploadTooBig(String mb) {
    return 'Still above $mb MB — split the file or choose a larger limit';
  }

  @override
  String get ocrPacksTitle => 'OCR language data';

  @override
  String get ocrPacksFirstUse => 'Download language data once';

  @override
  String get ocrPacksExplain =>
      'To keep the app small, OCR language data is downloaded once on first use and saved on your device. After that, text recognition works fully offline. Only the language file is downloaded — your images and text never leave the device.';

  @override
  String get ocrPacksSettingsDesc =>
      'Download, import or remove Arabic / English data';

  @override
  String get ocrPackInstalled => 'Installed';

  @override
  String get ocrPackDownload => 'Download';

  @override
  String get ocrPackDownloading => 'Downloading';

  @override
  String get ocrPackImport => 'Import file';

  @override
  String get ocrPackImportInvalid =>
      'Choose an ara.traineddata or eng.traineddata file.';

  @override
  String ocrPackError(String error) {
    return 'Download failed ($error). Check the connection and try again, or import the file.';
  }

  @override
  String get toolOfficeImport => 'Open Word / Excel / PowerPoint';

  @override
  String get toolOfficeImportDesc =>
      'Convert .docx, .xlsx and .pptx to an editable PDF on the device';

  @override
  String get toolTextExport => 'PDF text to Word / TXT / HTML';

  @override
  String get toolTextExportDesc =>
      'Export the text of a PDF as an editable file';

  @override
  String get officePick => 'Choose a Word, Excel or PowerPoint file';

  @override
  String get officeFormats => 'DOCX • XLSX • PPTX';

  @override
  String get officeReading => 'Reading the file…';

  @override
  String get officeLegacy =>
      'Old Office formats (.doc, .xls, .ppt) are not supported. Open the file in Office or Google apps and save it as .docx, .xlsx or .pptx, then try again.';

  @override
  String get officeInvalid =>
      'This file could not be read. It may be damaged or password-protected.';

  @override
  String officeError(String error) {
    return 'Could not open the file: $error';
  }

  @override
  String get officePreview => 'Preview';

  @override
  String get officeOpenDoc => 'Open in the document editor';

  @override
  String get officeOpenStudio => 'Open in the studio';

  @override
  String get officeLocalNote =>
      'The file is converted on your device; nothing is uploaded. Word files become an A4 document you can edit; sheets and slides become editable studio pages. Complex layouts are approximated.';

  @override
  String officeDocSummary(int blocks, int images) {
    return '$blocks blocks • $images images';
  }

  @override
  String officeSheetSummary(int rows, int cols) {
    return '$rows rows × $cols columns';
  }

  @override
  String officeSlideSummary(int count) {
    return '$count slides';
  }

  @override
  String get officeSlideNote =>
      'Text boxes, shapes, pictures and tables stay movable in the studio.';

  @override
  String officeTruncated(int rows, int cols) {
    return 'Large sheet: only the first $rows rows and $cols columns were imported.';
  }

  @override
  String get officeLayerGrid => 'Background';

  @override
  String get officeLayerContent => 'Content';

  @override
  String get exportFormatDocx => 'Word document';

  @override
  String get exportFormatTxt => 'Plain text';

  @override
  String get exportFormatHtml => 'Web page';

  @override
  String get exportTextFormat => 'Format';

  @override
  String get exportTextReading => 'Extracting text…';

  @override
  String get exportTextEmpty => 'No text found in this PDF';

  @override
  String get exportTextEmptyHint =>
      'It is probably a scanned document. Use “Text from image (OCR)” first, then export.';

  @override
  String get exportTextNote =>
      'Exports the PDF\'s text layer on the device (Arabic letters are restored to normal characters). Layout, images and fonts are not kept.';

  @override
  String get cloudTitle => 'Cloud & backup (optional)';

  @override
  String get cloudSettingsDesc =>
      'Google Drive, Dropbox… through Android\'s file picker. No account needed.';

  @override
  String get cloudIntro =>
      'Optional. The app works fully offline and has no account. When the Google Drive, Dropbox or OneDrive apps are installed, they appear in Android\'s file picker: you choose what to import or where to save, and the app never sends anything by itself.';

  @override
  String get cloudFiles => 'Files';

  @override
  String get cloudImport => 'Import PDFs from the cloud';

  @override
  String get cloudImportDesc =>
      'Pick one or more files from Drive, Dropbox or the device';

  @override
  String cloudImported(int count) {
    return '$count files added to the library';
  }

  @override
  String get cloudSave => 'Save a PDF to the cloud';

  @override
  String get cloudSaveDesc =>
      'Choose a file from the library, then a Drive or Dropbox folder';

  @override
  String get cloudLibraryEmpty => 'The library is empty';

  @override
  String get cloudBackupSection => 'Backup & sync between devices';

  @override
  String get cloudBackup => 'Create a full backup';

  @override
  String get cloudBackupDesc =>
      'Library, documents, CVs, edit projects, signatures, fonts and settings in one .zip file';

  @override
  String get cloudBackupWorking => 'Creating the backup…';

  @override
  String cloudBackupSummary(int files, String size) {
    return '$files files • $size';
  }

  @override
  String get cloudSaveBackup => 'Save to Drive / Dropbox / device';

  @override
  String get cloudSaveBackupDesc => 'Choose the destination in the file picker';

  @override
  String get cloudRestore => 'Restore a backup';

  @override
  String get cloudRestoreDesc =>
      'Replaces the data on this device with a backup file';

  @override
  String cloudRestoreInvalid(String error) {
    return 'This is not a valid backup of this app ($error)';
  }

  @override
  String get cloudRestoreConfirmTitle => 'Replace the current data?';

  @override
  String cloudRestoreConfirm(String date, int files, String size) {
    return 'Backup from $date: $files files, $size.\n\nEverything currently in the app on this device will be replaced by the backup.';
  }

  @override
  String get cloudRestoreReady => 'Restore ready';

  @override
  String get cloudRestoreReadyDesc =>
      'The backup will be applied the next time the app starts. Close the app and open it again.';

  @override
  String get cloudLater => 'Later';

  @override
  String get cloudCloseApp => 'Close the app now';

  @override
  String get cloudSyncTip =>
      'To move your work between a phone and a tablet: create a backup here and save it to Drive or Dropbox, then on the other device choose “Restore a backup” and pick the same file.';

  @override
  String get toolCloudDesc => 'Import, save and back up with Drive or Dropbox';

  @override
  String get legalTerms => 'Terms of Use & Disclaimer';

  @override
  String get legalPrivacy => 'Privacy Policy';

  @override
  String get consentTitle => 'Before you start';

  @override
  String get consentLocal =>
      'This app is a local tool: your files are processed and stay on your device. No account, no ads, no tracking, and nothing is uploaded to any server.';

  @override
  String get consentResponsibility =>
      'You alone are fully responsible for the content of the files you edit, create, sign or share, and for having the right to use them.';

  @override
  String get consentProhibited =>
      'Using the app for forgery (documents, certificates, seals or signatures), infringing the rights of others, or any unlawful purpose is strictly prohibited.';

  @override
  String get consentPasswords =>
      'The unlock tool only works with the file\'s correct password; the app does not crack passwords.';

  @override
  String get consentFooter =>
      'By tapping the button you agree to the Terms of Use and the Privacy Policy. Your agreement is saved on this device only.';

  @override
  String get consentAccept => 'I agree and continue';

  @override
  String get unlockLegalNote =>
      'Unlock works only when you enter the file\'s correct password. Use it only on files you own or are authorized to open; the app does not crack or bypass passwords.';

  @override
  String get officeChoose => 'Choose file';

  @override
  String get editTextDirectly => 'Edit text directly';

  @override
  String get openFile => 'Open file';

  @override
  String get filterAll => 'All';

  @override
  String get formatsTitle => 'Supported formats';

  @override
  String get formatsBody =>
      'PDF, Word (DOCX), Excel (XLSX) and PowerPoint (PPTX) open here. “Edit text directly” opens the text of any of them in the editor; then save or export it as PDF, DOCX, TXT, HTML, XLSX or PPTX. Old formats (DOC, XLS, PPT) must first be saved as DOCX, XLSX or PPTX in Office or Google apps.';

  @override
  String get exportAs => 'Export';

  @override
  String get exportFmtPdf => 'PDF (preview, print, library)';

  @override
  String get exportFmtPdfDesc => 'Exact A4 layout with fonts and pictures';

  @override
  String get exportFmtDocxDesc =>
      'Editable in Word / Google Docs: headings, styles, lists, pictures';

  @override
  String get exportFmtTxtDesc => 'Plain text only';

  @override
  String get exportFmtHtmlDesc => 'A web page with styles and pictures';

  @override
  String get exportFmtXlsx => 'Excel table';

  @override
  String get exportFmtXlsxDesc =>
      'Each paragraph is a row; separate cells with | or tab. A page break starts a new sheet.';

  @override
  String get exportFmtPptx => 'PowerPoint slides';

  @override
  String get exportFmtPptxDesc =>
      'Each heading starts a slide; the text below becomes its points, with the first picture';

  @override
  String get textWrap => 'Text position';

  @override
  String get textAboveImage => 'Text above the picture';

  @override
  String get textBelowImage => 'Text below the picture';

  @override
  String get textRightOfImage => 'Text to the right of the picture';

  @override
  String get textLeftOfImage => 'Text to the left of the picture';

  @override
  String get imageDragHint =>
      'Select a picture, then drag it: sideways to change its side, up or down to move it between paragraphs.';

  @override
  String get removeWhiteBg => 'Make white background transparent';

  @override
  String get removeWhiteBgDesc => 'Removes the paper so only the ink stays';

  @override
  String get bgSensitivity => 'Sensitivity';

  @override
  String get importSignatureTab => 'Image';

  @override
  String get importSignatureImage => 'Import from gallery';

  @override
  String get importSignatureHint =>
      'Pick a photo of your signature on white paper. The white background can be made transparent.';

  @override
  String get stampImage => 'Stamp image from gallery';

  @override
  String get stampDayName => 'Add the day name';

  @override
  String get stampTime => 'Add the time';

  @override
  String get toolImageCompress => 'Image compressor';

  @override
  String get toolImageCompressDesc =>
      'Reduce photo size (JPG, PNG, WebP) for website upload limits';

  @override
  String get imgCompressPick => 'Choose a photo';

  @override
  String get imgCompressOther => 'Choose another photo';

  @override
  String get imgCompressNotImage => 'This file is not a supported image';

  @override
  String get imgCompressBefore => 'Before';

  @override
  String get imgCompressAfter => 'After';

  @override
  String imgCompressSaved(String percent) {
    return '$percent% smaller';
  }

  @override
  String get imgCompressNoGain => 'Not smaller than the original';

  @override
  String get imgCompressTooSmall =>
      'Could not reach this size; this is the smallest result.';

  @override
  String get imgCompressFormat => 'Output format';

  @override
  String get imgCompressPngNote =>
      'PNG is lossless: size is reduced with a 256-colour palette and smaller dimensions.';

  @override
  String get imgCompressTarget => 'Maximum size';

  @override
  String get imgCompressManual => 'Manual';

  @override
  String get imgCompressQuality => 'Quality';

  @override
  String get imgCompressDimensions => 'Dimensions';

  @override
  String get cvSectionOptions => 'Section title & font';

  @override
  String get cvSectionTitle => 'Section title';

  @override
  String get cvSectionTitleReset => 'Default title';

  @override
  String get cvSectionOwnFont => 'Own font for this section';

  @override
  String get cvAddSection => 'Add a section';

  @override
  String get cvSectionLayout => 'Layout';

  @override
  String get cvKindBullets => 'List';

  @override
  String get cvKindText => 'Paragraph';

  @override
  String get cvKindFields => 'Fields';

  @override
  String get cvCustomSection => 'Custom section';

  @override
  String get cvDeleteSection => 'Delete this section?';

  @override
  String get cvFieldLabel => 'Field';

  @override
  String get cvFieldValue => 'Value';

  @override
  String get cvCustomField => 'Custom field';

  @override
  String get cvSaveTemplate => 'Save as template file';

  @override
  String get cvTemplateWithContent => 'Template with my text';

  @override
  String get cvTemplatePrivacy => 'Photo and signature are never included';

  @override
  String get cvTemplateLayoutOnly => 'Layout and design only (empty fields)';

  @override
  String get cvImportTemplate => 'Import a CV template';

  @override
  String get cvImportTemplateHint =>
      'A template file saved by this app (JSON). It is saved as a new CV you can edit any time.';

  @override
  String cvTemplateImported(String name) {
    return 'Imported: $name';
  }

  @override
  String get cvTemplateInvalid =>
      'This file is not a CV template from this app';

  @override
  String get importFromDevice => 'From the device';

  @override
  String get importFromLink => 'From a link';

  @override
  String get importFromLinkNote =>
      'Downloads only this file, only when you ask';

  @override
  String get linkInvalid => 'Enter a valid https link';

  @override
  String get linkTooLarge => 'The file is too large';

  @override
  String get linkNetwork => 'Could not connect. Check the internet connection.';

  @override
  String linkFailed(String code) {
    return 'Download failed ($code)';
  }

  @override
  String get linkDownloading => 'Downloading…';

  @override
  String get tplMine => 'My templates';

  @override
  String get tplMineEmpty =>
      'Import your own design (PDF, Word, image or a link) and reuse it any time in the studio.';

  @override
  String get tplImport => 'Import design template';

  @override
  String get tplImportHint =>
      'PDF, Word (docx) or an image (JPG, PNG, WebP). It is saved in My templates; each use opens an editable copy.';

  @override
  String tplImported(String name) {
    return 'Saved to My templates: $name';
  }

  @override
  String get tplImportUnsupported =>
      'Unsupported file. Use PDF, docx or an image.';

  @override
  String get tplImportEncrypted =>
      'This PDF is password-protected. Unlock it first.';

  @override
  String get tplImportEmpty => 'The file has no pages or content';

  @override
  String get tplDeleteConfirm => 'Delete this template?';

  @override
  String get errorNoSpace =>
      'Not enough storage on the device. Free some space and try again.';

  @override
  String get errorOffline =>
      'No internet connection. This step needs internet once; everything else works offline.';

  @override
  String get errorPassword => 'Wrong password, or the file is protected.';

  @override
  String get errorDamaged => 'The file is damaged or not a valid PDF.';

  @override
  String get pageTabPaper => 'Paper';

  @override
  String get pageTabMargins => 'Margins';

  @override
  String get pageTabText => 'Text';

  @override
  String get pageTabDesign => 'Design';

  @override
  String get pageTabHeaderFooter => 'Header & footer';

  @override
  String get paperGroupIsoA => 'ISO A';

  @override
  String get paperGroupIsoB => 'ISO B';

  @override
  String get paperGroupIsoC => 'ISO C & envelopes';

  @override
  String get paperGroupAnsi => 'North American (ANSI)';

  @override
  String get paperGroupPhoto => 'Photos & cards';

  @override
  String get paperGroupArch => 'Architectural (ARCH)';

  @override
  String get paperGroupCustom => 'Custom size';

  @override
  String get paperCustom => 'Custom';

  @override
  String get paperWidth => 'Width';

  @override
  String get paperHeight => 'Height';

  @override
  String get paperUnit => 'Unit';

  @override
  String paperCustomRange(String min, String max) {
    return 'From $min to $max. Your last custom size is remembered on this device.';
  }

  @override
  String get paperApply => 'Apply';

  @override
  String pageDetails(String name, String size, String pt) {
    return '$name · $size · $pt pt';
  }

  @override
  String get marginsFitted => 'Margins were reduced to fit the small page.';

  @override
  String get pageColor => 'Page color';

  @override
  String get pageColorWhite => 'White';

  @override
  String get pageBorder => 'Page border';

  @override
  String get borderNone => 'None';

  @override
  String get borderSingle => 'Single';

  @override
  String get borderDouble => 'Double';

  @override
  String get borderDashed => 'Dashed';

  @override
  String get borderWidth => 'Thickness';

  @override
  String get borderInset => 'Distance from edge';

  @override
  String get borderColor => 'Border color';

  @override
  String get watermarkNoneHint => 'Leave empty for no watermark.';

  @override
  String get watermarkAngle => 'Angle';

  @override
  String get headerText => 'Header text';

  @override
  String get footerText => 'Footer text';

  @override
  String get insertPageNumber => '+ Page number';

  @override
  String get insertPageCount => '+ Page count';

  @override
  String decorTokensHint(String a, String b) {
    return '$a = page number, $b = page count.';
  }

  @override
  String get decorColor => 'Header & footer color';

  @override
  String get bandTop => 'Top';

  @override
  String get bandBottom => 'Bottom';

  @override
  String docPagesLive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String get docPagesCounting => 'Counting pages…';

  @override
  String get docPagesTooltip => 'Pages after automatic layout — tap to preview';

  @override
  String get caseLower => 'lowercase';

  @override
  String get caseSentence => 'Sentence case';

  @override
  String get caseTitle => 'Capitalize Each Word';

  @override
  String get caseToggle => 'tOGGLE cASE';

  @override
  String get caseUpper => 'UPPERCASE';

  @override
  String get changeCase => 'Change case';

  @override
  String get columnAfter => 'Column after';

  @override
  String get columnBefore => 'Column before';

  @override
  String get cut => 'Cut';

  @override
  String get paste => 'Paste';

  @override
  String get deleteColumn => 'Delete column';

  @override
  String get deleteRow => 'Delete row';

  @override
  String get docDirectionLtr => 'Document: LTR';

  @override
  String get docDirectionRtl => 'Document: RTL';

  @override
  String get docSaved => 'Document saved';

  @override
  String get documentFont => 'Document font';

  @override
  String get editLink => 'Edit link';

  @override
  String get fillColor => 'Fill color';

  @override
  String get findArabicHint =>
      'Arabic search ignores diacritics and alef/yaa forms';

  @override
  String get findHint => 'Find in document';

  @override
  String get findNext => 'Next';

  @override
  String get findPrevious => 'Previous';

  @override
  String get findNoMatches => 'No matches';

  @override
  String get findReplace => 'Find & replace';

  @override
  String get footnoteText => 'Footnote text';

  @override
  String get formatPainter => 'Format painter';

  @override
  String get formatPainterApply => 'Apply copied format';

  @override
  String get formatPainterHint =>
      'Format copied. Select text (or put the cursor in a word), then tap the brush again to apply it.';

  @override
  String get gridlines => 'Gridlines';

  @override
  String get headerShade => 'Header shading';

  @override
  String get headingColor => 'Heading color';

  @override
  String get headingColorReset => 'Black headings';

  @override
  String get highlightYellow => 'Yellow highlight';

  @override
  String get insertFootnote => 'Footnote';

  @override
  String get insertLink => 'Hyperlink';

  @override
  String get insertShape => 'Shape';

  @override
  String get insertSymbol => 'Symbols';

  @override
  String get insertTable => 'Table';

  @override
  String get insertTextBox => 'Text box';

  @override
  String get insertToc => 'Table of contents';

  @override
  String get linkAddress => 'Address (web, e-mail or phone)';

  @override
  String get linkOpenFailed => 'Could not open the link';

  @override
  String get linkText => 'Text to display';

  @override
  String get matchCase => 'Match case';

  @override
  String get navigationEmpty =>
      'No headings yet. Use the Heading 1–3 styles to list them here.';

  @override
  String get navigationPane => 'Navigation pane';

  @override
  String get noBorder => 'No border';

  @override
  String get noShading => 'No shading';

  @override
  String get openLink => 'Open link';

  @override
  String get paragraphBorder => 'Borders';

  @override
  String get paragraphSpacing => 'Paragraph spacing';

  @override
  String get paragraphSpacingPreset => 'Document spacing';

  @override
  String get readMode => 'Read mode';

  @override
  String get removeLink => 'Remove link';

  @override
  String get replaceAll => 'Replace all';

  @override
  String get replaceHint => 'Replace with';

  @override
  String get replaceOne => 'Replace';

  @override
  String get rowAbove => 'Row above';

  @override
  String get rowBelow => 'Row below';

  @override
  String get selectTextFirst => 'Select some text first';

  @override
  String get shading => 'Shading';

  @override
  String get shapeDiamond => 'Diamond';

  @override
  String get shapeRectangle => 'Rectangle';

  @override
  String get shapeRounded => 'Rounded rectangle';

  @override
  String get shapeStar => 'Star';

  @override
  String get shapeTriangle => 'Triangle';

  @override
  String get shorter => 'Shorter';

  @override
  String get taller => 'Taller';

  @override
  String get thinner => 'Thinner line';

  @override
  String get thicker => 'Thicker line';

  @override
  String get spaceAfter => 'After paragraph';

  @override
  String get spaceBefore => 'Before paragraph';

  @override
  String get spacingAuto => 'Auto';

  @override
  String get spacingCompact => 'Compact';

  @override
  String get spacingNormal => 'Normal';

  @override
  String get spacingRelaxed => 'Relaxed';

  @override
  String get statChars => 'Characters (with spaces)';

  @override
  String get statCharsNoSpaces => 'Characters (no spaces)';

  @override
  String get statFootnotes => 'Footnotes';

  @override
  String get statPages => 'Pages';

  @override
  String get statParagraphs => 'Paragraphs';

  @override
  String get statSelection => 'Words selected';

  @override
  String get statTables => 'Tables';

  @override
  String get statWords => 'Words';

  @override
  String get styleNormal => 'Normal';

  @override
  String get styleTitle => 'Title';

  @override
  String get subscript => 'Subscript';

  @override
  String get superscript => 'Superscript';

  @override
  String get symbolsArabic => 'Arabic';

  @override
  String get symbolsArrows => 'Arrows';

  @override
  String get symbolsCommon => 'Common';

  @override
  String get symbolsCurrency => 'Currency';

  @override
  String get symbolsMarks => 'Marks';

  @override
  String get symbolsMath => 'Math';

  @override
  String get tabFile => 'File';

  @override
  String get tabHome => 'Home';

  @override
  String get tabInsert => 'Insert';

  @override
  String get tabDesign => 'Design';

  @override
  String get tabLayout => 'Layout';

  @override
  String get tabReferences => 'References';

  @override
  String get tabView => 'View';

  @override
  String get tabPicture => 'Picture';

  @override
  String get tabShape => 'Shape';

  @override
  String get tabTable => 'Table';

  @override
  String get tabTextBox => 'Text box';

  @override
  String get tabToc => 'Contents';

  @override
  String get tableColumns => 'Columns';

  @override
  String get tableRows => 'Rows';

  @override
  String get tableHeaderRow => 'Header row';

  @override
  String get tapInTextFirst => 'Put the cursor in a paragraph first';

  @override
  String get tocEmpty =>
      'Headings (Heading 1–3) will appear here with their pages.';

  @override
  String get tocTitle => 'Contents';

  @override
  String get tocTitleLabel => 'Contents title';

  @override
  String get tocUpdated => 'Table of contents updated';

  @override
  String get updateToc => 'Update contents';

  @override
  String get webLayout => 'Phone layout';

  @override
  String get wholeWord => 'Whole word';

  @override
  String get wordCount => 'Word count';

  @override
  String get wrapInline => 'In line with text';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String findPosition(String a, String b) {
    return '$a of $b';
  }

  @override
  String points(int n) {
    return '$n pt';
  }

  @override
  String spacingDefault(String value) {
    return 'Document default ($value)';
  }

  @override
  String replacedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count replacements',
      one: '1 replacement',
      zero: 'Nothing replaced',
    );
    return '$_temp0';
  }

  @override
  String get toolSpreadsheets => 'Spreadsheets';

  @override
  String get toolSpreadsheetsDesc =>
      'Simple Excel: formulas, formats, sort, filter, export XLSX and PDF';

  @override
  String get newSpreadsheet => 'New spreadsheet';

  @override
  String get openXlsx => 'Open Excel file';

  @override
  String get untitledSheet => 'Untitled spreadsheet';

  @override
  String sheetDefaultName(int n) {
    return 'Sheet$n';
  }

  @override
  String get sheetNamePrefix => 'Sheet';

  @override
  String get sheetsEmpty =>
      'No spreadsheets yet. Create one, or open an Excel (.xlsx) file to edit it.';

  @override
  String sheetSummary(int sheets, int cells) {
    String _temp0 = intl.Intl.pluralLogic(
      sheets,
      locale: localeName,
      other: '$sheets sheets',
      one: '1 sheet',
    );
    return '$_temp0 · $cells cells';
  }

  @override
  String get deleteSheetConfirm => 'Delete this spreadsheet?';

  @override
  String sheetDeleteConfirm(String name) {
    return 'Delete the sheet \"$name\"?';
  }

  @override
  String get sheetNameTaken => 'Another sheet already has this name';

  @override
  String get sheetAdd => 'Add sheet';

  @override
  String get sheetGoTo => 'Go to cell or range';

  @override
  String get sheetBadReference => 'Not a valid reference (e.g. B7 or A1:C5)';

  @override
  String get sheetNotInList => 'This cell accepts only a value from its list';

  @override
  String sheetPickValue(String cell) {
    return 'Choose a value for $cell';
  }

  @override
  String sheetCopied(String range) {
    return 'Copied $range';
  }

  @override
  String get sheetSaved => 'Spreadsheet saved';

  @override
  String get sheetExporting => 'Exporting…';

  @override
  String get sheetTabFormulas => 'Formulas';

  @override
  String get sheetTabData => 'Data';

  @override
  String get sheetExportXlsx => 'Export Excel';

  @override
  String get sheetPdfAllSheets => 'PDF of all sheets';

  @override
  String get sheetAutomatic => 'Automatic';

  @override
  String get sheetNoFill => 'No fill';

  @override
  String get sheetBorders => 'Borders';

  @override
  String get sheetHAlign => 'Horizontal alignment';

  @override
  String get sheetVAlign => 'Vertical alignment';

  @override
  String get sheetAlignGeneral => 'General (by value)';

  @override
  String get sheetAlignTop => 'Top';

  @override
  String get sheetAlignMiddle => 'Middle';

  @override
  String get sheetAlignBottom => 'Bottom';

  @override
  String get sheetWrap => 'Wrap text';

  @override
  String get sheetMergeCenter => 'Merge & center';

  @override
  String get sheetNumberFormat => 'Number format';

  @override
  String get sheetFormatGeneral => 'General';

  @override
  String get sheetFormatNumber => 'Number';

  @override
  String get sheetFormatCurrency => 'Currency';

  @override
  String get sheetFormatPercent => 'Percent';

  @override
  String get sheetFormatDate => 'Date';

  @override
  String get sheetFormatTime => 'Time';

  @override
  String get sheetFormatDateTime => 'Date & time';

  @override
  String get sheetFormatText => 'Text';

  @override
  String get sheetDecimalPlaces => 'Decimal places';

  @override
  String get sheetThousands => 'Thousands separator';

  @override
  String get sheetMoreDecimals => 'Increase decimals';

  @override
  String get sheetFewerDecimals => 'Decrease decimals';

  @override
  String get sheetClear => 'Clear';

  @override
  String get sheetClearAll => 'Clear all';

  @override
  String get sheetClearContents => 'Clear contents';

  @override
  String get sheetInsertRowAbove => 'Row above';

  @override
  String get sheetInsertRowBelow => 'Row below';

  @override
  String get sheetInsertColBefore => 'Column before';

  @override
  String get sheetInsertColAfter => 'Column after';

  @override
  String get sheetDeleteRows => 'Delete rows';

  @override
  String get sheetDeleteCols => 'Delete columns';

  @override
  String get sheetColumnWidth => 'Column width';

  @override
  String get sheetRowHeight => 'Row height';

  @override
  String get sheetAutoFit => 'Fit width';

  @override
  String get sheetPoints => 'pt';

  @override
  String get sheetSizeRange =>
      '8 – 600 points; you can also drag the header edge';

  @override
  String get sheetAutoSum => 'AutoSum';

  @override
  String get sheetFunctions => 'Functions';

  @override
  String get sheetFunctionsHelp =>
      'Formulas start with =. Separate arguments with a comma (, or ،). Tap cells while typing a formula to add their references.';

  @override
  String get sheetShowFormulas => 'Show formulas';

  @override
  String get sheetSortAsc => 'Sort A→Z';

  @override
  String get sheetSortDesc => 'Sort Z→A';

  @override
  String get sheetSortMerged =>
      'Unmerge the merged cells across rows before sorting';

  @override
  String get sheetClearFilters => 'Clear filters';

  @override
  String get sheetFilterHint =>
      'Tap the filter button in a header cell to choose what to show';

  @override
  String sheetFilterTitle(String column) {
    return 'Filter: $column';
  }

  @override
  String get sheetBlanks => '(Blanks)';

  @override
  String get searchHint => 'Search';

  @override
  String get sheetRemoveDuplicates => 'Remove duplicates';

  @override
  String get sheetDuplicatesHelp =>
      'Rows that repeat an earlier row in the chosen columns are removed.';

  @override
  String get sheetHasHeader => 'My data has a header row';

  @override
  String sheetColumnN(String name) {
    return 'Column $name';
  }

  @override
  String sheetDuplicatesRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count duplicate rows removed',
      one: '1 duplicate row removed',
      zero: 'No duplicate rows found',
    );
    return '$_temp0';
  }

  @override
  String get sheetValidation => 'Drop-down list';

  @override
  String sheetValidationHelp(String range) {
    return 'Allowed values for $range, one per line:';
  }

  @override
  String get sheetValidationHint => 'Paid\nPending\nCancelled';

  @override
  String get sheetFreezeRow => 'Freeze first row';

  @override
  String get sheetFreezeCol => 'Freeze first column';

  @override
  String get sheetFitWidth => 'Fit to page width';

  @override
  String get sheetFitWidthHelp =>
      'Scale all columns down to fit one page across';

  @override
  String get sheetRepeatHeader => 'Repeat header row';

  @override
  String get sheetRepeatHeaderHelp =>
      'Print the first row at the top of every page';

  @override
  String get sheetPrintGridlines => 'Print gridlines';

  @override
  String get sheetPageNumbers => 'Page numbers';

  @override
  String sheetScale(int percent) {
    return 'Scale $percent%';
  }

  @override
  String get fnSum => 'Adds numbers';

  @override
  String get fnAverage => 'Average of numbers';

  @override
  String get fnCount => 'Counts cells that hold numbers';

  @override
  String get fnCounta => 'Counts cells that are not empty';

  @override
  String get fnMin => 'Smallest number';

  @override
  String get fnMax => 'Largest number';

  @override
  String get fnIf => 'One value if a condition is true, another if not';

  @override
  String get fnRound => 'Rounds to a number of decimal places';

  @override
  String get fnSumif => 'Adds the cells that meet a condition';

  @override
  String get fnCountif => 'Counts the cells that meet a condition';

  @override
  String get fnAverageif => 'Average of the cells that meet a condition';

  @override
  String get fnIferror => 'A fallback value when a formula gives an error';

  @override
  String get fnAbs => 'Absolute value';

  @override
  String get fnAnd => 'TRUE when all conditions are true';

  @override
  String get fnOr => 'TRUE when any condition is true';

  @override
  String get fnNot => 'Reverses TRUE and FALSE';

  @override
  String get fnConcat => 'Joins texts';

  @override
  String get fnToday => 'Today\'s date';

  @override
  String get sheetOpenAgain =>
      'You edited this file before. Continue with your saved copy, or reload it from the file?';

  @override
  String get sheetReloadFile => 'Reload file';

  @override
  String get sheetContinueEditing => 'Continue editing';

  @override
  String get sheetEditSpreadsheet => 'Edit as spreadsheet';

  @override
  String get toolPresentations => 'Presentations';

  @override
  String get newPresentation => 'New presentation';

  @override
  String get untitledDeck => 'Untitled presentation';

  @override
  String get decksEmpty =>
      'No presentations yet. Create one or open a PowerPoint (.pptx) file to edit it.';

  @override
  String get openPptx => 'Open PowerPoint file';

  @override
  String get deleteDeckConfirm => 'Delete this presentation?';

  @override
  String get deckEditPresentation => 'Edit presentation';

  @override
  String get deckTabFormat => 'Format';

  @override
  String get deckTabArrange => 'Arrange';

  @override
  String get layoutTitle => 'Title slide';

  @override
  String get layoutTitleContent => 'Title and content';

  @override
  String get layoutComparison => 'Comparison';

  @override
  String get layoutBlank => 'Blank';

  @override
  String get deckChooseLayout => 'Choose a slide layout';

  @override
  String get hintTitle => 'Double-tap to add a title';

  @override
  String get hintSubtitle => 'Double-tap to add a subtitle';

  @override
  String get hintBody => 'Double-tap to add text';

  @override
  String get hintColumnHead => 'Double-tap to add a heading';

  @override
  String get deckNewSlide => 'New slide';

  @override
  String get deckDuplicateSlide => 'Duplicate slide';

  @override
  String get deckDeleteSlide => 'Delete slide';

  @override
  String get deckChangeLayout => 'Layout';

  @override
  String get deckLastSlide => 'A presentation needs at least one slide';

  @override
  String get deckSlideDeleted => 'Slide deleted';

  @override
  String get deckTextBox => 'Text box';

  @override
  String get shapeRoundRect => 'Rounded rectangle';

  @override
  String get deckPicture => 'Picture';

  @override
  String get deckReplacePicture => 'Replace picture';

  @override
  String get deckBorderColor => 'Border colour';

  @override
  String get deckBringForward => 'Bring forward';

  @override
  String get deckSendBackward => 'Send backward';

  @override
  String get deckGroup => 'Group';

  @override
  String get deckUngroup => 'Ungroup';

  @override
  String get deckAlignLeft => 'Align left';

  @override
  String get deckAlignHCenter => 'Centre horizontally';

  @override
  String get deckAlignRight => 'Align right';

  @override
  String get deckAlignTop => 'Align top';

  @override
  String get deckAlignVMiddle => 'Centre vertically';

  @override
  String get deckAlignBottom => 'Align bottom';

  @override
  String get deckDistributeH => 'Distribute horizontally';

  @override
  String get deckDistributeV => 'Distribute vertically';

  @override
  String get deckRotate90 => 'Rotate 90°';

  @override
  String get deckResetRotation => 'No rotation';

  @override
  String get deckMultiSelect => 'Multi-select';

  @override
  String get deckMultiHint =>
      'Tap objects to add them to the selection or remove them';

  @override
  String get deckGroupHint => 'Select two or more objects to group';

  @override
  String get deckDistributeHint => 'Select three or more objects to distribute';

  @override
  String get deckAlignHint =>
      'One object aligns to the slide; several align to each other';

  @override
  String get deckBullets => 'Bullets';

  @override
  String get deckThemeFont => 'Theme font';

  @override
  String get deckTheme => 'Theme';

  @override
  String get deckThemeOffice => 'Office';

  @override
  String get deckThemeDesert => 'Desert';

  @override
  String get deckThemeOcean => 'Ocean';

  @override
  String get deckThemeForest => 'Forest';

  @override
  String get deckThemeNight => 'Night';

  @override
  String get deckThemeRoyal => 'Royal';

  @override
  String get deckThemeMint => 'Mint';

  @override
  String get deckThemeCoral => 'Coral';

  @override
  String get deckThemeCustom => 'Custom';

  @override
  String get deckThemeColors => 'Theme colours';

  @override
  String get deckThemeHint =>
      'Theme colours and fonts change on every slide at once';

  @override
  String get deckSlotBg => 'Background 1';

  @override
  String get deckSlotBg2 => 'Background 2';

  @override
  String get deckSlotText => 'Text 1';

  @override
  String get deckSlotText2 => 'Text 2';

  @override
  String deckSlotAccent(int n) {
    return 'Accent $n';
  }

  @override
  String get deckBackground => 'Background';

  @override
  String get deckBgTheme => 'Theme';

  @override
  String get deckBgSolid => 'Colour';

  @override
  String get deckBgGradient => 'Gradient';

  @override
  String get deckBgImage => 'Picture';

  @override
  String get deckGradientAngle => 'Angle';

  @override
  String get deckBgDim => 'Darken';

  @override
  String get deckApplyAll => 'Apply to all slides';

  @override
  String get deckColor1 => 'First colour';

  @override
  String get deckColor2 => 'Second colour';

  @override
  String get deckSlideSize => 'Slide size';

  @override
  String get deckRatioWide => 'Widescreen 16:9';

  @override
  String get deckRatioStandard => 'Standard 4:3';

  @override
  String get deckRatioCustom => 'Custom';

  @override
  String get deckWidthCm => 'Width (cm)';

  @override
  String get deckHeightCm => 'Height (cm)';

  @override
  String get exportPptx => 'Export PowerPoint (.pptx)';

  @override
  String get deckPresent => 'Slide show';

  @override
  String get deckPresentEnd => 'End of slide show. Tap to exit.';

  @override
  String get deckNoColor => 'None';

  @override
  String get deckDirAuto => 'Automatic';

  @override
  String get deckDirRtl => 'Right to left';

  @override
  String get deckDirLtr => 'Left to right';

  @override
  String get deckEditText => 'Edit text';

  @override
  String deckSlideOf(int n, int total) {
    return 'Slide $n of $total';
  }

  @override
  String deckSlides(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count slides',
      one: '1 slide',
    );
    return '$_temp0';
  }

  @override
  String get toolPresentationsDesc =>
      'Slides in 16:9 or 4:3 with one theme; export to PDF and PowerPoint';

  @override
  String get libraryCreate => 'Create';

  @override
  String get toolNotebooks => 'Notebooks';

  @override
  String get toolNotebooksDesc =>
      'Colour sections and pages on ruled, grid or dotted paper';

  @override
  String get newNotebook => 'New notebook';

  @override
  String get untitledNotebook => 'Untitled notebook';

  @override
  String get notebooksEmpty => 'No notebooks yet. Create one to take notes.';

  @override
  String get deleteNotebookConfirm => 'Delete this notebook and all its pages?';

  @override
  String get notebookColor => 'Colour';

  @override
  String get newSection => 'New section';

  @override
  String get untitledSection => 'Untitled section';

  @override
  String get deleteSectionConfirm => 'Delete this section and all its pages?';

  @override
  String get newPage => 'New page';

  @override
  String get newSubpage => 'Subpage';

  @override
  String get untitledPage => 'Untitled page';

  @override
  String get pageMakeSub => 'Make subpage';

  @override
  String get pagePromote => 'Make main page';

  @override
  String get deletePageConfirm => 'Delete this page and its subpages?';

  @override
  String get sectionEmpty => 'No pages in this section.';

  @override
  String get paperStyle => 'Paper style';

  @override
  String get paperBlank => 'Blank';

  @override
  String get paperRuled => 'Ruled';

  @override
  String get paperGrid => 'Grid';

  @override
  String get paperDots => 'Dots';

  @override
  String get spacingWide => 'Wide';

  @override
  String get spacingCollege => 'College';

  @override
  String get spacingNarrow => 'Narrow';

  @override
  String get spacing5mm => '5 mm';

  @override
  String get spacingQuarterIn => '¼ in';

  @override
  String get marginLine => 'Margin line';

  @override
  String get noteTitleHint => 'Title';

  @override
  String get noteBodyHint => 'Write here…';

  @override
  String get pageDirection => 'Page direction';

  @override
  String noteSheets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sheets',
      one: '1 sheet',
    );
    return '$_temp0';
  }

  @override
  String noteSheetN(int n) {
    return 'Sheet $n';
  }

  @override
  String get sectionOptions => 'Section options';

  @override
  String get tagTodo => 'To-do';

  @override
  String get tagImportant => 'Important';

  @override
  String get tagQuestion => 'Question';

  @override
  String get tagLater => 'Remind later';

  @override
  String get tagClear => 'Remove tags';

  @override
  String get tasksTitle => 'Tasks & tags';

  @override
  String get tasksOpen => 'Open';

  @override
  String get tasksDone => 'Done';

  @override
  String get tasksAll => 'All';

  @override
  String get tasksAllTags => 'All tags';

  @override
  String get tasksAllNotebooks => 'All notebooks';

  @override
  String get tasksAllSections => 'All sections';

  @override
  String get tasksEmpty => 'No matching tasks or tags.';

  @override
  String get tasksMarkDone => 'Mark done';

  @override
  String get tasksEmptyParagraph => '(empty paragraph)';

  @override
  String get tasksOpenPage => 'Open page';

  @override
  String tasksSummary(int open, int done) {
    return '$open open · $done done';
  }

  @override
  String get noteToolType => 'Type';

  @override
  String get noteToolPen => 'Pen';

  @override
  String get noteToolHighlighter => 'Highlighter';

  @override
  String get noteToolLasso => 'Lasso select';

  @override
  String get noteInsert => 'Insert';

  @override
  String get noteInsertPdf => 'PDF to write on';

  @override
  String get noteInsertImage => 'Picture';

  @override
  String get noteInsertPdfFailed =>
      'The file could not be opened. If it has a password, unlock it from the library first.';

  @override
  String get noteInsertFailed => 'The file could not be inserted.';

  @override
  String get noteRemovePdf => 'Remove inserted PDF';

  @override
  String noteRemovePdfConfirm(String name) {
    return 'The pages of “$name” leave this page with everything written on them. You can undo this.';
  }

  @override
  String notePdfPageN(String name, int n) {
    return '$name — page $n';
  }

  @override
  String get noteEditTable => 'Edit table';

  @override
  String noteSelectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items selected',
      one: '1 item selected',
    );
    return '$_temp0';
  }

  @override
  String get noteLassoHint => 'Draw around what you want to select, or tap it.';

  @override
  String get noteTwoFingers => 'Drag with two fingers to scroll.';

  @override
  String get noteClearSelection => 'Clear selection';

  @override
  String get exportWordDocx => 'Export to Word';

  @override
  String get noteDocxNotConverted =>
      'Not shown in Word (export the page to PDF to see it):';

  @override
  String noteDocxInk(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n pen and highlighter strokes',
      one: '1 pen or highlighter stroke',
    );
    return '$_temp0';
  }

  @override
  String noteDocxPdf(String name, int pages) {
    return 'The inserted PDF “$name” ($pages p.) and what is written on it';
  }

  @override
  String noteDocxTurned(int n) {
    return '$n turned pictures or tables, placed upright';
  }

  @override
  String get officeTooLarge =>
      'This file is over the import limit (100 MB), or its compressed content unpacks to an unreasonable size.';

  @override
  String get incomingTooLarge =>
      'This file is larger than 1 GB and cannot be opened in the app.';

  @override
  String get incomingBlocked =>
      'This file could not be opened: the app only opens files that other apps share securely.';

  @override
  String get linkBlocked =>
      'This link is not opened: only web (https), e-mail and phone links are allowed.';

  @override
  String get linkInsecureTitle => 'Unencrypted link';

  @override
  String linkInsecureBody(String url) {
    return 'This link uses plain http, without encryption:\n$url\n\nOpen it in the browser?';
  }
}
