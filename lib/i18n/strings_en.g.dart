///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

part of 'strings.g.dart';

// Path: <root>
typedef TranslationsEn = Translations; // ignore: unused_element
class Translations with BaseTranslations<AppLocale, Translations> {
	/// Returns the current translations of the given [context].
	///
	/// Usage:
	/// final t = Translations.of(context);
	static Translations of(BuildContext context) => InheritedLocaleData.of<AppLocale, Translations>(context).translations;

	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	Translations({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  $meta = meta ?? TranslationMetadata(
		    locale: AppLocale.en,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  );

	/// Metadata for the translations of <en>.
	@override final TranslationMetadata<AppLocale, Translations> $meta;

	late final Translations _root = this; // ignore: unused_field

	Translations $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => Translations(meta: meta ?? this.$meta);

	// Translations
	late final Translations$mediaConveniences$en mediaConveniences = Translations$mediaConveniences$en.internal(_root);
	late final Translations$viewing$en viewing = Translations$viewing$en.internal(_root);
	late final Translations$livingRoom$en livingRoom = Translations$livingRoom$en.internal(_root);
	late final Translations$app$en app = Translations$app$en.internal(_root);
	late final Translations$appIcon$en appIcon = Translations$appIcon$en.internal(_root);
	late final Translations$auth$en auth = Translations$auth$en.internal(_root);
	late final Translations$common$en common = Translations$common$en.internal(_root);
	late final Translations$screens$en screens = Translations$screens$en.internal(_root);
	late final Translations$update$en update = Translations$update$en.internal(_root);
	late final Translations$parentalControls$en parentalControls = Translations$parentalControls$en.internal(_root);
	late final Translations$settings$en settings = Translations$settings$en.internal(_root);
	late final Translations$themeEditor$en themeEditor = Translations$themeEditor$en.internal(_root);
	late final Translations$search$en search = Translations$search$en.internal(_root);
	late final Translations$hotkeys$en hotkeys = Translations$hotkeys$en.internal(_root);
	late final Translations$fileInfo$en fileInfo = Translations$fileInfo$en.internal(_root);
	late final Translations$mediaMenu$en mediaMenu = Translations$mediaMenu$en.internal(_root);
	late final Translations$rateSheet$en rateSheet = Translations$rateSheet$en.internal(_root);
	late final Translations$accessibility$en accessibility = Translations$accessibility$en.internal(_root);
	late final Translations$tooltips$en tooltips = Translations$tooltips$en.internal(_root);
	late final Translations$audioTracks$en audioTracks = Translations$audioTracks$en.internal(_root);
	late final Translations$videoControls$en videoControls = Translations$videoControls$en.internal(_root);
	late final Translations$messages$en messages = Translations$messages$en.internal(_root);
	late final Translations$subtitlingStyling$en subtitlingStyling = Translations$subtitlingStyling$en.internal(_root);
	late final Translations$mpvConfig$en mpvConfig = Translations$mpvConfig$en.internal(_root);
	late final Translations$dialog$en dialog = Translations$dialog$en.internal(_root);
	late final Translations$profiles$en profiles = Translations$profiles$en.internal(_root);
	late final Translations$connections$en connections = Translations$connections$en.internal(_root);
	late final Translations$iptv$en iptv = Translations$iptv$en.internal(_root);
	late final Translations$accountPreferences$en accountPreferences = Translations$accountPreferences$en.internal(_root);
	late final Translations$discover$en discover = Translations$discover$en.internal(_root);
	late final Translations$errors$en errors = Translations$errors$en.internal(_root);
	late final Translations$libraries$en libraries = Translations$libraries$en.internal(_root);
	late final Translations$about$en about = Translations$about$en.internal(_root);
	late final Translations$serverSelection$en serverSelection = Translations$serverSelection$en.internal(_root);
	late final Translations$hubDetail$en hubDetail = Translations$hubDetail$en.internal(_root);
	late final Translations$logs$en logs = Translations$logs$en.internal(_root);
	late final Translations$startup$en startup = Translations$startup$en.internal(_root);
	late final Translations$licenses$en licenses = Translations$licenses$en.internal(_root);
	late final Translations$navigation$en navigation = Translations$navigation$en.internal(_root);
	late final Translations$explore$en explore = Translations$explore$en.internal(_root);
	late final Translations$liveTv$en liveTv = Translations$liveTv$en.internal(_root);
	late final Translations$collections$en collections = Translations$collections$en.internal(_root);
	late final Translations$playlists$en playlists = Translations$playlists$en.internal(_root);
	late final Translations$music$en music = Translations$music$en.internal(_root);
	late final Translations$watchTogether$en watchTogether = Translations$watchTogether$en.internal(_root);
	late final Translations$downloads$en downloads = Translations$downloads$en.internal(_root);
	late final Translations$shaders$en shaders = Translations$shaders$en.internal(_root);
	late final Translations$companionRemote$en companionRemote = Translations$companionRemote$en.internal(_root);
	late final Translations$videoSettings$en videoSettings = Translations$videoSettings$en.internal(_root);
	late final Translations$performanceOverlay$en performanceOverlay = Translations$performanceOverlay$en.internal(_root);
	late final Translations$externalPlayer$en externalPlayer = Translations$externalPlayer$en.internal(_root);
	late final Translations$metadataEdit$en metadataEdit = Translations$metadataEdit$en.internal(_root);
	late final Translations$matchScreen$en matchScreen = Translations$matchScreen$en.internal(_root);
	late final Translations$serverTasks$en serverTasks = Translations$serverTasks$en.internal(_root);
	late final Translations$trakt$en trakt = Translations$trakt$en.internal(_root);
	late final Translations$seerr$en seerr = Translations$seerr$en.internal(_root);
	late final Translations$services$en services = Translations$services$en.internal(_root);
	late final Translations$connectorBrowser$en connectorBrowser = Translations$connectorBrowser$en.internal(_root);
	late final Translations$streaming$en streaming = Translations$streaming$en.internal(_root);
	late final Translations$addServer$en addServer = Translations$addServer$en.internal(_root);
	late final Translations$cast$en cast = Translations$cast$en.internal(_root);
	late final Translations$automation$en automation = Translations$automation$en.internal(_root);
	late final Translations$notifications$en notifications = Translations$notifications$en.internal(_root);
	late final Translations$appAccess$en appAccess = Translations$appAccess$en.internal(_root);
	late final Translations$detail$en detail = Translations$detail$en.internal(_root);
	late final Translations$watchLink$en watchLink = Translations$watchLink$en.internal(_root);
	late final Translations$homeLayout$en homeLayout = Translations$homeLayout$en.internal(_root);
	late final Translations$platform$en platform = Translations$platform$en.internal(_root);
	late final Translations$universalMedia$en universalMedia = Translations$universalMedia$en.internal(_root);
	late final Translations$fileSources$en fileSources = Translations$fileSources$en.internal(_root);
	late final Translations$lending$en lending = Translations$lending$en.internal(_root);
	late final Translations$audiobook$en audiobook = Translations$audiobook$en.internal(_root);
	late final Translations$sourceSetup$en sourceSetup = Translations$sourceSetup$en.internal(_root);
	late final Translations$comics$en comics = Translations$comics$en.internal(_root);
	late final Translations$games$en games = Translations$games$en.internal(_root);
	late final Translations$deepLinks$en deepLinks = Translations$deepLinks$en.internal(_root);
	late final Translations$householdSetup$en householdSetup = Translations$householdSetup$en.internal(_root);
	late final Translations$issueReport$en issueReport = Translations$issueReport$en.internal(_root);
	late final Translations$podcasts$en podcasts = Translations$podcasts$en.internal(_root);
	late final Translations$subtitleAiUi$en subtitleAiUi = Translations$subtitleAiUi$en.internal(_root);
	late final Translations$externalAccessUi$en externalAccessUi = Translations$externalAccessUi$en.internal(_root);
	late final Translations$subtitleLanguageOrderUi$en subtitleLanguageOrderUi = Translations$subtitleLanguageOrderUi$en.internal(_root);
	late final Translations$sourcePlayerUi$en sourcePlayerUi = Translations$sourcePlayerUi$en.internal(_root);
	late final Translations$subtitleSearchUi$en subtitleSearchUi = Translations$subtitleSearchUi$en.internal(_root);
	late final Translations$visualizerUi$en visualizerUi = Translations$visualizerUi$en.internal(_root);
	late final Translations$romm$en romm = Translations$romm$en.internal(_root);
	late final Translations$subtitleCapture$en subtitleCapture = Translations$subtitleCapture$en.internal(_root);
	late final Translations$karaokeUi$en karaokeUi = Translations$karaokeUi$en.internal(_root);
	late final Translations$bonusExtras$en bonusExtras = Translations$bonusExtras$en.internal(_root);
	late final Translations$musicExperience$en musicExperience = Translations$musicExperience$en.internal(_root);
	late final Translations$musicTools$en musicTools = Translations$musicTools$en.internal(_root);
	late final Translations$musicDevices$en musicDevices = Translations$musicDevices$en.internal(_root);
	late final Translations$bookmarkMigration$en bookmarkMigration = Translations$bookmarkMigration$en.internal(_root);
}

// Path: mediaConveniences
class Translations$mediaConveniences$en {
	Translations$mediaConveniences$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Read next'
	String get readNext => 'Read next';

	/// en: 'Show rotation'
	String get showRotation => 'Show rotation';

	/// en: 'Add shows from their menus. Each show plays its next episode once per round.'
	String get rotationHelp => 'Add shows from their menus. Each show plays its next episode once per round.';

	/// en: 'Missing episode'
	String get missingEpisode => 'Missing episode';

	/// en: 'Channel to play through both speakers'
	String get stereoChannel => 'Channel to play through both speakers';

	/// en: 'HDR subtitle brightness'
	String get hdrBrightness => 'HDR subtitle brightness';
}

// Path: viewing
class Translations$viewing$en {
	Translations$viewing$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Guided panels'
	String get guidedPanels => 'Guided panels';

	/// en: 'Rewind'
	String get rewind => 'Rewind';

	/// en: 'Add audio file'
	String get attachAudio => 'Add audio file';

	/// en: 'Replace soundtrack'
	String get replaceSoundtrack => 'Replace soundtrack';

	/// en: 'Mix with movie'
	String get mixMovie => 'Mix with movie';

	/// en: 'Commentary volume'
	String get commentaryLevel => 'Commentary volume';

	/// en: 'Movie volume'
	String get movieLevel => 'Movie volume';

	/// en: 'Episode ${episode} starts here'
	String episodeStarts({required Object episode}) => 'Episode ${episode} starts here';

	/// en: 'Locate moved folder'
	String get locateMovedFolder => 'Locate moved folder';

	/// en: 'Reconnect ${count} matching entries'
	String relinkMatched({required Object count}) => 'Reconnect ${count} matching entries';

	/// en: 'Needs review'
	String get relinkAmbiguous => 'Needs review';

	/// en: 'No matching files found'
	String get relinkNone => 'No matching files found';

	/// en: 'Remove attached audio'
	String get clearAudio => 'Remove attached audio';

	/// en: 'Keep from ${time}'
	String keepFrom({required Object time}) => 'Keep from ${time}';

	/// en: 'Record from now'
	String get recordNow => 'Record from now';

	/// en: 'Record 30 more minutes'
	String get extendRecording => 'Record 30 more minutes';

	/// en: 'Recording until ${time}'
	String recordsUntil({required Object time}) => 'Recording until ${time}';

	/// en: 'Couldn’t extend this recording'
	String get extendFailed => 'Couldn’t extend this recording';

	/// en: 'Prefer original dialogue'
	String get originalDialogue => 'Prefer original dialogue';

	/// en: 'Show this page alone'
	String get soloPage => 'Show this page alone';

	/// en: 'Pair this page again'
	String get pairPage => 'Pair this page again';

	/// en: 'Listen on this phone'
	String get listenPhone => 'Listen on this phone';

	/// en: 'The current file or soundtrack is unavailable on this phone.'
	String get audioUnavailable => 'The current file or soundtrack is unavailable on this phone.';
}

// Path: livingRoom
class Translations$livingRoom$en {
	Translations$livingRoom$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Fit to my screen'
	String get fitScreen => 'Fit to my screen';

	/// en: 'Move each edge until its markers are visible. Select an edge, then use the arrows to adjust it.'
	String get fitHelp => 'Move each edge until its markers are visible. Select an edge, then use the arrows to adjust it.';

	/// en: 'Left'
	String get left => 'Left';

	/// en: 'Right'
	String get right => 'Right';

	/// en: 'Top'
	String get top => 'Top';

	/// en: 'Bottom'
	String get bottom => 'Bottom';

	/// en: 'Dolby Digital 5.1 for older receivers'
	String get receiver => 'Dolby Digital 5.1 for older receivers';

	/// en: 'Convert multichannel sound to Dolby Digital on compatible outputs. Uses passthrough and keeps the original video when it can be copied.'
	String get receiverHelp => 'Convert multichannel sound to Dolby Digital on compatible outputs. Uses passthrough and keeps the original video when it can be copied.';

	/// en: 'Episode ${episode} is missing from this sequence.'
	String missing({required Object episode}) => 'Episode ${episode} is missing from this sequence.';

	/// en: 'Play episode ${episode} anyway'
	String playLater({required Object episode}) => 'Play episode ${episode} anyway';

	/// en: 'Play episode ${episode} from ${server}'
	String playCopy({required Object episode, required Object server}) => 'Play episode ${episode} from ${server}';

	/// en: 'Guest jukebox'
	String get jukebox => 'Guest jukebox';

	/// en: 'Guests on your local network can search this music library and add songs to the end of your queue.'
	String get jukeboxInfo => 'Guests on your local network can search this music library and add songs to the end of your queue.';

	/// en: 'Open jukebox'
	String get openRoom => 'Open jukebox';

	/// en: 'Close jukebox'
	String get closeRoom => 'Close jukebox';

	/// en: 'Scan to request a song'
	String get join => 'Scan to request a song';

	/// en: 'Connect to a local network to open a jukebox.'
	String get noNetwork => 'Connect to a local network to open a jukebox.';

	/// en: 'Added to the queue'
	String get added => 'Added to the queue';

	/// en: 'Search songs'
	String get searchSongs => 'Search songs';

	/// en: 'This jukebox is unavailable.'
	String get roomUnavailable => 'This jukebox is unavailable.';

	/// en: 'No matching songs'
	String get noSongs => 'No matching songs';

	/// en: 'Choose a music library'
	String get chooseLibrary => 'Choose a music library';
}

// Path: app
class Translations$app$en {
	Translations$app$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pleazyng'
	String get title => 'Pleazyng';
}

// Path: appIcon
class Translations$appIcon$en {
	Translations$appIcon$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'App icon'
	String get title => 'App icon';

	/// en: 'Default'
	String get defaultIcon => 'Default';

	/// en: 'Current icon'
	String get current => 'Current icon';

	/// en: 'Lifetime access required'
	String get locked => 'Lifetime access required';

	/// en: 'Start your 31-day trial or unlock Pleazyng for life to use alternate icons.'
	String get lockedHint => 'Start your 31-day trial or unlock Pleazyng for life to use alternate icons.';

	/// en: 'Couldn't change the app icon'
	String get changeFailed => 'Couldn\'t change the app icon';

	/// en: 'The new icon appears on your home screen once you leave Pleazyng.'
	String get launcherHint => 'The new icon appears on your home screen once you leave Pleazyng.';

	/// en: 'The new banner appears once you leave Pleazyng. Android TV can keep showing the old one until the TV restarts.'
	String get tvLauncherHint => 'The new banner appears once you leave Pleazyng. Android TV can keep showing the old one until the TV restarts.';

	late final Translations$appIcon$names$en names = Translations$appIcon$names$en.internal(_root);

	/// en: 'Choose the icon shown by your device launcher. The previews show how each option looks.'
	String get description => 'Choose the icon shown by your device launcher. The previews show how each option looks.';
}

// Path: auth
class Translations$auth$en {
	Translations$auth$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sign in with Plex'
	String get signInWithPlex => 'Sign in with Plex';

	/// en: 'Show QR Code'
	String get showQRCode => 'Show QR Code';

	/// en: 'Authenticate'
	String get authenticate => 'Authenticate';

	/// en: 'Authentication timed out. Please try again.'
	String get authenticationTimeout => 'Authentication timed out. Please try again.';

	/// en: 'Scan this QR code to sign in'
	String get scanQRToSignIn => 'Scan this QR code to sign in';

	/// en: 'Waiting for authentication... Sign in from your browser.'
	String get waitingForAuth => 'Waiting for authentication...\nSign in from your browser.';

	/// en: 'or'
	String get or => 'or';

	/// en: 'Connect to ${product}'
	String connectToMediaBrowser({required Object product}) => 'Connect to ${product}';

	/// en: 'Quick Connect'
	String get quickConnect => 'Quick Connect';

	/// en: 'Use Quick Connect'
	String get useQuickConnect => 'Use Quick Connect';

	/// en: 'Open Quick Connect in Jellyfin and enter this code.'
	String get quickConnectInstructions => 'Open Quick Connect in Jellyfin and enter this code.';

	/// en: 'Waiting for approval…'
	String get quickConnectWaiting => 'Waiting for approval…';

	/// en: 'Cancel'
	String get quickConnectCancel => 'Cancel';

	/// en: 'Quick Connect expired. Try again.'
	String get quickConnectExpired => 'Quick Connect expired. Try again.';

	/// en: 'Pleazyng could not safely recover local sign-in and pending playback data. Please sign in again.'
	String get localDataRecoveryRequired => 'Pleazyng could not safely recover local sign-in and pending playback data. Please sign in again.';

	/// en: 'The Plex PIN check was rejected'
	String get pinCheckRejected => 'The Plex PIN check was rejected';

	/// en: 'Connect to local Plex server'
	String get connectToDirectPlex => 'Connect to local Plex server';
}

// Path: common
class Translations$common$en {
	Translations$common$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Close mini player'
	String get closeMiniPlayer => 'Close mini player';

	/// en: 'Close window'
	String get closeWorkspaceWindow => 'Close window';

	/// en: 'Return to full view'
	String get returnToFullView => 'Return to full view';

	/// en: 'Manage media sessions'
	String get manageMediaSessions => 'Manage media sessions';

	/// en: 'Hide media sessions'
	String get hideMediaSessions => 'Hide media sessions';

	/// en: 'Media sessions'
	String get mediaSessions => 'Media sessions';

	/// en: 'Select to bring a session forward. Park hides its window but keeps it open. Return opens it in full view; close ends it.'
	String get mediaSessionsHint => 'Select to bring a session forward. Park hides its window but keeps it open. Return opens it in full view; close ends it.';

	/// en: 'In workspace'
	String get sessionInWorkspace => 'In workspace';

	/// en: 'Parked'
	String get sessionParked => 'Parked';

	/// en: 'Full screen'
	String get sessionFullscreen => 'Full screen';

	/// en: 'Swap with next window'
	String get switchToNextWindow => 'Swap with next window';

	/// en: 'Move window'
	String get moveWindow => 'Move window';

	/// en: 'Finish moving window'
	String get finishMovingWindow => 'Finish moving window';

	/// en: 'Long-press and drag the window to move it. This control also enables arrow-key movement.'
	String get moveWindowHint => 'Long-press and drag the window to move it. This control also enables arrow-key movement.';

	/// en: 'Drag to move · Arrow keys adjust · Enter saves · Escape cancels'
	String get movingWindowHelp => 'Drag to move · Arrow keys adjust · Enter saves · Escape cancels';

	/// en: 'Resize window'
	String get resizeWindow => 'Resize window';

	/// en: 'Drag this handle or use the arrow keys to resize the window.'
	String get resizeWindowHint => 'Drag this handle or use the arrow keys to resize the window.';

	/// en: 'Use the move control or long-press and drag to move. Use the resize handle to resize.'
	String get workspaceWindowHint => 'Use the move control or long-press and drag to move. Use the resize handle to resize.';

	/// en: 'Select this pane to focus it. Use its fullscreen control to expand.'
	String get workspacePaneHint => 'Select this pane to focus it. Use its fullscreen control to expand.';

	/// en: 'Session window: ${title}'
	String workspaceWindowLabel({required Object title}) => 'Session window: ${title}';

	/// en: 'Select to focus. Drag the title bar to move; use the fullscreen button to expand.'
	String get workspaceTitleHint => 'Select to focus. Drag the title bar to move; use the fullscreen button to expand.';

	/// en: 'Workspace audio controls'
	String get workspaceAudioControls => 'Workspace audio controls';

	/// en: 'Session gain'
	String get workspaceAudioGain => 'Session gain';

	/// en: 'Mix with current'
	String get workspaceAudioMix => 'Mix with current';

	/// en: 'Muted'
	String get workspaceAudioMuted => 'Muted';

	/// en: 'Playing'
	String get workspaceAudioPlaying => 'Playing';

	/// en: 'Stop mixing'
	String get workspaceAudioStopMix => 'Stop mixing';

	/// en: 'Workspace audio'
	String get workspaceAudioTitle => 'Workspace audio';

	/// en: 'Move to session tray'
	String get moveToSessionTray => 'Move to session tray';

	/// en: 'Keeps this session available without showing its window.'
	String get moveToSessionTrayHint => 'Keeps this session available without showing its window.';

	/// en: 'Closes this window and ends its session.'
	String get closeSessionHint => 'Closes this window and ends its session.';

	/// en: 'Switch to side-by-side layout'
	String get sideBySideLayout => 'Switch to side-by-side layout';

	/// en: 'Switch to floating windows'
	String get floatingWindows => 'Switch to floating windows';

	/// en: 'Clear'
	String get clear => 'Clear';

	/// en: 'Reset'
	String get reset => 'Reset';

	/// en: 'Later'
	String get later => 'Later';

	/// en: 'Submit'
	String get submit => 'Submit';

	/// en: 'Confirm'
	String get confirm => 'Confirm';

	/// en: 'Retry'
	String get retry => 'Retry';

	/// en: 'Log out'
	String get logout => 'Log out';

	/// en: 'Unknown'
	String get unknown => 'Unknown';

	/// en: 'Refresh'
	String get refresh => 'Refresh';

	/// en: 'Yes'
	String get yes => 'Yes';

	/// en: 'No'
	String get no => 'No';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Edit'
	String get edit => 'Edit';

	/// en: 'Shuffle'
	String get shuffle => 'Shuffle';

	/// en: 'Compare'
	String get compare => 'Compare';

	/// en: 'Add to...'
	String get addTo => 'Add to...';

	/// en: 'Create new'
	String get createNew => 'Create new';

	/// en: 'Connect'
	String get connect => 'Connect';

	/// en: 'Disconnect'
	String get disconnect => 'Disconnect';

	/// en: 'Play'
	String get play => 'Play';

	/// en: 'Pause'
	String get pause => 'Pause';

	/// en: 'Resume'
	String get resume => 'Resume';

	/// en: 'Error'
	String get error => 'Error';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'Preview'
	String get preview => 'Preview';

	/// en: 'Home'
	String get home => 'Home';

	/// en: 'Back'
	String get back => 'Back';

	/// en: 'Settings'
	String get settings => 'Settings';

	/// en: 'Mute'
	String get mute => 'Mute';

	/// en: 'OK'
	String get ok => 'OK';

	/// en: 'On'
	String get on => 'On';

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Options'
	String get options => 'Options';

	/// en: 'Season ${number}'
	String seasonNumber({required Object number}) => 'Season ${number}';

	/// en: 'Episode ${number} - ${title}'
	String episodeNumberTitle({required Object number, required Object title}) => 'Episode ${number} - ${title}';

	/// en: 'Chapter ${number}'
	String chapterNumber({required Object number}) => 'Chapter ${number}';

	/// en: 'Reconnect'
	String get reconnect => 'Reconnect';

	/// en: 'View All'
	String get viewAll => 'View All';

	/// en: 'Checking network...'
	String get checkingNetwork => 'Checking network...';

	/// en: 'Loading servers...'
	String get loadingServers => 'Loading servers...';

	/// en: 'Connecting to servers...'
	String get connectingToServers => 'Connecting to servers...';

	/// en: 'Starting offline mode...'
	String get startingOfflineMode => 'Starting offline mode...';

	/// en: 'Loading...'
	String get loading => 'Loading...';

	/// en: 'Fullscreen'
	String get fullscreen => 'Fullscreen';

	/// en: 'Exit fullscreen'
	String get exitFullscreen => 'Exit fullscreen';

	/// en: 'Press back again to exit'
	String get pressBackAgainToExit => 'Press back again to exit';

	late final Translations$common$ratingSource$en ratingSource = Translations$common$ratingSource$en.internal(_root);

	/// en: 'N/A'
	String get notAvailable => 'N/A';

	/// en: 'URL'
	String get url => 'URL';

	/// en: 'ABC'
	String get letterKeys => 'ABC';

	/// en: 'Symbols'
	String get keyboardSymbols => 'Symbols';

	/// en: 'Letters'
	String get keyboardLetters => 'Letters';

	/// en: 'New line'
	String get keyboardNewLine => 'New line';

	late final Translations$common$mediaKind$en mediaKind = Translations$common$mediaKind$en.internal(_root);
}

// Path: screens
class Translations$screens$en {
	Translations$screens$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Licenses'
	String get licenses => 'Licenses';

	/// en: 'Switch Profile'
	String get switchProfile => 'Switch Profile';

	/// en: 'Subtitle Styling'
	String get subtitleStyling => 'Subtitle Styling';

	/// en: 'mpv.conf'
	String get mpvConfig => 'mpv.conf';

	/// en: 'Logs'
	String get logs => 'Logs';
}

// Path: update
class Translations$update$en {
	Translations$update$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Update Available'
	String get available => 'Update Available';

	/// en: 'Version ${version} is available'
	String versionAvailable({required Object version}) => 'Version ${version} is available';

	/// en: 'Current: ${version}'
	String currentVersion({required Object version}) => 'Current: ${version}';

	/// en: 'Skip This Version'
	String get skipVersion => 'Skip This Version';

	/// en: 'View Release'
	String get viewRelease => 'View Release';

	/// en: 'You are on the latest version'
	String get latestVersion => 'You are on the latest version';

	/// en: 'Failed to check for updates'
	String get checkFailed => 'Failed to check for updates';
}

// Path: parentalControls
class Translations$parentalControls$en {
	Translations$parentalControls$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Parental Controls'
	String get title => 'Parental Controls';

	/// en: 'Require a PIN to play restricted movies, shows, and live channels.'
	String get description => 'Require a PIN to play restricted movies, shows, and live channels.';

	/// en: 'On · ${limit}'
	String enabledSummary({required Object limit}) => 'On · ${limit}';

	/// en: 'Parental Controls PIN'
	String get pinEntryTitle => 'Parental Controls PIN';

	/// en: 'Incorrect PIN. Try again.'
	String get incorrectPin => 'Incorrect PIN. Try again.';

	/// en: 'Parental Controls are on'
	String get enabledMessage => 'Parental Controls are on';

	/// en: 'Parental Controls are off'
	String get disabledMessage => 'Parental Controls are off';

	/// en: 'Parental Controls updated'
	String get ratingChangedMessage => 'Parental Controls updated';

	/// en: 'Parental Controls PIN changed'
	String get pinChangedMessage => 'Parental Controls PIN changed';

	/// en: 'Restricted content is locked'
	String get lockedMessage => 'Restricted content is locked';

	/// en: 'Content Limit'
	String get contentLimitTitle => 'Content Limit';

	/// en: 'Titles above this limit ask for the PIN before playing.'
	String get contentLimitDescription => 'Titles above this limit ask for the PIN before playing.';

	/// en: 'All ages'
	String get ratingAllAges => 'All ages';

	/// en: '7+'
	String get rating7 => '7+';

	/// en: '13+'
	String get rating13 => '13+';

	/// en: '16+'
	String get rating16 => '16+';

	/// en: '18+'
	String get rating18 => '18+';

	/// en: 'Block Unrated Titles'
	String get blockUnratedTitle => 'Block Unrated Titles';

	/// en: 'Titles without a content rating also ask for the PIN.'
	String get blockUnratedDescription => 'Titles without a content rating also ask for the PIN.';

	/// en: 'PIN'
	String get pinTitle => 'PIN';

	/// en: 'Change PIN'
	String get changePinTitle => 'Change PIN';

	/// en: 'Choose a new four-digit PIN.'
	String get changePinDescription => 'Choose a new four-digit PIN.';

	/// en: 'Lock Restricted Content Now'
	String get lockNowTitle => 'Lock Restricted Content Now';

	/// en: 'Ask for the PIN again instead of waiting for the 15-minute unlock to expire.'
	String get lockNowDescription => 'Ask for the PIN again instead of waiting for the 15-minute unlock to expire.';

	/// en: 'What Is Restricted'
	String get whatIsRestrictedTitle => 'What Is Restricted';

	/// en: 'Movies and shows above ${limit}'
	String restrictsRatings({required Object limit}) => 'Movies and shows above ${limit}';

	/// en: 'Movies and shows without a rating'
	String get restrictsUnrated => 'Movies and shows without a rating';

	/// en: 'Live TV channels marked as restricted'
	String get restrictsChannels => 'Live TV channels marked as restricted';

	/// en: 'Unlocks restricted playback for 15 minutes'
	String get unlockWindow => 'Unlocks restricted playback for 15 minutes';

	/// en: 'Parental Controls are off'
	String get disabledTitle => 'Parental Controls are off';

	/// en: 'Turn them on to require a PIN for content above a chosen rating, unrated titles, and restricted live channels.'
	String get disabledDescription => 'Turn them on to require a PIN for content above a chosen rating, unrated titles, and restricted live channels.';
}

// Path: settings
class Translations$settings$en {
	Translations$settings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Settings'
	String get title => 'Settings';

	/// en: 'Support Pleazyng'
	String get supportDeveloper => 'Support Pleazyng';

	/// en: 'Donate to support development'
	String get supportDeveloperDescription => 'Donate to support development';

	/// en: 'Pleazyng lifetime access'
	String get lifetimeAccess => 'Pleazyng lifetime access';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'Theme'
	String get theme => 'Theme';

	/// en: 'Appearance'
	String get appearance => 'Appearance';

	/// en: 'Detail Page'
	String get detailPage => 'Detail Page';

	/// en: 'Play Theme Songs'
	String get themeSongsEnabled => 'Play Theme Songs';

	/// en: 'Play available theme songs while viewing media details.'
	String get themeSongsEnabledDescription => 'Play available theme songs while viewing media details.';

	/// en: 'Theme Song Volume'
	String get themeSongVolume => 'Theme Song Volume';

	/// en: 'Video Playback'
	String get videoPlayback => 'Video Playback';

	/// en: 'Configure playback behavior'
	String get videoPlaybackDescription => 'Configure playback behavior';

	/// en: 'Require a PIN for restricted content'
	String get parentalControlsDescription => 'Require a PIN for restricted content';

	/// en: 'Advanced'
	String get advanced => 'Advanced';

	/// en: 'Episode Poster Style'
	String get episodePosterMode => 'Episode Poster Style';

	/// en: 'Series Poster'
	String get seriesPoster => 'Series Poster';

	/// en: 'Season Poster'
	String get seasonPoster => 'Season Poster';

	/// en: 'Thumbnail'
	String get episodeThumbnail => 'Thumbnail';

	/// en: 'Display featured content carousel on home screen'
	String get showHeroSectionDescription => 'Display featured content carousel on home screen';

	/// en: 'Seconds'
	String get secondsLabel => 'Seconds';

	/// en: 'Minutes'
	String get minutesLabel => 'Minutes';

	/// en: 's'
	String get secondsShort => 's';

	/// en: 'm'
	String get minutesShort => 'm';

	/// en: 'Enter a value (${min}-${max})'
	String durationHint({required Object min, required Object max}) => 'Enter a value (${min}-${max})';

	/// en: 'System'
	String get systemTheme => 'System';

	/// en: 'Light'
	String get lightTheme => 'Light';

	/// en: 'Dark'
	String get darkTheme => 'Dark';

	/// en: 'OLED'
	String get oledTheme => 'OLED';

	/// en: 'Ember'
	String get emberTheme => 'Ember';

	/// en: 'Glacier'
	String get glacierTheme => 'Glacier';

	/// en: 'Forest'
	String get forestTheme => 'Forest';

	/// en: 'Plum'
	String get plumTheme => 'Plum';

	/// en: 'Paper'
	String get paperTheme => 'Paper';

	/// en: 'Library Density'
	String get libraryDensity => 'Library Density';

	/// en: 'Display Scale'
	String get displayScale => 'Display Scale';

	/// en: 'Compact'
	String get compact => 'Compact';

	/// en: 'Comfortable'
	String get comfortable => 'Comfortable';

	/// en: 'Grid Spacing'
	String get gridSpacing => 'Grid Spacing';

	/// en: 'Tight'
	String get gridSpacingTight => 'Tight';

	/// en: 'Normal'
	String get gridSpacingNormal => 'Normal';

	/// en: 'Spacious'
	String get gridSpacingSpacious => 'Spacious';

	/// en: 'Corner Spotlight Backdrop'
	String get tvCornerSpotlightBackdrop => 'Corner Spotlight Backdrop';

	/// en: 'Show spotlight artwork in the top-right corner instead of filling the screen'
	String get tvCornerSpotlightBackdropDescription => 'Show spotlight artwork in the top-right corner instead of filling the screen';

	/// en: 'View Mode'
	String get viewMode => 'View Mode';

	/// en: 'Grid'
	String get gridView => 'Grid';

	/// en: 'List'
	String get listView => 'List';

	/// en: 'Show Hero Section'
	String get showHeroSection => 'Show Hero Section';

	/// en: 'Show home backdrop artwork'
	String get showHomeBackdrop => 'Show home backdrop artwork';

	/// en: 'Show large artwork behind featured Home rows'
	String get showHomeBackdropDescription => 'Show large artwork behind featured Home rows';

	/// en: 'Content screensaver'
	String get contentScreensaverEnabled => 'Content screensaver';

	/// en: 'Show full-screen artwork after the app has been idle'
	String get contentScreensaverEnabledDescription => 'Show full-screen artwork after the app has been idle';

	/// en: 'Start screensaver after'
	String get contentScreensaverDelay => 'Start screensaver after';

	/// en: 'Screensaver libraries'
	String get contentScreensaverLibraries => 'Screensaver libraries';

	/// en: 'Choose which libraries provide screensaver artwork. If none are selected, artwork from all libraries is used.'
	String get contentScreensaverLibrariesDescription => 'Choose which libraries provide screensaver artwork. If none are selected, artwork from all libraries is used.';

	/// en: 'All libraries'
	String get contentScreensaverAllLibraries => 'All libraries';

	/// en: '${count} libraries selected'
	String contentScreensaverSelectedLibraries({required Object count}) => '${count} libraries selected';

	/// en: 'No connected media libraries are available.'
	String get contentScreensaverNoLibraries => 'No connected media libraries are available.';

	/// en: 'Press any button or tap to dismiss'
	String get contentScreensaverDismissHint => 'Press any button or tap to dismiss';

	/// en: 'New episode notifications'
	String get newEpisodeNotifications => 'New episode notifications';

	/// en: 'Alert when a new episode is added to a show you are caught up on. Checks while Pleazyng is open.'
	String get newEpisodeNotificationsDescription => 'Alert when a new episode is added to a show you are caught up on. Checks while Pleazyng is open.';

	/// en: 'Continue Watching row size'
	String get continueWatchingRowSize => 'Continue Watching row size';

	/// en: '${label} cards'
	String continueWatchingRowSizeValue({required Object label}) => '${label} cards';

	/// en: 'Compact'
	String get rowSizeCompact => 'Compact';

	/// en: 'Standard'
	String get rowSizeStandard => 'Standard';

	/// en: 'Large'
	String get rowSizeLarge => 'Large';

	/// en: 'Continue Watching Action'
	String get continueWatchingAction => 'Continue Watching Action';

	/// en: 'Play'
	String get continueWatchingPlay => 'Play';

	/// en: 'Open Details'
	String get continueWatchingDetails => 'Open Details';

	/// en: 'Episode Action'
	String get episodeAction => 'Episode Action';

	/// en: 'Play'
	String get episodePlay => 'Play';

	/// en: 'Open Details'
	String get episodeDetails => 'Open Details';

	/// en: 'Use Home Layout'
	String get useGlobalHubs => 'Use Home Layout';

	/// en: 'Show unified home hubs. Otherwise use library recommendations.'
	String get useGlobalHubsDescription => 'Show unified home hubs. Otherwise use library recommendations.';

	/// en: 'Show Server Name on Hubs'
	String get showServerNameOnHubs => 'Show Server Name on Hubs';

	/// en: 'Always show server names in hub titles.'
	String get showServerNameOnHubsDescription => 'Always show server names in hub titles.';

	/// en: 'Group Libraries by Server'
	String get groupLibrariesByServer => 'Group Libraries by Server';

	/// en: 'Group sidebar libraries under each media server.'
	String get groupLibrariesByServerDescription => 'Group sidebar libraries under each media server.';

	/// en: 'Always Keep Sidebar Open'
	String get alwaysKeepSidebarOpen => 'Always Keep Sidebar Open';

	/// en: 'Sidebar stays expanded and content area adjusts to fit'
	String get alwaysKeepSidebarOpenDescription => 'Sidebar stays expanded and content area adjusts to fit';

	/// en: 'Show Unwatched Count'
	String get showUnwatchedCount => 'Show Unwatched Count';

	/// en: 'Display unwatched episode count on shows and seasons'
	String get showUnwatchedCountDescription => 'Display unwatched episode count on shows and seasons';

	/// en: 'Show Watched Indicators'
	String get showWatchedIndicators => 'Show Watched Indicators';

	/// en: 'Display a checkmark on watched movies, shows, and episodes'
	String get showWatchedIndicatorsDescription => 'Display a checkmark on watched movies, shows, and episodes';

	/// en: 'Show Episode Number on Cards'
	String get showEpisodeNumberOnCards => 'Show Episode Number on Cards';

	/// en: 'Show season and episode number on episode cards'
	String get showEpisodeNumberOnCardsDescription => 'Show season and episode number on episode cards';

	/// en: 'Show Season Posters on Tabs'
	String get showSeasonPostersOnTabs => 'Show Season Posters on Tabs';

	/// en: 'Show each season's poster above its tab'
	String get showSeasonPostersOnTabsDescription => 'Show each season\'s poster above its tab';

	/// en: 'Full TV Cards'
	String get tvFullCardLayout => 'Full TV Cards';

	/// en: 'Use image-only TV cards with actor names overlaid'
	String get tvFullCardLayoutDescription => 'Use image-only TV cards with actor names overlaid';

	/// en: 'Focus Glow'
	String get focusGlow => 'Focus Glow';

	/// en: 'Draw a soft glow around the focused card'
	String get focusGlowDescription => 'Draw a soft glow around the focused card';

	/// en: 'Visual Effects'
	String get visualEffects => 'Visual Effects';

	/// en: 'Auto'
	String get visualEffectsAuto => 'Auto';

	/// en: 'Reduce effects automatically on low-power devices'
	String get visualEffectsAutoDescription => 'Reduce effects automatically on low-power devices';

	/// en: 'Full'
	String get visualEffectsFull => 'Full';

	/// en: 'Reduced'
	String get visualEffectsReduced => 'Reduced';

	/// en: 'Fewer animations and lower-resolution artwork'
	String get visualEffectsReducedDescription => 'Fewer animations and lower-resolution artwork';

	/// en: 'Hide Spoilers for Unwatched Episodes'
	String get hideSpoilers => 'Hide Spoilers for Unwatched Episodes';

	/// en: 'Blur thumbnails and descriptions for unwatched episodes'
	String get hideSpoilersDescription => 'Blur thumbnails and descriptions for unwatched episodes';

	/// en: 'Player Backend'
	String get playerBackend => 'Player Backend';

	/// en: 'ExoPlayer'
	String get exoPlayer => 'ExoPlayer';

	/// en: 'mpv'
	String get mpv => 'mpv';

	/// en: 'Foldable display hinge'
	String get foldableDisplay => 'Foldable display hinge';

	/// en: 'Hardware Decoding'
	String get hardwareDecoding => 'Hardware Decoding';

	/// en: 'Use hardware acceleration when available'
	String get hardwareDecodingDescription => 'Use hardware acceleration when available';

	/// en: 'Playback Buffer'
	String get playbackBuffer => 'Playback Buffer';

	/// en: 'Auto (Recommended)'
	String get playbackBufferAuto => 'Auto (Recommended)';

	/// en: 'Large'
	String get playbackBufferLarge => 'Large';

	/// en: 'Extra Large'
	String get playbackBufferExtraLarge => 'Extra Large';

	/// en: 'Buffer more against unstable connections. Also limited by Buffer Size.'
	String get playbackBufferDescription => 'Buffer more against unstable connections. Also limited by Buffer Size.';

	/// en: 'Buffer Size'
	String get streamBufferSize => 'Buffer Size';

	/// en: '${size} MB'
	String streamBufferSizeValue({required Object size}) => '${size} MB';

	/// en: 'How much video to load ahead when direct playing. Transcodes stop at the server's own transcode buffer. 0 = Auto'
	String get streamBufferSizeDescription => 'How much video to load ahead when direct playing. Transcodes stop at the server\'s own transcode buffer. 0 = Auto';

	/// en: 'Replaces Playback Buffer when set, capped at half of the app's memory limit'
	String get streamBufferSizeExoNote => 'Replaces Playback Buffer when set, capped at half of the app\'s memory limit';

	/// en: 'Megabytes'
	String get streamBufferMegabytes => 'Megabytes';

	/// en: 'Default Quality'
	String get defaultQualityTitle => 'Default Quality';

	/// en: 'Default Quality on Cellular'
	String get cellularQualityTitle => 'Default Quality on Cellular';

	/// en: 'Remote Streaming Quality'
	String get remoteQualityTitle => 'Remote Streaming Quality';

	/// en: 'Same as default quality'
	String get remoteQualitySameAsDefault => 'Same as default quality';

	/// en: 'Same as Default Quality'
	String get cellularQualitySameAsDefault => 'Same as Default Quality';

	/// en: 'Play Smaller Videos at Original Quality'
	String get directPlayCoveredQuality => 'Play Smaller Videos at Original Quality';

	/// en: 'Direct play videos already within the quality limit instead of transcoding them'
	String get directPlayCoveredQualityDescription => 'Direct play videos already within the quality limit instead of transcoding them';

	/// en: 'Video Codecs'
	String get videoCodecs => 'Video Codecs';

	/// en: 'Unchecked codecs are transcoded by the server'
	String get videoCodecsDescription => 'Unchecked codecs are transcoded by the server';

	/// en: 'Always accepted'
	String get videoCodecsAlwaysAccepted => 'Always accepted';

	/// en: 'Music Quality'
	String get musicQualityTitle => 'Music Quality';

	/// en: 'Subtitle Styling'
	String get subtitleStyling => 'Subtitle Styling';

	/// en: 'Customize subtitle appearance'
	String get subtitleStylingDescription => 'Customize subtitle appearance';

	/// en: 'Small Skip Duration'
	String get smallSkipDuration => 'Small Skip Duration';

	/// en: 'Large Skip Duration'
	String get largeSkipDuration => 'Large Skip Duration';

	/// en: 'Rewind on Resume'
	String get rewindOnResume => 'Rewind on Resume';

	/// en: '(other) {${seconds: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} seconds} (one) {${seconds: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} second}'
	String secondsUnit({required num seconds}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(seconds,
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} seconds',
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} second',
	);

	/// en: 'Default Sleep Timer'
	String get defaultSleepTimer => 'Default Sleep Timer';

	/// en: '(other) {${minutes: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minutes} (one) {${minutes: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minute}'
	String minutesUnit({required num minutes}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(minutes,
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minutes',
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minute',
	);

	/// en: 'Remember track selections per show/movie'
	String get rememberTrackSelections => 'Remember track selections per show/movie';

	/// en: 'Choose audio and subtitles before playback'
	String get chooseTracksBeforePlayback => 'Choose audio and subtitles before playback';

	/// en: 'Pick the source audio and subtitle tracks before each video starts.'
	String get chooseTracksBeforePlaybackDescription => 'Pick the source audio and subtitle tracks before each video starts.';

	/// en: 'Always show subtitles on this device'
	String get alwaysShowSubtitlesOnDevice => 'Always show subtitles on this device';

	/// en: 'When the server has no subtitle selected, choose a track locally. This never changes the server's preference.'
	String get alwaysShowSubtitlesOnDeviceDescription => 'When the server has no subtitle selected, choose a track locally. This never changes the server\'s preference.';

	/// en: 'Fetch missing preferred-language subtitles'
	String get autoDownloadPreferredSubtitle => 'Fetch missing preferred-language subtitles';

	/// en: 'Select an available subtitle in your preferred language locally. If none exists, ask the server to fetch one when supported. The selection stays on this device.'
	String get autoDownloadPreferredSubtitleDescription => 'Select an available subtitle in your preferred language locally. If none exists, ask the server to fetch one when supported. The selection stays on this device.';

	/// en: 'Store audio and subtitle choices by show or movie on this device'
	String get rememberTrackSelectionsDescription => 'Store audio and subtitle choices by show or movie on this device';

	/// en: 'Works locally with Plex, Jellyfin, and Emby; Plex and Jellyfin can also save selections on the server'
	String get rememberTrackSelectionsBackendRule => 'Works locally with Plex, Jellyfin, and Emby; Plex and Jellyfin can also save selections on the server';

	/// en: 'Use server's per-episode track selections'
	String get followServerTrackSelections => 'Use server\'s per-episode track selections';

	/// en: 'On episode change, apply the audio and subtitles selected on the server instead of carrying over the current choice'
	String get followServerTrackSelectionsDescription => 'On episode change, apply the audio and subtitles selected on the server instead of carrying over the current choice';

	/// en: 'Remember music session'
	String get resumeMusicOnLaunch => 'Remember music session';

	/// en: 'Reopen the last song paused where it left off when the app starts'
	String get resumeMusicOnLaunchDescription => 'Reopen the last song paused where it left off when the app starts';

	/// en: 'Show chapter markers on seek bar'
	String get showChapterMarkersOnTimeline => 'Show chapter markers on seek bar';

	/// en: 'Segment the seek bar at chapter boundaries'
	String get showChapterMarkersOnTimelineDescription => 'Segment the seek bar at chapter boundaries';

	/// en: 'Specials in episode order'
	String get specialsOrdering => 'Specials in episode order';

	/// en: 'Where specials play in a show's watch order'
	String get specialsOrderingDescription => 'Where specials play in a show\'s watch order';

	/// en: 'Follow server order'
	String get specialsOrderingServer => 'Follow server order';

	/// en: 'Interleave by air date'
	String get specialsOrderingAirDate => 'Interleave by air date';

	/// en: 'After regular seasons'
	String get specialsOrderingLast => 'After regular seasons';

	/// en: 'Click on video to toggle play/pause'
	String get clickVideoTogglesPlayback => 'Click on video to toggle play/pause';

	/// en: 'Click video to play/pause instead of showing controls.'
	String get clickVideoTogglesPlaybackDescription => 'Click video to play/pause instead of showing controls.';

	/// en: 'Video Player Controls'
	String get videoPlayerControls => 'Video Player Controls';

	/// en: 'Keyboard Shortcuts'
	String get keyboardShortcuts => 'Keyboard Shortcuts';

	/// en: 'Customize keyboard shortcuts'
	String get keyboardShortcutsDescription => 'Customize keyboard shortcuts';

	/// en: 'Video Player Navigation'
	String get videoPlayerNavigation => 'Video Player Navigation';

	/// en: 'Use arrow keys to navigate video player controls'
	String get videoPlayerNavigationDescription => 'Use arrow keys to navigate video player controls';

	/// en: 'Watch Together Relay'
	String get watchTogetherRelay => 'Watch Together Relay';

	/// en: 'Public Open Watch Party relays unless you set your own'
	String get watchTogetherRelayDescription => 'Public Open Watch Party relays unless you set your own';

	/// en: 'https://my-relay.example.com'
	String get watchTogetherRelayHint => 'https://my-relay.example.com';

	/// en: 'Enter a valid HTTP or HTTPS relay base URL.'
	String get watchTogetherRelayInvalid => 'Enter a valid HTTP or HTTPS relay base URL.';

	/// en: 'Crash Reporting'
	String get crashReporting => 'Crash Reporting';

	/// en: 'Send crash reports to help improve the app'
	String get crashReportingDescription => 'Send crash reports to help improve the app';

	/// en: 'Debug Logging'
	String get debugLogging => 'Debug Logging';

	/// en: 'Enable detailed logging for troubleshooting'
	String get debugLoggingDescription => 'Enable detailed logging for troubleshooting';

	/// en: 'View Logs'
	String get viewLogs => 'View Logs';

	/// en: 'View application logs'
	String get viewLogsDescription => 'View application logs';

	/// en: 'Clear Image Cache'
	String get clearImageCache => 'Clear Image Cache';

	/// en: 'Clear cached artwork and thumbnails. Images may load slower until downloaded again.'
	String get clearImageCacheDescription => 'Clear cached artwork and thumbnails. Images may load slower until downloaded again.';

	/// en: 'Image cache cleared successfully'
	String get clearImageCacheSuccess => 'Image cache cleared successfully';

	/// en: 'Reset Settings'
	String get resetSettings => 'Reset Settings';

	/// en: 'Restore default settings. This can't be undone.'
	String get resetSettingsDescription => 'Restore default settings. This can\'t be undone.';

	/// en: 'Settings reset successfully'
	String get resetSettingsSuccess => 'Settings reset successfully';

	/// en: 'Backup'
	String get backup => 'Backup';

	/// en: 'Export Settings'
	String get exportSettings => 'Export Settings';

	/// en: 'Save your preferences to a file'
	String get exportSettingsDescription => 'Save your preferences to a file';

	/// en: 'Settings exported'
	String get exportSettingsSuccess => 'Settings exported';

	/// en: 'Import Settings'
	String get importSettings => 'Import Settings';

	/// en: 'Restore preferences from a file'
	String get importSettingsDescription => 'Restore preferences from a file';

	/// en: 'This will replace your current settings. Continue?'
	String get importSettingsConfirm => 'This will replace your current settings. Continue?';

	/// en: 'Settings applied: ${applied}. Skipped: ${skipped}.'
	String importSettingsCounts({required Object applied, required Object skipped}) => 'Settings applied: ${applied}. Skipped: ${skipped}.';

	/// en: 'This file isn't a valid Pleazyng settings export'
	String get importSettingsInvalidFile => 'This file isn\'t a valid Pleazyng settings export';

	/// en: 'Sign in before importing settings'
	String get importSettingsNoUser => 'Sign in before importing settings';

	/// en: 'Cloud Backup'
	String get cloudBackup => 'Cloud Backup';

	/// en: 'Back up portable settings to a WebDAV endpoint over HTTPS. Server connections and credentials stay on this device.'
	String get cloudBackupDescription => 'Back up portable settings to a WebDAV endpoint over HTTPS. Server connections and credentials stay on this device.';

	/// en: 'WebDAV JSON file URL'
	String get cloudBackupUrl => 'WebDAV JSON file URL';

	/// en: 'Username'
	String get cloudBackupUsername => 'Username';

	/// en: 'Password'
	String get cloudBackupPassword => 'Password';

	/// en: 'Cloud backup destination saved'
	String get cloudBackupSaved => 'Cloud backup destination saved';

	/// en: 'Back Up Now'
	String get cloudBackupNow => 'Back Up Now';

	/// en: 'Backup uploaded. Save this URL. On a new installation, enter it in Cloud Backup and choose “${action}”.'
	String cloudBackupComplete({required Object action}) => 'Backup uploaded. Save this URL. On a new installation, enter it in Cloud Backup and choose “${action}”.';

	/// en: 'Restore Backup'
	String get cloudBackupRestore => 'Restore Backup';

	/// en: 'This will replace matching portable settings on this device. Continue?'
	String get cloudBackupRestoreConfirm => 'This will replace matching portable settings on this device. Continue?';

	/// en: 'Shortcuts reset to defaults'
	String get shortcutsReset => 'Shortcuts reset to defaults';

	/// en: 'This will replace your custom shortcuts with the defaults. Continue?'
	String get resetShortcutsConfirm => 'This will replace your custom shortcuts with the defaults. Continue?';

	/// en: 'About'
	String get about => 'About';

	/// en: 'App information and licenses'
	String get aboutDescription => 'App information and licenses';

	/// en: 'Updates'
	String get updates => 'Updates';

	/// en: 'Update Available'
	String get updateAvailable => 'Update Available';

	/// en: 'Check for Updates'
	String get checkForUpdates => 'Check for Updates';

	/// en: 'Automatically check for updates on startup'
	String get autoCheckUpdatesOnStartup => 'Automatically check for updates on startup';

	/// en: 'Notify when an update is available at launch'
	String get autoCheckUpdatesOnStartupDescription => 'Notify when an update is available at launch';

	/// en: 'Please enter a valid number'
	String get validationErrorEnterNumber => 'Please enter a valid number';

	/// en: 'Must be between ${min} and ${max} ${unit}'
	String validationErrorDuration({required Object min, required Object max, required Object unit}) => 'Must be between ${min} and ${max} ${unit}';

	/// en: 'Shortcut already assigned to ${action}'
	String shortcutAlreadyAssigned({required Object action}) => 'Shortcut already assigned to ${action}';

	/// en: 'Shortcut updated for ${action}'
	String shortcutUpdated({required Object action}) => 'Shortcut updated for ${action}';

	/// en: 'Could not save changes. Try again.'
	String get saveFailed => 'Could not save changes. Try again.';

	/// en: 'Auto-Play & Skip'
	String get autoPlayAndSkip => 'Auto-Play & Skip';

	/// en: 'Auto-Play Next Episode'
	String get autoPlayNextEpisode => 'Auto-Play Next Episode';

	/// en: 'Start the next episode automatically when one ends'
	String get autoPlayNextEpisodeDescription => 'Start the next episode automatically when one ends';

	/// en: 'Shuffle Starts at Beginning'
	String get shuffleStartsFromBeginning => 'Shuffle Starts at Beginning';

	/// en: 'Start each episode at the beginning when shuffling instead of resuming'
	String get shuffleStartsFromBeginningDescription => 'Start each episode at the beginning when shuffling instead of resuming';

	/// en: 'Use server cinema intros'
	String get plexCinemaPreRoll => 'Use server cinema intros';

	/// en: 'Play configured Plex pre-rolls or Jellyfin and Emby intros before a movie starts.'
	String get plexCinemaPreRollDescription => 'Play configured Plex pre-rolls or Jellyfin and Emby intros before a movie starts.';

	/// en: 'Play Next Countdown'
	String get playNextCountdown => 'Play Next Countdown';

	/// en: 'Play immediately'
	String get playNextCountdownImmediate => 'Play immediately';

	/// en: 'Skip Intro'
	String get skipIntroMode => 'Skip Intro';

	/// en: 'Play intros normally without a skip button'
	String get skipIntroModeOffDescription => 'Play intros normally without a skip button';

	/// en: 'Show a skip button when an intro starts'
	String get skipIntroModeButtonDescription => 'Show a skip button when an intro starts';

	/// en: 'Skip intros automatically after the delay below'
	String get skipIntroModeAutoDescription => 'Skip intros automatically after the delay below';

	/// en: 'Skip Credits'
	String get skipCreditsMode => 'Skip Credits';

	/// en: 'Play credits normally without a skip button'
	String get skipCreditsModeOffDescription => 'Play credits normally without a skip button';

	/// en: 'Show a skip button when credits start'
	String get skipCreditsModeButtonDescription => 'Show a skip button when credits start';

	/// en: 'Skip credits automatically and play the next episode'
	String get skipCreditsModeAutoDescription => 'Skip credits automatically and play the next episode';

	/// en: 'Skip Ads'
	String get skipAdsMode => 'Skip Ads';

	/// en: 'Play detected ads normally without a skip button'
	String get skipAdsModeOffDescription => 'Play detected ads normally without a skip button';

	/// en: 'Show a skip button when Plex detects an ad'
	String get skipAdsModeButtonDescription => 'Show a skip button when Plex detects an ad';

	/// en: 'Skip detected ads automatically after the delay below'
	String get skipAdsModeAutoDescription => 'Skip detected ads automatically after the delay below';

	/// en: 'Music Playback'
	String get musicPlayback => 'Music Playback';

	/// en: 'Sweet Fades'
	String get musicSweetFades => 'Sweet Fades';

	/// en: 'Fade music at track edges when Plex has loudness data. Album playback stays unchanged.'
	String get musicSweetFadesDescription => 'Fade music at track edges when Plex has loudness data. Album playback stays unchanged.';

	/// en: 'Off'
	String get skipMarkerModeOff => 'Off';

	/// en: 'Show button'
	String get skipMarkerModeButton => 'Show button';

	/// en: 'Automatic'
	String get skipMarkerModeAuto => 'Automatic';

	/// en: 'Force Fallback Markers'
	String get forceSkipMarkerFallback => 'Force Fallback Markers';

	/// en: 'Use chapter title patterns even when Plex has markers'
	String get forceSkipMarkerFallbackDescription => 'Use chapter title patterns even when Plex has markers';

	/// en: 'Use TheIntroDB as an intro fallback'
	String get theIntroDbFallback => 'Use TheIntroDB as an intro fallback';

	/// en: 'Use community timings only when the server has no intro marker. Matches can vary by release.'
	String get theIntroDbFallbackDescription => 'Use community timings only when the server has no intro marker. Matches can vary by release.';

	/// en: 'Auto Skip Delay'
	String get autoSkipDelay => 'Auto Skip Delay';

	/// en: 'Wait ${seconds} seconds before auto-skipping'
	String autoSkipDelayDescription({required Object seconds}) => 'Wait ${seconds} seconds before auto-skipping';

	/// en: 'Intro Marker Pattern'
	String get introPattern => 'Intro Marker Pattern';

	/// en: 'Regex pattern to match intro markers in chapter titles'
	String get introPatternDescription => 'Regex pattern to match intro markers in chapter titles';

	/// en: 'Credits Marker Pattern'
	String get creditsPattern => 'Credits Marker Pattern';

	/// en: 'Regex pattern to match credits markers in chapter titles'
	String get creditsPatternDescription => 'Regex pattern to match credits markers in chapter titles';

	/// en: 'Prerolls'
	String get prerolls => 'Prerolls';

	/// en: 'Play prerolls before movies'
	String get playPrerollsBeforeMovies => 'Play prerolls before movies';

	/// en: 'Plays a random clip from your selection below before each movie. Press back to skip.'
	String get playPrerollsBeforeMoviesDescription => 'Plays a random clip from your selection below before each movie. Press back to skip.';

	/// en: 'Preroll library'
	String get prerollLibrary => 'Preroll library';

	/// en: 'Not set'
	String get prerollLibraryNotSet => 'Not set';

	/// en: 'No libraries found on your servers.'
	String get prerollLibraryNoneFound => 'No libraries found on your servers.';

	/// en: 'Selected prerolls'
	String get prerollSelection => 'Selected prerolls';

	/// en: 'Pick a library first'
	String get prerollSelectionPickLibraryFirst => 'Pick a library first';

	/// en: 'No prerolls selected'
	String get prerollSelectionNoneSelected => 'No prerolls selected';

	/// en: '${count} selected'
	String prerollSelectionCount({required Object count}) => '${count} selected';

	/// en: 'Select prerolls'
	String get prerollItemPicker => 'Select prerolls';

	/// en: 'Couldn't load items from this library.'
	String get prerollItemPickerLoadFailed => 'Couldn\'t load items from this library.';

	/// en: 'Invalid regular expression'
	String get invalidRegex => 'Invalid regular expression';

	/// en: 'Regular expression'
	String get regex => 'Regular expression';

	/// en: 'Downloads'
	String get downloads => 'Downloads';

	/// en: 'Choose where to store downloaded content'
	String get downloadLocationDescription => 'Choose where to store downloaded content';

	/// en: 'Default (App Storage)'
	String get downloadLocationDefault => 'Default (App Storage)';

	/// en: 'Custom Location'
	String get downloadLocationCustom => 'Custom Location';

	/// en: 'Select Folder'
	String get selectFolder => 'Select Folder';

	/// en: 'Reset to Default'
	String get resetToDefault => 'Reset to Default';

	/// en: 'Current: ${path}'
	String currentPath({required Object path}) => 'Current: ${path}';

	/// en: 'Download location changed'
	String get downloadLocationChanged => 'Download location changed';

	/// en: 'Download location reset to default'
	String get downloadLocationReset => 'Download location reset to default';

	/// en: 'Selected folder is not writable'
	String get downloadLocationInvalid => 'Selected folder is not writable';

	/// en: 'Folder selection is not available on this device'
	String get downloadLocationPickerUnavailable => 'Folder selection is not available on this device';

	/// en: 'Download on Wi-Fi only'
	String get downloadOnWifiOnly => 'Download on Wi-Fi only';

	/// en: 'Prevent downloads when on cellular data'
	String get downloadOnWifiOnlyDescription => 'Prevent downloads when on cellular data';

	/// en: 'Auto-remove watched downloads'
	String get autoRemoveWatchedDownloads => 'Auto-remove watched downloads';

	/// en: 'Delete watched downloads automatically'
	String get autoRemoveWatchedDownloadsDescription => 'Delete watched downloads automatically';

	/// en: 'Auto-download Continue Watching'
	String get autoDownloadContinueWatching => 'Auto-download Continue Watching';

	/// en: 'Keep items on your Continue Watching shelf downloaded, and remove them once they leave the shelf'
	String get autoDownloadContinueWatchingDescription => 'Keep items on your Continue Watching shelf downloaded, and remove them once they leave the shelf';

	/// en: 'Download quality'
	String get downloadQuality => 'Download quality';

	/// en: 'Plex prepares a converted copy in its download queue. Jellyfin and Emby transcode while the file downloads; interrupted transfers may need to restart.'
	String get downloadQualityDescription => 'Plex prepares a converted copy in its download queue. Jellyfin and Emby transcode while the file downloads; interrupted transfers may need to restart.';

	/// en: 'Choose quality for each download'
	String get askDownloadQualityEachTime => 'Choose quality for each download';

	/// en: 'Show the quality picker before queueing each video download'
	String get askDownloadQualityEachTimeDescription => 'Show the quality picker before queueing each video download';

	/// en: 'Downloads are blocked on cellular. Use Wi-Fi or change the setting.'
	String get cellularDownloadBlocked => 'Downloads are blocked on cellular. Use Wi-Fi or change the setting.';

	/// en: 'Maximum Volume'
	String get maxVolume => 'Maximum Volume';

	/// en: 'Allow volume boost above 100% for quiet media'
	String get maxVolumeDescription => 'Allow volume boost above 100% for quiet media';

	/// en: '${percent}%'
	String maxVolumePercent({required Object percent}) => '${percent}%';

	/// en: 'Discord Rich Presence'
	String get discordRichPresence => 'Discord Rich Presence';

	/// en: 'Show what you're watching on Discord'
	String get discordRichPresenceDescription => 'Show what you\'re watching on Discord';

	/// en: 'Services'
	String get services => 'Services';

	/// en: 'Connect Trakt, MyAnimeList, Seerr, and more'
	String get servicesDescription => 'Connect Trakt, MyAnimeList, Seerr, and more';

	/// en: 'Reorder and hide libraries'
	String get manageLibrariesDescription => 'Reorder and hide libraries';

	/// en: 'Companion Remote Server'
	String get companionRemoteServer => 'Companion Remote Server';

	/// en: 'Allow mobile devices on your network to control this app'
	String get companionRemoteServerDescription => 'Allow mobile devices on your network to control this app';

	/// en: 'Couldn't start the companion server'
	String get companionRemoteServerStartFailed => 'Couldn\'t start the companion server';

	/// en: 'Couldn't stop the companion server'
	String get companionRemoteServerStopFailed => 'Couldn\'t stop the companion server';

	/// en: 'Auto Picture-in-Picture'
	String get autoPip => 'Auto Picture-in-Picture';

	/// en: 'Automatically enter picture-in-picture when you leave the app during playback'
	String get autoPipDescription => 'Automatically enter picture-in-picture when you leave the app during playback';

	/// en: 'Match Content Frame Rate'
	String get matchContentFrameRate => 'Match Content Frame Rate';

	/// en: 'Match display refresh rate to video content'
	String get matchContentFrameRateDescription => 'Match display refresh rate to video content';

	/// en: 'Match Content Resolution'
	String get matchContentResolution => 'Match Content Resolution';

	/// en: 'Switch the display to the video's native resolution so your TV handles upscaling. Menus and subtitles are upscaled too during playback'
	String get matchContentResolutionDescription => 'Switch the display to the video\'s native resolution so your TV handles upscaling. Menus and subtitles are upscaled too during playback';

	/// en: 'Match Refresh Rate'
	String get matchRefreshRate => 'Match Refresh Rate';

	/// en: 'Match display refresh rate in fullscreen'
	String get matchRefreshRateDescription => 'Match display refresh rate in fullscreen';

	/// en: 'Motion processing'
	String get motionProcessing => 'Motion processing';

	/// en: 'Motion smoothing'
	String get motionSmoothing => 'Motion smoothing';

	/// en: 'Smooth motion on compatible video. Fast movement can look soft or show artifacts.'
	String get motionSmoothingDescription => 'Smooth motion on compatible video. Fast movement can look soft or show artifacts.';

	/// en: 'Motion smoothing is unavailable on this playback path.'
	String get motionSmoothingUnavailableDescription => 'Motion smoothing is unavailable on this playback path.';

	/// en: 'The player could not apply motion smoothing. Playback will continue unchanged.'
	String get motionSmoothingApplyFailed => 'The player could not apply motion smoothing. Playback will continue unchanged.';

	/// en: 'Motion smoothing is disabled for live playback to preserve stream timing.'
	String get motionSmoothingLiveUnavailableDescription => 'Motion smoothing is disabled for live playback to preserve stream timing.';

	/// en: 'MPV has not activated display-synchronized interpolation for this session.'
	String get motionSmoothingNotActiveDescription => 'MPV has not activated display-synchronized interpolation for this session.';

	/// en: 'Off'
	String get motionSmoothingOff => 'Off';

	/// en: 'Keep the player’s existing display and frame cadence.'
	String get motionSmoothingOffDescription => 'Keep the player’s existing display and frame cadence.';

	/// en: 'Motion smoothing saved. Reopen the video to apply it.'
	String get motionSmoothingSavedForNextPlayback => 'Motion smoothing saved. Reopen the video to apply it.';

	/// en: 'Motion smoothing is off.'
	String get motionSmoothingNowOff => 'Motion smoothing is off.';

	/// en: 'MPV frame blending is on (${source} fps on a ${display} Hz display).'
	String motionSmoothingNowMpv({required Object source, required Object display}) => 'MPV frame blending is on (${source} fps on a ${display} Hz display).';

	/// en: 'MPV frame blending is on, but ${display} Hz already shows each ${source} fps frame evenly, so motion will look almost the same. MPV blends frames; it does not create new motion.'
	String motionSmoothingNowMpvSubtle({required Object display, required Object source}) => 'MPV frame blending is on, but ${display} Hz already shows each ${source} fps frame evenly, so motion will look almost the same. MPV blends frames; it does not create new motion.';

	/// en: 'Motion-compensated smoothing is on: generating in-between frames for ${source} fps on a ${display} Hz display.'
	String motionSmoothingNowVectors({required Object source, required Object display}) => 'Motion-compensated smoothing is on: generating in-between frames for ${source} fps on a ${display} Hz display.';

	/// en: 'Neural motion smoothing is starting.'
	String get motionSmoothingNowNeural => 'Neural motion smoothing is starting.';

	/// en: 'Neural can't run on this video: ${reason}.'
	String motionSmoothingNeuralFellBack({required Object reason}) => 'Neural can\'t run on this video: ${reason}.';

	/// en: 'Motion smoothing hasn't generated any frames for this video yet, so motion looks unchanged. It needs a steady 24 or 30 fps, 8-bit 4:2:0 source.'
	String get motionSmoothingNoFrames => 'Motion smoothing hasn\'t generated any frames for this video yet, so motion looks unchanged. It needs a steady 24 or 30 fps, 8-bit 4:2:0 source.';

	/// en: 'it needs 1280×720 or 1920×1080 video'
	String get neuralRejectedResolution => 'it needs 1280×720 or 1920×1080 video';

	/// en: 'HDR and Dolby Vision aren't supported'
	String get neuralRejectedDynamicRange => 'HDR and Dolby Vision aren\'t supported';

	/// en: 'it needs 24 or 30 fps video'
	String get neuralRejectedFrameRate => 'it needs 24 or 30 fps video';

	/// en: 'the video isn't confirmed progressive'
	String get neuralRejectedInterlaced => 'the video isn\'t confirmed progressive';

	/// en: 'the Neural runtime or model isn't available'
	String get neuralRejectedRuntime => 'the Neural runtime or model isn\'t available';

	/// en: 'MPV'
	String get motionSmoothingMpv => 'MPV';

	/// en: 'On Linux and Windows, blend frames to match the display refresh rate on compatible MPV output. Fast motion can look softer. On LG and Samsung TVs, MPV uses OpenCL or software blending on compatible video.'
	String get motionSmoothingMpvDescription => 'On Linux and Windows, blend frames to match the display refresh rate on compatible MPV output. Fast motion can look softer. On LG and Samsung TVs, MPV uses OpenCL or software blending on compatible video.';

	/// en: 'Neural interpolation'
	String get neuralInterpolation => 'Neural interpolation';

	/// en: 'Presets'
	String get neuralInterpolationPresets => 'Presets';

	/// en: 'Neural unavailable'
	String get neuralInterpolationUnavailable => 'Neural unavailable';

	/// en: 'Generate intermediate frames on supported video. On Linux and Windows, the Pleazyng Motion Engine tries a compatible NPU or GPU, with CPU inference where available. On other devices, the provider depends on the playback backend. See playback diagnostics for the provider in use.'
	String get neuralInterpolationUnavailableDescription => 'Generate intermediate frames on supported video. On Linux and Windows, the Pleazyng Motion Engine tries a compatible NPU or GPU, with CPU inference where available. On other devices, the provider depends on the playback backend. See playback diagnostics for the provider in use.';

	/// en: 'Performance'
	String get neuralInterpolationPresetPerformance => 'Performance';

	/// en: 'Balanced'
	String get neuralInterpolationPresetBalanced => 'Balanced';

	/// en: 'Quality'
	String get neuralInterpolationPresetQuality => 'Quality';

	/// en: 'Only when plugged in'
	String get neuralOnlyWhenPluggedIn => 'Only when plugged in';

	/// en: 'Pause Neural processing when running on battery. MPV smoothing stays available where supported; Neural resumes on the next video while connected to external power.'
	String get neuralOnlyWhenPluggedInDescription => 'Pause Neural processing when running on battery. MPV smoothing stays available where supported; Neural resumes on the next video while connected to external power.';

	/// en: 'Paused on battery; MPV smoothing remains available where supported.'
	String get neuralPowerLimited => 'Paused on battery; MPV smoothing remains available where supported.';

	/// en: 'Paused at elevated device temperature; MPV smoothing remains available where supported.'
	String get neuralThermalLimited => 'Paused at elevated device temperature; MPV smoothing remains available where supported.';

	/// en: 'Match Dynamic Range'
	String get matchDynamicRange => 'Match Dynamic Range';

	/// en: 'Switch HDR on for HDR content, then back to SDR'
	String get matchDynamicRangeDescription => 'Switch HDR on for HDR content, then back to SDR';

	/// en: 'Display Switch Delay'
	String get displaySwitchDelay => 'Display Switch Delay';

	/// en: 'Tunneled Playback'
	String get tunneledPlayback => 'Tunneled Playback';

	/// en: 'Use video tunneling. Disable if HDR playback shows black video or motion stutters.'
	String get tunneledPlaybackDescription => 'Use video tunneling. Disable if HDR playback shows black video or motion stutters.';

	/// en: 'Audio Passthrough'
	String get audioPassthrough => 'Audio Passthrough';

	/// en: 'Send Dolby/DTS audio to your receiver or TV without re-encoding, preserving surround sound. Turn off if you have no sound.'
	String get audioPassthroughDescription => 'Send Dolby/DTS audio to your receiver or TV without re-encoding, preserving surround sound. Turn off if you have no sound.';

	/// en: 'Use Apple's native Dolby decoder for Dolby Digital Plus, including Atmos. DTS and TrueHD still play as multichannel PCM. Turn off if you have no sound.'
	String get audioPassthroughDescriptionApple => 'Use Apple\'s native Dolby decoder for Dolby Digital Plus, including Atmos. DTS and TrueHD still play as multichannel PCM. Turn off if you have no sound.';

	/// en: 'Use Apple's native Dolby decoder for Dolby Digital Plus, including Atmos. On iOS, iPadOS and tvOS 26 or later, TrueHD Atmos and DTS:X play as spatial audio. Other DTS and TrueHD tracks play as multichannel PCM. Turn off if you have no sound.'
	String get audioPassthroughDescriptionAppleSpatial => 'Use Apple\'s native Dolby decoder for Dolby Digital Plus, including Atmos. On iOS, iPadOS and tvOS 26 or later, TrueHD Atmos and DTS:X play as spatial audio. Other DTS and TrueHD tracks play as multichannel PCM. Turn off if you have no sound.';

	/// en: 'Off while loudness normalization is on'
	String get audioPassthroughOverriddenByNormalization => 'Off while loudness normalization is on';

	/// en: 'Audio Channels'
	String get audioChannelLimit => 'Audio Channels';

	/// en: 'Mix decoded audio down for speakers, headphones, or HDMI setups that cannot play every channel'
	String get audioChannelLimitDescription => 'Mix decoded audio down for speakers, headphones, or HDMI setups that cannot play every channel';

	/// en: 'Original'
	String get audioChannelLimitOriginal => 'Original';

	/// en: 'Play every channel in the track'
	String get audioChannelLimitOriginalDescription => 'Play every channel in the track';

	/// en: 'Up to 5.1'
	String get audioChannelLimitSurround51 => 'Up to 5.1';

	/// en: 'Mix 7.1 down to 5.1 for TVs and receivers that only take 5.1 PCM. Passthrough is unaffected.'
	String get audioChannelLimitSurround51Description => 'Mix 7.1 down to 5.1 for TVs and receivers that only take 5.1 PCM. Passthrough is unaffected.';

	/// en: 'Stereo'
	String get audioChannelLimitStereo => 'Stereo';

	/// en: 'Mix down to two channels for stereo speakers or headphones. Turns passthrough off.'
	String get audioChannelLimitStereoDescription => 'Mix down to two channels for stereo speakers or headphones. Turns passthrough off.';

	/// en: 'Center Channel Boost'
	String get downmixCenterBoost => 'Center Channel Boost';

	/// en: '${db} dB'
	String downmixCenterBoostValue({required Object db}) => '${db} dB';

	/// en: 'Boost (dB)'
	String get downmixCenterBoostLabel => 'Boost (dB)';

	/// en: 'dB'
	String get downmixCenterBoostShort => 'dB';

	/// en: 'Normalize Volume on Downmix'
	String get audioDownmixNormalize => 'Normalize Volume on Downmix';

	/// en: 'Lower the mix to prevent clipping. Turn off to keep the original volume (may distort loud scenes).'
	String get audioDownmixNormalizeDescription => 'Lower the mix to prevent clipping. Turn off to keep the original volume (may distort loud scenes).';

	/// en: 'Dolby Vision Conversion'
	String get dvConversionMode => 'Dolby Vision Conversion';

	/// en: 'Choose how Dolby Vision Profile 7 files are handled.'
	String get dvConversionModeDescription => 'Choose how Dolby Vision Profile 7 files are handled.';

	/// en: 'Auto'
	String get dvConversionAuto => 'Auto';

	/// en: 'Native / Disabled'
	String get dvConversionNative => 'Native / Disabled';

	/// en: 'P7 → P8.1'
	String get dvConversionDv81 => 'P7 → P8.1';

	/// en: 'P7 → HEVC'
	String get dvConversionHevcStrip => 'P7 → HEVC';

	/// en: 'Use device capability detection and normal fallback behavior'
	String get dvConversionAutoDescription => 'Use device capability detection and normal fallback behavior';

	/// en: 'Force native DV7 and suppress DV conversion retry'
	String get dvConversionNativeDescription => 'Force native DV7 and suppress DV conversion retry';

	/// en: 'Force inline RPU conversion to Dolby Vision profile 8.1'
	String get dvConversionDv81Description => 'Force inline RPU conversion to Dolby Vision profile 8.1';

	/// en: 'Strip Dolby Vision RPU/EL layers and present plain HEVC'
	String get dvConversionHevcStripDescription => 'Strip Dolby Vision RPU/EL layers and present plain HEVC';

	/// en: 'Experimental Dolby Vision'
	String get experimentalDolbyVision => 'Experimental Dolby Vision';

	/// en: 'Try Dolby Vision/FEL automatically and fall back to compatible playback when unavailable. On by default; actual output depends on the device.'
	String get experimentalDolbyVisionDescription => 'Try Dolby Vision/FEL automatically and fall back to compatible playback when unavailable. On by default; actual output depends on the device.';

	/// en: 'Compatibility fallback'
	String get dvCompatibilityFallback => 'Compatibility fallback';

	/// en: 'Use the standard renderer if the experiment cannot start. FEL data may be lost.'
	String get dvCompatibilityFallbackDescription => 'Use the standard renderer if the experiment cannot start. FEL data may be lost.';

	/// en: 'Video experiment logging'
	String get dvExperimentDiagnostics => 'Video experiment logging';

	/// en: 'Enable detailed player logs on the next playback.'
	String get dvExperimentDiagnosticsDescription => 'Enable detailed player logs on the next playback.';

	/// en: 'Disable Dolby Vision'
	String get disableDolbyVision => 'Disable Dolby Vision';

	/// en: 'Play the file's HDR10 or HLG layer instead of Dolby Vision, when it has one'
	String get disableDolbyVisionDescription => 'Play the file\'s HDR10 or HLG layer instead of Dolby Vision, when it has one';

	/// en: 'HDR to SDR Conversion'
	String get hdrSdrConversion => 'HDR to SDR Conversion';

	/// en: 'Choose what converts HDR video when the display can't show HDR.'
	String get hdrSdrConversionDescription => 'Choose what converts HDR video when the display can\'t show HDR.';

	/// en: 'Auto'
	String get hdrSdrConversionAuto => 'Auto';

	/// en: 'Device on Android 9 and later, player on older versions'
	String get hdrSdrConversionAutoDescription => 'Device on Android 9 and later, player on older versions';

	/// en: 'Device'
	String get hdrSdrConversionDevice => 'Device';

	/// en: 'Your device's video hardware converts it. Fastest, but colors depend on the device'
	String get hdrSdrConversionDeviceDescription => 'Your device\'s video hardware converts it. Fastest, but colors depend on the device';

	/// en: 'Player'
	String get hdrSdrConversionPlayer => 'Player';

	/// en: 'The player converts it. Consistent colors, but 4K may stutter on low-end TV boxes'
	String get hdrSdrConversionPlayerDescription => 'The player converts it. Consistent colors, but 4K may stutter on low-end TV boxes';

	/// en: 'Deinterlacing'
	String get deinterlace => 'Deinterlacing';

	/// en: 'Remove combing artifacts from interlaced video (mpv player only)'
	String get deinterlaceDescription => 'Remove combing artifacts from interlaced video (mpv player only)';

	/// en: 'Off'
	String get deinterlaceOff => 'Off';

	/// en: 'Show interlaced video as it is decoded'
	String get deinterlaceOffDescription => 'Show interlaced video as it is decoded';

	/// en: 'Video'
	String get deinterlaceVideo => 'Video';

	/// en: 'Turn each field into a full frame. For video shot for TV, like sports, news, and concerts'
	String get deinterlaceVideoDescription => 'Turn each field into a full frame. For video shot for TV, like sports, news, and concerts';

	/// en: 'Film'
	String get deinterlaceFilm => 'Film';

	/// en: 'Restore the original frames of film and animation telecined to 29.97 fps, common on NTSC DVDs. Video shot for TV stutters. Live TV uses Video'
	String get deinterlaceFilmDescription => 'Restore the original frames of film and animation telecined to 29.97 fps, common on NTSC DVDs. Video shot for TV stutters. Live TV uses Video';

	/// en: 'Ask for profile on app open'
	String get requireProfileSelectionOnOpen => 'Ask for profile on app open';

	/// en: 'Show profile selection every time the app is opened'
	String get requireProfileSelectionOnOpenDescription => 'Show profile selection every time the app is opened';

	/// en: 'Force TV mode'
	String get forceTvMode => 'Force TV mode';

	/// en: 'Force TV layout. For devices that don't auto-detect. Requires restart.'
	String get forceTvModeDescription => 'Force TV layout. For devices that don\'t auto-detect. Requires restart.';

	/// en: 'Start in fullscreen'
	String get startInFullscreen => 'Start in fullscreen';

	/// en: 'Open Pleazyng in fullscreen mode at launch'
	String get startInFullscreenDescription => 'Open Pleazyng in fullscreen mode at launch';

	/// en: 'Exit fullscreen on player close'
	String get exitFullscreenOnPlayerClose => 'Exit fullscreen on player close';

	/// en: 'Automatically exit fullscreen when closing the video player'
	String get exitFullscreenOnPlayerCloseDescription => 'Automatically exit fullscreen when closing the video player';

	/// en: 'Auto-Hide Performance Overlay'
	String get autoHidePerformanceOverlay => 'Auto-Hide Performance Overlay';

	/// en: 'Fade the performance overlay with the playback controls'
	String get autoHidePerformanceOverlayDescription => 'Fade the performance overlay with the playback controls';

	/// en: 'Show Navigation Bar Labels'
	String get showNavBarLabels => 'Show Navigation Bar Labels';

	/// en: 'Display text labels under navigation bar icons'
	String get showNavBarLabelsDescription => 'Display text labels under navigation bar icons';

	/// en: 'Startup Section'
	String get startupSection => 'Startup Section';

	/// en: 'Preferred Server'
	String get preferredServer => 'Preferred Server';

	/// en: 'Prioritize this server's results while keeping every connected server available.'
	String get preferredServerDescription => 'Prioritize this server\'s results while keeping every connected server available.';

	/// en: 'Automatic'
	String get preferredServerAutomatic => 'Automatic';

	/// en: 'Show Explore Tab'
	String get showExploreTab => 'Show Explore Tab';

	/// en: 'Display the Explore tab with content from Plex Discover and connected trackers'
	String get showExploreTabDescription => 'Display the Explore tab with content from Plex Discover and connected trackers';

	/// en: 'Hide empty libraries'
	String get hideEmptyLibraries => 'Hide empty libraries';

	/// en: 'Remove libraries with a server-reported item count of zero from navigation.'
	String get hideEmptyLibrariesDescription => 'Remove libraries with a server-reported item count of zero from navigation.';

	/// en: 'Default to Favorite Channels'
	String get liveTvDefaultFavorites => 'Default to Favorite Channels';

	/// en: 'Show only favorite channels when opening Live TV'
	String get liveTvDefaultFavoritesDescription => 'Show only favorite channels when opening Live TV';

	/// en: 'General'
	String get general => 'General';

	/// en: 'Language, startup, and window behavior'
	String get generalDescription => 'Language, startup, and window behavior';

	/// en: 'Language & Region'
	String get languageAndRegion => 'Language & Region';

	/// en: 'Startup'
	String get startup => 'Startup';

	/// en: 'Display'
	String get display => 'Display';

	/// en: 'Library & Cards'
	String get libraryAndCards => 'Library & Cards';

	/// en: 'Home Screen'
	String get homeScreen => 'Home Screen';

	/// en: 'Navigation'
	String get navigation => 'Navigation';

	/// en: 'Window'
	String get window => 'Window';

	/// en: 'Live TV'
	String get liveTv => 'Live TV';

	/// en: 'Player'
	String get player => 'Player';

	/// en: 'Video & Display'
	String get videoAndDisplay => 'Video & Display';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'Quality'
	String get quality => 'Quality';

	/// en: 'Subtitles'
	String get subtitles => 'Subtitles';

	/// en: 'Seek & Timing'
	String get seekAndTiming => 'Seek & Timing';

	/// en: 'Behavior'
	String get behavior => 'Behavior';

	/// en: 'Gestures'
	String get gestures => 'Gestures';

	/// en: 'Brightness Swipe'
	String get gestureBrightnessSwipe => 'Brightness Swipe';

	/// en: 'Swipe up or down on the left edge to adjust brightness'
	String get gestureBrightnessSwipeDescription => 'Swipe up or down on the left edge to adjust brightness';

	/// en: 'Volume Swipe'
	String get gestureVolumeSwipe => 'Volume Swipe';

	/// en: 'Swipe up or down on the right edge to adjust volume'
	String get gestureVolumeSwipeDescription => 'Swipe up or down on the right edge to adjust volume';

	/// en: 'Pinch to Zoom'
	String get gesturePinchToZoom => 'Pinch to Zoom';

	/// en: 'Pinch on the video to zoom in or out'
	String get gesturePinchToZoomDescription => 'Pinch on the video to zoom in or out';

	/// en: 'Seek Swipe'
	String get gestureSeekSwipe => 'Seek Swipe';

	/// en: 'Swipe left or right anywhere on the video to seek; release to jump'
	String get gestureSeekSwipeDescription => 'Swipe left or right anywhere on the video to seek; release to jump';

	/// en: 'Remember Brightness Level'
	String get rememberBrightnessLevel => 'Remember Brightness Level';

	/// en: 'Start playback at the brightness set by the last swipe'
	String get rememberBrightnessLevelDescription => 'Start playback at the brightness set by the last swipe';

	/// en: 'Controls'
	String get controls => 'Controls';

	/// en: 'Remember Player Changes'
	String get rememberPlayerChanges => 'Remember Player Changes';

	/// en: 'Where a change made during playback is saved and reapplied from'
	String get rememberPlayerChangesDescription => 'Where a change made during playback is saved and reapplied from';

	/// en: 'Playback Speed'
	String get scopePlaybackSpeed => 'Playback Speed';

	/// en: 'Shader Preset'
	String get scopeShaderPreset => 'Shader Preset';

	/// en: 'Aspect Ratio'
	String get scopeAspectRatio => 'Aspect Ratio';

	/// en: 'Zoom'
	String get scopeZoom => 'Zoom';

	/// en: 'Audio & Subtitle Sync'
	String get scopeSyncOffsets => 'Audio & Subtitle Sync';

	/// en: 'Don't save'
	String get playerScopeOff => 'Don\'t save';

	/// en: 'Everywhere'
	String get playerScopeGlobal => 'Everywhere';

	/// en: 'Per library'
	String get playerScopeLibrary => 'Per library';

	/// en: 'Per show or movie'
	String get playerScopeTitle => 'Per show or movie';

	/// en: 'Export Pleazyng settings'
	String get exportDialogTitle => 'Export Pleazyng settings';

	/// en: 'Follow system'
	String get followSystem => 'Follow system';

	/// en: 'Match interface language'
	String get followAppLanguage => 'Match interface language';

	/// en: 'Regional formats'
	String get regionFormat => 'Regional formats';

	/// en: 'Choose how dates, numbers and measurements appear.'
	String get regionFormatDescription => 'Choose how dates, numbers and measurements appear.';

	/// en: 'Metadata language'
	String get metadataLanguage => 'Metadata language';

	/// en: 'Preferred titles and descriptions where the server supports it. Audio and subtitle preferences stay separate.'
	String get metadataLanguageDescription => 'Preferred titles and descriptions where the server supports it. Audio and subtitle preferences stay separate.';

	/// en: 'Enter fullscreen when playback starts'
	String get enterFullscreenOnPlaybackStart => 'Enter fullscreen when playback starts';

	/// en: 'Open desktop video in fullscreen when playback starts'
	String get enterFullscreenOnPlaybackStartDescription => 'Open desktop video in fullscreen when playback starts';

	/// en: 'Extend video into display cutout'
	String get extendVideoIntoDisplayCutout => 'Extend video into display cutout';

	/// en: 'Let fullscreen video use the camera cutout on Android phones'
	String get extendVideoIntoDisplayCutoutDescription => 'Let fullscreen video use the camera cutout on Android phones';

	/// en: 'Choose the language used for Pleazyng controls and messages. Follow system tracks your device language.'
	String get languageDescription => 'Choose the language used for Pleazyng controls and messages. Follow system tracks your device language.';

	/// en: 'Choose the colors and contrast used throughout the app.'
	String get themeDescription => 'Choose the colors and contrast used throughout the app.';

	/// en: 'Change how many library cards fit in each row.'
	String get libraryDensityDescription => 'Change how many library cards fit in each row.';

	/// en: 'Resize the interface on this car display without changing your device-wide text size.'
	String get displayScaleDescription => 'Resize the interface on this car display without changing your device-wide text size.';

	/// en: 'Set the volume of theme songs relative to other audio.'
	String get themeSongVolumeDescription => 'Set the volume of theme songs relative to other audio.';

	/// en: 'Choose whether library items appear as posters in a grid or as a compact list.'
	String get viewModeDescription => 'Choose whether library items appear as posters in a grid or as a compact list.';

	/// en: 'Arrange library items in rows and columns of posters.'
	String get gridViewDescription => 'Arrange library items in rows and columns of posters.';

	/// en: 'Show library items in a vertical list with more text per item.'
	String get listViewDescription => 'Show library items in a vertical list with more text per item.';

	/// en: 'Set the gap between posters in library grids.'
	String get gridSpacingDescription => 'Set the gap between posters in library grids.';

	/// en: 'Fit more posters across the screen with smaller gaps.'
	String get gridSpacingTightDescription => 'Fit more posters across the screen with smaller gaps.';

	/// en: 'Use the standard gap between posters.'
	String get gridSpacingNormalDescription => 'Use the standard gap between posters.';

	/// en: 'Add larger gaps between posters for more separation.'
	String get gridSpacingSpaciousDescription => 'Add larger gaps between posters for more separation.';

	/// en: 'Choose which artwork appears on episode cards.'
	String get episodePosterModeDescription => 'Choose which artwork appears on episode cards.';

	/// en: 'Use the show’s series poster for every episode.'
	String get seriesPosterDescription => 'Use the show’s series poster for every episode.';

	/// en: 'Use the season poster for each episode when available.'
	String get seasonPosterDescription => 'Use the season poster for each episode when available.';

	/// en: 'Use a frame from the episode when available.'
	String get episodeThumbnailDescription => 'Use a frame from the episode when available.';

	/// en: 'Choose what happens when you activate a Continue Watching card.'
	String get continueWatchingActionDescription => 'Choose what happens when you activate a Continue Watching card.';

	/// en: 'Start the movie or episode immediately.'
	String get continueWatchingPlayDescription => 'Start the movie or episode immediately.';

	/// en: 'Open the title page first so you can review details and choose an action.'
	String get continueWatchingDetailsDescription => 'Open the title page first so you can review details and choose an action.';

	/// en: 'Choose what happens when you activate an episode card.'
	String get episodeActionDescription => 'Choose what happens when you activate an episode card.';

	/// en: 'Start the episode immediately.'
	String get episodePlayDescription => 'Start the episode immediately.';

	/// en: 'Open the episode page before playback.'
	String get episodeDetailsDescription => 'Open the episode page before playback.';

	/// en: 'Choose how long Pleazyng waits without input before showing artwork.'
	String get contentScreensaverDelayDescription => 'Choose how long Pleazyng waits without input before showing artwork.';

	/// en: 'Choose how large the cards are in the Continue Watching row.'
	String get continueWatchingRowSizeDescription => 'Choose how large the cards are in the Continue Watching row.';

	/// en: 'Show smaller cards so more items fit across the row.'
	String get rowSizeCompactDescription => 'Show smaller cards so more items fit across the row.';

	/// en: 'Use the standard card size.'
	String get rowSizeStandardDescription => 'Use the standard card size.';

	/// en: 'Show larger cards with more artwork detail.'
	String get rowSizeLargeDescription => 'Show larger cards with more artwork detail.';

	/// en: 'Choose the animation and artwork effects budget for this device.'
	String get visualEffectsDescription => 'Choose the animation and artwork effects budget for this device.';

	/// en: 'Use the full animation and artwork effects on every device.'
	String get visualEffectsFullDescription => 'Use the full animation and artwork effects on every device.';

	/// en: 'Choose which section opens when Pleazyng starts.'
	String get startupSectionDescription => 'Choose which section opens when Pleazyng starts.';

	late final Translations$settings$startupSectionOptions$en startupSectionOptions = Translations$settings$startupSectionOptions$en.internal(_root);

	/// en: 'Set the distance moved by the short backward and forward seek controls.'
	String get smallSkipDurationDescription => 'Set the distance moved by the short backward and forward seek controls.';

	/// en: 'Set the distance moved by the long backward and forward seek controls.'
	String get largeSkipDurationDescription => 'Set the distance moved by the long backward and forward seek controls.';

	/// en: 'Move playback back by this amount when resuming a video.'
	String get rewindOnResumeDescription => 'Move playback back by this amount when resuming a video.';

	/// en: 'Set the initial duration used when you start the sleep timer.'
	String get defaultSleepTimerDescription => 'Set the initial duration used when you start the sleep timer.';

	/// en: 'Wait this long before starting the next episode. Set to 0 to start immediately.'
	String get playNextCountdownDescription => 'Wait this long before starting the next episode. Set to 0 to start immediately.';

	/// en: 'Applies when an intro, credits, or ad is set to skip automatically.'
	String get autoSkipDelaySettingDescription => 'Applies when an intro, credits, or ad is set to skip automatically.';

	/// en: 'Raise dialogue in the center channel when surround audio is mixed down to stereo.'
	String get downmixCenterBoostDescription => 'Raise dialogue in the center channel when surround audio is mixed down to stereo.';

	/// en: 'Wait before changing display mode so the TV or receiver can finish its previous switch.'
	String get displaySwitchDelayDescription => 'Wait before changing display mode so the TV or receiver can finish its previous switch.';

	/// en: 'Choose which playback engine decodes and renders video on this device.'
	String get playerBackendDescription => 'Choose which playback engine decodes and renders video on this device.';

	/// en: 'Keep changes for the current playback session only.'
	String get scopeOffDescription => 'Keep changes for the current playback session only.';

	/// en: 'Reuse the same value for every library and title.'
	String get scopeGlobalDescription => 'Reuse the same value for every library and title.';

	/// en: 'Remember a separate value for each library.'
	String get scopeLibraryDescription => 'Remember a separate value for each library.';

	/// en: 'Remember a separate value for each show or movie.'
	String get scopeTitleDescription => 'Remember a separate value for each show or movie.';

	/// en: 'Keep the episode order supplied by the media server.'
	String get specialsOrderingServerDescription => 'Keep the episode order supplied by the media server.';

	/// en: 'Place specials among regular episodes by their air date.'
	String get specialsOrderingAirDateDescription => 'Place specials among regular episodes by their air date.';

	/// en: 'Place every special after the regular seasons.'
	String get specialsOrderingLastDescription => 'Place every special after the regular seasons.';

	/// en: 'Choose whether intro markers play normally, show a skip button, or skip automatically.'
	String get skipIntroModeDescription => 'Choose whether intro markers play normally, show a skip button, or skip automatically.';

	/// en: 'Choose whether credits play normally, show a skip button, or skip automatically.'
	String get skipCreditsModeDescription => 'Choose whether credits play normally, show a skip button, or skip automatically.';

	/// en: 'Choose whether detected ads play normally, show a skip button, or skip automatically.'
	String get skipAdsModeDescription => 'Choose whether detected ads play normally, show a skip button, or skip automatically.';

	/// en: 'Let the active player choose its normal buffer size.'
	String get playbackBufferAutoDescription => 'Let the active player choose its normal buffer size.';

	/// en: 'Keep more media ready ahead of playback; this uses more memory.'
	String get playbackBufferLargeDescription => 'Keep more media ready ahead of playback; this uses more memory.';

	/// en: 'Keep the largest read-ahead buffer; this uses the most memory.'
	String get playbackBufferExtraLargeDescription => 'Keep the largest read-ahead buffer; this uses the most memory.';

	/// en: 'Set the default video resolution and bitrate ceiling for streams that the server transcodes.'
	String get defaultQualityDescription => 'Set the default video resolution and bitrate ceiling for streams that the server transcodes.';

	/// en: 'Override Default Quality when the device is using a cellular-only connection.'
	String get cellularQualityDescription => 'Override Default Quality when the device is using a cellular-only connection.';

	/// en: 'Override Default Quality when connecting to a server over a remote connection.'
	String get remoteQualityDescription => 'Override Default Quality when connecting to a server over a remote connection.';

	/// en: 'Play the source at its available quality without asking the server to transcode it.'
	String get qualityPresetOriginalDescription => 'Play the source at its available quality without asking the server to transcode it.';

	/// en: 'Ask the server for a converted stream using the resolution and bitrate shown above.'
	String get qualityPresetTranscodeOptionDescription => 'Ask the server for a converted stream using the resolution and bitrate shown above.';

	/// en: 'Use the quality selected in Default Quality.'
	String get qualityPresetSameAsDefaultDescription => 'Use the quality selected in Default Quality.';

	/// en: 'Set the maximum audio bitrate requested from the server; Original keeps the source stream.'
	String get musicQualityDescription => 'Set the maximum audio bitrate requested from the server; Original keeps the source stream.';

	/// en: 'Play the source audio without a bitrate-capped transcode.'
	String get musicQualityOriginalDescription => 'Play the source audio without a bitrate-capped transcode.';

	/// en: 'Request a server transcode capped near the bitrate shown above; the actual output can vary.'
	String get musicQualityTranscodeOptionDescription => 'Request a server transcode capped near the bitrate shown above; the actual output can vary.';

	/// en: 'Maximum volume (%)'
	String get maxVolumeInputLabel => 'Maximum volume (%)';

	/// en: 'Check now whether a newer version of Pleazyng is available.'
	String get checkForUpdatesDescription => 'Check now whether a newer version of Pleazyng is available.';

	/// en: 'Choose the app theme and adjust library cards, Home rows, and navigation.'
	String get appearanceDescription => 'Choose the app theme and adjust library cards, Home rows, and navigation.';

	/// en: 'Choose the library that contains the clips available as movie pre-rolls.'
	String get prerollLibraryDescription => 'Choose the library that contains the clips available as movie pre-rolls.';

	/// en: 'Choose which clips from the selected library can play before movies.'
	String get prerollSelectionDescription => 'Choose which clips from the selected library can play before movies.';

	/// en: 'Wait this many minutes without input before showing screensaver artwork.'
	String get contentScreensaverDelayOptionDescription => 'Wait this many minutes without input before showing screensaver artwork.';

	/// en: 'Allow direct playback for this codec when supported. Unchecked codecs are transcoded by the media server.'
	String get videoCodecOptionDescription => 'Allow direct playback for this codec when supported. Unchecked codecs are transcoded by the media server.';

	/// en: 'Show subtitles when muted'
	String get subtitleOnMute => 'Show subtitles when muted';

	/// en: 'Temporarily select an available subtitle while muted, then restore the previous choice when sound returns unless you choose another track.'
	String get subtitleOnMuteDescription => 'Temporarily select an available subtitle while muted, then restore the previous choice when sound returns unless you choose another track.';

	/// en: 'Offline HDR10 / SDR export'
	String get dvOfflineTitle => 'Offline HDR10 / SDR export';

	/// en: 'Create a compatible video from synchronized Dolby Vision base and enhancement HEVC files. All tools are included and run locally. Originals are preserved; picture quality depends on the source.'
	String get dvOfflineDescription => 'Create a compatible video from synchronized Dolby Vision base and enhancement HEVC files. All tools are included and run locally. Originals are preserved; picture quality depends on the source.';

	/// en: 'Choose base-layer HEVC file'
	String get dvOfflineBase => 'Choose base-layer HEVC file';

	/// en: 'Choose enhancement-layer HEVC file'
	String get dvOfflineEnhancement => 'Choose enhancement-layer HEVC file';

	/// en: 'Source frame rate (for example 24000/1001)'
	String get dvOfflineFrameRate => 'Source frame rate (for example 24000/1001)';

	/// en: 'Choose different synchronized layer files and a frame rate from 1 to 120 fps.'
	String get dvOfflineInvalid => 'Choose different synchronized layer files and a frame rate from 1 to 120 fps.';

	/// en: 'Choose a new .mkv filename. Existing media and reports are preserved.'
	String get dvOfflineNewOutput => 'Choose a new .mkv filename. Existing media and reports are preserved.';

	/// en: 'HDR10 · 10-bit HEVC'
	String get dvOfflineHdr10 => 'HDR10 · 10-bit HEVC';

	/// en: 'SDR · H.264'
	String get dvOfflineSdr => 'SDR · H.264';

	/// en: 'Buffer Size: ${size} MiB'
	String streamBufferSizeMiB({required Object size}) => 'Buffer Size: ${size} MiB';

	/// en: 'Apple TV Top Shelf · Continue Watching'
	String get showTopShelfContent => 'Apple TV Top Shelf · Continue Watching';

	/// en: 'Turn off to show only Pleazyng artwork for all profiles.'
	String get showTopShelfContentDescription => 'Turn off to show only Pleazyng artwork for all profiles.';

	/// en: 'Could not update Apple TV Top Shelf. Try again.'
	String get topShelfUpdateFailed => 'Could not update Apple TV Top Shelf. Try again.';

	/// en: 'Show Stop button in player'
	String get showStopButton => 'Show Stop button in player';

	/// en: 'Show finish time'
	String get showFinishTime => 'Show finish time';

	/// en: 'Show when the current video will end next to the remaining time.'
	String get showFinishTimeDescription => 'Show when the current video will end next to the remaining time.';
}

// Path: themeEditor
class Translations$themeEditor$en {
	Translations$themeEditor$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Built-in'
	String get builtIn => 'Built-in';

	/// en: 'Presets'
	String get presets => 'Presets';

	/// en: 'Custom'
	String get custom => 'Custom';

	/// en: 'Not created yet'
	String get customEmpty => 'Not created yet';

	/// en: 'Edit custom theme'
	String get editCustom => 'Edit custom theme';

	/// en: 'Choose every color yourself'
	String get editCustomDescription => 'Choose every color yourself';

	/// en: 'Lifetime access required'
	String get locked => 'Lifetime access required';

	/// en: 'Saved — available with lifetime access'
	String get savedLocked => 'Saved — available with lifetime access';

	/// en: 'Custom Theme'
	String get title => 'Custom Theme';

	/// en: 'Start from'
	String get startFrom => 'Start from';

	/// en: 'Copy all colors from another theme'
	String get startFromDescription => 'Copy all colors from another theme';

	/// en: 'Colors'
	String get colors => 'Colors';

	/// en: 'Preview'
	String get preview => 'Preview';

	late final Translations$themeEditor$slots$en slots = Translations$themeEditor$slots$en.internal(_root);

	/// en: 'Opacity'
	String get opacity => 'Opacity';

	/// en: '#RRGGBB or #AARRGGBB'
	String get hexHint => '#RRGGBB or #AARRGGBB';

	/// en: 'From other themes'
	String get fromOtherThemes => 'From other themes';

	/// en: '${theme} ${color}'
	String swatchLabel({required Object theme, required Object color}) => '${theme} ${color}';

	late final Translations$themeEditor$contrast$en contrast = Translations$themeEditor$contrast$en.internal(_root);

	/// en: '${pair}: ${ratio}:1, below the recommended ${minimum}:1'
	String lowContrast({required Object pair, required Object ratio, required Object minimum}) => '${pair}: ${ratio}:1, below the recommended ${minimum}:1';

	/// en: 'Discard changes?'
	String get discardTitle => 'Discard changes?';

	/// en: 'Your unsaved color changes will be lost.'
	String get discardMessage => 'Your unsaved color changes will be lost.';

	/// en: 'Discard'
	String get discard => 'Discard';

	/// en: 'Episode ${number}'
	String previewCardTitle({required Object number}) => 'Episode ${number}';

	/// en: '${minutes} min left'
	String previewCardSubtitle({required Object minutes}) => '${minutes} min left';

	/// en: 'Autoplay'
	String get previewSwitch => 'Autoplay';

	/// en: 'Secondary text reads like this'
	String get previewMutedText => 'Secondary text reads like this';

	/// en: 'Follow your device appearance and switch between light and dark automatically.'
	String get themeSystemDescription => 'Follow your device appearance and switch between light and dark automatically.';

	/// en: 'Use a bright background with dark text.'
	String get themeLightDescription => 'Use a bright background with dark text.';

	/// en: 'Use a dark background with light text.'
	String get themeDarkDescription => 'Use a dark background with light text.';

	/// en: 'Use near-black surfaces that reduce light on OLED screens.'
	String get themeOledDescription => 'Use near-black surfaces that reduce light on OLED screens.';

	/// en: 'Use warm red and amber accent colors.'
	String get themeEmberDescription => 'Use warm red and amber accent colors.';

	/// en: 'Use cool blue accent colors.'
	String get themeGlacierDescription => 'Use cool blue accent colors.';

	/// en: 'Use muted green and natural accent colors.'
	String get themeForestDescription => 'Use muted green and natural accent colors.';

	/// en: 'Use violet and plum accent colors.'
	String get themePlumDescription => 'Use violet and plum accent colors.';

	/// en: 'Use warm paper-like surfaces and ink-inspired colors.'
	String get themePaperDescription => 'Use warm paper-like surfaces and ink-inspired colors.';

	/// en: 'Use the color palette you created in the custom theme editor.'
	String get themeCustomDescription => 'Use the color palette you created in the custom theme editor.';

	/// en: 'Choose a palette color, adjust its hue, saturation, brightness, or opacity, and see the preview update before saving. You can also enter a hex color.'
	String get editorDescription => 'Choose a palette color, adjust its hue, saturation, brightness, or opacity, and see the preview update before saving. You can also enter a hex color.';
}

// Path: search
class Translations$search$en {
	Translations$search$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Search movies, shows, music...'
	String get hint => 'Search movies, shows, music...';

	/// en: 'Try a different search term'
	String get tryDifferentTerm => 'Try a different search term';

	/// en: 'Search your media'
	String get searchYourMedia => 'Search your media';

	/// en: 'Enter a title, actor, or keyword'
	String get enterTitleActorOrKeyword => 'Enter a title, actor, or keyword';

	/// en: 'People'
	String get people => 'People';
}

// Path: hotkeys
class Translations$hotkeys$en {
	Translations$hotkeys$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Set Shortcut for ${actionName}'
	String setShortcutFor({required Object actionName}) => 'Set Shortcut for ${actionName}';

	/// en: 'Clear shortcut'
	String get clearShortcut => 'Clear shortcut';

	/// en: 'No shortcut set'
	String get noShortcutSet => 'No shortcut set';

	/// en: 'Current shortcut:'
	String get currentShortcut => 'Current shortcut:';

	/// en: 'Select to record a shortcut'
	String get pressToRecord => 'Select to record a shortcut';

	/// en: 'Press the shortcut now'
	String get recordingShortcut => 'Press the shortcut now';

	late final Translations$hotkeys$actions$en actions = Translations$hotkeys$actions$en.internal(_root);
}

// Path: fileInfo
class Translations$fileInfo$en {
	Translations$fileInfo$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'File Info'
	String get title => 'File Info';

	/// en: 'Overview'
	String get overview => 'Overview';

	/// en: 'Video'
	String get video => 'Video';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'Subtitles'
	String get subtitles => 'Subtitles';

	/// en: 'Embedded Images'
	String get images => 'Embedded Images';

	/// en: 'Data Streams'
	String get dataStreams => 'Data Streams';

	/// en: 'Lyrics'
	String get lyrics => 'Lyrics';

	/// en: 'File'
	String get file => 'File';

	/// en: 'Attachments'
	String get attachments => 'Attachments';

	/// en: 'Delivery'
	String get delivery => 'Delivery';

	/// en: 'Version ${index} of ${count}'
	String versionCounter({required Object index, required Object count}) => 'Version ${index} of ${count}';

	/// en: 'File ${index} of ${count}'
	String fileCounter({required Object index, required Object count}) => 'File ${index} of ${count}';

	/// en: 'The server reported no streams for this file.'
	String get noStreams => 'The server reported no streams for this file.';

	/// en: 'Copy path'
	String get copyPath => 'Copy path';

	/// en: 'File path copied'
	String get pathCopied => 'File path copied';

	/// en: 'Codec'
	String get codec => 'Codec';

	/// en: 'Codec Tag'
	String get codecTag => 'Codec Tag';

	/// en: 'Resolution'
	String get resolution => 'Resolution';

	/// en: 'Coded Resolution'
	String get codedResolution => 'Coded Resolution';

	/// en: 'Bitrate'
	String get bitrate => 'Bitrate';

	/// en: 'Frame Rate'
	String get frameRate => 'Frame Rate';

	/// en: 'Rotation'
	String get rotation => 'Rotation';

	/// en: 'Comment'
	String get comment => 'Comment';

	/// en: 'Audio Description'
	String get audioDescription => 'Audio Description';

	/// en: 'Header Compression'
	String get headerCompression => 'Header Compression';

	/// en: 'Sidecar File'
	String get sidecarFile => 'Sidecar File';

	/// en: 'Transport Timestamp'
	String get transportTimestamp => 'Transport Timestamp';

	/// en: 'Display Offset'
	String get displayOffset => 'Display Offset';

	/// en: 'Preview Failure Code'
	String get previewFailureCode => 'Preview Failure Code';

	/// en: 'Preview Retries'
	String get previewRetries => 'Preview Retries';

	/// en: 'Aspect Ratio'
	String get aspectRatio => 'Aspect Ratio';

	/// en: 'Pixel Aspect Ratio'
	String get pixelAspectRatio => 'Pixel Aspect Ratio';

	/// en: 'Profile'
	String get profile => 'Profile';

	/// en: 'Level'
	String get level => 'Level';

	/// en: 'Bit Depth'
	String get bitDepth => 'Bit Depth';

	/// en: 'Pixel Format'
	String get pixelFormat => 'Pixel Format';

	/// en: 'Color Space'
	String get colorSpace => 'Color Space';

	/// en: 'Color Range'
	String get colorRange => 'Color Range';

	/// en: 'Color Primaries'
	String get colorPrimaries => 'Color Primaries';

	/// en: 'Color Transfer'
	String get colorTransfer => 'Color Transfer';

	/// en: 'Chroma Subsampling'
	String get chromaSubsampling => 'Chroma Subsampling';

	/// en: 'Chroma Location'
	String get chromaLocation => 'Chroma Location';

	/// en: 'Scan Type'
	String get scanType => 'Scan Type';

	/// en: 'Interlaced'
	String get interlaced => 'Interlaced';

	/// en: 'Anamorphic'
	String get anamorphic => 'Anamorphic';

	/// en: 'Reference Frames'
	String get referenceFrames => 'Reference Frames';

	/// en: 'Dynamic Range'
	String get dynamicRange => 'Dynamic Range';

	/// en: 'Dolby Vision'
	String get dolbyVision => 'Dolby Vision';

	/// en: 'Dolby Vision Level'
	String get dolbyVisionLevel => 'Dolby Vision Level';

	/// en: 'Dolby Vision Version'
	String get dolbyVisionVersion => 'Dolby Vision Version';

	/// en: 'Dolby Vision Layers'
	String get dolbyVisionLayers => 'Dolby Vision Layers';

	/// en: 'Base Layer Compatibility'
	String get baseLayerCompatibility => 'Base Layer Compatibility';

	/// en: 'AVC Bitstream'
	String get avcBitstream => 'AVC Bitstream';

	/// en: 'NAL Length Size'
	String get nalLengthSize => 'NAL Length Size';

	/// en: 'Custom Scaling Matrix'
	String get scalingMatrix => 'Custom Scaling Matrix';

	/// en: 'Stream Identifier'
	String get streamIdentifier => 'Stream Identifier';

	/// en: 'Stream Index'
	String get streamIndex => 'Stream Index';

	/// en: 'Stream ID'
	String get streamId => 'Stream ID';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'Language Code'
	String get languageCode => 'Language Code';

	/// en: 'Track Title'
	String get streamTitle => 'Track Title';

	/// en: 'Channels'
	String get channels => 'Channels';

	/// en: 'Sample Rate'
	String get sampleRate => 'Sample Rate';

	/// en: 'Spatial Audio'
	String get spatialAudio => 'Spatial Audio';

	/// en: 'Text Based'
	String get textBased => 'Text Based';

	/// en: 'Sidecar Format'
	String get subtitleFormat => 'Sidecar Format';

	/// en: 'Provider'
	String get provider => 'Provider';

	/// en: 'Match Score'
	String get matchScore => 'Match Score';

	/// en: 'Can Be Served Separately'
	String get externalDelivery => 'Can Be Served Separately';

	/// en: 'Sidecar Path'
	String get sidecarPath => 'Sidecar Path';

	/// en: 'Copied From'
	String get sourceStream => 'Copied From';

	/// en: 'Temporary'
	String get temporary => 'Temporary';

	/// en: 'Time Base'
	String get timeBase => 'Time Base';

	/// en: 'Overall Bitrate'
	String get overallBitrate => 'Overall Bitrate';

	/// en: 'Path'
	String get path => 'Path';

	/// en: 'File Name'
	String get fileName => 'File Name';

	/// en: 'Size'
	String get size => 'Size';

	/// en: 'Total Size'
	String get totalSize => 'Total Size';

	/// en: 'Container'
	String get container => 'Container';

	/// en: 'Duration'
	String get duration => 'Duration';

	/// en: 'Preview Thumbnails'
	String get previewThumbnails => 'Preview Thumbnails';

	/// en: 'Preview Index'
	String get previewIndex => 'Preview Index';

	/// en: 'Packet Length'
	String get packetLength => 'Packet Length';

	/// en: 'File Present'
	String get filePresent => 'File Present';

	/// en: 'Readable by Server'
	String get fileReadable => 'Readable by Server';

	/// en: 'Stream Path'
	String get streamPath => 'Stream Path';

	/// en: 'Optimized for Streaming'
	String get optimizedForStreaming => 'Optimized for Streaming';

	/// en: '64-bit Offsets'
	String get has64bitOffsets => '64-bit Offsets';

	/// en: 'Protocol'
	String get protocol => 'Protocol';

	/// en: 'Media Type'
	String get mediaType => 'Media Type';

	/// en: 'Source Kind'
	String get sourceKind => 'Source Kind';

	/// en: 'Optimized Version'
	String get optimizedVersion => 'Optimized Version';

	/// en: 'Optimization Target'
	String get optimizationTarget => 'Optimization Target';

	/// en: 'Deleted'
	String get deletedAt => 'Deleted';

	/// en: 'Remote Source'
	String get remoteSource => 'Remote Source';

	/// en: 'Infinite Stream'
	String get infiniteStream => 'Infinite Stream';

	/// en: 'Direct Play'
	String get directPlay => 'Direct Play';

	/// en: 'Direct Stream'
	String get directStream => 'Direct Stream';

	/// en: 'Transcoding'
	String get transcoding => 'Transcoding';

	/// en: 'ETag'
	String get etag => 'ETag';

	/// en: 'Version ID'
	String get versionId => 'Version ID';

	/// en: 'File ID'
	String get fileId => 'File ID';

	/// en: 'Default Audio Track'
	String get defaultAudioTrack => 'Default Audio Track';

	/// en: 'Default Subtitle Track'
	String get defaultSubtitleTrack => 'Default Subtitle Track';

	/// en: 'Off'
	String get subtitlesOff => 'Off';

	/// en: 'Default'
	String get flagDefault => 'Default';

	/// en: 'Forced'
	String get flagForced => 'Forced';

	/// en: 'Selected'
	String get flagSelected => 'Selected';

	/// en: 'External'
	String get flagExternal => 'External';

	/// en: 'Hearing impaired'
	String get flagHearingImpaired => 'Hearing impaired';

	/// en: 'Dub'
	String get flagDub => 'Dub';

	/// en: 'Original'
	String get flagOriginal => 'Original';

	/// en: 'Mono'
	String get channelsMono => 'Mono';

	/// en: 'Profile ${profile}'
	String dolbyVisionProfile({required Object profile}) => 'Profile ${profile}';
}

// Path: mediaMenu
class Translations$mediaMenu$en {
	Translations$mediaMenu$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Mark as Watched'
	String get markAsWatched => 'Mark as Watched';

	/// en: 'Mark as Unwatched'
	String get markAsUnwatched => 'Mark as Unwatched';

	/// en: 'Remove from Continue Watching'
	String get removeFromContinueWatching => 'Remove from Continue Watching';

	/// en: 'View details'
	String get viewDetails => 'View details';

	/// en: 'Go to series'
	String get goToSeries => 'Go to series';

	/// en: 'Shuffle Play'
	String get shufflePlay => 'Shuffle Play';

	/// en: 'Shuffle not available offline'
	String get shuffleNotAvailableOffline => 'Shuffle not available offline';

	/// en: 'File Info'
	String get fileInfo => 'File Info';

	/// en: 'Delete episode from server'
	String get deleteEpisodeFromServer => 'Delete episode from server';

	/// en: 'Delete season from server'
	String get deleteSeasonFromServer => 'Delete season from server';

	/// en: 'Delete show from server'
	String get deleteShowFromServer => 'Delete show from server';

	/// en: 'Delete movie from server'
	String get deleteMovieFromServer => 'Delete movie from server';

	/// en: 'Delete this episode?'
	String get deleteEpisodeTitle => 'Delete this episode?';

	/// en: 'Delete this season?'
	String get deleteSeasonTitle => 'Delete this season?';

	/// en: 'Delete this show?'
	String get deleteShowTitle => 'Delete this show?';

	/// en: 'Delete this movie?'
	String get deleteMovieTitle => 'Delete this movie?';

	/// en: 'Delete episode'
	String get deleteEpisodeConfirm => 'Delete episode';

	/// en: 'Delete season'
	String get deleteSeasonConfirm => 'Delete season';

	/// en: 'Delete show'
	String get deleteShowConfirm => 'Delete show';

	/// en: 'Delete movie'
	String get deleteMovieConfirm => 'Delete movie';

	/// en: 'Delete anyway'
	String get deleteAnyway => 'Delete anyway';

	/// en: 'Permanently delete ${title} from your server?'
	String confirmDeleteTarget({required Object title}) => 'Permanently delete ${title} from your server?';

	/// en: 'This includes all episodes and their files.'
	String get deleteMultipleWarning => 'This includes all episodes and their files.';

	/// en: '(one) {This deletes the ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} episode it contains and its file.} (other) {This deletes all ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} episodes in it, and their files.}'
	String deleteEpisodeCountWarning({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'This deletes the ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} episode it contains and its file.',
		other: 'This deletes all ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} episodes in it, and their files.',
	);

	/// en: '(one) {This item is stored as ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} file, which will be deleted.} (other) {This item is stored across ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} files, and all of them will be deleted.}'
	String deleteMultiPartWarning({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'This item is stored as ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} file, which will be deleted.',
		other: 'This item is stored across ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} files, and all of them will be deleted.',
	);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} other episode is stored in the same file and will be deleted too:} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} other episodes are stored in the same file and will be deleted too:}'
	String deleteSharedFileHeading({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} other episode is stored in the same file and will be deleted too:',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} other episodes are stored in the same file and will be deleted too:',
	);

	/// en: 'Pleazyng could not check which files this will remove, so it may delete more than the item named above. Cancel and try again, or delete anyway.'
	String get deleteScopeUnverifiedProbeFailed => 'Pleazyng could not check which files this will remove, so it may delete more than the item named above. Cancel and try again, or delete anyway.';

	/// en: 'Your server did not provide file details for this item, so Pleazyng cannot check which files this will remove. It may delete more than the item named above.'
	String get deleteScopeUnverifiedNoFileInfo => 'Your server did not provide file details for this item, so Pleazyng cannot check which files this will remove. It may delete more than the item named above.';

	/// en: 'Media item deleted successfully'
	String get mediaDeletedSuccessfully => 'Media item deleted successfully';

	/// en: 'Media deletion is turned off on this server. Turn on "Allow media deletion" in the server's Library settings.'
	String get mediaDeletionDisabledOnServer => 'Media deletion is turned off on this server. Turn on "Allow media deletion" in the server\'s Library settings.';

	/// en: 'Failed to delete media item'
	String get mediaFailedToDelete => 'Failed to delete media item';

	/// en: 'Rate'
	String get rate => 'Rate';

	/// en: 'Play from Beginning'
	String get playFromBeginning => 'Play from Beginning';

	/// en: 'Play Version...'
	String get playVersion => 'Play Version...';
}

// Path: rateSheet
class Translations$rateSheet$en {
	Translations$rateSheet$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Rate'
	String get title => 'Rate';

	/// en: 'Server'
	String get server => 'Server';

	/// en: 'Favorite'
	String get favorite => 'Favorite';

	/// en: 'Favorited'
	String get favorited => 'Favorited';

	/// en: 'Saved'
	String get saved => 'Saved';

	/// en: 'No match found'
	String get notAvailable => 'No match found';

	/// en: 'Connect a service in Settings to rate there.'
	String get noConnectedServices => 'Connect a service in Settings to rate there.';
}

// Path: accessibility
class Translations$accessibility$en {
	Translations$accessibility$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '${title}, movie'
	String mediaCardMovie({required Object title}) => '${title}, movie';

	/// en: '${title}, TV show'
	String mediaCardShow({required Object title}) => '${title}, TV show';

	/// en: '${title}, ${episodeInfo}'
	String mediaCardEpisode({required Object title, required Object episodeInfo}) => '${title}, ${episodeInfo}';

	/// en: '${title}, ${seasonInfo}'
	String mediaCardSeason({required Object title, required Object seasonInfo}) => '${title}, ${seasonInfo}';

	/// en: 'watched'
	String get mediaCardWatched => 'watched';

	/// en: '${percent} percent watched'
	String mediaCardPartiallyWatched({required Object percent}) => '${percent} percent watched';

	/// en: 'unwatched'
	String get mediaCardUnwatched => 'unwatched';

	/// en: 'Tap to play'
	String get tapToPlay => 'Tap to play';

	/// en: 'Decrease'
	String get decrease => 'Decrease';

	/// en: 'Increase'
	String get increase => 'Increase';

	/// en: 'Decrease ${label}'
	String decreaseValue({required Object label}) => 'Decrease ${label}';

	/// en: 'Increase ${label}'
	String increaseValue({required Object label}) => 'Increase ${label}';

	/// en: 'Hue'
	String get hue => 'Hue';

	/// en: 'Saturation'
	String get saturation => 'Saturation';

	/// en: 'Brightness'
	String get brightness => 'Brightness';

	/// en: 'Hex color'
	String get hexColor => 'Hex color';

	/// en: 'Expand text'
	String get expandText => 'Expand text';

	/// en: 'Collapse text'
	String get collapseText => 'Collapse text';

	/// en: 'Alphabet navigation'
	String get alphabetNavigation => 'Alphabet navigation';

	/// en: 'Swipe up or down to move by letter'
	String get alphabetScrollHint => 'Swipe up or down to move by letter';

	/// en: 'Row ${row} of ${rowCount}, column ${column} of ${columnCount}'
	String rowColumnPosition({required Object row, required Object rowCount, required Object column, required Object columnCount}) => 'Row ${row} of ${rowCount}, column ${column} of ${columnCount}';

	/// en: 'Row ${row} of ${rowCount}'
	String rowPosition({required Object row, required Object rowCount}) => 'Row ${row} of ${rowCount}';

	/// en: 'Play auto-scroll'
	String get autoScrollPlay => 'Play auto-scroll';

	/// en: 'Pause auto-scroll'
	String get autoScrollPause => 'Pause auto-scroll';

	/// en: 'H'
	String get hueShort => 'H';

	/// en: 'S'
	String get saturationShort => 'S';

	/// en: 'V'
	String get valueShort => 'V';

	/// en: 'Red'
	String get red => 'Red';

	/// en: 'Green'
	String get green => 'Green';

	/// en: 'Blue'
	String get blue => 'Blue';

	/// en: 'R'
	String get redShort => 'R';

	/// en: 'G'
	String get greenShort => 'G';

	/// en: 'B'
	String get blueShort => 'B';

	/// en: 'HSV'
	String get colorModeHsv => 'HSV';

	/// en: 'RGB'
	String get colorModeRgb => 'RGB';

	/// en: 'Accessibility'
	String get title => 'Accessibility';

	/// en: 'Text, contrast, motion and controls'
	String get summary => 'Text, contrast, motion and controls';

	/// en: 'Your device’s accessibility settings always apply. These options add adjustments throughout Pleazyng.'
	String get systemHint => 'Your device’s accessibility settings always apply. These options add adjustments throughout Pleazyng.';

	/// en: 'Reading and visibility'
	String get readability => 'Reading and visibility';

	/// en: 'Additional text size'
	String get textSize => 'Additional text size';

	/// en: 'Find your next story. Read, listen and watch at your own pace.'
	String get preview => 'Find your next story. Read, listen and watch at your own pace.';

	/// en: 'Bold interface text'
	String get boldText => 'Bold interface text';

	/// en: 'High contrast'
	String get highContrast => 'High contrast';

	/// en: 'Stronger text, outlines and focus indicators on light or dark surfaces.'
	String get highContrastHint => 'Stronger text, outlines and focus indicators on light or dark surfaces.';

	/// en: 'Motion and interaction'
	String get interaction => 'Motion and interaction';

	/// en: 'Reduce motion'
	String get reduceMotion => 'Reduce motion';

	/// en: 'Keep focus, page transitions and decorative effects still.'
	String get reduceMotionHint => 'Keep focus, page transitions and decorative effects still.';

	/// en: 'Larger touch targets'
	String get largeTargets => 'Larger touch targets';

	/// en: 'Give shared controls more room for touch and assistive navigation.'
	String get largeTargetsHint => 'Give shared controls more room for touch and assistive navigation.';

	/// en: 'Use Tab and Shift+Tab to move between controls, Enter or Space to activate, and Escape or Back to close. Reader zoom and reading preferences are available while a book is open.'
	String get navigationHint => 'Use Tab and Shift+Tab to move between controls, Enter or Space to activate, and Escape or Back to close. Reader zoom and reading preferences are available while a book is open.';

	/// en: 'Scale interface text in Pleazyng in addition to your device’s system text-size setting.'
	String get textSizeDescription => 'Scale interface text in Pleazyng in addition to your device’s system text-size setting.';

	/// en: 'Use a heavier weight for interface labels and messages to make them easier to distinguish.'
	String get boldTextHint => 'Use a heavier weight for interface labels and messages to make them easier to distinguish.';
}

// Path: tooltips
class Translations$tooltips$en {
	Translations$tooltips$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Shuffle play'
	String get shufflePlay => 'Shuffle play';

	/// en: 'Play trailer'
	String get playTrailer => 'Play trailer';

	/// en: 'Mark as watched'
	String get markAsWatched => 'Mark as watched';

	/// en: 'Mark as unwatched'
	String get markAsUnwatched => 'Mark as unwatched';
}

// Path: audioTracks
class Translations$audioTracks$en {
	Translations$audioTracks$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Audio Track ${n}'
	String track({required Object n}) => 'Audio Track ${n}';
}

// Path: videoControls
class Translations$videoControls$en {
	Translations$videoControls$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Audio'
	String get audioLabel => 'Audio';

	/// en: 'Subtitles'
	String get subtitlesLabel => 'Subtitles';

	/// en: '+${amount}${unit}'
	String addTime({required Object amount, required Object unit}) => '+${amount}${unit}';

	/// en: 'Letterbox'
	String get letterbox => 'Letterbox';

	/// en: 'Fill screen'
	String get fillScreen => 'Fill screen';

	/// en: 'Lock rotation'
	String get lockRotation => 'Lock rotation';

	/// en: 'Unlock rotation'
	String get unlockRotation => 'Unlock rotation';

	/// en: 'Timer Active'
	String get timerActive => 'Timer Active';

	/// en: 'Playback will pause in ${duration}'
	String playbackWillPauseIn({required Object duration}) => 'Playback will pause in ${duration}';

	/// en: 'End of current video'
	String get sleepTimerEndOfVideo => 'End of current video';

	/// en: 'Stop at'
	String get sleepTimerStopAtHeader => 'Stop at';

	/// en: 'Timer'
	String get sleepTimerDurationHeader => 'Timer';

	/// en: 'Playback will pause at the end of this video'
	String get playbackWillPauseAtEnd => 'Playback will pause at the end of this video';

	/// en: 'Still watching?'
	String get stillWatching => 'Still watching?';

	/// en: 'Pausing in ${seconds}s'
	String pausingIn({required Object seconds}) => 'Pausing in ${seconds}s';

	/// en: 'Continue'
	String get continueWatching => 'Continue';

	/// en: 'Auto-Play Next'
	String get autoPlayNext => 'Auto-Play Next';

	/// en: 'Play Next'
	String get playNext => 'Play Next';

	/// en: 'Play'
	String get playButton => 'Play';

	/// en: 'Pause'
	String get pauseButton => 'Pause';

	/// en: 'Paused'
	String get playbackPaused => 'Paused';

	/// en: 'Playing'
	String get playbackResumed => 'Playing';

	/// en: 'Loading video'
	String get loadingVideo => 'Loading video';

	/// en: 'Show playback controls'
	String get showPlaybackControls => 'Show playback controls';

	/// en: 'Hide playback controls'
	String get hidePlaybackControls => 'Hide playback controls';

	/// en: 'Seek backward ${seconds} seconds'
	String seekBackwardButton({required Object seconds}) => 'Seek backward ${seconds} seconds';

	/// en: 'Seek forward ${seconds} seconds'
	String seekForwardButton({required Object seconds}) => 'Seek forward ${seconds} seconds';

	/// en: 'Previous episode'
	String get previousButton => 'Previous episode';

	/// en: 'Next episode'
	String get nextButton => 'Next episode';

	/// en: 'Previous chapter'
	String get previousChapterButton => 'Previous chapter';

	/// en: 'Next chapter'
	String get nextChapterButton => 'Next chapter';

	/// en: 'Mute'
	String get muteButton => 'Mute';

	/// en: 'Unmute'
	String get unmuteButton => 'Unmute';

	/// en: 'Playback Settings'
	String get settingsButton => 'Playback Settings';

	/// en: 'Audio & Subtitles'
	String get tracksButton => 'Audio & Subtitles';

	/// en: 'Chapters'
	String get chaptersButton => 'Chapters';

	/// en: 'Loop a section during this playback. Set A, then set B later in the timeline.'
	String get segmentLoopHelp => 'Loop a section during this playback. Set A, then set B later in the timeline.';

	/// en: 'Set loop start (A)'
	String get setLoopStart => 'Set loop start (A)';

	/// en: 'Set loop end (B)'
	String get setLoopEnd => 'Set loop end (B)';

	/// en: 'Clear segment loop'
	String get clearSegmentLoop => 'Clear segment loop';

	/// en: 'Set loop start (A) before the end (B).'
	String get setLoopStartFirst => 'Set loop start (A) before the end (B).';

	/// en: 'The loop end must be later than the start.'
	String get loopEndAfterStart => 'The loop end must be later than the start.';

	/// en: 'Segment looping isn't available for this playback.'
	String get segmentLoopUnavailable => 'Segment looping isn\'t available for this playback.';

	/// en: 'Not set'
	String get loopPointNotSet => 'Not set';

	/// en: 'Bookmarks are saved on this device. Select one to go to that time.'
	String get bookmarksHelp => 'Bookmarks are saved on this device. Select one to go to that time.';

	/// en: 'Bookmarks'
	String get bookmarksButton => 'Bookmarks';

	/// en: 'Chapters and bookmarks'
	String get chaptersAndBookmarks => 'Chapters and bookmarks';

	/// en: 'Segment loop'
	String get segmentLoop => 'Segment loop';

	/// en: 'Add bookmark'
	String get addBookmark => 'Add bookmark';

	/// en: 'Bookmark name'
	String get bookmarkName => 'Bookmark name';

	/// en: 'For example, Opening scene'
	String get bookmarkNameHint => 'For example, Opening scene';

	/// en: 'Bookmark ${n}'
	String bookmarkDefaultName({required Object n}) => 'Bookmark ${n}';

	/// en: 'Enter a name for this bookmark.'
	String get bookmarkNameRequired => 'Enter a name for this bookmark.';

	/// en: 'Delete bookmark'
	String get deleteBookmark => 'Delete bookmark';

	/// en: 'This item already has 100 bookmarks.'
	String get bookmarkLimitReached => 'This item already has 100 bookmarks.';

	/// en: 'Couldn't save or remove this bookmark.'
	String get bookmarkUnavailable => 'Couldn\'t save or remove this bookmark.';

	/// en: 'Bookmark saved.'
	String get bookmarkSaved => 'Bookmark saved.';

	/// en: 'Bookmark deleted.'
	String get bookmarkDeleted => 'Bookmark deleted.';

	/// en: 'Loop point ${point} set at ${time}.'
	String loopPointSet({required Object point, required Object time}) => 'Loop point ${point} set at ${time}.';

	/// en: 'No chapters or bookmarks available.'
	String get noChaptersOrBookmarks => 'No chapters or bookmarks available.';

	/// en: 'Version & Quality'
	String get versionQualityButton => 'Version & Quality';

	/// en: 'Version'
	String get versionColumnHeader => 'Version';

	/// en: 'Quality'
	String get qualityColumnHeader => 'Quality';

	/// en: 'Original'
	String get qualityOriginal => 'Original';

	/// en: '${resolution}p ${bitrate} Mbps'
	String qualityPresetLabel({required Object resolution, required Object bitrate}) => '${resolution}p ${bitrate} Mbps';

	/// en: 'Transcoding unavailable — playing original quality'
	String get transcodeUnavailableFallback => 'Transcoding unavailable — playing original quality';

	/// en: 'Selected subtitles could not be loaded — continuing without subtitles'
	String get subtitleUnavailableFallback => 'Selected subtitles could not be loaded — continuing without subtitles';

	/// en: 'Picture-in-Picture mode'
	String get pipButton => 'Picture-in-Picture mode';

	/// en: 'Aspect ratio'
	String get aspectRatioButton => 'Aspect ratio';

	/// en: 'Ambient lighting'
	String get ambientLighting => 'Ambient lighting';

	/// en: 'Enter fullscreen'
	String get fullscreenButton => 'Enter fullscreen';

	/// en: 'Exit fullscreen'
	String get exitFullscreenButton => 'Exit fullscreen';

	/// en: 'Always on top'
	String get alwaysOnTopButton => 'Always on top';

	/// en: 'Rotation lock'
	String get rotationLockButton => 'Rotation lock';

	/// en: 'Lock screen'
	String get lockScreen => 'Lock screen';

	/// en: 'Screen lock'
	String get screenLockButton => 'Screen lock';

	/// en: 'Video timeline'
	String get timelineSlider => 'Video timeline';

	/// en: 'Volume level'
	String get volumeSlider => 'Volume level';

	/// en: 'Ends at ${time}'
	String endsAt({required Object time}) => 'Ends at ${time}';

	/// en: 'Playing in Picture-in-Picture'
	String get pipActive => 'Playing in Picture-in-Picture';

	/// en: 'Picture-in-picture failed to start'
	String get pipFailed => 'Picture-in-picture failed to start';

	/// en: 'Screenshot saved'
	String get screenshotSaved => 'Screenshot saved';

	/// en: 'Couldn't take a screenshot'
	String get screenshotFailed => 'Couldn\'t take a screenshot';

	/// en: 'Zoom ${percent}%'
	String zoomPercent({required Object percent}) => 'Zoom ${percent}%';

	/// en: 'Volume ${percent}%'
	String volumePercent({required Object percent}) => 'Volume ${percent}%';

	late final Translations$videoControls$pipErrors$en pipErrors = Translations$videoControls$pipErrors$en.internal(_root);

	/// en: 'Chapters'
	String get chapters => 'Chapters';

	/// en: 'No chapters available'
	String get noChaptersAvailable => 'No chapters available';

	/// en: 'Queue'
	String get queue => 'Queue';

	/// en: 'No items in queue'
	String get noQueueItems => 'No items in queue';

	/// en: 'No audio devices available'
	String get noAudioDevicesAvailable => 'No audio devices available';

	/// en: 'Search Subtitles'
	String get searchSubtitles => 'Search Subtitles';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'No subtitles found'
	String get noSubtitlesFound => 'No subtitles found';

	/// en: 'Subtitle downloaded'
	String get subtitleDownloaded => 'Subtitle downloaded';

	/// en: 'Subtitle downloaded, but it could not be selected'
	String get subtitleDownloadedNotApplied => 'Subtitle downloaded, but it could not be selected';

	/// en: 'Subtitle did not appear in time; the download may have failed'
	String get subtitleDownloadTimedOut => 'Subtitle did not appear in time; the download may have failed';

	/// en: 'Failed to download subtitle'
	String get subtitleDownloadFailed => 'Failed to download subtitle';

	/// en: 'Search languages...'
	String get searchLanguages => 'Search languages...';

	/// en: 'Skip Intro'
	String get skipIntro => 'Skip Intro';

	/// en: 'Skip Credits'
	String get skipCredits => 'Skip Credits';

	/// en: 'Next Episode'
	String get nextEpisode => 'Next Episode';

	/// en: 'Track ${n}'
	String subtitleTrack({required Object n}) => 'Track ${n}';

	/// en: 'Subtitle ${name}'
	String subtitleFile({required Object name}) => 'Subtitle ${name}';

	/// en: '${label} (Forced)'
	String forcedTrack({required Object label}) => '${label} (Forced)';

	/// en: 'Subtitles: Off'
	String get osdSubtitlesOff => 'Subtitles: Off';

	/// en: 'Subtitles: ${track}'
	String osdSubtitles({required Object track}) => 'Subtitles: ${track}';

	/// en: 'Audio: ${track}'
	String osdAudio({required Object track}) => 'Audio: ${track}';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} frame} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} frames}'
	String frameCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} frame',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} frames',
	);

	/// en: 'Choose tracks before playback'
	String get trackSelectionTitle => 'Choose tracks before playback';

	/// en: 'Automatic selection'
	String get trackSelectionAuto => 'Automatic selection';

	/// en: 'Open mini player'
	String get openMiniPlayer => 'Open mini player';

	/// en: 'Return to full player'
	String get returnToFullPlayer => 'Return to full player';

	/// en: 'Load subtitle file…'
	String get loadSubtitleFile => 'Load subtitle file…';

	/// en: 'Failed to load subtitle file'
	String get subtitleLoadFailed => 'Failed to load subtitle file';

	/// en: 'Skip Ads'
	String get skipAds => 'Skip Ads';

	/// en: 'Tap to unlock'
	String get tapToUnlock => 'Tap to unlock';

	/// en: 'Tap again to unlock'
	String get tapAgainToUnlock => 'Tap again to unlock';

	/// en: 'Secondary subtitle'
	String get secondarySubtitle => 'Secondary subtitle';
}

// Path: messages
class Translations$messages$en {
	Translations$messages$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Marked as watched'
	String get markedAsWatched => 'Marked as watched';

	/// en: 'Marked as unwatched'
	String get markedAsUnwatched => 'Marked as unwatched';

	/// en: 'Marked as watched (will sync when online)'
	String get markedAsWatchedOffline => 'Marked as watched (will sync when online)';

	/// en: 'Marked as unwatched (will sync when online)'
	String get markedAsUnwatchedOffline => 'Marked as unwatched (will sync when online)';

	/// en: 'Auto-removed: ${title}'
	String autoRemovedWatchedDownload({required Object title}) => 'Auto-removed: ${title}';

	/// en: '(one) {Auto-removed ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} watched download} (other) {Auto-removed ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} watched downloads}'
	String autoRemovedWatchedDownloads({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Auto-removed ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} watched download',
		other: 'Auto-removed ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} watched downloads',
	);

	/// en: 'Removed from Continue Watching'
	String get removedFromContinueWatching => 'Removed from Continue Watching';

	/// en: 'Error: ${error}'
	String errorLoading({required Object error}) => 'Error: ${error}';

	/// en: 'Some media servers could not be searched. Showing available results.'
	String get searchPartialResults => 'Some media servers could not be searched. Showing available results.';

	/// en: 'The stream was interrupted. Press play or seek to retry.'
	String get streamInterrupted => 'The stream was interrupted. Press play or seek to retry.';

	/// en: 'The live stream was interrupted. Press play to retry.'
	String get liveStreamInterrupted => 'The live stream was interrupted. Press play to retry.';

	/// en: 'File information not available'
	String get fileInfoNotAvailable => 'File information not available';

	/// en: 'Sign in to the media server again to play this item.'
	String get playbackAuthenticationRequired => 'Sign in to the media server again to play this item.';

	/// en: 'The media server is unavailable. Try again later.'
	String get playbackServerUnavailable => 'The media server is unavailable. Try again later.';

	/// en: 'The server returned invalid playback information.'
	String get playbackDataInvalid => 'The server returned invalid playback information.';

	/// en: 'Playback was canceled.'
	String get playbackCancelled => 'Playback was canceled.';

	/// en: 'Playback could not be started.'
	String get playbackFailed => 'Playback could not be started.';

	/// en: 'Playback could not be started: ${error}'
	String playbackFailedDetail({required Object error}) => 'Playback could not be started: ${error}';

	/// en: 'The audio output stopped responding. Check the TV or receiver's audio connection; if other apps have no sound either, restart the device.'
	String get audioOutputFailed => 'The audio output stopped responding. Check the TV or receiver\'s audio connection; if other apps have no sound either, restart the device.';

	/// en: 'This content is no longer available.'
	String get mediaUnavailable => 'This content is no longer available.';

	/// en: 'Error loading file info: ${error}'
	String errorLoadingFileInfo({required Object error}) => 'Error loading file info: ${error}';

	/// en: 'Error loading series'
	String get errorLoadingSeries => 'Error loading series';

	/// en: 'No description available'
	String get noDescriptionAvailable => 'No description available';

	/// en: 'No profiles available'
	String get noProfilesAvailable => 'No profiles available';

	/// en: 'Contact your server administrator to add profiles'
	String get contactAdminForProfiles => 'Contact your server administrator to add profiles';

	/// en: 'Unable to determine library section for this item'
	String get unableToDetermineLibrarySection => 'Unable to determine library section for this item';

	/// en: 'Logs cleared'
	String get logsCleared => 'Logs cleared';

	/// en: 'Logs copied to clipboard'
	String get logsCopied => 'Logs copied to clipboard';

	/// en: 'No logs available'
	String get noLogsAvailable => 'No logs available';

	/// en: 'Scanning "${title}"...'
	String libraryScanning({required Object title}) => 'Scanning "${title}"...';

	/// en: 'Library scan started for "${title}"'
	String libraryScanStarted({required Object title}) => 'Library scan started for "${title}"';

	/// en: 'Failed to scan library: ${error}'
	String libraryScanFailed({required Object error}) => 'Failed to scan library: ${error}';

	/// en: 'Refreshing metadata for "${title}"...'
	String metadataRefreshing({required Object title}) => 'Refreshing metadata for "${title}"...';

	/// en: 'Metadata refresh started for "${title}"'
	String metadataRefreshStarted({required Object title}) => 'Metadata refresh started for "${title}"';

	/// en: 'Failed to refresh metadata: ${error}'
	String metadataRefreshFailed({required Object error}) => 'Failed to refresh metadata: ${error}';

	/// en: 'Log out of all profiles on this device?'
	String get logoutConfirm => 'Log out of all profiles on this device?';

	/// en: 'No seasons found'
	String get noSeasonsFound => 'No seasons found';

	/// en: 'Couldn't load seasons'
	String get seasonsLoadFailed => 'Couldn\'t load seasons';

	/// en: 'No episodes found in first season'
	String get noEpisodesFound => 'No episodes found in first season';

	/// en: 'No episodes found'
	String get noEpisodesFoundGeneral => 'No episodes found';

	/// en: 'Couldn't load episodes'
	String get episodesLoadFailed => 'Couldn\'t load episodes';

	/// en: 'No results found'
	String get noResultsFound => 'No results found';

	/// en: 'Sleep timer set for ${label}'
	String sleepTimerSet({required Object label}) => 'Sleep timer set for ${label}';

	/// en: 'No items available'
	String get noItemsAvailable => 'No items available';

	/// en: 'Failed to create a play queue — no items'
	String get failedToCreatePlayQueueNoItems => 'Failed to create a play queue — no items';

	/// en: 'Failed to ${action}: ${error}'
	String failedPlayback({required Object action, required Object error}) => 'Failed to ${action}: ${error}';

	/// en: 'Switching to compatible player...'
	String get switchingToCompatiblePlayer => 'Switching to compatible player...';

	/// en: 'Playback failed'
	String get serverLimitTitle => 'Playback failed';

	/// en: 'Server error (HTTP 500).'
	String get serverLimitBody => 'Server error (HTTP 500).';

	/// en: 'Try transcoding'
	String get serverLimitTranscode => 'Try transcoding';

	/// en: 'File unavailable'
	String get mediaUnreadableTitle => 'File unavailable';

	/// en: 'The server found this item but could not read its file (HTTP 404). The file was probably moved, deleted, or its storage is offline. Ask the server owner to check the file and rescan the library.'
	String get mediaUnreadableBody => 'The server found this item but could not read its file (HTTP 404). The file was probably moved, deleted, or its storage is offline. Ask the server owner to check the file and rescan the library.';

	/// en: 'Stream unavailable'
	String get serverBusyTitle => 'Stream unavailable';

	/// en: 'The server kept refusing to stream this file (HTTP 503). It may be restarting, busy, or the file's storage may be offline. Try again in a moment — if it keeps happening, ask the server owner to check the server and the file's storage.'
	String get serverBusyBody => 'The server kept refusing to stream this file (HTTP 503). It may be restarting, busy, or the file\'s storage may be offline. Try again in a moment — if it keeps happening, ask the server owner to check the server and the file\'s storage.';

	/// en: 'Playback not allowed'
	String get playbackNotAllowedTitle => 'Playback not allowed';

	/// en: 'The server refused to stream this item (HTTP 403). Your account may not have permission to play it, or the server may only allow playback on its local network.'
	String get playbackNotAllowedBody => 'The server refused to stream this item (HTTP 403). Your account may not have permission to play it, or the server may only allow playback on its local network.';

	/// en: 'Logs uploaded'
	String get logsUploaded => 'Logs uploaded';

	/// en: 'Failed to upload logs'
	String get logsUploadFailed => 'Failed to upload logs';

	/// en: 'Log ID'
	String get logId => 'Log ID';

	/// en: 'Subtitles are burned into this stream. Change them from the subtitle menu.'
	String get burnedSubtitlesUseMenu => 'Subtitles are burned into this stream. Change them from the subtitle menu.';

	/// en: 'No video URL available'
	String get noVideoUrl => 'No video URL available';

	/// en: 'The server returned no playable media sources'
	String get playbackNoMediaSources => 'The server returned no playable media sources';

	/// en: 'Playback was started before its data was ready'
	String get playbackDataNotPrepared => 'Playback was started before its data was ready';

	/// en: 'Stream selection is not available for this source'
	String get streamSelectionUnavailable => 'Stream selection is not available for this source';

	/// en: 'Could not apply the selected streams'
	String get streamSelectionFailed => 'Could not apply the selected streams';

	/// en: 'This track choice applies to the current playback only.'
	String get trackSelectionNotRemembered => 'This track choice applies to the current playback only.';

	/// en: 'No server is available for the active profile'
	String get serverUnavailableForProfile => 'No server is available for the active profile';
}

// Path: subtitlingStyling
class Translations$subtitlingStyling$en {
	Translations$subtitlingStyling$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'The quick brown fox jumps over the lazy dog'
	String get previewSample => 'The quick brown fox jumps over the lazy dog';

	/// en: 'Text'
	String get text => 'Text';

	/// en: 'Border'
	String get border => 'Border';

	/// en: 'Background'
	String get background => 'Background';

	/// en: 'Font Size'
	String get fontSize => 'Font Size';

	/// en: 'Text Color'
	String get textColor => 'Text Color';

	/// en: 'Border Size'
	String get borderSize => 'Border Size';

	/// en: 'Border Color'
	String get borderColor => 'Border Color';

	/// en: 'Background Opacity'
	String get backgroundOpacity => 'Background Opacity';

	/// en: 'Background Color'
	String get backgroundColor => 'Background Color';

	/// en: 'Position'
	String get position => 'Position';

	/// en: 'ASS Override'
	String get assOverride => 'ASS Override';

	/// en: 'Scale'
	String get overrideScale => 'Scale';

	/// en: 'Force'
	String get overrideForce => 'Force';

	/// en: 'Remove styling'
	String get overrideStrip => 'Remove styling';

	/// en: 'Top'
	String get positionTop => 'Top';

	/// en: 'Bottom'
	String get positionBottom => 'Bottom';

	/// en: 'Use margins'
	String get useMargins => 'Use margins';

	/// en: 'Allow text subtitles in the space outside the video. Styled subtitles may keep their original placement.'
	String get useMarginsDescription => 'Allow text subtitles in the space outside the video. Styled subtitles may keep their original placement.';

	/// en: 'Anchor to Screen'
	String get anchorToScreen => 'Anchor to Screen';

	/// en: 'Show text subtitles in the black bars below widescreen video'
	String get anchorToScreenDescription => 'Show text subtitles in the black bars below widescreen video';

	/// en: 'Bold'
	String get bold => 'Bold';

	/// en: 'Italic'
	String get italic => 'Italic';

	/// en: 'Render Resolution'
	String get renderResolution => 'Render Resolution';

	/// en: 'Screen resolution'
	String get renderResolutionScreen => 'Screen resolution';

	/// en: 'Video resolution'
	String get renderResolutionVideo => 'Video resolution';

	/// en: 'Set the subtitle text size on this device.'
	String get fontSizeDescription => 'Set the subtitle text size on this device.';

	/// en: 'Choose the color used for subtitle text.'
	String get textColorDescription => 'Choose the color used for subtitle text.';

	/// en: 'Set the thickness of the outline around subtitle text.'
	String get borderSizeDescription => 'Set the thickness of the outline around subtitle text.';

	/// en: 'Choose the color used for the subtitle outline.'
	String get borderColorDescription => 'Choose the color used for the subtitle outline.';

	/// en: 'Choose the color behind subtitle text.'
	String get backgroundColorDescription => 'Choose the color behind subtitle text.';

	/// en: 'Set how transparent the subtitle background is: 0% is clear and 100% is solid.'
	String get backgroundOpacityDescription => 'Set how transparent the subtitle background is: 0% is clear and 100% is solid.';

	/// en: 'Move subtitles vertically. 0% is the top of the video and 100% is the bottom.'
	String get positionDescription => 'Move subtitles vertically. 0% is the top of the video and 100% is the bottom.';

	/// en: 'Choose whether the player follows, adjusts, replaces, or removes styling embedded in ASS subtitles.'
	String get assOverrideDescription => 'Choose whether the player follows, adjusts, replaces, or removes styling embedded in ASS subtitles.';

	late final Translations$subtitlingStyling$assOverrideOptions$en assOverrideOptions = Translations$subtitlingStyling$assOverrideOptions$en.internal(_root);

	/// en: 'Choose the resolution used to rasterize image and ASS subtitles. Lower Android scales can reduce rendering work but look softer.'
	String get renderResolutionDescription => 'Choose the resolution used to rasterize image and ASS subtitles. Lower Android scales can reduce rendering work but look softer.';

	late final Translations$subtitlingStyling$renderResolutionOptions$en renderResolutionOptions = Translations$subtitlingStyling$renderResolutionOptions$en.internal(_root);

	/// en: 'Draw subtitle text in a heavier weight.'
	String get boldDescription => 'Draw subtitle text in a heavier weight.';

	/// en: 'Draw subtitle text in italics.'
	String get italicDescription => 'Draw subtitle text in italics.';
}

// Path: mpvConfig
class Translations$mpvConfig$en {
	Translations$mpvConfig$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'mpv.conf'
	String get title => 'mpv.conf';

	/// en: 'Advanced video player settings'
	String get description => 'Advanced video player settings';

	/// en: 'Presets'
	String get presets => 'Presets';

	/// en: 'No saved presets'
	String get noPresets => 'No saved presets';

	/// en: 'Save as Preset...'
	String get saveAsPreset => 'Save as Preset...';

	/// en: 'Preset Name'
	String get presetName => 'Preset Name';

	/// en: 'Enter a name for this preset'
	String get presetNameHint => 'Enter a name for this preset';

	/// en: 'Load'
	String get loadPreset => 'Load';

	/// en: 'Delete'
	String get deletePreset => 'Delete';

	/// en: 'Preset saved'
	String get presetSaved => 'Preset saved';

	/// en: 'Preset loaded'
	String get presetLoaded => 'Preset loaded';

	/// en: 'Preset deleted'
	String get presetDeleted => 'Preset deleted';

	/// en: 'Are you sure you want to delete this preset?'
	String get confirmDeletePreset => 'Are you sure you want to delete this preset?';

	/// en: 'gpu-api=vulkan hwdec=auto # comment'
	String get configPlaceholder => 'gpu-api=vulkan\nhwdec=auto\n# comment';

	/// en: 'option=value'
	String get lineHint => 'option=value';

	/// en: 'Add line'
	String get addLine => 'Add line';

	/// en: 'Remove line'
	String get removeLine => 'Remove line';

	/// en: 'vo, gpu-context and gpu-api are ignored on Linux: embedded video always renders through vo=libmpv on the video plane, and gpu-next (which compute shaders like ArtCNN need) cannot run embedded.'
	String get embeddedVoHint => 'vo, gpu-context and gpu-api are ignored on Linux: embedded video always renders through vo=libmpv on the video plane, and gpu-next (which compute shaders like ArtCNN need) cannot run embedded.';
}

// Path: dialog
class Translations$dialog$en {
	Translations$dialog$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Confirm Action'
	String get confirmAction => 'Confirm Action';
}

// Path: profiles
class Translations$profiles$en {
	Translations$profiles$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add Pleazyng profile'
	String get addPlezyProfile => 'Add Pleazyng profile';

	/// en: 'Switching profile…'
	String get switchingProfile => 'Switching profile…';

	/// en: 'Delete this profile?'
	String get deleteThisProfileTitle => 'Delete this profile?';

	/// en: 'Remove ${displayName}. Connections aren't affected.'
	String deleteThisProfileMessage({required Object displayName}) => 'Remove ${displayName}. Connections aren\'t affected.';

	/// en: 'Active'
	String get active => 'Active';

	/// en: 'Manage'
	String get manage => 'Manage';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Sign out'
	String get signOut => 'Sign out';

	/// en: 'Sign out of Plex?'
	String get signOutPlexTitle => 'Sign out of Plex?';

	/// en: 'Remove ${displayName} and all Plex Home users? Sign back in anytime.'
	String signOutPlexMessage({required Object displayName}) => 'Remove ${displayName} and all Plex Home users? Sign back in anytime.';

	/// en: 'Also delete downloads'
	String get signOutPlexDeleteDownloads => 'Also delete downloads';

	/// en: 'Otherwise they stay on this device and come back when you sign back in to this account.'
	String get signOutPlexDeleteDownloadsDescription => 'Otherwise they stay on this device and come back when you sign back in to this account.';

	/// en: 'Signed out of Plex.'
	String get signedOutPlex => 'Signed out of Plex.';

	/// en: 'Sign out failed.'
	String get signOutFailed => 'Sign out failed.';

	/// en: 'Profiles'
	String get sectionTitle => 'Profiles';

	/// en: 'Add profiles to mix managed users and local identities'
	String get summarySingle => 'Add profiles to mix managed users and local identities';

	/// en: '${count} profiles · active: ${activeName}'
	String summaryMultipleWithActive({required Object count, required Object activeName}) => '${count} profiles · active: ${activeName}';

	/// en: '${count} profiles'
	String summaryMultiple({required Object count}) => '${count} profiles';

	/// en: 'Remove connection?'
	String get removeConnectionTitle => 'Remove connection?';

	/// en: 'Remove ${displayName}'s access to ${connectionLabel}. Other profiles keep it.'
	String removeConnectionMessage({required Object displayName, required Object connectionLabel}) => 'Remove ${displayName}\'s access to ${connectionLabel}. Other profiles keep it.';

	/// en: 'Delete profile?'
	String get deleteProfileTitle => 'Delete profile?';

	/// en: 'Remove ${displayName} and its connections. Servers stay available.'
	String deleteProfileMessage({required Object displayName}) => 'Remove ${displayName} and its connections. Servers stay available.';

	/// en: 'Profile name'
	String get profileNameLabel => 'Profile name';

	/// en: 'PIN protection'
	String get pinProtectionLabel => 'PIN protection';

	/// en: 'Copy Android automation link'
	String get copyAutomationLink => 'Copy Android automation link';

	/// en: 'Select this profile from an Android intent or automation. Profile PIN checks still apply.'
	String get copyAutomationLinkDescription => 'Select this profile from an Android intent or automation. Profile PIN checks still apply.';

	/// en: 'Profile automation link copied.'
	String get automationLinkCopied => 'Profile automation link copied.';

	/// en: 'PIN managed by Plex. Edit on plex.tv.'
	String get pinManagedByPlex => 'PIN managed by Plex. Edit on plex.tv.';

	/// en: 'No PIN set. To require one, edit the home user on plex.tv.'
	String get noPinSetEditOnPlex => 'No PIN set. To require one, edit the home user on plex.tv.';

	/// en: 'Set PIN'
	String get setPin => 'Set PIN';

	/// en: 'Set PIN'
	String get setPinTitle => 'Set PIN';

	/// en: 'Confirm PIN'
	String get confirmPinTitle => 'Confirm PIN';

	/// en: 'PIN set'
	String get pinSet => 'PIN set';

	/// en: 'Change'
	String get changePin => 'Change';

	/// en: 'Remove'
	String get removePin => 'Remove';

	/// en: 'Connections'
	String get connectionsLabel => 'Connections';

	/// en: 'Add'
	String get add => 'Add';

	/// en: 'Delete profile'
	String get deleteProfileButton => 'Delete profile';

	/// en: 'No connections — add one to use this profile.'
	String get noConnectionsHint => 'No connections — add one to use this profile.';

	/// en: 'No connections'
	String get noConnections => 'No connections';

	/// en: 'Plex Home account'
	String get plexHomeAccount => 'Plex Home account';

	/// en: 'Plex account: ${account}'
	String plexAccountChip({required Object account}) => 'Plex account: ${account}';

	/// en: '${user} via ${account}'
	String plexAccountUserChip({required Object user, required Object account}) => '${user} via ${account}';

	/// en: 'Default'
	String get connectionDefault => 'Default';

	/// en: 'as ${displayName}'
	String connectionAs({required Object displayName}) => 'as ${displayName}';

	/// en: 'Make default'
	String get makeDefault => 'Make default';

	/// en: 'Remove'
	String get removeConnection => 'Remove';

	/// en: 'Profile renamed.'
	String get profileRenamed => 'Profile renamed.';

	/// en: 'Add to ${displayName}'
	String borrowAddTo({required Object displayName}) => 'Add to ${displayName}';

	/// en: 'Borrow another profile's connection. PIN-protected profiles require a PIN.'
	String get borrowExplain => 'Borrow another profile\'s connection. PIN-protected profiles require a PIN.';

	/// en: 'Nothing to borrow yet.'
	String get borrowEmpty => 'Nothing to borrow yet.';

	/// en: 'Connect Plex, Jellyfin, or Emby to another profile first.'
	String get borrowEmptySubtitle => 'Connect Plex, Jellyfin, or Emby to another profile first.';

	/// en: 'Available connections could not be loaded. Try again.'
	String get borrowLoadFailed => 'Available connections could not be loaded. Try again.';

	/// en: 'From ${displayName}'
	String borrowFromProfile({required Object displayName}) => 'From ${displayName}';

	/// en: 'Connection borrowed.'
	String get borrowConnectionBorrowed => 'Connection borrowed.';

	/// en: 'Failed to borrow connection.'
	String get borrowFailed => 'Failed to borrow connection.';

	/// en: 'Incorrect PIN.'
	String get incorrectPin => 'Incorrect PIN.';

	/// en: 'Incorrect PIN. Please try again.'
	String get incorrectPinTryAgain => 'Incorrect PIN. Please try again.';

	/// en: 'Source profile is missing its parent account.'
	String get sourceProfileMissingParentAccount => 'Source profile is missing its parent account.';

	/// en: 'Could not load your Plex Home users. Check your connection and try again.'
	String get failedToLoadHomeUsers => 'Could not load your Plex Home users. Check your connection and try again.';

	/// en: 'Failed to verify PIN.'
	String get failedToVerifyPin => 'Failed to verify PIN.';

	/// en: 'New profile'
	String get newProfile => 'New profile';

	/// en: 'e.g. Guests, Kids, Family Room'
	String get profileNameHint => 'e.g. Guests, Kids, Family Room';

	/// en: 'PIN protection (optional)'
	String get pinProtectionOptional => 'PIN protection (optional)';

	/// en: '4-digit PIN required to switch profiles.'
	String get pinExplain => '4-digit PIN required to switch profiles.';

	/// en: 'Continue'
	String get continueButton => 'Continue';

	/// en: 'PINs don't match'
	String get pinsDontMatch => 'PINs don\'t match';

	/// en: 'The Plex profile token resolved to an unexpected server'
	String get tokenIdentityMismatch => 'The Plex profile token resolved to an unexpected server';

	/// en: 'Settings are locked for this profile.'
	String get settingsLocked => 'Settings are locked for this profile.';

	/// en: 'Unlock settings'
	String get unlockSettings => 'Unlock settings';

	/// en: 'Show Explore for this profile'
	String get showExploreForProfile => 'Show Explore for this profile';

	/// en: 'Turn off to remove Explore from this profile’s navigation.'
	String get showExploreForProfileDescription => 'Turn off to remove Explore from this profile’s navigation.';
}

// Path: connections
class Translations$connections$en {
	Translations$connections$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Connections'
	String get sectionTitle => 'Connections';

	/// en: 'Add connection'
	String get addConnection => 'Add connection';

	/// en: 'Sign in with Plex or connect a Jellyfin or Emby server'
	String get addConnectionSubtitleNoProfile => 'Sign in with Plex or connect a Jellyfin or Emby server';

	/// en: 'Add to ${displayName}: Plex, Jellyfin, Emby, or another profile connection'
	String addConnectionSubtitleScoped({required Object displayName}) => 'Add to ${displayName}: Plex, Jellyfin, Emby, or another profile connection';

	/// en: 'Session expired for ${name}'
	String sessionExpiredOne({required Object name}) => 'Session expired for ${name}';

	/// en: 'Session expired for ${count} servers'
	String sessionExpiredMany({required Object count}) => 'Session expired for ${count} servers';

	/// en: '${name} refused access for this account'
	String accessDeniedOne({required Object name}) => '${name} refused access for this account';

	/// en: '${count} servers refused access for this account'
	String accessDeniedMany({required Object count}) => '${count} servers refused access for this account';

	/// en: 'Sign in again'
	String get signInAgain => 'Sign in again';

	/// en: 'Edit ${product} connection'
	String editMediaBrowserTitle({required Object product}) => 'Edit ${product} connection';

	/// en: 'Add or remove URLs for ${serverName}. Pleazyng will use the reachable URL with the lowest latency.'
	String editMediaBrowserIntro({required Object serverName}) => 'Add or remove URLs for ${serverName}. Pleazyng will use the reachable URL with the lowest latency.';
}

// Path: iptv
class Translations$iptv$en {
	Translations$iptv$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pleazyng does not provide channels or content. Add only a service you are legally authorized to access. You are responsible for obtaining all required rights and permissions.'
	String get appleStoreSourceNotice => 'Pleazyng does not provide channels or content. Add only a service you are legally authorized to access. You are responsible for obtaining all required rights and permissions.';

	/// en: 'I confirm that I am authorized to access this provider and its content.'
	String get appleStoreSourceAuthorization => 'I confirm that I am authorized to access this provider and its content.';

	/// en: 'Confirm that you are authorized to access this provider and its content.'
	String get appleStoreSourceAuthorizationRequired => 'Confirm that you are authorized to access this provider and its content.';

	/// en: 'Backup sources in playback order'
	String get backupFeeds => 'Backup sources in playback order';

	/// en: 'This playlist includes stream addresses and may contain your provider credentials. Save it in a private location.'
	String get exportPrivate => 'This playlist includes stream addresses and may contain your provider credentials. Save it in a private location.';

	/// en: 'This portal creates a new link each time you play a channel. Its guide can be exported.'
	String get dynamicStreamExport => 'This portal creates a new link each time you play a channel. Its guide can be exported.';

	/// en: 'Channel order'
	String get lineupOrder => 'Channel order';

	/// en: 'Move channel up'
	String get moveUp => 'Move channel up';

	/// en: 'Move channel down'
	String get moveDown => 'Move channel down';

	/// en: 'The lineup changed. Review the current order and try again.'
	String get orderChanged => 'The lineup changed. Review the current order and try again.';

	/// en: 'Channels affected: ${count}'
	String affectedChannels({required Object count}) => 'Channels affected: ${count}';

	/// en: 'M3U file'
	String get localPlaylist => 'M3U file';

	/// en: 'Paste playlist text'
	String get pastePlaylist => 'Paste playlist text';

	/// en: 'Choose a playlist file'
	String get choosePlaylist => 'Choose a playlist file';

	/// en: 'Base URL for relative entries (optional)'
	String get playlistBase => 'Base URL for relative entries (optional)';

	/// en: 'Import a private copy of an M3U or M3U8 channel list. Choose another file here to replace it.'
	String get localPlaylistHelp => 'Import a private copy of an M3U or M3U8 channel list. Choose another file here to replace it.';

	/// en: 'Show matching channels'
	String get showMatches => 'Show matching channels';

	/// en: 'Hide matching channels'
	String get hideMatches => 'Hide matching channels';

	/// en: 'Lineup curation and guide merging inspired by M3U Web Picker by Zachary Schmook and contributors.'
	String get pickerCredit => 'Lineup curation and guide merging inspired by M3U Web Picker by Zachary Schmook and contributors.';

	/// en: 'Add IPTV source'
	String get addSource => 'Add IPTV source';

	/// en: 'Add an M3U or Xtream feed, including Tunerr and Dispatcharr playlist outputs.'
	String get addSourceDescription => 'Add an M3U or Xtream feed, including Tunerr and Dispatcharr playlist outputs.';

	/// en: 'IPTV sources'
	String get sourcesTitle => 'IPTV sources';

	/// en: 'Manage live channel playlists and programme guides for this profile.'
	String get sourcesDescription => 'Manage live channel playlists and programme guides for this profile.';

	/// en: 'Manage channels'
	String get manageChannels => 'Manage channels';

	/// en: 'Live channels'
	String get liveChannelPicker => 'Live channels';

	/// en: 'Search channels, groups, or sources'
	String get searchLiveChannels => 'Search channels, groups, or sources';

	/// en: 'All channels'
	String get allLiveChannels => 'All channels';

	/// en: 'Recently watched'
	String get recentChannels => 'Recently watched';

	/// en: 'Channel group'
	String get channelGroup => 'Channel group';

	/// en: 'No channels match this search.'
	String get noLiveChannelResults => 'No channels match this search.';

	/// en: 'Other channels'
	String get uncategorizedChannels => 'Other channels';

	/// en: 'Additional XMLTV guide URLs'
	String get additionalGuideEndpoints => 'Additional XMLTV guide URLs';

	/// en: 'Optional. Add one guide URL per line to combine schedules from several providers. Up to 8.'
	String get additionalGuideEndpointsHelp => 'Optional. Add one guide URL per line to combine schedules from several providers. Up to 8.';

	/// en: 'One XMLTV guide URL. Xtream credentials can supply this automatically.'
	String get guideEndpointHelp => 'One XMLTV guide URL. Xtream credentials can supply this automatically.';

	/// en: 'XMLTV channel ID'
	String get epgChannelId => 'XMLTV channel ID';

	/// en: 'Match this playlist channel to a guide entry. Leave blank to use the provider ID, then refresh the source.'
	String get epgChannelIdHelp => 'Match this playlist channel to a guide entry. Leave blank to use the provider ID, then refresh the source.';

	/// en: 'Guide match saved, but the guide could not refresh. Retry from IPTV sources.'
	String get guideMappingRefreshFailed => 'Guide match saved, but the guide could not refresh. Retry from IPTV sources.';

	/// en: 'No channels loaded from this source yet.'
	String get noChannels => 'No channels loaded from this source yet.';

	/// en: 'Search channels'
	String get searchChannels => 'Search channels';

	/// en: 'Display name'
	String get customChannelName => 'Display name';

	/// en: 'Guide group'
	String get customGroupName => 'Guide group';

	/// en: 'Leave blank to use the provider value.'
	String get useProviderName => 'Leave blank to use the provider value.';

	/// en: 'Hide this channel from the guide'
	String get hideFromGuide => 'Hide this channel from the guide';

	/// en: 'Require profile PIN to watch this channel'
	String get lockChannel => 'Require profile PIN to watch this channel';

	/// en: 'Require profile PIN for this group'
	String get lockChannelGroup => 'Require profile PIN for this group';

	/// en: 'Channel locks need a PIN-protected local profile. Add a PIN in Profiles to use parental controls.'
	String get parentalPinRequired => 'Channel locks need a PIN-protected local profile. Add a PIN in Profiles to use parental controls.';

	/// en: 'Enter the profile PIN to watch locked IPTV channels.'
	String get parentalAccessDenied => 'Enter the profile PIN to watch locked IPTV channels.';

	/// en: 'PIN locked'
	String get parentalLockedLabel => 'PIN locked';

	/// en: 'Choose a profile before adding IPTV sources.'
	String get noActiveProfile => 'Choose a profile before adding IPTV sources.';

	/// en: 'No IPTV sources'
	String get emptyTitle => 'No IPTV sources';

	/// en: 'Add an M3U playlist or Xtream provider to bring its channels into Live TV.'
	String get emptyDescription => 'Add an M3U playlist or Xtream provider to bring its channels into Live TV.';

	/// en: 'Source name'
	String get sourceName => 'Source name';

	/// en: 'Source type'
	String get provider => 'Source type';

	/// en: 'M3U playlist'
	String get m3u => 'M3U playlist';

	/// en: 'Xtream Codes'
	String get xtream => 'Xtream Codes';

	/// en: 'IPTV Tunerr'
	String get tunerr => 'IPTV Tunerr';

	/// en: 'Dispatcharr'
	String get dispatcharr => 'Dispatcharr';

	/// en: 'Stalker / MAG portal'
	String get stalker => 'Stalker / MAG portal';

	/// en: 'Connect to a Stalker or Ministra portal with the registered device MAC address.'
	String get stalkerHelp => 'Connect to a Stalker or Ministra portal with the registered device MAC address.';

	/// en: 'Registered device MAC address'
	String get macAddress => 'Registered device MAC address';

	/// en: 'Enter the registered MAC address in the form 00:1A:79:00:00:00.'
	String get macAddressInvalid => 'Enter the registered MAC address in the form 00:1A:79:00:00:00.';

	/// en: 'Playlist URL'
	String get endpoint => 'Playlist URL';

	/// en: 'Xtream server URL'
	String get xtreamEndpoint => 'Xtream server URL';

	/// en: 'XMLTV guide URL (optional)'
	String get guideEndpoint => 'XMLTV guide URL (optional)';

	/// en: 'Username'
	String get username => 'Username';

	/// en: 'Password'
	String get password => 'Password';

	/// en: 'Allow unencrypted HTTP'
	String get allowHttp => 'Allow unencrypted HTTP';

	/// en: 'Use only for a trusted local network. HTTPS is preferred when available.'
	String get allowHttpDescription => 'Use only for a trusted local network. HTTPS is preferred when available.';

	/// en: 'Paste the M3U playlist URL. Add an XMLTV URL to show programme details in the guide.'
	String get m3uHelp => 'Paste the M3U playlist URL. Add an XMLTV URL to show programme details in the guide.';

	/// en: 'Enter the provider server URL and login. Pleazyng requests its M3U playlist and XMLTV guide.'
	String get xtreamHelp => 'Enter the provider server URL and login. Pleazyng requests its M3U playlist and XMLTV guide.';

	/// en: 'Use the playlist and XMLTV URLs shown by this service. The service remains optional.'
	String get managedFeedHelp => 'Use the playlist and XMLTV URLs shown by this service. The service remains optional.';

	/// en: 'Playlist User-Agent, referrer, and origin options are honored for playback. Other playlist commands and headers are ignored.'
	String get playlistHeadersHelp => 'Playlist User-Agent, referrer, and origin options are honored for playback. Other playlist commands and headers are ignored.';

	/// en: 'Save and load channels'
	String get saveAndImport => 'Save and load channels';

	/// en: 'Retry channel import'
	String get retryImport => 'Retry channel import';

	/// en: 'Done'
	String get done => 'Done';

	/// en: 'Refresh'
	String get refresh => 'Refresh';

	/// en: 'IPTV sources refreshed.'
	String get refreshComplete => 'IPTV sources refreshed.';

	/// en: '${count} IPTV source(s) could not be refreshed.'
	String refreshFailed({required Object count}) => '${count} IPTV source(s) could not be refreshed.';

	/// en: 'Watch from start'
	String get watchFromStart => 'Watch from start';

	/// en: 'Edit source'
	String get edit => 'Edit source';

	/// en: 'Remove source'
	String get remove => 'Remove source';

	/// en: 'Remove IPTV source?'
	String get removeTitle => 'Remove IPTV source?';

	/// en: 'This removes ${name}, its imported channels, programme guide and favorites from this profile.'
	String removeMessage({required Object name}) => 'This removes ${name}, its imported channels, programme guide and favorites from this profile.';

	/// en: '${count} channels'
	String channels({required Object count}) => '${count} channels';

	/// en: '${count} guide listings'
	String programmes({required Object count}) => '${count} guide listings';

	/// en: 'Updated ${date}'
	String lastUpdated({required Object date}) => 'Updated ${date}';

	/// en: 'Not imported yet'
	String get neverUpdated => 'Not imported yet';

	/// en: 'Source saved, but channels could not be loaded. Check the feed and retry from IPTV sources.'
	String get savedRefreshFailed => 'Source saved, but channels could not be loaded. Check the feed and retry from IPTV sources.';

	/// en: 'Loaded ${count} channels'
	String importComplete({required Object count}) => 'Loaded ${count} channels';

	/// en: 'Required'
	String get required => 'Required';

	/// en: 'Check the source details and URL.'
	String get sourceInvalid => 'Check the source details and URL.';

	/// en: 'Enable HTTP for this source or use an HTTPS URL.'
	String get httpNotAllowed => 'Enable HTTP for this source or use an HTTPS URL.';

	/// en: 'The provider rejected the username or password.'
	String get authentication => 'The provider rejected the username or password.';

	/// en: 'The provider denied access to this feed.'
	String get permission => 'The provider denied access to this feed.';

	/// en: 'The provider returned an invalid playlist or guide.'
	String get invalidData => 'The provider returned an invalid playlist or guide.';

	/// en: 'This URL is a media stream. Enter the playlist URL instead.'
	String get playlistIsStream => 'This URL is a media stream. Enter the playlist URL instead.';

	/// en: 'Could not reach the provider. Check the URL and network, then retry.'
	String get providerUnavailable => 'Could not reach the provider. Check the URL and network, then retry.';

	/// en: 'The source changed during import. Retry the refresh.'
	String get sourceChanged => 'The source changed during import. Retry the refresh.';

	/// en: 'The saved credentials are unavailable. Edit this source and enter them again.'
	String get credentialUnavailable => 'The saved credentials are unavailable. Edit this source and enter them again.';

	/// en: 'This IPTV source no longer exists.'
	String get sourceMissing => 'This IPTV source no longer exists.';

	/// en: 'Use a Dispatcharr playlist URL. Add Xtream credentials for movies and series, or an API key for DVR controls.'
	String get dispatcharrHelp => 'Use a Dispatcharr playlist URL. Add Xtream credentials for movies and series, or an API key for DVR controls.';

	/// en: 'Dispatcharr DVR (optional)'
	String get dispatcharrDvr => 'Dispatcharr DVR (optional)';

	/// en: 'Connect the Dispatcharr server API to schedule and manage recordings stored on that server.'
	String get dispatcharrDvrHelp => 'Connect the Dispatcharr server API to schedule and manage recordings stored on that server.';

	/// en: 'Dispatcharr server URL'
	String get dispatcharrApiEndpoint => 'Dispatcharr server URL';

	/// en: 'Dispatcharr API key'
	String get dispatcharrApiKey => 'Dispatcharr API key';

	/// en: 'Use the player buffer for time-shifting'
	String get localTimeShift => 'Use the player buffer for time-shifting';

	/// en: 'On native MPV players, keep a bounded seek window when the stream provides seekable data.'
	String get localTimeShiftHelp => 'On native MPV players, keep a bounded seek window when the stream provides seekable data.';

	/// en: 'Movies & Series'
	String get vodTitle => 'Movies & Series';

	/// en: 'IPTV movies & series'
	String get iptvSearchResults => 'IPTV movies & series';

	/// en: 'Sync IPTV watch progress'
	String get vodProgressSync => 'Sync IPTV watch progress';

	/// en: 'Share movie and series positions through your Plex account. Each device keeps its own provider credentials.'
	String get vodProgressSyncHelp => 'Share movie and series positions through your Plex account. Each device keeps its own provider credentials.';

	/// en: 'VOD source'
	String get vodSource => 'VOD source';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'Series'
	String get series => 'Series';

	/// en: 'Search movies and series'
	String get searchVod => 'Search movies and series';

	/// en: 'Category'
	String get category => 'Category';

	/// en: 'All categories'
	String get allCategories => 'All categories';

	/// en: 'No titles in this category.'
	String get noVodItems => 'No titles in this category.';

	/// en: 'This source could not load its catalogue. Check the provider credentials and retry.'
	String get vodUnavailable => 'This source could not load its catalogue. Check the provider credentials and retry.';

	/// en: 'Could not start this title. Check the provider connection and try again.'
	String get vodPlaybackFailed => 'Could not start this title. Check the provider connection and try again.';

	/// en: 'Play'
	String get play => 'Play';

	/// en: 'No episodes are available for this series.'
	String get noEpisodes => 'No episodes are available for this series.';

	/// en: 'Season'
	String get season => 'Season';

	/// en: 'Specials'
	String get specials => 'Specials';

	/// en: 'Local recordings'
	String get localRecordings => 'Local recordings';

	/// en: 'Recording'
	String get recordingInProgressLocal => 'Recording';

	/// en: 'Interrupted'
	String get recordingInterrupted => 'Interrupted';

	/// en: 'Missed'
	String get recordingMissed => 'Missed';

	/// en: 'Pleazyng closed before recording started or finished.'
	String get recordingAppClosed => 'Pleazyng closed before recording started or finished.';

	/// en: 'This provider uses an unsupported HLS encryption mode.'
	String get recordingEncryptedHls => 'This provider uses an unsupported HLS encryption mode.';

	/// en: 'The provider rejected the recording connection.'
	String get recordingProviderAuthentication => 'The provider rejected the recording connection.';

	/// en: 'The provider denied access to this stream.'
	String get recordingProviderPermission => 'The provider denied access to this stream.';

	/// en: 'Delete recording'
	String get deleteRecording => 'Delete recording';

	/// en: 'Delete this recording and its file from this device?'
	String get deleteRecordingConfirm => 'Delete this recording and its file from this device?';

	/// en: 'Delete this recording and its file from the Dispatcharr server?'
	String get deleteDispatcharrRecordingConfirm => 'Delete this recording and its file from the Dispatcharr server?';

	/// en: 'Stop recording'
	String get stopRecording => 'Stop recording';

	/// en: 'Recording deleted.'
	String get recordingDeleted => 'Recording deleted.';

	/// en: 'Recording scheduled on Dispatcharr.'
	String get recordingScheduled => 'Recording scheduled on Dispatcharr.';

	/// en: 'Schedule local recording'
	String get scheduleRecordingOnDevice => 'Schedule local recording';

	/// en: 'Local recording scheduled. Pleazyng must be running when it starts.'
	String get localRecordingScheduled => 'Local recording scheduled. Pleazyng must be running when it starts.';

	/// en: 'This program is already scheduled for local recording.'
	String get localRecordingAlreadyScheduled => 'This program is already scheduled for local recording.';

	/// en: 'Local recording schedule'
	String get localRecordingSchedules => 'Local recording schedule';

	/// en: 'Scheduled on this device'
	String get scheduledOnThisDevice => 'Scheduled on this device';

	/// en: 'Cancel local recording?'
	String get cancelLocalRecording => 'Cancel local recording?';

	/// en: 'Cancel the local recording of ${programme}?'
	String cancelLocalRecordingConfirm({required Object programme}) => 'Cancel the local recording of ${programme}?';

	/// en: 'Cancel schedule'
	String get cancelSchedule => 'Cancel schedule';

	/// en: 'Local recording schedule cancelled.'
	String get localRecordingCancelled => 'Local recording schedule cancelled.';

	/// en: 'Dispatcharr recording stopped.'
	String get recordingStopped => 'Dispatcharr recording stopped.';

	/// en: 'Could not update the recording. Check the Dispatcharr connection and permissions.'
	String get recordingActionFailed => 'Could not update the recording. Check the Dispatcharr connection and permissions.';

	/// en: 'Some IPTV recording details could not be loaded.'
	String get recordingLoadFailed => 'Some IPTV recording details could not be loaded.';

	/// en: 'The local recording file is missing.'
	String get recordingFileMissing => 'The local recording file is missing.';

	/// en: 'There is not enough free space to start a recording. Free at least 512 MB and try again.'
	String get recordingStorageLow => 'There is not enough free space to start a recording. Free at least 512 MB and try again.';

	/// en: 'The live recording could not be finalized.'
	String get recordingSaveFailed => 'The live recording could not be finalized.';

	/// en: 'Delete recording rule?'
	String get deleteRecordingRule => 'Delete recording rule?';

	/// en: 'Delete this rule from Dispatcharr?'
	String get deleteRecordingRuleConfirm => 'Delete this rule from Dispatcharr?';

	/// en: 'Dispatcharr recordings'
	String get dispatcharrRecordings => 'Dispatcharr recordings';

	/// en: 'Dispatcharr rules'
	String get dispatcharrRules => 'Dispatcharr rules';

	/// en: 'Schedule recording'
	String get scheduleRecording => 'Schedule recording';

	/// en: 'This Dispatcharr channel could not be matched to the guide channel.'
	String get recordingActionUnavailable => 'This Dispatcharr channel could not be matched to the guide channel.';

	/// en: 'Could not save this IPTV source. Check the details and retry.'
	String get genericError => 'Could not save this IPTV source. Check the details and retry.';
}

// Path: accountPreferences
class Translations$accountPreferences$en {
	Translations$accountPreferences$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Account preferences'
	String get sectionTitle => 'Account preferences';

	/// en: 'Audio, subtitle and library options saved on ${account}'
	String hubSubtitleSingle({required Object account}) => 'Audio, subtitle and library options saved on ${account}';

	/// en: 'Audio, subtitle and library options saved on ${count} accounts'
	String hubSubtitleMultiple({required Object count}) => 'Audio, subtitle and library options saved on ${count} accounts';

	/// en: 'Every account stores its own preferences. Pick the one to edit.'
	String get pickAccount => 'Every account stores its own preferences. Pick the one to edit.';

	/// en: 'These options are saved on the account itself, so every app signed in to it uses them — including Pleazyng on your other devices.'
	String get storedOnAccount => 'These options are saved on the account itself, so every app signed in to it uses them — including Pleazyng on your other devices.';

	/// en: 'No accounts to configure'
	String get noAccounts => 'No accounts to configure';

	/// en: 'Sign in to Plex, or connect a Jellyfin or Emby server, and the preferences stored on that account show up here.'
	String get noAccountsHint => 'Sign in to Plex, or connect a Jellyfin or Emby server, and the preferences stored on that account show up here.';

	/// en: 'Can't reach this account'
	String get unavailable => 'Can\'t reach this account';

	/// en: 'Couldn't load these preferences'
	String get loadFailed => 'Couldn\'t load these preferences';

	/// en: 'No preference'
	String get noPreference => 'No preference';

	/// en: 'Not set'
	String get notSet => 'Not set';

	late final Translations$accountPreferences$groups$en groups = Translations$accountPreferences$groups$en.internal(_root);

	/// en: 'Preferred audio language'
	String get preferredAudioLanguage => 'Preferred audio language';

	/// en: 'Choose audio by language'
	String get autoSelectAudio => 'Choose audio by language';

	/// en: 'Off keeps whatever audio track the file marks as default.'
	String get autoSelectAudioDescription => 'Off keeps whatever audio track the file marks as default.';

	/// en: 'Preferred subtitle language'
	String get preferredSubtitleLanguage => 'Preferred subtitle language';

	/// en: 'Turn subtitles on'
	String get subtitleMode => 'Turn subtitles on';

	late final Translations$accountPreferences$subtitleModes$en subtitleModes = Translations$accountPreferences$subtitleModes$en.internal(_root);

	/// en: 'SDH subtitles'
	String get subtitleAccessibility => 'SDH subtitles';

	late final Translations$accountPreferences$subtitleAccessibilityOptions$en subtitleAccessibilityOptions = Translations$accountPreferences$subtitleAccessibilityOptions$en.internal(_root);

	/// en: 'Forced subtitles'
	String get forcedSubtitles => 'Forced subtitles';

	late final Translations$accountPreferences$forcedSubtitleOptions$en forcedSubtitleOptions = Translations$accountPreferences$forcedSubtitleOptions$en.internal(_root);

	/// en: 'Show missing episodes'
	String get displayMissingEpisodes => 'Show missing episodes';

	/// en: 'List episodes the server knows about but has no file for.'
	String get displayMissingEpisodesDescription => 'List episodes the server knows about but has no file for.';

	/// en: 'Hide watched items in Latest'
	String get hidePlayedInLatest => 'Hide watched items in Latest';

	/// en: 'Leave items you have already watched out of the server's Latest rows.'
	String get hidePlayedInLatestDescription => 'Leave items you have already watched out of the server\'s Latest rows.';

	/// en: 'Show the Collections view'
	String get displayCollectionsView => 'Show the Collections view';

	/// en: 'Offer the server's Collections view alongside your libraries.'
	String get displayCollectionsViewDescription => 'Offer the server\'s Collections view alongside your libraries.';

	/// en: 'Keep rewatched shows in Next Up'
	String get rewatchingInNextUp => 'Keep rewatched shows in Next Up';

	/// en: 'Once you finish a show, start it again and Next Up follows the rewatch instead of dropping the show.'
	String get rewatchingInNextUpDescription => 'Once you finish a show, start it again and Next Up follows the rewatch instead of dropping the show.';

	/// en: 'Watched indicators'
	String get watchedIndicator => 'Watched indicators';

	late final Translations$accountPreferences$watchedIndicatorOptions$en watchedIndicatorOptions = Translations$accountPreferences$watchedIndicatorOptions$en.internal(_root);

	/// en: 'Ratings & reviews'
	String get mediaReviewsVisibility => 'Ratings & reviews';

	late final Translations$accountPreferences$mediaReviewsOptions$en mediaReviewsOptions = Translations$accountPreferences$mediaReviewsOptions$en.internal(_root);

	/// en: 'Prefer audio tracks in this language when the server or player selects a track automatically.'
	String get preferredAudioLanguageDescription => 'Prefer audio tracks in this language when the server or player selects a track automatically.';

	/// en: 'Prefer subtitle tracks in this language when subtitles are selected automatically.'
	String get preferredSubtitleLanguageDescription => 'Prefer subtitle tracks in this language when subtitles are selected automatically.';

	/// en: 'Choose whether SDH captions are preferred or required during automatic subtitle selection.'
	String get subtitleAccessibilityDescription => 'Choose whether SDH captions are preferred or required during automatic subtitle selection.';

	/// en: 'Choose whether forced subtitle tracks are preferred or required during automatic selection.'
	String get forcedSubtitleDescription => 'Choose whether forced subtitle tracks are preferred or required during automatic selection.';

	/// en: 'Choose which media types receive a watched checkmark in the server interface.'
	String get watchedIndicatorDescription => 'Choose which media types receive a watched checkmark in the server interface.';

	/// en: 'Choose which audience and critic ratings the server shows on media pages.'
	String get mediaReviewsVisibilityDescription => 'Choose which audience and critic ratings the server shows on media pages.';

	/// en: 'Choose when subtitles turn on automatically for this server account.'
	String get subtitleModeDescription => 'Choose when subtitles turn on automatically for this server account.';

	/// en: 'These preferences are stored on your media-server account and may apply on other clients too.'
	String get hubDescription => 'These preferences are stored on your media-server account and may apply on other clients too.';
}

// Path: discover
class Translations$discover$en {
	Translations$discover$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Discover'
	String get title => 'Discover';

	/// en: 'Previous featured item'
	String get previousFeaturedItem => 'Previous featured item';

	/// en: 'Next featured item'
	String get nextFeaturedItem => 'Next featured item';

	/// en: 'No content available'
	String get noContentAvailable => 'No content available';

	/// en: 'Add some media to your libraries'
	String get addMediaToLibraries => 'Add some media to your libraries';

	/// en: 'Continue Watching'
	String get continueWatching => 'Continue Watching';

	/// en: 'Continue Watching in ${library}'
	String continueWatchingIn({required Object library}) => 'Continue Watching in ${library}';

	/// en: 'Select Version'
	String get selectVersion => 'Select Version';

	/// en: 'Next Up'
	String get nextUp => 'Next Up';

	/// en: 'Next Up in ${library}'
	String nextUpIn({required Object library}) => 'Next Up in ${library}';

	/// en: 'Recently Added'
	String get recentlyAdded => 'Recently Added';

	/// en: 'Recently Added in ${library}'
	String recentlyAddedIn({required Object library}) => 'Recently Added in ${library}';

	/// en: 'Latest Albums in ${library}'
	String latestAlbumsIn({required Object library}) => 'Latest Albums in ${library}';

	/// en: 'Recently Played in ${library}'
	String recentlyPlayedIn({required Object library}) => 'Recently Played in ${library}';

	/// en: 'Most Played in ${library}'
	String mostPlayedIn({required Object library}) => 'Most Played in ${library}';

	/// en: 'S${season}E${episode}'
	String playEpisode({required Object season, required Object episode}) => 'S${season}E${episode}';

	/// en: 'Overview'
	String get overview => 'Overview';

	/// en: 'Cast'
	String get cast => 'Cast';

	late final Translations$discover$findNext$en findNext = Translations$discover$findNext$en.internal(_root);

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'Directors'
	String get directors => 'Directors';

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'TV Show'
	String get tvShow => 'TV Show';

	/// en: '${minutes} min left'
	String minutesLeft({required Object minutes}) => '${minutes} min left';

	/// en: 'More Like This'
	String get moreLikeThis => 'More Like This';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} title} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} titles}'
	String titleCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} title',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} titles',
	);

	late final Translations$discover$person$en person = Translations$discover$person$en.internal(_root);
}

// Path: errors
class Translations$errors$en {
	Translations$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Search failed: ${error}'
	String searchFailed({required Object error}) => 'Search failed: ${error}';

	/// en: 'Search could not reach any media server.'
	String get searchUnavailable => 'Search could not reach any media server.';

	/// en: 'Connection timeout while loading ${context}'
	String connectionTimeout({required Object context}) => 'Connection timeout while loading ${context}';

	/// en: 'Unable to connect to media server'
	String get connectionFailed => 'Unable to connect to media server';

	/// en: 'Unable to load ${context}. Please try again.'
	String unableToLoad({required Object context}) => 'Unable to load ${context}. Please try again.';

	/// en: 'No client available'
	String get noClientAvailable => 'No client available';

	/// en: 'Please enter a token'
	String get pleaseEnterToken => 'Please enter a token';

	/// en: 'Invalid token'
	String get invalidToken => 'Invalid token';

	/// en: 'Failed to verify token: ${error}'
	String failedToVerifyToken({required Object error}) => 'Failed to verify token: ${error}';

	/// en: 'Failed to switch to ${displayName}'
	String failedToSwitchProfile({required Object displayName}) => 'Failed to switch to ${displayName}';

	/// en: 'Failed to delete ${displayName}'
	String failedToDeleteProfile({required Object displayName}) => 'Failed to delete ${displayName}';

	/// en: 'Couldn't update rating'
	String get failedToRate => 'Couldn\'t update rating';

	/// en: 'the connection timed out'
	String get reasonTimedOut => 'the connection timed out';

	/// en: 'the server could not be reached'
	String get reasonUnreachable => 'the server could not be reached';

	/// en: 'the server refused the request'
	String get reasonRefused => 'the server refused the request';

	/// en: 'the item is no longer on the server'
	String get reasonNotFound => 'the item is no longer on the server';

	/// en: 'the server reported an error'
	String get reasonServerError => 'the server reported an error';

	/// en: 'the request was cancelled'
	String get reasonCancelled => 'the request was cancelled';

	/// en: 'an unexpected error occurred'
	String get reasonUnexpected => 'an unexpected error occurred';
}

// Path: libraries
class Translations$libraries$en {
	Translations$libraries$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Play a random movie'
	String get playRandomMovie => 'Play a random movie';

	/// en: 'Could not choose a random movie from this library.'
	String get randomPickFailed => 'Could not choose a random movie from this library.';

	/// en: 'Libraries'
	String get title => 'Libraries';

	/// en: 'Library'
	String get fallbackTitle => 'Library';

	/// en: 'Scan Library Files'
	String get scanLibraryFiles => 'Scan Library Files';

	/// en: 'Scan Library'
	String get scanLibrary => 'Scan Library';

	/// en: 'Analyze'
	String get analyze => 'Analyze';

	/// en: 'Analyze Library'
	String get analyzeLibrary => 'Analyze Library';

	/// en: 'Refresh Metadata'
	String get refreshMetadata => 'Refresh Metadata';

	/// en: 'Empty Trash'
	String get emptyTrash => 'Empty Trash';

	/// en: 'Emptying trash for "${title}"...'
	String emptyingTrash({required Object title}) => 'Emptying trash for "${title}"...';

	/// en: 'Trash emptied for "${title}"'
	String trashEmptied({required Object title}) => 'Trash emptied for "${title}"';

	/// en: 'Failed to empty trash: ${error}'
	String failedToEmptyTrash({required Object error}) => 'Failed to empty trash: ${error}';

	/// en: 'Analyzing "${title}"...'
	String analyzing({required Object title}) => 'Analyzing "${title}"...';

	/// en: 'Analysis started for "${title}"'
	String analysisStarted({required Object title}) => 'Analysis started for "${title}"';

	/// en: 'Failed to analyze library: ${error}'
	String failedToAnalyze({required Object error}) => 'Failed to analyze library: ${error}';

	/// en: 'No libraries found'
	String get noLibrariesFound => 'No libraries found';

	/// en: 'All libraries are hidden'
	String get allLibrariesHidden => 'All libraries are hidden';

	/// en: 'Hidden libraries (${count})'
	String hiddenLibrariesCount({required Object count}) => 'Hidden libraries (${count})';

	/// en: 'This library is empty'
	String get thisLibraryIsEmpty => 'This library is empty';

	/// en: 'No items match the active filters'
	String get noItemsMatchFilters => 'No items match the active filters';

	/// en: 'Reset filters'
	String get resetFilters => 'Reset filters';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Clear All'
	String get clearAll => 'Clear All';

	/// en: 'Are you sure you want to scan "${title}"?'
	String scanLibraryConfirm({required Object title}) => 'Are you sure you want to scan "${title}"?';

	/// en: 'Are you sure you want to analyze "${title}"?'
	String analyzeLibraryConfirm({required Object title}) => 'Are you sure you want to analyze "${title}"?';

	/// en: 'Are you sure you want to refresh metadata for "${title}"?'
	String refreshMetadataConfirm({required Object title}) => 'Are you sure you want to refresh metadata for "${title}"?';

	/// en: 'Are you sure you want to empty trash for "${title}"?'
	String emptyTrashConfirm({required Object title}) => 'Are you sure you want to empty trash for "${title}"?';

	/// en: 'Manage Libraries'
	String get manageLibraries => 'Manage Libraries';

	/// en: 'Sort'
	String get sort => 'Sort';

	/// en: 'Sort By'
	String get sortBy => 'Sort By';

	/// en: 'Filters'
	String get filters => 'Filters';

	/// en: 'Are you sure you want to perform this action?'
	String get confirmActionMessage => 'Are you sure you want to perform this action?';

	/// en: 'Show library'
	String get showLibrary => 'Show library';

	/// en: 'Hide library'
	String get hideLibrary => 'Hide library';

	/// en: 'Library options'
	String get libraryOptions => 'Library options';

	/// en: 'library content'
	String get content => 'library content';

	/// en: 'Select library'
	String get selectLibrary => 'Select library';

	/// en: 'Filters (${count})'
	String filtersWithCount({required Object count}) => 'Filters (${count})';

	/// en: 'No recommendations available'
	String get noRecommendations => 'No recommendations available';

	/// en: 'No collections in this library'
	String get noCollections => 'No collections in this library';

	/// en: 'No genres in this library'
	String get noGenres => 'No genres in this library';

	/// en: 'No folders found'
	String get noFoldersFound => 'No folders found';

	/// en: 'folders'
	String get folders => 'folders';

	late final Translations$libraries$tabs$en tabs = Translations$libraries$tabs$en.internal(_root);
	late final Translations$libraries$groupings$en groupings = Translations$libraries$groupings$en.internal(_root);
	late final Translations$libraries$filterCategories$en filterCategories = Translations$libraries$filterCategories$en.internal(_root);
	late final Translations$libraries$sortLabels$en sortLabels = Translations$libraries$sortLabels$en.internal(_root);
	late final Translations$libraries$advancedFilters$en advancedFilters = Translations$libraries$advancedFilters$en.internal(_root);
	late final Translations$libraries$selection$en selection = Translations$libraries$selection$en.internal(_root);
}

// Path: about
class Translations$about$en {
	Translations$about$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Feature comparison'
	String get featureComparison => 'Feature comparison';

	/// en: 'About'
	String get title => 'About';

	/// en: 'Open Source Licenses'
	String get openSourceLicenses => 'Open Source Licenses';

	/// en: 'Version ${version}'
	String versionLabel({required Object version}) => 'Version ${version}';

	/// en: 'A beautiful Plex, Jellyfin, and Emby client for Flutter'
	String get appDescription => 'A beautiful Plex, Jellyfin, and Emby client for Flutter';

	/// en: 'View licenses of third-party libraries'
	String get viewLicensesDescription => 'View licenses of third-party libraries';

	/// en: 'Privacy Policy'
	String get privacyPolicy => 'Privacy Policy';

	/// en: 'Pleazyng uses Trakt but is not endorsed or certified by Trakt'
	String get traktAttribution => 'Pleazyng uses Trakt but is not endorsed or certified by Trakt';
}

// Path: serverSelection
class Translations$serverSelection$en {
	Translations$serverSelection$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'No servers found for ${username} (${email})'
	String noServersFoundForAccount({required Object username, required Object email}) => 'No servers found for ${username} (${email})';

	/// en: 'Failed to load servers: ${error}'
	String failedToLoadServers({required Object error}) => 'Failed to load servers: ${error}';

	/// en: 'No usable servers were found on this account'
	String get noValidServers => 'No usable servers were found on this account';
}

// Path: hubDetail
class Translations$hubDetail$en {
	Translations$hubDetail$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Release Year'
	String get releaseYear => 'Release Year';

	/// en: 'Date Added'
	String get dateAdded => 'Date Added';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'No items found'
	String get noItemsFound => 'No items found';
}

// Path: logs
class Translations$logs$en {
	Translations$logs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Clear Logs'
	String get clearLogs => 'Clear Logs';

	/// en: 'Copy Logs'
	String get copyLogs => 'Copy Logs';

	/// en: 'Upload Logs'
	String get uploadLogs => 'Upload Logs';

	/// en: 'Save Logs to File'
	String get saveLogs => 'Save Logs to File';

	/// en: 'Logs saved to ${path}'
	String logsSaved({required Object path}) => 'Logs saved to ${path}';

	/// en: 'Could not save the log file.'
	String get saveLogsFailed => 'Could not save the log file.';
}

// Path: startup
class Translations$startup$en {
	Translations$startup$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pleazyng could not start'
	String get failedTitle => 'Pleazyng could not start';

	/// en: 'Something went wrong during startup. The details below identify what failed.'
	String get failedBody => 'Something went wrong during startup. The details below identify what failed.';

	/// en: 'Pleazyng's saved settings file is damaged and has to be rebuilt before Pleazyng can start. Retrying will not help — choose Repair storage.'
	String get failedBodyRepairable => 'Pleazyng\'s saved settings file is damaged and has to be rebuilt before Pleazyng can start. Retrying will not help — choose Repair storage.';

	/// en: 'Step'
	String get phaseLabel => 'Step';

	/// en: 'Show details'
	String get showDetails => 'Show details';

	/// en: 'Hide details'
	String get hideDetails => 'Hide details';

	/// en: 'Copy details'
	String get copyDetails => 'Copy details';

	/// en: 'Details copied to clipboard'
	String get detailsCopied => 'Details copied to clipboard';

	/// en: 'Upload details'
	String get uploadDetails => 'Upload details';

	/// en: 'Repair storage'
	String get repairStorage => 'Repair storage';

	/// en: 'Repair stored data?'
	String get repairTitle => 'Repair stored data?';

	/// en: 'Pleazyng's settings file is damaged and cannot be read. Repairing resets every setting to its default.'
	String get repairBodyCommon => 'Pleazyng\'s settings file is damaged and cannot be read. Repairing resets every setting to its default.';

	/// en: 'One saved sign-in is damaged and cannot be read. Repairing removes just that one; your other settings are left alone.'
	String get repairBodyOneCredential => 'One saved sign-in is damaged and cannot be read. Repairing removes just that one; your other settings are left alone.';

	/// en: 'Your servers and profiles should stay signed in.'
	String get repairBodySignInsKept => 'Your servers and profiles should stay signed in.';

	/// en: 'The key protecting your saved sign-ins cannot be recovered from this file, so you will have to sign in to every server and profile again. Nothing on your media server is affected.'
	String get repairBodySignInsLost => 'The key protecting your saved sign-ins cannot be recovered from this file, so you will have to sign in to every server and profile again. Nothing on your media server is affected.';

	/// en: 'Trackers (MAL, AniList, Simkl, Trakt) and Seerr are stored separately and may or may not survive. Pleazyng will tell you exactly what it kept.'
	String get repairBodySessionsUncertain => 'Trackers (MAL, AniList, Simkl, Trakt) and Seerr are stored separately and may or may not survive. Pleazyng will tell you exactly what it kept.';

	/// en: 'Repair'
	String get repairConfirm => 'Repair';

	/// en: 'Storage repaired'
	String get repairSucceeded => 'Storage repaired';

	/// en: 'Storage repaired — restart required'
	String get repairNeedsRestart => 'Storage repaired — restart required';

	/// en: 'Your data was repaired, but Pleazyng has to start fresh before it can use it. Close Pleazyng and open it again.'
	String get restartRequiredBody => 'Your data was repaired, but Pleazyng has to start fresh before it can use it. Close Pleazyng and open it again.';

	/// en: 'Quit Pleazyng'
	String get quitPlezy => 'Quit Pleazyng';

	/// en: 'Repair failed'
	String get repairFailed => 'Repair failed';

	/// en: 'Your servers and profiles are still signed in.'
	String get repairKeptSignIns => 'Your servers and profiles are still signed in.';

	/// en: 'The key protecting your saved sign-ins could not be recovered. You will have to sign in to every server and profile again.'
	String get repairLostSignIns => 'The key protecting your saved sign-ins could not be recovered. You will have to sign in to every server and profile again.';

	/// en: 'At least one tracker or Seerr connection was lost and has to be reconnected.'
	String get repairLostSessions => 'At least one tracker or Seerr connection was lost and has to be reconnected.';

	/// en: 'A copy of the damaged file was kept'
	String get backupTitle => 'A copy of the damaged file was kept';

	/// en: 'It contains your sign-in credentials. Do not upload or share it.'
	String get backupWarning => 'It contains your sign-in credentials. Do not upload or share it.';

	/// en: 'Delete copy'
	String get deleteBackup => 'Delete copy';

	/// en: 'Copy deleted.'
	String get backupDeleted => 'Copy deleted.';

	/// en: 'Pleazyng failed to start last time'
	String get previousFailureTitle => 'Pleazyng failed to start last time';

	/// en: 'Import an existing media library?'
	String get legacyImportTitle => 'Import an existing media library?';

	/// en: 'If you have a database from a previous Pleazyng or Plezy installation, you can choose it here. Pleazyng never searches for databases or imports one based on its filename.'
	String get legacyImportBody => 'If you have a database from a previous Pleazyng or Plezy installation, you can choose it here. Pleazyng never searches for databases or imports one based on its filename.';

	/// en: 'Choose a database'
	String get legacyImportChoose => 'Choose a database';

	/// en: 'Start fresh'
	String get legacyImportStartFresh => 'Start fresh';

	/// en: 'Choose a database file to preview'
	String get legacyImportPickTitle => 'Choose a database file to preview';

	/// en: 'Checking the selected file on a temporary copy. Your original file will not be changed.'
	String get legacyImportChecking => 'Checking the selected file on a temporary copy. Your original file will not be changed.';

	/// en: 'Review this database'
	String get legacyImportReviewTitle => 'Review this database';

	/// en: 'File: ${name}'
	String legacyImportFile({required Object name}) => 'File: ${name}';

	/// en: 'File size: ${size}'
	String legacyImportSize({required Object size}) => 'File size: ${size}';

	/// en: 'Database schema: ${version}'
	String legacyImportSchemaVersion({required Object version}) => 'Database schema: ${version}';

	/// en: 'Profiles: ${count}'
	String legacyImportProfiles({required Object count}) => 'Profiles: ${count}';

	/// en: 'Server connections: ${count}'
	String legacyImportConnections({required Object count}) => 'Server connections: ${count}';

	/// en: 'Saved download records: ${count}'
	String legacyImportDownloads({required Object count}) => 'Saved download records: ${count}';

	/// en: 'The database has no app identity marker. Its name and schema cannot tell whether it came from Pleazyng or upstream Plezy.'
	String get legacyImportIdentityWarning => 'The database has no app identity marker. Its name and schema cannot tell whether it came from Pleazyng or upstream Plezy.';

	/// en: 'Server credentials are stored separately and won't transfer. You'll need to sign in again.'
	String get legacyImportCredentialsWarning => 'Server credentials are stored separately and won\'t transfer. You\'ll need to sign in again.';

	/// en: 'Downloaded media files aren't copied. Existing paths may not work on this device; you may need to choose storage folders again or download media again.'
	String get legacyImportPathsWarning => 'Downloaded media files aren\'t copied. Existing paths may not work on this device; you may need to choose storage folders again or download media again.';

	/// en: 'The selected file stays unchanged as your rollback copy. This option appears only when Pleazyng has no database; an existing Pleazyng database is never replaced.'
	String get legacyImportBackup => 'The selected file stays unchanged as your rollback copy. This option appears only when Pleazyng has no database; an existing Pleazyng database is never replaced.';

	/// en: 'Import this database'
	String get legacyImportConfirm => 'Import this database';

	/// en: 'This file couldn't be validated'
	String get legacyImportInvalidTitle => 'This file couldn\'t be validated';

	/// en: 'Pleazyng couldn't verify that the selected file is a supported database. Nothing was imported or changed.'
	String get legacyImportInvalidBody => 'Pleazyng couldn\'t verify that the selected file is a supported database. Nothing was imported or changed.';

	/// en: 'Choose another file'
	String get legacyImportTryAnother => 'Choose another file';
}

// Path: licenses
class Translations$licenses$en {
	Translations$licenses$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Related Packages'
	String get relatedPackages => 'Related Packages';

	/// en: 'License'
	String get license => 'License';

	/// en: 'License ${number}'
	String licenseNumber({required Object number}) => 'License ${number}';

	/// en: '${count} licenses'
	String licensesCount({required Object count}) => '${count} licenses';
}

// Path: navigation
class Translations$navigation$en {
	Translations$navigation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Libraries'
	String get libraries => 'Libraries';

	/// en: 'Downloads'
	String get downloads => 'Downloads';

	/// en: 'Live TV'
	String get liveTv => 'Live TV';

	/// en: 'Explore'
	String get explore => 'Explore';
}

// Path: explore
class Translations$explore$en {
	Translations$explore$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations
	late final Translations$explore$mdblistShelves$en mdblistShelves = Translations$explore$mdblistShelves$en.internal(_root);

	/// en: 'Explore'
	String get title => 'Explore';

	/// en: 'Select source'
	String get selectSource => 'Select source';

	late final Translations$explore$rows$en rows = Translations$explore$rows$en.internal(_root);
	late final Translations$explore$status$en status = Translations$explore$status$en.internal(_root);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} episode} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} episodes}'
	String episodeCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} episode',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} episodes',
	);

	/// en: 'Cast'
	String get cast => 'Cast';

	/// en: 'Characters'
	String get characters => 'Characters';

	/// en: 'Add to Watchlist'
	String get addToWatchlist => 'Add to Watchlist';

	/// en: 'Remove from Watchlist'
	String get removeFromWatchlist => 'Remove from Watchlist';

	/// en: 'Added to watchlist'
	String get addedToWatchlist => 'Added to watchlist';

	/// en: 'Removed from watchlist'
	String get removedFromWatchlist => 'Removed from watchlist';

	/// en: 'Couldn't update watchlist'
	String get watchlistUpdateFailed => 'Couldn\'t update watchlist';

	/// en: 'Couldn't match this item to a watchlist'
	String get watchlistNoMatch => 'Couldn\'t match this item to a watchlist';

	/// en: 'Not in your library'
	String get notInLibrary => 'Not in your library';

	/// en: 'In these libraries'
	String get inTheseLibraries => 'In these libraries';

	/// en: 'Checking your library...'
	String get checkingLibrary => 'Checking your library...';

	/// en: '(one) {Couldn't check ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} server} (other) {Couldn't check ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} servers}'
	String libraryCheckFailed({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Couldn\'t check ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} server',
		other: 'Couldn\'t check ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} servers',
	);

	/// en: 'Nothing here yet'
	String get emptyTitle => 'Nothing here yet';

	/// en: 'Rows from ${source} will appear here once they have content.'
	String emptyMessage({required Object source}) => 'Rows from ${source} will appear here once they have content.';

	/// en: 'Search ${source}'
	String searchHint({required Object source}) => 'Search ${source}';

	/// en: 'No results for "${query}"'
	String searchEmpty({required Object query}) => 'No results for "${query}"';

	/// en: 'Search for movies and shows on ${source}.'
	String searchPrompt({required Object source}) => 'Search for movies and shows on ${source}.';

	/// en: 'Search failed. Check your connection and try again.'
	String get searchFailed => 'Search failed. Check your connection and try again.';

	late final Translations$explore$badge$en badge = Translations$explore$badge$en.internal(_root);
	late final Translations$explore$stats$en stats = Translations$explore$stats$en.internal(_root);
	late final Translations$explore$season$en season = Translations$explore$season$en.internal(_root);
	late final Translations$explore$format$en format = Translations$explore$format$en.internal(_root);
	late final Translations$explore$sourceMaterial$en sourceMaterial = Translations$explore$sourceMaterial$en.internal(_root);
	late final Translations$explore$creditRole$en creditRole = Translations$explore$creditRole$en.internal(_root);
	late final Translations$explore$relation$en relation = Translations$explore$relation$en.internal(_root);

	/// en: 'Airs ${day} at ${time}'
	String broadcast({required Object day, required Object time}) => 'Airs ${day} at ${time}';

	/// en: 'Airs ${day} at ${time} ${timezone}'
	String broadcastWithZone({required Object day, required Object time, required Object timezone}) => 'Airs ${day} at ${time} ${timezone}';

	late final Translations$explore$detail$en detail = Translations$explore$detail$en.internal(_root);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} result} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} results}'
	String totalResults({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} result',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} results',
	);
}

// Path: liveTv
class Translations$liveTv$en {
	Translations$liveTv$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Live TV'
	String get title => 'Live TV';

	/// en: 'Guide'
	String get guide => 'Guide';

	/// en: 'No channels available'
	String get noChannels => 'No channels available';

	/// en: 'No DVR configured on any server'
	String get noDvr => 'No DVR configured on any server';

	/// en: 'Live TV server is not available.'
	String get serverUnavailable => 'Live TV server is not available.';

	/// en: 'Live TV server is not connected.'
	String get serverNotConnected => 'Live TV server is not connected.';

	/// en: 'No program data available'
	String get noPrograms => 'No program data available';

	/// en: 'Live stream failed'
	String get liveStreamFailed => 'Live stream failed';

	/// en: 'Unknown Program'
	String get unknownProgram => 'Unknown Program';

	/// en: 'Live program (playback may be outside this program)'
	String get timelineLiveProgram => 'Live program (playback may be outside this program)';

	/// en: 'Buffer timeline'
	String get timelineBuffer => 'Buffer timeline';

	/// en: 'Timeline unavailable'
	String get timelineUnavailable => 'Timeline unavailable';

	/// en: 'Estimated playback'
	String get timelineEstimated => 'Estimated playback';

	/// en: 'Pending seek'
	String get timelinePending => 'Pending seek';

	/// en: 'Schedule may be outdated'
	String get timelineStale => 'Schedule may be outdated';

	/// en: 'Unknown'
	String get unknownHub => 'Unknown';

	/// en: 'Unknown error'
	String get unknownError => 'Unknown error';

	/// en: 'Channel ${number}'
	String channelNumber({required Object number}) => 'Channel ${number}';

	/// en: 'Unknown channel'
	String get unknownChannel => 'Unknown channel';

	/// en: 'LIVE'
	String get live => 'LIVE';

	/// en: 'NEW'
	String get premiereBadge => 'NEW';

	/// en: 'Reload Guide'
	String get reloadGuide => 'Reload Guide';

	/// en: 'Search Guide'
	String get searchGuide => 'Search Guide';

	/// en: 'Search channels & programs'
	String get searchHint => 'Search channels & programs';

	/// en: 'No matches for "${query}"'
	String searchNoResults({required Object query}) => 'No matches for "${query}"';

	/// en: 'Channels'
	String get channelsSection => 'Channels';

	/// en: 'Programs'
	String get programsSection => 'Programs';

	/// en: 'Now'
	String get now => 'Now';

	/// en: 'Today'
	String get today => 'Today';

	/// en: 'Tomorrow'
	String get tomorrow => 'Tomorrow';

	/// en: 'Midnight'
	String get midnight => 'Midnight';

	/// en: 'Overnight'
	String get overnight => 'Overnight';

	/// en: 'Morning'
	String get morning => 'Morning';

	/// en: 'Daytime'
	String get daytime => 'Daytime';

	/// en: 'Evening'
	String get evening => 'Evening';

	/// en: 'Late Night'
	String get lateNight => 'Late Night';

	/// en: 'What's On'
	String get whatsOn => 'What\'s On';

	/// en: 'Watch Channel'
	String get watchChannel => 'Watch Channel';

	/// en: 'Favorites'
	String get favorites => 'Favorites';

	/// en: 'Reorder Favorites'
	String get reorderFavorites => 'Reorder Favorites';

	/// en: 'No favorite channels'
	String get noFavoriteChannels => 'No favorite channels';

	/// en: 'Show all channels, then long-press a channel to add it to your favorites.'
	String get noFavoriteChannelsHint => 'Show all channels, then long-press a channel to add it to your favorites.';

	/// en: 'Show All Channels'
	String get showAllChannels => 'Show All Channels';

	/// en: 'Could not load favorites. Check your connection and try again.'
	String get favoritesLoadFailed => 'Could not load favorites. Check your connection and try again.';

	/// en: 'Could not update favorites. Check your connection and try again.'
	String get favoritesUpdateFailed => 'Could not update favorites. Check your connection and try again.';

	/// en: 'Join Session in Progress'
	String get joinSession => 'Join Session in Progress';

	/// en: 'Watch from start (${minutes} min ago)'
	String watchFromStart({required Object minutes}) => 'Watch from start (${minutes} min ago)';

	/// en: 'Watch Live'
	String get watchLive => 'Watch Live';

	/// en: 'Go to Live'
	String get goToLive => 'Go to Live';

	/// en: 'Record'
	String get record => 'Record';

	/// en: 'Record Episode'
	String get recordEpisode => 'Record Episode';

	/// en: 'Record Series'
	String get recordSeries => 'Record Series';

	/// en: 'Record Options'
	String get recordOptions => 'Record Options';

	/// en: 'Save to'
	String get saveTo => 'Save to';

	/// en: 'Recordings'
	String get recordings => 'Recordings';

	/// en: 'Scheduled'
	String get scheduledRecordings => 'Scheduled';

	/// en: 'Recording Rules'
	String get recordingRules => 'Recording Rules';

	/// en: 'Nothing scheduled to record'
	String get noScheduledRecordings => 'Nothing scheduled to record';

	/// en: 'Manage recording'
	String get manageRecording => 'Manage recording';

	/// en: 'Cancel recording'
	String get cancelRecording => 'Cancel recording';

	/// en: 'Cancel this recording?'
	String get cancelRecordingTitle => 'Cancel this recording?';

	/// en: '${title} will no longer be recorded.'
	String cancelRecordingMessage({required Object title}) => '${title} will no longer be recorded.';

	/// en: 'Delete rule'
	String get deleteRule => 'Delete rule';

	/// en: 'Delete recording rule?'
	String get deleteRuleTitle => 'Delete recording rule?';

	/// en: 'Future episodes of ${title} will not be recorded.'
	String deleteRuleMessage({required Object title}) => 'Future episodes of ${title} will not be recorded.';

	/// en: 'Recording scheduled'
	String get recordingScheduled => 'Recording scheduled';

	/// en: 'This program is already scheduled'
	String get alreadyScheduled => 'This program is already scheduled';

	/// en: 'DVR settings require an admin account'
	String get dvrAdminRequired => 'DVR settings require an admin account';

	/// en: 'Couldn't schedule recording'
	String get recordingFailed => 'Couldn\'t schedule recording';

	/// en: 'Couldn't determine recording library'
	String get recordingTargetMissing => 'Couldn\'t determine recording library';

	/// en: 'Recording not available for this program'
	String get recordNotAvailable => 'Recording not available for this program';

	/// en: 'Recording canceled'
	String get recordingCancelled => 'Recording canceled';

	/// en: 'Recording rule deleted'
	String get recordingRuleDeleted => 'Recording rule deleted';

	/// en: 'Re-evaluate rules'
	String get processRecordingRules => 'Re-evaluate rules';

	/// en: 'Recording now'
	String get recordingInProgress => 'Recording now';

	/// en: '${count} scheduled'
	String recordingsCount({required Object count}) => '${count} scheduled';

	/// en: 'Edit rule'
	String get editRule => 'Edit rule';

	/// en: 'Edit'
	String get editRuleAction => 'Edit';

	/// en: 'Recording rule updated'
	String get recordingRuleUpdated => 'Recording rule updated';

	/// en: 'Guide refresh requested'
	String get guideReloadRequested => 'Guide refresh requested';

	/// en: 'Couldn't refresh the guide'
	String get guideReloadFailed => 'Couldn\'t refresh the guide';

	/// en: 'Rule re-evaluation requested'
	String get rulesProcessRequested => 'Rule re-evaluation requested';

	/// en: 'Couldn't re-evaluate recording rules'
	String get rulesProcessFailed => 'Couldn\'t re-evaluate recording rules';

	/// en: 'Record show'
	String get recordShow => 'Record show';

	late final Translations$liveTv$recordSettings$en recordSettings = Translations$liveTv$recordSettings$en.internal(_root);

	/// en: 'Starting in ${minutes} min'
	String startingInMinutes({required Object minutes}) => 'Starting in ${minutes} min';

	/// en: '${day} at ${time}'
	String dayAtTime({required Object day, required Object time}) => '${day} at ${time}';

	/// en: '${product} returned invalid Live TV playback data'
	String invalidPlaybackData({required Object product}) => '${product} returned invalid Live TV playback data';

	/// en: 'Could not start the live channel'
	String get failedToStartChannel => 'Could not start the live channel';

	/// en: 'Could not build the stream URL'
	String get failedToBuildStreamUrl => 'Could not build the stream URL';

	/// en: 'Couldn't start the channel: ${reason}'
	String playbackStartFailed({required Object reason}) => 'Couldn\'t start the channel: ${reason}';

	/// en: 'Couldn't switch channel: ${reason}'
	String channelSwitchFailed({required Object reason}) => 'Couldn\'t switch channel: ${reason}';
}

// Path: collections
class Translations$collections$en {
	Translations$collections$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Collections'
	String get title => 'Collections';

	/// en: 'Collection'
	String get collection => 'Collection';

	/// en: 'Collection is empty'
	String get empty => 'Collection is empty';

	/// en: 'Delete Collection'
	String get deleteCollection => 'Delete Collection';

	/// en: 'Delete "${title}"? This can't be undone.'
	String deleteConfirm({required Object title}) => 'Delete "${title}"? This can\'t be undone.';

	/// en: 'Collection deleted'
	String get deleted => 'Collection deleted';

	/// en: 'Failed to delete collection'
	String get deleteFailed => 'Failed to delete collection';

	/// en: 'Failed to delete collection: ${error}'
	String deleteFailedWithError({required Object error}) => 'Failed to delete collection: ${error}';

	/// en: 'Select Collection'
	String get selectCollection => 'Select Collection';

	/// en: 'Collection Name'
	String get collectionName => 'Collection Name';

	/// en: 'Enter collection name'
	String get enterCollectionName => 'Enter collection name';

	/// en: 'Added to collection'
	String get addedToCollection => 'Added to collection';

	/// en: 'Failed to add to collection'
	String get errorAddingToCollection => 'Failed to add to collection';

	/// en: 'Collection created'
	String get created => 'Collection created';

	/// en: 'Remove from collection'
	String get removeFromCollection => 'Remove from collection';

	/// en: 'Remove "${title}" from this collection?'
	String removeFromCollectionConfirm({required Object title}) => 'Remove "${title}" from this collection?';

	/// en: 'Removed from collection'
	String get removedFromCollection => 'Removed from collection';

	/// en: 'Failed to remove from collection'
	String get removeFromCollectionFailed => 'Failed to remove from collection';

	/// en: 'Error removing from collection: ${error}'
	String removeFromCollectionError({required Object error}) => 'Error removing from collection: ${error}';

	/// en: 'Search collections...'
	String get searchCollections => 'Search collections...';
}

// Path: playlists
class Translations$playlists$en {
	Translations$playlists$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Playlists'
	String get title => 'Playlists';

	/// en: 'Playlist'
	String get playlist => 'Playlist';

	/// en: 'No playlists found'
	String get noPlaylists => 'No playlists found';

	/// en: 'Create Playlist'
	String get create => 'Create Playlist';

	/// en: 'Playlist Name'
	String get playlistName => 'Playlist Name';

	/// en: 'Enter playlist name'
	String get enterPlaylistName => 'Enter playlist name';

	/// en: 'Delete Playlist'
	String get delete => 'Delete Playlist';

	/// en: 'Remove from Playlist'
	String get removeItem => 'Remove from Playlist';

	/// en: 'Smart Playlist'
	String get smartPlaylist => 'Smart Playlist';

	/// en: '(one) {${count: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} item} (other) {${count: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} items}'
	String itemCount({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} item',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} items',
	);

	/// en: 'This playlist is empty'
	String get emptyPlaylist => 'This playlist is empty';

	/// en: 'Delete Playlist?'
	String get deleteConfirm => 'Delete Playlist?';

	/// en: 'Are you sure you want to delete "${name}"?'
	String deleteMessage({required Object name}) => 'Are you sure you want to delete "${name}"?';

	/// en: 'Playlist created'
	String get created => 'Playlist created';

	/// en: 'Playlist deleted'
	String get deleted => 'Playlist deleted';

	/// en: 'Added to playlist'
	String get itemAdded => 'Added to playlist';

	/// en: 'Removed from playlist'
	String get itemRemoved => 'Removed from playlist';

	/// en: 'Select Playlist'
	String get selectPlaylist => 'Select Playlist';

	/// en: 'Search playlists...'
	String get searchPlaylists => 'Search playlists...';

	/// en: 'Failed to create playlist'
	String get errorCreating => 'Failed to create playlist';

	/// en: 'Failed to delete playlist'
	String get errorDeleting => 'Failed to delete playlist';

	/// en: 'Failed to load playlists'
	String get errorLoading => 'Failed to load playlists';

	/// en: 'Failed to add to playlist'
	String get errorAdding => 'Failed to add to playlist';

	/// en: 'Failed to reorder playlist item'
	String get errorReordering => 'Failed to reorder playlist item';

	/// en: 'Failed to remove from playlist'
	String get errorRemoving => 'Failed to remove from playlist';
}

// Path: music
class Translations$music$en {
	Translations$music$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Go to album'
	String get goToAlbum => 'Go to album';

	/// en: 'Go to artist'
	String get goToArtist => 'Go to artist';

	/// en: 'Instant Mix'
	String get instantMix => 'Instant Mix';

	/// en: 'Play next'
	String get playNext => 'Play next';

	/// en: 'Add to queue'
	String get addToQueue => 'Add to queue';

	/// en: 'Disc ${n}'
	String discNumber({required Object n}) => 'Disc ${n}';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} track} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} tracks}'
	String trackCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} track',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} tracks',
	);

	/// en: 'Now Playing'
	String get nowPlaying => 'Now Playing';

	/// en: 'Playing from ${title}'
	String playingFrom({required Object title}) => 'Playing from ${title}';

	/// en: 'Queue'
	String get queue => 'Queue';

	/// en: 'Clear queue'
	String get clearQueue => 'Clear queue';

	/// en: 'Lyrics'
	String get lyrics => 'Lyrics';

	/// en: 'Visualizer'
	String get visualizer => 'Visualizer';

	/// en: 'Reading track analysis…'
	String get visualizerProfileLoading => 'Reading track analysis…';

	/// en: 'Ambient motion'
	String get visualizerAmbientMotion => 'Ambient motion';

	/// en: 'Plex loudness'
	String get visualizerPlexLoudness => 'Plex loudness';

	/// en: 'Live audio analysis'
	String get visualizerLiveAudio => 'Live audio analysis';

	/// en: 'Previous visual style'
	String get visualizerPreviousPreset => 'Previous visual style';

	/// en: 'Next visual style'
	String get visualizerNextPreset => 'Next visual style';

	/// en: 'Aurora'
	String get visualizerPresetAurora => 'Aurora';

	/// en: 'Bloom'
	String get visualizerPresetBloom => 'Bloom';

	/// en: 'Orbitals'
	String get visualizerPresetOrbitals => 'Orbitals';

	/// en: 'Prism'
	String get visualizerPresetPrism => 'Prism';

	/// en: 'Tunnel'
	String get visualizerPresetTunnel => 'Tunnel';

	/// en: 'Track map'
	String get visualizerPresetTrackMap => 'Track map';

	/// en: 'No lyrics available'
	String get noLyrics => 'No lyrics available';

	/// en: 'Sleep timer'
	String get sleepTimer => 'Sleep timer';

	/// en: 'End of track'
	String get sleepTimerEndOfTrack => 'End of track';

	/// en: '(other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minutes} (one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minute}'
	String sleepTimerMinutes({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minutes',
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minute',
	);

	/// en: 'Stop playback'
	String get stopPlayback => 'Stop playback';

	/// en: 'Previous track'
	String get previousTrack => 'Previous track';

	/// en: 'Next track'
	String get nextTrack => 'Next track';

	/// en: 'Repeat'
	String get repeat => 'Repeat';

	/// en: 'Repeat all'
	String get repeatAll => 'Repeat all';

	/// en: 'Repeat one'
	String get repeatOne => 'Repeat one';

	/// en: 'No server is available for an instant mix'
	String get instantMixNoServer => 'No server is available for an instant mix';

	/// en: 'Failed to load the instant mix'
	String get instantMixFailed => 'Failed to load the instant mix';

	/// en: 'The instant mix came back with no tracks'
	String get instantMixEmpty => 'The instant mix came back with no tracks';

	/// en: 'No audio URL is available for ${track}'
	String noAudioUrl({required Object track}) => 'No audio URL is available for ${track}';

	late final Translations$music$discography$en discography = Translations$music$discography$en.internal(_root);

	/// en: 'Back To'
	String get backTo => 'Back To';

	/// en: 'Up Next'
	String get upNext => 'Up Next';
}

// Path: watchTogether
class Translations$watchTogether$en {
	Translations$watchTogether$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Watch Together'
	String get title => 'Watch Together';

	/// en: 'Watch content in sync with friends and family'
	String get description => 'Watch content in sync with friends and family';

	/// en: 'Create Room'
	String get createRoom => 'Create Room';

	/// en: 'Creating room...'
	String get creatingRoom => 'Creating room...';

	/// en: 'Join Room'
	String get joinRoom => 'Join Room';

	/// en: 'Joining room...'
	String get joiningRoom => 'Joining room...';

	/// en: 'Connecting...'
	String get connecting => 'Connecting...';

	/// en: 'Rooms use the public Open Watch Party relays.'
	String get relayPublic => 'Rooms use the public Open Watch Party relays.';

	/// en: 'Rooms use your relay at ${url}.'
	String relayCustom({required Object url}) => 'Rooms use your relay at ${url}.';

	/// en: 'Recent Rooms'
	String get recentRooms => 'Recent Rooms';

	/// en: 'Room actions'
	String get roomActions => 'Room actions';

	/// en: 'Rename Room'
	String get renameRoom => 'Rename Room';

	/// en: 'Remove'
	String get removeRoom => 'Remove';

	/// en: 'Enter the 6-character code from the host.'
	String get enterRoomCode => 'Enter the 6-character code from the host.';

	/// en: 'Room Code'
	String get roomCode => 'Room Code';

	/// en: 'Paste'
	String get paste => 'Paste';

	/// en: 'The clipboard doesn't contain a room code'
	String get noCodeInClipboard => 'The clipboard doesn\'t contain a room code';

	/// en: 'Copy Code'
	String get copyCode => 'Copy Code';

	/// en: 'Room code copied'
	String get codeCopied => 'Room code copied';

	/// en: 'Share Invite'
	String get shareInvite => 'Share Invite';

	/// en: 'Invite copied. Paste it into a message.'
	String get inviteCopied => 'Invite copied. Paste it into a message.';

	/// en: 'Join my Watch Together room in Pleazyng: open Watch Together, choose Join Room and enter ${code}.'
	String inviteMessage({required Object code}) => 'Join my Watch Together room in Pleazyng: open Watch Together, choose Join Room and enter ${code}.';

	/// en: 'Open Watch Together session controls'
	String get openSessionControls => 'Open Watch Together session controls';

	/// en: 'Reconnecting...'
	String get reconnecting => 'Reconnecting...';

	/// en: 'The connection dropped. You rejoin the room automatically.'
	String get reconnectingDescription => 'The connection dropped. You rejoin the room automatically.';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Disconnected'
	String get disconnected => 'Disconnected';

	/// en: 'You are the host'
	String get youAreHost => 'You are the host';

	/// en: 'Hosted by ${name}'
	String hostedBy({required Object name}) => 'Hosted by ${name}';

	/// en: 'Host controls playback'
	String get hostControlsPlayback => 'Host controls playback';

	/// en: 'Anyone can control playback'
	String get anyoneCanControl => 'Anyone can control playback';

	/// en: 'Room locked'
	String get roomLocked => 'Room locked';

	/// en: 'Now Playing'
	String get nowPlaying => 'Now Playing';

	/// en: 'Nothing playing'
	String get nothingPlaying => 'Nothing playing';

	/// en: 'Play something from any library to share it with the room.'
	String get nothingPlayingHost => 'Play something from any library to share it with the room.';

	/// en: 'When the host plays something, it opens here.'
	String get nothingPlayingGuest => 'When the host plays something, it opens here.';

	/// en: 'This video has no catalogue match, so only people with access to the same server can play it.'
	String get notShareable => 'This video has no catalogue match, so only people with access to the same server can play it.';

	/// en: 'Looking for this video in your libraries...'
	String get searching => 'Looking for this video in your libraries...';

	/// en: 'Your copy'
	String get yourCopy => 'Your copy';

	/// en: 'You're sharing your copy'
	String get sharingYourCopy => 'You\'re sharing your copy';

	/// en: 'Playing your copy, ${difference}'
	String playingOtherLength({required Object difference}) => 'Playing your copy, ${difference}';

	/// en: 'Your Copy Is a Different Length'
	String get mismatchTitle => 'Your Copy Is a Different Length';

	/// en: 'Your closest copy is ${difference} than the room's video. It may be another cut or version.'
	String mismatchDescription({required Object difference}) => 'Your closest copy is ${difference} than the room\'s video. It may be another cut or version.';

	/// en: 'Play Anyway'
	String get playAnyway => 'Play Anyway';

	/// en: 'Choose Another Copy'
	String get chooseAnotherCopy => 'Choose Another Copy';

	/// en: 'Don't Play'
	String get dontPlay => 'Don\'t Play';

	/// en: 'You don't have this video'
	String get unavailableTitle => 'You don\'t have this video';

	/// en: 'Pleazyng couldn't find it in your libraries. Pick a copy yourself or search again.'
	String get unavailableDescription => 'Pleazyng couldn\'t find it in your libraries. Pick a copy yourself or search again.';

	/// en: 'Choose a Copy'
	String get chooseCopy => 'Choose a Copy';

	/// en: 'Search Again'
	String get searchAgain => 'Search Again';

	/// en: 'No copies found in your libraries.'
	String get noCandidates => 'No copies found in your libraries.';

	/// en: 'Couldn't play this copy for the room'
	String get choiceFailed => 'Couldn\'t play this copy for the room';

	/// en: '${duration} longer'
	String lengthLonger({required Object duration}) => '${duration} longer';

	/// en: '${duration} shorter'
	String lengthShorter({required Object duration}) => '${duration} shorter';

	/// en: 'Same length'
	String get lengthSame => 'Same length';

	/// en: 'Length unknown'
	String get lengthUnknown => 'Length unknown';

	/// en: 'Join Current Playback'
	String get joinCurrentPlayback => 'Join Current Playback';

	/// en: 'Jump back into what the host is currently watching'
	String get joinCurrentPlaybackDescription => 'Jump back into what the host is currently watching';

	/// en: 'Stop Video for Everyone'
	String get stopMedia => 'Stop Video for Everyone';

	/// en: 'Sync Offset'
	String get syncOffset => 'Sync Offset';

	/// en: 'Shift your video if it runs ahead of or behind the room.'
	String get syncOffsetDescription => 'Shift your video if it runs ahead of or behind the room.';

	/// en: 'Your copy is ${difference} than the room's video.'
	String offsetHint({required Object difference}) => 'Your copy is ${difference} than the room\'s video.';

	/// en: 'Use ${offset}'
	String applyDifference({required Object offset}) => 'Use ${offset}';

	/// en: '-1 s'
	String get offsetMinusSecond => '-1 s';

	/// en: '-100 ms'
	String get offsetMinusTenth => '-100 ms';

	/// en: '+100 ms'
	String get offsetPlusTenth => '+100 ms';

	/// en: '+1 s'
	String get offsetPlusSecond => '+1 s';

	/// en: 'Participants'
	String get participants => 'Participants';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} participant} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} participants}'
	String participantCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} participant',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} participants',
	);

	/// en: 'HOST'
	String get hostBadge => 'HOST';

	/// en: '${name} (You)'
	String nameYou({required Object name}) => '${name} (You)';

	/// en: 'Idle'
	String get playerIdle => 'Idle';

	/// en: 'Loading'
	String get playerLoading => 'Loading';

	/// en: 'Ready'
	String get playerReady => 'Ready';

	/// en: 'Buffering'
	String get playerBuffering => 'Buffering';

	/// en: 'Searching'
	String get matchSearching => 'Searching';

	/// en: 'Has the video'
	String get matchMatched => 'Has the video';

	/// en: 'Different length'
	String get matchMismatched => 'Different length';

	/// en: 'Doesn't have the video'
	String get matchUnavailable => 'Doesn\'t have the video';

	/// en: 'Offset ${offset}'
	String participantOffset({required Object offset}) => 'Offset ${offset}';

	/// en: 'Make host'
	String get makeHost => 'Make host';

	/// en: 'Transfer host?'
	String get makeHostQuestion => 'Transfer host?';

	/// en: '${name} will control playback and drive the session for everyone.'
	String makeHostConfirm({required Object name}) => '${name} will control playback and drive the session for everyone.';

	/// en: 'Transfer'
	String get transfer => 'Transfer';

	/// en: 'Remove from Room'
	String get removeParticipant => 'Remove from Room';

	/// en: 'Remove ${name}?'
	String removeParticipantQuestion({required Object name}) => 'Remove ${name}?';

	/// en: '${name} leaves the room. They can join again with the code unless you lock the room.'
	String removeParticipantConfirm({required Object name}) => '${name} leaves the room. They can join again with the code unless you lock the room.';

	/// en: 'Remove'
	String get remove => 'Remove';

	/// en: 'Room Settings'
	String get roomSettings => 'Room Settings';

	/// en: 'Let Everyone Control Playback'
	String get letEveryoneControl => 'Let Everyone Control Playback';

	/// en: 'Lock Room'
	String get lockRoom => 'Lock Room';

	/// en: 'Nobody new can join'
	String get lockRoomDescription => 'Nobody new can join';

	/// en: 'Leave Room'
	String get leaveRoom => 'Leave Room';

	/// en: 'Leave Room?'
	String get leaveRoomQuestion => 'Leave Room?';

	/// en: 'You can join again with the room code.'
	String get leaveRoomConfirm => 'You can join again with the room code.';

	/// en: 'Leave'
	String get leave => 'Leave';

	/// en: 'End Room'
	String get endRoom => 'End Room';

	/// en: 'End Room?'
	String get endRoomQuestion => 'End Room?';

	/// en: 'This ends the room for everyone.'
	String get endRoomConfirm => 'This ends the room for everyone.';

	/// en: 'End'
	String get end => 'End';

	/// en: 'Playback didn't start'
	String get playBlockedTitle => 'Playback didn\'t start';

	/// en: 'Press play to start watching with the room.'
	String get playBlockedDescription => 'Press play to start watching with the room.';

	late final Translations$watchTogether$notices$en notices = Translations$watchTogether$notices$en.internal(_root);
	late final Translations$watchTogether$ended$en ended = Translations$watchTogether$ended$en.internal(_root);
	late final Translations$watchTogether$errors$en errors = Translations$watchTogether$errors$en.internal(_root);

	/// en: 'Episode ${number}'
	String untitledEpisode({required Object number}) => 'Episode ${number}';
}

// Path: downloads
class Translations$downloads$en {
	Translations$downloads$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Downloads'
	String get title => 'Downloads';

	/// en: 'Manage'
	String get manage => 'Manage';

	/// en: 'TV Shows'
	String get tvShows => 'TV Shows';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'Music'
	String get music => 'Music';

	/// en: '${count} tracks queued for download'
	String tracksQueued({required Object count}) => '${count} tracks queued for download';

	/// en: 'No downloads yet'
	String get noDownloads => 'No downloads yet';

	/// en: 'Downloaded content will appear here for offline viewing'
	String get noDownloadsDescription => 'Downloaded content will appear here for offline viewing';

	/// en: 'Download'
	String get downloadNow => 'Download';

	/// en: 'Delete download'
	String get deleteDownload => 'Delete download';

	/// en: 'Retry download'
	String get retryDownload => 'Retry download';

	/// en: 'Download queued'
	String get downloadQueued => 'Download queued';

	/// en: 'Download resumed'
	String get downloadResumed => 'Download resumed';

	/// en: 'Server error: file may exceed the remote bitrate limit'
	String get serverErrorBitrate => 'Server error: file may exceed the remote bitrate limit';

	/// en: 'Downloads stopped to protect available storage. Free some space or choose another download location, then retry.'
	String get storageFull => 'Downloads stopped to protect available storage. Free some space or choose another download location, then retry.';

	/// en: 'Downloads stopped because available storage could not be checked. Check the download location, then retry.'
	String get storageUnavailable => 'Downloads stopped because available storage could not be checked. Check the download location, then retry.';

	/// en: '${count} episodes queued for download'
	String episodesQueued({required Object count}) => '${count} episodes queued for download';

	/// en: 'Download deleted'
	String get downloadDeleted => 'Download deleted';

	/// en: 'Delete "${title}" from this device?'
	String deleteConfirm({required Object title}) => 'Delete "${title}" from this device?';

	/// en: 'Delete downloads'
	String get deleteCollectionDownloads => 'Delete downloads';

	/// en: 'Delete every download in "${title}" from this device?'
	String deleteCollectionDownloadsConfirm({required Object title}) => 'Delete every download in "${title}" from this device?';

	/// en: 'Downloads deleted'
	String get collectionDownloadsDeleted => 'Downloads deleted';

	/// en: 'Canceled Download'
	String get cancelledDownloadTitle => 'Canceled Download';

	/// en: 'This download was canceled. What would you like to do?'
	String get cancelledDownloadMessage => 'This download was canceled. What would you like to do?';

	/// en: 'All episodes already downloaded'
	String get allEpisodesAlreadyDownloaded => 'All episodes already downloaded';

	/// en: 'Resume download'
	String get resumeDownload => 'Resume download';

	/// en: 'Canceled download'
	String get cancelledDownload => 'Canceled download';

	/// en: '${file} (syncing ${status})'
	String syncingFile({required Object file, required Object status}) => '${file} (syncing ${status})';

	/// en: 'Downloaded ${file} - Click to complete'
	String downloadedFileClickToComplete({required Object file}) => 'Downloaded ${file} - Click to complete';

	/// en: 'Partially downloaded - Click to complete'
	String get partialDownloadClickToComplete => 'Partially downloaded - Click to complete';

	/// en: 'Deleting...'
	String get deleting => 'Deleting...';

	/// en: 'Deleting ${title}... (${current} of ${total})'
	String deletingWithProgress({required Object title, required Object current, required Object total}) => 'Deleting ${title}... (${current} of ${total})';

	/// en: 'Queued'
	String get queuedTooltip => 'Queued';

	/// en: 'Queued ${files}'
	String queuedFilesTooltip({required Object files}) => 'Queued ${files}';

	/// en: 'Downloading...'
	String get downloadingTooltip => 'Downloading...';

	/// en: 'Downloading ${files}'
	String downloadingFilesTooltip({required Object files}) => 'Downloading ${files}';

	/// en: 'No downloads'
	String get noDownloadsTree => 'No downloads';

	/// en: 'Pause all'
	String get pauseAll => 'Pause all';

	/// en: 'Resume all'
	String get resumeAll => 'Resume all';

	/// en: 'Retry all'
	String get retryAll => 'Retry all';

	/// en: 'Retry failed downloads'
	String get retryFailed => 'Retry failed downloads';

	/// en: 'Delete all'
	String get deleteAll => 'Delete all';

	/// en: 'Select Version'
	String get selectVersion => 'Select Version';

	/// en: 'All episodes'
	String get allEpisodes => 'All episodes';

	/// en: 'Unwatched only'
	String get unwatchedOnly => 'Unwatched only';

	/// en: 'Next ${count} unwatched'
	String nextNUnwatched({required Object count}) => 'Next ${count} unwatched';

	/// en: 'Custom amount...'
	String get customAmount => 'Custom amount...';

	/// en: 'Custom amount (any)...'
	String get customAmountAny => 'Custom amount (any)...';

	/// en: 'Random episodes'
	String get randomEpisodes => 'Random episodes';

	/// en: 'Include Specials'
	String get includeSpecials => 'Include Specials';

	/// en: 'How many episodes?'
	String get howManyEpisodes => 'How many episodes?';

	/// en: 'Enter a valid episode count.'
	String get invalidEpisodeCount => 'Enter a valid episode count.';

	/// en: 'Keep synced'
	String get keepSynced => 'Keep synced';

	/// en: 'Download once'
	String get downloadOnce => 'Download once';

	/// en: 'Keep ${count} unwatched'
	String keepNUnwatched({required Object count}) => 'Keep ${count} unwatched';

	/// en: 'Edit sync rule'
	String get editSyncRule => 'Edit sync rule';

	/// en: 'Remove sync rule'
	String get removeSyncRule => 'Remove sync rule';

	/// en: 'Stop syncing "${title}"? Downloaded episodes will be kept.'
	String removeSyncRuleConfirm({required Object title}) => 'Stop syncing "${title}"? Downloaded episodes will be kept.';

	/// en: 'Stop syncing "${title}"?'
	String removeListSyncRuleConfirm({required Object title}) => 'Stop syncing "${title}"?';

	/// en: 'Also delete associated downloads'
	String get deleteSyncRuleDownloads => 'Also delete associated downloads';

	/// en: 'Downloads used by another sync rule or profile will be kept.'
	String get deleteSyncRuleDownloadsDescription => 'Downloads used by another sync rule or profile will be kept.';

	/// en: 'Sync rule created — keeping ${count} unwatched episodes'
	String syncRuleCreated({required Object count}) => 'Sync rule created — keeping ${count} unwatched episodes';

	/// en: 'Sync rule updated'
	String get syncRuleUpdated => 'Sync rule updated';

	/// en: 'Sync rule removed'
	String get syncRuleRemoved => 'Sync rule removed';

	/// en: 'Sync rule and associated downloads removed'
	String get syncRuleAndDownloadsRemoved => 'Sync rule and associated downloads removed';

	/// en: 'Sync rules are currently updating. Try again in a moment.'
	String get syncRuleCleanupBusy => 'Sync rules are currently updating. Try again in a moment.';

	/// en: 'Associated downloads could not be identified safely. Reconnect the server and try again, or remove the rule without deleting downloads.'
	String get syncRuleCleanupUnavailable => 'Associated downloads could not be identified safely. Reconnect the server and try again, or remove the rule without deleting downloads.';

	/// en: 'Synced ${count} new episodes for ${title}'
	String syncedNewEpisodes({required Object count, required Object title}) => 'Synced ${count} new episodes for ${title}';

	/// en: 'Sync now'
	String get syncNow => 'Sync now';

	/// en: 'Downloads are up to date'
	String get downloadsUpToDate => 'Downloads are up to date';

	/// en: 'Sync complete · ${queued} queued, ${removed} removed'
	String syncComplete({required Object queued, required Object removed}) => 'Sync complete · ${queued} queued, ${removed} removed';

	/// en: 'Sync rules'
	String get activeSyncRules => 'Sync rules';

	/// en: 'Review orphaned downloads'
	String get reviewOrphanFiles => 'Review orphaned downloads';

	/// en: 'Review orphaned downloads'
	String get orphanReviewTitle => 'Review orphaned downloads';

	/// en: 'These tagged files are in Pleazyng's default app-managed download folders and have no matching download record or active task. Check the list before deleting them.'
	String get orphanReviewDescription => 'These tagged files are in Pleazyng\'s default app-managed download folders and have no matching download record or active task. Check the list before deleting them.';

	/// en: '${count} files · ${size}'
	String orphanReviewCount({required Object count, required Object size}) => '${count} files · ${size}';

	/// en: 'Delete ${count} files'
	String orphanDeleteFiles({required Object count}) => 'Delete ${count} files';

	/// en: 'No orphaned download files found'
	String get orphanCleanupNone => 'No orphaned download files found';

	/// en: 'Pleazyng could not safely scan the managed downloads folder. No files were deleted.'
	String get orphanCleanupFailed => 'Pleazyng could not safely scan the managed downloads folder. No files were deleted.';

	/// en: 'The download list changed during review. Review the files again before cleaning.'
	String get orphanCleanupChanged => 'The download list changed during review. Review the files again before cleaning.';

	/// en: 'Deleted ${count} orphaned files · ${size} freed'
	String orphanCleanupComplete({required Object count, required Object size}) => 'Deleted ${count} orphaned files · ${size} freed';

	/// en: 'No sync rules'
	String get noSyncRules => 'No sync rules';

	/// en: 'Manage sync'
	String get manageSyncRule => 'Manage sync';

	/// en: 'Episode count'
	String get editEpisodeCount => 'Episode count';

	/// en: 'Sync filter'
	String get editSyncFilter => 'Sync filter';

	/// en: 'Syncing all items'
	String get syncAllItems => 'Syncing all items';

	/// en: 'Syncing unwatched items'
	String get syncUnwatchedItems => 'Syncing unwatched items';

	/// en: 'Server: ${server} • ${status}'
	String syncRuleServerContext({required Object server, required Object status}) => 'Server: ${server} • ${status}';

	/// en: 'Available'
	String get syncRuleAvailable => 'Available';

	/// en: 'Offline'
	String get syncRuleOffline => 'Offline';

	/// en: 'Sign in required'
	String get syncRuleSignInRequired => 'Sign in required';

	/// en: 'Access denied'
	String get syncRuleAccessDenied => 'Access denied';

	/// en: 'Not available for current profile'
	String get syncRuleNotAvailableForProfile => 'Not available for current profile';

	/// en: 'Unknown server'
	String get syncRuleUnknownServer => 'Unknown server';

	/// en: 'Sync rule created'
	String get syncRuleListCreated => 'Sync rule created';

	late final Translations$downloads$backgroundWarning$en backgroundWarning = Translations$downloads$backgroundWarning$en.internal(_root);

	/// en: 'Downloads options'
	String get options => 'Downloads options';

	late final Translations$downloads$groupings$en groupings = Translations$downloads$groupings$en.internal(_root);

	/// en: 'Unknown library'
	String get unknownLibrary => 'Unknown library';

	/// en: 'Unknown Show'
	String get unknownShow => 'Unknown Show';

	/// en: 'Unknown Season'
	String get unknownSeason => 'Unknown Season';

	/// en: 'Unknown Album'
	String get unknownAlbum => 'Unknown Album';

	/// en: '${completed}/${total} completed'
	String completedOfTotal({required Object completed, required Object total}) => '${completed}/${total} completed';

	/// en: 'Storage used: ${size}'
	String storageUsed({required Object size}) => 'Storage used: ${size}';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} download} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} downloads}'
	String downloadCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} download',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} downloads',
	);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} show} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} shows}'
	String showCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} show',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} shows',
	);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} movie} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} movies}'
	String movieCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} movie',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} movies',
	);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} album} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} albums}'
	String albumCount({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} album',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} albums',
	);

	/// en: 'File not found (404)'
	String get errorFileNotFound => 'File not found (404)';

	/// en: 'Download not allowed by the server (403)'
	String get errorDownloadNotAllowed => 'Download not allowed by the server (403)';

	/// en: 'Download failed'
	String get errorDownloadFailed => 'Download failed';

	/// en: 'Download failed: ${reason}'
	String errorDownloadFailedWithReason({required Object reason}) => 'Download failed: ${reason}';

	/// en: 'Converting on server…'
	String get convertingOnServer => 'Converting on server…';

	/// en: 'Converting on server · ${percent}%'
	String convertingOnServerPercent({required Object percent}) => 'Converting on server · ${percent}%';

	/// en: 'Download failed (HTTP ${status})'
	String errorHttpStatus({required Object status}) => 'Download failed (HTTP ${status})';

	/// en: 'Post-processing failed: ${reason}'
	String errorPostProcessing({required Object reason}) => 'Post-processing failed: ${reason}';

	/// en: 'the file could not be saved on this device'
	String get reasonFileNotSaved => 'the file could not be saved on this device';

	/// en: 'the partial download could not be resumed'
	String get reasonCannotResume => 'the partial download could not be resumed';

	/// en: 'this device is out of storage'
	String get reasonDeviceStorageFull => 'this device is out of storage';

	/// en: 'Downloading...'
	String get notificationDownloading => 'Downloading...';

	/// en: 'Download complete'
	String get notificationComplete => 'Download complete';

	/// en: 'Download paused'
	String get notificationPaused => 'Download paused';
}

// Path: shaders
class Translations$shaders$en {
	Translations$shaders$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Shaders'
	String get title => 'Shaders';

	/// en: 'No video enhancement'
	String get noShaderDescription => 'No video enhancement';

	/// en: 'NVIDIA image scaling for sharper video'
	String get nvscalerDescription => 'NVIDIA image scaling for sharper video';

	/// en: 'Lanczos upscaling'
	String get lanczosUpscaling => 'Lanczos upscaling';

	/// en: 'GPU resampling for video smaller than the display; unavailable with DRM or tunneled playback.'
	String get lanczosUpscalingDescription => 'GPU resampling for video smaller than the display; unavailable with DRM or tunneled playback.';

	/// en: 'Neutral'
	String get artcnnVariantNeutral => 'Neutral';

	/// en: 'Denoise'
	String get artcnnVariantDenoise => 'Denoise';

	/// en: 'Denoise + Sharpen'
	String get artcnnVariantDenoiseSharpen => 'Denoise + Sharpen';

	/// en: 'Fast'
	String get qualityFast => 'Fast';

	/// en: 'High Quality'
	String get qualityHQ => 'High Quality';

	/// en: 'Mode'
	String get mode => 'Mode';

	/// en: 'Import Shader'
	String get importShader => 'Import Shader';

	/// en: 'Custom GLSL shader'
	String get customShaderDescription => 'Custom GLSL shader';

	/// en: 'Shader imported'
	String get shaderImported => 'Shader imported';

	/// en: 'Failed to import shader'
	String get shaderImportFailed => 'Failed to import shader';

	/// en: 'Delete Shader'
	String get deleteShader => 'Delete Shader';

	/// en: 'Delete "${name}"?'
	String deleteShaderConfirm({required Object name}) => 'Delete "${name}"?';
}

// Path: companionRemote
class Translations$companionRemote$en {
	Translations$companionRemote$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Companion Remote'
	String get title => 'Companion Remote';

	/// en: 'Connected to ${name}'
	String connectedTo({required Object name}) => 'Connected to ${name}';

	/// en: 'Unknown Device'
	String get unknownDevice => 'Unknown Device';

	late final Translations$companionRemote$session$en session = Translations$companionRemote$session$en.internal(_root);
	late final Translations$companionRemote$pairing$en pairing = Translations$companionRemote$pairing$en.internal(_root);
	late final Translations$companionRemote$remote$en remote = Translations$companionRemote$remote$en.internal(_root);
	late final Translations$companionRemote$errors$en errors = Translations$companionRemote$errors$en.internal(_root);

	/// en: 'The connection closed before authentication'
	String get closedBeforeAuth => 'The connection closed before authentication';
}

// Path: videoSettings
class Translations$videoSettings$en {
	Translations$videoSettings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Playback Speed'
	String get playbackSpeed => 'Playback Speed';

	/// en: 'Normal'
	String get normalSpeed => 'Normal';

	/// en: 'Active (${duration})'
	String sleepTimerActive({required Object duration}) => 'Active (${duration})';

	/// en: 'Zoom'
	String get zoom => 'Zoom';

	/// en: 'Sleep Timer'
	String get sleepTimer => 'Sleep Timer';

	/// en: 'Audio Sync'
	String get audioSync => 'Audio Sync';

	/// en: 'Subtitle Sync'
	String get subtitleSync => 'Subtitle Sync';

	/// en: 'HDR'
	String get hdr => 'HDR';

	/// en: 'HDR isn't available here — this desktop compositor or video output can't carry it.'
	String get hdrUnsupported => 'HDR isn\'t available here — this desktop compositor or video output can\'t carry it.';

	/// en: 'HDR Tone Mapping'
	String get hdrToneMapping => 'HDR Tone Mapping';

	/// en: 'Compositor'
	String get hdrToneMappingCompositor => 'Compositor';

	/// en: 'Pass the source's HDR metadata through and let the desktop compositor map it.'
	String get hdrToneMappingCompositorDescription => 'Pass the source\'s HDR metadata through and let the desktop compositor map it.';

	/// en: 'Player'
	String get hdrToneMappingPlayer => 'Player';

	/// en: 'Map to the display's peak brightness in the player, then tell the compositor the result.'
	String get hdrToneMappingPlayerDescription => 'Map to the display\'s peak brightness in the player, then tell the compositor the result.';

	/// en: 'Couldn't change HDR tone mapping — the previous mode is still active.'
	String get hdrToneMappingFailed => 'Couldn\'t change HDR tone mapping — the previous mode is still active.';

	/// en: 'Audio Output'
	String get audioOutput => 'Audio Output';

	/// en: 'Video Track'
	String get videoTrack => 'Video Track';

	/// en: 'Choose which video stream to display. Available on MPV playback when a file contains alternate video tracks.'
	String get videoTrackDescription => 'Choose which video stream to display. Available on MPV playback when a file contains alternate video tracks.';

	/// en: 'Default'
	String get videoTrackDefault => 'Default';

	/// en: 'No alternate video tracks are available.'
	String get videoTrackUnavailable => 'No alternate video tracks are available.';

	/// en: 'Could not change the video track.'
	String get videoTrackFailed => 'Could not change the video track.';

	/// en: 'Track ${id}'
	String videoTrackNumber({required Object id}) => 'Track ${id}';

	/// en: 'Performance Overlay'
	String get performanceOverlay => 'Performance Overlay';

	/// en: 'Dolby Atmos'
	String get audioOutputDolbyAtmos => 'Dolby Atmos';

	/// en: 'Dolby Audio'
	String get audioOutputDolbyAudio => 'Dolby Audio';

	/// en: 'Surround'
	String get audioOutputSurround => 'Surround';

	/// en: 'Spatial Audio'
	String get audioOutputSpatial => 'Spatial Audio';

	/// en: 'Stereo'
	String get audioOutputStereo => 'Stereo';

	/// en: 'Audio Equalizer'
	String get audioEqualizer => 'Audio Equalizer';

	/// en: '10-band equalizer for MPV. Audio filters use decoded audio and turn off passthrough.'
	String get audioEqualizerDescription => '10-band equalizer for MPV. Audio filters use decoded audio and turn off passthrough.';

	/// en: 'Flat'
	String get audioEqualizerFlat => 'Flat';

	/// en: 'Custom'
	String get audioEqualizerActive => 'Custom';

	/// en: 'Couldn't save audio equalizer settings.'
	String get audioEqualizerSaveFailed => 'Couldn\'t save audio equalizer settings.';

	/// en: 'Effects use decoded audio, so passthrough turns off. Room ambience and stereo widening depend on the MPV build and track.'
	String get audioEffectsDescription => 'Effects use decoded audio, so passthrough turns off. Room ambience and stereo widening depend on the MPV build and track.';

	/// en: 'Stereo widening'
	String get audioStereoWidth => 'Stereo widening';

	/// en: 'Room ambience'
	String get audioSpatializer => 'Room ambience';

	/// en: 'Add quiet room reflections.'
	String get audioSpatializerDescription => 'Add quiet room reflections.';

	/// en: 'Pitch shift'
	String get audioPitch => 'Pitch shift';

	/// en: 'Change pitch without changing speed. The MPV build must include Rubber Band.'
	String get audioPitchDescription => 'Change pitch without changing speed. The MPV build must include Rubber Band.';

	/// en: 'This effect isn't available for this track or MPV build.'
	String get audioEffectUnavailable => 'This effect isn\'t available for this track or MPV build.';

	/// en: 'Background Video Audio'
	String get backgroundVideoAudio => 'Background Video Audio';

	/// en: 'Keep video audio playing when you leave the player; the picture is hidden until you return. Android uses a media playback notification.'
	String get backgroundVideoAudioDescription => 'Keep video audio playing when you leave the player; the picture is hidden until you return. Android uses a media playback notification.';

	/// en: 'Normalize Loudness'
	String get audioNormalization => 'Normalize Loudness';

	/// en: 'Decodes audio to PCM; passthrough is off while this is on'
	String get audioNormalizationDisablesPassthrough => 'Decodes audio to PCM; passthrough is off while this is on';

	/// en: 'Motion & clarity'
	String get motionClarity => 'Motion & clarity';

	/// en: 'Motion & clarity. Tap to toggle processing; hold to choose a preset.'
	String get motionClarityQuickToggle => 'Motion & clarity. Tap to toggle processing; hold to choose a preset.';

	/// en: 'Motion is on. Tap to turn it off; hold for presets.'
	String get motionClarityQuickToggleOn => 'Motion is on. Tap to turn it off; hold for presets.';

	/// en: 'Motion is off. Tap to turn on the last preset; hold for presets.'
	String get motionClarityQuickToggleOff => 'Motion is off. Tap to turn on the last preset; hold for presets.';

	/// en: 'Choose how playback handles motion. Select a preset or compare it live; use Custom for manual motion and frame-rate controls. Spatial upscaling remains in Shader presets.'
	String get motionClarityDescription => 'Choose how playback handles motion. Select a preset or compare it live; use Custom for manual motion and frame-rate controls. Spatial upscaling remains in Shader presets.';

	/// en: 'Desktop: tap the player’s Motion & clarity button to toggle motion; hold it for presets. First use starts with Balanced. Mobile: Video settings > Motion & clarity. Compare for A/B during playback.'
	String get motionClarityControlsHint => 'Desktop: tap the player’s Motion & clarity button to toggle motion; hold it for presets. First use starts with Balanced. Mobile: Video settings > Motion & clarity. Compare for A/B during playback.';

	/// en: 'Original'
	String get motionClarityOriginal => 'Original';

	/// en: 'Preserve the source cadence and the player's existing configuration.'
	String get motionClarityOriginalDescription => 'Preserve the source cadence and the player\'s existing configuration.';

	/// en: 'Cinema'
	String get motionClarityCinema => 'Cinema';

	/// en: 'Light cadence blending that keeps film motion close to its original look.'
	String get motionClarityCinemaDescription => 'Light cadence blending that keeps film motion close to its original look.';

	/// en: 'Balanced'
	String get motionClarityBalanced => 'Balanced';

	/// en: 'Moderate temporal blending for a smoother picture with restrained softness.'
	String get motionClarityBalancedDescription => 'Moderate temporal blending for a smoother picture with restrained softness.';

	/// en: 'Smooth'
	String get motionClaritySmooth => 'Smooth';

	/// en: 'Stronger blending for smoother motion; moving edges may look softer or doubled.'
	String get motionClaritySmoothDescription => 'Stronger blending for smoother motion; moving edges may look softer or doubled.';

	/// en: 'Animation'
	String get motionClarityAnimation => 'Animation';

	/// en: 'A sharper temporal filter for animation and clean graphic edges.'
	String get motionClarityAnimationDescription => 'A sharper temporal filter for animation and clean graphic edges.';

	/// en: 'Sports'
	String get motionClaritySports => 'Sports';

	/// en: 'A smoother temporal filter for fast movement. Native high-frame-rate sources remain unchanged when cadence already matches.'
	String get motionClaritySportsDescription => 'A smoother temporal filter for fast movement. Native high-frame-rate sources remain unchanged when cadence already matches.';

	/// en: 'OLED'
	String get motionClarityOled => 'OLED';

	/// en: 'Targets the current display cadence with motion-compensated frames to reduce sample-and-hold blur. Higher rates create a smoother, more video-like look.'
	String get motionClarityOledDescription => 'Targets the current display cadence with motion-compensated frames to reduce sample-and-hold blur. Higher rates create a smoother, more video-like look.';

	/// en: 'OLED uses motion compensation at the renderer-reported display rate. Choose Custom to adjust the engine or target rate.'
	String get motionClarityOledEngineDescription => 'OLED uses motion compensation at the renderer-reported display rate. Choose Custom to adjust the engine or target rate.';

	/// en: 'Custom'
	String get motionClarityCustom => 'Custom';

	/// en: 'Choose the temporal filter and when interpolation engages.'
	String get motionClarityCustomDescription => 'Choose the temporal filter and when interpolation engages.';

	/// en: 'Temporal filter'
	String get motionClarityKernel => 'Temporal filter';

	/// en: 'Oversample — sharpest, least blending'
	String get motionClarityKernelOversample => 'Oversample — sharpest, least blending';

	/// en: 'Linear — light blending'
	String get motionClarityKernelLinear => 'Linear — light blending';

	/// en: 'Catmull–Rom — sharper, may ring'
	String get motionClarityKernelCatmullRom => 'Catmull–Rom — sharper, may ring';

	/// en: 'Mitchell — balanced softness'
	String get motionClarityKernelMitchell => 'Mitchell — balanced softness';

	/// en: 'Gaussian — smooth, softer edges'
	String get motionClarityKernelGaussian => 'Gaussian — smooth, softer edges';

	/// en: 'Bicubic — smoothest, softest'
	String get motionClarityKernelBicubic => 'Bicubic — smoothest, softest';

	/// en: 'Interpolation threshold'
	String get motionClarityThreshold => 'Interpolation threshold';

	/// en: 'Ignore refresh-rate differences below this percentage. Set to 0 to always interpolate.'
	String get motionClarityThresholdDescription => 'Ignore refresh-rate differences below this percentage. Set to 0 to always interpolate.';

	/// en: 'Motion method'
	String get motionClarityEngine => 'Motion method';

	/// en: 'Temporal blend'
	String get motionClarityTemporalBlend => 'Temporal blend';

	/// en: 'Low-overhead mpv blending for cadence differences. Moving edges can look soft or doubled.'
	String get motionClarityTemporalBlendDescription => 'Low-overhead mpv blending for cadence differences. Moving edges can look soft or doubled.';

	/// en: 'Motion-compensated frames'
	String get motionClarityMotionCompensated => 'Motion-compensated frames';

	/// en: 'FFmpeg motion search creates in-between frames. Higher output rates and search effort use more processing; the generated rate sets smoothness, while search effort adjusts motion-match detail.'
	String get motionClarityMotionCompensatedDescription => 'FFmpeg motion search creates in-between frames. Higher output rates and search effort use more processing; the generated rate sets smoothness, while search effort adjusts motion-match detail.';

	/// en: 'Motion-compensated mode uses the generated rate to set smoothness and search effort to tune processing cost. Choose Original to turn processing off.'
	String get motionClarityMciProfileDescription => 'Motion-compensated mode uses the generated rate to set smoothness and search effort to tune processing cost. Choose Original to turn processing off.';

	/// en: 'Motion search effort'
	String get motionClarityMciQuality => 'Motion search effort';

	/// en: 'Higher search effort uses more CPU for block matching and edge refinement and can improve difficult matches. It changes processing cost, not smoothing strength. Repeated timing reports can temporarily lower the active tier; your saved choice stays unchanged.'
	String get motionClarityMciQualityDescription => 'Higher search effort uses more CPU for block matching and edge refinement and can improve difficult matches. It changes processing cost, not smoothing strength. Repeated timing reports can temporarily lower the active tier; your saved choice stays unchanged.';

	/// en: 'The renderer reported repeated late frames or drops. Active motion search effort was reduced temporarily; your saved choice is unchanged. Select the preset again to retry it.'
	String get motionClarityGuardReduced => 'The renderer reported repeated late frames or drops. Active motion search effort was reduced temporarily; your saved choice is unchanged. Select the preset again to retry it.';

	/// en: 'Motion compensation could not keep up after search-effort reductions. Temporal blending is active. Select the preset again to retry.'
	String get motionClarityGuardFallback => 'Motion compensation could not keep up after search-effort reductions. Temporal blending is active. Select the preset again to retry.';

	/// en: 'Motion compensation could not keep up, and temporal fallback could not be enabled.'
	String get motionClarityGuardFallbackFailed => 'Motion compensation could not keep up, and temporal fallback could not be enabled.';

	/// en: 'The renderer does not expose usable late-frame or dropped-frame telemetry; automatic load fallback is unavailable.'
	String get motionClarityGuardTelemetryUnavailable => 'The renderer does not expose usable late-frame or dropped-frame telemetry; automatic load fallback is unavailable.';

	/// en: 'The renderer reports repeated late frames or drops; motion compensation may not be keeping up.'
	String get motionClarityGuardFailure => 'The renderer reports repeated late frames or drops; motion compensation may not be keeping up.';

	/// en: 'Low search effort'
	String get motionClarityMciFast => 'Low search effort';

	/// en: 'Balanced search effort'
	String get motionClarityMciBalanced => 'Balanced search effort';

	/// en: 'High search effort'
	String get motionClarityMciHigh => 'High search effort';

	/// en: 'Generated frame-rate target'
	String get motionClarityOutputRate => 'Generated frame-rate target';

	/// en: 'This sets motion strength: higher targets create smoother motion and can look more video-like; lower targets preserve more of the original cadence. Search effort changes processing cost, not smoothing strength.'
	String get motionClarityOutputRateDescription => 'This sets motion strength: higher targets create smoother motion and can look more video-like; lower targets preserve more of the original cadence. Search effort changes processing cost, not smoothing strength.';

	/// en: 'Match current display'
	String get motionClarityOutputCurrentDisplay => 'Match current display';

	/// en: '48 fps'
	String get motionClarityOutput48 => '48 fps';

	/// en: '50 fps'
	String get motionClarityOutput50 => '50 fps';

	/// en: '60 fps'
	String get motionClarityOutput60 => '60 fps';

	/// en: '72 fps'
	String get motionClarityOutput72 => '72 fps';

	/// en: '90 fps'
	String get motionClarityOutput90 => '90 fps';

	/// en: '100 fps'
	String get motionClarityOutput100 => '100 fps';

	/// en: '120 fps'
	String get motionClarityOutput120 => '120 fps';

	/// en: '144 fps'
	String get motionClarityOutput144 => '144 fps';

	/// en: 'This playback route does not expose a supported motion-processing path.'
	String get motionClarityOutputUnsupported => 'This playback route does not expose a supported motion-processing path.';

	/// en: 'Restart playback to allocate the frame buffers required by the selected processing mode.'
	String get motionClarityRestartRequired => 'Restart playback to allocate the frame buffers required by the selected processing mode.';

	/// en: 'Processing options were accepted. Presented frame rate depends on the active renderer and display.'
	String get motionClarityConfigured => 'Processing options were accepted. Presented frame rate depends on the active renderer and display.';

	/// en: 'Motion-compensated processing is configured. Use Compare without motion processing to compare it with the same playback.'
	String get motionClarityMciConfigured => 'Motion-compensated processing is configured. Use Compare without motion processing to compare it with the same playback.';

	/// en: 'Renderer-reported display rate'
	String get motionClarityReportedDisplayRate => 'Renderer-reported display rate';

	/// en: 'Container-reported nominal rate'
	String get motionClaritySourceRate => 'Container-reported nominal rate';

	/// en: 'Audio passthrough uses a different synchronization mode; refresh mismatches can cause dropped or uneven video cadence. Decoded audio may allow tighter synchronization.'
	String get motionClarityPassthroughWarning => 'Audio passthrough uses a different synchronization mode; refresh mismatches can cause dropped or uneven video cadence. Decoded audio may allow tighter synchronization.';

	/// en: 'Compare without motion processing'
	String get motionClarityCompareWithoutProcessing => 'Compare without motion processing';

	/// en: 'Return to motion processing'
	String get motionClarityReturnToProcessing => 'Return to motion processing';

	/// en: 'Temporarily bypass frame processing while keeping display synchronization, scaling and audio settings unchanged.'
	String get motionClarityCompareProcessingDescription => 'Temporarily bypass frame processing while keeping display synchronization, scaling and audio settings unchanged.';

	/// en: 'The renderer couldn't switch comparison mode. Playback settings were left as they are.'
	String get motionClarityCompareFailed => 'The renderer couldn\'t switch comparison mode. Playback settings were left as they are.';

	/// en: 'Couldn't save motion clarity settings.'
	String get motionClaritySaveFailed => 'Couldn\'t save motion clarity settings.';

	/// en: 'Subtitle cue 1 time'
	String get subtitleCueTimeAnchor1 => 'Subtitle cue 1 time';

	/// en: 'Use current playback time'
	String get subtitleUsePlaybackTime => 'Use current playback time';

	/// en: 'Previous subtitle cue'
	String get subtitlePreviousCue => 'Previous subtitle cue';

	/// en: 'Next subtitle cue'
	String get subtitleNextCue => 'Next subtitle cue';

	/// en: 'Export synchronized subtitle'
	String get subtitleExport => 'Export synchronized subtitle';

	/// en: 'Synchronized subtitle saved.'
	String get subtitleExportSuccess => 'Synchronized subtitle saved.';

	/// en: 'Could not export this subtitle file. The original remains unchanged.'
	String get subtitleExportFailed => 'Could not export this subtitle file. The original remains unchanged.';

	/// en: 'Some subtitle cues end before playback starts and will be removed from the exported file. Continue?'
	String get subtitleExportClipped => 'Some subtitle cues end before playback starts and will be removed from the exported file. Continue?';

	/// en: 'A file with this name already exists. Replace it?'
	String get subtitleExportReplace => 'A file with this name already exists. Replace it?';

	/// en: 'Calibrate subtitle drift'
	String get subtitleDriftCalibration => 'Calibrate subtitle drift';

	/// en: 'Match two subtitle cue times to the playback times when each cue should appear. Choose anchors at least 60 seconds apart.'
	String get subtitleDriftCalibrationHelp => 'Match two subtitle cue times to the playback times when each cue should appear. Choose anchors at least 60 seconds apart.';

	/// en: 'Preview correction'
	String get subtitleDriftPreview => 'Preview correction';

	/// en: 'Preview active. Save to keep this correction, or cancel to restore the previous timing.'
	String get subtitleDriftPreviewActive => 'Preview active. Save to keep this correction, or cancel to restore the previous timing.';

	/// en: 'The player could not preview this correction. The previous timing was restored.'
	String get subtitleDriftPreviewFailed => 'The player could not preview this correction. The previous timing was restored.';

	/// en: 'Undo drift calibration'
	String get subtitleDriftUndo => 'Undo drift calibration';

	/// en: 'Playback position for cue 1'
	String get subtitlePlaybackTimeAnchor1 => 'Playback position for cue 1';

	/// en: 'Subtitle cue 2 time'
	String get subtitleCueTimeAnchor2 => 'Subtitle cue 2 time';

	/// en: 'Playback position for cue 2'
	String get subtitlePlaybackTimeAnchor2 => 'Playback position for cue 2';

	/// en: 'Choose increasing anchors at least 60 seconds apart. Corrections are limited to 80%–125% speed and ±60 seconds.'
	String get subtitleDriftInvalidAnchors => 'Choose increasing anchors at least 60 seconds apart. Corrections are limited to 80%–125% speed and ±60 seconds.';

	/// en: 'Subtitle cues'
	String get subtitleCueTools => 'Subtitle cues';

	/// en: 'Replay current cue'
	String get subtitleReplayCue => 'Replay current cue';

	/// en: 'Copy current cue'
	String get subtitleCopyCue => 'Copy current cue';

	/// en: 'Subtitle cue copied.'
	String get subtitleCueCopied => 'Subtitle cue copied.';

	/// en: 'No suitable subtitle cue is available.'
	String get subtitleCueUnavailable => 'No suitable subtitle cue is available.';

	/// en: 'Could not seek to that subtitle cue.'
	String get subtitleCueSeekUnavailable => 'Could not seek to that subtitle cue.';

	/// en: 'Replay preroll'
	String get subtitleReplayPreroll => 'Replay preroll';

	/// en: 'Looking for subtitles matching your preferred language…'
	String get subtitleAutoSearching => 'Looking for subtitles matching your preferred language…';

	/// en: 'Downloading a preferred-language subtitle…'
	String get subtitleAutoDownloading => 'Downloading a preferred-language subtitle…';

	/// en: 'Checking whether the subtitle is ready…'
	String get subtitleAutoRefreshing => 'Checking whether the subtitle is ready…';

	/// en: 'No preferred-language subtitle was found.'
	String get subtitleAutoNoMatch => 'No preferred-language subtitle was found.';

	/// en: 'Automatic subtitle retrieval did not finish.'
	String get subtitleAutoFailed => 'Automatic subtitle retrieval did not finish.';

	/// en: 'Stopped. The server may still finish a download it already accepted.'
	String get subtitleAutoCancelled => 'Stopped. The server may still finish a download it already accepted.';

	/// en: 'Automatic subtitle retrieval took too long.'
	String get subtitleAutoExpired => 'Automatic subtitle retrieval took too long.';

	/// en: 'Skip'
	String get subtitleAutoSkip => 'Skip';

	/// en: 'Search subtitles'
	String get subtitleAutoSearchAgain => 'Search subtitles';
}

// Path: performanceOverlay
class Translations$performanceOverlay$en {
	Translations$performanceOverlay$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Color'
	String get color => 'Color';

	/// en: 'Performance'
	String get performance => 'Performance';

	/// en: 'Buffer'
	String get buffer => 'Buffer';

	/// en: 'App'
	String get app => 'App';

	/// en: 'Decoder'
	String get decoder => 'Decoder';

	/// en: 'Raw Decoder'
	String get rawDecoder => 'Raw Decoder';

	/// en: 'Tunneling'
	String get tunneling => 'Tunneling';

	/// en: 'Passthrough'
	String get passthrough => 'Passthrough';

	/// en: 'Aspect'
	String get aspect => 'Aspect';

	/// en: 'Rotation'
	String get rotation => 'Rotation';

	/// en: 'DV Source'
	String get dvSource => 'DV Source';

	/// en: 'DV Path'
	String get dvPath => 'DV Path';

	/// en: 'Dolby Vision decoder'
	String get dvRouteDecoder => 'Dolby Vision decoder';

	/// en: 'Dolby Vision decoder (P7→8.1)'
	String get dvRouteDecoderP81 => 'Dolby Vision decoder (P7→8.1)';

	/// en: 'Base layer'
	String get dvRouteBaseLayer => 'Base layer';

	/// en: 'HDR10 base layer'
	String get dvRouteBaseLayerHdr10 => 'HDR10 base layer';

	/// en: 'HLG base layer'
	String get dvRouteBaseLayerHlg => 'HLG base layer';

	/// en: 'SDR base layer'
	String get dvRouteBaseLayerSdr => 'SDR base layer';

	/// en: 'RPU reshaped (gpu-next)'
	String get dvRouteReshaped => 'RPU reshaped (gpu-next)';

	/// en: 'Experimental P7 FEL graph (unqualified)'
	String get dvRouteFelGraphActive => 'Experimental P7 FEL graph (unqualified)';

	/// en: 'P7 Conv'
	String get p7Conversion => 'P7 Conv';

	/// en: 'Sample Rate'
	String get sampleRate => 'Sample Rate';

	/// en: 'Pixel Fmt'
	String get pixelFormat => 'Pixel Fmt';

	/// en: 'HW Fmt'
	String get hwFormat => 'HW Fmt';

	/// en: 'Matrix'
	String get matrix => 'Matrix';

	/// en: 'Primaries'
	String get primaries => 'Primaries';

	/// en: 'Transfer'
	String get transfer => 'Transfer';

	/// en: 'Render FPS'
	String get renderFps => 'Render FPS';

	/// en: 'Display FPS'
	String get displayFps => 'Display FPS';

	/// en: 'Video Output'
	String get videoOutput => 'Video Output';

	/// en: 'Interpolation'
	String get motionInterpolation => 'Interpolation';

	/// en: 'Thermal'
	String get thermalStatus => 'Thermal';

	/// en: 'Model download'
	String get neuralModelDownloading => 'Model download';

	/// en: 'p95'
	String get neuralP95 => 'p95';

	/// en: 'scene cut bypasses'
	String get sceneCutBypasses => 'scene cut bypasses';

	/// en: 'deadline misses'
	String get deadlineMisses => 'deadline misses';

	/// en: 'Video Sync'
	String get videoSync => 'Video Sync';

	/// en: 'A/V Sync'
	String get avSync => 'A/V Sync';

	/// en: 'Dropped'
	String get dropped => 'Dropped';

	/// en: 'DV RPUs'
	String get dvRpus => 'DV RPUs';

	/// en: 'DV RPU Avg'
	String get dvRpuAverage => 'DV RPU Avg';

	/// en: 'DV Sample Avg'
	String get dvSampleAverage => 'DV Sample Avg';

	/// en: 'Max Luma'
	String get maxLuma => 'Max Luma';

	/// en: 'Min Luma'
	String get minLuma => 'Min Luma';

	/// en: 'MaxCLL'
	String get maxCll => 'MaxCLL';

	/// en: 'MaxFALL'
	String get maxFall => 'MaxFALL';

	/// en: 'Cache Used'
	String get cacheUsed => 'Cache Used';

	/// en: 'Cache Limit'
	String get cacheLimit => 'Cache Limit';

	/// en: 'Speed'
	String get speed => 'Speed';

	/// en: 'Player'
	String get player => 'Player';

	/// en: 'Play Method'
	String get playMethod => 'Play Method';

	/// en: 'Memory'
	String get memory => 'Memory';

	/// en: 'UI FPS'
	String get uiFps => 'UI FPS';

	/// en: 'FPS'
	String get fps => 'FPS';

	/// en: 'NVIDIA HW'
	String get decoderNvidiaHw => 'NVIDIA HW';

	/// en: 'Qualcomm HW'
	String get decoderQualcommHw => 'Qualcomm HW';

	/// en: 'MediaTek HW'
	String get decoderMediatekHw => 'MediaTek HW';

	/// en: 'Exynos HW'
	String get decoderExynosHw => 'Exynos HW';

	/// en: 'Software'
	String get decoderSoftware => 'Software';

	/// en: 'Hardware'
	String get decoderHardware => 'Hardware';

	/// en: 'Active'
	String get tunnelingActive => 'Active';

	/// en: '${converted} (${failures} failed)'
	String dvRpuFailed({required Object converted, required Object failures}) => '${converted} (${failures} failed)';

	/// en: '${request} · initializing${fallback}'
	String neuralProviderInitializing({required Object request, required Object fallback}) => '${request} · initializing${fallback}';

	/// en: 'Cache Limit: ${size} MiB'
	String cacheLimitMiB({required Object size}) => 'Cache Limit: ${size} MiB';
}

// Path: externalPlayer
class Translations$externalPlayer$en {
	Translations$externalPlayer$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'External Player'
	String get title => 'External Player';

	/// en: 'Use External Player'
	String get useExternalPlayer => 'Use External Player';

	/// en: 'Open videos in another app'
	String get useExternalPlayerDescription => 'Open videos in another app';

	/// en: 'Select Player'
	String get selectPlayer => 'Select Player';

	/// en: 'Custom Players'
	String get customPlayers => 'Custom Players';

	/// en: 'System Default'
	String get systemDefault => 'System Default';

	/// en: 'Add Custom Player'
	String get addCustomPlayer => 'Add Custom Player';

	/// en: 'Player Name'
	String get playerName => 'Player Name';

	/// en: 'My Player'
	String get playerNameHint => 'My Player';

	/// en: 'Command'
	String get playerCommand => 'Command';

	/// en: 'Package Name'
	String get playerPackage => 'Package Name';

	/// en: 'URL Scheme'
	String get playerUrlScheme => 'URL Scheme';

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Failed to open external player'
	String get launchFailed => 'Failed to open external player';

	/// en: '${name} is not installed'
	String appNotInstalled({required Object name}) => '${name} is not installed';

	/// en: 'Play in External Player'
	String get playInExternalPlayer => 'Play in External Player';

	/// en: 'Choose another app to open videos in. Available players depend on your device and installed apps.'
	String get description => 'Choose another app to open videos in. Available players depend on your device and installed apps.';

	/// en: 'Let the operating system open the video with its default app.'
	String get systemDefaultDescription => 'Let the operating system open the video with its default app.';

	/// en: 'Open videos with ${player}.'
	String playerOptionDescription({required Object player}) => 'Open videos with ${player}.';

	/// en: 'The label shown in the player list.'
	String get playerNameDescription => 'The label shown in the player list.';

	/// en: 'Enter the Android package name of the player app, such as com.example.player.'
	String get playerPackageDescription => 'Enter the Android package name of the player app, such as com.example.player.';

	/// en: 'Enter the installed player command or executable path for this device.'
	String get playerCommandDescription => 'Enter the installed player command or executable path for this device.';

	/// en: 'Enter the URL scheme and optional URL template used to launch the player.'
	String get playerUrlSchemeDescription => 'Enter the URL scheme and optional URL template used to launch the player.';
}

// Path: metadataEdit
class Translations$metadataEdit$en {
	Translations$metadataEdit$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Edit...'
	String get editMetadata => 'Edit...';

	/// en: 'Edit Metadata'
	String get screenTitle => 'Edit Metadata';

	/// en: 'Basic Info'
	String get basicInfo => 'Basic Info';

	/// en: 'Artwork'
	String get artwork => 'Artwork';

	/// en: 'Advanced Settings'
	String get advancedSettings => 'Advanced Settings';

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Sort Title'
	String get sortTitle => 'Sort Title';

	/// en: 'Original Title'
	String get originalTitle => 'Original Title';

	/// en: 'Release Date'
	String get releaseDate => 'Release Date';

	/// en: 'Content Rating'
	String get contentRating => 'Content Rating';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Tagline'
	String get tagline => 'Tagline';

	/// en: 'Summary'
	String get summary => 'Summary';

	/// en: 'Poster'
	String get poster => 'Poster';

	/// en: 'Background'
	String get background => 'Background';

	/// en: 'Logo'
	String get logo => 'Logo';

	/// en: 'Square Art'
	String get squareArt => 'Square Art';

	/// en: 'Select Poster'
	String get selectPoster => 'Select Poster';

	/// en: 'Select Background'
	String get selectBackground => 'Select Background';

	/// en: 'Select Logo'
	String get selectLogo => 'Select Logo';

	/// en: 'Select Square Art'
	String get selectSquareArt => 'Select Square Art';

	/// en: 'From URL'
	String get fromUrl => 'From URL';

	/// en: 'Upload File'
	String get uploadFile => 'Upload File';

	/// en: 'Enter image URL'
	String get enterImageUrl => 'Enter image URL';

	/// en: 'Image URL'
	String get imageUrl => 'Image URL';

	/// en: 'Metadata updated'
	String get metadataUpdated => 'Metadata updated';

	/// en: 'Another editor changed the same field. Reopen the editor to review the latest values before saving.'
	String get metadataConflict => 'Another editor changed the same field. Reopen the editor to review the latest values before saving.';

	/// en: 'Failed to update metadata'
	String get metadataUpdateFailed => 'Failed to update metadata';

	/// en: 'Artwork updated'
	String get artworkUpdated => 'Artwork updated';

	/// en: 'Failed to update artwork'
	String get artworkUpdateFailed => 'Failed to update artwork';

	/// en: 'No artwork available'
	String get noArtworkAvailable => 'No artwork available';

	/// en: 'Artwork option ${index}'
	String artworkOption({required Object index}) => 'Artwork option ${index}';

	/// en: 'Artwork option ${index}, selected'
	String selectedArtworkOption({required Object index}) => 'Artwork option ${index}, selected';

	/// en: 'Not set'
	String get notSet => 'Not set';

	/// en: 'Library default'
	String get libraryDefault => 'Library default';

	/// en: 'Account default'
	String get accountDefault => 'Account default';

	/// en: 'Series default'
	String get seriesDefault => 'Series default';

	/// en: 'Episode Sorting'
	String get episodeSorting => 'Episode Sorting';

	/// en: 'Oldest first'
	String get oldestFirst => 'Oldest first';

	/// en: 'Newest first'
	String get newestFirst => 'Newest first';

	/// en: 'Keep'
	String get keep => 'Keep';

	/// en: 'All episodes'
	String get allEpisodes => 'All episodes';

	/// en: '${count} latest episodes'
	String latestEpisodes({required Object count}) => '${count} latest episodes';

	/// en: 'Latest episode'
	String get latestEpisode => 'Latest episode';

	/// en: 'Episodes added in the past ${count} days'
	String episodesAddedPastDays({required Object count}) => 'Episodes added in the past ${count} days';

	/// en: 'Delete Episodes After Playing'
	String get deleteAfterPlaying => 'Delete Episodes After Playing';

	/// en: 'Never'
	String get never => 'Never';

	/// en: 'After a day'
	String get afterADay => 'After a day';

	/// en: 'After a week'
	String get afterAWeek => 'After a week';

	/// en: 'After a month'
	String get afterAMonth => 'After a month';

	/// en: 'On next refresh'
	String get onNextRefresh => 'On next refresh';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Show'
	String get show => 'Show';

	/// en: 'Hide'
	String get hide => 'Hide';

	/// en: 'Episode Ordering'
	String get episodeOrdering => 'Episode Ordering';

	/// en: 'The Movie Database (Aired)'
	String get tmdbAiring => 'The Movie Database (Aired)';

	/// en: 'TheTVDB (Aired)'
	String get tvdbAiring => 'TheTVDB (Aired)';

	/// en: 'TheTVDB (Absolute)'
	String get tvdbAbsolute => 'TheTVDB (Absolute)';

	/// en: 'Metadata Language'
	String get metadataLanguage => 'Metadata Language';

	/// en: 'Use Original Title'
	String get useOriginalTitle => 'Use Original Title';

	/// en: 'Preferred Audio Language'
	String get preferredAudioLanguage => 'Preferred Audio Language';

	/// en: 'Preferred Subtitle Language'
	String get preferredSubtitleLanguage => 'Preferred Subtitle Language';

	/// en: 'Auto-Select Subtitle Mode'
	String get subtitleMode => 'Auto-Select Subtitle Mode';

	/// en: 'Manually selected'
	String get manuallySelected => 'Manually selected';

	/// en: 'Shown with foreign audio'
	String get shownWithForeignAudio => 'Shown with foreign audio';

	/// en: 'Always enabled'
	String get alwaysEnabled => 'Always enabled';

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'Add tag'
	String get addTag => 'Add tag';

	/// en: 'Genre'
	String get genre => 'Genre';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'Writer'
	String get writer => 'Writer';

	/// en: 'Producer'
	String get producer => 'Producer';

	/// en: 'Country'
	String get country => 'Country';

	/// en: 'Collection'
	String get collection => 'Collection';

	/// en: 'Label'
	String get label => 'Label';

	/// en: 'Quick Tag...'
	String get quickTag => 'Quick Tag...';

	/// en: '≤ 10 MiB · ≤ 64 MP'
	String get imageUploadLimits => '≤ 10 MiB · ≤ 64 MP';
}

// Path: matchScreen
class Translations$matchScreen$en {
	Translations$matchScreen$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Match...'
	String get match => 'Match...';

	/// en: 'Fix Match...'
	String get fixMatch => 'Fix Match...';

	/// en: 'Unmatch'
	String get unmatch => 'Unmatch';

	/// en: 'Clear this match? Plex treats it as unmatched until rematched.'
	String get unmatchConfirm => 'Clear this match? Plex treats it as unmatched until rematched.';

	/// en: 'Item unmatched'
	String get unmatchSuccess => 'Item unmatched';

	/// en: 'Failed to unmatch item'
	String get unmatchFailed => 'Failed to unmatch item';

	/// en: 'Match applied'
	String get matchApplied => 'Match applied';

	/// en: 'Failed to apply match'
	String get matchFailed => 'Failed to apply match';

	/// en: 'Title'
	String get titleHint => 'Title';

	/// en: 'Year'
	String get yearHint => 'Year';

	/// en: 'Search'
	String get search => 'Search';

	/// en: 'No matches found'
	String get noMatchesFound => 'No matches found';

	/// en: 'Plex Discover'
	String get plexDiscover => 'Plex Discover';

	/// en: 'Plex library'
	String get plexLibrary => 'Plex library';

	/// en: 'Jellyfin library'
	String get jellyfinLibrary => 'Jellyfin library';

	/// en: 'Emby library'
	String get embyLibrary => 'Emby library';
}

// Path: serverTasks
class Translations$serverTasks$en {
	Translations$serverTasks$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Server Tasks'
	String get title => 'Server Tasks';

	/// en: 'Failed to load tasks'
	String get failedToLoad => 'Failed to load tasks';

	/// en: 'No tasks running'
	String get noTasks => 'No tasks running';
}

// Path: trakt
class Translations$trakt$en {
	Translations$trakt$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Trakt'
	String get title => 'Trakt';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Connected as @${username}'
	String connectedAs({required Object username}) => 'Connected as @${username}';

	/// en: 'Disconnect Trakt account?'
	String get disconnectConfirm => 'Disconnect Trakt account?';

	/// en: 'Pleazyng will stop sending events to Trakt. You can reconnect any time.'
	String get disconnectConfirmBody => 'Pleazyng will stop sending events to Trakt. You can reconnect any time.';

	/// en: 'Real-time scrobbling'
	String get scrobble => 'Real-time scrobbling';

	/// en: 'Send play, pause, and stop events to Trakt during playback.'
	String get scrobbleDescription => 'Send play, pause, and stop events to Trakt during playback.';

	/// en: 'Sync watched status'
	String get watchedSync => 'Sync watched status';

	/// en: 'When you mark items as watched in Pleazyng, they are also marked as watched on Trakt.'
	String get watchedSyncDescription => 'When you mark items as watched in Pleazyng, they are also marked as watched on Trakt.';

	/// en: 'Export to Letterboxd'
	String get historyExport => 'Export to Letterboxd';

	/// en: 'Create a local CSV from Trakt movie history. Nothing is uploaded.'
	String get historyExportDescription => 'Create a local CSV from Trakt movie history. Nothing is uploaded.';

	/// en: 'Loading Trakt movie history…'
	String get historyExportLoading => 'Loading Trakt movie history…';

	/// en: 'Export movie history'
	String get historyExportReviewTitle => 'Export movie history';

	/// en: 'This will save ${plays} movie watch entries covering ${movies} movies in ${files} Letterboxd import CSV file(s). Files include available TMDB/IMDb IDs, titles, years, and watched dates using this device's local calendar date. TV episodes and ratings are excluded; nothing is uploaded. Letterboxd may combine repeat watches on the same date. Each file stays below Letterboxd's 1 MB import limit.'
	String historyExportReview({required Object plays, required Object movies, required Object files}) => 'This will save ${plays} movie watch entries covering ${movies} movies in ${files} Letterboxd import CSV file(s). Files include available TMDB/IMDb IDs, titles, years, and watched dates using this device\'s local calendar date. TV episodes and ratings are excluded; nothing is uploaded. Letterboxd may combine repeat watches on the same date. Each file stays below Letterboxd\'s 1 MB import limit.';

	/// en: '${count} incomplete entries could not be included.'
	String historyExportSkipped({required Object count}) => '${count} incomplete entries could not be included.';

	/// en: 'No exportable movie history was found in Trakt.'
	String get historyExportNoHistory => 'No exportable movie history was found in Trakt.';

	/// en: 'Couldn't load Trakt movie history. Try again.'
	String get historyExportFailed => 'Couldn\'t load Trakt movie history. Try again.';

	/// en: 'Save CSV'
	String get historyExportSave => 'Save CSV';

	/// en: 'Save Letterboxd file ${part} of ${total}'
	String historyExportPart({required Object part, required Object total}) => 'Save Letterboxd file ${part} of ${total}';

	/// en: 'Saved ${count} Letterboxd CSV file(s).'
	String historyExportSaved({required Object count}) => 'Saved ${count} Letterboxd CSV file(s).';

	/// en: 'Export stopped after saving ${saved} of ${total} files.'
	String historyExportPartial({required Object saved, required Object total}) => 'Export stopped after saving ${saved} of ${total} files.';

	/// en: 'Couldn't save the CSV file. Try again.'
	String get historyExportSaveFailed => 'Couldn\'t save the CSV file. Try again.';

	/// en: 'This history is too large to package here. Use Trakt's own data export to split very large histories.'
	String get historyExportTooLarge => 'This history is too large to package here. Use Trakt\'s own data export to split very large histories.';
}

// Path: seerr
class Translations$seerr$en {
	Translations$seerr$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Requests'
	String get requests => 'Requests';

	/// en: 'Not requested'
	String get statusNotRequested => 'Not requested';

	/// en: 'Seerr'
	String get title => 'Seerr';

	/// en: 'Connect Seerr'
	String get connectTitle => 'Connect Seerr';

	/// en: 'Server URL'
	String get serverUrl => 'Server URL';

	/// en: 'The address of your Seerr instance'
	String get serverUrlHelper => 'The address of your Seerr instance';

	/// en: 'Continue'
	String get checkServer => 'Continue';

	/// en: 'Sign in with Jellyfin'
	String get signInWithJellyfin => 'Sign in with Jellyfin';

	/// en: 'Sign in with Emby'
	String get signInWithEmby => 'Sign in with Emby';

	/// en: 'Use a local account'
	String get signInWithLocal => 'Use a local account';

	/// en: 'Email'
	String get email => 'Email';

	/// en: 'This Seerr instance offers no sign-in method Pleazyng supports.'
	String get noSignInMethods => 'This Seerr instance offers no sign-in method Pleazyng supports.';

	/// en: 'Instance'
	String get instance => 'Instance';

	/// en: 'Disconnect Seerr?'
	String get disconnectConfirm => 'Disconnect Seerr?';

	/// en: 'Pleazyng will forget this Seerr instance. Reconnect any time.'
	String get disconnectConfirmBody => 'Pleazyng will forget this Seerr instance. Reconnect any time.';

	/// en: 'Request'
	String get request => 'Request';

	/// en: 'Request in 4K'
	String get request4k => 'Request in 4K';

	/// en: 'Request missing seasons'
	String get requestSeasons => 'Request missing seasons';

	/// en: 'Choose request options in Seerr'
	String get requestHint => 'Choose request options in Seerr';

	/// en: 'Request in Seerr now using default settings'
	String get quickRequestHint => 'Request in Seerr now using default settings';

	/// en: 'Choose seasons to request in Seerr'
	String get chooseSeasonsHint => 'Choose seasons to request in Seerr';

	/// en: 'Choose a 4K request in Seerr'
	String get request4kHint => 'Choose a 4K request in Seerr';

	/// en: 'This account can request the 4K version only.'
	String get only4kAvailable => 'This account can request the 4K version only.';

	/// en: 'Open the card menu for Seerr request options'
	String get cardActionHint => 'Open the card menu for Seerr request options';

	/// en: 'Request in progress'
	String get requestInProgress => 'Request in progress';

	/// en: 'Notify me when available'
	String get notifyMe => 'Notify me when available';

	/// en: 'Notify me when 4K is available'
	String get notifyMe4k => 'Notify me when 4K is available';

	/// en: 'Availability alert on'
	String get notificationsOn => 'Availability alert on';

	/// en: 'Turn off availability alert'
	String get turnOffAlert => 'Turn off availability alert';

	/// en: 'We'll notify you when it's available'
	String get notificationsEnabled => 'We\'ll notify you when it\'s available';

	/// en: 'We'll notify you when the 4K version is available'
	String get notificationsEnabled4k => 'We\'ll notify you when the 4K version is available';

	/// en: 'We'll notify you when season ${season} is available'
	String notificationsEnabledSeason({required Object season}) => 'We\'ll notify you when season ${season} is available';

	/// en: 'Availability alert turned off'
	String get notificationsDisabled => 'Availability alert turned off';

	/// en: 'Couldn't update the availability alert'
	String get notificationFailed => 'Couldn\'t update the availability alert';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Seerr handles approval and tracks your request.'
	String get requestSheetHint => 'Seerr handles approval and tracks your request.';

	/// en: 'All seasons'
	String get allSeasons => 'All seasons';

	/// en: 'Advanced'
	String get advancedOptions => 'Advanced';

	/// en: 'Destination server'
	String get destinationServer => 'Destination server';

	/// en: 'Quality profile'
	String get qualityProfile => 'Quality profile';

	/// en: 'Root folder'
	String get rootFolder => 'Root folder';

	/// en: 'Language profile'
	String get languageProfile => 'Language profile';

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'No tags'
	String get noTags => 'No tags';

	/// en: '${name} (Default)'
	String defaultOption({required Object name}) => '${name} (Default)';

	/// en: 'This series is an anime.'
	String get animeNote => 'This series is an anime.';

	/// en: 'Request submitted'
	String get requestSubmitted => 'Request submitted';

	/// en: 'Request failed: ${error}'
	String requestFailed({required Object error}) => 'Request failed: ${error}';

	/// en: 'Couldn't load request options'
	String get requestsLoadFailed => 'Couldn\'t load request options';

	/// en: 'Everything is already available or requested.'
	String get nothingToRequest => 'Everything is already available or requested.';

	/// en: 'Available'
	String get statusAvailable => 'Available';

	/// en: 'Partially available'
	String get statusPartiallyAvailable => 'Partially available';

	/// en: 'Requested'
	String get statusRequested => 'Requested';

	/// en: 'Processing'
	String get statusProcessing => 'Processing';

	/// en: 'Blocklisted'
	String get statusBlocklisted => 'Blocklisted';

	/// en: 'Could not reach ${url}: ${error}'
	String couldNotReach({required Object url, required Object error}) => 'Could not reach ${url}: ${error}';

	/// en: 'No Seerr instance at ${url} (HTTP ${status})'
	String noInstanceAtUrl({required Object url, required Object status}) => 'No Seerr instance at ${url} (HTTP ${status})';

	/// en: 'An authenticating reverse proxy (SSO or HTTP auth) answered instead of Seerr. Pleazyng cannot sign in through it: let Seerr's /api/v1 path bypass the proxy for this app, or use an address that reaches Seerr directly.'
	String get behindAuthProxy => 'An authenticating reverse proxy (SSO or HTTP auth) answered instead of Seerr. Pleazyng cannot sign in through it: let Seerr\'s /api/v1 path bypass the proxy for this app, or use an address that reaches Seerr directly.';

	/// en: 'Enter a server address like https://seerr.example.com'
	String get invalidUrl => 'Enter a server address like https://seerr.example.com';

	/// en: 'This Seerr instance does not support Quick Connect. It needs Seerr 3.4 or newer.'
	String get quickConnectUnsupported => 'This Seerr instance does not support Quick Connect. It needs Seerr 3.4 or newer.';

	/// en: 'This Seerr instance has not completed first-run setup'
	String get notInitialized => 'This Seerr instance has not completed first-run setup';

	/// en: 'No Plex token is available to sign in again'
	String get noPlexTokenForReauth => 'No Plex token is available to sign in again';

	/// en: 'No stored credentials are available to sign in again'
	String get noStoredCredentials => 'No stored credentials are available to sign in again';

	/// en: 'Sign-in was rejected'
	String get signInRejected => 'Sign-in was rejected';

	/// en: 'Seerr did not issue a session cookie'
	String get noSessionCookie => 'Seerr did not issue a session cookie';

	/// en: 'Seerr rejected the new session cookie'
	String get freshCookieRejected => 'Seerr rejected the new session cookie';

	/// en: 'Seerr did not return user information'
	String get noUserInformation => 'Seerr did not return user information';

	/// en: 'The session was rejected after signing in again'
	String get sessionRejectedAfterReauth => 'The session was rejected after signing in again';

	/// en: 'Seerr denied this action: your account no longer has the required permission'
	String get permissionDenied => 'Seerr denied this action: your account no longer has the required permission';

	/// en: 'You no longer have permission to request this'
	String get permissionRevoked => 'You no longer have permission to request this';

	/// en: 'Withdraw request'
	String get withdrawRequest => 'Withdraw request';
}

// Path: services
class Translations$services$en {
	Translations$services$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'User-hosted relay'
	String get userRelayTitle => 'User-hosted relay';

	/// en: 'No relay configured; relay-backed features stay off.'
	String get userRelayOff => 'No relay configured; relay-backed features stay off.';

	/// en: 'Relay URL saved. Test the connection to check reachability.'
	String get userRelayConfigured => 'Relay URL saved. Test the connection to check reachability.';

	/// en: 'Relay requests can contain account tokens, uploaded data, or remote-control traffic. Only enter an HTTPS server you operate. The official app does not select a relay for you.'
	String get userRelayPrivacy => 'Relay requests can contain account tokens, uploaded data, or remote-control traffic. Only enter an HTTPS server you operate. The official app does not select a relay for you.';

	/// en: 'Relay base URL'
	String get userRelayAddress => 'Relay base URL';

	/// en: 'https://relay.example.com'
	String get userRelayHint => 'https://relay.example.com';

	/// en: 'Enter a valid HTTPS base URL.'
	String get userRelayInvalid => 'Enter a valid HTTPS base URL.';

	/// en: 'Test connection'
	String get userRelayVerify => 'Test connection';

	/// en: 'The relay health endpoint responded.'
	String get userRelayReachable => 'The relay health endpoint responded.';

	/// en: 'Could not reach the relay health endpoint.'
	String get userRelayUnreachable => 'Could not reach the relay health endpoint.';

	/// en: 'This build needs a registered app client ID for sign-in.'
	String get trackerNeedsRegistration => 'This build needs a registered app client ID for sign-in.';

	/// en: 'Set up a user-hosted relay to sign in.'
	String get trackerNeedsRelay => 'Set up a user-hosted relay to sign in.';

	/// en: 'Search and stream Apple Music in Pleazyng.'
	String get appleMusicDescription => 'Search and stream Apple Music in Pleazyng.';

	/// en: 'Allow Media & Apple Music access for Pleazyng in iOS Settings.'
	String get appleMusicPermission => 'Allow Media & Apple Music access for Pleazyng in iOS Settings.';

	/// en: 'An Apple Music subscription is required for catalog playback.'
	String get appleMusicSubscription => 'An Apple Music subscription is required for catalog playback.';

	/// en: 'Apple Music is unavailable on this device or build.'
	String get appleMusicUnavailable => 'Apple Music is unavailable on this device or build.';

	/// en: 'Hardcover'
	String get hardcover => 'Hardcover';

	/// en: 'Linked catalog titles'
	String get linkedCatalogTitles => 'Linked catalog titles';

	/// en: 'Optional plan note. This label is only for you; Pleazyng does not verify account access.'
	String get planNote => 'Optional plan note. This label is only for you; Pleazyng does not verify account access.';

	/// en: 'Plan label'
	String get planLabel => 'Plan label';

	/// en: 'Set plan label'
	String get setPlanLabel => 'Set plan label';

	/// en: 'Pleazyng may earn a commission from some links.'
	String get commissionDisclosure => 'Pleazyng may earn a commission from some links.';

	/// en: 'Not connected'
	String get notConnected => 'Not connected';

	/// en: 'Connected as @${username}'
	String connectedAs({required Object username}) => 'Connected as @${username}';

	/// en: 'Track progress automatically'
	String get scrobble => 'Track progress automatically';

	/// en: 'Update your list when you finish an episode or movie.'
	String get scrobbleDescription => 'Update your list when you finish an episode or movie.';

	/// en: 'Disconnect ${service}?'
	String disconnectConfirm({required Object service}) => 'Disconnect ${service}?';

	/// en: 'Pleazyng will stop updating ${service}. Reconnect any time.'
	String disconnectConfirmBody({required Object service}) => 'Pleazyng will stop updating ${service}. Reconnect any time.';

	/// en: 'Couldn't connect to ${service}. Try again.'
	String connectFailed({required Object service}) => 'Couldn\'t connect to ${service}. Try again.';

	late final Translations$services$names$en names = Translations$services$names$en.internal(_root);
	late final Translations$services$simklReconnect$en simklReconnect = Translations$services$simklReconnect$en.internal(_root);
	late final Translations$services$deviceCode$en deviceCode = Translations$services$deviceCode$en.internal(_root);
	late final Translations$services$oauthProxy$en oauthProxy = Translations$services$oauthProxy$en.internal(_root);
	late final Translations$services$pendingAuth$en pendingAuth = Translations$services$pendingAuth$en.internal(_root);
	late final Translations$services$libraryFilter$en libraryFilter = Translations$services$libraryFilter$en.internal(_root);

	/// en: 'Connect to Seerr or Overseerr to search for titles and submit media requests.'
	String get seerrDescription => 'Connect to Seerr or Overseerr to search for titles and submit media requests.';

	late final Translations$services$trackerDescriptions$en trackerDescriptions = Translations$services$trackerDescriptions$en.internal(_root);
}

// Path: connectorBrowser
class Translations$connectorBrowser$en {
	Translations$connectorBrowser$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Connectors'
	String get title => 'Connectors';

	/// en: 'Find a connector'
	String get search => 'Find a connector';

	/// en: 'Servers & live TV'
	String get media => 'Servers & live TV';

	/// en: 'Files & storage'
	String get files => 'Files & storage';

	/// en: 'Reading & audio'
	String get readingAudio => 'Reading & audio';

	/// en: 'Tracking & requests'
	String get tracking => 'Tracking & requests';

	/// en: 'Cloud streaming'
	String get streaming => 'Cloud streaming';

	/// en: 'Service settings'
	String get settings => 'Service settings';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Configured'
	String get configured => 'Configured';

	/// en: 'Setup required'
	String get setupRequired => 'Setup required';

	/// en: 'Set up'
	String get setUp => 'Set up';

	/// en: 'View requirements'
	String get requirements => 'View requirements';

	/// en: 'Manage'
	String get manage => 'Manage';

	/// en: 'Add'
	String get add => 'Add';

	/// en: 'Open'
	String get open => 'Open';

	/// en: 'Browse and play your Plex libraries. Use your account or connect directly to a server.'
	String get plex => 'Browse and play your Plex libraries. Use your account or connect directly to a server.';

	/// en: 'Browse and play your Jellyfin movies, shows, and music.'
	String get jellyfin => 'Browse and play your Jellyfin movies, shows, and music.';

	/// en: 'Browse and play your Emby media libraries.'
	String get emby => 'Browse and play your Emby media libraries.';

	/// en: 'Add live channels from an M3U playlist, Xtream, or a supported IPTV server.'
	String get iptv => 'Add live channels from an M3U playlist, Xtream, or a supported IPTV server.';

	/// en: 'Browse and play files from a folder on this device.'
	String get local => 'Browse and play files from a folder on this device.';

	/// en: 'Browse files on a WebDAV server such as Nextcloud.'
	String get webdav => 'Browse files on a WebDAV server such as Nextcloud.';

	/// en: 'Open shared folders on a NAS or Windows file server.'
	String get smb => 'Open shared folders on a NAS or Windows file server.';

	/// en: 'Browse and play media from an FTP or FTPS server.'
	String get ftp => 'Browse and play media from an FTP or FTPS server.';

	/// en: 'Open files on an SSH server using SFTP.'
	String get sftp => 'Open files on an SSH server using SFTP.';

	/// en: 'Browse a file export on an NFS server.'
	String get nfs => 'Browse a file export on an NFS server.';

	/// en: 'Discover and play media from a DLNA server on your network.'
	String get dlna => 'Discover and play media from a DLNA server on your network.';

	/// en: 'Browse and open media files from your Google Drive.'
	String get googleDrive => 'Browse and open media files from your Google Drive.';

	/// en: 'Browse and open media files from your Microsoft OneDrive.'
	String get oneDrive => 'Browse and open media files from your Microsoft OneDrive.';

	/// en: 'Browse and open media files from your Dropbox.'
	String get dropbox => 'Browse and open media files from your Dropbox.';

	/// en: 'Browse and open files in an S3-compatible bucket.'
	String get s3 => 'Browse and open files in an S3-compatible bucket.';

	/// en: 'Browse an OPDS catalog and open supported books and comics.'
	String get opds => 'Browse an OPDS catalog and open supported books and comics.';

	/// en: 'Listen to audiobooks and podcasts from your Audiobookshelf server.'
	String get audiobookshelf => 'Listen to audiobooks and podcasts from your Audiobookshelf server.';

	/// en: 'Read ebooks and stream audiobooks from your BookOrbit library.'
	String get bookorbit => 'Read ebooks and stream audiobooks from your BookOrbit library.';

	/// en: 'Browse and read comics from your Komga library.'
	String get komga => 'Browse and read comics from your Komga library.';

	/// en: 'Browse and stream music from an OpenSubsonic server.'
	String get openSubsonic => 'Browse and stream music from an OpenSubsonic server.';

	/// en: 'Find podcasts, subscribe to RSS feeds, and listen in Pleazyng.'
	String get podcasts => 'Find podcasts, subscribe to RSS feeds, and listen in Pleazyng.';

	/// en: 'Bring in your reading shelves and sync supported reading activity.'
	String get hardcover => 'Bring in your reading shelves and sync supported reading activity.';

	/// en: 'Browse catalogs and use supported streams from Stremio-compatible add-ons.'
	String get stremio => appleStoreRestricted ? '' : ('Browse catalogs and use supported streams from Stremio-compatible add-ons.');
}

// Path: streaming
class Translations$streaming$en {
	Translations$streaming$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cloud & add-on streaming'
	String get title => appleStoreRestricted ? '' : ('Cloud & add-on streaming');

	/// en: 'Debrid accounts let you browse files already in your cloud and resolve supported streams; Stremio-compatible add-ons add stream choices to movie and episode details. Connections stay private to this profile and encrypted on this device.'
	String get subtitle => appleStoreRestricted ? '' : ('Debrid accounts let you browse files already in your cloud and resolve supported streams; Stremio-compatible add-ons add stream choices to movie and episode details. Connections stay private to this profile and encrypted on this device.');

	/// en: '${count} connected source(s)'
	String connectionsConfigured({required Object count}) => appleStoreRestricted ? '' : ('${count} connected source(s)');

	/// en: 'Couldn't unlock the saved streaming settings. Unlock the device, then try again before changing connections.'
	String get settingsLoadFailed => appleStoreRestricted ? '' : ('Couldn\'t unlock the saved streaming settings. Unlock the device, then try again before changing connections.');

	/// en: 'These saved connections can't be unlocked. Clear them to reconnect services.'
	String get settingsUnreadable => appleStoreRestricted ? '' : ('These saved connections can\'t be unlocked. Clear them to reconnect services.');

	/// en: 'Clear saved settings'
	String get clearUnreadableSettings => appleStoreRestricted ? '' : ('Clear saved settings');

	/// en: 'Clear saved streaming settings?'
	String get clearUnreadableSettingsConfirm => appleStoreRestricted ? '' : ('Clear saved streaming settings?');

	/// en: 'This removes every saved provider account and add-on address from this profile. It can't be undone.'
	String get clearUnreadableSettingsBody => appleStoreRestricted ? '' : ('This removes every saved provider account and add-on address from this profile. It can\'t be undone.');

	/// en: 'Couldn't clear the saved streaming settings. Unlock the device and try again.'
	String get clearUnreadableSettingsFailed => appleStoreRestricted ? '' : ('Couldn\'t clear the saved streaming settings. Unlock the device and try again.');

	/// en: 'Retry loading connections'
	String get retrySettingsLoad => appleStoreRestricted ? '' : ('Retry loading connections');

	/// en: 'Stremio-compatible add-ons'
	String get addons => appleStoreRestricted ? '' : ('Stremio-compatible add-ons');

	/// en: 'Import from Stremio or connect by manifest URL. Browse catalogs in Explore and use streams from supported title details.'
	String get addonsDescription => appleStoreRestricted ? '' : ('Import from Stremio or connect by manifest URL. Browse catalogs in Explore and use streams from supported title details.');

	/// en: 'This catalog couldn't be loaded. Refresh to try again.'
	String get catalogLoadFailed => appleStoreRestricted ? '' : ('This catalog couldn\'t be loaded. Refresh to try again.');

	/// en: 'Choose the required filters to browse this catalog.'
	String get catalogFiltersRequired => appleStoreRestricted ? '' : ('Choose the required filters to browse this catalog.');

	/// en: 'Required'
	String get catalogRequiredLabel => appleStoreRestricted ? '' : ('Required');

	/// en: 'Import from Stremio'
	String get importFromStremio => appleStoreRestricted ? '' : ('Import from Stremio');

	/// en: 'Scan the QR code or open the link, sign in on Stremio, then approve access. Pleazyng only reads your add-on list; it never asks for your password or changes your Stremio settings.'
	String get stremioImportInstructions => appleStoreRestricted ? '' : ('Scan the QR code or open the link, sign in on Stremio, then approve access. Pleazyng only reads your add-on list; it never asks for your password or changes your Stremio settings.');

	/// en: 'Open Stremio account link'
	String get stremioImportOpen => appleStoreRestricted ? '' : ('Open Stremio account link');

	/// en: 'Link code'
	String get stremioImportCode => appleStoreRestricted ? '' : ('Link code');

	/// en: 'Choose add-ons'
	String get stremioImportPreviewTitle => appleStoreRestricted ? '' : ('Choose add-ons');

	/// en: 'Select the add-ons to connect to Pleazyng. Only secure HTTPS add-ons are available in this import.'
	String get stremioImportPreviewBody => appleStoreRestricted ? '' : ('Select the add-ons to connect to Pleazyng. Only secure HTTPS add-ons are available in this import.');

	/// en: 'Skipped ${count} add-on(s) with an unsupported or unsecured address.'
	String stremioImportIgnored({required Object count}) => appleStoreRestricted ? '' : ('Skipped ${count} add-on(s) with an unsupported or unsecured address.');

	/// en: 'Catalogs'
	String get stremioCatalogs => appleStoreRestricted ? '' : ('Catalogs');

	/// en: 'Streams'
	String get stremioStreams => appleStoreRestricted ? '' : ('Streams');

	/// en: 'Add selected (${count})'
	String stremioImportAddSelected({required Object count}) => appleStoreRestricted ? '' : ('Add selected (${count})');

	/// en: 'Connected ${count} add-on(s) from Stremio.'
	String stremioImportAdded({required Object count}) => appleStoreRestricted ? '' : ('Connected ${count} add-on(s) from Stremio.');

	/// en: 'Connected ${added} add-on(s); ${failed} couldn't be connected.'
	String stremioImportPartial({required Object added, required Object failed}) => appleStoreRestricted ? '' : ('Connected ${added} add-on(s); ${failed} couldn\'t be connected.');

	/// en: 'Couldn't import add-ons from Stremio. Try again.'
	String get stremioImportFailed => appleStoreRestricted ? '' : ('Couldn\'t import add-ons from Stremio. Try again.');

	/// en: 'Stremio approval timed out. Start the import again.'
	String get stremioImportTimedOut => appleStoreRestricted ? '' : ('Stremio approval timed out. Start the import again.');

	/// en: 'No new compatible add-ons were found in this Stremio account.'
	String get stremioImportEmpty => appleStoreRestricted ? '' : ('No new compatible add-ons were found in this Stremio account.');

	/// en: 'Remove an add-on before importing more.'
	String get stremioImportLimitReached => appleStoreRestricted ? '' : ('Remove an add-on before importing more.');

	/// en: 'Add by manifest URL'
	String get addByManifestUrl => appleStoreRestricted ? '' : ('Add by manifest URL');

	/// en: 'Add add-on'
	String get addAddon => appleStoreRestricted ? '' : ('Add add-on');

	/// en: 'Add-on manifest URL'
	String get manifestUrl => appleStoreRestricted ? '' : ('Add-on manifest URL');

	/// en: 'Paste the add-on's manifest URL. Pleazyng checks for supported catalogs or stream resources before connecting.'
	String get manifestUrlHint => appleStoreRestricted ? '' : ('Paste the add-on\'s manifest URL. Pleazyng checks for supported catalogs or stream resources before connecting.');

	/// en: 'Allow an unsecured HTTP address'
	String get allowHttp => appleStoreRestricted ? '' : ('Allow an unsecured HTTP address');

	/// en: 'Use only for a trusted add-on on your private network.'
	String get allowHttpDescription => appleStoreRestricted ? '' : ('Use only for a trusted add-on on your private network.');

	/// en: 'Connect add-on'
	String get installAddon => appleStoreRestricted ? '' : ('Connect add-on');

	/// en: 'Add-on connected'
	String get addonInstalled => appleStoreRestricted ? '' : ('Add-on connected');

	/// en: 'Add-on removed'
	String get addonRemoved => appleStoreRestricted ? '' : ('Add-on removed');

	/// en: 'Enable add-on'
	String get addonToggle => appleStoreRestricted ? '' : ('Enable add-on');

	/// en: 'No add-ons connected yet'
	String get addonEmpty => appleStoreRestricted ? '' : ('No add-ons connected yet');

	/// en: 'Pleazyng couldn't connect to that add-on. Check the manifest URL and try again.'
	String get addonError => appleStoreRestricted ? '' : ('Pleazyng couldn\'t connect to that add-on. Check the manifest URL and try again.');

	/// en: 'Install only add-ons you trust. An add-on can receive the title you ask it to search and can return third-party stream links.'
	String get addonPrivacy => appleStoreRestricted ? '' : ('Install only add-ons you trust. An add-on can receive the title you ask it to search and can return third-party stream links.');

	/// en: 'Real-Debrid'
	String get realDebrid => appleStoreRestricted ? '' : ('Real-Debrid');

	/// en: 'Resolve torrent-backed streams through your Real-Debrid account.'
	String get realDebridDescription => appleStoreRestricted ? '' : ('Resolve torrent-backed streams through your Real-Debrid account.');

	/// en: 'Connect with QR code'
	String get connectRealDebrid => appleStoreRestricted ? '' : ('Connect with QR code');

	/// en: 'Connected as ${username}'
	String realDebridConnected({required Object username}) => appleStoreRestricted ? '' : ('Connected as ${username}');

	/// en: 'Scan the QR code or open the address, then enter this activation code to connect Pleazyng:'
	String get realDebridInstructions => appleStoreRestricted ? '' : ('Scan the QR code or open the address, then enter this activation code to connect Pleazyng:');

	/// en: 'Open Real-Debrid to activate'
	String get realDebridActivate => appleStoreRestricted ? '' : ('Open Real-Debrid to activate');

	/// en: 'Activation code'
	String get realDebridCode => appleStoreRestricted ? '' : ('Activation code');

	/// en: 'Couldn't connect to Real-Debrid. Try again.'
	String get realDebridConnectFailed => appleStoreRestricted ? '' : ('Couldn\'t connect to Real-Debrid. Try again.');

	/// en: 'AllDebrid'
	String get allDebrid => appleStoreRestricted ? '' : ('AllDebrid');

	/// en: 'Resolve torrent-backed streams through your AllDebrid account.'
	String get allDebridDescription => appleStoreRestricted ? '' : ('Resolve torrent-backed streams through your AllDebrid account.');

	/// en: 'Connect with QR code'
	String get connectAllDebrid => appleStoreRestricted ? '' : ('Connect with QR code');

	/// en: 'Scan the QR code or open the address to approve Pleazyng. Keep this screen open while it connects:'
	String get allDebridInstructions => appleStoreRestricted ? '' : ('Scan the QR code or open the address to approve Pleazyng. Keep this screen open while it connects:');

	/// en: 'Open AllDebrid to activate'
	String get allDebridActivate => appleStoreRestricted ? '' : ('Open AllDebrid to activate');

	/// en: 'Activation PIN'
	String get allDebridCode => appleStoreRestricted ? '' : ('Activation PIN');

	/// en: 'Couldn't connect to AllDebrid. Try again.'
	String get allDebridConnectFailed => appleStoreRestricted ? '' : ('Couldn\'t connect to AllDebrid. Try again.');

	/// en: 'Premiumize'
	String get premiumize => appleStoreRestricted ? '' : ('Premiumize');

	/// en: 'Resolve cached torrent streams and files through Premiumize.'
	String get premiumizeDescription => appleStoreRestricted ? '' : ('Resolve cached torrent streams and files through Premiumize.');

	/// en: 'TorBox'
	String get torbox => appleStoreRestricted ? '' : ('TorBox');

	/// en: 'Resolve cached torrent streams and files through TorBox.'
	String get torboxDescription => appleStoreRestricted ? '' : ('Resolve cached torrent streams and files through TorBox.');

	/// en: 'Connect with API key'
	String get connectApiKey => appleStoreRestricted ? '' : ('Connect with API key');

	/// en: 'Connect ${service}'
	String apiKeyTitle({required Object service}) => appleStoreRestricted ? '' : ('Connect ${service}');

	/// en: 'API key'
	String get apiKey => appleStoreRestricted ? '' : ('API key');

	/// en: 'Paste the API key from your ${service} account settings. Pleazyng encrypts it on this device and keeps it private to this profile.'
	String apiKeyHint({required Object service}) => appleStoreRestricted ? '' : ('Paste the API key from your ${service} account settings. Pleazyng encrypts it on this device and keeps it private to this profile.');

	/// en: 'Couldn't verify that API key. Check it and try again.'
	String get apiKeyConnectFailed => appleStoreRestricted ? '' : ('Couldn\'t verify that API key. Check it and try again.');

	/// en: 'Connected as ${username}'
	String accountConnected({required Object username}) => appleStoreRestricted ? '' : ('Connected as ${username}');

	/// en: 'Connect a debrid service to play this torrent stream.'
	String get streamNeedsProvider => appleStoreRestricted ? '' : ('Connect a debrid service to play this torrent stream.');

	/// en: 'Play via debrid'
	String get playViaProvider => appleStoreRestricted ? '' : ('Play via debrid');

	/// en: 'Disconnect ${service}?'
	String disconnectConfirm({required Object service}) => appleStoreRestricted ? '' : ('Disconnect ${service}?');

	/// en: 'Pleazyng will remove this device's authorization. Your provider files and transfers stay untouched.'
	String get disconnectBody => appleStoreRestricted ? '' : ('Pleazyng will remove this device\'s authorization. Your provider files and transfers stay untouched.');

	/// en: 'Choose a stream'
	String get streamsTitle => appleStoreRestricted ? '' : ('Choose a stream');

	/// en: 'No streams were found for this title.'
	String get noStreams => appleStoreRestricted ? '' : ('No streams were found for this title.');

	/// en: 'Manage streaming services'
	String get manageConnections => appleStoreRestricted ? '' : ('Manage streaming services');

	/// en: '${count} subtitle track(s)'
	String subtitleTracks({required Object count}) => appleStoreRestricted ? '' : ('${count} subtitle track(s)');

	/// en: 'Choose a subtitle'
	String get chooseSubtitle => appleStoreRestricted ? '' : ('Choose a subtitle');

	/// en: 'Choose a debrid service'
	String get chooseProvider => appleStoreRestricted ? '' : ('Choose a debrid service');

	/// en: 'No subtitle'
	String get subtitleOff => appleStoreRestricted ? '' : ('No subtitle');

	/// en: 'Some add-ons couldn't be reached.'
	String get streamLookupPartial => appleStoreRestricted ? '' : ('Some add-ons couldn\'t be reached.');

	/// en: 'Couldn't check the connected add-ons.'
	String get streamLookupFailed => appleStoreRestricted ? '' : ('Couldn\'t check the connected add-ons.');

	/// en: 'Open external link'
	String get streamOpenExternal => appleStoreRestricted ? '' : ('Open external link');

	/// en: 'Preparing through your debrid service…'
	String get streamPrepare => appleStoreRestricted ? '' : ('Preparing through your debrid service…');

	/// en: 'This stream couldn't be prepared. Check the connected account and try another source.'
	String get streamPrepareFailed => appleStoreRestricted ? '' : ('This stream couldn\'t be prepared. Check the connected account and try another source.');

	/// en: 'This stream format isn't supported by the in-app player.'
	String get streamUnsupported => appleStoreRestricted ? '' : ('This stream format isn\'t supported by the in-app player.');

	/// en: 'Choose an episode before searching for a stream.'
	String get remoteNeedsEpisode => appleStoreRestricted ? '' : ('Choose an episode before searching for a stream.');

	/// en: 'This episode is missing its season or episode number.'
	String get remoteNeedsEpisodeNumber => appleStoreRestricted ? '' : ('This episode is missing its season or episode number.');

	/// en: 'Pleazyng couldn't find an IMDb or TMDB ID for this title.'
	String get remoteNeedsExternalId => appleStoreRestricted ? '' : ('Pleazyng couldn\'t find an IMDb or TMDB ID for this title.');

	/// en: 'Watch with connected services'
	String get watchWithServices => appleStoreRestricted ? '' : ('Watch with connected services');

	/// en: 'Choose episode'
	String get chooseEpisode => appleStoreRestricted ? '' : ('Choose episode');

	/// en: 'Episodes'
	String get episodes => appleStoreRestricted ? '' : ('Episodes');

	/// en: 'Season ${season}, episode ${episode}'
	String episodePosition({required Object season, required Object episode}) => appleStoreRestricted ? '' : ('Season ${season}, episode ${episode}');

	/// en: 'Opens available streams for this episode.'
	String get episodeStreamHint => appleStoreRestricted ? '' : ('Opens available streams for this episode.');

	/// en: 'Cloud files'
	String get cloudFiles => appleStoreRestricted ? '' : ('Cloud files');

	/// en: 'Browse files'
	String get browseCloud => appleStoreRestricted ? '' : ('Browse files');

	/// en: 'No ready video files were found in this account.'
	String get cloudEmpty => appleStoreRestricted ? '' : ('No ready video files were found in this account.');

	/// en: 'Couldn't load cloud files. Check the connection and retry.'
	String get cloudLoadFailed => appleStoreRestricted ? '' : ('Couldn\'t load cloud files. Check the connection and retry.');

	/// en: 'Debrid providers'
	String get providers => appleStoreRestricted ? '' : ('Debrid providers');

	/// en: 'Play torrents on this device'
	String get nativePeerTitle => appleStoreRestricted ? '' : ('Play torrents on this device');

	/// en: 'Play on this device'
	String get nativePeerPlay => appleStoreRestricted ? '' : ('Play on this device');

	/// en: 'Use peers when a cloud provider is unavailable. Peers can see your IP address. Temporary files share the configured storage limit; free space is checked before playback. Uploads up to 256 KB/s while playing; stops when playback ends.'
	String get nativePeerHelp => appleStoreRestricted ? '' : ('Use peers when a cloud provider is unavailable. Peers can see your IP address. Temporary files share the configured storage limit; free space is checked before playback. Uploads up to 256 KB/s while playing; stops when playback ends.');

	/// en: 'Available sources'
	String get availableCopies => appleStoreRestricted ? '' : ('Available sources');

	/// en: '${count} sources'
	String availableCopiesCount({required Object count}) => appleStoreRestricted ? '' : ('${count} sources');

	/// en: 'Finding your server and cloud copies…'
	String get canonicalIndexing => appleStoreRestricted ? '' : ('Finding your server and cloud copies…');

	/// en: 'Preparation continues when the app is closed. Your device decides when to run it.'
	String get preparationBackground => appleStoreRestricted ? '' : ('Preparation continues when the app is closed. Your device decides when to run it.');

	/// en: 'This device can resume preparation while Pleazyng is open.'
	String get preparationForeground => appleStoreRestricted ? '' : ('This device can resume preparation while Pleazyng is open.');

	/// en: 'Preparation'
	String get preparationQueue => appleStoreRestricted ? '' : ('Preparation');
}

// Path: addServer
class Translations$addServer$en {
	Translations$addServer$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Add ${product} server'
	String addMediaBrowserTitle({required Object product}) => 'Add ${product} server';

	/// en: 'Server URLs'
	String get serverUrls => 'Server URLs';

	/// en: 'Multiple URLs allowed, separated by commas.'
	String get serverUrlsHelper => 'Multiple URLs allowed, separated by commas.';

	/// en: 'Find server'
	String get findServer => 'Find server';

	/// en: 'Looking for local ${product} servers...'
	String searchingLocalMediaBrowserServers({required Object product}) => 'Looking for local ${product} servers...';

	/// en: 'Local ${product} servers'
	String localMediaBrowserServers({required Object product}) => 'Local ${product} servers';

	/// en: 'Username'
	String get username => 'Username';

	/// en: 'Password'
	String get password => 'Password';

	/// en: 'Sign in'
	String get signIn => 'Sign in';

	/// en: 'Change'
	String get change => 'Change';

	/// en: 'Required'
	String get required => 'Required';

	/// en: 'Could not reach the server: ${error}'
	String couldNotReachServer({required Object error}) => 'Could not reach the server: ${error}';

	/// en: 'Sign-in failed: ${error}'
	String signInFailed({required Object error}) => 'Sign-in failed: ${error}';

	/// en: 'Quick Connect failed: ${error}'
	String quickConnectFailed({required Object error}) => 'Quick Connect failed: ${error}';

	/// en: 'Sign in with Plex'
	String get addPlexTitle => 'Sign in with Plex';

	/// en: 'PIN expired before sign-in. Please try again.'
	String get pinExpired => 'PIN expired before sign-in. Please try again.';

	/// en: 'Failed to register account: ${error}'
	String failedToRegisterAccount({required Object error}) => 'Failed to register account: ${error}';

	/// en: 'Enter your ${product} server URL'
	String enterMediaBrowserUrlError({required Object product}) => 'Enter your ${product} server URL';

	/// en: 'Add connection'
	String get addConnectionTitle => 'Add connection';

	/// en: 'Add to ${name}'
	String addConnectionTitleScoped({required Object name}) => 'Add to ${name}';

	/// en: 'Sign in with Plex'
	String get signInWithPlexCard => 'Sign in with Plex';

	/// en: 'Authorize this device. Shared servers are added.'
	String get signInWithPlexCardSubtitle => 'Authorize this device. Shared servers are added.';

	/// en: 'Authorize a Plex account. Home users become profiles.'
	String get signInWithPlexCardSubtitleScoped => 'Authorize a Plex account. Home users become profiles.';

	/// en: 'Connect to ${product}'
	String connectToMediaBrowserCard({required Object product}) => 'Connect to ${product}';

	/// en: 'Enter your server URL, username, and password.'
	String get connectToMediaBrowserCardSubtitle => 'Enter your server URL, username, and password.';

	/// en: 'Sign in to your ${product} server. Binds to ${name}.'
	String connectToMediaBrowserCardSubtitleScoped({required Object product, required Object name}) => 'Sign in to your ${product} server. Binds to ${name}.';

	/// en: 'Borrow from another profile'
	String get borrowFromAnotherProfile => 'Borrow from another profile';

	/// en: 'Reuse another profile's connection. PIN-protected profiles require a PIN.'
	String get borrowFromAnotherProfileSubtitle => 'Reuse another profile\'s connection. PIN-protected profiles require a PIN.';

	/// en: 'Invalid username or password'
	String get invalidCredentials => 'Invalid username or password';

	/// en: 'The authentication response was not valid JSON'
	String get authResponseNotJson => 'The authentication response was not valid JSON';

	/// en: 'The sign-in response from the server was incomplete'
	String get authResponseIncomplete => 'The sign-in response from the server was incomplete';

	/// en: 'Quick Connect was rejected by the server'
	String get quickConnectRejected => 'Quick Connect was rejected by the server';

	/// en: 'The Quick Connect response was not valid JSON'
	String get quickConnectNotJson => 'The Quick Connect response was not valid JSON';

	/// en: 'The Quick Connect response is missing a code or secret'
	String get quickConnectMissingFields => 'The Quick Connect response is missing a code or secret';

	/// en: 'Quick Connect polling was rejected by the server'
	String get quickConnectPollRejected => 'Quick Connect polling was rejected by the server';

	/// en: 'The server did not respond in time'
	String get serverTimedOut => 'The server did not respond in time';

	/// en: 'The server response was not valid JSON'
	String get responseNotJson => 'The server response was not valid JSON';

	/// en: 'The response is missing an ID or server name — is this a ${product} server?'
	String responseMissingIdentity({required Object product}) => 'The response is missing an ID or server name — is this a ${product} server?';

	/// en: 'Could not reach the server: ${error}'
	String probeFailed({required Object error}) => 'Could not reach the server: ${error}';

	/// en: 'Enter at least one ${product} server URL'
	String enterAtLeastOneUrl({required Object product}) => 'Enter at least one ${product} server URL';

	/// en: 'No reachable ${product} server was found'
	String noReachableServer({required Object product}) => 'No reachable ${product} server was found';

	/// en: 'These URLs point to different ${product} servers'
	String urlsPointToDifferentServers({required Object product}) => 'These URLs point to different ${product} servers';

	/// en: 'This URL does not match the ${product} server'
	String urlDoesNotMatchServer({required Object product}) => 'This URL does not match the ${product} server';

	/// en: 'The server redirected to an unsupported URL'
	String get redirectUnsupported => 'The server redirected to an unsupported URL';

	/// en: 'The server redirected to a different host. Enter the final ${product} URL directly.'
	String redirectDifferentHost({required Object product}) => 'The server redirected to a different host. Enter the final ${product} URL directly.';

	/// en: 'The server redirected from HTTPS to an insecure URL'
	String get redirectInsecure => 'The server redirected from HTTPS to an insecure URL';

	/// en: 'The server redirected to an unsupported URL. Enter the final ${product} URL directly.'
	String redirectUnsupportedEnterFinal({required Object product}) => 'The server redirected to an unsupported URL. Enter the final ${product} URL directly.';

	/// en: 'Plex server URL'
	String get directPlexServerUrl => 'Plex server URL';

	/// en: 'Enter the local IP and port of your Plex Media Server.'
	String get directPlexServerUrlHelper => 'Enter the local IP and port of your Plex Media Server.';

	/// en: 'http://192.168.1.100:32400'
	String get directPlexServerUrlHint => 'http://192.168.1.100:32400';

	/// en: 'Plex Token (optional)'
	String get plexToken => 'Plex Token (optional)';

	/// en: 'Leave blank if access without auth is allowed on this server.'
	String get plexTokenHelper => 'Leave blank if access without auth is allowed on this server.';

	/// en: 'Authentication required. Please enter your Plex token (X-Plex-Token).'
	String get plexTokenRequired => 'Authentication required. Please enter your Plex token (X-Plex-Token).';

	/// en: 'Plex Media Server (Direct / Local)'
	String get connectDirectPlexCard => 'Plex Media Server (Direct / Local)';

	/// en: 'Connect directly using local IP or URL without plex.tv account.'
	String get connectDirectPlexCardSubtitle => 'Connect directly using local IP or URL without plex.tv account.';

	/// en: 'Connect directly using local IP or URL. Binds to ${name}.'
	String connectDirectPlexCardSubtitleScoped({required Object name}) => 'Connect directly using local IP or URL. Binds to ${name}.';

	/// en: 'Unencrypted connection'
	String get insecureTitle => 'Unencrypted connection';

	/// en: '$url uses HTTP. People on the network may read or change your password, tokens and media. Use HTTPS when available. Only continue if you trust this network and accept the risk.'
	String insecureDescription({required Object url}) => '${url} uses HTTP. People on the network may read or change your password, tokens and media. Use HTTPS when available. Only continue if you trust this network and accept the risk.';

	/// en: 'Allow HTTP'
	String get allowHttp => 'Allow HTTP';

	/// en: 'Use HTTPS or explicitly allow an unencrypted connection.'
	String get httpsRequired => 'Use HTTPS or explicitly allow an unencrypted connection.';
}

// Path: cast
class Translations$cast$en {
	Translations$cast$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Return playback to this device'
	String get returnPlayback => 'Return playback to this device';

	/// en: 'Transfer queue to Chromecast'
	String get transferQueue => 'Transfer queue to Chromecast';

	/// en: 'Cast to a device'
	String get chooseDevice => 'Cast to a device';

	/// en: 'Searching for Cast devices…'
	String get searching => 'Searching for Cast devices…';

	/// en: 'Connected to ${device}'
	String connectedTo({required Object device}) => 'Connected to ${device}';

	/// en: 'Cast device'
	String get device => 'Cast device';

	/// en: 'Ready to cast'
	String get readyToCast => 'Ready to cast';

	/// en: 'The media server is not available.'
	String get serverNotAvailable => 'The media server is not available.';

	/// en: 'Stop casting'
	String get stopCasting => 'Stop casting';

	/// en: 'Could not start casting. Check the server and try again.'
	String get startFailed => 'Could not start casting. Check the server and try again.';
}

// Path: automation
class Translations$automation$en {
	Translations$automation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'There is no active video session to control.'
	String get noActivePlayback => 'There is no active video session to control.';
}

// Path: notifications
class Translations$notifications$en {
	Translations$notifications$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'New episode'
	String get newEpisodeTitle => 'New episode';

	/// en: '${show} · ${episode}'
	String newEpisodeBody({required Object show, required Object episode}) => '${show} · ${episode}';
}

// Path: appAccess
class Translations$appAccess$en {
	Translations$appAccess$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Try every feature free for 31 days'
	String get title => 'Try every feature free for 31 days';

	/// en: 'Start a 31-day trial with full access to every Pleazyng feature. There is no charge during the trial and no subscription. After the trial, one lifetime purchase at your store's price unlocks Pleazyng for life.'
	String get description => 'Start a 31-day trial with full access to every Pleazyng feature. There is no charge during the trial and no subscription. After the trial, one lifetime purchase at your store\'s price unlocks Pleazyng for life.';

	/// en: 'Start a free 31-day trial with full access. Trial access ends after 31 days. There is no subscription or automatic charge. After the trial, access ends unless you choose a one-time lifetime purchase for ${price}.'
	String appleTrialDisclosure({required Object price}) => 'Start a free 31-day trial with full access. Trial access ends after 31 days. There is no subscription or automatic charge. After the trial, access ends unless you choose a one-time lifetime purchase for ${price}.';

	/// en: 'Unlock every feature in Pleazyng for life with one purchase at your store's price. There is no subscription.'
	String get trialEndedDescription => 'Unlock every feature in Pleazyng for life with one purchase at your store\'s price. There is no subscription.';

	/// en: 'Start my 31-day free trial'
	String get startTrial => 'Start my 31-day free trial';

	/// en: 'Your 31-day full-feature trial is active.'
	String get trialActive => 'Your 31-day full-feature trial is active.';

	/// en: 'Your 31-day trial has ended'
	String get trialEnded => 'Your 31-day trial has ended';

	/// en: 'Couldn't save the trial on this device. Please try again.'
	String get trialStartFailed => 'Couldn\'t save the trial on this device. Please try again.';

	/// en: 'The 31-day trial is not available from the App Store right now.'
	String get trialProductNotFound => 'The 31-day trial is not available from the App Store right now.';

	/// en: 'The App Store returned an invalid 31-day trial offer. You can still buy lifetime access.'
	String get trialProductInvalid => 'The App Store returned an invalid 31-day trial offer. You can still buy lifetime access.';

	/// en: 'Pleazyng unlocked for life'
	String get lifetimeTitle => 'Pleazyng unlocked for life';

	/// en: 'Thanks! You have lifetime access to every Pleazyng feature.'
	String get lifetimeBody => 'Thanks! You have lifetime access to every Pleazyng feature.';

	/// en: 'Pleazyng lifetime access'
	String get manageTitle => 'Pleazyng lifetime access';

	/// en: 'Try every feature free for 31 days, then unlock everything for life with one payment at your store's price.'
	String get manageDescription => 'Try every feature free for 31 days, then unlock everything for life with one payment at your store\'s price.';

	/// en: 'Unlock every feature for ${price}'
	String buy({required Object price}) => 'Unlock every feature for ${price}';

	/// en: 'Loading store price...'
	String get loadingPrice => 'Loading store price...';

	/// en: 'Retry price lookup'
	String get retryPrice => 'Retry price lookup';

	/// en: 'Restore lifetime purchase'
	String get restore => 'Restore lifetime purchase';

	/// en: 'Your purchase is waiting for payment or approval. Lifetime access unlocks as soon as the store completes it.'
	String get pending => 'Your purchase is waiting for payment or approval. Lifetime access unlocks as soon as the store completes it.';

	/// en: 'Purchases aren't available. Check that you're signed in to the store and purchases are allowed on this device.'
	String get storeUnavailable => 'Purchases aren\'t available. Check that you\'re signed in to the store and purchases are allowed on this device.';

	/// en: 'The Pleazyng lifetime unlock isn't available in this store yet.'
	String get productNotFound => 'The Pleazyng lifetime unlock isn\'t available in this store yet.';

	/// en: 'Couldn't load the store price. Check your connection and try again.'
	String get productQueryFailed => 'Couldn\'t load the store price. Check your connection and try again.';

	/// en: 'The purchase didn't go through. Try again.'
	String get purchaseFailed => 'The purchase didn\'t go through. Try again.';

	/// en: 'Couldn't reach the store to restore your purchase. Try again.'
	String get restoreFailed => 'Couldn\'t reach the store to restore your purchase. Try again.';

	/// en: 'No Pleazyng lifetime purchase was found for this store account.'
	String get nothingToRestore => 'No Pleazyng lifetime purchase was found for this store account.';

	/// en: 'Try every Pleazyng feature free for 31 days, then unlock lifetime access for USD 2.99 with one payment. No subscription or automatic charge.'
	String get lgPaymentwallDescription => 'Try every Pleazyng feature free for 31 days, then unlock lifetime access for USD 2.99 with one payment. No subscription or automatic charge.';

	/// en: 'Unlock every Pleazyng feature for life with one USD 2.99 payment. No subscription or automatic charge.'
	String get lgPaymentwallTrialEndedDescription => 'Unlock every Pleazyng feature for life with one USD 2.99 payment. No subscription or automatic charge.';

	/// en: 'Finish checkout in the browser, return to Pleazyng, then restore to verify your purchase.'
	String get lgPaymentwallPending => 'Finish checkout in the browser, return to Pleazyng, then restore to verify your purchase.';

	/// en: 'The LG payment service is temporarily unavailable. Try again later.'
	String get lgPaymentwallUnavailable => 'The LG payment service is temporarily unavailable. Try again later.';

	/// en: 'Couldn't verify lifetime access right now. Check your connection and try Restore again.'
	String get lgPaymentwallRestoreFailed => 'Couldn\'t verify lifetime access right now. Check your connection and try Restore again.';

	/// en: 'No verified Pleazyng lifetime purchase was found for this recovery identity.'
	String get lgPaymentwallNothingToRestore => 'No verified Pleazyng lifetime purchase was found for this recovery identity.';

	/// en: 'Couldn't open the LG checkout. Try again.'
	String get lgPaymentwallPurchaseFailed => 'Couldn\'t open the LG checkout. Try again.';

	/// en: 'Save your recovery code'
	String get lgRecoveryTitle => 'Save your recovery code';

	/// en: 'This code can restore your lifetime purchase on another TV if this TV's secure storage is lost. Save it somewhere private before checkout.'
	String get lgRecoveryInstructions => 'This code can restore your lifetime purchase on another TV if this TV\'s secure storage is lost. Save it somewhere private before checkout.';

	/// en: 'Anyone with this code can restore access to your purchase. Pleazyng cannot recover it for you.'
	String get lgRecoveryWarning => 'Anyone with this code can restore access to your purchase. Pleazyng cannot recover it for you.';

	/// en: 'Recovery code'
	String get lgRecoveryCodeLabel => 'Recovery code';

	/// en: 'This recovery code is invalid or has a typing error.'
	String get lgRecoveryCodeInvalid => 'This recovery code is invalid or has a typing error.';

	/// en: 'I saved this recovery code somewhere private'
	String get lgRecoverySaved => 'I saved this recovery code somewhere private';

	/// en: 'Continue to checkout'
	String get lgRecoveryContinue => 'Continue to checkout';

	/// en: 'Copy code'
	String get lgRecoveryCopy => 'Copy code';

	/// en: 'Restore with a recovery code'
	String get lgRecoveryImportTitle => 'Restore with a recovery code';

	/// en: 'Enter the saved code to verify and restore your lifetime purchase.'
	String get lgRecoveryImportInstructions => 'Enter the saved code to verify and restore your lifetime purchase.';

	/// en: 'This TV already has a saved recovery identity. Your current access remains recoverable with its original code.'
	String get lgRecoverySwitchWarning => 'This TV already has a saved recovery identity. Your current access remains recoverable with its original code.';

	/// en: 'Switch this TV to the entered recovery identity'
	String get lgRecoveryConfirmSwitch => 'Switch this TV to the entered recovery identity';

	/// en: 'Verify and restore'
	String get lgRecoveryRestore => 'Verify and restore';

	/// en: 'Show recovery code'
	String get lgRecoveryShow => 'Show recovery code';

	/// en: 'Store review access'
	String get reviewAccess => 'Store review access';

	/// en: 'Store review access active'
	String get reviewAccessActive => 'Store review access active';

	/// en: 'Enter the review code provided in the store review instructions. This does not make a purchase.'
	String get reviewAccessInstructions => 'Enter the review code provided in the store review instructions. This does not make a purchase.';

	/// en: 'Review code'
	String get reviewCode => 'Review code';

	/// en: 'The review code is invalid or expired.'
	String get reviewCodeInvalid => 'The review code is invalid or expired.';

	/// en: 'Activate'
	String get activateReviewAccess => 'Activate';

	/// en: 'Pleazyng account'
	String get accountTitle => 'Pleazyng account';

	/// en: 'Sign in to use your lifetime unlock on supported devices.'
	String get accountDescription => 'Sign in to use your lifetime unlock on supported devices.';

	/// en: 'Account name'
	String get accountName => 'Account name';

	/// en: 'Passphrase'
	String get accountPassphrase => 'Passphrase';

	/// en: 'Use 4–40 letters, numbers, dots, hyphens or underscores for your account name. Use at least 14 characters for your passphrase and save it somewhere secure.'
	String get accountRules => 'Use 4–40 letters, numbers, dots, hyphens or underscores for your account name. Use at least 14 characters for your passphrase and save it somewhere secure.';

	/// en: 'Sign in'
	String get accountSignIn => 'Sign in';

	/// en: 'Create account'
	String get accountCreate => 'Create account';

	/// en: 'Signed in as ${handle}'
	String accountSignedIn({required Object handle}) => 'Signed in as ${handle}';

	/// en: 'Lifetime access is linked to your Pleazyng account.'
	String get accountOwned => 'Lifetime access is linked to your Pleazyng account.';

	/// en: 'This account has no linked lifetime unlock.'
	String get accountNoUnlock => 'This account has no linked lifetime unlock.';

	/// en: 'Refresh account access'
	String get accountRefresh => 'Refresh account access';

	/// en: 'Link a purchase from this store'
	String get accountLinkPurchase => 'Link a purchase from this store';

	/// en: 'Copy account ID'
	String get accountCopyId => 'Copy account ID';

	/// en: 'Account ID copied.'
	String get accountIdCopied => 'Account ID copied.';

	/// en: 'Sign out'
	String get accountSignOut => 'Sign out';

	/// en: 'Delete Pleazyng account'
	String get accountDelete => 'Delete Pleazyng account';

	/// en: 'This will remove your account and its linked access from every device. You can still restore an eligible purchase through its original store. Gifted access is removed.'
	String get accountDeleteConfirm => 'This will remove your account and its linked access from every device. You can still restore an eligible purchase through its original store. Gifted access is removed.';

	/// en: 'Check your account name and passphrase.'
	String get accountInvalid => 'Check your account name and passphrase.';

	/// en: 'That account name is already in use.'
	String get accountNameUnavailable => 'That account name is already in use.';

	/// en: 'This purchase is already linked to another account, or this account has reached its purchase limit.'
	String get accountClaimConflict => 'This purchase is already linked to another account, or this account has reached its purchase limit.';

	/// en: 'Account access is temporarily unavailable. Try again.'
	String get accountUnavailable => 'Account access is temporarily unavailable. Try again.';

	/// en: 'No eligible lifetime purchase was found on this store account.'
	String get accountNoPurchase => 'No eligible lifetime purchase was found on this store account.';

	/// en: 'Sign in again to continue.'
	String get accountSignedOut => 'Sign in again to continue.';

	/// en: 'Show passphrase'
	String get accountShowPassword => 'Show passphrase';

	/// en: 'Hide passphrase'
	String get accountHidePassword => 'Hide passphrase';

	/// en: 'Gift lifetime access'
	String get giftTitle => 'Gift lifetime access';

	/// en: 'We’ll email a claim link to the recipient after the store confirms your payment. They’ll claim it with their own Pleazyng account.'
	String get giftDescription => 'We’ll email a claim link to the recipient after the store confirms your payment. They’ll claim it with their own Pleazyng account.';

	/// en: 'Recipient email'
	String get giftRecipient => 'Recipient email';

	/// en: 'Confirm recipient email'
	String get giftConfirmRecipient => 'Confirm recipient email';

	/// en: 'Enter the same valid email address in both fields.'
	String get giftEmailMismatch => 'Enter the same valid email address in both fields.';

	/// en: 'Buy for ${price}'
	String giftBuy({required Object price}) => 'Buy for ${price}';

	/// en: 'Gift checkout is currently unavailable.'
	String get giftUnavailable => 'Gift checkout is currently unavailable.';

	/// en: 'Confirming your gift purchase…'
	String get giftProcessing => 'Confirming your gift purchase…';

	/// en: 'The store is still processing your gift payment.'
	String get giftPending => 'The store is still processing your gift payment.';

	/// en: 'Gift confirmed. The claim email is queued for delivery.'
	String get giftQueued => 'Gift confirmed. The claim email is queued for delivery.';

	/// en: 'We couldn’t confirm the gift yet. Check your purchase before buying again.'
	String get giftRetryMessage => 'We couldn’t confirm the gift yet. Check your purchase before buying again.';

	/// en: 'The store refunded or revoked this gift purchase.'
	String get giftRevoked => 'The store refunded or revoked this gift purchase.';

	/// en: 'Check gift purchase'
	String get giftRetry => 'Check gift purchase';
}

// Path: detail
class Translations$detail$en {
	Translations$detail$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Ends at ${time}'
	String endsAt({required Object time}) => 'Ends at ${time}';
}

// Path: watchLink
class Translations$watchLink$en {
	Translations$watchLink$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Couldn't reach a Plex server for this link.'
	String get serverUnavailable => 'Couldn\'t reach a Plex server for this link.';

	/// en: 'Couldn't find this show or movie on your Plex servers.'
	String get notFound => 'Couldn\'t find this show or movie on your Plex servers.';

	/// en: 'This link matches items on more than one server. Add a server to the link.'
	String get ambiguous => 'This link matches items on more than one server. Add a server to the link.';

	/// en: 'Watch links currently support Plex servers only.'
	String get plexOnly => 'Watch links currently support Plex servers only.';

	/// en: 'Watch links can only open a show or a movie.'
	String get unsupportedItem => 'Watch links can only open a show or a movie.';

	/// en: 'Show watch link'
	String get menuItem => 'Show watch link';

	/// en: 'Watch link'
	String get dialogTitle => 'Watch link';

	/// en: 'Opening this link plays the next episode. Add &mode=shuffle to the end to play the show on shuffle.'
	String get dialogShowHint => 'Opening this link plays the next episode. Add &mode=shuffle to the end to play the show on shuffle.';

	/// en: 'Opening this link plays the movie.'
	String get dialogMovieHint => 'Opening this link plays the movie.';

	/// en: 'Copy'
	String get copy => 'Copy';

	/// en: 'Link copied'
	String get copied => 'Link copied';
}

// Path: homeLayout
class Translations$homeLayout$en {
	Translations$homeLayout$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Home layout'
	String get title => 'Home layout';

	/// en: 'Home reset to the original Pleazyng hero layout'
	String get resetToast => 'Home reset to the original Pleazyng hero layout';

	/// en: 'Reset hero layout to stock Pleazyng?'
	String get resetHeroTitle => 'Reset hero layout to stock Pleazyng?';

	/// en: 'Turns off every row's hero setting and brings back the single rotating banner at the top of Home, like before hero rows existed. Row order and which rows are shown are not affected.'
	String get resetHeroBody => 'Turns off every row\'s hero setting and brings back the single rotating banner at the top of Home, like before hero rows existed. Row order and which rows are shown are not affected.';

	/// en: 'Remove Home row?'
	String get removeRowTitle => 'Remove Home row?';

	/// en: '${title} will be deleted. This can't be undone.'
	String removeRowBody({required Object title}) => '${title} will be deleted. This can\'t be undone.';

	/// en: 'Sync'
	String get sync => 'Sync';

	/// en: 'Sync layout with your Plex account'
	String get syncAccountTitle => 'Sync layout with your Plex account';

	/// en: 'On: this device shares row order, rows, Hero and Auto-slide with your other devices.'
	String get syncAccountOn => 'On: this device shares row order, rows, Hero and Auto-slide with your other devices.';

	/// en: 'Off: this device keeps its own layout.'
	String get syncAccountOff => 'Off: this device keeps its own layout.';

	/// en: 'Sync now'
	String get syncNow => 'Sync now';

	/// en: 'Plex Home manager'
	String get plexHomeManager => 'Plex Home manager';

	/// en: 'Manage Plex rows in Pleazyng'
	String get managePlexRows => 'Manage Plex rows in Pleazyng';

	/// en: 'Open to organize the Home-selected rows'
	String get managePlexRowsDescription => 'Open to organize the Home-selected rows';

	/// en: 'Organize Home rows'
	String get organizeHomeRows => 'Organize Home rows';

	/// en: '${n} rows: move, Hero, Auto-slide, remove'
	String organizeHomeRowsDescription({required Object n}) => '${n} rows: move, Hero, Auto-slide, remove';

	/// en: 'Organize ${library} rows'
	String organizeLibraryRows({required Object library}) => 'Organize ${library} rows';

	/// en: 'Continue Watching + ${n} rows: move, Library, Home, Hero, Auto-slide'
	String organizeLibraryRowsDescription({required Object n}) => 'Continue Watching + ${n} rows: move, Library, Home, Hero, Auto-slide';

	/// en: 'Render as a hero card'
	String get renderAsHero => 'Render as a hero card';

	/// en: 'Only available when this row resolves to a single collection's actual titles'
	String get heroOnlySingleCollection => 'Only available when this row resolves to a single collection\'s actual titles';

	/// en: 'Hero'
	String get hero => 'Hero';

	/// en: 'Auto-slide'
	String get autoSlide => 'Auto-slide';

	/// en: 'Also slides on its own every few seconds. Arrows (PC) and d-pad (TV) always work and restart the timer.'
	String get autoSlideDescription => 'Also slides on its own every few seconds. Arrows (PC) and d-pad (TV) always work and restart the timer.';

	/// en: 'Also slides on its own every few seconds. Off: only moves when you click an arrow (PC) or press left/right on the remote (TV). Arrows and d-pad always work either way.'
	String get autoSlideEditDescription => 'Also slides on its own every few seconds. Off: only moves when you click an arrow (PC) or press left/right on the remote (TV). Arrows and d-pad always work either way.';

	/// en: 'Enable Hero first'
	String get enableHeroFirst => 'Enable Hero first';

	/// en: 'Show on Home screen'
	String get showOnHome => 'Show on Home screen';

	/// en: 'Home'
	String get home => 'Home';

	/// en: 'Remove from Home'
	String get removeFromHome => 'Remove from Home';

	/// en: 'Select Home rows below first.'
	String get selectRowsFirst => 'Select Home rows below first.';

	/// en: '${n} Plex-managed rows'
	String plexManagedRows({required Object n}) => '${n} Plex-managed rows';

	/// en: 'Continue Watching'
	String get continueWatching => 'Continue Watching';

	/// en: 'This library's own resume-progress row'
	String get continueWatchingLibraryDescription => 'This library\'s own resume-progress row';

	/// en: 'The resume-progress row shown on Home'
	String get continueWatchingHomeDescription => 'The resume-progress row shown on Home';

	/// en: 'The next unwatched episode row shown separately on Home'
	String get nextUpHomeDescription => 'The next unwatched episode row shown separately on Home';

	/// en: 'Library'
	String get library => 'Library';

	/// en: 'Show in Library Recommended'
	String get showInRecommended => 'Show in Library Recommended';

	/// en: 'Custom Plex row'
	String get customPlexRow => 'Custom Plex row';

	/// en: 'Check Library first — Hero needs somewhere to show'
	String get heroNeedsLibrary => 'Check Library first — Hero needs somewhere to show';

	/// en: 'Check Library or Home first — Hero needs somewhere to show'
	String get heroNeedsSurface => 'Check Library or Home first — Hero needs somewhere to show';

	/// en: 'Remove Hub'
	String get removeHub => 'Remove Hub';

	/// en: 'No Plex-managed rows returned for this library.'
	String get noPlexRows => 'No Plex-managed rows returned for this library.';

	/// en: 'Open details'
	String get openDetails => 'Open details';

	/// en: 'Hero cards'
	String get heroCards => 'Hero cards';

	/// en: 'Tapping a hero card'
	String get tapHeroCard => 'Tapping a hero card';

	/// en: 'TV remote: highlight Play button'
	String get tvPlayFocus => 'TV remote: highlight Play button';

	/// en: 'D-pad down stops on the Play button before moving to the next row. Off skips straight to the next row.'
	String get tvPlayFocusDescription => 'D-pad down stops on the Play button before moving to the next row. Off skips straight to the next row.';

	/// en: 'TV remote: loop hero cards'
	String get tvWrap => 'TV remote: loop hero cards';

	/// en: 'Right on the last card goes back to the first. Off stops at the last card. Left on the first card always goes to the sidebar.'
	String get tvWrapDescription => 'Right on the last card goes back to the first. Off stops at the last card. Left on the first card always goes to the sidebar.';

	/// en: 'Cast on hero banners'
	String get castOnHero => 'Cast on hero banners';

	/// en: 'Shows the cast along the bottom of a hero banner. Off keeps just the title and summary.'
	String get castOnHeroDescription => 'Shows the cast along the bottom of a hero banner. Off keeps just the title and summary.';

	/// en: 'Custom rows'
	String get customRows => 'Custom rows';

	/// en: 'Loading home layout…'
	String get loading => 'Loading home layout…';

	/// en: 'No custom rows yet'
	String get noCustomRows => 'No custom rows yet';

	/// en: 'Use Add Home row to create one.'
	String get addRowHint => 'Use Add Home row to create one.';

	/// en: 'Add Home row'
	String get addHomeRow => 'Add Home row';

	/// en: 'Choose a category; the new row is added to Organizer automatically'
	String get addHomeRowDescription => 'Choose a category; the new row is added to Organizer automatically';

	/// en: 'Remove row'
	String get removeRow => 'Remove row';

	/// en: 'Recently Added'
	String get recentlyAdded => 'Recently Added';

	/// en: 'Recently Released'
	String get recentlyReleased => 'Recently Released';

	/// en: 'Movie Collections'
	String get movieCollections => 'Movie Collections';

	/// en: 'Show Collections'
	String get showCollections => 'Show Collections';

	/// en: 'Row title'
	String get rowTitle => 'Row title';

	/// en: 'Content'
	String get content => 'Content';

	/// en: 'Show this row in:'
	String get showThisRowIn => 'Show this row in:';

	/// en: 'Library Recommended'
	String get libraryRecommended => 'Library Recommended';

	/// en: 'Hero card'
	String get heroCard => 'Hero card';

	/// en: 'Shows as one full-width rotating card instead of a poster shelf.'
	String get heroCardDescription => 'Shows as one full-width rotating card instead of a poster shelf.';

	/// en: 'Only available when this row resolves to a single collection's actual titles — with more than one collection selected there is no single title to rotate through.'
	String get heroUnavailableDescription => 'Only available when this row resolves to a single collection\'s actual titles — with more than one collection selected there is no single title to rotate through.';

	/// en: 'Libraries (leave all unchecked to include every library)'
	String get librariesSelection => 'Libraries (leave all unchecked to include every library)';

	/// en: 'Every library checked here is merged into this one row.'
	String get librariesMergedDescription => 'Every library checked here is merged into this one row.';

	/// en: 'Movie collections (leave all unchecked for every selected library)'
	String get movieCollectionsSelection => 'Movie collections (leave all unchecked for every selected library)';

	/// en: 'Show collections (leave all unchecked for every selected library)'
	String get showCollectionsSelection => 'Show collections (leave all unchecked for every selected library)';

	/// en: 'If exactly one collection matches, its titles show directly in the row. If more than one matches, each collection shows as a single poster — tap it to open that collection.'
	String get collectionRowsDescription => 'If exactly one collection matches, its titles show directly in the row. If more than one matches, each collection shows as a single poster — tap it to open that collection.';

	/// en: 'All collections'
	String get allCollections => 'All collections';

	/// en: 'No rows here yet.'
	String get noRowsHere => 'No rows here yet.';

	/// en: 'Hide watched items in rows'
	String get hideWatchedRows => 'Hide watched items in rows';

	/// en: 'Fully watched titles leave Home and library Recommended rows. In-progress ones stay.'
	String get hideWatchedRowsDescription => 'Fully watched titles leave Home and library Recommended rows. In-progress ones stay.';

	/// en: 'Untitled collection'
	String get untitledCollection => 'Untitled collection';

	/// en: 'Up/Down: move row · Select: drop it here · Back: cancel'
	String get moveRowHint => 'Up/Down: move row · Select: drop it here · Back: cancel';

	/// en: 'Select on a row (or hold Select): move it · Left/Right: row options · Back: done'
	String get organizeRowsHint => 'Select on a row (or hold Select): move it · Left/Right: row options · Back: done';

	/// en: 'Choose rows, libraries, and collection categories'
	String get layoutNavDescription => 'Choose rows, libraries, and collection categories';

	/// en: 'Edit Home row'
	String get editHomeRow => 'Edit Home row';

	/// en: 'Reset hero layout to stock Pleazyng'
	String get resetHeroButton => 'Reset hero layout to stock Pleazyng';

	/// en: 'Reordering unlocked'
	String get reorderingUnlocked => 'Reordering unlocked';

	/// en: 'Reordering locked'
	String get reorderingLocked => 'Reordering locked';

	/// en: 'Rows can be dragged — tap the lock to prevent that'
	String get rowsCanBeDragged => 'Rows can be dragged — tap the lock to prevent that';

	/// en: 'Tap the lock to drag rows'
	String get tapLockToDrag => 'Tap the lock to drag rows';

	/// en: 'Custom: ${title}'
	String customRowLabel({required Object title}) => 'Custom: ${title}';

	/// en: '${library}: ${hub}'
	String libraryHubLabel({required Object library, required Object hub}) => '${library}: ${hub}';

	/// en: 'Hide'
	String get hide => 'Hide';

	/// en: 'Remove'
	String get remove => 'Remove';

	/// en: 'This library's resume row'
	String get libraryResumeRow => 'This library\'s resume row';

	/// en: 'Press again to delete'
	String get pressAgainToDelete => 'Press again to delete';

	/// en: '${action}: ${state}'
	String actionState({required Object action, required Object state}) => '${action}: ${state}';

	/// en: 'On'
	String get on => 'On';

	/// en: 'Turns off every row's hero setting and brings back the single rotating banner at the top, like before hero rows existed. Row order is kept.'
	String get resetHeroButtonDescription => 'Turns off every row\'s hero setting and brings back the single rotating banner at the top, like before hero rows existed. Row order is kept.';

	/// en: 'Choose whether tapping or selecting a Hero card starts playback or opens its details.'
	String get tapHeroCardDescription => 'Choose whether tapping or selecting a Hero card starts playback or opens its details.';

	/// en: 'Start the selected item right away.'
	String get heroTapPlayDescription => 'Start the selected item right away.';

	/// en: 'Open the selected item’s details before choosing an action.'
	String get heroTapDetailsDescription => 'Open the selected item’s details before choosing an action.';
}

// Path: platform
class Translations$platform$en {
	Translations$platform$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pleazyng connects to your media servers and playback devices on your local network.'
	String get localNetworkPermission => 'Pleazyng connects to your media servers and playback devices on your local network.';

	/// en: 'Pleazyng uses location access when iOS requires it to detect your local network and connect to your media servers.'
	String get locationPermission => 'Pleazyng uses location access when iOS requires it to detect your local network and connect to your media servers.';

	/// en: 'Choose images from your photo library to use as media artwork.'
	String get photoLibraryPermission => 'Choose images from your photo library to use as media artwork.';

	/// en: 'Scan QR codes to pair a Companion Remote.'
	String get cameraPermission => 'Scan QR codes to pair a Companion Remote.';
}

// Path: universalMedia
class Translations$universalMedia$en {
	Translations$universalMedia$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Open media'
	String get title => 'Open media';

	/// en: 'Play a link, playlist, or file for this session.'
	String get shortcutHelp => 'Play a link, playlist, or file for this session.';

	/// en: 'Open a link, playlist, or file. Playback uses Pleazyng’s standard player and does not add history to your library.'
	String get intro => 'Open a link, playlist, or file. Playback uses Pleazyng’s standard player and does not add history to your library.';

	/// en: 'What would you like to open?'
	String get openWhat => 'What would you like to open?';

	/// en: 'Stream address'
	String get stream => 'Stream address';

	/// en: 'Playlist'
	String get playlist => 'Playlist';

	/// en: 'Device files'
	String get files => 'Device files';

	/// en: 'Saved stream favorites'
	String get favorites => 'Saved stream favorites';

	/// en: 'Media address'
	String get address => 'Media address';

	/// en: 'HTTPS is preferred. URLs with recognized credential or signature parameters are used only for this session and cannot be saved as favorites.'
	String get addressHelp => 'HTTPS is preferred. URLs with recognized credential or signature parameters are used only for this session and cannot be saved as favorites.';

	/// en: 'Display name (optional)'
	String get displayName => 'Display name (optional)';

	/// en: 'Choose a short name for the player and system media controls.'
	String get displayNameHelp => 'Choose a short name for the player and system media controls.';

	/// en: 'Allow an unencrypted HTTP connection'
	String get allowHttp => 'Allow an unencrypted HTTP connection';

	/// en: 'HTTP does not encrypt the connection. Allow it only on a trusted network. Use HTTPS when possible.'
	String get allowHttpHelp => 'HTTP does not encrypt the connection. Allow it only on a trusted network. Use HTTPS when possible.';

	/// en: 'MPV only: enter an RTSP, RTMP/RTMPS, UDP, or RTP address. These addresses cannot be saved as favorites.'
	String get advancedProtocols => 'MPV only: enter an RTSP, RTMP/RTMPS, UDP, or RTP address. These addresses cannot be saved as favorites.';

	/// en: 'Treat as live'
	String get liveStream => 'Treat as live';

	/// en: 'Use this for live video or radio. The app hides the time bar, skip buttons, and go-to-time option. Turn it off for a recording.'
	String get liveStreamHelp => 'Use this for live video or radio. The app hides the time bar, skip buttons, and go-to-time option. Turn it off for a recording.';

	/// en: 'Only this playback uses the address. Save an eligible stream favorite to keep it in this profile.'
	String get privateSession => 'Only this playback uses the address. Save an eligible stream favorite to keep it in this profile.';

	/// en: 'Save favorite'
	String get saveFavorite => 'Save favorite';

	/// en: 'Play now'
	String get playNow => 'Play now';

	/// en: 'Stream favorite saved to this profile'
	String get favoriteSaved => 'Stream favorite saved to this profile';

	/// en: '(one) {Skipped ${count} unsupported or unsafe playlist entry.} (other) {Skipped ${count} unsupported or unsafe playlist entries.}'
	String skippedEntries({required num n, required Object count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Skipped ${count} unsupported or unsafe playlist entry.',
		other: 'Skipped ${count} unsupported or unsafe playlist entries.',
	);

	/// en: 'Playlist address'
	String get playlistAddress => 'Playlist address';

	/// en: 'Open an M3U, M3U8, or PLS playlist from a web address. Direct stream links do not save the playlist.'
	String get playlistAddressHelp => 'Open an M3U, M3U8, or PLS playlist from a web address. Direct stream links do not save the playlist.';

	/// en: 'Choose playlist file'
	String get choosePlaylist => 'Choose playlist file';

	/// en: 'Open playlist'
	String get openPlaylist => 'Open playlist';

	/// en: 'A playlist can contain at most 1,000 items and 2 MB. HLS manifests open as streams so the player can choose a quality.'
	String get playlistFormatsHelp => 'A playlist can contain at most 1,000 items and 2 MB. HLS manifests open as streams so the player can choose a quality.';

	/// en: 'Save queue as playlist'
	String get saveQueuePlaylist => 'Save queue as playlist';

	/// en: 'Playlist saved beside the media files.'
	String get queuePlaylistSaved => 'Playlist saved beside the media files.';

	/// en: 'This queue can’t be saved as a reusable local playlist.'
	String get queuePlaylistUnavailable => 'This queue can’t be saved as a reusable local playlist.';

	/// en: 'Choose a save location in the same folder as the queued files.'
	String get queuePlaylistFolderRequired => 'Choose a save location in the same folder as the queued files.';

	/// en: 'No saved stream favorites yet. Favorites stay in this profile.'
	String get noFavorites => 'No saved stream favorites yet. Favorites stay in this profile.';

	/// en: 'Remove stream favorite'
	String get removeFavorite => 'Remove stream favorite';

	/// en: 'Choose audio, video, or ISO files for a temporary queue. Files and URLs are not added to library history.'
	String get filesHelp => 'Choose audio, video, or ISO files for a temporary queue. Files and URLs are not added to library history.';

	/// en: 'Choose files'
	String get chooseFiles => 'Choose files';

	/// en: '(one) {1 selected file} (other) {${count} selected files}'
	String fileQueue({required num n, required Object count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '1 selected file',
		other: '${count} selected files',
	);

	/// en: 'Send files over Wi-Fi'
	String get wifiTransfer => 'Send files over Wi-Fi';

	/// en: 'Transfer supported files from a browser on the same trusted network.'
	String get wifiTransferHelp => 'Transfer supported files from a browser on the same trusted network.';

	/// en: 'Open this address in a browser on another device. Choose files to add them to this device’s Files and books library.'
	String get wifiTransferIntro => 'Open this address in a browser on another device. Choose files to add them to this device’s Files and books library.';

	/// en: 'This device receives files over your local network. Anyone who knows this address can send files until you stop the transfer or the address expires after 15 minutes. Maximum: 100 files, 4 GiB per file, 10 GiB total.'
	String get wifiTransferPrivacy => 'This device receives files over your local network. Anyone who knows this address can send files until you stop the transfer or the address expires after 15 minutes. Maximum: 100 files, 4 GiB per file, 10 GiB total.';

	/// en: 'Preparing a private, time-limited transfer…'
	String get wifiTransferStarting => 'Preparing a private, time-limited transfer…';

	/// en: 'Could not start the transfer. Check local-network access and try again.'
	String get wifiTransferUnavailable => 'Could not start the transfer. Check local-network access and try again.';

	/// en: 'Open one of these addresses on the sending device'
	String get openThisAddress => 'Open one of these addresses on the sending device';

	/// en: 'Copy transfer address'
	String get copyAddress => 'Copy transfer address';

	/// en: 'Transfer address copied'
	String get addressCopied => 'Transfer address copied';

	/// en: 'This address expires in ${time}.'
	String transferExpires({required Object time}) => 'This address expires in ${time}.';

	/// en: '(one) {${count} file received} (other) {${count} files received}'
	String uploadCount({required num n, required Object count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${count} file received',
		other: '${count} files received',
	);

	/// en: 'Received ${size}'
	String uploadedData({required Object size}) => 'Received ${size}';

	/// en: 'Stop transfer and invalidate address'
	String get stopTransfer => 'Stop transfer and invalidate address';

	/// en: 'Start transfer'
	String get startTransfer => 'Start transfer';

	/// en: 'Wi-Fi transfer'
	String get wifiImportedFiles => 'Wi-Fi transfer';

	/// en: 'Send files to Pleazyng'
	String get wifiBrowserTitle => 'Send files to Pleazyng';

	/// en: 'Choose audio, video, ebook, or comic files to send. The files are saved in this device’s Files and books library. Maximum: 100 files, 4 GiB per file, 10 GiB total.'
	String get wifiBrowserIntro => 'Choose audio, video, ebook, or comic files to send. The files are saved in this device’s Files and books library. Maximum: 100 files, 4 GiB per file, 10 GiB total.';

	/// en: 'Files to send'
	String get uploadFilesLabel => 'Files to send';

	/// en: 'Upload selected files'
	String get uploadSelected => 'Upload selected files';

	/// en: 'Choose one or more files first.'
	String get uploadSelectFirst => 'Choose one or more files first.';

	/// en: 'Sending'
	String get uploading => 'Sending';

	/// en: 'File added to Pleazyng.'
	String get uploadComplete => 'File added to Pleazyng.';

	/// en: 'The file could not be added. Keep this page open and try again.'
	String get uploadFailed => 'The file could not be added. Keep this page open and try again.';

	/// en: 'LIVE'
	String get liveCue => 'LIVE';

	/// en: 'Live stream'
	String get liveSession => 'Live stream';

	/// en: 'For live video or radio, the app hides the time bar and skip buttons. It does not save the address or watch history.'
	String get liveCueHelp => 'For live video or radio, the app hides the time bar and skip buttons. It does not save the address or watch history.';

	/// en: 'This playback is session-only'
	String get sessionOnly => 'This playback is session-only';

	/// en: 'Playback never saves progress or history. Save the stream as a favorite to keep it in this profile if it is eligible.'
	String get sessionOnlyHelp => 'Playback never saves progress or history. Save the stream as a favorite to keep it in this profile if it is eligible.';

	/// en: 'Picture adjustments'
	String get pictureAdjustments => 'Picture adjustments';

	/// en: 'These picture changes affect only this playback. They reset when playback ends.'
	String get pictureHelp => 'These picture changes affect only this playback. They reset when playback ends.';

	/// en: 'Reset picture'
	String get resetPicture => 'Reset picture';

	/// en: 'Brightness'
	String get brightness => 'Brightness';

	/// en: 'Contrast'
	String get contrast => 'Contrast';

	/// en: 'Gamma'
	String get gamma => 'Gamma';

	/// en: 'Hue'
	String get hue => 'Hue';

	/// en: 'Saturation'
	String get saturation => 'Saturation';

	/// en: 'Flat view for 360° video'
	String get view360 => 'Flat view for 360° video';

	/// en: 'Use this for equirectangular 360° video. MPV needs FFmpeg’s v360 filter for this view.'
	String get view360Help => 'Use this for equirectangular 360° video. MPV needs FFmpeg’s v360 filter for this view.';

	/// en: 'This mpv build could not apply the 360° filter.'
	String get view360Unavailable => 'This mpv build could not apply the 360° filter.';

	/// en: 'Horizontal view'
	String get view360Yaw => 'Horizontal view';

	/// en: 'Vertical view'
	String get view360Pitch => 'Vertical view';

	/// en: 'Field of view'
	String get view360FieldOfView => 'Field of view';

	/// en: 'Record live stream'
	String get recordStream => 'Record live stream';

	/// en: 'Stop and save recording'
	String get stopRecording => 'Stop and save recording';

	/// en: 'Recording is active. Leaving playback stops and saves the recording.'
	String get recordingStarted => 'Recording is active. Leaving playback stops and saves the recording.';

	/// en: 'Recording finalized and saved.'
	String get recordingSaved => 'Recording finalized and saved.';

	/// en: 'Recording to this device. Leaving playback stops and saves it.'
	String get recordingActive => 'Recording to this device. Leaving playback stops and saves it.';

	/// en: 'For video, choose MKV or MPEG-TS. For audio, choose MKA or MKV.'
	String get recordingFormatHelp => 'For video, choose MKV or MPEG-TS. For audio, choose MKA or MKV.';

	/// en: 'Replace this recording?'
	String get replaceRecordingTitle => 'Replace this recording?';

	/// en: 'Pleazyng backs up the existing file while recording. If it cannot save the new recording, Pleazyng restores the backup.'
	String get replaceRecordingHelp => 'Pleazyng backs up the existing file while recording. If it cannot save the new recording, Pleazyng restores the backup.';

	/// en: 'Replace file'
	String get replaceRecording => 'Replace file';

	/// en: 'Open a disc in this computer’s optical drive. You can also open an ISO image from Device files.'
	String get discHelp => 'Open a disc in this computer’s optical drive. You can also open an ISO image from Device files.';

	/// en: 'Optical disc'
	String get discs => 'Optical disc';

	/// en: 'Edition or disc title'
	String get editionOrTitle => 'Edition or disc title';

	/// en: 'DVD'
	String get dvd => 'DVD';

	/// en: 'Blu-ray'
	String get bluray => 'Blu-ray';

	/// en: 'Audio CD'
	String get audioCd => 'Audio CD';

	/// en: 'Disc playback needs a compatible MPV build, supported drive, and operating-system permission. It cannot bypass commercial disc protection.'
	String get discAvailability => 'Disc playback needs a compatible MPV build, supported drive, and operating-system permission. It cannot bypass commercial disc protection.';

	/// en: 'Convert a local media file'
	String get converterTitle => 'Convert a local media file';

	/// en: 'Convert a local file or remux it with FFmpeg.'
	String get converterHelp => 'Convert a local file or remux it with FFmpeg.';

	/// en: 'Convert a local audio or video file to a format that works on more devices.'
	String get converterIntro => 'Convert a local audio or video file to a format that works on more devices.';

	/// en: 'FFmpeg must be installed on this computer. Conversion reads local files only. It does not download streams or remove DRM.'
	String get converterPrivacy => 'FFmpeg must be installed on this computer. Conversion reads local files only. It does not download streams or remove DRM.';

	/// en: 'Choose a local media file'
	String get converterChooseInput => 'Choose a local media file';

	/// en: 'Output format'
	String get converterFormat => 'Output format';

	/// en: 'MP4 · H.264 and AAC'
	String get converterMp4 => 'MP4 · H.264 and AAC';

	/// en: 'M4A · AAC audio'
	String get converterM4a => 'M4A · AAC audio';

	/// en: 'MP3 · audio'
	String get converterMp3 => 'MP3 · audio';

	/// en: 'Allow FTP'
	String get allowFtp => 'Allow FTP';

	/// en: 'FTP sends media without encryption. Use only on trusted networks.'
	String get allowFtpHelp => 'FTP sends media without encryption. Use only on trusted networks.';

	/// en: 'Save converted media as'
	String get converterSaveAs => 'Save converted media as';

	/// en: 'Choose a filename with the selected output extension.'
	String get converterExtensionMismatch => 'Choose a filename with the selected output extension.';

	/// en: 'Choose an audio or video file.'
	String get converterUnsupportedInput => 'Choose an audio or video file.';

	/// en: 'The selected file is not available as a local device path.'
	String get converterLocalOnly => 'The selected file is not available as a local device path.';

	/// en: 'Replace this file?'
	String get converterReplaceTitle => 'Replace this file?';

	/// en: 'Pleazyng backs up the existing file until the converted copy is saved.'
	String get converterReplaceHelp => 'Pleazyng backs up the existing file until the converted copy is saved.';

	/// en: 'Starting FFmpeg…'
	String get converterStarting => 'Starting FFmpeg…';

	/// en: 'Converting on this computer…'
	String get converterProgress => 'Converting on this computer…';

	/// en: 'Conversion complete. The new file is ready.'
	String get converterComplete => 'Conversion complete. The new file is ready.';

	/// en: 'FFmpeg is missing or does not support this format.'
	String get converterFfmpegMissing => 'FFmpeg is missing or does not support this format.';

	/// en: 'Conversion failed. Check that the source file can be read and the destination has enough free space.'
	String get converterFailed => 'Conversion failed. Check that the source file can be read and the destination has enough free space.';

	/// en: 'Conversion cancelled. The incomplete output was removed.'
	String get converterCancelled => 'Conversion cancelled. The incomplete output was removed.';

	/// en: 'Local conversion is available on desktop computers with FFmpeg installed.'
	String get converterDesktopOnly => 'Local conversion is available on desktop computers with FFmpeg installed.';

	/// en: 'Convert file'
	String get converterStart => 'Convert file';

	/// en: 'Media tools'
	String get mediaToolsTitle => 'Media tools';

	/// en: 'Capture or share media, add search extensions, or use the command line.'
	String get mediaToolsShortcut => 'Capture or share media, add search extensions, or use the command line.';

	/// en: 'Choose a focused tool. Capture and stream-out use FFmpeg installed on this desktop. Extensions and CLI commands use bounded HTTPS requests and the existing Open media flow.'
	String get mediaToolsIntro => 'Choose a focused tool. Capture and stream-out use FFmpeg installed on this desktop. Extensions and CLI commands use bounded HTTPS requests and the existing Open media flow.';

	/// en: 'Tool choices and controls work with touch, pointer, keyboard, and D-pad focus. Recording, sharing, and search status changes are announced.'
	String get mediaToolsAccessibility => 'Tool choices and controls work with touch, pointer, keyboard, and D-pad focus. Recording, sharing, and search status changes are announced.';

	/// en: 'Media tool'
	String get mediaTool => 'Media tool';

	/// en: 'Record your screen or a camera to an MP4 file, or preview a live input in the player. FFmpeg must be installed and include the H.264 encoder for recording.'
	String get captureIntro => 'Record your screen or a camera to an MP4 file, or preview a live input in the player. FFmpeg must be installed and include the H.264 encoder for recording.';

	/// en: 'No screen or camera was found. Check FFmpeg capture support and operating-system privacy permissions.'
	String get captureNoDevices => 'No screen or camera was found. Check FFmpeg capture support and operating-system privacy permissions.';

	/// en: 'Screen or camera'
	String get captureSource => 'Screen or camera';

	/// en: 'Screen'
	String get captureScreen => 'Screen';

	/// en: 'Audio input (optional)'
	String get captureAudioSource => 'Audio input (optional)';

	/// en: 'Add audio from a microphone or available input. Device choices depend on FFmpeg and system permissions.'
	String get captureAudioHelp => 'Add audio from a microphone or available input. Device choices depend on FFmpeg and system permissions.';

	/// en: 'No audio'
	String get captureAudioNone => 'No audio';

	/// en: 'Default audio input'
	String get captureDefaultAudio => 'Default audio input';

	/// en: 'Wayland limits this XWayland capture to the X display. Windows outside XWayland may not appear.'
	String get captureWaylandHelp => 'Wayland limits this XWayland capture to the X display. Windows outside XWayland may not appear.';

	/// en: 'Capture frame rate'
	String get captureFrameRate => 'Capture frame rate';

	/// en: 'The recording is saved only to the file you choose. Microphone capture is optional. Pleazyng does not upload the recording.'
	String get capturePrivacy => 'The recording is saved only to the file you choose. Microphone capture is optional. Pleazyng does not upload the recording.';

	/// en: 'Save screen recording as'
	String get captureSaveAs => 'Save screen recording as';

	/// en: 'Choose a filename ending in .mp4.'
	String get captureExtensionMismatch => 'Choose a filename ending in .mp4.';

	/// en: 'FFmpeg or the H.264 video encoder is unavailable. Install a supported FFmpeg build, then try again.'
	String get captureFfmpegMissing => 'FFmpeg or the H.264 video encoder is unavailable. Install a supported FFmpeg build, then try again.';

	/// en: 'The recording could not be saved. Check device permission, available storage, and FFmpeg support.'
	String get captureFailed => 'The recording could not be saved. Check device permission, available storage, and FFmpeg support.';

	/// en: 'Screen recording saved.'
	String get captureSaved => 'Screen recording saved.';

	/// en: 'Recording time'
	String get captureElapsedLabel => 'Recording time';

	/// en: 'Start recording'
	String get captureStart => 'Start recording';

	/// en: 'Preview in player'
	String get capturePreview => 'Preview in player';

	/// en: 'Preview the selected source in the standard player. It is session-only and does not save a recording. Device support and permissions depend on MPV and the operating system. The preview uses video only; optional audio is included in saved recordings.'
	String get capturePreviewHelp => 'Preview the selected source in the standard player. It is session-only and does not save a recording. Device support and permissions depend on MPV and the operating system. The preview uses video only; optional audio is included in saved recordings.';

	/// en: 'Live preview · not recording'
	String get capturePreviewActive => 'Live preview · not recording';

	/// en: 'Stop and save'
	String get captureStop => 'Stop and save';

	/// en: 'Capture'
	String get captureMode => 'Capture';

	/// en: 'Share'
	String get shareMode => 'Share';

	/// en: 'Send a local media file to another device on your private network. Pleazyng creates a temporary HLS stream.'
	String get shareIntro => 'Send a local media file to another device on your private network. Pleazyng creates a temporary HLS stream.';

	/// en: 'Anyone on your local network who receives the private link can watch while it is active. The link expires after 60 minutes. Stop sharing to close the server and invalidate the link.'
	String get sharePrivacy => 'Anyone on your local network who receives the private link can watch while it is active. The link expires after 60 minutes. Stop sharing to close the server and invalidate the link.';

	/// en: 'Choose media file'
	String get shareChooseFile => 'Choose media file';

	/// en: 'Select a local audio or video file. The file stays on this computer.'
	String get shareChooseHelp => 'Select a local audio or video file. The file stays on this computer.';

	/// en: 'FFmpeg or the H.264/AAC encoders are unavailable. Install FFmpeg with H.264 and AAC encoder support.'
	String get shareFfmpegMissing => 'FFmpeg or the H.264/AAC encoders are unavailable. Install FFmpeg with H.264 and AAC encoder support.';

	/// en: 'The stream could not start or stopped unexpectedly. Check FFmpeg and network access.'
	String get shareFailed => 'The stream could not start or stopped unexpectedly. Check FFmpeg and network access.';

	/// en: 'The stream is ready on your private network.'
	String get shareActive => 'The stream is ready on your private network.';

	/// en: 'The media reached the end and is no longer being shared.'
	String get shareEnded => 'The media reached the end and is no longer being shared.';

	/// en: 'Sharing stopped. The temporary link is no longer valid.'
	String get shareStopped => 'Sharing stopped. The temporary link is no longer valid.';

	/// en: 'Stream address copied.'
	String get shareUrlCopied => 'Stream address copied.';

	/// en: 'Open this address in a player on the other device'
	String get shareOpenUrl => 'Open this address in a player on the other device';

	/// en: 'QR code for the temporary stream address'
	String get shareQrLabel => 'QR code for the temporary stream address';

	/// en: 'Scan with a compatible player connected to the same private network.'
	String get shareQrHelp => 'Scan with a compatible player connected to the same private network.';

	/// en: 'This stream uses unencrypted HTTP. In Pleazyng, allow HTTP before opening it.'
	String get shareHttpHint => 'This stream uses unencrypted HTTP. In Pleazyng, allow HTTP before opening it.';

	/// en: 'Copy stream address'
	String get shareCopyUrl => 'Copy stream address';

	/// en: 'Link expires at'
	String get shareExpiresLabel => 'Link expires at';

	/// en: 'Preparing the stream…'
	String get shareStarting => 'Preparing the stream…';

	/// en: 'Start sharing'
	String get shareStart => 'Start sharing';

	/// en: 'Stop sharing'
	String get shareStop => 'Stop sharing';

	/// en: 'Extensions and CLI'
	String get extensionsMode => 'Extensions and CLI';

	/// en: 'Add a data-only search extension to find media. Choose a result to load it into the familiar Open media form.'
	String get extensionsIntro => 'Add a data-only search extension to find media. Choose a result to load it into the familiar Open media form.';

	/// en: 'A manifest can define one HTTPS search endpoint and map response fields. It cannot run code, add request headers, read files, or launch shell commands.'
	String get extensionsPrivacy => 'A manifest can define one HTTPS search endpoint and map response fields. It cannot run code, add request headers, read files, or launch shell commands.';

	/// en: 'Add extension manifest'
	String get extensionImport => 'Add extension manifest';

	/// en: 'No search services yet. Choose a trusted manifest JSON file to add one.'
	String get extensionEmpty => 'No search services yet. Choose a trusted manifest JSON file to add one.';

	/// en: 'Search service'
	String get extensionChoose => 'Search service';

	/// en: 'Each search sends your words to this HTTPS service. Results open only after you select one.'
	String get extensionSearchConsent => 'Each search sends your words to this HTTPS service. Results open only after you select one.';

	/// en: 'Search media'
	String get extensionSearchLabel => 'Search media';

	/// en: 'Search'
	String get extensionSearch => 'Search';

	/// en: 'Searching…'
	String get extensionSearching => 'Searching…';

	/// en: 'No safe media results were returned. Try another search.'
	String get extensionNoResults => 'No safe media results were returned. Try another search.';

	/// en: 'Add this search service?'
	String get extensionInstallTitle => 'Add this search service?';

	/// en: 'Update this search service?'
	String get extensionReplaceTitle => 'Update this search service?';

	/// en: 'Service'
	String get extensionService => 'Service';

	/// en: 'HTTPS endpoint'
	String get extensionEndpoint => 'HTTPS endpoint';

	/// en: 'Your search text is sent to this service. The manifest contains no executable code. Continue only if you trust this endpoint.'
	String get extensionConsent => 'Your search text is sent to this service. The manifest contains no executable code. Continue only if you trust this endpoint.';

	/// en: 'Add service'
	String get extensionInstall => 'Add service';

	/// en: 'Update service'
	String get extensionReplace => 'Update service';

	/// en: 'Remove this search service?'
	String get extensionRemoveTitle => 'Remove this search service?';

	/// en: 'This removes the service from this profile. Pleazyng does not contact its endpoint.'
	String get extensionRemoveHelp => 'This removes the service from this profile. Pleazyng does not contact its endpoint.';

	/// en: 'Remove service'
	String get extensionRemove => 'Remove service';

	/// en: 'This file is not a supported extension manifest. See the Open media guide for the format.'
	String get extensionInvalidManifest => 'This file is not a supported extension manifest. See the Open media guide for the format.';

	/// en: 'The extension could not be saved to the active profile.'
	String get extensionSaveFailed => 'The extension could not be saved to the active profile.';

	/// en: 'The search service did not return a valid response. Check the endpoint and try again.'
	String get extensionSearchFailed => 'The search service did not return a valid response. Check the endpoint and try again.';

	/// en: 'Command line'
	String get cliTitle => 'Command line';

	/// en: 'Use the plezyctl guide to validate a manifest or search the same extension. Review its HTTPS service before each search. Results open in the existing media form; choose the playback button to start.'
	String get cliHelp => 'Use the plezyctl guide to validate a manifest or search the same extension. Review its HTTPS service before each search. Results open in the existing media form; choose the playback button to start.';

	/// en: 'Copy command example'
	String get cliCopyExample => 'Copy command example';

	/// en: 'Command example copied.'
	String get cliCopied => 'Command example copied.';
}

// Path: fileSources
class Translations$fileSources$en {
	Translations$fileSources$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Files and books'
	String get title => 'Files and books';

	/// en: 'Read, listen, and watch from your own files.'
	String get subtitle => 'Read, listen, and watch from your own files.';

	/// en: 'Add source'
	String get add => 'Add source';

	/// en: 'Import files'
	String get importFiles => 'Import files';

	/// en: 'On this device'
	String get localFiles => 'On this device';

	/// en: 'Source'
	String get source => 'Source';

	/// en: 'Name'
	String get name => 'Name';

	/// en: 'Server URL'
	String get endpoint => 'Server URL';

	/// en: 'Example: smb://nas/Movies'
	String get smbEndpointHint => 'Example: smb://nas/Movies';

	/// en: 'Enter an SMB server and one share.'
	String get smbEndpointInvalid => 'Enter an SMB server and one share.';

	/// en: 'Folder or prefix'
	String get root => 'Folder or prefix';

	/// en: 'Leave blank to use the whole share, or enter a folder within it.'
	String get smbFolderHelp => 'Leave blank to use the whole share, or enter a folder within it.';

	/// en: 'Username'
	String get username => 'Username';

	/// en: 'Domain (optional)'
	String get smbDomain => 'Domain (optional)';

	/// en: 'Password'
	String get password => 'Password';

	/// en: 'API token'
	String get token => 'API token';

	/// en: 'Access key ID'
	String get accessKey => 'Access key ID';

	/// en: 'Secret access key'
	String get secretKey => 'Secret access key';

	/// en: 'Session token (optional)'
	String get sessionToken => 'Session token (optional)';

	/// en: 'Region'
	String get region => 'Region';

	/// en: 'OAuth client ID'
	String get clientId => 'OAuth client ID';

	/// en: 'OAuth client secret (desktop Google only)'
	String get clientSecret => 'OAuth client secret (desktop Google only)';

	/// en: 'Allow unencrypted HTTP on a trusted network'
	String get allowHttp => 'Allow unencrypted HTTP on a trusted network';

	/// en: 'Encrypt SMB3 connection'
	String get smbEncryption => 'Encrypt SMB3 connection';

	/// en: 'Use SMB3 encryption when the NAS supports it.'
	String get smbEncryptionHint => 'Use SMB3 encryption when the NAS supports it.';

	/// en: 'Connect'
	String get connect => 'Connect';

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Close'
	String get close => 'Close';

	/// en: 'Disconnect source'
	String get removeSource => 'Disconnect source';

	/// en: 'Disconnect this source? Downloaded files and your reading and listening history will stay on this device.'
	String get disconnectMessage => 'Disconnect this source? Downloaded files and your reading and listening history will stay on this device.';

	/// en: 'Choose folder'
	String get localFolder => 'Choose folder';

	/// en: 'Nothing here yet'
	String get empty => 'Nothing here yet';

	/// en: 'Add a source or import a book, audiobook, music, or video.'
	String get emptyHint => 'Add a source or import a book, audiobook, music, or video.';

	/// en: 'Search this folder'
	String get search => 'Search this folder';

	/// en: 'Search saved library'
	String get searchCached => 'Search saved library';

	/// en: 'Refresh'
	String get refresh => 'Refresh';

	/// en: 'Load more'
	String get loadMore => 'Load more';

	/// en: 'Available offline'
	String get offline => 'Available offline';

	/// en: 'Keep offline'
	String get download => 'Keep offline';

	/// en: 'Remove offline copy'
	String get removeDownload => 'Remove offline copy';

	/// en: 'Continue reading'
	String get continueReading => 'Continue reading';

	/// en: 'Magazines'
	String get magazines => 'Magazines';

	/// en: 'Magazine issue'
	String get magazineIssue => 'Magazine issue';

	/// en: 'Publication'
	String get publicationName => 'Publication';

	/// en: 'Issue number'
	String get issueNumber => 'Issue number';

	/// en: 'Publication date'
	String get issueDate => 'Publication date';

	/// en: 'YYYY-MM-DD'
	String get isoDateHint => 'YYYY-MM-DD';

	/// en: 'Online only'
	String get streamOnly => 'Online only';

	/// en: 'Page text'
	String get pageText => 'Page text';

	/// en: 'Recognize text on this page'
	String get recognizeScannedPage => 'Recognize text on this page';

	/// en: 'Scan recognition is unavailable. Install Tesseract and its language data for desktop OCR.'
	String get scanRecognitionUnavailable => 'Scan recognition is unavailable. Install Tesseract and its language data for desktop OCR.';

	/// en: 'Add article links'
	String get importArticleLinks => 'Add article links';

	/// en: 'Printed page offset'
	String get printedPageOffset => 'Printed page offset';

	/// en: 'Add the difference between the PDF page and the printed page. For example, enter 2 if printed page 1 is PDF page 3.'
	String get printedPageOffsetHelp => 'Add the difference between the PDF page and the printed page. For example, enter 2 if printed page 1 is PDF page 3.';

	/// en: 'Article links added to Contents.'
	String get articleLinksSaved => 'Article links added to Contents.';

	/// en: 'Borrow issue'
	String get borrowIssue => 'Borrow issue';

	/// en: 'Loan ends ${date}'
	String issueLoanUntil({required Object date}) => 'Loan ends ${date}';

	/// en: 'Refresh in background'
	String get podcastBackgroundRefresh => 'Refresh in background';

	/// en: 'With the app closed, the OS can refresh eligible RSS feeds for the active local profile. Alerts, downloads and cleanup resume when you open Pleazyng.'
	String get podcastBackgroundPolling => 'With the app closed, the OS can refresh eligible RSS feeds for the active local profile. Alerts, downloads and cleanup resume when you open Pleazyng.';

	/// en: 'This page has no selectable text. You can still view the original page.'
	String get pageTextUnavailable => 'This page has no selectable text. You can still view the original page.';

	/// en: 'No matches in the selectable text. Scanned images are excluded from search.'
	String get noPdfMatches => 'No matches in the selectable text. Scanned images are excluded from search.';

	/// en: 'Show reading controls'
	String get showReaderControls => 'Show reading controls';

	/// en: 'External provider links'
	String get externalAccessLinks => 'External provider links';

	/// en: 'Keep the whole book offline'
	String get downloadBook => 'Keep the whole book offline';

	/// en: 'Save for reading on another device'
	String get keepForReading => 'Save for reading on another device';

	/// en: 'Transcript matches'
	String get transcriptMatches => 'Transcript matches';

	/// en: 'Continue listening'
	String get continueListening => 'Continue listening';

	/// en: 'Continue watching'
	String get continueWatching => 'Continue watching';

	/// en: 'Read'
	String get read => 'Read';

	/// en: 'Listen'
	String get listen => 'Listen';

	/// en: 'Play'
	String get play => 'Play';

	/// en: 'Pause'
	String get pause => 'Pause';

	/// en: 'Stop'
	String get stop => 'Stop';

	/// en: 'Start over'
	String get startOver => 'Start over';

	/// en: 'Finished'
	String get finished => 'Finished';

	/// en: 'Mark finished'
	String get markFinished => 'Mark finished';

	/// en: 'Mark unfinished'
	String get markUnfinished => 'Mark unfinished';

	/// en: 'Editions and files'
	String get editions => 'Editions and files';

	/// en: 'Chapters'
	String get chapters => 'Chapters';

	/// en: 'Bookmarks and notes'
	String get bookmarks => 'Bookmarks and notes';

	/// en: 'Add bookmark'
	String get bookmark => 'Add bookmark';

	/// en: 'Highlight'
	String get highlight => 'Highlight';

	/// en: 'Note'
	String get note => 'Note';

	/// en: 'Delete'
	String get delete => 'Delete';

	/// en: 'Export notes'
	String get export => 'Export notes';

	/// en: 'Notes exported'
	String get exported => 'Notes exported';

	/// en: 'Sync progress'
	String get sync => 'Sync progress';

	/// en: 'Progress synced'
	String get synced => 'Progress synced';

	/// en: 'Another device has a different position. Choose where to continue.'
	String get conflict => 'Another device has a different position. Choose where to continue.';

	/// en: 'Use this device'
	String get useLocal => 'Use this device';

	/// en: 'Use other device'
	String get useRemote => 'Use other device';

	/// en: 'Position history'
	String get history => 'Position history';

	/// en: 'Listen as one audiobook'
	String get groupAudio => 'Listen as one audiobook';

	/// en: 'File order'
	String get order => 'File order';

	/// en: 'Move up'
	String get moveUp => 'Move up';

	/// en: 'Move down'
	String get moveDown => 'Move down';

	/// en: 'Playback speed'
	String get speed => 'Playback speed';

	/// en: 'Sleep timer'
	String get sleep => 'Sleep timer';

	/// en: 'Off'
	String get sleepOff => 'Off';

	/// en: 'End of chapter'
	String get endChapter => 'End of chapter';

	/// en: '(other) {${count: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minutes} (one) {${count: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} minute}'
	String minutes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(count,
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minutes',
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minute',
	);

	/// en: 'Skip back'
	String get skipBack => 'Skip back';

	/// en: 'Skip forward'
	String get skipForward => 'Skip forward';

	/// en: 'Smart rewind after a pause'
	String get smartRewind => 'Smart rewind after a pause';

	/// en: 'Listening options'
	String get playbackOptions => 'Listening options';

	/// en: '${time} remaining'
	String remaining({required Object time}) => '${time} remaining';

	/// en: 'Contents'
	String get contents => 'Contents';

	/// en: 'Reading settings'
	String get readerSettings => 'Reading settings';

	/// en: 'Text size'
	String get fontSize => 'Text size';

	/// en: 'Line spacing'
	String get lineHeight => 'Line spacing';

	/// en: 'Margins'
	String get margin => 'Margins';

	/// en: 'Typeface'
	String get font => 'Typeface';

	/// en: 'Serif'
	String get serif => 'Serif';

	/// en: 'Sans serif'
	String get sans => 'Sans serif';

	/// en: 'Monospace'
	String get mono => 'Monospace';

	/// en: 'Columns'
	String get columns => 'Columns';

	/// en: 'Scroll vertically'
	String get scroll => 'Scroll vertically';

	/// en: 'Justify text'
	String get justify => 'Justify text';

	/// en: 'Page appearance'
	String get readerTheme => 'Page appearance';

	/// en: 'Follow app theme'
	String get appTheme => 'Follow app theme';

	/// en: 'Paper'
	String get paper => 'Paper';

	/// en: 'Sepia'
	String get sepia => 'Sepia';

	/// en: 'Night'
	String get night => 'Night';

	/// en: 'Read this page aloud'
	String get readAloud => 'Read this page aloud';

	/// en: 'Read along'
	String get readAlong => 'Read along';

	/// en: 'Stop narration'
	String get stopReading => 'Stop narration';

	/// en: 'Search in book'
	String get searchBook => 'Search in book';

	/// en: 'No matches'
	String get noMatches => 'No matches';

	/// en: 'Previous page'
	String get previousPage => 'Previous page';

	/// en: 'Next page'
	String get nextPage => 'Next page';

	/// en: 'Page ${number}'
	String page({required Object number}) => 'Page ${number}';

	/// en: 'External book links are disabled in the reader.'
	String get externalBlocked => 'External book links are disabled in the reader.';

	/// en: 'Opening…'
	String get loading => 'Opening…';

	/// en: 'Narrator'
	String get narrator => 'Narrator';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'Video'
	String get video => 'Video';

	/// en: 'Ebooks'
	String get ebooks => 'Ebooks';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Offline files'
	String get downloads => 'Offline files';

	/// en: 'Remove the selected offline copy? Your position and notes will stay.'
	String get confirmDelete => 'Remove the selected offline copy? Your position and notes will stay.';

	/// en: 'Sign in again to reconnect this source.'
	String get errorAuthentication => 'Sign in again to reconnect this source.';

	/// en: 'This source did not grant access to the requested file.'
	String get errorPermission => 'This source did not grant access to the requested file.';

	/// en: 'The source is unavailable. Try again, or open an offline copy.'
	String get errorUnavailable => 'The source is unavailable. Try again, or open an offline copy.';

	/// en: 'This format or connection is not supported on this device. Check the source setup guide.'
	String get errorUnsupported => 'This format or connection is not supported on this device. Check the source setup guide.';

	/// en: 'This file or server response could not be read safely.'
	String get errorInvalidData => 'This file or server response could not be read safely.';

	/// en: 'This comic archive needs a password to open.'
	String get errorPasswordRequired => 'This comic archive needs a password to open.';

	/// en: 'The archive did not open after three password attempts. The password may be incorrect, or the archive may be damaged.'
	String get errorPasswordRejected => 'The archive did not open after three password attempts. The password may be incorrect, or the archive may be damaged.';

	/// en: 'The operation was cancelled.'
	String get errorCancelled => 'The operation was cancelled.';

	/// en: 'The position changed in another session. Reopen the item to choose a position.'
	String get errorConflict => 'The position changed in another session. Reopen the item to choose a position.';

	/// en: 'Sign in'
	String get signIn => 'Sign in';

	/// en: 'Reconnect'
	String get reconnect => 'Reconnect';

	/// en: 'Leave blank to start at the source root. S3 URLs include the bucket.'
	String get folderHelp => 'Leave blank to start at the source root. S3 URLs include the bucket.';

	/// en: 'Preferences'
	String get preferences => 'Preferences';

	/// en: 'Position'
	String get timePosition => 'Position';

	/// en: 'Audio track'
	String get audioTrack => 'Audio track';

	/// en: 'Subtitle track'
	String get subtitleTrack => 'Subtitle track';

	/// en: 'None'
	String get none => 'None';

	/// en: 'Full screen'
	String get fullscreen => 'Full screen';

	/// en: 'Progress sync folder (optional)'
	String get syncLocation => 'Progress sync folder (optional)';

	/// en: 'A dedicated WebDAV folder for Pleazyng state. Uses conditional writes; media stays unchanged.'
	String get syncLocationHint => 'A dedicated WebDAV folder for Pleazyng state. Uses conditional writes; media stays unchanged.';

	/// en: 'Audiobooks'
	String get audiobooks => 'Audiobooks';

	/// en: 'Comics'
	String get comics => 'Comics';

	/// en: 'Archive password'
	String get comicPasswordField => 'Archive password';

	/// en: 'Open archive'
	String get comicPasswordOpen => 'Open archive';

	/// en: 'Unlock comic archive'
	String get comicPasswordPromptTitle => 'Unlock comic archive';

	/// en: 'Enter the password for this archive. Pleazyng will use it only to open the archive and will not save it.'
	String get comicPasswordPromptHelp => 'Enter the password for this archive. Pleazyng will use it only to open the archive and will not save it.';

	/// en: 'That password did not open the archive. It may be incorrect, or the archive may be damaged.'
	String get comicPasswordRetryHelp => 'That password did not open the archive. It may be incorrect, or the archive may be damaged.';

	/// en: 'Scan for books and media'
	String get scan => 'Scan for books and media';

	/// en: 'Open reader'
	String get browserReader => 'Open reader';

	/// en: 'The reader is open in your browser. Keep Pleazyng open to save your place and notes.'
	String get browserReaderHelp => 'The reader is open in your browser. Keep Pleazyng open to save your place and notes.';

	/// en: 'On'
	String get on => 'On';

	/// en: 'App registration'
	String get advancedSetup => 'App registration';

	/// en: 'Sign in with Microsoft'
	String get microsoftSignIn => 'Sign in with Microsoft';

	/// en: 'Zoom in'
	String get zoomIn => 'Zoom in';

	/// en: 'Zoom out'
	String get zoomOut => 'Zoom out';

	/// en: 'Fit page'
	String get fitPage => 'Fit page';

	/// en: 'Fit width'
	String get fitWidth => 'Fit width';

	/// en: 'Actual size'
	String get actualSize => 'Actual size';

	/// en: 'Go to page'
	String get goToPage => 'Go to page';

	/// en: 'Go to chapter'
	String get goToSection => 'Go to chapter';

	/// en: 'Enter a number from 1 to $count'
	String pageRange({required Object count}) => 'Enter a number from 1 to ${count}';

	/// en: 'Page layout'
	String get pageLayout => 'Page layout';

	/// en: 'Automatic'
	String get automatic => 'Automatic';

	/// en: 'Single page'
	String get singlePage => 'Single page';

	/// en: 'Two pages'
	String get twoPages => 'Two pages';

	/// en: 'Reading direction'
	String get readingDirection => 'Reading direction';

	/// en: 'Left to right'
	String get leftToRight => 'Left to right';

	/// en: 'Right to left'
	String get rightToLeft => 'Right to left';

	/// en: 'Letter spacing'
	String get letterSpacing => 'Letter spacing';

	/// en: 'Word spacing'
	String get wordSpacing => 'Word spacing';

	/// en: 'Pinch or use zoom controls to enlarge pages. Drag to pan. Ctrl/⌘ + or − adjusts zoom; Ctrl/⌘ 0 resets it. Page Up and Page Down turn pages.'
	String get readerControlsHelp => 'Pinch or use zoom controls to enlarge pages. Drag to pan. Ctrl/⌘ + or − adjusts zoom; Ctrl/⌘ 0 resets it. Page Up and Page Down turn pages.';

	/// en: 'Comic page'
	String get imagePage => 'Comic page';

	/// en: 'Reset reading preferences'
	String get resetReader => 'Reset reading preferences';

	/// en: 'Zoom'
	String get zoom => 'Zoom';

	/// en: 'Use files and books'
	String get useFiles => 'Use files and books';

	/// en: 'Cancel scan'
	String get cancelScan => 'Cancel scan';

	/// en: 'Google Drive'
	String get googleDrive => 'Google Drive';

	/// en: 'Offline download limit'
	String get offlineQuota => 'Offline download limit';

	/// en: 'Set the maximum space used by offline copies, imported files, and queued downloads. Lowering the limit does not remove existing copies.'
	String get offlineQuotaHelp => 'Set the maximum space used by offline copies, imported files, and queued downloads. Lowering the limit does not remove existing copies.';

	/// en: 'Offline storage'
	String get offlineStorageUsage => 'Offline storage';

	/// en: 'reserved'
	String get reservedStorage => 'reserved';

	/// en: 'Download queue'
	String get downloadQueue => 'Download queue';

	/// en: 'Older saved copies'
	String get retiredOfflineCopies => 'Older saved copies';

	/// en: 'Kept while a reader may still use this edition. Remove it to free storage.'
	String get retiredOfflineCopyHelp => 'Kept while a reader may still use this edition. Remove it to free storage.';

	/// en: 'Downloading'
	String get downloadRunning => 'Downloading';

	/// en: 'Waiting'
	String get downloadQueued => 'Waiting';

	/// en: 'Paused'
	String get downloadPaused => 'Paused';

	/// en: 'Needs retry'
	String get downloadFailed => 'Needs retry';

	/// en: 'Importing'
	String get importing => 'Importing';

	/// en: 'Import interrupted · remove to clear'
	String get importInterrupted => 'Import interrupted · remove to clear';

	/// en: 'The offline storage limit was reached. Raise the limit or remove a downloaded copy.'
	String get errorQuotaExceeded => 'The offline storage limit was reached. Raise the limit or remove a downloaded copy.';

	/// en: 'There is not enough free device storage to keep the protected reserve.'
	String get errorStorageLow => 'There is not enough free device storage to keep the protected reserve.';

	/// en: 'Pleazyng could not check free device storage, so the write was stopped.'
	String get errorStorageUnavailable => 'Pleazyng could not check free device storage, so the write was stopped.';

	/// en: 'Remove download'
	String get removeDownloadJob => 'Remove download';

	/// en: 'This download finished before it could be removed. The item is now available offline.'
	String get downloadAlreadyComplete => 'This download finished before it could be removed. The item is now available offline.';

	/// en: 'Remove this download and discard any partially downloaded data? Your position and notes will stay.'
	String get confirmRemoveDownloadJob => 'Remove this download and discard any partially downloaded data? Your position and notes will stay.';
}

// Path: lending
class Translations$lending$en {
	Translations$lending$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Public libraries'
	String get title => 'Public libraries';

	/// en: 'Add a library'
	String get add => 'Add a library';

	/// en: 'Another library'
	String get other => 'Another library';

	/// en: 'Library name'
	String get libraryName => 'Library name';

	/// en: 'Library website'
	String get libraryUrl => 'Library website';

	/// en: 'Use your library’s catalogue or sign-in page.'
	String get libraryUrlHint => 'Use your library’s catalogue or sign-in page.';

	/// en: 'Borrow from your library. Keep your books close.'
	String get intro => 'Borrow from your library. Keep your books close.';

	/// en: 'Sign in, borrow and read securely with your library’s own service.'
	String get handoff => 'Sign in, borrow and read securely with your library’s own service.';

	/// en: 'Find a library'
	String get findLibrary => 'Find a library';

	/// en: 'Search books and authors'
	String get search => 'Search books and authors';

	/// en: 'Remove library'
	String get disconnect => 'Remove library';

	/// en: 'Remove this library from this profile? Your loans and holds stay with your library.'
	String get disconnectMessage => 'Remove this library from this profile? Your loans and holds stay with your library.';

	/// en: 'No titles here yet.'
	String get empty => 'No titles here yet.';

	/// en: 'Explore Open Library’s catalogue. Reading and borrowing options are shown on each title’s page.'
	String get openLibraryNote => 'Explore Open Library’s catalogue. Reading and borrowing options are shown on each title’s page.';

	/// en: 'Load more'
	String get more => 'Load more';

	/// en: 'Continue in service'
	String get continueService => 'Continue in service';

	/// en: 'OverDrive'
	String get overdrive => 'OverDrive';

	/// en: 'Return loan'
	String get returnLoan => 'Return loan';

	/// en: 'OverDrive partner patron access token'
	String get patronAccessToken => 'OverDrive partner patron access token';

	/// en: 'Use integration patron API'
	String get useIntegrationPatronApi => 'Use integration patron API';

	/// en: 'Reservation ID'
	String get reserveId => 'Reservation ID';
}

// Path: audiobook
class Translations$audiobook$en {
	Translations$audiobook$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reading & listening sync'
	String get syncTitle => 'Reading & listening sync';

	/// en: 'Keep reading positions, listening positions, completion state, bookmarks and notes across your devices. Choose an attached storage account and use the same sync code on each device. Reading and listening remain separate.'
	String get syncHelp => 'Keep reading positions, listening positions, completion state, bookmarks and notes across your devices. Choose an attached storage account and use the same sync code on each device. Reading and listening remain separate.';

	/// en: 'Add Google Drive, OneDrive, Dropbox, WebDAV or S3 in Files & books first.'
	String get addSyncSource => 'Add Google Drive, OneDrive, Dropbox, WebDAV or S3 in Files & books first.';

	/// en: 'Sync storage account'
	String get syncDestination => 'Sync storage account';

	/// en: 'Sync folder or prefix'
	String get syncFolder => 'Sync folder or prefix';

	/// en: 'Choose a separate existing WebDAV folder or a dedicated S3 prefix for app-owned state files. Playback media is never uploaded, replaced, renamed or deleted.'
	String get syncFolderHelp => 'Choose a separate existing WebDAV folder or a dedicated S3 prefix for app-owned state files. Playback media is never uploaded, replaced, renamed or deleted.';

	/// en: 'Private sync code'
	String get syncCode => 'Private sync code';

	/// en: 'Create a code on your first device, then enter that code on your other devices. Keep a private copy: it is the key to your encrypted state. Use a different code for each person.'
	String get syncCodeHelp => 'Create a code on your first device, then enter that code on your other devices. Keep a private copy: it is the key to your encrypted state. Use a different code for each person.';

	/// en: 'Show or hide sync code'
	String get showCode => 'Show or hide sync code';

	/// en: 'Create a new sync code'
	String get newSyncCode => 'Create a new sync code';

	/// en: 'Save and sync'
	String get saveSync => 'Save and sync';

	/// en: 'Turn off sync on this device'
	String get disableSync => 'Turn off sync on this device';

	/// en: 'Removing this source will turn off reading and listening sync here. Encrypted sync files will remain in the provider.'
	String get syncSourceDisconnect => 'Removing this source will turn off reading and listening sync here. Encrypted sync files will remain in the provider.';

	/// en: 'Reconnect storage account'
	String get syncReconnect => 'Reconnect storage account';

	/// en: 'Last synced at $time'
	String lastSynced({required Object time}) => 'Last synced at ${time}';

	/// en: 'Cloud sync writes encrypted progress, completion, bookmark and note data to app-owned sync files. Playback media is never uploaded, replaced, renamed or deleted. Account tokens and passwords are not uploaded. Google Drive and OneDrive use app storage; Dropbox uses Pleazyng Sync; WebDAV and S3 use the chosen folder or prefix. Enabling sync may require provider write permission, but the app writes only those state files. Cloud sync and compatible server progress/bookmark sync run independently with separate retries. Conflicts are shown for you to resolve. Turning sync off keeps local history and remote state.'
	String get syncPrivacy => 'Cloud sync writes encrypted progress, completion, bookmark and note data to app-owned sync files. Playback media is never uploaded, replaced, renamed or deleted. Account tokens and passwords are not uploaded. Google Drive and OneDrive use app storage; Dropbox uses Pleazyng Sync; WebDAV and S3 use the chosen folder or prefix. Enabling sync may require provider write permission, but the app writes only those state files. Cloud sync and compatible server progress/bookmark sync run independently with separate retries. Conflicts are shown for you to resolve. Turning sync off keeps local history and remote state.';

	/// en: 'Choose where to resume'
	String get syncConflicts => 'Choose where to resume';

	/// en: 'These changes were made independently. Choose the position or bookmark version to keep. A later timestamp or a higher percentage does not automatically win.'
	String get conflictHelp => 'These changes were made independently. Choose the position or bookmark version to keep. A later timestamp or a higher percentage does not automatically win.';

	/// en: 'Device $device'
	String syncDevice({required Object device}) => 'Device ${device}';

	/// en: 'unknown device'
	String get syncUnknownDevice => 'unknown device';

	/// en: 'Deleted bookmark'
	String get deletedBookmark => 'Deleted bookmark';

	/// en: 'Finished'
	String get finished => 'Finished';

	/// en: 'Reading · $percent%'
	String readingPosition({required Object percent}) => 'Reading · ${percent}%';

	/// en: 'Chapter progress'
	String get chapterTimeline => 'Chapter progress';

	/// en: 'Whole book progress'
	String get bookTimeline => 'Whole book progress';

	/// en: 'Time remaining in this book: ${time}'
	String bookRemaining({required Object time}) => 'Time remaining in this book: ${time}';

	/// en: 'Time remaining in this chapter: ${time}'
	String chapterRemaining({required Object time}) => 'Time remaining in this chapter: ${time}';

	/// en: 'Total time available as parts are played'
	String get unknownRemaining => 'Total time available as parts are played';

	/// en: 'Undo last seek'
	String get undoSeek => 'Undo last seek';

	/// en: 'Custom playback speed'
	String get customSpeed => 'Custom playback speed';

	/// en: 'Choose a speed from 0.25× to 4×.'
	String get speedHelp => 'Choose a speed from 0.25× to 4×.';

	/// en: 'Apply'
	String get apply => 'Apply';

	/// en: 'Custom sleep timer'
	String get customSleep => 'Custom sleep timer';

	/// en: 'Daily bedtime'
	String get dailySleepSchedule => 'Daily bedtime';

	/// en: 'Turn off daily bedtime'
	String get disableDailySleepSchedule => 'Turn off daily bedtime';

	/// en: 'Minutes (1–1440)'
	String get sleepMinutes => 'Minutes (1–1440)';

	/// en: 'Stop after $count chapters'
	String sleepChapters({required Object count}) => 'Stop after ${count} chapters';

	/// en: 'Add 5 minutes'
	String get extendSleep => 'Add 5 minutes';

	/// en: 'Sleep timer: $time'
	String sleepRemaining({required Object time}) => 'Sleep timer: ${time}';

	/// en: 'Use these listening controls for new books'
	String get useDefaults => 'Use these listening controls for new books';

	/// en: 'Sort books'
	String get librarySort => 'Sort books';

	/// en: 'Title'
	String get sortTitle => 'Title';

	/// en: 'Author'
	String get sortAuthor => 'Author';

	/// en: 'Narrator'
	String get sortNarrator => 'Narrator';

	/// en: 'Series order'
	String get sortSeries => 'Series order';

	/// en: 'Recently opened'
	String get sortRecent => 'Recently opened';

	/// en: 'Reading status'
	String get statusFilter => 'Reading status';

	/// en: 'All books'
	String get statusAll => 'All books';

	/// en: 'Not started'
	String get statusNew => 'Not started';

	/// en: 'In progress'
	String get statusProgress => 'In progress';

	/// en: 'Finished'
	String get statusFinished => 'Finished';

	/// en: 'Go to time'
	String get goToTime => 'Go to time';

	/// en: 'Hours:minutes:seconds, or minutes:seconds'
	String get timeHelp => 'Hours:minutes:seconds, or minutes:seconds';

	/// en: 'Export a recent encrypted copy before moving or repairing sync data. Imports merge with current state; they never replace local sync history. Keep the sync code separately.'
	String get recoveryHelp => 'Export a recent encrypted copy before moving or repairing sync data. Imports merge with current state; they never replace local sync history. Keep the sync code separately.';

	/// en: 'Export encrypted recovery file'
	String get recoveryExport => 'Export encrypted recovery file';

	/// en: 'Import encrypted recovery file'
	String get recoveryImport => 'Import encrypted recovery file';

	/// en: 'Merge this encrypted recovery file with current reading positions and notes? Existing history will be retained. Shared library and item IDs are not included; set matching IDs on every device before importing.'
	String get recoveryImportConfirm => 'Merge this encrypted recovery file with current reading positions and notes? Existing history will be retained. Shared library and item IDs are not included; set matching IDs on every device before importing.';

	/// en: 'Encrypted recovery file saved.'
	String get recoveryExported => 'Encrypted recovery file saved.';

	/// en: 'Recovery data merged.'
	String get recoveryImported => 'Recovery data merged.';
}

// Path: sourceSetup
class Translations$sourceSetup$en {
	Translations$sourceSetup$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sign in with your own BookOrbit account. Pleazyng opens EPUB, KEPUB, PDF, CBZ, M4B, MP3, M4A, OPUS, OGG, and FLAC files in its existing readers and player, with audiobook progress synced to BookOrbit. Other BookOrbit formats remain available in BookOrbit. Requests for missing titles still go through your connected SeerrNG instance.'
	String get bookorbitHelp => 'Sign in with your own BookOrbit account. Pleazyng opens EPUB, KEPUB, PDF, CBZ, M4B, MP3, M4A, OPUS, OGG, and FLAC files in its existing readers and player, with audiobook progress synced to BookOrbit. Other BookOrbit formats remain available in BookOrbit. Requests for missing titles still go through your connected SeerrNG instance.';

	/// en: 'Open in BookOrbit'
	String get bookorbitOpen => 'Open in BookOrbit';

	/// en: 'View this title in BookOrbit to manage its library details and any formats Pleazyng cannot open. Listening progress syncs with your BookOrbit account.'
	String get bookorbitDetailHelp => 'View this title in BookOrbit to manage its library details and any formats Pleazyng cannot open. Listening progress syncs with your BookOrbit account.';

	/// en: 'Saved server certificate'
	String get savedCertificate => 'Saved server certificate';

	/// en: 'Project Gutenberg'
	String get projectGutenberg => 'Project Gutenberg';

	/// en: 'Enter an NFS URL such as nfs://nas:2049/export.'
	String get nfsEndpointInvalid => 'Enter an NFS URL such as nfs://nas:2049/export.';

	/// en: 'No DLNA servers found. Enter the device description URL manually.'
	String get dlnaNone => 'No DLNA servers found. Enter the device description URL manually.';

	/// en: 'DLNA media servers'
	String get dlnaServers => 'DLNA media servers';

	/// en: 'DLNA discovery is unavailable on this network. Enter the device description URL manually.'
	String get dlnaUnavailable => 'DLNA discovery is unavailable on this network. Enter the device description URL manually.';

	/// en: 'Searching local network for DLNA servers'
	String get dlnaSearching => 'Searching local network for DLNA servers';

	/// en: 'Searching local network…'
	String get networkSearching => 'Searching local network…';

	/// en: 'Discover DLNA servers'
	String get dlnaDiscover => 'Discover DLNA servers';

	/// en: 'Discovery depends on local-network multicast. If no server appears, enter its device description URL above.'
	String get dlnaHelp => 'Discovery depends on local-network multicast. If no server appears, enter its device description URL above.';

	/// en: 'DLNA object ID; blank uses the device root.'
	String get dlnaRoot => 'DLNA object ID; blank uses the device root.';

	/// en: 'Enter a password or add a private key below.'
	String get passwordOrKey => 'Enter a password or add a private key below.';

	/// en: 'SSH host key SHA256 fingerprint'
	String get sshFingerprint => 'SSH host key SHA256 fingerprint';

	/// en: 'Verify with the server administrator. On the server, run ssh-keygen -lf /path/to/ssh_host_ed25519_key.pub and use its SHA256 value.'
	String get sshFingerprintHelp => 'Verify with the server administrator. On the server, run ssh-keygen -lf /path/to/ssh_host_ed25519_key.pub and use its SHA256 value.';

	/// en: 'Leave blank to keep the current pin, or enter a new server fingerprint.'
	String get sshFingerprintKeep => 'Leave blank to keep the current pin, or enter a new server fingerprint.';

	/// en: 'SSH public key authentication'
	String get sshAuthentication => 'SSH public key authentication';

	/// en: 'Optional; password authentication is also supported.'
	String get sshAuthenticationHelp => 'Optional; password authentication is also supported.';

	/// en: 'Private key (PEM or OpenSSH format)'
	String get privateKey => 'Private key (PEM or OpenSSH format)';

	/// en: 'Private key passphrase'
	String get privateKeyPassphrase => 'Private key passphrase';

	/// en: 'NFS mount service TCP port'
	String get nfsMountPort => 'NFS mount service TCP port';

	/// en: 'Default: 20048'
	String get nfsMountPortHelp => 'Default: 20048';

	/// en: 'NFS user ID (AUTH_SYS)'
	String get nfsUserId => 'NFS user ID (AUTH_SYS)';

	/// en: 'Default: 1000. Use the ID the NAS export allows.'
	String get nfsUserIdHelp => 'Default: 1000. Use the ID the NAS export allows.';

	/// en: 'NFS group ID (AUTH_SYS)'
	String get nfsGroupId => 'NFS group ID (AUTH_SYS)';

	/// en: 'Default: 1000. Use the group ID the NAS export allows.'
	String get nfsGroupIdHelp => 'Default: 1000. Use the group ID the NAS export allows.';

	/// en: 'Require encrypted NFS (RPC-with-TLS)'
	String get nfsEncryption => 'Require encrypted NFS (RPC-with-TLS)';

	/// en: 'Require TLS 1.3 for NFS and the mount service. Connections fail closed if the NAS does not support it.'
	String get nfsEncryptionHelp => 'Require TLS 1.3 for NFS and the mount service. Connections fail closed if the NAS does not support it.';

	/// en: 'Custom NFS CA or server certificate (PEM, optional)'
	String get nfsTrustCertificate => 'Custom NFS CA or server certificate (PEM, optional)';

	/// en: 'Leave blank for certificates trusted by this device. Add a private CA or self-signed server certificate when needed; its names must match the NFS URL host.'
	String get nfsTrustHelp => 'Leave blank for certificates trusted by this device. Add a private CA or self-signed server certificate when needed; its names must match the NFS URL host.';

	/// en: 'Use a CA or server certificate in PEM format. Do not include a private key.'
	String get nfsTrustInvalid => 'Use a CA or server certificate in PEM format. Do not include a private key.';

	/// en: 'Add custom trust certificate'
	String get addTrustCertificate => 'Add custom trust certificate';

	/// en: 'Replace saved custom certificate'
	String get replaceTrustCertificate => 'Replace saved custom certificate';

	/// en: 'RPC-with-TLS uses the usual NFS and mount service ports and requires NAS support for RFC 9289. TLS 1.3 is required. The host name or IP must match the certificate. AUTH_SYS UID/GID still apply inside the encrypted channel.'
	String get nfsTlsHelp => 'RPC-with-TLS uses the usual NFS and mount service ports and requires NAS support for RFC 9289. TLS 1.3 is required. The host name or IP must match the certificate. AUTH_SYS UID/GID still apply inside the encrypted channel.';

	/// en: 'Client certificate (optional)'
	String get clientCertificate => 'Client certificate (optional)';

	/// en: 'Lets the NAS authenticate this client; AUTH_SYS IDs still depend on NAS export policy.'
	String get clientCertificateHelp => 'Lets the NAS authenticate this client; AUTH_SYS IDs still depend on NAS export policy.';

	/// en: 'A saved client identity will be used.'
	String get savedIdentity => 'A saved client identity will be used.';

	/// en: 'Replace saved client identity'
	String get replaceIdentity => 'Replace saved client identity';

	/// en: 'Choose PKCS#12 client identity'
	String get chooseIdentity => 'Choose PKCS#12 client identity';

	/// en: 'Client identity passphrase'
	String get identityPassphrase => 'Client identity passphrase';

	/// en: 'Leave blank if the file has no passphrase.'
	String get identityPassphraseHelp => 'Leave blank if the file has no passphrase.';

	/// en: 'Remove any saved client identity'
	String get removeIdentity => 'Remove any saved client identity';

	/// en: 'Client identities are saved in the encrypted source credential store. Leave this section unchanged to keep the saved identity.'
	String get identityStorageHelp => 'Client identities are saved in the encrypted source credential store. Leave this section unchanged to keep the saved identity.';

	/// en: 'Read-only NFSv3 over TCP. Without RPC-with-TLS, NFS traffic is unencrypted. The NAS must allow the selected AUTH_SYS IDs and unprivileged client ports (often called the “insecure” export option). NFSv4 and UDP are not supported.'
	String get nfsLimitations => 'Read-only NFSv3 over TCP. Without RPC-with-TLS, NFS traffic is unencrypted. The NAS must allow the selected AUTH_SYS IDs and unprivileged client ports (often called the “insecure” export option). NFSv4 and UDP are not supported.';

	/// en: 'NFS setup help'
	String get nfsSetupHelp => 'NFS setup help';

	/// en: 'Check these settings if the connection does not open.'
	String get nfsSetupHint => 'Check these settings if the connection does not open.';

	/// en: 'Use an NFSv3 TCP export. The NFS service and mount service must both support RPC-with-TLS when encryption is required. Leave the custom certificate blank for a server certificate trusted by this device, or add the NAS CA/self-signed certificate. The certificate name must match the host in the endpoint. If the NAS asks for mutual TLS, add its PKCS#12 client identity. Finally, confirm the export allows the configured AUTH_SYS UID/GID and the client port policy.'
	String get nfsSetupDetails => 'Use an NFSv3 TCP export. The NFS service and mount service must both support RPC-with-TLS when encryption is required. Leave the custom certificate blank for a server certificate trusted by this device, or add the NAS CA/self-signed certificate. The certificate name must match the host in the endpoint. If the NAS asks for mutual TLS, add its PKCS#12 client identity. Finally, confirm the export allows the configured AUTH_SYS UID/GID and the client port policy.';

	/// en: 'FTP uses passive mode. Use ftp:// for plain FTP, ftpes:// for explicit TLS, or ftps:// for TLS (implicit on port 990; explicit on other ports).'
	String get ftpHelp => 'FTP uses passive mode. Use ftp:// for plain FTP, ftpes:// for explicit TLS, or ftps:// for TLS (implicit on port 990; explicit on other ports).';

	/// en: 'OpenSubtitles'
	String get openSubtitles => 'OpenSubtitles';

	/// en: 'Optional subtitle search for standalone videos.'
	String get subtitleSetup => 'Optional subtitle search for standalone videos.';

	/// en: 'API key'
	String get apiKey => 'API key';

	/// en: 'Account username (optional)'
	String get optionalUsername => 'Account username (optional)';

	/// en: 'Account password (optional)'
	String get optionalPassword => 'Account password (optional)';

	/// en: 'Get an API key from opensubtitles.com. Search sends the video title and available IMDb/TMDB IDs, never the video file. The key and optional account credentials are encrypted with this source.'
	String get subtitlePrivacy => 'Get an API key from opensubtitles.com. Search sends the video title and available IMDb/TMDB IDs, never the video file. The key and optional account credentials are encrypted with this source.';

	/// en: 'Automatic online video metadata'
	String get automaticMetadata => 'Automatic online video metadata';

	/// en: 'Sends only filename title/year and episode numbers or an NFO ID, never media or credentials. NFO fields stay authoritative.'
	String get metadataPrivacy => 'Sends only filename title/year and episode numbers or an NFO ID, never media or credentials. NFO fields stay authoritative.';

	/// en: 'For encrypted NFS, check RFC 9289 and TLS 1.3 support on both NAS services, the certificate name, and the export UID/GID. Pleazyng will not retry this connection without encryption.'
	String get nfsEncryptionFailure => 'For encrypted NFS, check RFC 9289 and TLS 1.3 support on both NAS services, the certificate name, and the export UID/GID. Pleazyng will not retry this connection without encryption.';

	/// en: 'Connecting to source'
	String get sourceConnecting => 'Connecting to source';

	/// en: 'Enter the OAuth client ID from your provider registration.'
	String get cloudClientRequired => 'Enter the OAuth client ID from your provider registration.';

	/// en: 'Google Drive sign-in requires an app built with a Google registration for this device.'
	String get cloudMobileBuildRequired => 'Google Drive sign-in requires an app built with a Google registration for this device.';

	/// en: 'This title search goes to Trakt. It sends the title you enter, not the video or source credentials.'
	String get metadataSearchPrivacy => 'This title search goes to Trakt. It sends the title you enter, not the video or source credentials.';

	/// en: 'Choose a match'
	String get chooseMatch => 'Choose a match';

	/// en: 'Review the title and year before choosing. Trakt receives the search title; the video stays on its source.'
	String get metadataMatchHelp => 'Review the title and year before choosing. Trakt receives the search title; the video stays on its source.';

	/// en: 'No online title matches were found. Try a different title.'
	String get metadataNoMatches => 'No online title matches were found. Try a different title.';

	/// en: 'Search online metadata'
	String get metadataSearch => 'Search online metadata';

	/// en: 'Looking up online movie and TV details…'
	String get metadataLoading => 'Looking up online movie and TV details…';

	/// en: 'Online metadata from Trakt'
	String get metadataFromTrakt => 'Online metadata from Trakt';

	/// en: 'No automatic title match was found. Search for the title to choose a match.'
	String get metadataNoAutomaticMatch => 'No automatic title match was found. Search for the title to choose a match.';

	/// en: 'Online metadata could not be loaded. Playback and local details are still available.'
	String get metadataFailed => 'Online metadata could not be loaded. Playback and local details are still available.';

	/// en: 'Loading video details'
	String get videoDetailsLoading => 'Loading video details';

	/// en: 'OpenSubtitles API key required'
	String get subtitleKeyRequired => 'OpenSubtitles API key required';

	/// en: 'Edit this file source and add an OpenSubtitles API key in its optional subtitle settings.'
	String get subtitleKeyHelp => 'Edit this file source and add an OpenSubtitles API key in its optional subtitle settings.';

	/// en: 'Subtitle search failed. Check the API key, connection, and service access.'
	String get subtitleSearchFailed => 'Subtitle search failed. Check the API key, connection, and service access.';

	/// en: 'Could not download or apply this subtitle. Check your connection and try another result.'
	String get subtitleApplyFailed => 'Could not download or apply this subtitle. Check your connection and try another result.';

	/// en: 'Search OpenSubtitles'
	String get subtitleSearch => 'Search OpenSubtitles';

	/// en: 'Search uses the title and available IMDb/TMDB IDs. The video file stays on its source. Check language, forced or hearing-impaired flags, and rating before choosing.'
	String get subtitleSearchPrivacy => 'Search uses the title and available IMDb/TMDB IDs. The video file stays on its source. Check language, forced or hearing-impaired flags, and rating before choosing.';

	/// en: 'Movie or show'
	String get movieOrShow => 'Movie or show';

	/// en: 'Enter a title to refine results'
	String get subtitleTitleHint => 'Enter a title to refine results';

	/// en: 'Subtitle language'
	String get subtitleLanguage => 'Subtitle language';

	/// en: 'Searching OpenSubtitles'
	String get subtitleSearching => 'Searching OpenSubtitles';

	/// en: 'No matching subtitles found. Try a different title or language.'
	String get subtitleNoMatches => 'No matching subtitles found. Try a different title or language.';

	/// en: 'Download subtitle'
	String get downloadSubtitle => 'Download subtitle';

	/// en: 'Subtitle'
	String get subtitle => 'Subtitle';

	/// en: 'RPC-with-TLS required'
	String get nfsTlsRequired => 'RPC-with-TLS required';

	/// en: 'Unencrypted NFS'
	String get nfsUnencrypted => 'Unencrypted NFS';

	/// en: 'TLS encrypted'
	String get tlsEncrypted => 'TLS encrypted';

	/// en: 'Plain FTP'
	String get ftpPlain => 'Plain FTP';

	/// en: 'SSH encrypted · host key pinned'
	String get sshPinned => 'SSH encrypted · host key pinned';

	/// en: 'SMB3 encryption on'
	String get smbEncrypted => 'SMB3 encryption on';

	/// en: 'SMB3 encryption off'
	String get smbUnencrypted => 'SMB3 encryption off';

	/// en: 'HTTP without transport encryption'
	String get httpUnencrypted => 'HTTP without transport encryption';

	/// en: 'Check endpoint security'
	String get checkEndpointSecurity => 'Check endpoint security';

	/// en: '${label} is required.'
	String fieldRequired({required Object label}) => '${label} is required.';

	/// en: 'Enter ${label} from ${min} to ${max}.'
	String integerRange({required Object label, required Object min, required Object max}) => 'Enter ${label} from ${min} to ${max}.';

	/// en: 'Replace ${name}'
	String replaceFile({required Object name}) => 'Replace ${name}';

	/// en: 'Selected client identity: ${name}'
	String selectedIdentity({required Object name}) => 'Selected client identity: ${name}';

	/// en: 'Rating ${rating}'
	String subtitleRating({required Object rating}) => 'Rating ${rating}';

	/// en: 'Downloading subtitle: ${title}'
	String subtitleDownloading({required Object title}) => 'Downloading subtitle: ${title}';

	/// en: 'Pair this item'
	String get sharedEntryPair => 'Pair this item';

	/// en: 'Enter the same ID for this item on each device. Use a stable shared identifier or generate one and copy it to the matching item. Progress pairs only when the edition file types, sizes, and order match. Blank removes this mapping.'
	String get sharedEntryPairHelp => 'Enter the same ID for this item on each device. Use a stable shared identifier or generate one and copy it to the matching item. Progress pairs only when the edition file types, sizes, and order match. Blank removes this mapping.';

	/// en: 'Shared item ID'
	String get sharedEntryId => 'Shared item ID';

	/// en: 'Generate shared item ID'
	String get generateSharedEntryId => 'Generate shared item ID';

	/// en: 'Shared library ID (optional)'
	String get sharedLibraryId => 'Shared library ID (optional)';

	/// en: 'Use the same ID on devices that open the same library. This public ID helps carry reading progress and notes across different source connections; it is not a password. When providers use different item IDs, pair those items from their detail screens.'
	String get sharedLibraryHelp => 'Use the same ID on devices that open the same library. This public ID helps carry reading progress and notes across different source connections; it is not a password. When providers use different item IDs, pair those items from their detail screens.';

	/// en: 'Use 8–100 letters, numbers, dots, underscores or hyphens.'
	String get sharedLibraryInvalid => 'Use 8–100 letters, numbers, dots, underscores or hyphens.';

	/// en: 'Generate a shared library ID'
	String get generateSharedLibraryId => 'Generate a shared library ID';

	/// en: 'NFS read-ahead requests'
	String get nfsReadAhead => 'NFS read-ahead requests';

	/// en: 'More parallel reads can improve throughput on a fast NAS or network. Use 1 if the server limits concurrent requests.'
	String get nfsReadAheadHelp => 'More parallel reads can improve throughput on a fast NAS or network. Use 1 if the server limits concurrent requests.';

	/// en: 'Measure NFS read performance'
	String get nfsReadTest => 'Measure NFS read performance';

	/// en: 'Reads up to 64 MiB from the largest file to measure this NAS connection. This uses network bandwidth.'
	String get nfsReadTestHelp => 'Reads up to 64 MiB from the largest file to measure this NAS connection. This uses network bandwidth.';

	/// en: 'NFS read measurement'
	String get nfsQualificationResult => 'NFS read measurement';

	/// en: 'Data read'
	String get nfsReadBytes => 'Data read';

	/// en: 'Measured speed'
	String get nfsReadSpeed => 'Measured speed';

	/// en: 'Read requests'
	String get nfsReadRequests => 'Read requests';

	/// en: 'This shared item ID is already paired with another item in this library. Choose a different ID.'
	String get sharedEntryConflict => 'This shared item ID is already paired with another item in this library. Choose a different ID.';
}

// Path: comics
class Translations$comics$en {
	Translations$comics$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Fit height'
	String get fitHeight => 'Fit height';

	/// en: 'Reading mode'
	String get readingMode => 'Reading mode';

	/// en: 'Pages'
	String get paged => 'Pages';

	/// en: 'Continuous scroll'
	String get webtoon => 'Continuous scroll';

	/// en: 'Show cover on its own'
	String get coverAlone => 'Show cover on its own';

	/// en: 'Split wide pages'
	String get splitWide => 'Split wide pages';

	/// en: 'Show each half separately, in reading order. Double-page pairing is paused while this is on.'
	String get splitWideHelp => 'Show each half separately, in reading order. Double-page pairing is paused while this is on.';

	/// en: 'Page thumbnails'
	String get thumbnails => 'Page thumbnails';

	/// en: 'Swipe to turn pages. Double-tap to change fit. In continuous scroll, swipe vertically or use Page Up and Page Down.'
	String get controlsHelp => 'Swipe to turn pages. Double-tap to change fit. In continuous scroll, swipe vertically or use Page Up and Page Down.';

	/// en: 'Display settings are remembered for this comic in this profile.'
	String get savedForComic => 'Display settings are remembered for this comic in this profile.';

	/// en: 'Reading lists'
	String get readLists => 'Reading lists';

	/// en: 'Collections'
	String get collections => 'Collections';
}

// Path: games
class Translations$games$en {
	Translations$games$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Games'
	String get title => appleStoreRestricted ? '' : ('Games');

	/// en: 'Show Games for this profile'
	String get enable => appleStoreRestricted ? '' : ('Show Games for this profile');

	/// en: 'Browse your games and connect gaming computers. In-app playback depends on this device’s streaming support.'
	String get enableDescription => appleStoreRestricted ? '' : ('Browse your games and connect gaming computers. In-app playback depends on this device’s streaming support.');

	/// en: 'Your computers'
	String get computers => appleStoreRestricted ? '' : ('Your computers');

	/// en: 'Find computers'
	String get findComputers => appleStoreRestricted ? '' : ('Find computers');

	/// en: 'Add computer'
	String get addComputer => appleStoreRestricted ? '' : ('Add computer');

	/// en: 'Computer name'
	String get name => appleStoreRestricted ? '' : ('Computer name');

	/// en: 'IP address or hostname'
	String get address => appleStoreRestricted ? '' : ('IP address or hostname');

	/// en: 'Service port'
	String get port => appleStoreRestricted ? '' : ('Service port');

	/// en: 'Streaming service'
	String get protocol => appleStoreRestricted ? '' : ('Streaming service');

	/// en: 'Sunshine / Moonlight'
	String get moonlight => appleStoreRestricted ? '' : ('Sunshine / Moonlight');

	/// en: 'MoonlightWeb'
	String get moonlightWeb => appleStoreRestricted ? '' : ('MoonlightWeb');

	/// en: 'MoonlightWeb invitation URL'
	String get moonlightWebInvite => appleStoreRestricted ? '' : ('MoonlightWeb invitation URL');

	/// en: 'Enter the HTTPS invitation from your MoonlightWeb host. Enter its player PIN when prompted.'
	String get moonlightWebHelp => appleStoreRestricted ? '' : ('Enter the HTTPS invitation from your MoonlightWeb host. Enter its player PIN when prompted.');

	/// en: 'Enter a valid HTTPS MoonlightWeb player invitation.'
	String get moonlightWebInvalid => appleStoreRestricted ? '' : ('Enter a valid HTTPS MoonlightWeb player invitation.');

	/// en: 'Steam Remote Play'
	String get steam => appleStoreRestricted ? '' : ('Steam Remote Play');

	/// en: 'Steam Remote Play Web Player'
	String get steamWebPlayer => appleStoreRestricted ? '' : ('Steam Remote Play Web Player');

	/// en: 'Enter the HTTPS link from your Pleazyng Steam player gateway.'
	String get steamWebHelp => appleStoreRestricted ? '' : ('Enter the HTTPS link from your Pleazyng Steam player gateway.');

	/// en: 'Steam web player URL'
	String get steamWebInvite => appleStoreRestricted ? '' : ('Steam web player URL');

	/// en: 'Enter a valid HTTPS Steam web player link.'
	String get steamWebInvalid => appleStoreRestricted ? '' : ('Enter a valid HTTPS Steam web player link.');

	/// en: 'Save computer'
	String get save => appleStoreRestricted ? '' : ('Save computer');

	/// en: 'Enter a valid hostname or IP address, without a URL, and a port from 1 to 65534.'
	String get invalidAddress => appleStoreRestricted ? '' : ('Enter a valid hostname or IP address, without a URL, and a port from 1 to 65534.');

	/// en: 'Connect computer'
	String get pair => appleStoreRestricted ? '' : ('Connect computer');

	/// en: 'Approve this device'
	String get pairTitle => appleStoreRestricted ? '' : ('Approve this device');

	/// en: 'Enter this code in the host’s pairing prompt. For Sunshine, use the PIN page below. Keep this screen open until the computer approves.'
	String get pairInstructions => appleStoreRestricted ? '' : ('Enter this code in the host’s pairing prompt. For Sunshine, use the PIN page below. Keep this screen open until the computer approves.');

	/// en: 'Connect this computer again to approve or renew pairing.'
	String get pairHelp => appleStoreRestricted ? '' : ('Connect this computer again to approve or renew pairing.');

	/// en: 'Unpair this device'
	String get unpairDevice => appleStoreRestricted ? '' : ('Unpair this device');

	/// en: 'Remove this device’s saved pairing and disconnect its streams from this computer. The computer stays in the library. Pair again to play, and revoke the device on the computer if you also want to remove its host-side authorization.'
	String get unpairDeviceHelp => appleStoreRestricted ? '' : ('Remove this device’s saved pairing and disconnect its streams from this computer. The computer stays in the library. Pair again to play, and revoke the device on the computer if you also want to remove its host-side authorization.');

	/// en: 'Stream failed'
	String get streamFailed => appleStoreRestricted ? '' : ('Stream failed');

	/// en: 'Try internet route'
	String get streamTryRelay => appleStoreRestricted ? '' : ('Try internet route');

	/// en: 'Could not reach the game stream. Check the computer, network and required ports.'
	String get streamNetworkFailed => appleStoreRestricted ? '' : ('Could not reach the game stream. Check the computer, network and required ports.');

	/// en: 'The computer did not accept the game session. Check the game and streaming settings on the computer.'
	String get streamHostFailed => appleStoreRestricted ? '' : ('The computer did not accept the game session. Check the game and streaming settings on the computer.');

	/// en: 'No video reached the playback surface. Try a compatible codec or lower quality.'
	String get streamVideoFailed => appleStoreRestricted ? '' : ('No video reached the playback surface. Try a compatible codec or lower quality.');

	/// en: 'The audio output could not start. Try stereo or another output device.'
	String get streamAudioFailed => appleStoreRestricted ? '' : ('The audio output could not start. Try stereo or another output device.');

	/// en: 'The playback surface could not be restored. Reconnect to the game.'
	String get streamSurfaceFailed => appleStoreRestricted ? '' : ('The playback surface could not be restored. Reconnect to the game.');

	/// en: 'The internet route ended or could not connect. Check the relay and computer’s Companion connection.'
	String get streamRelayFailed => appleStoreRestricted ? '' : ('The internet route ended or could not connect. Check the relay and computer’s Companion connection.');

	/// en: 'The previous receiver is still stopping. Try reconnecting when it has finished.'
	String get streamStopping => appleStoreRestricted ? '' : ('The previous receiver is still stopping. Try reconnecting when it has finished.');

	/// en: 'Video stopped advancing. Reconnect to restore the stream.'
	String get streamStalled => appleStoreRestricted ? '' : ('Video stopped advancing. Reconnect to restore the stream.');

	/// en: 'Another game connection operation is in progress.'
	String get streamBusy => appleStoreRestricted ? '' : ('Another game connection operation is in progress.');

	/// en: 'The saved pairing could not be removed. Check the device’s credential storage and retry.'
	String get streamTrustFailed => appleStoreRestricted ? '' : ('The saved pairing could not be removed. Check the device’s credential storage and retry.');

	/// en: 'Receiver default'
	String get streamReceiverDefault => appleStoreRestricted ? '' : ('Receiver default');

	/// en: 'Stream measurements are unavailable.'
	String get streamMetricsUnavailable => appleStoreRestricted ? '' : ('Stream measurements are unavailable.');

	/// en: 'Moonlight connection details'
	String get moonlightStreamDetails => appleStoreRestricted ? '' : ('Moonlight connection details');

	/// en: 'Automatic · H.264 / HEVC / AV1'
	String get moonlightAutomaticCodec => appleStoreRestricted ? '' : ('Automatic · H.264 / HEVC / AV1');

	/// en: 'Also play audio on the computer'
	String get moonlightPlayHostAudio => appleStoreRestricted ? '' : ('Also play audio on the computer');

	/// en: 'Open in Moonlight'
	String get openExternalMoonlight => appleStoreRestricted ? '' : ('Open in Moonlight');

	/// en: 'This game will stream in the installed Moonlight application. Pair the computer there first and use Moonlight to control or end the stream.'
	String get openExternalMoonlightHelp => appleStoreRestricted ? '' : ('This game will stream in the installed Moonlight application. Pair the computer there first and use Moonlight to control or end the stream.');

	/// en: 'Pair in Moonlight'
	String get pairExternalMoonlight => appleStoreRestricted ? '' : ('Pair in Moonlight');

	/// en: 'Open Sunshine PIN page'
	String get openPairingPage => appleStoreRestricted ? '' : ('Open Sunshine PIN page');

	/// en: 'Scan to open the PIN page. The QR code contains only the computer address, never a password or pairing credential.'
	String get qrHelp => appleStoreRestricted ? '' : ('Scan to open the PIN page. The QR code contains only the computer address, never a password or pairing credential.');

	/// en: 'Refresh games'
	String get refreshGames => appleStoreRestricted ? '' : ('Refresh games');

	/// en: 'Play'
	String get play => appleStoreRestricted ? '' : ('Play');

	/// en: 'Recently played'
	String get recent => appleStoreRestricted ? '' : ('Recently played');

	/// en: 'Favorites'
	String get favorites => appleStoreRestricted ? '' : ('Favorites');

	/// en: 'All games'
	String get allGames => appleStoreRestricted ? '' : ('All games');

	/// en: 'Find a game'
	String get search => appleStoreRestricted ? '' : ('Find a game');

	/// en: 'No games match this search.'
	String get noMatches => appleStoreRestricted ? '' : ('No games match this search.');

	/// en: 'Save favorite'
	String get favorite => appleStoreRestricted ? '' : ('Save favorite');

	/// en: 'Remove favorite'
	String get unfavorite => appleStoreRestricted ? '' : ('Remove favorite');

	/// en: 'Forget computer'
	String get forget => appleStoreRestricted ? '' : ('Forget computer');

	/// en: 'Remove this computer and its game shortcuts from this profile? To revoke this device’s authorization, remove it from the host’s paired devices.'
	String get forgetDescription => appleStoreRestricted ? '' : ('Remove this computer and its game shortcuts from this profile? To revoke this device’s authorization, remove it from the host’s paired devices.');

	/// en: 'The connection could not complete. Check that the computer is awake and paired, then try again.'
	String get unavailable => appleStoreRestricted ? '' : ('The connection could not complete. Check that the computer is awake and paired, then try again.');

	/// en: 'Connection timed out. Check the computer, pairing code and network before trying again.'
	String get timeout => appleStoreRestricted ? '' : ('Connection timed out. Check the computer, pairing code and network before trying again.');

	/// en: 'On-screen controller'
	String get touchControls => appleStoreRestricted ? '' : ('On-screen controller');

	/// en: 'Press Shift+Escape to release game input and return to the workspace controls.'
	String get inputReleaseHint => appleStoreRestricted ? '' : ('Press Shift+Escape to release game input and return to the workspace controls.');

	/// en: 'Left stick'
	String get leftStick => appleStoreRestricted ? '' : ('Left stick');

	/// en: 'Right stick'
	String get rightStick => appleStoreRestricted ? '' : ('Right stick');

	/// en: 'Enlarge this game window or use full screen to show the controller.'
	String get touchResizeHint => appleStoreRestricted ? '' : ('Enlarge this game window or use full screen to show the controller.');

	/// en: 'Show the on-screen controller during a stream. It supports multiple fingers, sticks, buttons and triggers.'
	String get touchDescription => appleStoreRestricted ? '' : ('Show the on-screen controller during a stream. It supports multiple fingers, sticks, buttons and triggers.');

	/// en: 'Moonlight’s controller settings support position and opacity changes. During a Steam stream, open the stream menu to toggle its controller. Bluetooth or USB input is also supported.'
	String get touchSetupHint => appleStoreRestricted ? '' : ('Moonlight’s controller settings support position and opacity changes. During a Steam stream, open the stream menu to toggle its controller. Bluetooth or USB input is also supported.');

	/// en: 'Add game shortcut'
	String get addGame => appleStoreRestricted ? '' : ('Add game shortcut');

	/// en: 'Game name'
	String get gameName => appleStoreRestricted ? '' : ('Game name');

	/// en: 'Host application ID'
	String get gameId => appleStoreRestricted ? '' : ('Host application ID');

	/// en: 'Enter a game name and a positive numeric host application ID.'
	String get invalidGame => appleStoreRestricted ? '' : ('Enter a game name and a positive numeric host application ID.');

	/// en: 'Wake computer'
	String get wake => appleStoreRestricted ? '' : ('Wake computer');

	/// en: 'Wake request sent. The computer must support Wake-on-LAN on this network.'
	String get wakeSent => appleStoreRestricted ? '' : ('Wake request sent. The computer must support Wake-on-LAN on this network.');

	/// en: 'MAC address (optional)'
	String get mac => appleStoreRestricted ? '' : ('MAC address (optional)');

	/// en: 'Games help'
	String get help => appleStoreRestricted ? '' : ('Games help');

	/// en: 'Your library brings Steam games from your account and paired computers together. Link Steam to browse your account catalog; pair a computer to play from it. These are separate connections. In Connections, find computers on your local network or add an address manually. Each computer must approve its first pairing. Open game details to choose a computer, set a preferred route or see the last reported installation status. An installed game may still need its computer to be switched on and reachable. Achievements, news and friends information load only when you request them. Streaming settings apply to new sessions. Extra picture, sound and input features depend on the receiver, host and display. Away-from-home Steam play requires the optional internet service to be configured and enabled, or a reachable VPN address. Local discovery does not search the internet. On supported phones and tablets, Use as controller sends your input while the game stays on the computer. Disconnecting a stream leaves the game running there.'
	String get helpBody => appleStoreRestricted ? '' : ('Your library brings Steam games from your account and paired computers together. Link Steam to browse your account catalog; pair a computer to play from it. These are separate connections. In Connections, find computers on your local network or add an address manually. Each computer must approve its first pairing.\n\nOpen game details to choose a computer, set a preferred route or see the last reported installation status. An installed game may still need its computer to be switched on and reachable. Achievements, news and friends information load only when you request them.\n\nStreaming settings apply to new sessions. Extra picture, sound and input features depend on the receiver, host and display. Away-from-home Steam play requires the optional internet service to be configured and enabled, or a reachable VPN address. Local discovery does not search the internet.\n\nOn supported phones and tablets, Use as controller sends your input while the game stays on the computer. Disconnecting a stream leaves the game running there.');

	/// en: 'Cancel'
	String get cancel => appleStoreRestricted ? '' : ('Cancel');

	/// en: 'Save shortcut'
	String get saveShortcut => appleStoreRestricted ? '' : ('Save shortcut');

	/// en: 'For Moonlight use the host’s GameStream HTTP port (usually 47989), not its web settings port. Steam normally advertises on 27036.'
	String get manualHint => appleStoreRestricted ? '' : ('For Moonlight use the host’s GameStream HTTP port (usually 47989), not its web settings port. Steam normally advertises on 27036.');

	/// en: 'In-app streaming is not available here yet'
	String get engineUnavailable => appleStoreRestricted ? '' : ('In-app streaming is not available here yet');

	/// en: 'Game input could not be initialized. Reconnect to try again.'
	String get inputUnavailable => appleStoreRestricted ? '' : ('Game input could not be initialized. Reconnect to try again.');

	/// en: 'Only one GameStream session can be active on this device at a time.'
	String get moonlightSessionLimit => appleStoreRestricted ? '' : ('Only one GameStream session can be active on this device at a time.');

	/// en: 'This build does not include a streaming engine for this platform. You can save the computer, but it cannot play here yet.'
	String get nativeEnginePending => appleStoreRestricted ? '' : ('This build does not include a streaming engine for this platform. You can save the computer, but it cannot play here yet.');

	/// en: 'This build does not include an embedded Steam receiver for this device. You can browse your library and manage computers. Playing here requires a build with a compatible receiver.'
	String get steamEnginePending => appleStoreRestricted ? '' : ('This build does not include an embedded Steam receiver for this device. You can browse your library and manage computers. Playing here requires a build with a compatible receiver.');

	/// en: 'Pyrowave · experimental'
	String get steamBetaTitle => appleStoreRestricted ? '' : ('Pyrowave · experimental');

	/// en: 'Try Steam’s low-latency codec on a fast wired network. Uses substantially more bandwidth. If it cannot start, Pleazyng reconnects using a compatible codec.'
	String get steamBetaDescription => appleStoreRestricted ? '' : ('Try Steam’s low-latency codec on a fast wired network. Uses substantially more bandwidth. If it cannot start, Pleazyng reconnects using a compatible codec.');

	/// en: 'Steam library'
	String get steamLibrary => appleStoreRestricted ? '' : ('Steam library');

	/// en: 'Link Steam account'
	String get linkSteamAccount => appleStoreRestricted ? '' : ('Link Steam account');

	/// en: 'Refresh Steam account'
	String get refreshSteamAccount => appleStoreRestricted ? '' : ('Refresh Steam account');

	/// en: 'Unlink Steam account'
	String get unlinkSteamAccount => appleStoreRestricted ? '' : ('Unlink Steam account');

	/// en: 'Remove this account and its imported catalog from this profile? Your paired computers and shortcuts stay available.'
	String get unlinkSteamAccountConfirm => appleStoreRestricted ? '' : ('Remove this account and its imported catalog from this profile? Your paired computers and shortcuts stay available.');

	/// en: 'Steam account linked. Games imported.'
	String get steamAccountLinked => appleStoreRestricted ? '' : ('Steam account linked. Games imported.');

	/// en: 'Steam account linked. Its library is private or unavailable, so no games were imported.'
	String get steamLibraryPrivate => appleStoreRestricted ? '' : ('Steam account linked. Its library is private or unavailable, so no games were imported.');

	/// en: 'Connecting…'
	String get connecting => appleStoreRestricted ? '' : ('Connecting…');

	/// en: 'Disconnect'
	String get disconnect => appleStoreRestricted ? '' : ('Disconnect');

	/// en: 'Stream controls'
	String get streamControls => appleStoreRestricted ? '' : ('Stream controls');

	/// en: 'Enter this code in Steam’s Remote Play pairing prompt on your computer. Keep this screen open until Steam approves.'
	String get steamPairInstructions => appleStoreRestricted ? '' : ('Enter this code in Steam’s Remote Play pairing prompt on your computer. Keep this screen open until Steam approves.');

	/// en: 'Game details'
	String get gameDetails => appleStoreRestricted ? '' : ('Game details');

	/// en: 'Choose computer'
	String get chooseComputer => appleStoreRestricted ? '' : ('Choose computer');

	/// en: 'Connect a computer'
	String get connectComputer => appleStoreRestricted ? '' : ('Connect a computer');

	/// en: 'Connect a gaming computer to play this game inside Pleazyng.'
	String get connectToPlay => appleStoreRestricted ? '' : ('Connect a gaming computer to play this game inside Pleazyng.');

	/// en: 'From Steam'
	String get steamSource => appleStoreRestricted ? '' : ('From Steam');

	/// en: 'Disconnected'
	String get disconnected => appleStoreRestricted ? '' : ('Disconnected');

	/// en: 'Installed'
	String get installed => appleStoreRestricted ? '' : ('Installed');

	/// en: 'Installation incomplete'
	String get installationIncomplete => appleStoreRestricted ? '' : ('Installation incomplete');

	/// en: 'Not in the last inventory'
	String get notInstalled => appleStoreRestricted ? '' : ('Not in the last inventory');

	/// en: 'Installation not checked'
	String get installationUnknown => appleStoreRestricted ? '' : ('Installation not checked');

	/// en: 'All computers'
	String get allComputers => appleStoreRestricted ? '' : ('All computers');

	/// en: 'Import installed games'
	String get importInstalledGames => appleStoreRestricted ? '' : ('Import installed games');

	/// en: 'Connect to this computer with Companion Remote, and enable “Share installed Steam games” in its Games settings. Both devices need a version that supports library sharing.'
	String get inventoryConnectHelp => appleStoreRestricted ? '' : ('Connect to this computer with Companion Remote, and enable “Share installed Steam games” in its Games settings. Both devices need a version that supports library sharing.');

	/// en: 'Use the installed games reported by ${peer} for ${computer}? Only link them if they are the same computer.'
	String inventoryConfirm({required Object peer, required Object computer}) => appleStoreRestricted ? '' : ('Use the installed games reported by ${peer} for ${computer}? Only link them if they are the same computer.');

	/// en: 'Installed games updated.'
	String get inventoryImported => appleStoreRestricted ? '' : ('Installed games updated.');

	/// en: 'Last checked ${date}'
	String inventoryChecked({required Object date}) => appleStoreRestricted ? '' : ('Last checked ${date}');

	/// en: 'Share installed Steam games'
	String get shareLibrary => appleStoreRestricted ? '' : ('Share installed Steam games');

	/// en: 'Allow paired Companion Remote devices in this profile to read the names and installation state of games on this computer. Steam sign-in data and file paths stay here. Enable the Companion Remote server to connect.'
	String get shareLibraryHelp => appleStoreRestricted ? '' : ('Allow paired Companion Remote devices in this profile to read the names and installation state of games on this computer. Steam sign-in data and file paths stay here. Enable the Companion Remote server to connect.');

	/// en: 'Steam installation folder'
	String get steamInstallFolder => appleStoreRestricted ? '' : ('Steam installation folder');

	/// en: 'Find automatically'
	String get automaticFolder => appleStoreRestricted ? '' : ('Find automatically');

	/// en: 'Steam stream quality'
	String get streamQuality => appleStoreRestricted ? '' : ('Steam stream quality');

	/// en: 'Steam controllers'
	String get controllerSeats => appleStoreRestricted ? '' : ('Steam controllers');

	/// en: 'Allow companion game session controls'
	String get allowSessionControl => appleStoreRestricted ? '' : ('Allow companion game session controls');

	/// en: 'Let your authenticated companion view active game titles, choose game audio, show a stream fullscreen or disconnect it. Disconnecting leaves the game running on its computer. Off by default for each profile.'
	String get allowSessionControlHelp => appleStoreRestricted ? '' : ('Let your authenticated companion view active game titles, choose game audio, show a stream fullscreen or disconnect it. Disconnecting leaves the game running on its computer. Off by default for each profile.');

	/// en: 'Game sessions'
	String get remoteSessions => appleStoreRestricted ? '' : ('Game sessions');

	/// en: 'Control streams inside Pleazyng on the connected device. This does not quit games on their computers or send gamepad input.'
	String get remoteSessionsHelp => appleStoreRestricted ? '' : ('Control streams inside Pleazyng on the connected device. This does not quit games on their computers or send gamepad input.');

	/// en: 'Enable companion game session controls in Games settings on the connected device.'
	String get remoteSessionsDenied => appleStoreRestricted ? '' : ('Enable companion game session controls in Games settings on the connected device.');

	/// en: 'Game session controls are unavailable. Reconnect or refresh to try again.'
	String get remoteSessionsUnavailable => appleStoreRestricted ? '' : ('Game session controls are unavailable. Reconnect or refresh to try again.');

	/// en: 'The request was accepted. Refresh to check the current sessions.'
	String get remoteSessionSubmitted => appleStoreRestricted ? '' : ('The request was accepted. Refresh to check the current sessions.');

	/// en: 'No active game streams are available on this device.'
	String get noRemoteSessions => appleStoreRestricted ? '' : ('No active game streams are available on this device.');

	/// en: 'Game audio is selected'
	String get remoteSessionAudible => appleStoreRestricted ? '' : ('Game audio is selected');

	/// en: 'Game audio is not selected'
	String get remoteSessionMuted => appleStoreRestricted ? '' : ('Game audio is not selected');

	/// en: 'Game session actions'
	String get remoteSessionActions => appleStoreRestricted ? '' : ('Game session actions');

	/// en: 'Listen to this game'
	String get remoteSessionListen => appleStoreRestricted ? '' : ('Listen to this game');

	/// en: 'Mute this game'
	String get remoteSessionMute => appleStoreRestricted ? '' : ('Mute this game');

	/// en: 'Refresh sessions'
	String get remoteSessionsRefresh => appleStoreRestricted ? '' : ('Refresh sessions');

	/// en: 'Steam connection details'
	String get streamDetails => appleStoreRestricted ? '' : ('Steam connection details');

	/// en: 'Steam can adapt its bitrate and frame rate using receiver feedback. Your stream quality setting supplies the requested limits.'
	String get streamFeedbackHelp => appleStoreRestricted ? '' : ('Steam can adapt its bitrate and frame rate using receiver feedback. Your stream quality setting supplies the requested limits.');

	/// en: 'Receiver measurements'
	String get streamMeasurements => appleStoreRestricted ? '' : ('Receiver measurements');

	/// en: 'Not available yet'
	String get streamMeasurementsUnavailable => appleStoreRestricted ? '' : ('Not available yet');

	/// en: 'Video format'
	String get streamVideo => appleStoreRestricted ? '' : ('Video format');

	/// en: 'Decoder'
	String get streamDecoder => appleStoreRestricted ? '' : ('Decoder');

	/// en: 'Hardware'
	String get streamHardwareDecoder => appleStoreRestricted ? '' : ('Hardware');

	/// en: 'Software'
	String get streamSoftwareDecoder => appleStoreRestricted ? '' : ('Software');

	/// en: 'Vulkan with CPU readback'
	String get streamReadbackDecoder => appleStoreRestricted ? '' : ('Vulkan with CPU readback');

	/// en: 'Metal · direct GPU'
	String get streamMetalDecoder => appleStoreRestricted ? '' : ('Metal · direct GPU');

	/// en: 'Color sampling'
	String get streamChroma => appleStoreRestricted ? '' : ('Color sampling');

	/// en: 'Host frame rate target'
	String get streamHostFps => appleStoreRestricted ? '' : ('Host frame rate target');

	/// en: 'Host bitrate target'
	String get streamHostBitrate => appleStoreRestricted ? '' : ('Host bitrate target');

	/// en: 'Host-reported frame rate limits'
	String get streamLimits => appleStoreRestricted ? '' : ('Host-reported frame rate limits');

	/// en: 'Host capture or encoder'
	String get streamLimitHost => appleStoreRestricted ? '' : ('Host capture or encoder');

	/// en: 'Network'
	String get streamLimitNetwork => appleStoreRestricted ? '' : ('Network');

	/// en: 'Receiver decoder'
	String get streamLimitDecoder => appleStoreRestricted ? '' : ('Receiver decoder');

	/// en: 'Burst throttling'
	String get streamLimitBurst => appleStoreRestricted ? '' : ('Burst throttling');

	/// en: 'Frames submitted to the display'
	String get streamPresentedFps => appleStoreRestricted ? '' : ('Frames submitted to the display');

	/// en: 'Received video payload'
	String get streamReceivedBitrate => appleStoreRestricted ? '' : ('Received video payload');

	/// en: 'Average receiver frame completion'
	String get streamCompletionTime => appleStoreRestricted ? '' : ('Average receiver frame completion');

	/// en: 'Receiver-dropped frames this session'
	String get streamDroppedFrames => appleStoreRestricted ? '' : ('Receiver-dropped frames this session');

	/// en: 'Video queue'
	String get streamVideoQueue => appleStoreRestricted ? '' : ('Video queue');

	/// en: 'Audio queue'
	String get streamAudioQueue => appleStoreRestricted ? '' : ('Audio queue');

	/// en: 'Audio channels'
	String get streamAudioChannels => appleStoreRestricted ? '' : ('Audio channels');

	/// en: 'Input packets queued + awaiting confirmation'
	String get streamInputBacklog => appleStoreRestricted ? '' : ('Input packets queued + awaiting confirmation');

	/// en: 'Reliable packet retries this session'
	String get streamReliableRetries => appleStoreRestricted ? '' : ('Reliable packet retries this session');

	/// en: 'Reliable packets abandoned this session'
	String get streamReliableGiveUps => appleStoreRestricted ? '' : ('Reliable packets abandoned this session');

	/// en: 'Longest reliable packet acknowledgement'
	String get streamMaxAck => appleStoreRestricted ? '' : ('Longest reliable packet acknowledgement');

	/// en: 'Updated once a second while this view is open. Video bitrate excludes network overhead. Frame completion includes receiver queuing, decoding and submission to the display; it does not measure network latency or screen scanout. Packet acknowledgement includes retries and is not RTT. Measurements stay on this device.'
	String get streamMeasurementsHelp => appleStoreRestricted ? '' : ('Updated once a second while this view is open. Video bitrate excludes network overhead. Frame completion includes receiver queuing, decoding and submission to the display; it does not measure network latency or screen scanout. Packet acknowledgement includes retries and is not RTT. Measurements stay on this device.');

	/// en: 'Applies to new connections. Up to four controllers, assigned in order of first input. Touch controls share player one. Extra controllers are ignored; game support varies.'
	String get controllerSeatsHelp => appleStoreRestricted ? '' : ('Applies to new connections. Up to four controllers, assigned in order of first input. Touch controls share player one. Extra controllers are ignored; game support varies.');

	/// en: 'Applies to new Steam connections. These are requested limits; the host and receiver decide the actual stream. Pyrowave may use more bandwidth than the bitrate limit.'
	String get streamQualityHelp => appleStoreRestricted ? '' : ('Applies to new Steam connections. These are requested limits; the host and receiver decide the actual stream. Pyrowave may use more bandwidth than the bitrate limit.');

	/// en: 'Steam video codec'
	String get streamCodec => appleStoreRestricted ? '' : ('Steam video codec');

	/// en: 'Automatic allows HEVC on compatible receivers. Choose H.264 for compatibility. Also applies when experimental Pyrowave falls back. Changes apply to new connections.'
	String get streamCodecHelp => appleStoreRestricted ? '' : ('Automatic allows HEVC on compatible receivers. Choose H.264 for compatibility. Also applies when experimental Pyrowave falls back. Changes apply to new connections.');

	/// en: 'Automatic · H.264 / HEVC / AV1'
	String get codecAutomatic => appleStoreRestricted ? '' : ('Automatic · H.264 / HEVC / AV1');

	/// en: 'Balanced'
	String get qualityBalanced => appleStoreRestricted ? '' : ('Balanced');

	/// en: 'Lower bandwidth'
	String get qualityReducedBandwidth => appleStoreRestricted ? '' : ('Lower bandwidth');

	/// en: 'Sharper picture'
	String get qualitySharperPicture => appleStoreRestricted ? '' : ('Sharper picture');

	/// en: 'Lower frame rate'
	String get qualityReducedFrameRate => appleStoreRestricted ? '' : ('Lower frame rate');

	/// en: 'Reconnect'
	String get reconnect => appleStoreRestricted ? '' : ('Reconnect');

	/// en: 'Reconnecting…'
	String get reconnecting => appleStoreRestricted ? '' : ('Reconnecting…');

	/// en: 'Disconnecting leaves the game running on the computer.'
	String get disconnectHelp => appleStoreRestricted ? '' : ('Disconnecting leaves the game running on the computer.');

	/// en: 'Steam activity'
	String get steamActivity => appleStoreRestricted ? '' : ('Steam activity');

	/// en: 'Include friends playing'
	String get includeFriends => appleStoreRestricted ? '' : ('Include friends playing');

	/// en: 'Also ask Steam which friends are playing this game. Respects Steam privacy settings. Off by default.'
	String get includeFriendsHelp => appleStoreRestricted ? '' : ('Also ask Steam which friends are playing this game. Respects Steam privacy settings. Off by default.');

	/// en: 'Load Steam activity'
	String get loadSteamActivity => appleStoreRestricted ? '' : ('Load Steam activity');

	/// en: 'Loading Steam activity…'
	String get activityLoading => appleStoreRestricted ? '' : ('Loading Steam activity…');

	/// en: 'Steam activity is unavailable. Try again shortly.'
	String get activityUnavailable => appleStoreRestricted ? '' : ('Steam activity is unavailable. Try again shortly.');

	/// en: 'Private or unavailable from Steam.'
	String get activityPrivate => appleStoreRestricted ? '' : ('Private or unavailable from Steam.');

	/// en: 'Achievements'
	String get achievements => appleStoreRestricted ? '' : ('Achievements');

	/// en: '$unlocked of $total unlocked'
	String achievementProgress({required Object unlocked, required Object total}) => appleStoreRestricted ? '' : ('${unlocked} of ${total} unlocked');

	/// en: 'Hidden achievement'
	String get hiddenAchievement => appleStoreRestricted ? '' : ('Hidden achievement');

	/// en: 'Details appear after you unlock it.'
	String get hiddenAchievementHelp => appleStoreRestricted ? '' : ('Details appear after you unlock it.');

	/// en: 'Unlocked'
	String get achievementUnlocked => appleStoreRestricted ? '' : ('Unlocked');

	/// en: 'Locked'
	String get achievementLocked => appleStoreRestricted ? '' : ('Locked');

	/// en: 'Show more achievements'
	String get moreAchievements => appleStoreRestricted ? '' : ('Show more achievements');

	/// en: 'Game news'
	String get gameNews => appleStoreRestricted ? '' : ('Game news');

	/// en: 'No recent news available.'
	String get noGameNews => appleStoreRestricted ? '' : ('No recent news available.');

	/// en: 'Friends playing this game'
	String get friendsPlaying => appleStoreRestricted ? '' : ('Friends playing this game');

	/// en: 'No friends are reported playing in this snapshot.'
	String get noFriendsPlaying => appleStoreRestricted ? '' : ('No friends are reported playing in this snapshot.');

	/// en: 'This snapshot is limited; some achievements or friends may not be included.'
	String get activityTruncated => appleStoreRestricted ? '' : ('This snapshot is limited; some achievements or friends may not be included.');

	/// en: 'Steam store'
	String get steamStore => appleStoreRestricted ? '' : ('Steam store');

	/// en: 'Community'
	String get steamCommunity => appleStoreRestricted ? '' : ('Community');

	/// en: 'Workshop'
	String get steamWorkshop => appleStoreRestricted ? '' : ('Workshop');

	/// en: 'Open Steam page'
	String get openSteamPage => appleStoreRestricted ? '' : ('Open Steam page');

	/// en: 'Open this game’s Steam page in your browser? Your browser’s Steam sign-in and privacy settings apply.'
	String get openSteamPageHelp => appleStoreRestricted ? '' : ('Open this game’s Steam page in your browser? Your browser’s Steam sign-in and privacy settings apply.');

	/// en: 'Launch on computer'
	String get launchOnComputer => appleStoreRestricted ? '' : ('Launch on computer');

	/// en: 'Install on computer'
	String get installOnComputer => appleStoreRestricted ? '' : ('Install on computer');

	/// en: 'Open Steam on computer'
	String get hostLibrary => appleStoreRestricted ? '' : ('Open Steam on computer');

	/// en: 'Open downloads on computer'
	String get hostDownloads => appleStoreRestricted ? '' : ('Open downloads on computer');

	/// en: 'Send this action to $computer? Steam on that computer handles ownership, downloads, family availability and any cloud-save prompts. This does not start a stream.'
	String hostActionConfirm({required Object computer}) => appleStoreRestricted ? '' : ('Send this action to ${computer}? Steam on that computer handles ownership, downloads, family availability and any cloud-save prompts. This does not start a stream.');

	/// en: 'Pair with this computer through Companion Remote and import its installed games first. The authenticated computer identity must match.'
	String get hostActionPairingHelp => appleStoreRestricted ? '' : ('Pair with this computer through Companion Remote and import its installed games first. The authenticated computer identity must match.');

	/// en: 'Request handed to Steam on the computer. Check Steam for the result or any prompts.'
	String get hostActionSubmitted => appleStoreRestricted ? '' : ('Request handed to Steam on the computer. Check Steam for the result or any prompts.');

	/// en: 'This computer has not allowed that Steam action. Enable the corresponding permission in its Games settings.'
	String get hostActionDenied => appleStoreRestricted ? '' : ('This computer has not allowed that Steam action. Enable the corresponding permission in its Games settings.');

	/// en: 'Allow paired remotes to control Steam'
	String get allowHostActions => appleStoreRestricted ? '' : ('Allow paired remotes to control Steam');

	/// en: 'Paired Companion Remotes may launch installed games and open Steam or downloads on this computer. Off by default; separate from library sharing.'
	String get allowHostActionsHelp => appleStoreRestricted ? '' : ('Paired Companion Remotes may launch installed games and open Steam or downloads on this computer. Off by default; separate from library sharing.');

	/// en: 'Allow Steam install requests'
	String get allowHostInstall => appleStoreRestricted ? '' : ('Allow Steam install requests');

	/// en: 'Also allow paired remotes to send installation requests to Steam. Requires Steam control above. Steam handles disk space, ownership and prompts. Off by default.'
	String get allowHostInstallHelp => appleStoreRestricted ? '' : ('Also allow paired remotes to send installation requests to Steam. Requires Steam control above. Steam handles disk space, ownership and prompts. Off by default.');

	/// en: 'Steam audio'
	String get streamAudio => appleStoreRestricted ? '' : ('Steam audio');

	/// en: 'Request stereo, quad or 5.1 audio for new streams. Surround needs a compatible host and speaker output. If the channel layout or output is unsupported, Pleazyng retries in stereo. Stream details show the negotiated channel count.'
	String get streamAudioHelp => appleStoreRestricted ? '' : ('Request stereo, quad or 5.1 audio for new streams. Surround needs a compatible host and speaker output. If the channel layout or output is unsupported, Pleazyng retries in stereo. Stream details show the negotiated channel count.');

	/// en: 'Stereo'
	String get audioStereo => appleStoreRestricted ? '' : ('Stereo');

	/// en: 'Quad (4 speakers)'
	String get audioQuad => appleStoreRestricted ? '' : ('Quad (4 speakers)');

	/// en: 'Surround (5.1)'
	String get audioSurround51 => appleStoreRestricted ? '' : ('Surround (5.1)');

	/// en: 'Configure Steam Input on computer'
	String get inputOnComputer => appleStoreRestricted ? '' : ('Configure Steam Input on computer');

	/// en: 'Cloud and game settings on computer'
	String get propertiesOnComputer => appleStoreRestricted ? '' : ('Cloud and game settings on computer');

	/// en: 'Open in Steam'
	String get openInSteam => appleStoreRestricted ? '' : ('Open in Steam');

	/// en: 'Steam Cloud files'
	String get steamCloudFiles => appleStoreRestricted ? '' : ('Steam Cloud files');

	/// en: 'Steam Families'
	String get steamFamilies => appleStoreRestricted ? '' : ('Steam Families');

	/// en: 'Open this game’s Steam Cloud files in your browser? Check the signed-in Steam account; it may differ from the account linked to Pleazyng. Steam handles downloads, sync and conflicts. Files depend on the game’s Cloud support.'
	String get steamCloudHelp => appleStoreRestricted ? '' : ('Open this game’s Steam Cloud files in your browser? Check the signed-in Steam account; it may differ from the account linked to Pleazyng. Steam handles downloads, sync and conflicts. Files depend on the game’s Cloud support.');

	/// en: 'Open Steam Families in your browser? Check the signed-in Steam account; it may differ from the account linked to Pleazyng. Invitations, household eligibility, copy availability and parental controls are managed by Steam.'
	String get steamFamiliesHelp => appleStoreRestricted ? '' : ('Open Steam Families in your browser? Check the signed-in Steam account; it may differ from the account linked to Pleazyng. Invitations, household eligibility, copy availability and parental controls are managed by Steam.');

	/// en: 'Directional pad up'
	String get touchDpadUp => appleStoreRestricted ? '' : ('Directional pad up');

	/// en: 'Directional pad down'
	String get touchDpadDown => appleStoreRestricted ? '' : ('Directional pad down');

	/// en: 'Directional pad left'
	String get touchDpadLeft => appleStoreRestricted ? '' : ('Directional pad left');

	/// en: 'Directional pad right'
	String get touchDpadRight => appleStoreRestricted ? '' : ('Directional pad right');

	/// en: 'Left shoulder button'
	String get touchLeftBumper => appleStoreRestricted ? '' : ('Left shoulder button');

	/// en: 'Right shoulder button'
	String get touchRightBumper => appleStoreRestricted ? '' : ('Right shoulder button');

	/// en: 'Left trigger'
	String get touchLeftTrigger => appleStoreRestricted ? '' : ('Left trigger');

	/// en: 'Right trigger'
	String get touchRightTrigger => appleStoreRestricted ? '' : ('Right trigger');

	/// en: 'View button'
	String get touchViewButton => appleStoreRestricted ? '' : ('View button');

	/// en: 'Menu button'
	String get touchMenuButton => appleStoreRestricted ? '' : ('Menu button');

	/// en: 'Drag to move. Double-tap to press the stick.'
	String get touchStickHint => appleStoreRestricted ? '' : ('Drag to move. Double-tap to press the stick.');

	/// en: 'Connect to view and download this game’s Steam Cloud files. Access in Pleazyng is temporary and ends when you close this view.'
	String get cloudAccessHelp => appleStoreRestricted ? '' : ('Connect to view and download this game’s Steam Cloud files. Access in Pleazyng is temporary and ends when you close this view.');

	/// en: 'Allow Cloud changes'
	String get cloudEnableChanges => appleStoreRestricted ? '' : ('Allow Cloud changes');

	/// en: 'Close the game on all computers and let Steam finish syncing. Replacing or deleting Cloud files can affect saves on every computer. Download a backup first. If a change fails, refresh and check the files before trying again.'
	String get cloudChangeHelp => appleStoreRestricted ? '' : ('Close the game on all computers and let Steam finish syncing. Replacing or deleting Cloud files can affect saves on every computer. Download a backup first. If a change fails, refresh and check the files before trying again.');

	/// en: 'Replace from file…'
	String get cloudReplace => appleStoreRestricted ? '' : ('Replace from file…');

	/// en: 'Download file'
	String get cloudDownload => appleStoreRestricted ? '' : ('Download file');

	/// en: 'No Steam Cloud files for this game.'
	String get cloudEmpty => appleStoreRestricted ? '' : ('No Steam Cloud files for this game.');

	/// en: 'Replace ${name} with the selected file? This overwrites the Cloud copy, which Steam may sync to your computers.'
	String cloudReviewReplace({required Object name}) => appleStoreRestricted ? '' : ('Replace ${name} with the selected file? This overwrites the Cloud copy, which Steam may sync to your computers.');

	/// en: 'Permanently delete ${name} from Steam Cloud? This cannot be undone here. Steam may sync the deletion to your computers.'
	String cloudReviewDelete({required Object name}) => appleStoreRestricted ? '' : ('Permanently delete ${name} from Steam Cloud? This cannot be undone here. Steam may sync the deletion to your computers.');

	/// en: 'The file may have changed or the result is uncertain. Refresh and check the Cloud files before trying again.'
	String get cloudRefreshRequired => appleStoreRestricted ? '' : ('The file may have changed or the result is uncertain. Refresh and check the Cloud files before trying again.');

	/// en: 'Cloud file transfers are limited to ${size}.'
	String cloudLimit({required Object size}) => appleStoreRestricted ? '' : ('Cloud file transfers are limited to ${size}.');

	/// en: 'Cloud change completed.'
	String get cloudChanged => appleStoreRestricted ? '' : ('Cloud change completed.');

	/// en: 'Internet streaming'
	String get internetStreaming => appleStoreRestricted ? '' : ('Internet streaming');

	/// en: 'Use paired Companion computers away from home. Link the same Steam account and enable this on both devices, keep the computer’s Companion Remote server running, and import its installed games once. Connections prefer direct access, then use an encrypted relay. This shares your network address with the paired device and relay operator and can use substantial data. Internet streams use a compatible codec; Pyrowave and HDR remain local.'
	String get internetStreamingHelp => appleStoreRestricted ? '' : ('Use paired Companion computers away from home. Link the same Steam account and enable this on both devices, keep the computer’s Companion Remote server running, and import its installed games once. Connections prefer direct access, then use an encrypted relay. This shares your network address with the paired device and relay operator and can use substantial data. Internet streams use a compatible codec; Pyrowave and HDR remain local.');

	/// en: 'Direct encrypted connection'
	String get internetDirect => appleStoreRestricted ? '' : ('Direct encrypted connection');

	/// en: 'Encrypted relay · additional latency possible'
	String get internetRelay => appleStoreRestricted ? '' : ('Encrypted relay · additional latency possible');

	/// en: 'Authorize Steam Families'
	String get familyAuthorize => appleStoreRestricted ? '' : ('Authorize Steam Families');

	/// en: 'Approve a separate, temporary Steam session to manage your family here. Steam grants this session broader account access; Pleazyng uses it only for the family actions you review. Authorization is kept in memory for up to 10 minutes and retired when you close this dialog. No Steam password is requested.'
	String get familyAuthorizeHelp => appleStoreRestricted ? '' : ('Approve a separate, temporary Steam session to manage your family here. Steam grants this session broader account access; Pleazyng uses it only for the family actions you review. Authorization is kept in memory for up to 10 minutes and retired when you close this dialog. No Steam password is requested.');

	/// en: 'Scan this code with the Steam mobile app and approve only the Pleazyng request you just started. Use the same Steam account shown below. Never approve a code sent by someone else.'
	String get familyScanHelp => appleStoreRestricted ? '' : ('Scan this code with the Steam mobile app and approve only the Pleazyng request you just started. Use the same Steam account shown below. Never approve a code sent by someone else.');

	/// en: 'The session expired, Steam refused the request, or its outcome could not be verified. Refresh before reviewing another change. A submitted change is never retried automatically.'
	String get familyRefreshRequired => appleStoreRestricted ? '' : ('The session expired, Steam refused the request, or its outcome could not be verified. Refresh before reviewing another change. A submitted change is never retried automatically.');

	/// en: 'Review the family, account and role below. This can change access to shared games and may start Steam cooldowns. Steam may require another confirmation. A review expires after one minute.'
	String get familyReviewHelp => appleStoreRestricted ? '' : ('Review the family, account and role below. This can change access to shared games and may start Steam cooldowns. Steam may require another confirmation. A review expires after one minute.');

	/// en: 'I have checked the accounts and understand this change.'
	String get familyAcknowledge => appleStoreRestricted ? '' : ('I have checked the accounts and understand this change.');

	/// en: 'Complete the required confirmation in Steam, then refresh here.'
	String get familyNeedsSteam => appleStoreRestricted ? '' : ('Complete the required confirmation in Steam, then refresh here.');

	/// en: 'Change submitted to Steam. The current family is shown below.'
	String get familySubmitted => appleStoreRestricted ? '' : ('Change submitted to Steam. The current family is shown below.');

	/// en: 'Create family'
	String get familyCreate => appleStoreRestricted ? '' : ('Create family');

	/// en: 'Rename family'
	String get familyRename => appleStoreRestricted ? '' : ('Rename family');

	/// en: 'Invite member'
	String get familyInvite => appleStoreRestricted ? '' : ('Invite member');

	/// en: 'Cancel invitation'
	String get familyCancelInvite => appleStoreRestricted ? '' : ('Cancel invitation');

	/// en: 'Resend invitation'
	String get familyResendInvite => appleStoreRestricted ? '' : ('Resend invitation');

	/// en: 'Remove member'
	String get familyRemove => appleStoreRestricted ? '' : ('Remove member');

	/// en: 'Leave family'
	String get familyLeave => appleStoreRestricted ? '' : ('Leave family');

	/// en: 'Delete empty family'
	String get familyDelete => appleStoreRestricted ? '' : ('Delete empty family');

	/// en: 'Restore family'
	String get familyRestore => appleStoreRestricted ? '' : ('Restore family');

	/// en: 'Join family'
	String get familyJoin => appleStoreRestricted ? '' : ('Join family');

	/// en: 'Prefer this member’s copy'
	String get familyPreferredLender => appleStoreRestricted ? '' : ('Prefer this member’s copy');

	/// en: 'Family name'
	String get familyName => appleStoreRestricted ? '' : ('Family name');

	/// en: 'SteamID64'
	String get familySteamId => appleStoreRestricted ? '' : ('SteamID64');

	/// en: 'Family role'
	String get familyRole => appleStoreRestricted ? '' : ('Family role');

	/// en: 'Adult'
	String get familyAdult => appleStoreRestricted ? '' : ('Adult');

	/// en: 'Child'
	String get familyChild => appleStoreRestricted ? '' : ('Child');

	/// en: 'Review change'
	String get familyReview => appleStoreRestricted ? '' : ('Review change');

	/// en: 'You are not in a Steam family.'
	String get familyNoFamily => appleStoreRestricted ? '' : ('You are not in a Steam family.');

	/// en: 'Steam cooldown: up to ${days} days remaining.'
	String familyCooldown({required Object days}) => appleStoreRestricted ? '' : ('Steam cooldown: up to ${days} days remaining.');

	/// en: 'Invitations for you'
	String get familyInvitations => appleStoreRestricted ? '' : ('Invitations for you');

	/// en: 'Pending invitations'
	String get familyPendingInvites => appleStoreRestricted ? '' : ('Pending invitations');

	/// en: 'Controller layout'
	String get controllerLayout => appleStoreRestricted ? '' : ('Controller layout');

	/// en: 'Saved for this game and Pleazyng profile on every computer. These mappings adjust the streamed controller before Steam Input applies its own layout. Changing a layout releases held controls.'
	String get controllerLayoutHelp => appleStoreRestricted ? '' : ('Saved for this game and Pleazyng profile on every computer. These mappings adjust the streamed controller before Steam Input applies its own layout. Changing a layout releases held controls.');

	/// en: 'Controller layout could not be applied. Open the layout to retry or reset it. Input stays paused if the receiver cannot confirm its layout.'
	String get controllerLayoutFailed => appleStoreRestricted ? '' : ('Controller layout could not be applied. Open the layout to retry or reset it. Input stays paused if the receiver cannot confirm its layout.');

	/// en: 'Player ${number:int}'
	String controllerPlayer({required int number}) => appleStoreRestricted ? '' : ('Player ${number}');

	/// en: 'Back / View'
	String get padBack => appleStoreRestricted ? '' : ('Back / View');

	/// en: 'Guide'
	String get padGuide => appleStoreRestricted ? '' : ('Guide');

	/// en: 'Start / Menu'
	String get padStart => appleStoreRestricted ? '' : ('Start / Menu');

	/// en: 'Left stick press'
	String get padLeftStick => appleStoreRestricted ? '' : ('Left stick press');

	/// en: 'Right stick press'
	String get padRightStick => appleStoreRestricted ? '' : ('Right stick press');

	/// en: 'Left bumper'
	String get padLeftBumper => appleStoreRestricted ? '' : ('Left bumper');

	/// en: 'Right bumper'
	String get padRightBumper => appleStoreRestricted ? '' : ('Right bumper');

	/// en: 'D-pad up'
	String get padUp => appleStoreRestricted ? '' : ('D-pad up');

	/// en: 'D-pad down'
	String get padDown => appleStoreRestricted ? '' : ('D-pad down');

	/// en: 'D-pad left'
	String get padLeft => appleStoreRestricted ? '' : ('D-pad left');

	/// en: 'D-pad right'
	String get padRight => appleStoreRestricted ? '' : ('D-pad right');

	/// en: 'Disabled'
	String get padDisabled => appleStoreRestricted ? '' : ('Disabled');

	/// en: 'left stick horizontal'
	String get padLeftX => appleStoreRestricted ? '' : ('left stick horizontal');

	/// en: 'left stick vertical'
	String get padLeftY => appleStoreRestricted ? '' : ('left stick vertical');

	/// en: 'right stick horizontal'
	String get padRightX => appleStoreRestricted ? '' : ('right stick horizontal');

	/// en: 'right stick vertical'
	String get padRightY => appleStoreRestricted ? '' : ('right stick vertical');

	/// en: 'Invert $axis'
	String invertAxis({required Object axis}) => appleStoreRestricted ? '' : ('Invert ${axis}');

	/// en: 'Swap left and right sticks'
	String get swapSticks => appleStoreRestricted ? '' : ('Swap left and right sticks');

	/// en: 'Swap left and right triggers'
	String get swapTriggers => appleStoreRestricted ? '' : ('Swap left and right triggers');

	/// en: 'Stick deadzone'
	String get stickDeadzone => appleStoreRestricted ? '' : ('Stick deadzone');

	/// en: 'Trigger deadzone'
	String get triggerDeadzone => appleStoreRestricted ? '' : ('Trigger deadzone');

	/// en: 'Steam controls'
	String get steamTools => appleStoreRestricted ? '' : ('Steam controls');

	/// en: 'Steam overlay · Remote Play Together'
	String get steamOverlay => appleStoreRestricted ? '' : ('Steam overlay · Remote Play Together');

	/// en: 'Open the host’s Steam overlay to invite friends in games that support Remote Play Together. This sends Shift+Tab; Steam must have that shortcut enabled. Steam handles invitations, eligibility and guest permissions.'
	String get steamOverlayHelp => appleStoreRestricted ? '' : ('Open the host’s Steam overlay to invite friends in games that support Remote Play Together. This sends Shift+Tab; Steam must have that shortcut enabled. Steam handles invitations, eligibility and guest permissions.');

	/// en: 'Take Steam screenshot'
	String get steamScreenshot => appleStoreRestricted ? '' : ('Take Steam screenshot');

	/// en: 'Send F12 to capture a screenshot on the streaming computer. Steam must have that shortcut enabled. Captures remain in Steam on that computer; this does not upload or share them.'
	String get steamScreenshotHelp => appleStoreRestricted ? '' : ('Send F12 to capture a screenshot on the streaming computer. Steam must have that shortcut enabled. Captures remain in Steam on that computer; this does not upload or share them.');

	/// en: 'Shortcut sent to the streaming computer'
	String get steamShortcutSent => appleStoreRestricted ? '' : ('Shortcut sent to the streaming computer');

	/// en: 'The streaming computer could not accept the shortcut. Focus this game and try again.'
	String get steamShortcutFailed => appleStoreRestricted ? '' : ('The streaming computer could not accept the shortcut. Focus this game and try again.');

	/// en: 'Install with a nearby computer'
	String get lanInstallTitle => appleStoreRestricted ? '' : ('Install with a nearby computer');

	/// en: 'Steam can copy game files from another computer on the same local network when you start an installation. Both Steam clients must be online, allow local transfers, and have compatible current game files. Steam chooses the source and verifies the files; saves and Cloud files are not transferred.'
	String get lanInstallHelp => appleStoreRestricted ? '' : ('Steam can copy game files from another computer on the same local network when you start an installation. Both Steam clients must be online, allow local transfers, and have compatible current game files. Steam chooses the source and verifies the files; saves and Cloud files are not transferred.');

	/// en: 'These computers last reported the game installed. This does not confirm they are online, nearby or eligible to transfer:'
	String get lanInstallCandidates => appleStoreRestricted ? '' : ('These computers last reported the game installed. This does not confirm they are online, nearby or eligible to transfer:');

	/// en: 'No other computer has reported this game installed yet. Refresh inventories after enabling sharing on your computers.'
	String get lanInstallNoCandidates => appleStoreRestricted ? '' : ('No other computer has reported this game installed yet. Refresh inventories after enabling sharing on your computers.');

	/// en: 'Install on $computer'
	String lanInstallTarget({required Object computer}) => appleStoreRestricted ? '' : ('Install on ${computer}');

	/// en: 'Ultra HD · capable hardware required'
	String get qualityUltraHd => appleStoreRestricted ? '' : ('Ultra HD · capable hardware required');

	/// en: 'High refresh rate · capable display required'
	String get qualityHighRefresh => appleStoreRestricted ? '' : ('High refresh rate · capable display required');

	/// en: 'Enter text in game'
	String get textInput => appleStoreRestricted ? '' : ('Enter text in game');

	/// en: 'Compose with your device’s keyboard, then send to the focused text field on the streaming computer. Steam and the game must support text input. The draft is not saved.'
	String get textInputHelp => appleStoreRestricted ? '' : ('Compose with your device’s keyboard, then send to the focused text field on the streaming computer. Steam and the game must support text input. The draft is not saved.');

	/// en: 'Finish IME composition before sending. Up to 512 UTF-8 bytes.'
	String get textInputLimit => appleStoreRestricted ? '' : ('Finish IME composition before sending. Up to 512 UTF-8 bytes.');

	/// en: 'Shorten the text or remove control characters.'
	String get textInputInvalid => appleStoreRestricted ? '' : ('Shorten the text or remove control characters.');

	/// en: 'Text submitted to the streaming computer'
	String get textInputSent => appleStoreRestricted ? '' : ('Text submitted to the streaming computer');

	/// en: 'Send text'
	String get sendText => appleStoreRestricted ? '' : ('Send text');

	/// en: 'Steam touch control opacity'
	String get touchOpacity => appleStoreRestricted ? '' : ('Steam touch control opacity');

	/// en: 'Swap Steam controller sides'
	String get swapTouchSides => appleStoreRestricted ? '' : ('Swap Steam controller sides');

	/// en: 'Applied when the next Steam stream opens. Button labels and actions stay the same; hit targets stay at least 48 pixels. Center controls keep their position.'
	String get touchAppearanceHelp => appleStoreRestricted ? '' : ('Applied when the next Steam stream opens. Button labels and actions stay the same; hit targets stay at least 48 pixels. Center controls keep their position.');

	/// en: 'Microphone muted'
	String get microphoneMuted => appleStoreRestricted ? '' : ('Microphone muted');

	/// en: 'Starting microphone…'
	String get microphoneStarting => appleStoreRestricted ? '' : ('Starting microphone…');

	/// en: 'Microphone shared with Steam'
	String get microphoneActive => appleStoreRestricted ? '' : ('Microphone shared with Steam');

	/// en: 'Share microphone'
	String get microphoneEnable => appleStoreRestricted ? '' : ('Share microphone');

	/// en: 'Send live microphone audio to this paired Steam computer for game and voice chat. Recording stops when you leave the stream, open a dialog, or switch input ownership. You must turn it on again. Use headphones to avoid feedback.'
	String get microphoneHelp => appleStoreRestricted ? '' : ('Send live microphone audio to this paired Steam computer for game and voice chat. Recording stops when you leave the stream, open a dialog, or switch input ownership. You must turn it on again. Use headphones to avoid feedback.');

	/// en: 'The microphone could not start. Check device permissions, the input device and the host’s Remote Play microphone setting, then try again.'
	String get microphoneFailed => appleStoreRestricted ? '' : ('The microphone could not start. Check device permissions, the input device and the host’s Remote Play microphone setting, then try again.');

	/// en: 'Mute microphone'
	String get microphoneMute => appleStoreRestricted ? '' : ('Mute microphone');

	/// en: 'Controller vibration'
	String get controllerRumble => appleStoreRestricted ? '' : ('Controller vibration');

	/// en: 'Forward game feedback to supported controllers while this game has input. Applies to the next stream.'
	String get controllerRumbleHelp => appleStoreRestricted ? '' : ('Forward game feedback to supported controllers while this game has input. Applies to the next stream.');

	/// en: 'Motion controller profile'
	String get motionController => appleStoreRestricted ? '' : ('Motion controller profile');

	/// en: 'Use a PlayStation-compatible virtual controller for gyro and accelerometer input. Requires a supported physical controller and a game or Steam Input motion binding. Applies to the next stream; button prompts may change.'
	String get motionControllerHelp => appleStoreRestricted ? '' : ('Use a PlayStation-compatible virtual controller for gyro and accelerometer input. Requires a supported physical controller and a game or Steam Input motion binding. Applies to the next stream; button prompts may change.');

	/// en: 'Arrange touch controls'
	String get touchLayout => appleStoreRestricted ? '' : ('Arrange touch controls');

	/// en: 'Drag a control, or select it and adjust its position. Saved for this game and profile, with separate wide and compact layouts.'
	String get touchLayoutHelp => appleStoreRestricted ? '' : ('Drag a control, or select it and adjust its position. Saved for this game and profile, with separate wide and compact layouts.');

	/// en: 'Controls cannot overlap. Choose a clear position.'
	String get touchLayoutCollision => appleStoreRestricted ? '' : ('Controls cannot overlap. Choose a clear position.');

	/// en: 'Horizontal'
	String get touchLayoutHorizontal => appleStoreRestricted ? '' : ('Horizontal');

	/// en: 'Vertical'
	String get touchLayoutVertical => appleStoreRestricted ? '' : ('Vertical');

	/// en: 'Could not save the touch layout. Your previous layout is still available.'
	String get touchLayoutFailed => appleStoreRestricted ? '' : ('Could not save the touch layout. Your previous layout is still available.');

	/// en: 'Position controls'
	String get touchLayoutPosition => appleStoreRestricted ? '' : ('Position controls');

	/// en: 'Game connections'
	String get connections => appleStoreRestricted ? '' : ('Game connections');

	/// en: 'Streaming settings'
	String get streamSettings => appleStoreRestricted ? '' : ('Streaming settings');

	/// en: 'Bring your games together'
	String get setupTitle => appleStoreRestricted ? '' : ('Bring your games together');

	/// en: 'Browse one library across your computers. Choose either connection to get started.'
	String get setupHelp => appleStoreRestricted ? '' : ('Browse one library across your computers. Choose either connection to get started.');

	/// en: 'Your Steam library'
	String get accountSetupTitle => appleStoreRestricted ? '' : ('Your Steam library');

	/// en: 'Link Steam to see your account’s games. Playing also needs a connected computer.'
	String get accountSetupHelp => appleStoreRestricted ? '' : ('Link Steam to see your account’s games. Playing also needs a connected computer.');

	/// en: 'Play from a computer'
	String get computerSetupTitle => appleStoreRestricted ? '' : ('Play from a computer');

	/// en: 'Connect Steam Remote Play or Sunshine on your network. You can play without linking a Steam account.'
	String get computerSetupHelp => appleStoreRestricted ? '' : ('Connect Steam Remote Play or Sunshine on your network. You can play without linking a Steam account.');

	/// en: 'Steam account linked'
	String get accountLinked => appleStoreRestricted ? '' : ('Steam account linked');

	/// en: 'Manage connections'
	String get manageConnections => appleStoreRestricted ? '' : ('Manage connections');

	/// en: 'Clear search and filters'
	String get clearGameFilters => appleStoreRestricted ? '' : ('Clear search and filters');

	/// en: 'Your games will appear here'
	String get emptyLibraryTitle => appleStoreRestricted ? '' : ('Your games will appear here');

	/// en: 'Connect a computer to load its games, or link Steam to browse your account’s library.'
	String get emptyLibraryHelp => appleStoreRestricted ? '' : ('Connect a computer to load its games, or link Steam to browse your account’s library.');

	/// en: 'Select a computer in Game connections to pair and refresh its games. Steam account libraries may also need public game details.'
	String get emptyConnectedHelp => appleStoreRestricted ? '' : ('Select a computer in Game connections to pair and refresh its games. Steam account libraries may also need public game details.');

	/// en: 'Try another computer, include games that are not installed, or clear your search.'
	String get filterEmptyHelp => appleStoreRestricted ? '' : ('Try another computer, include games that are not installed, or clear your search.');

	/// en: 'Installed on ${computer}'
	String installedOn({required Object computer}) => appleStoreRestricted ? '' : ('Installed on ${computer}');

	/// en: '(one) {Installed on ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} computer} (other) {Installed on ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} computers}'
	String installedComputers({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Installed on ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} computer',
		other: 'Installed on ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} computers',
	);

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} saved computer} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} saved computers}'
	String savedComputers({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} saved computer',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} saved computers',
	);

	/// en: 'Connect a computer to play'
	String get connectToPlayShort => appleStoreRestricted ? '' : ('Connect a computer to play');

	/// en: 'Preferred computer'
	String get preferredComputer => appleStoreRestricted ? '' : ('Preferred computer');

	/// en: 'Installation comes from the last library check. Your computer confirms availability when you connect.'
	String get inventorySnapshotHelp => appleStoreRestricted ? '' : ('Installation comes from the last library check. Your computer confirms availability when you connect.');

	/// en: 'Advanced streaming'
	String get advancedStreaming => appleStoreRestricted ? '' : ('Advanced streaming');

	/// en: 'Optional codecs and internet connectivity. Compatible defaults stay enabled.'
	String get advancedStreamingHelp => appleStoreRestricted ? '' : ('Optional codecs and internet connectivity. Compatible defaults stay enabled.');

	/// en: 'Controllers'
	String get controllerSettings => appleStoreRestricted ? '' : ('Controllers');

	/// en: 'Options for ${game}'
	String gameOptions({required Object game}) => appleStoreRestricted ? '' : ('Options for ${game}');

	/// en: 'Keep this computer awake. Pairing and network access are checked as the stream starts.'
	String get streamConnectHelp => appleStoreRestricted ? '' : ('Keep this computer awake. Pairing and network access are checked as the stream starts.');

	/// en: 'Check the computer and connection, then reconnect. Disconnecting here leaves the game running on the computer.'
	String get streamRecoveryHelp => appleStoreRestricted ? '' : ('Check the computer and connection, then reconnect. Disconnecting here leaves the game running on the computer.');

	/// en: 'News and achievements load when requested. Friends activity is optional.'
	String get steamActivityPrivacy => appleStoreRestricted ? '' : ('News and achievements load when requested. Friends activity is optional.');

	/// en: 'Disconnecting…'
	String get disconnecting => appleStoreRestricted ? '' : ('Disconnecting…');

	/// en: 'Use as controller'
	String get useAsController => appleStoreRestricted ? '' : ('Use as controller');

	/// en: 'Use this phone or tablet for controls while you watch and hear the game on the computer. Requires a paired Steam computer.'
	String get controllerOnlyHelp => appleStoreRestricted ? '' : ('Use this phone or tablet for controls while you watch and hear the game on the computer. Requires a paired Steam computer.');

	/// en: 'Your library is available here'
	String get browseOnlyTitle => appleStoreRestricted ? '' : ('Your library is available here');

	/// en: 'Browse games, manage favorites and view Steam activity on this device. Playing here needs a compatible streaming receiver.'
	String get browseOnlyHelp => appleStoreRestricted ? '' : ('Browse games, manage favorites and view Steam activity on this device. Playing here needs a compatible streaming receiver.');

	/// en: 'Save your computers and import their installed games through Companion Remote. Streaming and Steam pairing are unavailable on this device.'
	String get browseComputersHelp => appleStoreRestricted ? '' : ('Save your computers and import their installed games through Companion Remote. Streaming and Steam pairing are unavailable on this device.');

	/// en: 'Connected for this session. This device could not save sign-in securely. Reconnect after changing profiles or restarting Pleazyng.'
	String get steamSessionSignIn => appleStoreRestricted ? '' : ('Connected for this session. This device could not save sign-in securely. Reconnect after changing profiles or restarting Pleazyng.');

	/// en: 'Allow Steam Cloud settings changes'
	String get allowCloudSettings => appleStoreRestricted ? '' : ('Allow Steam Cloud settings changes');

	/// en: 'Let paired Companion devices change this Steam account’s Cloud setting. Requires host actions and explicit consent in the installed Steam host extension.'
	String get allowCloudSettingsHelp => appleStoreRestricted ? '' : ('Let paired Companion devices change this Steam account’s Cloud setting. Requires host actions and explicit consent in the installed Steam host extension.');

	/// en: 'Steam'
	String get steam_f71a8503 => appleStoreRestricted ? '' : ('Steam');

	/// en: '${value1} / ${value2} GiB'
	String gib({required Object value1, required Object value2}) => appleStoreRestricted ? '' : ('${value1} / ${value2} GiB');

	/// en: '${value1} GiB'
	String gib_da17b9f0({required Object value1}) => appleStoreRestricted ? '' : ('${value1} GiB');

	/// en: '${value1} · ${value2} MiB'
	String mib({required Object value1, required Object value2}) => appleStoreRestricted ? '' : ('${value1} · ${value2} MiB');

	/// en: 'Steam AppID: ${value1}'
	String steamAppID({required Object value1}) => appleStoreRestricted ? '' : ('Steam AppID: ${value1}');

	/// en: '${value1} · Vulkan'
	String vulkan({required Object value1}) => appleStoreRestricted ? '' : ('${value1} · Vulkan');

	/// en: 'Nearby computers'
	String get nearby => appleStoreRestricted ? '' : ('Nearby computers');

	/// en: 'Keep Steam Remote Play or Sunshine running on the same network. VPNs and guest networks may need a manual address.'
	String get scanHint => appleStoreRestricted ? '' : ('Keep Steam Remote Play or Sunshine running on the same network. VPNs and guest networks may need a manual address.');

	/// en: 'No computers found on this network. You can enter an address manually.'
	String get noNearby => appleStoreRestricted ? '' : ('No computers found on this network. You can enter an address manually.');

	/// en: 'Looking for computers…'
	String get scanning => appleStoreRestricted ? '' : ('Looking for computers…');

	/// en: 'Steam could not refresh the library. Showing the last available catalog.'
	String get steamLibraryStale => appleStoreRestricted ? '' : ('Steam could not refresh the library. Showing the last available catalog.');

	/// en: 'Showing up to 2,000 games. The Steam catalog was truncated.'
	String get steamLibraryTruncated => appleStoreRestricted ? '' : ('Showing up to 2,000 games. The Steam catalog was truncated.');

	/// en: 'Installation requested. Check Steam Downloads on the target computer, then refresh this library to confirm installation.'
	String get lanInstallSubmitted => appleStoreRestricted ? '' : ('Installation requested. Check Steam Downloads on the target computer, then refresh this library to confirm installation.');

	/// en: 'Use Steam’s game properties to change this game’s Cloud setting, or Steam Settings → Cloud for the account setting. Steam does not expose a public account-wide write API to Pleazyng. Cloud file actions below are separate and require authorized service scopes.'
	String get cloudSettingsHelp => appleStoreRestricted ? '' : ('Use Steam’s game properties to change this game’s Cloud setting, or Steam Settings → Cloud for the account setting. Steam does not expose a public account-wide write API to Pleazyng. Cloud file actions below are separate and require authorized service scopes.');

	/// en: 'Keep the computer awake and Steam Remote Play or Sunshine enabled. Select a computer below to pair and load its games.'
	String get computerSetupHint => appleStoreRestricted ? '' : ('Keep the computer awake and Steam Remote Play or Sunshine enabled. Select a computer below to pair and load its games.');

	/// en: 'Library status'
	String get accountStatus => appleStoreRestricted ? '' : ('Library status');

	/// en: 'Prefer this computer'
	String get preferComputer => appleStoreRestricted ? '' : ('Prefer this computer');

	/// en: 'Choose automatically'
	String get automaticComputer => appleStoreRestricted ? '' : ('Choose automatically');

	/// en: 'Steam is a trademark of Valve Corporation. Pleazyng is an independent application.'
	String get steamAttribution => appleStoreRestricted ? '' : ('Steam is a trademark of Valve Corporation. Pleazyng is an independent application.');

	/// en: 'Steam Cloud on computer'
	String get cloudAccountSetting => appleStoreRestricted ? '' : ('Steam Cloud on computer');

	/// en: 'Steam Cloud settings are unavailable. Enable the host extension and both host-action and Cloud-settings permissions on the selected computer, using the same Steam account.'
	String get cloudBridgeUnavailable => appleStoreRestricted ? '' : ('Steam Cloud settings are unavailable. Enable the host extension and both host-action and Cloud-settings permissions on the selected computer, using the same Steam account.');

	/// en: 'Enable Steam Cloud'
	String get enableAccountCloud => appleStoreRestricted ? '' : ('Enable Steam Cloud');

	/// en: 'Disable Steam Cloud'
	String get disableAccountCloud => appleStoreRestricted ? '' : ('Disable Steam Cloud');

	/// en: 'Change Steam Cloud for all games in the signed-in Steam account on $computer? Close games and let syncing finish first. Other computers may apply this setting later. This does not delete Cloud saves.'
	String cloudAccountConfirm({required Object computer}) => appleStoreRestricted ? '' : ('Change Steam Cloud for all games in the signed-in Steam account on ${computer}? Close games and let syncing finish first. Other computers may apply this setting later. This does not delete Cloud saves.');

	/// en: 'Steam confirmed the Cloud setting on this computer.'
	String get cloudAccountObserved => appleStoreRestricted ? '' : ('Steam confirmed the Cloud setting on this computer.');

	/// en: 'The setting changed since you reviewed it. Open it again to review the current state.'
	String get cloudAccountStale => appleStoreRestricted ? '' : ('The setting changed since you reviewed it. Open it again to review the current state.');

	/// en: 'The change could not be confirmed. It may have applied. Check Steam before trying again.'
	String get cloudAccountUnknown => appleStoreRestricted ? '' : ('The change could not be confirmed. It may have applied. Check Steam before trying again.');
}

// Path: deepLinks
class Translations$deepLinks$en {
	Translations$deepLinks$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'This Pleazyng link isn't valid.'
	String get invalid => 'This Pleazyng link isn\'t valid.';

	/// en: 'No profile matches "${profile}".'
	String profileNotFound({required Object profile}) => 'No profile matches "${profile}".';

	/// en: 'Couldn't reach the server for this link.'
	String get serverUnavailable => 'Couldn\'t reach the server for this link.';

	/// en: 'Couldn't find this title in your libraries.'
	String get notFound => 'Couldn\'t find this title in your libraries.';

	/// en: 'This link can't be played.'
	String get unsupportedItem => 'This link can\'t be played.';

	/// en: 'No Live TV server is available for this link.'
	String get noLiveTv => 'No Live TV server is available for this link.';

	/// en: 'Couldn't find channel "${channel}".'
	String channelNotFound({required Object channel}) => 'Couldn\'t find channel "${channel}".';

	/// en: 'Show link'
	String get showLink => 'Show link';

	/// en: 'Show profile link'
	String get showProfileLink => 'Show profile link';

	/// en: 'Link'
	String get dialogTitle => 'Link';

	/// en: 'Opening this link plays the next episode. Add &mode=shuffle to play the show on shuffle.'
	String get showHint => 'Opening this link plays the next episode. Add &mode=shuffle to play the show on shuffle.';

	/// en: 'Opening this link plays the movie.'
	String get movieHint => 'Opening this link plays the movie.';

	/// en: 'Opening this link plays this episode.'
	String get episodeHint => 'Opening this link plays this episode.';

	/// en: 'Opening this link switches to this profile.'
	String get profileHint => 'Opening this link switches to this profile.';

	/// en: 'Open as ${name}'
	String openAsProfile({required Object name}) => 'Open as ${name}';

	/// en: 'Copy'
	String get copy => 'Copy';

	/// en: 'Link copied'
	String get copied => 'Link copied';

	/// en: 'Legacy link converter'
	String get legacyConverterTitle => 'Legacy link converter';

	/// en: 'Paste or type a saved link to preview a canonical pleazyng:// URI. Legacy plezy:// links convert only when Pleazyng supports their route. Nothing is opened.'
	String get legacyConverterDescription => 'Paste or type a saved link to preview a canonical pleazyng:// URI. Legacy plezy:// links convert only when Pleazyng supports their route. Nothing is opened.';

	/// en: 'Clipboard access failed. You can still type the link and select the preview text to copy it.'
	String get legacyConverterClipboardUnavailable => 'Clipboard access failed. You can still type the link and select the preview text to copy it.';

	/// en: 'Use a pleazyng://, plezyng://, plezxyng://, or plezy:// link.'
	String get legacyConverterUnsupportedScheme => 'Use a pleazyng://, plezyng://, plezxyng://, or plezy:// link.';

	/// en: 'This link does not match a route supported by Pleazyng. Nothing was opened.'
	String get legacyConverterUnsupportedRoute => 'This link does not match a route supported by Pleazyng. Nothing was opened.';
}

// Path: householdSetup
class Translations$householdSetup$en {
	Translations$householdSetup$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Household setup'
	String get title => 'Household setup';
}

// Path: issueReport
class Translations$issueReport$en {
	Translations$issueReport$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Report a problem'
	String get title => 'Report a problem';

	/// en: 'Scan the QR code to open a prefilled GitHub draft. Review it and submit only when you are ready.'
	String get instructions => 'Scan the QR code to open a prefilled GitHub draft. Review it and submit only when you are ready.';

	/// en: 'The draft includes app version, platform, and connection counts. It excludes server addresses, account and profile names, media titles, and file paths.'
	String get privacy => 'The draft includes app version, platform, and connection counts. It excludes server addresses, account and profile names, media titles, and file paths.';

	/// en: 'Logs are optional. Review them before uploading. Their ID is added to the draft, which may be public.'
	String get logPrivacy => 'Logs are optional. Review them before uploading. Their ID is added to the draft, which may be public.';

	/// en: 'Open GitHub draft'
	String get openDraft => 'Open GitHub draft';
}

// Path: podcasts
class Translations$podcasts$en {
	Translations$podcasts$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Podcasts'
	String get title => 'Podcasts';

	/// en: 'Discover podcasts'
	String get discover => 'Discover podcasts';

	/// en: 'Subscriptions'
	String get shows => 'Subscriptions';

	/// en: 'Latest episodes'
	String get episodes => 'Latest episodes';

	/// en: 'Search shows or paste an Apple Podcasts or Podcast Index link'
	String get searchHint => 'Search shows or paste an Apple Podcasts or Podcast Index link';

	/// en: 'Choose a directory to search. Add private RSS links with Add feed.'
	String get searchHelp => 'Choose a directory to search. Add private RSS links with Add feed.';

	/// en: 'Add feed'
	String get addFeed => 'Add feed';

	/// en: 'Paste a publisher RSS/Atom URL, including a private Patreon or other member feed. Use source setup for HTTP or password-protected feeds.'
	String get addFeedHelp => 'Paste a publisher RSS/Atom URL, including a private Patreon or other member feed. Use source setup for HTTP or password-protected feeds.';

	/// en: 'Subscribe'
	String get subscribe => 'Subscribe';

	/// en: 'Subscribed'
	String get subscribed => 'Subscribed';

	/// en: 'This feed is already subscribed.'
	String get alreadySubscribed => 'This feed is already subscribed.';

	/// en: 'Add a feed, import OPML, or find a show to start listening.'
	String get empty => 'Add a feed, import OPML, or find a show to start listening.';

	/// en: 'No matching podcasts.'
	String get noResults => 'No matching podcasts.';

	/// en: 'Newest first'
	String get newest => 'Newest first';

	/// en: 'Oldest first'
	String get oldest => 'Oldest first';

	/// en: 'Explicit'
	String get explicit => 'Explicit';

	/// en: 'Trending'
	String get trending => 'Trending';

	/// en: 'Podcast Index settings'
	String get indexSetup => 'Podcast Index settings';

	/// en: 'Use your own Podcast Index API key and secret. They are encrypted for this profile. Apple Podcasts discovery works without them.'
	String get indexHelp => 'Use your own Podcast Index API key and secret. They are encrypted for this profile. Apple Podcasts discovery works without them.';

	/// en: 'API key'
	String get indexKey => 'API key';

	/// en: 'API secret'
	String get indexSecret => 'API secret';

	/// en: 'Country (two-letter code)'
	String get country => 'Country (two-letter code)';

	/// en: 'Open directory listing'
	String get directoryLink => 'Open directory listing';

	/// en: 'Podcast added.'
	String get feedAdded => 'Podcast added.';

	/// en: 'Some feeds could not refresh. Cached episodes remain available.'
	String get refreshPartial => 'Some feeds could not refresh. Cached episodes remain available.';

	/// en: 'Import subscriptions (OPML)'
	String get importOpml => 'Import subscriptions (OPML)';

	/// en: 'Export subscriptions (OPML)'
	String get exportOpml => 'Export subscriptions (OPML)';

	/// en: 'Subscriptions imported: ${imported}. Duplicates: ${duplicates}. Skipped: ${skipped}.'
	String importSummary({required Object imported, required Object duplicates, required Object skipped}) => 'Subscriptions imported: ${imported}. Duplicates: ${duplicates}. Skipped: ${skipped}.';

	/// en: 'The export contains feed URLs, including private membership links. Keep it private.'
	String get exportHelp => 'The export contains feed URLs, including private membership links. Keep it private.';

	/// en: 'Browse or scan your Audiobookshelf source to add its downloaded podcast episodes here.'
	String get serverHelp => 'Browse or scan your Audiobookshelf source to add its downloaded podcast episodes here.';

	/// en: 'Show more episodes'
	String get viewAll => 'Show more episodes';

	/// en: 'Open podcast'
	String get inLibrary => 'Open podcast';

	/// en: 'Wait a few seconds before searching again.'
	String get rateLimited => 'Wait a few seconds before searching again.';

	/// en: 'gpodder-compatible sync'
	String get syncConnect => 'gpodder-compatible sync';

	/// en: 'This server receives subscription and episode URLs, which may contain private membership tokens, and listening positions. Credentials and sync checkpoints are encrypted on this device. Subscription removal is synchronized; existing downloads and history are retained.'
	String get syncPrivacy => 'This server receives subscription and episode URLs, which may contain private membership tokens, and listening positions. Credentials and sync checkpoints are encrypted on this device. Subscription removal is synchronized; existing downloads and history are retained.';

	/// en: 'Share podcast URLs and listening progress with this server'
	String get syncConsent => 'Share podcast URLs and listening progress with this server';

	/// en: 'Sync subscriptions'
	String get syncSubscriptions => 'Sync subscriptions';

	/// en: 'Device ID'
	String get syncDevice => 'Device ID';

	/// en: 'Each installation needs its own device ID. Link the devices in your server's device synchronization settings to share subscription changes. Listening actions are account-wide. HTTPS feeds can be imported automatically; HTTP feeds wait for manual setup.'
	String get syncDevicesHelp => 'Each installation needs its own device ID. Link the devices in your server\'s device synchronization settings to share subscription changes. Listening actions are account-wide. HTTPS feeds can be imported automatically; HTTP feeds wait for manual setup.';

	/// en: 'Sync now'
	String get syncNow => 'Sync now';

	/// en: 'Some remote changes are waiting for local episodes, manual feed setup, or playback to finish.'
	String get syncPending => 'Some remote changes are waiting for local episodes, manual feed setup, or playback to finish.';

	/// en: 'Automatically download latest episodes'
	String get autoDownloadLatest => 'Automatically download latest episodes';

	/// en: 'Remove finished downloads after'
	String get removeFinishedAfter => 'Remove finished downloads after';
}

// Path: subtitleAiUi
class Translations$subtitleAiUi$en {
	Translations$subtitleAiUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Cut repair'
	String get cutRepair => 'Cut repair';

	/// en: 'Automatic sync'
	String get automaticSync => 'Automatic sync';

	/// en: 'cut repair'
	String get cutRepairLowercase => 'cut repair';

	/// en: 'sync'
	String get syncLowercase => 'sync';

	/// en: 'Subtitle-reference sync'
	String get subtitleReferenceSync => 'Subtitle-reference sync';

	/// en: 'Cues outside captured evidence kept their original timing. '
	String get capturedEvidenceTimingNote => 'Cues outside captured evidence kept their original timing. ';

	/// en: ' Uploaded to the server library.'
	String get uploadedToServerLibraryNote => ' Uploaded to the server library.';

	/// en: 'Glossary check found ${count} possible mismatch. Review these cues before attaching.'
	String glossaryMismatchOne({required Object count}) => 'Glossary check found ${count} possible mismatch. Review these cues before attaching.';

	/// en: 'Glossary check found ${count} possible mismatches. Review these cues before attaching.'
	String glossaryMismatchMany({required Object count}) => 'Glossary check found ${count} possible mismatches. Review these cues before attaching.';

	/// en: 'Generated ${cueCount} cues from ${durationMinutes} minutes of audio. ${speechStatus}. Requested/initialized backend: ${providerLabel}. Placement evidence: ${placementEvidence}. Original audio remains unchanged.${uploadedNote}'
	String generatedCueCountAndDuration({required Object cueCount, required Object durationMinutes, required Object speechStatus, required Object providerLabel, required Object placementEvidence, required Object uploadedNote}) => 'Generated ${cueCount} cues from ${durationMinutes} minutes of audio. ${speechStatus}. Requested/initialized backend: ${providerLabel}. Placement evidence: ${placementEvidence}. Original audio remains unchanged.${uploadedNote}';

	/// en: 'Source transcript is reusable in this session; an active profile is needed for persistent caching.'
	String get sourceTranscriptReusableInSessionProfileNeededForPersistentCache => 'Source transcript is reusable in this session; an active profile is needed for persistent caching.';

	/// en: 'Translate speech from WAV'
	String get translateSpeechFromWav => 'Translate speech from WAV';

	/// en: 'Transcribes a WAV once and reuses its source transcript for other target languages.'
	String get transcribesWavOnceAndReusesSourceTranscript => 'Transcribes a WAV once and reuses its source transcript for other target languages.';

	/// en: 'Transcribing audio and aligning subtitle text…'
	String get transcribingAudioAndAligningSubtitleText => 'Transcribing audio and aligning subtitle text…';

	/// en: '${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected; rate ${rate}×, base offset ${baseOffset} ms. Original: ${source}.${uploadedNote}'
	String synchronizationOperationApplied({required Object operation, required Object matchedCueCount, required Object totalCueCount, required Object confidence, required Object rmsResidualMs, required Object maxResidualMs, required Object discontinuityCount, required Object rate, required Object baseOffset, required Object source, required Object uploadedNote}) => '${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected; rate ${rate}×, base offset ${baseOffset} ms. Original: ${source}.${uploadedNote}';

	/// en: 'Subtitle languages for matching'
	String get subtitleLanguagesForMatching => 'Subtitle languages for matching';

	/// en: 'Subtitle to synchronize'
	String get subtitleToSynchronize => 'Subtitle to synchronize';

	/// en: 'Reference subtitle'
	String get referenceSubtitle => 'Reference subtitle';

	/// en: 'Preview subtitle encoding'
	String get subtitleEncodingPreviewTitle => 'Preview subtitle encoding';

	/// en: 'Choose the source encoding and review the cues. Legacy encodings are never guessed, and the original file stays unchanged.'
	String get subtitleEncodingPreviewDescription => 'Choose the source encoding and review the cues. Legacy encodings are never guessed, and the original file stays unchanged.';

	/// en: 'Source encoding'
	String get subtitleEncodingSourceLabel => 'Source encoding';

	/// en: '${count} cues decoded'
	String subtitleEncodingPreviewCueCount({required Object count}) => '${count} cues decoded';

	/// en: 'No readable subtitle cues were found with this encoding.'
	String get subtitleEncodingNoCues => 'No readable subtitle cues were found with this encoding.';

	/// en: 'This file could not be decoded with the selected encoding.'
	String get subtitleEncodingDecodeFailed => 'This file could not be decoded with the selected encoding.';

	/// en: 'Use this preview'
	String get subtitleEncodingUsePreview => 'Use this preview';

	/// en: 'Choose different languages to use translated text for matching.'
	String get chooseDifferentLanguagesToUseTransla_db4d6e3a => 'Choose different languages to use translated text for matching.';

	/// en: 'Choose the subtitle that needs synchronization…'
	String get chooseTheSubtitleThatNeedsSynchronization => 'Choose the subtitle that needs synchronization…';

	/// en: 'Choose a synchronized subtitle in another language…'
	String get chooseASynchronizedSubtitleInAnotherLanguage => 'Choose a synchronized subtitle in another language…';

	/// en: 'Translating target cues locally for text matching…'
	String get translatingTargetCuesLocallyForTextMatching => 'Translating target cues locally for text matching…';

	/// en: 'Translating cues for alignment (${completed}/${total})…'
	String translatingCuesForAlignment({required Object completed, required Object total}) => 'Translating cues for alignment (${completed}/${total})…';

	/// en: 'Aligning translated target text against the reference…'
	String get aligningTranslatedTargetTextAgainstTheReference => 'Aligning translated target text against the reference…';

	/// en: 'Cross-language ${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). The original target text was preserved. Translated from ${sourceLanguage} to ${referenceLanguage}${warningNote}.${uploadedNote}'
	String crossLanguageOperationApplied({required Object operation, required Object matchedCueCount, required Object totalCueCount, required Object confidence, required Object rmsResidualMs, required Object maxResidualMs, required Object sourceLanguage, required Object referenceLanguage, required Object warningNote, required Object uploadedNote}) => 'Cross-language ${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). The original target text was preserved. Translated from ${sourceLanguage} to ${referenceLanguage}${warningNote}.${uploadedNote}';

	/// en: 'Choose an already synchronized subtitle in the same language…'
	String get chooseAnAlreadySynchronizedSubtitleI_83e183b5 => 'Choose an already synchronized subtitle in the same language…';

	/// en: 'Matching both subtitles and aligning timing…'
	String get matchingBothSubtitlesAndAligningTiming => 'Matching both subtitles and aligning timing…';

	/// en: '${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected. Reference: ${referenceSource}. Original: ${originalSource}.${uploadedNote}'
	String referenceOperationApplied({required Object operation, required Object matchedCueCount, required Object totalCueCount, required Object confidence, required Object rmsResidualMs, required Object maxResidualMs, required Object discontinuityCount, required Object referenceSource, required Object originalSource, required Object uploadedNote}) => '${operation} applied to ${matchedCueCount} of ${totalCueCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected. Reference: ${referenceSource}. Original: ${originalSource}.${uploadedNote}';

	/// en: 'Matching the captured speech against subtitle text…'
	String get matchingTheCapturedSpeechAgainstSubtitleText => 'Matching the captured speech against subtitle text…';

	/// en: 'Captured-playback ${operation} applied to ${matchedCount} of ${totalCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected. ${evidenceNote}Original: ${source}.${uploadedNote}'
	String capturedPlaybackOperationApplied({required Object operation, required Object matchedCount, required Object totalCount, required Object confidence, required Object rmsResidualMs, required Object maxResidualMs, required Object discontinuityCount, required Object evidenceNote, required Object source, required Object uploadedNote}) => 'Captured-playback ${operation} applied to ${matchedCount} of ${totalCount} cues (${confidence}% match confidence; global-fit residual RMS/max ${rmsResidualMs}/${maxResidualMs} ms). ${discontinuityCount} timing discontinuities detected. ${evidenceNote}Original: ${source}.${uploadedNote}';

	/// en: 'Revision history needs an active profile and media item.'
	String get revisionHistoryNeedsAnActiveProfileAndMediaItem => 'Revision history needs an active profile and media item.';

	/// en: 'Saved revision ${revisionId} to this device for this profile and media item.'
	String savedRevisionToThisDeviceForThisProf_12a75bb7({required Object revisionId}) => 'Saved revision ${revisionId} to this device for this profile and media item.';

	/// en: 'Could not save this revision locally: ${error}'
	String couldNotSaveThisRevisionLocally({required Object error}) => 'Could not save this revision locally: ${error}';

	/// en: 'Persistent undo checkpoints need a stable profile and media identity; session undo is still available.'
	String get persistentUndoCheckpointsNeedAStable_cca05e18 => 'Persistent undo checkpoints need a stable profile and media identity; session undo is still available.';

	/// en: 'Saved an undo checkpoint to this device for this item.'
	String get savedAnUndoCheckpointToThisDeviceForThisItem => 'Saved an undo checkpoint to this device for this item.';

	/// en: 'Could not save an undo checkpoint; the accepted revision remains available: ${error}'
	String couldNotSaveAnUndoCheckpointTheAccep_6f1c79d5({required Object error}) => 'Could not save an undo checkpoint; the accepted revision remains available: ${error}';

	/// en: 'Attached reviewed revision from ${revisionDate}.'
	String attachedReviewedRevisionFrom({required Object revisionDate}) => 'Attached reviewed revision from ${revisionDate}.';

	/// en: 'Export reviewed subtitle revision'
	String get exportReviewedSubtitleRevision => 'Export reviewed subtitle revision';

	/// en: 'Reviewed subtitle revision exported as SRT.'
	String get reviewedSubtitleRevisionExportedAsSRT => 'Reviewed subtitle revision exported as SRT.';

	/// en: 'Revision history needs a stable profile and media item.'
	String get revisionHistoryNeedsAStableProfileAndMediaItem => 'Revision history needs a stable profile and media item.';

	/// en: 'Subtitle revision history'
	String get subtitleRevisionHistory => 'Subtitle revision history';

	/// en: 'No reviewed revisions have been saved for this item yet.'
	String get noReviewedRevisionsHaveBeenSavedForThisItemYet => 'No reviewed revisions have been saved for this item yet.';

	/// en: '${revisionDate} · ${revisionCueCount} cues${language}'
	String cues({required Object revisionDate, required Object revisionCueCount, required Object language}) => '${revisionDate} · ${revisionCueCount} cues${language}';

	/// en: '${revisionWordtimingCount} token-derived timing spans retained'
	String tokenDerivedTimingSpansRetained({required Object revisionWordtimingCount}) => '${revisionWordtimingCount} token-derived timing spans retained';

	/// en: 'Export'
	String get export => 'Export';

	/// en: 'Could not open subtitle revision history: ${error}'
	String couldNotOpenSubtitleRevisionHistory({required Object error}) => 'Could not open subtitle revision history: ${error}';

	/// en: 'Could not save the speech language preference for this profile.'
	String get couldNotSaveTheSpeechLanguagePrefere_41ee943c => 'Could not save the speech language preference for this profile.';

	/// en: 'Selected language models are ready for offline translation.'
	String get selectedLanguageModelsAreReadyForOff_eda629c6 => 'Selected language models are ready for offline translation.';

	/// en: 'Translating cue ${completed} of ${total} on this device…'
	String translatingCueOfOnThisDevice({required Object completed, required Object total}) => 'Translating cue ${completed} of ${total} on this device…';

	/// en: 'Translated ${cueCount} cues from ${sourceLanguage} to ${targetLanguage}. Timing and original subtitle file were preserved. ${backendLabel}.${uploadedNote}'
	String translatedCuesFrom({required Object cueCount, required Object sourceLanguage, required Object targetLanguage, required Object backendLabel, required Object uploadedNote}) => 'Translated ${cueCount} cues from ${sourceLanguage} to ${targetLanguage}. Timing and original subtitle file were preserved. ${backendLabel}.${uploadedNote}';

	/// en: 'Edit subtitle cue'
	String get editSubtitleCue => 'Edit subtitle cue';

	/// en: 'Cue text'
	String get cueText => 'Cue text';

	/// en: 'Start (ms)'
	String get startMs => 'Start (ms)';

	/// en: 'End (ms)'
	String get endMs => 'End (ms)';

	/// en: 'Use non-empty text up to 4000 characters and valid millisecond times.'
	String get useNonEmptyTextUpTo4000CharactersAnd_98f9f3ab => 'Use non-empty text up to 4000 characters and valid millisecond times.';

	/// en: 'Save cue'
	String get saveCue => 'Save cue';

	/// en: 'Edit all ${cuesCueCount} cues'
	String editAllCues({required Object cuesCueCount}) => 'Edit all ${cuesCueCount} cues';

	/// en: 'Review or edit any output cue. Changes stay in this result until you attach it.'
	String get reviewOrEditAnyOutputCueChangesStayI_26d3610b => 'Review or edit any output cue. Changes stay in this result until you attach it.';

	/// en: 'Find in source or output cues'
	String get findInSourceOrOutputCues => 'Find in source or output cues';

	/// en: 'Showing ${visibleIndexesVisibleindexCount} of ${cuesCueCount} cues.'
	String showingOfCues({required Object visibleIndexesVisibleindexCount, required Object cuesCueCount}) => 'Showing ${visibleIndexesVisibleindexCount} of ${cuesCueCount} cues.';

	/// en: 'No cues match this search.'
	String get noCuesMatchThisSearch => 'No cues match this search.';

	/// en: 'Cue ${cueIndex} · ${startTime} – ${endTime}'
	String cue({required Object cueIndex, required Object startTime, required Object endTime}) => 'Cue ${cueIndex} · ${startTime} – ${endTime}';

	/// en: 'Original'
	String get original => 'Original';

	/// en: 'Output'
	String get output => 'Output';

	/// en: 'Edit cue'
	String get editCue => 'Edit cue';

	/// en: 'Undo (${undoHistoryUndohistoryCount})'
	String undo({required Object undoHistoryUndohistoryCount}) => 'Undo (${undoHistoryUndohistoryCount})';

	/// en: 'Review ${operationLabel}'
	String review({required Object operationLabel}) => 'Review ${operationLabel}';

	/// en: '${cuesCueCount} cues are ready. Review this sample before attaching the generated SRT.'
	String cuesAreReadyReviewThisSampleBeforeAt_2851cf04({required Object cuesCueCount}) => '${cuesCueCount} cues are ready. Review this sample before attaching the generated SRT.';

	/// en: 'And ${count} more.'
	String andMore({required Object count}) => 'And ${count} more.';

	/// en: 'Save SRT or JSON exports the reviewed result without changing the active track or source subtitle.'
	String get saveSRTOrJSONExportsTheReviewedResul_b960b84b => 'Save SRT or JSON exports the reviewed result without changing the active track or source subtitle.';

	/// en: 'Edit all cues'
	String get editAllCues_8771718b => 'Edit all cues';

	/// en: 'The currently selected captions are burned into this video image. Attaching generated subtitles adds a separate track and cannot erase those pixels.'
	String get theCurrentlySelectedCaptionsAreBurne_9904ad02 => 'The currently selected captions are burned into this video image. Attaching generated subtitles adds a separate track and cannot erase those pixels.';

	/// en: 'Upload + attach stores this SRT on the active library item when the server allows it.'
	String get uploadAttachStoresThisSRTOnTheActive_3e49fa27 => 'Upload + attach stores this SRT on the active library item when the server allows it.';

	/// en: 'Edit sample cue'
	String get editSampleCue => 'Edit sample cue';

	/// en: 'Save SRT'
	String get saveSRT => 'Save SRT';

	/// en: 'Save JSON'
	String get saveJSON => 'Save JSON';

	/// en: 'Discard'
	String get discard => 'Discard';

	/// en: 'Upload + attach'
	String get uploadAttach => 'Upload + attach';

	/// en: 'Attach to player'
	String get attachToPlayer => 'Attach to player';

	/// en: 'Subtitle result discarded; the current track and source file are unchanged.'
	String get subtitleResultDiscardedTheCurrentTra_a846b389 => 'Subtitle result discarded; the current track and source file are unchanged.';

	/// en: 'Save reviewed subtitle'
	String get saveReviewedSubtitle => 'Save reviewed subtitle';

	/// en: 'SRT export was cancelled; the active track and source subtitle are unchanged.'
	String get sRTExportWasCancelledTheActiveTrackA_62f0bcfe => 'SRT export was cancelled; the active track and source subtitle are unchanged.';

	/// en: 'Reviewed subtitle exported as SRT.'
	String get reviewedSubtitleExportedAsSRT => 'Reviewed subtitle exported as SRT.';

	/// en: 'Save reviewed subtitle cue JSON'
	String get saveReviewedSubtitleCueJSON => 'Save reviewed subtitle cue JSON';

	/// en: 'JSON export was cancelled; the active track and source subtitle are unchanged.'
	String get jSONExportWasCancelledTheActiveTrack_9ae1948d => 'JSON export was cancelled; the active track and source subtitle are unchanged.';

	/// en: 'Reviewed subtitle exported as versioned cue JSON.'
	String get reviewedSubtitleExportedAsVersionedCueJSON => 'Reviewed subtitle exported as versioned cue JSON.';

	/// en: 'Subtitle operation failed: ${error}'
	String subtitleOperationFailed({required Object error}) => 'Subtitle operation failed: ${error}';

	/// en: 'Speech language'
	String get speechLanguage => 'Speech language';

	/// en: 'Auto-detect'
	String get autoDetect => 'Auto-detect';

	/// en: 'The selected accelerator uses an English-only model. Choose Whisper CPU or desktop GPU to override language.'
	String get theSelectedAcceleratorUsesAnEnglishO_8735cf91 => 'The selected accelerator uses an English-only model. Choose Whisper CPU or desktop GPU to override language.';

	/// en: 'WAV transcription and audio sync use a 16-bit PCM WAV from the same title and audio track; subtitle sync can also use an already synchronized same-language reference. Live captions are available only when the active player build exposes its bounded decoded-PCM tap.'
	String get wAVTranscriptionAndAudioSyncUseA16Bi_31205915 => 'WAV transcription and audio sync use a 16-bit PCM WAV from the same title and audio track; subtitle sync can also use an already synchronized same-language reference. Live captions are available only when the active player build exposes its bounded decoded-PCM tap.';

	/// en: 'Inference backend'
	String get inferenceBackend => 'Inference backend';

	/// en: 'CPU is the baseline. Core ML/QNN/RKNN are provider requests for the installed native runtime; unsupported requests retry on CPU. The result reports provider initialization/fallback and marks per-operation placement as unverified.'
	String get cpuBaselineProviderNotice => 'CPU is the baseline. Core ML/QNN/RKNN are provider requests for the installed native runtime; unsupported requests retry on CPU. The result reports provider initialization/fallback and marks per-operation placement as unverified.';

	/// en: 'Desktop GPU uses CUDA or Vulkan only when compiled into the native Whisper runtime. Successful inference does not prove every operation ran on the GPU; placement is unverified and failures restart on CPU.'
	String get desktopGpuProviderNotice => 'Desktop GPU uses CUDA or Vulkan only when compiled into the native Whisper runtime. Successful inference does not prove every operation ran on the GPU; placement is unverified and failures restart on CPU.';

	/// en: 'Subtitle text stays local. Argos does not report per-cue hardware placement; GPU requests are best-effort.'
	String get argosPlacementNotice => 'Subtitle text stays local. Argos does not report per-cue hardware placement; GPU requests are best-effort.';

	/// en: 'Translation runs locally through ML Kit. Its CPU/GPU choice is not exposed by the provider.'
	String get mlKitPlacementNotice => 'Translation runs locally through ML Kit. Its CPU/GPU choice is not exposed by the provider.';

	/// en: 'Start live captions'
	String get liveCaptureStart => 'Start live captions';

	/// en: 'Stop live captions'
	String get liveCaptureStop => 'Stop live captions';

	/// en: 'Loading the local Whisper model'
	String get liveCaptureLoadingModel => 'Loading the local Whisper model';

	/// en: 'This player session; downloads the local Whisper model on first use'
	String get liveCaptureSessionModel => 'This player session; downloads the local Whisper model on first use';

	/// en: 'Stop capture and retain the transcript for sync'
	String get liveCaptureStopRetention => 'Stop capture and retain the transcript for sync';

	/// en: 'Restore, export, or delete reviewed versions stored on this device'
	String get restoreExportOrDeleteReviewedVersion_e84dffb9 => 'Restore, export, or delete reviewed versions stored on this device';

	/// en: 'Live captions from playback'
	String get liveCaptionsFromPlayback => 'Live captions from playback';

	/// en: 'The active player copies bounded decoded PCM with media timestamps. Whisper runs locally on CPU, and the model downloads on first use. Audio is not saved; captions arrive with a short delay and may be unavailable on unsupported audio routes.'
	String get theActivePlayerCopiesBoundedDecodedP_1bef0371 => 'The active player copies bounded decoded PCM with media timestamps. Whisper runs locally on CPU, and the model downloads on first use. Audio is not saved; captions arrive with a short delay and may be unavailable on unsupported audio routes.';

	/// en: 'Browse captured transcript'
	String get browseCapturedTranscript => 'Browse captured transcript';

	/// en: 'Search cues, seek to their start, or hide future dialogue'
	String get searchCuesSeekToTheirStartOrHideFutureDialogue => 'Search cues, seek to their start, or hide future dialogue';

	/// en: 'Sync from captured playback'
	String get syncFromCapturedPlayback => 'Sync from captured playback';

	/// en: 'Aligns the watched portion against an existing subtitle'
	String get alignsTheWatchedPortionAgainstAnExistingSubtitle => 'Aligns the watched portion against an existing subtitle';

	/// en: 'Repair cuts from captured playback'
	String get repairCutsFromCapturedPlayback => 'Repair cuts from captured playback';

	/// en: 'Preserves cue timing outside speech-matched evidence'
	String get preservesCueTimingOutsideSpeechMatchedEvidence => 'Preserves cue timing outside speech-matched evidence';

	/// en: 'Translate detected speech to English'
	String get translateDetectedSpeechToEnglish => 'Translate detected speech to English';

	/// en: 'Used only for generation; sync always transcribes the source language. Whisper translates audio instead of transcribing it.'
	String get usedOnlyForGenerationSyncAlwaysTrans_5a1e6651 => 'Used only for generation; sync always transcribes the source language. Whisper translates audio instead of transcribing it.';

	/// en: 'Automatically sync an existing subtitle'
	String get automaticallySyncAnExistingSubtitle => 'Automatically sync an existing subtitle';

	/// en: 'Aligns SRT, VTT, ASS, or SSA text against local speech recognition'
	String get alignsSRTVTTASSOrSSATextAgainstLocal_6c0ca7b3 => 'Aligns SRT, VTT, ASS, or SSA text against local speech recognition';

	/// en: 'Repair cuts and sync'
	String get repairCutsAndSync => 'Repair cuts and sync';

	/// en: 'Uses piecewise timing where subtitle/audio text anchors suggest a cut offset change'
	String get usesPiecewiseTimingWhereSubtitleAudi_a09bdd2c => 'Uses piecewise timing where subtitle/audio text anchors suggest a cut offset change';

	/// en: 'Sync to another subtitle'
	String get syncToAnotherSubtitle => 'Sync to another subtitle';

	/// en: 'Use a same-language SRT, VTT, ASS, or SSA subtitle as the timing reference'
	String get useASameLanguageSRTVTTASSOrSSASubtit_4f603312 => 'Use a same-language SRT, VTT, ASS, or SSA subtitle as the timing reference';

	/// en: 'Sync across subtitle languages'
	String get syncAcrossSubtitleLanguages => 'Sync across subtitle languages';

	/// en: 'Translate target text locally for matching; keep its original text'
	String get translateTargetTextLocallyForMatchin_8e05d8e7 => 'Translate target text locally for matching; keep its original text';

	/// en: 'Repair cuts across subtitle languages'
	String get repairCutsAcrossSubtitleLanguages => 'Repair cuts across subtitle languages';

	/// en: 'Uses translated text for anchors and keeps the original target text'
	String get usesTranslatedTextForAnchorsAndKeeps_3fd7071f => 'Uses translated text for anchors and keeps the original target text';

	/// en: 'Repair cuts using another subtitle'
	String get repairCutsUsingAnotherSubtitle => 'Repair cuts using another subtitle';

	/// en: 'Apply piecewise offsets where dialogue anchors show a timing discontinuity'
	String get applyPiecewiseOffsetsWhereDialogueAn_cfd3013c => 'Apply piecewise offsets where dialogue anchors show a timing discontinuity';

	/// en: 'Local subtitle translation'
	String get localSubtitleTranslation => 'Local subtitle translation';

	/// en: 'Use a series-specific glossary'
	String get useASeriesSpecificGlossary => 'Use a series-specific glossary';

	/// en: 'Starts with the profile glossary; saved edits apply only to this series.'
	String get startsWithTheProfileGlossarySavedEdi_5ab98347 => 'Starts with the profile glossary; saved edits apply only to this series.';

	/// en: 'Bilingual subtitle output'
	String get bilingualSubtitleOutput => 'Bilingual subtitle output';

	/// en: 'Show the original line followed by its translation in each cue'
	String get showTheOriginalLineFollowedByItsTran_912a8201 => 'Show the original line followed by its translation in each cue';

	/// en: 'Translation glossary (JSON)'
	String get translationGlossaryJSON => 'Translation glossary (JSON)';

	/// en: '{"TARDIS":"TARDIS","The Doctor":"El Doctor"}'
	String get tARDISTARDISTheDoctorElDoctor => '{"TARDIS":"TARDIS","The Doctor":"El Doctor"}';

	/// en: 'Save glossary'
	String get saveGlossary => 'Save glossary';

	/// en: 'Allow language-model downloads over mobile data'
	String get allowLanguageModelDownloadsOverMobileData => 'Allow language-model downloads over mobile data';

	/// en: 'Prepare offline language models'
	String get prepareOfflineLanguageModels => 'Prepare offline language models';

	/// en: 'Request Argos CUDA'
	String get requestArgosCUDA => 'Request Argos CUDA';

	/// en: 'Requires a CUDA-enabled Argos/CTranslate2 install and an NVIDIA driver. If the request fails, translation retries on CPU; actual per-operation placement is not reported.'
	String get requiresACUDAEnabledArgosCTranslate2_25eb4fab => 'Requires a CUDA-enabled Argos/CTranslate2 install and an NVIDIA driver. If the request fails, translation retries on CPU; actual per-operation placement is not reported.';

	/// en: 'Translate an existing subtitle'
	String get translateAnExistingSubtitle => 'Translate an existing subtitle';

	/// en: 'Timing and source file remain unchanged'
	String get timingAndSourceFileRemainUnchanged => 'Timing and source file remain unchanged';

	/// en: 'Could not seek to this transcript cue.'
	String get couldNotSeekToThisTranscriptCue => 'Could not seek to this transcript cue.';

	/// en: 'Captured transcript'
	String get capturedTranscript => 'Captured transcript';

	/// en: 'Only watched portions are included. Selecting a cue seeks to its start.'
	String get onlyWatchedPortionsAreIncludedSelect_bb56a271 => 'Only watched portions are included. Selecting a cue seeks to its start.';

	/// en: 'Search transcript'
	String get searchTranscript => 'Search transcript';

	/// en: 'Clear search'
	String get clearSearch => 'Clear search';

	/// en: 'Hide future dialogue'
	String get hideFutureDialogue => 'Hide future dialogue';

	/// en: 'Show cues from the current playhead and earlier'
	String get showCuesFromTheCurrentPlayheadAndEarlier => 'Show cues from the current playhead and earlier';

	/// en: 'Clear secondary subtitle'
	String get clearSecondarySubtitle => 'Clear secondary subtitle';

	/// en: 'Subtitle replay lead-in'
	String get subtitleReplayLeadIn => 'Subtitle replay lead-in';

	/// en: '${milliseconds} ms before the cue'
	String subtitleReplayLeadInOffset({required Object milliseconds}) => '${milliseconds} ms before the cue';

	/// en: 'Replay current subtitle'
	String get replayCurrentSubtitle => 'Replay current subtitle';

	/// en: 'Replay current secondary subtitle'
	String get replayCurrentSecondarySubtitle => 'Replay current secondary subtitle';

	/// en: 'Import shared subtitle (${count})'
	String importSharedSubtitle({required Object count}) => 'Import shared subtitle (${count})';

	/// en: 'Generate, sync, or translate subtitles'
	String get generateSyncOrTranslateSubtitles => 'Generate, sync, or translate subtitles';

	/// en: 'Generate, sync, and translate WAV-based subtitle tracks'
	String get generateSyncAndTranslateWAVBasedSubtitleTracks => 'Generate, sync, and translate WAV-based subtitle tracks';

	/// en: 'AI subtitle attachment unavailable'
	String get aISubtitleAttachmentUnavailable => 'AI subtitle attachment unavailable';

	/// en: 'The active player cannot receive local SRT files. Switch to a player with SRT support to use this workflow.'
	String get theActivePlayerCannotReceiveLocalSRT_8b50bc65 => 'The active player cannot receive local SRT files. Switch to a player with SRT support to use this workflow.';

	/// en: 'Attach subtitle to server library'
	String get attachSubtitleToServerLibrary => 'Attach subtitle to server library';

	/// en: 'Language code'
	String get languageCode => 'Language code';

	/// en: 'ISO 639-1, for example en or ja'
	String get iSO6391ForExampleEnOrJa => 'ISO 639-1, for example en or ja';

	/// en: 'SDH / closed captions'
	String get sDHClosedCaptions => 'SDH / closed captions';

	/// en: 'Enter a valid ISO 639-1 language code.'
	String get enterAValidISO6391LanguageCode => 'Enter a valid ISO 639-1 language code.';

	/// en: 'Upload'
	String get upload => 'Upload';

	/// en: 'Continue'
	String get continueButton => 'Continue';

	/// en: 'Speech translated to English'
	String get speechTranslatedToEnglish => 'Speech translated to English';

	/// en: 'Detected language: ${language}'
	String detectedSpeechLanguage({required Object language}) => 'Detected language: ${language}';

	/// en: '; ${count} translation quality warnings'
	String translationQualityWarnings({required Object count}) => '; ${count} translation quality warnings';

	/// en: '${visibleCount} of ${totalCount} cues${seekingNote}'
	String cueCountSummary({required Object visibleCount, required Object totalCount, required Object seekingNote}) => '${visibleCount} of ${totalCount} cues${seekingNote}';

	/// en: ' · seeking unavailable'
	String get seekingUnavailableNote => ' · seeking unavailable';

	/// en: 'No saved playback captures are available for this item and profile.'
	String get noSavedPlaybackCaptures => 'No saved playback captures are available for this item and profile.';

	/// en: 'Saved playback captures'
	String get savedPlaybackCaptures => 'Saved playback captures';

	/// en: 'Recheck the audio track'
	String get recheckAudioTrack => 'Recheck the audio track';

	/// en: 'This capture contains only the saved transcript prefix. No audio was saved and capture cannot resume. Confirm that the current media edition and selected audio track match the original capture before restoring.'
	String get audioRevalidationDescription => 'This capture contains only the saved transcript prefix. No audio was saved and capture cannot resume. Confirm that the current media edition and selected audio track match the original capture before restoring.';

	/// en: 'I rechecked'
	String get confirmAudioRechecked => 'I rechecked';

	/// en: 'Could not save a recovery checkpoint. This partial transcript may be lost if the app closes.'
	String get checkpointSaveFailed => 'Could not save a recovery checkpoint. This partial transcript may be lost if the app closes.';

	/// en: 'Restore saved playback capture'
	String get restoreSavedPlaybackCapture => 'Restore saved playback capture';

	/// en: 'Browse this profile and item only; restoring opens a transcript for review.'
	String get restoreSavedPlaybackCaptureDescription => 'Browse this profile and item only; restoring opens a transcript for review.';

	/// en: 'Interrupted near ${position}; only the saved transcript prefix is available.'
	String interruptedCaptureSummary({required Object position}) => 'Interrupted near ${position}; only the saved transcript prefix is available.';

	/// en: 'Saved playback interval near ${position}; this transcript covers only captured audio.'
	String savedCaptureSummary({required Object position}) => 'Saved playback interval near ${position}; this transcript covers only captured audio.';

	/// en: '${count} uncaptured audio gaps recorded.'
	String captureGapSummary({required Object count}) => '${count} uncaptured audio gaps recorded.';

	/// en: 'Recovered after app restart.'
	String get captureRecoveredAfterRestart => 'Recovered after app restart.';

	/// en: 'Audio was not saved and playback capture cannot resume.'
	String get captureAudioNotSaved => 'Audio was not saved and playback capture cannot resume.';

	/// en: 'Save transcript recovery on this device'
	String get saveCaptureRecovery => 'Save transcript recovery on this device';

	/// en: 'Optional: keep recognized text for this profile and item across restarts. Audio is never saved. Up to 12 captures and 64 MiB are retained per profile; older captures are removed.'
	String get saveCaptureRecoveryDescription => 'Optional: keep recognized text for this profile and item across restarts. Audio is never saved. Up to 12 captures and 64 MiB are retained per profile; older captures are removed.';

	/// en: 'Interrupted partial'
	String get interruptedPartialPlaybackCapture => 'Interrupted partial';

	/// en: 'Captured playback'
	String get capturedPlaybackCapture => 'Captured playback';

	/// en: '${state} · ${cueCount} cues · ${timestamp}'
	String savedPlaybackCaptureListLine({required Object state, required Object cueCount, required Object timestamp}) => '${state} · ${cueCount} cues · ${timestamp}';

	/// en: 'Audio identity needs revalidation'
	String get audioIdentityNeedsRevalidation => 'Audio identity needs revalidation';

	/// en: 'Different selected audio track'
	String get differentSelectedAudioTrack => 'Different selected audio track';
}

// Path: externalAccessUi
class Translations$externalAccessUi$en {
	Translations$externalAccessUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Streaming availability powered by Watchmode'
	String get streamingAvailabilityPoweredByWatchmode => 'Streaming availability powered by Watchmode';

	/// en: 'Apple Music'
	String get appleMusic => 'Apple Music';
}

// Path: subtitleLanguageOrderUi
class Translations$subtitleLanguageOrderUi$en {
	Translations$subtitleLanguageOrderUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Use at most 12 language codes.'
	String get useAtMost12LanguageCodes => 'Use at most 12 language codes.';

	/// en: '“${value}” is not a supported language code.'
	String isNotASupportedLanguageCode({required Object value}) => '“${value}” is not a supported language code.';

	/// en: 'Could not save the subtitle language order.'
	String get couldNotSaveTheSubtitleLanguageOrder => 'Could not save the subtitle language order.';

	/// en: 'Language fallback order cleared.'
	String get languageFallbackOrderCleared => 'Language fallback order cleared.';

	/// en: 'Could not clear the subtitle language order.'
	String get couldNotClearTheSubtitleLanguageOrder => 'Could not clear the subtitle language order.';

	/// en: 'Preferred subtitle languages'
	String get preferredSubtitleLanguages => 'Preferred subtitle languages';

	/// en: 'Language codes'
	String get languageCodes => 'Language codes';

	/// en: 'Save order'
	String get saveOrder => 'Save order';

	/// en: 'Enter ISO 639-1 language codes in priority order, separated by commas. The server profile language is checked first. This order is used by automatic track selection, Always show subtitles, and preferred subtitle downloads when no matching server choice is available.'
	String get languageFallbackOrderDescription => 'Enter ISO 639-1 language codes in priority order, separated by commas. The server profile language is checked first. This order is used by automatic track selection, Always show subtitles, and preferred subtitle downloads when no matching server choice is available.';
}

// Path: sourcePlayerUi
class Translations$sourcePlayerUi$en {
	Translations$sourcePlayerUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Generate, sync, or translate subtitles'
	String get generateSyncOrTranslateSubtitles => 'Generate, sync, or translate subtitles';
}

// Path: subtitleSearchUi
class Translations$subtitleSearchUi$en {
	Translations$subtitleSearchUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Could not save the subtitle revision choice.'
	String get couldNotSaveTheSubtitleRevisionChoice => 'Could not save the subtitle revision choice.';

	/// en: 'Show ${hiddenRejectedRevisionCount} hidden revision(s)'
	String showHiddenRevisionS({required Object hiddenRejectedRevisionCount}) => 'Show ${hiddenRejectedRevisionCount} hidden revision(s)';
}

// Path: visualizerUi
class Translations$visualizerUi$en {
	Translations$visualizerUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Could not save visualization choices: ${error}'
	String couldNotSaveVisualizationChoices({required Object error}) => 'Could not save visualization choices: ${error}';

	/// en: 'Browse and download presets'
	String get browseAndDownloadPresets => 'Browse and download presets';

	/// en: 'Visualization options'
	String get visualizationOptions => 'Visualization options';

	/// en: 'Original scenes'
	String get originalScenes => 'Original scenes';

	/// en: 'Lock preset'
	String get lockPreset => 'Lock preset';

	/// en: 'Shuffle presets'
	String get shufflePresets => 'Shuffle presets';

	/// en: 'Change every ${seconds} seconds'
	String changeEverySeconds({required Object seconds}) => 'Change every ${seconds} seconds';

	/// en: 'Lower resolution'
	String get lowerResolution => 'Lower resolution';

	/// en: 'Reload preset'
	String get reloadPreset => 'Reload preset';

	/// en: 'Playback details'
	String get playbackDetails => 'Playback details';

	/// en: 'Visualization playback'
	String get visualizationPlayback => 'Visualization playback';

	/// en: 'Downloads and local preset storage are not available in the web build.'
	String get downloadsAndLocalPresetStorageAreNot_c2c47bc7 => 'Downloads and local preset storage are not available in the web build.';

	/// en: 'Could not save library favorites: ${error}'
	String couldNotSaveLibraryFavorites({required Object error}) => 'Could not save library favorites: ${error}';

	/// en: 'Could not update pack catalog: ${error}'
	String couldNotUpdatePackCatalog({required Object error}) => 'Could not update pack catalog: ${error}';

	/// en: 'Choose at most ${count} preset files at a time.'
	String presetImportLimit({required Object count}) => 'Choose at most ${count} preset files at a time.';

	/// en: 'The selected preset files exceed the 64 MB batch limit.'
	String get theSelectedPresetFilesExceedThe64MBBatchLimit => 'The selected preset files exceed the 64 MB batch limit.';

	/// en: 'Imported ${imported} of ${fileCount} preset files${skipped}.'
	String importedOfPresetFiles({required Object imported, required Object fileCount, required Object skipped}) => 'Imported ${imported} of ${fileCount} preset files${skipped}.';

	/// en: 'Community pack archives must be 32 MB or smaller.'
	String get communityPackArchivesMustBe32MBOrSmaller => 'Community pack archives must be 32 MB or smaller.';

	/// en: 'The selected community pack could not be read from device storage.'
	String get theSelectedCommunityPackCouldNotBeRe_c50ae021 => 'The selected community pack could not be read from device storage.';

	/// en: 'Imported ${packName} ${packVersion}.'
	String imported({required Object packName, required Object packVersion}) => 'Imported ${packName} ${packVersion}.';

	/// en: 'Import a preset folder with textures and notices'
	String get importAPresetFolderWithTexturesAndNotices => 'Import a preset folder with textures and notices';

	/// en: 'Imported ${packPresetCount} presets from ${packName}.'
	String importedPresetsFrom({required Object packPresetCount, required Object packName}) => 'Imported ${packPresetCount} presets from ${packName}.';

	/// en: 'Could not open the source page.'
	String get couldNotOpenTheSourcePage => 'Could not open the source page.';

	/// en: 'Visualizer library'
	String get visualizerLibrary => 'Visualizer library';

	/// en: 'Download cleared packs or import preset files you already have.'
	String get downloadClearedPacksOrImportPresetFi_d3e50944 => 'Download cleared packs or import preset files you already have.';

	/// en: 'Search packs, presets, authors, or licenses'
	String get searchPacksPresetsAuthorsOrLicenses => 'Search packs, presets, authors, or licenses';

	/// en: 'Browse installed presets'
	String get browseInstalledPresets => 'Browse installed presets';

	/// en: 'No matching packs or imported presets.'
	String get noMatchingPacksOrImportedPresets => 'No matching packs or imported presets.';

	/// en: 'Preset renderer'
	String get presetRenderer => 'Preset renderer';

	/// en: 'projectM'
	String get projectM => 'projectM';

	/// en: 'MilkRust native (experimental)'
	String get milkRustNativeExperimental => 'MilkRust native (experimental)';

	/// en: 'Check for pack updates'
	String get checkForPackUpdates => 'Check for pack updates';

	/// en: '${entryVersion} · ${entryLicense} · ${entryPresetCount} presets'
	String presets({required Object entryVersion, required Object entryLicense, required Object entryPresetCount}) => '${entryVersion} · ${entryLicense} · ${entryPresetCount} presets';

	/// en: 'Open qualification report'
	String get openQualificationReport => 'Open qualification report';

	/// en: 'Included with the app. Installation and restoration work offline.'
	String get includedWithTheAppInstallationAndRes_6db88a7c => 'Included with the app. Installation and restoration work offline.';

	/// en: 'Download unavailable. Installed presets can still be browsed and removed.'
	String get downloadUnavailableInstalledPresetsC_3739b83a => 'Download unavailable. Installed presets can still be browsed and removed.';

	/// en: 'Update available. Previous versions stay available in Installed presets.'
	String get updateAvailablePreviousVersionsStayA_7fb9cf83 => 'Update available. Previous versions stay available in Installed presets.';

	/// en: 'Content notice: ${entryContentNotice}'
	String contentNotice({required Object entryContentNotice}) => 'Content notice: ${entryContentNotice}';

	/// en: 'The archive hash and included license notice are checked before installation. Presets are stored offline; playback depends on the native renderer and preset format.'
	String get theArchiveHashAndIncludedLicenseNoti_c58a34a2 => 'The archive hash and included license notice are checked before installation. Presets are stored offline; playback depends on the native renderer and preset format.';

	/// en: 'Browse presets'
	String get browsePresets => 'Browse presets';

	/// en: 'Cancel installation'
	String get cancelInstallation => 'Cancel installation';

	/// en: 'Historical preset collections without an explicit redistribution license stay link-only. Open their source and import a local copy; this app does not rehost those files.'
	String get historicalPresetCollectionsWithoutAn_ebfd6d44 => 'Historical preset collections without an explicit redistribution license stay link-only. Open their source and import a local copy; this app does not rehost those files.';

	/// en: 'Open source'
	String get openSource => 'Open source';

	/// en: 'Import folder with textures and notices'
	String get importFolderWithTexturesAndNotices => 'Import folder with textures and notices';

	/// en: 'Cancel folder import'
	String get cancelFolderImport => 'Cancel folder import';

	/// en: 'Import .rmpack or ZIP (check files and notices)'
	String get importRmpackCheckFilesAndNotices => 'Import .rmpack or ZIP (check files and notices)';

	/// en: 'No local collections imported. Folder imports stay private and preserve original notices. Pack archives need license records, attribution and an integrity index.'
	String get noLocalCollectionsImportedFolderImpo_5b95ffdd => 'No local collections imported. Folder imports stay private and preserve original notices. Pack archives need license records, attribution and an integrity index.';

	/// en: 'Import .milk or .milk2 files'
	String get importMilkOrMilk2Files => 'Import .milk or .milk2 files';

	/// en: 'No local presets imported.'
	String get noLocalPresetsImported => 'No local presets imported.';

	/// en: 'The six original scenes remain available. Native preset playback is optional. Imported files can contain rapid flashes and intense motion; reduced motion pauses the native renderer.'
	String get theSixOriginalScenesRemainAvailableN_69e5ab50 => 'The six original scenes remain available. Native preset playback is optional. Imported files can contain rapid flashes and intense motion; reduced motion pauses the native renderer.';

	/// en: 'Save this preset list'
	String get saveThisPresetList => 'Save this preset list';

	/// en: 'Playlist name'
	String get playlistName => 'Playlist name';

	/// en: 'Export visualizer playlists'
	String get exportVisualizerPlaylists => 'Export visualizer playlists';

	/// en: 'Could not save favorites: ${error}'
	String couldNotSaveFavorites({required Object error}) => 'Could not save favorites: ${error}';

	/// en: 'Installed presets'
	String get installedPresets => 'Installed presets';

	/// en: '${visibleVisibleCount} of ${presetCount} · stored offline'
	String ofStoredOffline({required Object visibleVisibleCount, required Object presetCount}) => '${visibleVisibleCount} of ${presetCount} · stored offline';

	/// en: 'Title, author, pack or tag'
	String get titleAuthorPackOrTag => 'Title, author, pack or tag';

	/// en: 'Classic .milk'
	String get classicMilk => 'Classic .milk';

	/// en: 'All presets'
	String get allPresets => 'All presets';

	/// en: 'Save filtered list as playlist'
	String get saveFilteredListAsPlaylist => 'Save filtered list as playlist';

	/// en: 'Delete playlist'
	String get deletePlaylist => 'Delete playlist';

	/// en: 'Import playlists'
	String get importPlaylists => 'Import playlists';

	/// en: 'Export playlists (references only)'
	String get exportPlaylistsReferencesOnly => 'Export playlists (references only)';

	/// en: 'Some playlist presets are not installed in this view. Downloads are managed separately.'
	String get somePlaylistPresetsAreNotInstalledIn_00dcddda => 'Some playlist presets are not installed in this view. Downloads are managed separately.';

	/// en: 'No matching presets.'
	String get noMatchingPresets => 'No matching presets.';

	/// en: 'Reorder in playlist'
	String get reorderInPlaylist => 'Reorder in playlist';

	/// en: 'Preset details and notices'
	String get presetDetailsAndNotices => 'Preset details and notices';

	/// en: 'MilkRust supports a bounded shader profile, saved .milk2 patterns and sprite layers. Unsupported shaders or trailer extensions report an error. Renderer fidelity and transitions remain unqualified on devices.'
	String get milkRustShaderSupportNotice => 'MilkRust supports a bounded shader profile, saved .milk2 patterns and sprite layers. Unsupported shaders or trailer extensions report an error. Renderer fidelity and transitions remain unqualified on devices.';

	/// en: '${value1} MB download · ${value2} MB installed'
	String mbDownloadMBInstalled({required Object value1, required Object value2}) => '${value1} MB download · ${value2} MB installed';

	/// en: '${value1}% saved · ${value2}'
	String saved({required Object value1, required Object value2}) => '${value1}% saved · ${value2}';

	/// en: 'Discard saved download'
	String get discardSavedDownload => 'Discard saved download';

	/// en: 'Preset preview'
	String get presetPreview => 'Preset preview';

	/// en: 'Copy, export and compose preset'
	String get copyExportAndComposePreset => 'Copy, export and compose preset';

	/// en: 'Export preset, assets and notices'
	String get exportPresetAssetsAndNotices => 'Export preset, assets and notices';

	/// en: 'Add shape or wave to a new copy'
	String get addShapeOrWaveToANewCopy => 'Add shape or wave to a new copy';

	/// en: 'Export shape fragments'
	String get exportShapeFragments => 'Export shape fragments';

	/// en: 'Export wave fragments'
	String get exportWaveFragments => 'Export wave fragments';
}

// Path: romm
class Translations$romm$en {
	Translations$romm$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Choose a game file'
	String get chooseFile => appleStoreRestricted ? '' : ('Choose a game file');

	/// en: 'Choose an exact game copy'
	String get chooseCopy => appleStoreRestricted ? '' : ('Choose an exact game copy');

	/// en: 'Favorite'
	String get favorite => appleStoreRestricted ? '' : ('Favorite');

	/// en: 'Start from the beginning'
	String get startFresh => appleStoreRestricted ? '' : ('Start from the beginning');

	/// en: 'Automatic'
	String get automatic => appleStoreRestricted ? '' : ('Automatic');

	/// en: 'No games are accepting players.'
	String get noJoinable => appleStoreRestricted ? '' : ('No games are accepting players.');

	/// en: 'Download again'
	String get downloadAgain => appleStoreRestricted ? '' : ('Download again');

	/// en: 'Saved offline. This server did not provide a checksum; only the local file fingerprint is available.'
	String get offlineUnverified => appleStoreRestricted ? '' : ('Saved offline. This server did not provide a checksum; only the local file fingerprint is available.');

	/// en: 'Achievements'
	String get achievementCount => appleStoreRestricted ? '' : ('Achievements');

	/// en: 'A save is still being captured. Keep the game open and try again.'
	String get saveInProgress => appleStoreRestricted ? '' : ('A save is still being captured. Keep the game open and try again.');

	/// en: 'Use the player’s save and exit controls first. Then close this screen. Pending browser saves remain in this profile’s player storage.'
	String get browserSaveHelp => appleStoreRestricted ? '' : ('Use the player’s save and exit controls first. Then close this screen. Pending browser saves remain in this profile’s player storage.');

	/// en: 'I saved; close the player'
	String get savedClose => appleStoreRestricted ? '' : ('I saved; close the player');

	/// en: 'The streaming computer has an existing memory card. Keep it in your RomM account before playing, or explicitly erase that card.'
	String get cardImportRequired => appleStoreRestricted ? '' : ('The streaming computer has an existing memory card. Keep it in your RomM account before playing, or explicitly erase that card.');

	/// en: 'The existing memory card could not be read. Cancel to recover it in RomM, or explicitly erase it to continue.'
	String get cardUnreadable => appleStoreRestricted ? '' : ('The existing memory card could not be read. Cancel to recover it in RomM, or explicitly erase it to continue.');

	/// en: 'Keep existing card'
	String get adoptCard => appleStoreRestricted ? '' : ('Keep existing card');

	/// en: 'Erase existing card'
	String get discardContainerCard => appleStoreRestricted ? '' : ('Erase existing card');

	/// en: 'This state belongs to another core version. Use a compatible in-game save or start from the beginning.'
	String get coreVersionDifferent => appleStoreRestricted ? '' : ('This state belongs to another core version. Use a compatible in-game save or start from the beginning.');

	/// en: 'Resume saved progress'
	String get nativeCloudResume => appleStoreRestricted ? '' : ('Resume saved progress');

	/// en: 'The server is saving. Wait for it to finish before exiting.'
	String get streamSaving => appleStoreRestricted ? '' : ('The server is saving. Wait for it to finish before exiting.');

	/// en: 'There is no compatible local progress to restore.'
	String get noLocalSave => appleStoreRestricted ? '' : ('There is no compatible local progress to restore.');

	/// en: 'Completed 100%'
	String get completedAll => appleStoreRestricted ? '' : ('Completed 100%');

	/// en: 'Progress'
	String get status => appleStoreRestricted ? '' : ('Progress');

	/// en: 'In backlog'
	String get backlogged => appleStoreRestricted ? '' : ('In backlog');

	/// en: 'Now playing'
	String get nowPlaying => appleStoreRestricted ? '' : ('Now playing');

	/// en: 'Completed'
	String get completed => appleStoreRestricted ? '' : ('Completed');

	/// en: 'Playing'
	String get playing => appleStoreRestricted ? '' : ('Playing');

	/// en: 'Unplayed'
	String get unplayed => appleStoreRestricted ? '' : ('Unplayed');

	/// en: 'Saves synchronized'
	String get syncComplete => appleStoreRestricted ? '' : ('Saves synchronized');

	/// en: 'Shared server sessions support joining. Browser netplay requires RomM’s own session authentication and is not enabled by device-token pairing.'
	String get netplayHelp => appleStoreRestricted ? '' : ('Shared server sessions support joining. Browser netplay requires RomM’s own session authentication and is not enabled by device-token pairing.');

	/// en: 'RomM'
	String get title => appleStoreRestricted ? '' : ('RomM');

	/// en: 'Connect RomM'
	String get connect => appleStoreRestricted ? '' : ('Connect RomM');

	/// en: 'RomM libraries'
	String get connections => appleStoreRestricted ? '' : ('RomM libraries');

	/// en: 'Browse your RomM collection and play supported games here.'
	String get connectionHelp => appleStoreRestricted ? '' : ('Browse your RomM collection and play supported games here.');

	/// en: 'Server address'
	String get serverAddress => appleStoreRestricted ? '' : ('Server address');

	/// en: 'Library name'
	String get serverName => appleStoreRestricted ? '' : ('Library name');

	/// en: 'Client API token'
	String get token => appleStoreRestricted ? '' : ('Client API token');

	/// en: 'Pair this device'
	String get pair => appleStoreRestricted ? '' : ('Pair this device');

	/// en: 'Open the approval page on a signed-in device, review the requested access, and approve this code.'
	String get pairHelp => appleStoreRestricted ? '' : ('Open the approval page on a signed-in device, review the requested access, and approve this code.');

	/// en: 'Open approval page'
	String get openApproval => appleStoreRestricted ? '' : ('Open approval page');

	/// en: 'Use a client token'
	String get manualToken => appleStoreRestricted ? '' : ('Use a client token');

	/// en: 'Create a personal client token in RomM with library, save and device permissions.'
	String get manualTokenHelp => appleStoreRestricted ? '' : ('Create a personal client token in RomM with library, save and device permissions.');

	/// en: 'Waiting for approval…'
	String get pairing => appleStoreRestricted ? '' : ('Waiting for approval…');

	/// en: 'Cancel'
	String get cancel => appleStoreRestricted ? '' : ('Cancel');

	/// en: 'Save'
	String get save => appleStoreRestricted ? '' : ('Save');

	/// en: 'Close'
	String get close => appleStoreRestricted ? '' : ('Close');

	/// en: 'Disconnect'
	String get remove => appleStoreRestricted ? '' : ('Disconnect');

	/// en: 'Remove this connection from this profile? Your server library and saves will remain available in RomM.'
	String get removeHelp => appleStoreRestricted ? '' : ('Remove this connection from this profile? Your server library and saves will remain available in RomM.');

	/// en: 'Refresh'
	String get refresh => appleStoreRestricted ? '' : ('Refresh');

	/// en: 'Reconnect'
	String get reconnect => appleStoreRestricted ? '' : ('Reconnect');

	/// en: 'Signed in for this session. Sign in again after restarting this device.'
	String get sessionOnly => appleStoreRestricted ? '' : ('Signed in for this session. Sign in again after restarting this device.');

	/// en: 'All libraries'
	String get allLibraries => appleStoreRestricted ? '' : ('All libraries');

	/// en: 'All platforms'
	String get allPlatforms => appleStoreRestricted ? '' : ('All platforms');

	/// en: 'All collections'
	String get allCollections => appleStoreRestricted ? '' : ('All collections');

	/// en: 'Load more games'
	String get more => appleStoreRestricted ? '' : ('Load more games');

	/// en: 'No games found'
	String get noGames => appleStoreRestricted ? '' : ('No games found');

	/// en: 'Showing saved library information.'
	String get cached => appleStoreRestricted ? '' : ('Showing saved library information.');

	/// en: 'Other copies'
	String get variants => appleStoreRestricted ? '' : ('Other copies');

	/// en: 'Game files'
	String get files => appleStoreRestricted ? '' : ('Game files');

	/// en: 'Saves and states'
	String get saves => appleStoreRestricted ? '' : ('Saves and states');

	/// en: 'No saves yet'
	String get noSaves => appleStoreRestricted ? '' : ('No saves yet');

	/// en: 'Play'
	String get play => appleStoreRestricted ? '' : ('Play');

	/// en: 'Resume'
	String get resume => appleStoreRestricted ? '' : ('Resume');

	/// en: 'Play with'
	String get playWith => appleStoreRestricted ? '' : ('Play with');

	/// en: 'Keep offline'
	String get download => appleStoreRestricted ? '' : ('Keep offline');

	/// en: 'Available offline'
	String get offline => appleStoreRestricted ? '' : ('Available offline');

	/// en: 'Downloading…'
	String get downloadProgress => appleStoreRestricted ? '' : ('Downloading…');

	/// en: 'Cancel download'
	String get cancelDownload => appleStoreRestricted ? '' : ('Cancel download');

	/// en: 'Remove offline copy'
	String get removeOffline => appleStoreRestricted ? '' : ('Remove offline copy');

	/// en: 'Offline storage'
	String get storage => appleStoreRestricted ? '' : ('Offline storage');

	/// en: 'Storage limit (GiB)'
	String get storageLimit => appleStoreRestricted ? '' : ('Storage limit (GiB)');

	/// en: 'In-app browser player'
	String get browser => appleStoreRestricted ? '' : ('In-app browser player');

	/// en: 'Stream from server'
	String get stream => appleStoreRestricted ? '' : ('Stream from server');

	/// en: 'On this device'
	String get native => appleStoreRestricted ? '' : ('On this device');

	/// en: 'EmulatorJS'
	String get emulatorJs => appleStoreRestricted ? '' : ('EmulatorJS');

	/// en: 'Ruffle'
	String get ruffle => appleStoreRestricted ? '' : ('Ruffle');

	/// en: 'js-dos'
	String get jsDos => appleStoreRestricted ? '' : ('js-dos');

	/// en: 'PICO-8'
	String get pico8 => appleStoreRestricted ? '' : ('PICO-8');

	/// en: 'EasyRPG'
	String get easyRpg => appleStoreRestricted ? '' : ('EasyRPG');

	/// en: 'An embedded browser player is not available in this build.'
	String get browserUnavailable => appleStoreRestricted ? '' : ('An embedded browser player is not available in this build.');

	/// en: 'The native emulator core is not installed in this build.'
	String get nativeUnavailable => appleStoreRestricted ? '' : ('The native emulator core is not installed in this build.');

	/// en: 'Refresh this library to check available players.'
	String get refreshBeforePlay => appleStoreRestricted ? '' : ('Refresh this library to check available players.');

	/// en: 'This copy has no game files on the server.'
	String get missing => appleStoreRestricted ? '' : ('This copy has no game files on the server.');

	/// en: 'No compatible in-app player is available for this copy.'
	String get noRoute => appleStoreRestricted ? '' : ('No compatible in-app player is available for this copy.');

	/// en: 'Firmware'
	String get firmware => appleStoreRestricted ? '' : ('Firmware');

	/// en: 'Some systems need firmware. Manage it in RomM; the selected emulator reports any missing requirements at launch.'
	String get firmwareHelp => appleStoreRestricted ? '' : ('Some systems need firmware. Manage it in RomM; the selected emulator reports any missing requirements at launch.');

	/// en: 'RetroAchievements'
	String get achievements => appleStoreRestricted ? '' : ('RetroAchievements');

	/// en: 'Achievement information comes from RomM. The browser player does not earn new achievements.'
	String get achievementsHelp => appleStoreRestricted ? '' : ('Achievement information comes from RomM. The browser player does not earn new achievements.');

	/// en: 'Screenshots'
	String get screenshots => appleStoreRestricted ? '' : ('Screenshots');

	/// en: 'Manual'
	String get manual => appleStoreRestricted ? '' : ('Manual');

	/// en: 'Import save'
	String get importSave => appleStoreRestricted ? '' : ('Import save');

	/// en: 'Export'
	String get exportSave => appleStoreRestricted ? '' : ('Export');

	/// en: 'Import state'
	String get importState => appleStoreRestricted ? '' : ('Import state');

	/// en: 'Save imported'
	String get saveImported => appleStoreRestricted ? '' : ('Save imported');

	/// en: 'Save exported'
	String get saveExported => appleStoreRestricted ? '' : ('Save exported');

	/// en: 'Emulator identity'
	String get engine => appleStoreRestricted ? '' : ('Emulator identity');

	/// en: 'Save slot'
	String get slot => appleStoreRestricted ? '' : ('Save slot');

	/// en: 'Core identity'
	String get core => appleStoreRestricted ? '' : ('Core identity');

	/// en: 'Save states require the same emulator and compatible core version. Choose the exact game copy before importing.'
	String get compatibilityHelp => appleStoreRestricted ? '' : ('Save states require the same emulator and compatible core version. Choose the exact game copy before importing.');

	/// en: 'Both copies changed. Keep both versions, use the server copy, or explicitly replace it.'
	String get saveConflict => appleStoreRestricted ? '' : ('Both copies changed. Keep both versions, use the server copy, or explicitly replace it.');

	/// en: 'Keep both'
	String get keepBoth => appleStoreRestricted ? '' : ('Keep both');

	/// en: 'Use server copy'
	String get useServer => appleStoreRestricted ? '' : ('Use server copy');

	/// en: 'Replace server copy'
	String get replaceServer => appleStoreRestricted ? '' : ('Replace server copy');

	/// en: 'Saves waiting to sync'
	String get pendingSaves => appleStoreRestricted ? '' : ('Saves waiting to sync');

	/// en: 'Sync saves'
	String get sync => appleStoreRestricted ? '' : ('Sync saves');

	/// en: 'Progress kept on this device; upload is pending.'
	String get savedLocally => appleStoreRestricted ? '' : ('Progress kept on this device; upload is pending.');

	/// en: 'Pause'
	String get pause => appleStoreRestricted ? '' : ('Pause');

	/// en: 'Continue'
	String get kContinue => appleStoreRestricted ? '' : ('Continue');

	/// en: 'Save state'
	String get saveState => appleStoreRestricted ? '' : ('Save state');

	/// en: 'Load state'
	String get loadState => appleStoreRestricted ? '' : ('Load state');

	/// en: 'Save and exit'
	String get saveAndExit => appleStoreRestricted ? '' : ('Save and exit');

	/// en: 'Exit without saving'
	String get exitWithoutSaving => appleStoreRestricted ? '' : ('Exit without saving');

	/// en: 'Finish this game session?'
	String get exitConfirm => appleStoreRestricted ? '' : ('Finish this game session?');

	/// en: 'Save your progress before leaving. Keep this screen open until saving finishes.'
	String get saveExitHelp => appleStoreRestricted ? '' : ('Save your progress before leaving. Keep this screen open until saving finishes.');

	/// en: 'Starting game…'
	String get starting => appleStoreRestricted ? '' : ('Starting game…');

	/// en: 'Connecting…'
	String get connecting => appleStoreRestricted ? '' : ('Connecting…');

	/// en: 'The streaming computer is occupied.'
	String get busy => appleStoreRestricted ? '' : ('The streaming computer is occupied.');

	/// en: 'The streaming session ended.'
	String get streamEnded => appleStoreRestricted ? '' : ('The streaming session ended.');

	/// en: 'Try again'
	String get retry => appleStoreRestricted ? '' : ('Try again');

	/// en: 'Change disc'
	String get disc => appleStoreRestricted ? '' : ('Change disc');

	/// en: 'Memory card'
	String get memoryCard => appleStoreRestricted ? '' : ('Memory card');

	/// en: 'Allow players to join'
	String get multiplayer => appleStoreRestricted ? '' : ('Allow players to join');

	/// en: 'Join game'
	String get join => appleStoreRestricted ? '' : ('Join game');

	/// en: 'Copy game link'
	String get copyLink => appleStoreRestricted ? '' : ('Copy game link');

	/// en: 'Game link copied'
	String get linkCopied => appleStoreRestricted ? '' : ('Game link copied');

	/// en: 'Open game link'
	String get openLink => appleStoreRestricted ? '' : ('Open game link');

	/// en: 'Paste a Pleazyng game link. Connect the matching RomM server before opening it.'
	String get linkHelp => appleStoreRestricted ? '' : ('Paste a Pleazyng game link. Connect the matching RomM server before opening it.');

	/// en: 'This link identifies a different copy. Choose the intended game from your library.'
	String get copyMismatch => appleStoreRestricted ? '' : ('This link identifies a different copy. Choose the intended game from your library.');

	/// en: 'Library indexing'
	String get requestStatus => appleStoreRestricted ? '' : ('Library indexing');

	/// en: 'The requested game is not indexed in this library yet.'
	String get notIndexed => appleStoreRestricted ? '' : ('The requested game is not indexed in this library yet.');

	/// en: 'Touch controls'
	String get touchControls => appleStoreRestricted ? '' : ('Touch controls');

	/// en: 'Controls'
	String get controls => appleStoreRestricted ? '' : ('Controls');

	/// en: 'Reset controls'
	String get resetControls => appleStoreRestricted ? '' : ('Reset controls');

	/// en: 'Player 1'
	String get playerOne => appleStoreRestricted ? '' : ('Player 1');

	/// en: 'Select'
	String get select => appleStoreRestricted ? '' : ('Select');

	/// en: 'Start'
	String get start => appleStoreRestricted ? '' : ('Start');

	/// en: 'Up'
	String get up => appleStoreRestricted ? '' : ('Up');

	/// en: 'Down'
	String get down => appleStoreRestricted ? '' : ('Down');

	/// en: 'Left'
	String get left => appleStoreRestricted ? '' : ('Left');

	/// en: 'Right'
	String get right => appleStoreRestricted ? '' : ('Right');

	/// en: 'Waiting for the server emulator…'
	String get connectingStream => appleStoreRestricted ? '' : ('Waiting for the server emulator…');

	/// en: 'Saving did not finish. Keep this session open and try again.'
	String get saveFailed => appleStoreRestricted ? '' : ('Saving did not finish. Keep this session open and try again.');

	/// en: 'This server uses unencrypted HTTP. Connect on a network you trust.'
	String get httpHelp => appleStoreRestricted ? '' : ('This server uses unencrypted HTTP. Connect on a network you trust.');

	/// en: 'Enter an HTTP or HTTPS server address without a password, query or fragment.'
	String get invalidAddress => appleStoreRestricted ? '' : ('Enter an HTTP or HTTPS server address without a password, query or fragment.');

	/// en: 'This connection is invalid. Connect the server again.'
	String get invalidConnection => appleStoreRestricted ? '' : ('This connection is invalid. Connect the server again.');

	/// en: 'Enter a valid client token.'
	String get invalidToken => appleStoreRestricted ? '' : ('Enter a valid client token.');

	/// en: 'The server returned an unsupported response.'
	String get invalidResponse => appleStoreRestricted ? '' : ('The server returned an unsupported response.');

	/// en: 'The server response exceeded the supported size.'
	String get responseTooLarge => appleStoreRestricted ? '' : ('The server response exceeded the supported size.');

	/// en: 'Sign in to this library again.'
	String get signInAgain => appleStoreRestricted ? '' : ('Sign in to this library again.');

	/// en: 'Your RomM account or client token does not permit this action.'
	String get permissionDenied => appleStoreRestricted ? '' : ('Your RomM account or client token does not permit this action.');

	/// en: 'This item is no longer available.'
	String get notFound => appleStoreRestricted ? '' : ('This item is no longer available.');

	/// en: 'The RomM server could not complete this request.'
	String get serverError => appleStoreRestricted ? '' : ('The RomM server could not complete this request.');

	/// en: 'Could not connect to RomM. Check the server and try again.'
	String get connectionFailed => appleStoreRestricted ? '' : ('Could not connect to RomM. Check the server and try again.');

	/// en: 'Cancelled'
	String get cancelled => appleStoreRestricted ? '' : ('Cancelled');

	/// en: 'Connect this RomM library first.'
	String get notConnected => appleStoreRestricted ? '' : ('Connect this RomM library first.');

	/// en: 'This connection belongs to a different RomM account. Add it as a separate library.'
	String get accountMismatch => appleStoreRestricted ? '' : ('This connection belongs to a different RomM account. Add it as a separate library.');

	/// en: 'This profile already has the maximum number of RomM connections.'
	String get connectionLimit => appleStoreRestricted ? '' : ('This profile already has the maximum number of RomM connections.');

	/// en: 'The server copy changed. Review both versions before replacing anything.'
	String get conflict => appleStoreRestricted ? '' : ('The server copy changed. Review both versions before replacing anything.');

	/// en: 'This file cannot be used here.'
	String get invalidFile => appleStoreRestricted ? '' : ('This file cannot be used here.');

	/// en: 'The save could not be uploaded.'
	String get saveUploadFailed => appleStoreRestricted ? '' : ('The save could not be uploaded.');

	/// en: 'There is not enough space within the offline storage limit.'
	String get quotaExceeded => appleStoreRestricted ? '' : ('There is not enough space within the offline storage limit.');

	/// en: 'The downloaded file did not match the server checksum.'
	String get checksumFailed => appleStoreRestricted ? '' : ('The downloaded file did not match the server checksum.');

	/// en: 'This game file changed during the download. Refresh and try again.'
	String get downloadChanged => appleStoreRestricted ? '' : ('This game file changed during the download. Refresh and try again.');

	/// en: 'Native play needs extracted game files. Choose an extracted copy or use the browser player.'
	String get unsupportedArchive => appleStoreRestricted ? '' : ('Native play needs extracted game files. Choose an extracted copy or use the browser player.');

	/// en: 'The emulator could not start this copy. Check its core and firmware requirements.'
	String get nativeError => appleStoreRestricted ? '' : ('The emulator could not start this copy. Check its core and firmware requirements.');

	/// en: 'Waiting for approval…'
	String get authorization_pending => appleStoreRestricted ? '' : ('Waiting for approval…');

	/// en: 'Waiting for approval…'
	String get slow_down => appleStoreRestricted ? '' : ('Waiting for approval…');

	/// en: 'Device access was declined.'
	String get access_denied => appleStoreRestricted ? '' : ('Device access was declined.');

	/// en: 'This pairing code expired. Start pairing again.'
	String get expired_token => appleStoreRestricted ? '' : ('This pairing code expired. Start pairing again.');
}

// Path: subtitleCapture
class Translations$subtitleCapture$en {
	Translations$subtitleCapture$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Loading the local speech model…'
	String get loadingModel => 'Loading the local speech model…';

	/// en: 'Loading the local speech model (${percent}%)…'
	String loadingModelProgress({required Object percent}) => 'Loading the local speech model (${percent}%)…';

	/// en: 'Downloading the speech model…'
	String get downloadingModel => 'Downloading the speech model…';

	/// en: 'Downloading the speech model (${percent}%)…'
	String downloadingModelProgress({required Object percent}) => 'Downloading the speech model (${percent}%)…';

	/// en: 'Capturing decoded audio locally. Captions will appear shortly.'
	String get capturing => 'Capturing decoded audio locally. Captions will appear shortly.';

	/// en: 'Live captions could not start. Check the audio route and try again.'
	String get startFailed => 'Live captions could not start. Check the audio route and try again.';

	/// en: 'Speech recognition failed. Stop capture and try again.'
	String get inferenceFailed => 'Speech recognition failed. Stop capture and try again.';

	/// en: 'No speech captions were produced. Check the audio track and try again.'
	String get noSpeech => 'No speech captions were produced. Check the audio track and try again.';

	/// en: 'Captured speech cues from the watched portion: ${count}.'
	String captured({required Object count}) => 'Captured speech cues from the watched portion: ${count}.';

	/// en: 'Playback ended. The captured transcript was discarded.'
	String get playbackEnded => 'Playback ended. The captured transcript was discarded.';

	/// en: 'Playback changed. The captured transcript was discarded.'
	String get playbackChanged => 'Playback changed. The captured transcript was discarded.';

	/// en: 'The audio track changed. Start capture again on the current track.'
	String get audioTrackChanged => 'The audio track changed. Start capture again on the current track.';

	/// en: 'Listening locally on CPU. Captured audio packets: ${count}.'
	String listening({required Object count}) => 'Listening locally on CPU. Captured audio packets: ${count}.';

	/// en: 'Decoded audio is unavailable on this route. Try a supported audio output.'
	String get captureUnavailable => 'Decoded audio is unavailable on this route. Try a supported audio output.';

	/// en: 'Waiting for decoded audio. Playback may be paused.'
	String get waitingForAudio => 'Waiting for decoded audio. Playback may be paused.';

	/// en: 'Live capture stopped. Check playback and try again.'
	String get captureStopped => 'Live capture stopped. Check playback and try again.';

	/// en: 'Preparing live captions…'
	String get preparing => 'Preparing live captions…';

	/// en: 'Downloading the speech detector…'
	String get downloadingDetector => 'Downloading the speech detector…';

	/// en: 'Downloading the speech detector (${percent}%)…'
	String downloadingDetectorProgress({required Object percent}) => 'Downloading the speech detector (${percent}%)…';

	/// en: 'Transcribing audio locally…'
	String get transcribing => 'Transcribing audio locally…';

	/// en: 'Transcribing audio locally (${percent}%)…'
	String transcribingProgress({required Object percent}) => 'Transcribing audio locally (${percent}%)…';

	/// en: 'Translating speech to English locally…'
	String get translating => 'Translating speech to English locally…';

	/// en: 'Translating speech to English locally (${percent}%)…'
	String translatingProgress({required Object percent}) => 'Translating speech to English locally (${percent}%)…';

	/// en: 'Processing audio locally…'
	String get processingAudio => 'Processing audio locally…';

	/// en: 'Processing audio locally (${percent}%)…'
	String processingAudioProgress({required Object percent}) => 'Processing audio locally (${percent}%)…';

	/// en: 'GPU speech processing failed. Retrying on CPU…'
	String get cpuFallback => 'GPU speech processing failed. Retrying on CPU…';
}

// Path: karaokeUi
class Translations$karaokeUi$en {
	Translations$karaokeUi$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Choose a microphone'
	String get chooseAMicrophone => 'Choose a microphone';

	/// en: 'Microphone and private take'
	String get microphoneAndPrivateTake => 'Microphone and private take';

	/// en: 'Pitch feedback and dry recording use your selected microphone. Use an external mixer for amplification.'
	String get pitchFeedbackAndDryRecordingUseYourSelectedMicrophone => 'Pitch feedback and dry recording use your selected microphone. Use an external mixer for amplification.';

	/// en: 'Microphone capture is unavailable in this TV build. Use the karaoke phone companion for mic capture, or connect a microphone to an external mixer for stage amplification.'
	String get tvMicrophoneCaptureUnavailable => 'Microphone capture is unavailable in this TV build. Use the karaoke phone companion for mic capture, or connect a microphone to an external mixer for stage amplification.';

	/// en: 'Enable microphone'
	String get enableMicrophone => 'Enable microphone';

	/// en: 'Mute microphone'
	String get muteMicrophone => 'Mute microphone';

	/// en: 'Record private take'
	String get recordPrivateTake => 'Record private take';

	/// en: 'Save private take'
	String get savePrivateTake => 'Save private take';

	/// en: 'Microphone level'
	String get microphoneLevel => 'Microphone level';

	/// en: 'No confident pitch'
	String get noConfidentPitch => 'No confident pitch';

	/// en: 'Phone pitch and private recording'
	String get phonePitchAndPrivateRecording => 'Phone pitch and private recording';

	/// en: 'Use headphones. This input provides pitch feedback and an optional private dry recording on the host. It does not amplify your voice through the stage speakers.'
	String get phoneMicrophoneInputHelp => 'Use headphones. This input provides pitch feedback and an optional private dry recording on the host. It does not amplify your voice through the stage speakers.';

	/// en: 'Send raw vocal audio to save a private take on the host'
	String get sendRawVocalAudioForPrivateTake => 'Send raw vocal audio to save a private take on the host';

	/// en: 'Enable phone microphone'
	String get enablePhoneMicrophone => 'Enable phone microphone';

	/// en: 'Mute and save'
	String get muteAndSavePhoneInput => 'Mute and save';

	/// en: 'Pitch MIDI ${value1} · practice only'
	String pitchMIDIPracticeOnly({required Object value1}) => 'Pitch MIDI ${value1} · practice only';

	/// en: 'Phone input stopped: ${value1}'
	String phoneInputStopped({required Object value1}) => 'Phone input stopped: ${value1}';

	/// en: 'Phone input stopped because the network fell behind.'
	String get phoneInputNetworkFellBehind => 'Phone input stopped because the network fell behind.';

	/// en: 'A trusted HTTPS connection is required.'
	String get phoneInputRequiresSecureContext => 'A trusted HTTPS connection is required.';

	/// en: 'This browser cannot supply the required 16 kHz capture path.'
	String get phoneInputRequires16kHzCapture => 'This browser cannot supply the required 16 kHz capture path.';

	/// en: 'Return to an active performance before enabling capture.'
	String get phoneInputNeedsActivePerformance => 'Return to an active performance before enabling capture.';

	/// en: 'Phone capture requires the host HTTPS room with a certificate trusted by this phone. The ordinary LAN songbook remains available.'
	String get phoneCaptureRequiresTrustedHTTPS => 'Phone capture requires the host HTTPS room with a certificate trusted by this phone. The ordinary LAN songbook remains available.';

	/// en: 'The host must start a request assigned to your singer before you enable input.'
	String get phoneInputNeedsAssignedSinger => 'The host must start a request assigned to your singer before you enable input.';

	/// en: 'Phone timing is uncalibrated. Feedback is for practice and does not enter competitive leaderboards.'
	String get phoneInputUncalibratedPracticeOnly => 'Phone timing is uncalibrated. Feedback is for practice and does not enter competitive leaderboards.';

	/// en: 'Pitch: MIDI ${value1}'
	String pitchMIDI({required Object value1}) => 'Pitch: MIDI ${value1}';

	/// en: 'Score: ${value1} / 10000 · ${value2}'
	String performanceScore({required Object value1, required Object value2}) => 'Score: ${value1} / 10000 · ${value2}';

	/// en: 'Practice pass: a seek or setting change disabled competitive scoring.'
	String get practicePassCompetitiveScoringDisabled => 'Practice pass: a seek or setting change disabled competitive scoring.';

	/// en: 'Sing-along: scoring requires a reviewed reference chart.'
	String get singAlongNeedsReviewedChart => 'Sing-along: scoring requires a reviewed reference chart.';

	/// en: 'calibrated'
	String get inputCalibrated => 'calibrated';

	/// en: 'manual / uncalibrated'
	String get inputManualUncalibrated => 'manual / uncalibrated';

	/// en: '${value1} ms'
	String inputOffsetSliderLabel({required Object value1}) => '${value1} ms';

	/// en: 'Input offset: ${value1} ms · ${value2}'
	String inputOffsetMs({required Object value1, required Object value2}) => 'Input offset: ${value1} ms · ${value2}';

	/// en: 'Comfortable range saved: ${value1}–${value2} MIDI. Suggested key: ${value3}.'
	String comfortableRangeSavedMIDISuggestedKey({required Object value1, required Object value2, required Object value3}) => 'Comfortable range saved: ${value1}–${value2} MIDI. Suggested key: ${value3}.';

	/// en: 'Save my comfortable range'
	String get saveMyComfortableRange => 'Save my comfortable range';

	/// en: 'Lyric timing'
	String get lyricTiming => 'Lyric timing';

	/// en: 'Edit word/syllable timing'
	String get editWordSyllableTiming => 'Edit word/syllable timing';

	/// en: 'Set a start time for this lyric line before editing its syllables.'
	String get timeTheLineBeforeEditingSyllables => 'Set a start time for this lyric line before editing its syllables.';

	/// en: 'Splitting clears the span reading and confidence. Merging requires matching singer parts, readings, and confidence.'
	String get splitClearsSpanPronunciationAndConfidence => 'Splitting clears the span reading and confidence. Merging requires matching singer parts, readings, and confidence.';

	/// en: 'Word or syllable text'
	String get syllableText => 'Word or syllable text';

	/// en: 'Split span'
	String get splitSpan => 'Split span';

	/// en: 'Merge with next'
	String get mergeWithNext => 'Merge with next';

	/// en: 'First segment text'
	String get firstSyllable => 'First segment text';

	/// en: 'Second segment text'
	String get secondSyllable => 'Second segment text';

	/// en: 'Split boundary (ms)'
	String get splitBoundaryMs => 'Split boundary (ms)';

	/// en: 'The segments must reproduce the lyric exactly, including spaces.'
	String get syllableTextMustMatchLyricExactly => 'The segments must reproduce the lyric exactly, including spaces.';

	/// en: 'The two segments must preserve the original lyric text exactly.'
	String get syllableSplitMustPreserveLyricText => 'The two segments must preserve the original lyric text exactly.';

	/// en: 'Choose a split time after the start and before the end of this span.'
	String get splitBoundaryMustFallInsideSpan => 'Choose a split time after the start and before the end of this span.';

	/// en: 'Merging requires matching singer parts, pronunciation presence, and confidence.'
	String get mergeRequiresMatchingSingerAndReadings => 'Merging requires matching singer parts, pronunciation presence, and confidence.';

	/// en: 'Each span needs valid start and end times.'
	String get invalidLyricSpanTiming => 'Each span needs valid start and end times.';

	/// en: 'Reference note'
	String get referenceNote => 'Reference note';

	/// en: 'Freestyle / not scored'
	String get freestyleNotScored => 'Freestyle / not scored';

	/// en: 'Golden note'
	String get goldenNote => 'Golden note';

	/// en: 'Section timing'
	String get sectionTiming => 'Section timing';

	/// en: 'Instrumental / intro'
	String get instrumentalIntro => 'Instrumental / intro';

	/// en: 'Edit ${value1}'
	String edit({required Object value1}) => 'Edit ${value1}';

	/// en: 'Redo'
	String get redo => 'Redo';

	/// en: 'Original files stay unchanged. Review imported or generated notes against the backing track before enabling scoring.'
	String get originalFilesStayUnchangedReviewImportedOrGeneratedNotes => 'Original files stay unchanged. Review imported or generated notes against the backing track before enabling scoring.';

	/// en: 'Waveform · tap to seek during this rendition'
	String get waveformTapToSeekDuringThisRendition => 'Waveform · tap to seek during this rendition';

	/// en: 'Generate a waveform from Prepare to see the audio timeline here.'
	String get generateAWaveformFromPrepareToSeeTheAudio => 'Generate a waveform from Prepare to see the audio timeline here.';

	/// en: 'Import lyrics / UltraStar'
	String get importLyricsUltraStar => 'Import lyrics / UltraStar';

	/// en: 'Add note'
	String get addNote => 'Add note';

	/// en: 'Tap line ${value1}'
	String tapLine({required Object value1}) => 'Tap line ${value1}';

	/// en: 'Reset tap cursor'
	String get resetTapCursor => 'Reset tap cursor';

	/// en: 'Export ${value1}'
	String export({required Object value1}) => 'Export ${value1}';

	/// en: 'Lyric offset: ${value1} ms'
	String lyricOffsetMs({required Object value1}) => 'Lyric offset: ${value1} ms';

	/// en: 'I auditioned this chart and verified the notes, parts and timing'
	String get iAuditionedThisChartAndVerifiedTheNotesParts => 'I auditioned this chart and verified the notes, parts and timing';

	/// en: 'Enables reference-based scoring for this local revision.'
	String get enablesReferenceBasedScoringForThisLocalRevision => 'Enables reference-based scoring for this local revision.';

	/// en: 'Sections and medley cues'
	String get sectionsAndMedleyCues => 'Sections and medley cues';

	/// en: 'You can save up to ${value1} show templates.'
	String showTemplateLimitReached({required Object value1}) => 'You can save up to ${value1} show templates.';

	/// en: '${value1} renditions are missing or have changed. Restore the exact renditions before applying this template.'
	String showTemplateMissingRenditions({required Object value1}) => '${value1} renditions are missing or have changed. Restore the exact renditions before applying this template.';

	/// en: 'Show template name'
	String get showTemplateName => 'Show template name';

	/// en: 'A show template already uses this name.'
	String get showTemplateNameAlreadyUsed => 'A show template already uses this name.';

	/// en: 'Show templates can store up to ${value1} rendition references in total.'
	String showTemplateReferenceLimitReached({required Object value1}) => 'Show templates can store up to ${value1} rendition references in total.';

	/// en: '${value1} setlists · ${value2} renditions'
	String showTemplateSummary({required Object value1, required Object value2}) => '${value1} setlists · ${value2} renditions';

	/// en: 'Show templates'
	String get showTemplates => 'Show templates';

	/// en: 'Applying ${value1} replaces venue settings and saved setlists. Singers and playback stay unchanged.'
	String confirmApplyShowTemplate({required Object value1}) => 'Applying ${value1} replaces venue settings and saved setlists. Singers and playback stay unchanged.';

	/// en: 'Add section from current playback times'
	String get addSectionFromCurrentPlaybackTimes => 'Add section from current playback times';

	/// en: 'Delete line'
	String get deleteLine => 'Delete line';

	/// en: 'Reference notes'
	String get referenceNotes => 'Reference notes';

	/// en: '${value1} · MIDI ${value2} · ${value3}'
	String midi({required Object value1, required Object value2, required Object value3}) => '${value1} · MIDI ${value2} · ${value3}';

	/// en: 'Delete note'
	String get deleteNote => 'Delete note';

	/// en: 'Delete show template'
	String get deleteShowTemplate => 'Delete show template';

	/// en: 'Add a question you authored or may use'
	String get addAQuestionYouAuthoredOrMayUse => 'Add a question you authored or may use';

	/// en: 'Trivia / lyric completion / name that tune prompt'
	String get triviaLyricCompletionNameThatTunePrompt => 'Trivia / lyric completion / name that tune prompt';

	/// en: 'Options, one per line'
	String get optionsOnePerLine => 'Options, one per line';

	/// en: 'Correct option number (starting at 1)'
	String get correctOptionNumberStartingAt1 => 'Correct option number (starting at 1)';

	/// en: 'Party rounds'
	String get partyRounds => 'Party rounds';

	/// en: 'Scores stay private. Leaderboards compare reviewed charts with matching settings and calibrated, unassisted input. No-score singing is always available.'
	String get scoresStayPrivateLeaderboardsCompareReviewedChartsWithMatching => 'Scores stay private. Leaderboards compare reviewed charts with matching settings and calibrated, unassisted input. No-score singing is always available.';

	/// en: 'Start a round-robin tournament with present singers'
	String get startARoundRobinTournamentWithPresentSingers => 'Start a round-robin tournament with present singers';

	/// en: 'Round ${value1}'
	String round({required Object value1}) => 'Round ${value1}';

	/// en: 'Match ${value1}: ${value2}'
	String match({required Object value1, required Object value2}) => 'Match ${value1}: ${value2}';

	/// en: 'Verified eligible scores · ${value1}'
	String verifiedEligibleScores({required Object value1}) => 'Verified eligible scores · ${value1}';

	/// en: 'Each singer needs a calibrated, unassisted result on the same reviewed rendition and settings before this match can be resolved.'
	String get eachSingerNeedsACalibratedUnassistedResultOnThe => 'Each singer needs a calibrated, unassisted result on the same reviewed rendition and settings before this match can be resolved.';

	/// en: 'Winner: ${value1}'
	String winner({required Object value1}) => 'Winner: ${value1}';

	/// en: '${value1} wins'
	String wins({required Object value1}) => '${value1} wins';

	/// en: 'Choose team'
	String get chooseTeam => 'Choose team';

	/// en: '${value1} average'
	String average({required Object value1}) => '${value1} average';

	/// en: 'Begin a fresh score round'
	String get beginAFreshScoreRound => 'Begin a fresh score round';

	/// en: 'Start sections from the next queued songs'
	String get startSectionsFromTheNextQueuedSongs => 'Start sections from the next queued songs';

	/// en: 'Quiz interludes'
	String get quizInterludes => 'Quiz interludes';

	/// en: 'Add question'
	String get addQuestion => 'Add question';

	/// en: 'Close and reveal answer'
	String get closeAndRevealAnswer => 'Close and reveal answer';

	/// en: 'Return to singer rotation'
	String get returnToSingerRotation => 'Return to singer rotation';

	/// en: 'Ask phones'
	String get askPhones => 'Ask phones';

	/// en: 'Recent private scores'
	String get recentPrivateScores => 'Recent private scores';

	/// en: '${value1} · ${value2} · key ${value3} · tempo ${value4}'
	String keyTempo({required Object value1, required Object value2, required Object value3, required Object value4}) => '${value1} · ${value2} · key ${value3} · tempo ${value4}';

	/// en: 'Preparation companion'
	String get preparationCompanion => 'Preparation companion';

	/// en: 'Run the Pleazyng karaoke companion on your computer. HTTPS is required for a remote host. The token is saved in the OS credential store.'
	String get runThePlezyNGKaraokeCompanionOnYourComputerHTTPS => 'Run the Pleazyng karaoke companion on your computer. HTTPS is required for a remote host. The token is saved in the OS credential store.';

	/// en: 'Companion URL'
	String get companionURL => 'Companion URL';

	/// en: 'Delete the show template ‘${value1}’?'
	String confirmDeleteShowTemplate({required Object value1}) => 'Delete the show template ‘${value1}’?';

	/// en: 'Token'
	String get token => 'Token';

	/// en: 'Choose the source asset'
	String get chooseTheSourceAsset => 'Choose the source asset';

	/// en: 'Prepare ${value1}'
	String prepare({required Object value1}) => 'Prepare ${value1}';

	/// en: 'Companion settings'
	String get companionSettings => 'Companion settings';

	/// en: 'Preparation runs between performances. Originals stay unchanged. Generated backing, alignment and pitch proposals must be auditioned and reviewed.'
	String get preparationRunsBetweenPerformancesOriginalsStayUnchangedGeneratedBacki => 'Preparation runs between performances. Originals stay unchanged. Generated backing, alignment and pitch proposals must be auditioned and reviewed.';

	/// en: 'Configure companion'
	String get configureCompanion => 'Configure companion';

	/// en: 'Retry / reconnect'
	String get retryReconnect => 'Retry / reconnect';

	/// en: 'Remove companion job'
	String get removeCompanionJob => 'Remove companion job';

	/// en: 'Download / apply for review'
	String get downloadApplyForReview => 'Download / apply for review';

	/// en: 'Assign singers and parts'
	String get assignSingersAndParts => 'Assign singers and parts';

	/// en: 'Part ${value1}'
	String part({required Object value1}) => 'Part ${value1}';

	/// en: 'Queue assigned singers'
	String get queueAssignedSingers => 'Queue assigned singers';

	/// en: 'Room connection'
	String get roomConnection => 'Room connection';

	/// en: 'Configure HTTPS'
	String get configureHTTPS => 'Configure HTTPS';

	/// en: 'Select trusted PEM certificate'
	String get selectTrustedPEMCertificate => 'Select trusted PEM certificate';

	/// en: 'Select private PEM key'
	String get selectPrivatePEMKey => 'Select private PEM key';

	/// en: 'This invitation expires in 30 minutes. Connected guests can request songs for 8 hours, until revoked or the room closes.'
	String get thisInvitationExpiresIn30MinutesConnectedGuestsCan => 'This invitation expires in 30 minutes. Connected guests can request songs for 8 hours, until revoked or the room closes.';

	/// en: 'Copy invitation'
	String get copyInvitation => 'Copy invitation';

	/// en: 'Create read-only stage link'
	String get createReadOnlyStageLink => 'Create read-only stage link';

	/// en: 'Create one-use host handover link'
	String get createOneUseHostHandoverLink => 'Create one-use host handover link';

	/// en: 'Revoke guests and replace invitation'
	String get revokeGuestsAndReplaceInvitation => 'Revoke guests and replace invitation';

	/// en: 'Close room'
	String get closeRoom => 'Close room';

	/// en: 'Karaoke tools'
	String get karaokeTools => 'Karaoke tools';

	/// en: 'Private takes'
	String get privateTakes => 'Private takes';

	/// en: 'Venue, collections and readiness'
	String get venueCollectionsAndReadiness => 'Venue, collections and readiness';

	/// en: 'Recently added'
	String get recentlyAdded => 'Recently added';

	/// en: 'Scored charts'
	String get scoredCharts => 'Scored charts';

	/// en: 'Fits my range'
	String get fitsMyRange => 'Fits my range';

	/// en: 'All genres'
	String get allGenres => 'All genres';

	/// en: 'All languages'
	String get allLanguages => 'All languages';

	/// en: 'All decades'
	String get allDecades => 'All decades';

	/// en: 'All difficulty levels'
	String get allDifficultyLevels => 'All difficulty levels';

	/// en: 'All themes and collections'
	String get allThemesAndCollections => 'All themes and collections';

	/// en: 'Recommended themes and collections'
	String get recommendedThemesAndCollections => 'Recommended themes and collections';

	/// en: 'Search visible media servers'
	String get searchVisibleMediaServers => 'Search visible media servers';

	/// en: 'No songs match the current search and filters.'
	String get noSongsMatchCurrentFilters => 'No songs match the current search and filters.';

	/// en: 'Prefer this version'
	String get preferThisVersion => 'Prefer this version';

	/// en: 'Clear preferred version'
	String get clearPreferredVersion => 'Clear preferred version';

	/// en: 'Preferred version'
	String get preferredVersion => 'Preferred version';

	/// en: 'Difficulty ${value1} / 5'
	String difficulty5({required Object value1}) => 'Difficulty ${value1} / 5';

	/// en: 'Request duet / group'
	String get requestDuetGroup => 'Request duet / group';

	/// en: 'Prepare backing, timing and guidance'
	String get prepareBackingTimingAndGuidance => 'Prepare backing, timing and guidance';

	/// en: 'Export private duet invitation'
	String get exportPrivateDuetInvitation => 'Export private duet invitation';

	/// en: 'Allow guest votes on waiting songs'
	String get allowGuestVotesOnWaitingSongs => 'Allow guest votes on waiting songs';

	/// en: 'Mark sourced'
	String get markSourced => 'Mark sourced';

	/// en: 'Dismiss suggestion'
	String get dismissSuggestion => 'Dismiss suggestion';

	/// en: 'Resolved missing-song suggestions'
	String get resolvedMissingSongSuggestions => 'Resolved missing-song suggestions';

	/// en: 'Reopen suggestion'
	String get reopenSuggestion => 'Reopen suggestion';

	/// en: 'Restart'
	String get restart => 'Restart';

	/// en: 'End performance'
	String get endPerformance => 'End performance';

	/// en: 'Vocal mixer'
	String get vocalMixer => 'Vocal mixer';

	/// en: 'Mute stem'
	String get muteStem => 'Mute stem';

	/// en: 'Guide vocals'
	String get guideVocals => 'Guide vocals';

	/// en: 'Instrumental'
	String get instrumental => 'Instrumental';

	/// en: '${value1} · ${value2} BPM · ${value3} · estimated'
	String bpmEstimated({required Object value1, required Object value2, required Object value3}) => '${value1} · ${value2} BPM · ${value3} · estimated';

	/// en: 'Correct song analysis'
	String get correctAnalysis => 'Correct song analysis';

	/// en: 'Blank chord lists remove chord cues. Use estimates to discard all manual corrections. Manual corrections do not certify a singing score.'
	String get analysisCorrectionsDoNotCertifyScoring => 'Blank chord lists remove chord cues. Use estimates to discard all manual corrections. Manual corrections do not certify a singing score.';

	/// en: 'Key'
	String get analysisKey => 'Key';

	/// en: 'Tempo (BPM)'
	String get analysisTempoBpm => 'Tempo (BPM)';

	/// en: 'Apply show template'
	String get applyShowTemplate => 'Apply show template';

	/// en: 'Chord timeline (one line per chord: milliseconds, then chord)'
	String get chordTimeline => 'Chord timeline (one line per chord: milliseconds, then chord)';

	/// en: 'Use estimates'
	String get useAnalysisEstimates => 'Use estimates';

	/// en: 'Mix and export privately'
	String get mixAndExportPrivately => 'Mix and export privately';

	/// en: 'The dry vocal stays unchanged. Choose gains, effects and trim for a new render.'
	String get theDryVocalStaysUnchangedChooseGainsEffectsAnd => 'The dry vocal stays unchanged. Choose gains, effects and trim for a new render.';

	/// en: 'Backing'
	String get backing => 'Backing';

	/// en: 'Vocal'
	String get vocal => 'Vocal';

	/// en: 'Echo wet'
	String get echoWet => 'Echo wet';

	/// en: 'Noise gate'
	String get noiseGate => 'Noise gate';

	/// en: 'No show templates saved yet.'
	String get noShowTemplates => 'No show templates saved yet.';

	/// en: 'Trim start (ms)'
	String get trimStartMs => 'Trim start (ms)';

	/// en: 'Output duration (ms)'
	String get outputDurationMs => 'Output duration (ms)';

	/// en: 'Mix approved response ${value1}'
	String mixApprovedResponse({required Object value1}) => 'Mix approved response ${value1}';

	/// en: 'Include a camera/video file I choose'
	String get includeACameraVideoFileIChoose => 'Include a camera/video file I choose';

	/// en: 'Overlay timed lyrics'
	String get overlayTimedLyrics => 'Overlay timed lyrics';

	/// en: 'Render'
	String get render => 'Render';

	/// en: 'Stop preview'
	String get stopPreview => 'Stop preview';

	/// en: 'Accept duet invitation'
	String get acceptDuetInvitation => 'Accept duet invitation';

	/// en: 'Import duet response'
	String get importDuetResponse => 'Import duet response';

	/// en: '${value1}: ${value2}. Use the assigned part and keep the backing rendition, key, and tempo fixed.'
	String useTheAssignedPartAndKeepTheBackingRendition({required Object value1, required Object value2}) => '${value1}: ${value2}. Use the assigned part and keep the backing rendition, key, and tempo fixed.';

	/// en: 'Recordings remain private. Export creates a file you can choose to share. Rendering uses your configured preparation companion.'
	String get recordingsRemainPrivateExportCreatesAFileYouCan => 'Recordings remain private. Export creates a file you can choose to share. Rendering uses your configured preparation companion.';

	/// en: '${value1} · ${value2} · key ${value3} · tempo ${value4} · ${value5}'
	String keyTempo_f457ce13({required Object value1, required Object value2, required Object value3, required Object value4, required Object value5}) => '${value1} · ${value2} · key ${value3} · tempo ${value4} · ${value5}';

	/// en: 'Recover recording'
	String get recoverRecording => 'Recover recording';

	/// en: 'Link this take to the duet invitation'
	String get linkThisTakeToTheDuetInvitation => 'Link this take to the duet invitation';

	/// en: 'Listen to dry take'
	String get listenToDryTake => 'Listen to dry take';

	/// en: 'Listen to guide track'
	String get listenToGuideTrack => 'Listen to guide track';

	/// en: 'Mix / export audio or video'
	String get mixExportAudioOrVideo => 'Mix / export audio or video';

	/// en: 'Export portable take'
	String get exportPortableTake => 'Export portable take';

	/// en: 'Download completed render'
	String get downloadCompletedRender => 'Download completed render';

	/// en: 'Approve duet merge after listening'
	String get approveDuetMergeAfterListening => 'Approve duet merge after listening';

	/// en: 'Save current show as template'
	String get saveCurrentShowAsTemplate => 'Save current show as template';

	/// en: 'Save setlist'
	String get saveSetlist => 'Save setlist';

	/// en: 'Resolve collection conflicts'
	String get resolveCollectionConflicts => 'Resolve collection conflicts';

	/// en: 'New singers and setlists will be added. Choose which preferences to keep when the same singer or setlist already exists. Media packages are imported separately.'
	String get newSingersAndSetlistsWillBeAddedChooseWhich => 'New singers and setlists will be added. Choose which preferences to keep when the same singer or setlist already exists. Media packages are imported separately.';

	/// en: 'Keep existing preferences'
	String get keepExistingPreferences => 'Keep existing preferences';

	/// en: 'Use imported preferences'
	String get useImportedPreferences => 'Use imported preferences';

	/// en: 'Instrumental filler'
	String get instrumentalFiller => 'Instrumental filler';

	/// en: 'Stage banner'
	String get stageBanner => 'Stage banner';

	/// en: 'Stage text size'
	String get stageTextSize => 'Stage text size';

	/// en: 'Display offset: ${value1} ms'
	String displayOffsetMs({required Object value1}) => 'Display offset: ${value1} ms';

	/// en: 'Per-singer pending request limit'
	String get perSingerPendingRequestLimit => 'Per-singer pending request limit';

	/// en: 'Open request kiosk'
	String get openRequestKiosk => 'Open request kiosk';

	/// en: 'The kiosk limits this screen to song requests. Use the operating system’s kiosk controls to restrict access to the rest of the device.'
	String get theKioskLimitsThisScreenToSongRequestsUse => 'The kiosk limits this screen to song requests. Use the operating system’s kiosk controls to restrict access to the rest of the device.';

	/// en: 'Saved sets'
	String get savedSets => 'Saved sets';

	/// en: 'Create a setlist'
	String get createASetlist => 'Create a setlist';

	/// en: '${value1} songs'
	String songs({required Object value1}) => '${value1} songs';

	/// en: 'Queue this setlist'
	String get queueThisSetlist => 'Queue this setlist';

	/// en: 'Audit complete offline assets'
	String get auditCompleteOfflineAssets => 'Audit complete offline assets';

	/// en: 'Remove setlist'
	String get removeSetlist => 'Remove setlist';

	/// en: 'Play a rotating local instrumental while the next singer prepares. It stops when the next karaoke request starts.'
	String get playARotatingLocalInstrumentalWhileTheNextSinger => 'Play a rotating local instrumental while the next singer prepares. It stops when the next karaoke request starts.';

	/// en: '${value1} filler renditions selected'
	String fillerRenditionsSelected({required Object value1}) => '${value1} filler renditions selected';

	/// en: 'Finish the performance and clear active requests before applying a show template.'
	String get finishShowBeforeApplyingTemplate => 'Finish the performance and clear active requests before applying a show template.';

	/// en: 'Portability'
	String get portability => 'Portability';

	/// en: 'Export singers, favorites and sets'
	String get exportSingersFavoritesAndSets => 'Export singers, favorites and sets';

	/// en: 'Import collection'
	String get importCollection => 'Import collection';

	/// en: 'Choose an existing synced folder in the system file picker to exchange these files. Imports resolve preferences explicitly; packages retain their rendition IDs and checksums.'
	String get chooseAnExistingSyncedFolderInTheSystemFile => 'Choose an existing synced folder in the system file picker to exchange these files. Imports resolve preferences explicitly; packages retain their rendition IDs and checksums.';

	/// en: '${value1} MiB'
	String mib({required Object value1}) => '${value1} MiB';

	/// en: 'Remove package'
	String get removePackage => 'Remove package';

	/// en: 'This build'
	String get thisBuild => 'This build';

	/// en: 'Local microphone capture is unavailable in this TV build. Use the karaoke phone companion for mic capture, or connect a microphone to an external mixer for stage amplification. Key, tempo and stems require an MPV backend.'
	String get thisBuildTvMicrophoneCapabilities => 'Local microphone capture is unavailable in this TV build. Use the karaoke phone companion for mic capture, or connect a microphone to an external mixer for stage amplification. Key, tempo and stems require an MPV backend.';

	/// en: 'Local microphone capture uses the native record plugin with explicit permission. Key, tempo and stems require an MPV backend. USB devices, Bluetooth latency, and capture quality require device validation.'
	String get thisBuildLocalMicrophoneCapabilities => 'Local microphone capture uses the native record plugin with explicit permission. Key, tempo and stems require an MPV backend. USB devices, Bluetooth latency, and capture quality require device validation.';

	/// en: 'Package import, lyric stage, CD+G, hosting, quizzes, editing and private collection export are implemented in source. Device qualification has not been performed.'
	String get packageImportLyricStageCDGHostingQuizzesEditing => 'Package import, lyric stage, CD+G, hosting, quizzes, editing and private collection export are implemented in source. Device qualification has not been performed.';

	/// en: 'Separation, alignment, analysis, MIDI rendering and take production require a configured companion with the corresponding dependencies and approved models. KaraFun OEM and public community services are unavailable until their contracts/services are supplied.'
	String get separationAlignmentAnalysisMIDIRenderingAndTakeProductionRequire => 'Separation, alignment, analysis, MIDI rendering and take production require a configured companion with the corresponding dependencies and approved models. KaraFun OEM and public community services are unavailable until their contracts/services are supplied.';

	/// en: 'Host exit PIN'
	String get hostExitPIN => 'Host exit PIN';

	/// en: 'Unlock'
	String get unlock => 'Unlock';

	/// en: 'Request sent to the host'
	String get requestSentToTheHost => 'Request sent to the host';

	/// en: 'Request a song'
	String get requestASong => 'Request a song';

	/// en: 'Host unlock'
	String get hostUnlock => 'Host unlock';

	/// en: 'Choose your singer name'
	String get chooseYourSingerName => 'Choose your singer name';

	/// en: 'Search songs'
	String get searchSongs => 'Search songs';

	/// en: 'Count in on practice loops'
	String get countInOnPracticeLoops => 'Count in on practice loops';

	/// en: 'Play count-in ticks'
	String get practiceCountInTickTitle => 'Play count-in ticks';

	/// en: 'Use the device's short system click on each beat. Some devices or sound settings may suppress it.'
	String get practiceCountInTickHelp => 'Use the device\'s short system click on each beat. Some devices or sound settings may suppress it.';

	/// en: 'Practice metronome'
	String get practiceMetronomeTitle => 'Practice metronome';

	/// en: 'Click on each beat while the practice loop plays. Uses saved BPM and playback speed; pauses during microphone capture. Device sound settings may suppress the click.'
	String get practiceMetronomeHelp => 'Click on each beat while the practice loop plays. Uses saved BPM and playback speed; pauses during microphone capture. Device sound settings may suppress the click.';

	/// en: 'Mark intro end here'
	String get setIntroTrimAtPlayhead => 'Mark intro end here';

	/// en: 'Mark outro start here'
	String get setOutroTrimAtPlayhead => 'Mark outro start here';

	/// en: 'Play marked range'
	String get previewTrimmedRange => 'Play marked range';

	/// en: 'Apply intro/outro markers and skip marked sections without singing automatically'
	String get automaticTrimAndInstrumentalSkips => 'Apply intro/outro markers and skip marked sections without singing automatically';
}

// Path: bonusExtras
class Translations$bonusExtras$en {
	Translations$bonusExtras$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Extras'
	String get title => 'Extras';

	/// en: 'See all extras'
	String get seeAll => 'See all extras';

	/// en: 'Find more'
	String get findMore => 'Find more';

	/// en: 'No verified extras found for this title.'
	String get empty => 'No verified extras found for this title.';

	/// en: 'Search extras or a topic'
	String get search => 'Search extras or a topic';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Extras settings'
	String get settings => 'Extras settings';

	/// en: 'Add a link'
	String get addLink => 'Add a link';

	/// en: 'Hide this extra'
	String get hide => 'Hide this extra';

	/// en: 'Wrong title'
	String get wrongTitle => 'Wrong title';

	/// en: 'Hide publisher'
	String get hidePublisher => 'Hide publisher';

	/// en: 'Remove personal link'
	String get remove => 'Remove personal link';

	/// en: 'Open in provider app or browser'
	String get openProvider => 'Open in provider app or browser';

	/// en: 'Watch here'
	String get watchHere => 'Watch here';

	/// en: 'Open on your phone'
	String get sendToPhone => 'Open on your phone';

	/// en: 'Copy link'
	String get copyLink => 'Copy link';

	/// en: 'Playback is unavailable here. Try the provider app, scan the code, or copy the link.'
	String get playbackUnavailable => 'Playback is unavailable here. Try the provider app, scan the code, or copy the link.';

	/// en: 'Playback opens the provider’s player and may include its recommendations.'
	String get providerNotice => 'Playback opens the provider’s player and may include its recommendations.';

	/// en: 'Online'
	String get external => 'Online';

	/// en: 'In your library'
	String get library => 'In your library';

	/// en: 'Personal link'
	String get personal => 'Personal link';

	/// en: 'Language not specified'
	String get unknownLanguage => 'Language not specified';

	/// en: 'Show extras that may contain spoilers'
	String get spoilers => 'Show extras that may contain spoilers';

	/// en: 'Unwatched titles hide extras unless their spoiler status is verified.'
	String get spoilerHint => 'Unwatched titles hide extras unless their spoiler status is verified.';

	/// en: 'Discover verified online extras'
	String get externalEnabled => 'Discover verified online extras';

	/// en: 'Include reviewed filmmaking analysis'
	String get includeAnalysis => 'Include reviewed filmmaking analysis';

	/// en: 'Discovery server address'
	String get serviceUrl => 'Discovery server address';

	/// en: 'Discovery access token'
	String get serviceToken => 'Discovery access token';

	/// en: 'AI assistance'
	String get aiMode => 'AI assistance';

	/// en: 'Off'
	String get aiOff => 'Off';

	/// en: 'On this device'
	String get aiDevice => 'On this device';

	/// en: 'On my server'
	String get aiServer => 'On my server';

	/// en: 'Cloud'
	String get aiCloud => 'Cloud';

	/// en: 'AI server address'
	String get aiUrl => 'AI server address';

	/// en: 'Model name'
	String get aiModel => 'Model name';

	/// en: 'AI access token'
	String get aiToken => 'AI access token';

	/// en: 'AI receives your question and permitted transcript passages only when you search. Off keeps ordinary topic and transcript search available.'
	String get aiNotice => 'AI receives your question and permitted transcript passages only when you search. Off keeps ordinary topic and transcript search available.';

	/// en: 'On this device requires an installed OpenAI-compatible runtime on localhost.'
	String get deviceNotice => 'On this device requires an installed OpenAI-compatible runtime on localhost.';

	/// en: 'Save'
	String get save => 'Save';

	/// en: 'Cancel'
	String get cancel => 'Cancel';

	/// en: 'Check the server addresses and model name. Cloud requires HTTPS; device mode requires localhost.'
	String get invalidSettings => 'Check the server addresses and model name. Cloud requires HTTPS; device mode requires localhost.';

	/// en: 'Extras could not be updated. Your available library extras remain accessible.'
	String get failed => 'Extras could not be updated. Your available library extras remain accessible.';

	/// en: 'Some online sources are unavailable. Showing the available results.'
	String get partial => 'Some online sources are unavailable. Showing the available results.';

	/// en: 'Extra title'
	String get linkTitle => 'Extra title';

	/// en: 'YouTube or Vimeo link'
	String get linkUrl => 'YouTube or Vimeo link';

	/// en: 'Enter a title and a valid HTTPS YouTube or Vimeo video link.'
	String get invalidLink => 'Enter a title and a valid HTTPS YouTube or Vimeo video link.';

	/// en: 'Reset hidden extras and publishers'
	String get showHidden => 'Reset hidden extras and publishers';

	/// en: 'Clear discovery cache'
	String get clearCache => 'Clear discovery cache';

	/// en: 'Search transcript'
	String get transcript => 'Search transcript';

	/// en: 'Import SRT or VTT transcript'
	String get importTranscript => 'Import SRT or VTT transcript';

	/// en: 'Use a transcript you have permission to process. It stays in this profile; AI uses it only with your selected mode.'
	String get transcriptHint => 'Use a transcript you have permission to process. It stays in this profile; AI uses it only with your selected mode.';

	/// en: 'No searchable transcript is available.'
	String get noTranscript => 'No searchable transcript is available.';

	/// en: 'Transcript imported'
	String get transcriptImported => 'Transcript imported';

	/// en: 'The transcript could not be read or exceeds the size limit.'
	String get invalidTranscript => 'The transcript could not be read or exceeds the size limit.';

	/// en: 'Ordinary search is available; AI did not return supported evidence.'
	String get aiFallback => 'Ordinary search is available; AI did not return supported evidence.';

	/// en: 'Search'
	String get searchAction => 'Search';

	/// en: 'Opened'
	String get opened => 'Opened';

	/// en: 'Completed'
	String get completed => 'Completed';

	/// en: 'Mark completed'
	String get markCompleted => 'Mark completed';

	/// en: 'Resume extra'
	String get resume => 'Resume extra';

	/// en: 'Online extras are unavailable for this profile.'
	String get restricted => 'Online extras are unavailable for this profile.';

	late final Translations$bonusExtras$kind$en kind = Translations$bonusExtras$kind$en.internal(_root);

	/// en: 'Connect a discovery server in Extras settings to find verified online extras. Library extras work without one.'
	String get setupHint => 'Connect a discovery server in Extras settings to find verified online extras. Library extras work without one.';

	/// en: 'This extra is no longer available with your current settings.'
	String get playbackBlocked => 'This extra is no longer available with your current settings.';
}

// Path: musicExperience
class Translations$musicExperience$en {
	Translations$musicExperience$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Music discovery'
	String get title => 'Music discovery';

	/// en: 'Mix builder'
	String get mix => 'Mix builder';

	/// en: 'Sonic Adventure'
	String get adventure => 'Sonic Adventure';

	/// en: 'Sonically similar'
	String get related => 'Sonically similar';

	/// en: 'Seeds and waypoints'
	String get seeds => 'Seeds and waypoints';

	/// en: 'Find an artist, album or track'
	String get search => 'Find an artist, album or track';

	/// en: 'Preview'
	String get generate => 'Preview';

	/// en: 'Save recipe'
	String get saveRecipe => 'Save recipe';

	/// en: 'Saved recipes'
	String get saved => 'Saved recipes';

	/// en: 'Save playlist'
	String get savePlaylist => 'Save playlist';

	/// en: 'Name'
	String get name => 'Name';

	/// en: 'Track budget'
	String get trackLimit => 'Track budget';

	/// en: 'No matching music was returned. Sonic features require analysis on your server.'
	String get empty => 'No matching music was returned. Sonic features require analysis on your server.';

	/// en: 'Sonic analysis is not available from this server.'
	String get unsupported => 'Sonic analysis is not available from this server.';

	/// en: 'Keep playing similar music'
	String get continuation => 'Keep playing similar music';

	/// en: 'Play offline continuation'
	String get offlineContinuation => 'Play offline continuation';

	/// en: 'No additional playable completed downloads were found for this continuation.'
	String get offlineEmpty => 'No additional playable completed downloads were found for this continuation.';

	/// en: 'Shuffle albums'
	String get shuffleAlbums => 'Shuffle albums';

	/// en: 'Next album'
	String get nextAlbum => 'Next album';

	/// en: 'Driving view'
	String get driving => 'Driving view';

	/// en: 'Exit driving view'
	String get exitDriving => 'Exit driving view';

	/// en: 'Audio signal path'
	String get signalPath => 'Audio signal path';

	/// en: 'Source'
	String get source => 'Source';

	/// en: 'Downloaded audio'
	String get local => 'Downloaded audio';

	/// en: 'Server audio'
	String get network => 'Server audio';

	/// en: 'Playback engine'
	String get engine => 'Playback engine';

	/// en: 'Source codec'
	String get codec => 'Source codec';

	/// en: 'Source channels'
	String get channels => 'Source channels';

	/// en: 'Processing'
	String get processing => 'Processing';

	/// en: 'Normalization'
	String get normalization => 'Normalization';

	/// en: 'Equalizer'
	String get equalizer => 'Equalizer';

	/// en: 'Volume fades'
	String get fades => 'Volume fades';

	/// en: 'Hardware output format has not been measured.'
	String get outputUnknown => 'Hardware output format has not been measured.';

	/// en: 'Download preview'
	String get download => 'Download preview';

	/// en: 'Ready'
	String get ready => 'Ready';

	/// en: 'Remove'
	String get remove => 'Remove';

	/// en: 'Play preview'
	String get play => 'Play preview';

	/// en: 'Play next'
	String get next => 'Play next';

	/// en: 'Music request failed'
	String get error => 'Music request failed';

	/// en: 'On'
	String get on => 'On';

	/// en: 'Off'
	String get off => 'Off';

	/// en: 'Unknown'
	String get unknown => 'Unknown';

	/// en: 'Audio output disconnected. Playback paused.'
	String get routeLost => 'Audio output disconnected. Playback paused.';

	/// en: 'Open driving view when connected to a car'
	String get autoDriving => 'Open driving view when connected to a car';

	/// en: 'The car system controls whether the app can appear automatically.'
	String get routeHint => 'The car system controls whether the app can appear automatically.';

	/// en: 'Bluetooth driving outputs'
	String get bluetoothDriving => 'Bluetooth driving outputs';

	/// en: 'Choose connected Bluetooth outputs that automatically open driving view.'
	String get bluetoothDrivingHint => 'Choose connected Bluetooth outputs that automatically open driving view.';
}

// Path: musicTools
class Translations$musicTools$en {
	Translations$musicTools$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'No loudness data returned'
	String get loudnessMissing => 'No loudness data returned';

	/// en: 'Analysis request sent'
	String get loudnessRequested => 'Analysis request sent';

	/// en: 'This server version does not support analysis requests'
	String get loudnessUnsupported => 'This server version does not support analysis requests';

	/// en: 'Server playback history'
	String get serverHistory => 'Server playback history';

	/// en: 'Write NFC tag'
	String get nfcWrite => 'Write NFC tag';

	/// en: 'Scan NFC tag'
	String get nfcRead => 'Scan NFC tag';

	/// en: 'Hold a writable NFC tag near your phone.'
	String get nfcPrompt => 'Hold a writable NFC tag near your phone.';

	/// en: 'Estimated download budget (MiB; 0 = ∞)'
	String get storageBudget => 'Estimated download budget (MiB; 0 = ∞)';

	/// en: 'Transfer music to ${device}'
	String transferToDevice({required Object device}) => 'Transfer music to ${device}';

	/// en: 'Guest DJ'
	String get guestDj => 'Guest DJ';

	/// en: 'Listening charts'
	String get charts => 'Listening charts';

	/// en: 'Rediscover'
	String get rediscover => 'Rediscover';

	/// en: 'Music stations'
	String get stations => 'Music stations';

	/// en: 'Prompt playlist'
	String get prompt => 'Prompt playlist';

	/// en: 'Provider completion URL'
	String get provider => 'Provider completion URL';

	/// en: 'Model name'
	String get model => 'Model name';

	/// en: 'Send my prompt to this provider'
	String get consent => 'Send my prompt to this provider';

	/// en: 'Describe the music you want'
	String get promptHint => 'Describe the music you want';

	/// en: 'No music to show yet'
	String get noHistory => 'No music to show yet';

	/// en: 'Playback history for this profile'
	String get historyHint => 'Playback history for this profile';

	/// en: 'Days'
	String get days => 'Days';

	/// en: 'Keep whole albums together'
	String get albumBlocks => 'Keep whole albums together';

	/// en: 'Music'
	String get home => 'Music';

	/// en: 'Recently played'
	String get recent => 'Recently played';

	/// en: 'API key'
	String get apiKey => 'API key';

	/// en: 'N/A'
	String get missing => 'N/A';

	/// en: 'Minutes'
	String get minutes => 'Minutes';

	/// en: 'Filters'
	String get rules => 'Filters';

	/// en: 'Exclusive audio output'
	String get exclusiveOutput => 'Exclusive audio output';

	/// en: 'Preamp'
	String get preamp => 'Preamp';

	/// en: 'Saved on this device; waiting to sync'
	String get ratingPending => 'Saved on this device; waiting to sync';

	/// en: 'Lyrics timing offset'
	String get lyricsOffset => 'Lyrics timing offset';

	/// en: 'Album anniversaries'
	String get anniversaries => 'Album anniversaries';

	/// en: 'EQ for this output'
	String get outputPreset => 'EQ for this output';

	/// en: 'Automatically use this EQ when this output is selected.'
	String get outputPresetHint => 'Automatically use this EQ when this output is selected.';

	/// en: 'Headphone profiles are approximated for the ten-band EQ.'
	String get eqApproximation => 'Headphone profiles are approximated for the ten-band EQ.';

	/// en: 'AutoEq GraphicEQ'
	String get autoEqGraphicEq => 'AutoEq GraphicEQ';

	/// en: 'AutoEq'
	String get autoEq => 'AutoEq';

	/// en: 'AutoEq — Jaakko Pasanen'
	String get autoEqByJaakkoPasanen => 'AutoEq — Jaakko Pasanen';

	/// en: 'Pinned music'
	String get pins => 'Pinned music';

	/// en: 'Pin to Music Home'
	String get pinToHome => 'Pin to Music Home';

	/// en: 'Unpin'
	String get unpin => 'Unpin';

	/// en: 'Server analysis'
	String get serverAnalysis => 'Server analysis';

	/// en: 'Sonic analysis'
	String get sonicAnalysis => 'Sonic analysis';

	/// en: 'All eligible music libraries on this server. This does not change their analysis settings.'
	String get serverAnalysisScope => 'All eligible music libraries on this server. This does not change their analysis settings.';

	/// en: 'Server activities'
	String get serverActivities => 'Server activities';

	/// en: 'Playlist access'
	String get playlistSharing => 'Playlist access';

	/// en: 'Plex username or email'
	String get playlistRecipient => 'Plex username or email';

	/// en: 'Grant access to this playlist and its tracks. The recipient may need to accept an invitation.'
	String get playlistSharingHint => 'Grant access to this playlist and its tracks. The recipient may need to accept an invitation.';

	/// en: 'Could not request playlist access.'
	String get playlistSharingFailed => 'Could not request playlist access.';

	/// en: 'Plex accepted the access request.'
	String get playlistSharingAccepted => 'Plex accepted the access request.';

	/// en: 'Current access'
	String get playlistAccessList => 'Current access';

	/// en: 'No playlist access grants'
	String get playlistAccessNone => 'No playlist access grants';

	/// en: 'Filter type'
	String get filterType => 'Filter type';

	/// en: 'Peak'
	String get peak => 'Peak';

	/// en: 'Bass'
	String get bass => 'Bass';

	/// en: 'Treble'
	String get treble => 'Treble';

	/// en: 'Shared playlists'
	String get sharedPlaylists => 'Shared playlists';

	/// en: 'Plex sharing invitations'
	String get sharingInvitationsTitle => 'Plex sharing invitations';

	/// en: 'No pending invitations'
	String get noSharingInvitations => 'No pending invitations';

	/// en: 'Accept invitation'
	String get sharingInvitationAccept => 'Accept invitation';

	/// en: 'Decline invitation'
	String get sharingInvitationReject => 'Decline invitation';

	/// en: 'Your decision applies to every item in this invitation, including media outside this music library.'
	String get sharingInvitationHint => 'Your decision applies to every item in this invitation, including media outside this music library.';

	/// en: 'Accept the entire invitation from ${owner}?'
	String sharingAcceptConfirm({required Object owner}) => 'Accept the entire invitation from ${owner}?';

	/// en: 'Decline the entire invitation from ${owner}?'
	String sharingDeclineConfirm({required Object owner}) => 'Decline the entire invitation from ${owner}?';

	/// en: 'Tracks per path'
	String get pathTracks => 'Tracks per path';

	/// en: 'Maximum sonic distance'
	String get sonicDistance => 'Maximum sonic distance';

	/// en: 'Album Radio'
	String get albumRadio => 'Album Radio';

	/// en: 'Keep playing this station'
	String get continueStation => 'Keep playing this station';
}

// Path: musicDevices
class Translations$musicDevices$en {
	Translations$musicDevices$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Play on'
	String get playOn => 'Play on';

	/// en: 'This device'
	String get thisDevice => 'This device';

	/// en: 'Playing on ${device}'
	String playingOn({required Object device}) => 'Playing on ${device}';

	/// en: 'Remembered devices'
	String get remembered => 'Remembered devices';

	/// en: 'Forget device'
	String get forget => 'Forget device';

	/// en: 'Allow playback on this device'
	String get receive => 'Allow playback on this device';

	/// en: 'Keep Pleazyng open to receive music. Pair once using this code.'
	String get receiverHint => 'Keep Pleazyng open to receive music. Pair once using this code.';

	/// en: 'Could not move playback. Check that the device is awake, paired, and can access your music server.'
	String get moveFailed => 'Could not move playback. Check that the device is awake, paired, and can access your music server.';

	/// en: 'Connection interrupted. Reconnect to the selected device to check playback.'
	String get uncertain => 'Connection interrupted. Reconnect to the selected device to check playback.';

	/// en: 'Away from home'
	String get away => 'Away from home';

	/// en: 'Music relay URL'
	String get relay => 'Music relay URL';

	/// en: 'Enable this on the receiving device, then pair once on the same network. Keep Pleazyng open. The relay carries encrypted music controls and sees network addresses. Each player streams from its own media server.'
	String get relayHint => 'Enable this on the receiving device, then pair once on the same network. Keep Pleazyng open. The relay carries encrypted music controls and sees network addresses. Each player streams from its own media server.';

	/// en: 'Enter an HTTPS relay address.'
	String get relayInvalid => 'Enter an HTTPS relay address.';
}

// Path: bookmarkMigration
class Translations$bookmarkMigration$en {
	Translations$bookmarkMigration$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Bookmarks from an unidentified version'
	String get unassigned => 'Bookmarks from an unidentified version';

	/// en: 'Assign to this version'
	String get assignToVersion => 'Assign to this version';
}

// Path: appIcon.names
class Translations$appIcon$names$en {
	Translations$appIcon$names$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Midnight'
	String get midnight => 'Midnight';

	/// en: 'Ember'
	String get ember => 'Ember';

	/// en: 'Paper'
	String get paper => 'Paper';

	/// en: 'OLED'
	String get oled => 'OLED';

	/// en: 'Line'
	String get line => 'Line';

	/// en: 'Ocean'
	String get ocean => 'Ocean';

	/// en: 'Ultraviolet'
	String get ultraviolet => 'Ultraviolet';

	/// en: 'Matcha'
	String get matcha => 'Matcha';

	/// en: 'Sunset'
	String get sunset => 'Sunset';

	/// en: 'Gold'
	String get gold => 'Gold';

	/// en: 'Titanium'
	String get titanium => 'Titanium';

	/// en: 'Glass'
	String get glass => 'Glass';

	/// en: 'CRT'
	String get crt => 'CRT';

	/// en: 'VHS'
	String get vhs => 'VHS';

	/// en: 'Synthwave'
	String get synthwave => 'Synthwave';

	/// en: 'Pixel'
	String get pixel => 'Pixel';

	/// en: 'Neon'
	String get neon => 'Neon';

	/// en: 'Sticker'
	String get sticker => 'Sticker';

	/// en: 'Ticket'
	String get ticket => 'Ticket';

	/// en: 'Pop'
	String get pop => 'Pop';

	/// en: 'Strata'
	String get strata => 'Strata';

	/// en: 'Facet'
	String get facet => 'Facet';

	/// en: 'Tilde'
	String get tilde => 'Tilde';
}

// Path: common.ratingSource
class Translations$common$ratingSource$en {
	Translations$common$ratingSource$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Critics'
	String get critic => 'Critics';

	/// en: 'Audience'
	String get audience => 'Audience';

	/// en: 'IMDb'
	String get imdb => 'IMDb';

	/// en: 'TMDB'
	String get tmdb => 'TMDB';

	/// en: 'Rotten Tomatoes'
	String get rottenTomatoes => 'Rotten Tomatoes';

	/// en: 'Simkl'
	String get simkl => 'Simkl';

	/// en: 'MyAnimeList'
	String get mal => 'MyAnimeList';

	/// en: 'AniList'
	String get anilist => 'AniList';

	/// en: 'Trakt'
	String get trakt => 'Trakt';

	/// en: 'Rotten Tomatoes critics'
	String get rottenTomatoesCritic => 'Rotten Tomatoes critics';

	/// en: 'Rotten Tomatoes audience'
	String get rottenTomatoesAudience => 'Rotten Tomatoes audience';

	/// en: 'Metacritic'
	String get metacritic => 'Metacritic';

	/// en: 'Letterboxd'
	String get letterboxd => 'Letterboxd';
}

// Path: common.mediaKind
class Translations$common$mediaKind$en {
	Translations$common$mediaKind$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'Show'
	String get show => 'Show';

	/// en: 'Season'
	String get season => 'Season';

	/// en: 'Episode'
	String get episode => 'Episode';

	/// en: 'Artist'
	String get artist => 'Artist';

	/// en: 'Album'
	String get album => 'Album';

	/// en: 'Track'
	String get track => 'Track';

	/// en: 'Collection'
	String get collection => 'Collection';

	/// en: 'Playlist'
	String get playlist => 'Playlist';

	/// en: 'Clip'
	String get clip => 'Clip';

	/// en: 'Photo'
	String get photo => 'Photo';

	/// en: 'Folder'
	String get folder => 'Folder';

	/// en: 'Photo album'
	String get photoAlbum => 'Photo album';
}

// Path: settings.startupSectionOptions
class Translations$settings$startupSectionOptions$en {
	Translations$settings$startupSectionOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Open recommendations and items from connected discovery sources.'
	String get discover => 'Open recommendations and items from connected discovery sources.';

	/// en: 'Open your connected media libraries.'
	String get libraries => 'Open your connected media libraries.';

	/// en: 'Open Live TV when a server provides it; otherwise startup falls back to Home.'
	String get liveTv => 'Open Live TV when a server provides it; otherwise startup falls back to Home.';

	/// en: 'Open media search.'
	String get search => 'Open media search.';
}

// Path: themeEditor.slots
class Translations$themeEditor$slots$en {
	Translations$themeEditor$slots$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Background'
	String get bg => 'Background';

	/// en: 'Surface'
	String get surface => 'Surface';

	/// en: 'Outline'
	String get outline => 'Outline';

	/// en: 'Text'
	String get text => 'Text';

	/// en: 'Secondary text'
	String get textMuted => 'Secondary text';

	/// en: 'Accent'
	String get accent => 'Accent';
}

// Path: themeEditor.contrast
class Translations$themeEditor$contrast$en {
	Translations$themeEditor$contrast$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Text on background'
	String get textOnBg => 'Text on background';

	/// en: 'Text on surface'
	String get textOnSurface => 'Text on surface';

	/// en: 'Secondary text on background'
	String get textMutedOnBg => 'Secondary text on background';

	/// en: 'Secondary text on surface'
	String get textMutedOnSurface => 'Secondary text on surface';

	/// en: 'Accent on background'
	String get accentOnBg => 'Accent on background';

	/// en: 'Accent on surface'
	String get accentOnSurface => 'Accent on surface';

	/// en: 'Button label on accent'
	String get labelOnAccent => 'Button label on accent';
}

// Path: hotkeys.actions
class Translations$hotkeys$actions$en {
	Translations$hotkeys$actions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Play/Pause'
	String get playPause => 'Play/Pause';

	/// en: 'Volume Up'
	String get volumeUp => 'Volume Up';

	/// en: 'Volume Down'
	String get volumeDown => 'Volume Down';

	/// en: 'Seek Forward (${seconds}s)'
	String seekForward({required Object seconds}) => 'Seek Forward (${seconds}s)';

	/// en: 'Seek Backward (${seconds}s)'
	String seekBackward({required Object seconds}) => 'Seek Backward (${seconds}s)';

	/// en: 'Toggle Fullscreen'
	String get fullscreenToggle => 'Toggle Fullscreen';

	/// en: 'Toggle Mute'
	String get muteToggle => 'Toggle Mute';

	/// en: 'Toggle Subtitles'
	String get subtitleToggle => 'Toggle Subtitles';

	/// en: 'Next Audio Track'
	String get audioTrackNext => 'Next Audio Track';

	/// en: 'Next Subtitle Track'
	String get subtitleTrackNext => 'Next Subtitle Track';

	/// en: 'Next Chapter'
	String get chapterNext => 'Next Chapter';

	/// en: 'Previous Chapter'
	String get chapterPrevious => 'Previous Chapter';

	/// en: 'Next Episode'
	String get episodeNext => 'Next Episode';

	/// en: 'Previous Episode'
	String get episodePrevious => 'Previous Episode';

	/// en: 'Increase Speed'
	String get speedIncrease => 'Increase Speed';

	/// en: 'Decrease Speed'
	String get speedDecrease => 'Decrease Speed';

	/// en: 'Reset Speed'
	String get speedReset => 'Reset Speed';

	/// en: 'Zoom In'
	String get zoomIn => 'Zoom In';

	/// en: 'Zoom Out'
	String get zoomOut => 'Zoom Out';

	/// en: 'Reset Zoom'
	String get zoomReset => 'Reset Zoom';

	/// en: 'Seek to Next Subtitle'
	String get subSeekNext => 'Seek to Next Subtitle';

	/// en: 'Seek to Previous Subtitle'
	String get subSeekPrev => 'Seek to Previous Subtitle';

	/// en: 'Delay Subtitles'
	String get subtitleDelayIncrease => 'Delay Subtitles';

	/// en: 'Advance Subtitles'
	String get subtitleDelayDecrease => 'Advance Subtitles';

	/// en: 'Toggle Shaders'
	String get shaderToggle => 'Toggle Shaders';

	/// en: 'Skip Intro/Credits'
	String get skipMarker => 'Skip Intro/Credits';

	/// en: 'Take Screenshot'
	String get screenshot => 'Take Screenshot';

	/// en: 'Previous Frame'
	String get framePrevious => 'Previous Frame';

	/// en: 'Next Frame'
	String get frameNext => 'Next Frame';

	/// en: 'Reset Subtitle Timing'
	String get subtitleDelayReset => 'Reset Subtitle Timing';
}

// Path: videoControls.pipErrors
class Translations$videoControls$pipErrors$en {
	Translations$videoControls$pipErrors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Requires Android 8.0 or newer'
	String get androidVersion => 'Requires Android 8.0 or newer';

	/// en: 'Requires iOS 15.0 or newer'
	String get iosVersion => 'Requires iOS 15.0 or newer';

	/// en: 'Picture-in-picture is disabled. Enable it in system settings.'
	String get permissionDisabled => 'Picture-in-picture is disabled. Enable it in system settings.';

	/// en: 'Device doesn't support picture-in-picture mode'
	String get notSupported => 'Device doesn\'t support picture-in-picture mode';

	/// en: 'Failed to switch video output for picture-in-picture'
	String get voSwitchFailed => 'Failed to switch video output for picture-in-picture';

	/// en: 'Picture-in-picture failed to start'
	String get failed => 'Picture-in-picture failed to start';

	/// en: 'Picture-in-picture could not be prepared'
	String get prepareFailed => 'Picture-in-picture could not be prepared';

	/// en: 'An error occurred: ${error}'
	String unknown({required Object error}) => 'An error occurred: ${error}';
}

// Path: subtitlingStyling.assOverrideOptions
class Translations$subtitlingStyling$assOverrideOptions$en {
	Translations$subtitlingStyling$assOverrideOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Keep the fonts, colors, sizes, and placement authored in the subtitle file.'
	String get no => 'Keep the fonts, colors, sizes, and placement authored in the subtitle file.';

	/// en: 'Allow the player’s subtitle style settings to adjust ASS subtitles.'
	String get yes => 'Allow the player’s subtitle style settings to adjust ASS subtitles.';

	/// en: 'Apply player styling and scale embedded sizes to match the video dimensions.'
	String get scale => 'Apply player styling and scale embedded sizes to match the video dimensions.';

	/// en: 'Replace embedded ASS styles with the player’s subtitle style.'
	String get force => 'Replace embedded ASS styles with the player’s subtitle style.';

	/// en: 'Remove embedded ASS formatting and render the subtitle text plainly.'
	String get strip => 'Remove embedded ASS formatting and render the subtitle text plainly.';
}

// Path: subtitlingStyling.renderResolutionOptions
class Translations$subtitlingStyling$renderResolutionOptions$en {
	Translations$subtitlingStyling$renderResolutionOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Render at the full display surface resolution for the sharpest result.'
	String get screen => 'Render at the full display surface resolution for the sharpest result.';

	/// en: 'Render using the video resolution as the reference, which can reduce work on high-resolution displays.'
	String get video => 'Render using the video resolution as the reference, which can reduce work on high-resolution displays.';

	/// en: 'Render at 75% of the display surface resolution for a modest performance saving.'
	String get threeQuarter => 'Render at 75% of the display surface resolution for a modest performance saving.';

	/// en: 'Render at 50% of the display surface resolution to reduce work, with softer edges.'
	String get half => 'Render at 50% of the display surface resolution to reduce work, with softer edges.';

	/// en: 'Render at one-third of the display surface resolution to reduce work, with softer edges.'
	String get third => 'Render at one-third of the display surface resolution to reduce work, with softer edges.';

	/// en: 'Render at one-quarter of the display surface resolution to reduce work, with the softest result.'
	String get quarter => 'Render at one-quarter of the display surface resolution to reduce work, with the softest result.';
}

// Path: accountPreferences.groups
class Translations$accountPreferences$groups$en {
	Translations$accountPreferences$groups$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Audio & subtitles'
	String get audioAndSubtitles => 'Audio & subtitles';

	/// en: 'Library'
	String get libraryDisplay => 'Library';

	/// en: 'Personal media'
	String get personalMedia => 'Personal media';
}

// Path: accountPreferences.subtitleModes
class Translations$accountPreferences$subtitleModes$en {
	Translations$accountPreferences$subtitleModes$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Manually selected'
	String get none => 'Manually selected';

	/// en: 'Never turn subtitles on by itself.'
	String get noneDescription => 'Never turn subtitles on by itself.';

	/// en: 'Follow the track flags'
	String get defaultMode => 'Follow the track flags';

	/// en: 'Use the default and forced flags stored on each subtitle track.'
	String get defaultModeDescription => 'Use the default and forced flags stored on each subtitle track.';

	/// en: 'Always enabled'
	String get always => 'Always enabled';

	/// en: 'Turn on a subtitle track in the preferred language whenever one exists.'
	String get alwaysDescription => 'Turn on a subtitle track in the preferred language whenever one exists.';

	/// en: 'Only forced subtitles'
	String get onlyForced => 'Only forced subtitles';

	/// en: 'Load only the tracks marked as forced.'
	String get onlyForcedDescription => 'Load only the tracks marked as forced.';

	/// en: 'Shown with foreign audio'
	String get smart => 'Shown with foreign audio';

	/// en: 'Turn subtitles on only when the audio is in another language.'
	String get smartDescription => 'Turn subtitles on only when the audio is in another language.';
}

// Path: accountPreferences.subtitleAccessibilityOptions
class Translations$accountPreferences$subtitleAccessibilityOptions$en {
	Translations$accountPreferences$subtitleAccessibilityOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Prefer non-SDH subtitles'
	String get preferNonSdh => 'Prefer non-SDH subtitles';

	/// en: 'Prefer SDH subtitles'
	String get preferSdh => 'Prefer SDH subtitles';

	/// en: 'Only SDH subtitles'
	String get onlySdh => 'Only SDH subtitles';

	/// en: 'Only non-SDH subtitles'
	String get onlyNonSdh => 'Only non-SDH subtitles';

	/// en: 'Prefer standard subtitles when both standard and SDH versions are available.'
	String get preferNonSdhDescription => 'Prefer standard subtitles when both standard and SDH versions are available.';

	/// en: 'Prefer SDH subtitles when available, but allow standard subtitles as a fallback.'
	String get preferSdhDescription => 'Prefer SDH subtitles when available, but allow standard subtitles as a fallback.';

	/// en: 'Use SDH subtitles only; do not fall back to standard subtitles.'
	String get onlySdhDescription => 'Use SDH subtitles only; do not fall back to standard subtitles.';

	/// en: 'Use standard subtitles only; exclude SDH subtitles.'
	String get onlyNonSdhDescription => 'Use standard subtitles only; exclude SDH subtitles.';
}

// Path: accountPreferences.forcedSubtitleOptions
class Translations$accountPreferences$forcedSubtitleOptions$en {
	Translations$accountPreferences$forcedSubtitleOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Prefer non-forced subtitles'
	String get preferNonForced => 'Prefer non-forced subtitles';

	/// en: 'Prefer forced subtitles'
	String get preferForced => 'Prefer forced subtitles';

	/// en: 'Only forced subtitles'
	String get onlyForced => 'Only forced subtitles';

	/// en: 'Only non-forced subtitles'
	String get onlyNonForced => 'Only non-forced subtitles';

	/// en: 'Prefer regular subtitles, but allow forced tracks as a fallback.'
	String get preferNonForcedDescription => 'Prefer regular subtitles, but allow forced tracks as a fallback.';

	/// en: 'Prefer forced tracks when available, but allow regular subtitles as a fallback.'
	String get preferForcedDescription => 'Prefer forced tracks when available, but allow regular subtitles as a fallback.';

	/// en: 'Use only tracks marked as forced.'
	String get onlyForcedDescription => 'Use only tracks marked as forced.';

	/// en: 'Exclude tracks marked as forced.'
	String get onlyNonForcedDescription => 'Exclude tracks marked as forced.';
}

// Path: accountPreferences.watchedIndicatorOptions
class Translations$accountPreferences$watchedIndicatorOptions$en {
	Translations$accountPreferences$watchedIndicatorOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Never'
	String get none => 'Never';

	/// en: 'Movies and TV shows'
	String get moviesAndShows => 'Movies and TV shows';

	/// en: 'Movies only'
	String get movies => 'Movies only';

	/// en: 'TV shows only'
	String get shows => 'TV shows only';

	/// en: 'Do not show watched checkmarks.'
	String get noneDescription => 'Do not show watched checkmarks.';

	/// en: 'Show watched checkmarks for movies and TV shows.'
	String get moviesAndShowsDescription => 'Show watched checkmarks for movies and TV shows.';

	/// en: 'Show watched checkmarks for movies only.'
	String get moviesDescription => 'Show watched checkmarks for movies only.';

	/// en: 'Show watched checkmarks for TV shows only.'
	String get showsDescription => 'Show watched checkmarks for TV shows only.';
}

// Path: accountPreferences.mediaReviewsOptions
class Translations$accountPreferences$mediaReviewsOptions$en {
	Translations$accountPreferences$mediaReviewsOptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Users and critics'
	String get usersAndCritics => 'Users and critics';

	/// en: 'Users only'
	String get usersOnly => 'Users only';

	/// en: 'Critics only'
	String get criticsOnly => 'Critics only';

	/// en: 'Hidden'
	String get nobody => 'Hidden';

	/// en: 'Show both user ratings and critic ratings.'
	String get usersAndCriticsDescription => 'Show both user ratings and critic ratings.';

	/// en: 'Show ratings and reviews submitted by users.'
	String get usersOnlyDescription => 'Show ratings and reviews submitted by users.';

	/// en: 'Show critic ratings and reviews.'
	String get criticsOnlyDescription => 'Show critic ratings and reviews.';

	/// en: 'Hide ratings and reviews.'
	String get nobodyDescription => 'Hide ratings and reviews.';
}

// Path: discover.findNext
class Translations$discover$findNext$en {
	Translations$discover$findNext$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Find your next'
	String get title => 'Find your next';

	/// en: 'Find your next'
	String get open => 'Find your next';

	/// en: 'Any time'
	String get anyTime => 'Any time';

	/// en: 'How much time do you have?'
	String get timeAvailable => 'How much time do you have?';

	/// en: 'Choose the moment'
	String get filters => 'Choose the moment';

	/// en: 'Mood'
	String get mood => 'Mood';

	/// en: 'Mood filters use mood tags supplied by your media server; some picks do not have them.'
	String get moodMetadataHint => 'Mood filters use mood tags supplied by your media server; some picks do not have them.';

	/// en: 'Familiarity'
	String get familiarity => 'Familiarity';

	/// en: 'Any familiarity'
	String get familiarityAny => 'Any familiarity';

	/// en: 'New to me'
	String get newToMe => 'New to me';

	/// en: 'Already started'
	String get inProgress => 'Already started';

	/// en: 'Revisit'
	String get revisit => 'Revisit';

	/// en: 'Taste controls'
	String get tasteControls => 'Taste controls';

	/// en: 'Choose styles to bring forward or gently push back. Not now never changes these preferences.'
	String get tasteControlsHelp => 'Choose styles to bring forward or gently push back. Not now never changes these preferences.';

	/// en: 'Bring forward'
	String get preferMore => 'Bring forward';

	/// en: 'Show less'
	String get showLess => 'Show less';

	/// en: 'Hide this pick'
	String get hideFromDiscovery => 'Hide this pick';

	/// en: 'Hidden picks'
	String get hiddenPicks => 'Hidden picks';

	/// en: 'No hidden picks'
	String get noHiddenPicks => 'No hidden picks';

	/// en: 'Reset taste and hidden picks'
	String get resetTaste => 'Reset taste and hidden picks';

	/// en: 'Clear genre preferences and restore every hidden pick?'
	String get resetTasteConfirm => 'Clear genre preferences and restore every hidden pick?';

	/// en: 'Choose together'
	String get chooseTogether => 'Choose together';

	/// en: 'Make a shortlist decision together'
	String get voteSetup => 'Make a shortlist decision together';

	/// en: 'Each guest votes privately on this device. Completed ballots stay covered; no votes or guest identities are saved.'
	String get votePrivacy => 'Each guest votes privately on this device. Completed ballots stay covered; no votes or guest identities are saved.';

	/// en: 'How many guests?'
	String get guestCount => 'How many guests?';

	/// en: 'Start private voting'
	String get beginVoting => 'Start private voting';

	/// en: 'Guest ${guest} of ${count}'
	String guestProgress({required Object guest, required Object count}) => 'Guest ${guest} of ${count}';

	/// en: 'Maybe'
	String get maybe => 'Maybe';

	/// en: 'Not tonight'
	String get notTonight => 'Not tonight';

	/// en: 'Pass the device'
	String get passDevice => 'Pass the device';

	/// en: 'The previous guest’s choices are covered. Hand the device to the next guest when ready.'
	String get passDeviceHint => 'The previous guest’s choices are covered. Hand the device to the next guest when ready.';

	/// en: 'Ready for next guest'
	String get readyNextGuest => 'Ready for next guest';

	/// en: 'No shared pick yet'
	String get noSharedPick => 'No shared pick yet';

	/// en: 'Every pick received at least one “Not tonight” vote. Widen the shortlist and try again.'
	String get noSharedPickHint => 'Every pick received at least one “Not tonight” vote. Widen the shortlist and try again.';

	/// en: 'You found a shared pick'
	String get sharedPick => 'You found a shared pick';

	/// en: '${title} received the strongest shared approval.'
	String sharedPickHint({required Object title}) => '${title} received the strongest shared approval.';

	/// en: 'Put this pick on the deck'
	String get useSharedPick => 'Put this pick on the deck';

	/// en: 'Widen the shortlist'
	String get widenShortlist => 'Widen the shortlist';

	/// en: 'Choose picks to vote on'
	String get selectToVote => 'Choose picks to vote on';

	/// en: 'Start voting'
	String get startVote => 'Start voting';

	/// en: 'Choose between 2 and 12 picks.'
	String get voteLimit => 'Choose between 2 and 12 picks.';

	/// en: 'Availability'
	String get availability => 'Availability';

	/// en: 'Check again when opened'
	String get availabilityNotChecked => 'Check again when opened';

	/// en: 'Find a library catalog pick'
	String get libraryCatalog => 'Find a library catalog pick';

	/// en: 'Search Open Library by this title. A catalog match is not proof that your local library owns or can lend it.'
	String get libraryCatalogHint => 'Search Open Library by this title. A catalog match is not proof that your local library owns or can lend it.';

	/// en: 'Open Library'
	String get openLibraryName => 'Open Library';

	/// en: 'Catalog record · availability not checked'
	String get catalogOnly => 'Catalog record · availability not checked';

	/// en: 'Optional AI ranking'
	String get aiRanking => 'Optional AI ranking';

	/// en: 'An external or loopback OpenAI-compatible service may reorder up to 24 eligible picks. The ordinary deck stays usable if it is off or unavailable.'
	String get aiRankingHelp => 'An external or loopback OpenAI-compatible service may reorder up to 24 eligible picks. The ordinary deck stays usable if it is off or unavailable.';

	/// en: 'Service URL'
	String get aiEndpoint => 'Service URL';

	/// en: 'Model name'
	String get aiModel => 'Model name';

	/// en: 'API key (optional for local services)'
	String get aiApiKey => 'API key (optional for local services)';

	/// en: 'Enable AI ranking'
	String get aiEnabled => 'Enable AI ranking';

	/// en: 'Review AI ranking data'
	String get aiConsentTitle => 'Review AI ranking data';

	/// en: 'When enabled, the configured service receives up to 24 picks with temporary IDs, title, media type, genre tags, metadata mood tags and your selected moment filters for media, time, genre, mood and familiarity. It receives no server or source IDs, URLs, filenames, playback history, account data, notes, credentials or content. Results can only reorder picks already eligible on this device.'
	String get aiConsentBody => 'When enabled, the configured service receives up to 24 picks with temporary IDs, title, media type, genre tags, metadata mood tags and your selected moment filters for media, time, genre, mood and familiarity. It receives no server or source IDs, URLs, filenames, playback history, account data, notes, credentials or content. Results can only reorder picks already eligible on this device.';

	/// en: 'AI ranking settings saved'
	String get aiSaved => 'AI ranking settings saved';

	/// en: 'Enter a model and a valid HTTPS URL, or use HTTP on this device only.'
	String get aiInvalidConfig => 'Enter a model and a valid HTTPS URL, or use HTTP on this device only.';

	/// en: 'A key is saved securely'
	String get aiSavedKey => 'A key is saved securely';

	/// en: 'Remove saved API key'
	String get aiClearKey => 'Remove saved API key';

	/// en: 'AI ranking was unavailable. Your usual discovery order is still active.'
	String get aiError => 'AI ranking was unavailable. Your usual discovery order is still active.';

	/// en: 'Watch'
	String get watch => 'Watch';

	/// en: 'Listen'
	String get listen => 'Listen';

	/// en: 'Read'
	String get read => 'Read';

	/// en: 'Finish in ${duration}'
	String finishable({required Object duration}) => 'Finish in ${duration}';

	/// en: 'About ${duration}'
	String aboutDuration({required Object duration}) => 'About ${duration}';

	/// en: 'Next chapter · ${duration}'
	String nextUnit({required Object duration}) => 'Next chapter · ${duration}';

	/// en: '${duration} total'
	String totalDuration({required Object duration}) => '${duration} total';

	/// en: 'Timing varies'
	String get timingVaries => 'Timing varies';

	/// en: 'Not now'
	String get notNow => 'Not now';

	/// en: 'Saved picks'
	String get saved => 'Saved picks';

	/// en: 'Select picks to compare'
	String get selectToCompare => 'Select picks to compare';

	/// en: 'Compare up to three picks at a time.'
	String get compareLimit => 'Compare up to three picks at a time.';

	/// en: 'Choose at least two saved picks to compare.'
	String get compareNeedsTwo => 'Choose at least two saved picks to compare.';

	/// en: 'On this device'
	String get localOnly => 'On this device';

	/// en: 'Sync Saved picks across devices'
	String get syncSavedPicks => 'Sync Saved picks across devices';

	/// en: 'Optional. Shares saved titles and public catalog IDs using your existing encrypted sync code. Server IDs, source addresses, credentials, playback history and previews are never included.'
	String get syncSavedPicksHelp => 'Optional. Shares saved titles and public catalog IDs using your existing encrypted sync code. Server IDs, source addresses, credentials, playback history and previews are never included.';

	/// en: 'These devices changed this saved pick independently. Choose which saved state to keep.'
	String get savedPickConflict => 'These devices changed this saved pick independently. Choose which saved state to keep.';

	/// en: 'Use this version'
	String get useThisVersion => 'Use this version';

	/// en: 'Saved picks · ${count}'
	String savedCount({required Object count}) => 'Saved picks · ${count}';

	/// en: 'Undo'
	String get undo => 'Undo';

	/// en: 'Details'
	String get details => 'Details';

	/// en: 'Nothing to choose from yet'
	String get noPicks => 'Nothing to choose from yet';

	/// en: 'Connect a library or add a media source to get started.'
	String get noPicksHint => 'Connect a library or add a media source to get started.';

	/// en: 'Nothing fits this moment'
	String get noMatches => 'Nothing fits this moment';

	/// en: 'Try another format or give yourself more time.'
	String get noMatchesHint => 'Try another format or give yourself more time.';

	/// en: 'You’re all caught up'
	String get allDone => 'You’re all caught up';

	/// en: 'Start a fresh mix to see these choices again.'
	String get allDoneHint => 'Start a fresh mix to see these choices again.';

	/// en: 'Find another mix'
	String get refresh => 'Find another mix';

	/// en: 'From ${source}'
	String sourceReason({required Object source}) => 'From ${source}';

	/// en: 'From ${library}'
	String libraryReason({required Object library}) => 'From ${library}';

	/// en: 'From your library'
	String get ownedReason => 'From your library';

	/// en: 'On now'
	String get liveNow => 'On now';

	/// en: 'Watch live'
	String get watchLive => 'Watch live';

	/// en: 'Anything'
	String get filterAnything => 'Anything';

	/// en: 'Watch'
	String get filterWatch => 'Watch';

	/// en: 'Listen'
	String get filterListen => 'Listen';

	/// en: 'Read'
	String get filterRead => 'Read';

	/// en: '20 min'
	String get twentyMinutes => '20 min';

	/// en: '45 min'
	String get fortyFiveMinutes => '45 min';

	/// en: '90 min'
	String get ninetyMinutes => '90 min';

	/// en: 'Apply'
	String get apply => 'Apply';

	/// en: 'This choice is no longer available. Refresh to check again.'
	String get openFailed => 'This choice is no longer available. Refresh to check again.';

	/// en: 'Could not save that change. Try again.'
	String get changeFailed => 'Could not save that change. Try again.';

	/// en: 'Saved picks is full. Remove a pick to save another.'
	String get savedLimit => 'Saved picks is full. Remove a pick to save another.';

	/// en: 'Open a pick, save it for later, or skip it.'
	String get chooseHint => 'Open a pick, save it for later, or skip it.';

	/// en: 'How it works'
	String get howItWorks => 'How it works';

	/// en: 'Skip this pick for now. It stays in your library.'
	String get notNowHelp => 'Skip this pick for now. It stays in your library.';

	/// en: 'Keep it in Saved picks for this profile on this device. Saving does not download it.'
	String get saveHelp => 'Keep it in Saved picks for this profile on this device. Saving does not download it.';

	/// en: 'Select the cover for details. Use the main action to play, read or open the title.'
	String get openHelp => 'Select the cover for details. Use the main action to play, read or open the title.';

	/// en: 'Keyboard or remote: focus a button, then press Enter or Select. Undo restores your last choice.'
	String get controlsHelp => 'Keyboard or remote: focus a button, then press Enter or Select. Undo restores your last choice.';

	/// en: 'Loading artwork…'
	String get artworkLoading => 'Loading artwork…';

	/// en: 'Artwork unavailable'
	String get artworkUnavailable => 'Artwork unavailable';

	/// en: 'Saved to Saved picks'
	String get savedFeedback => 'Saved to Saved picks';

	/// en: 'Skipped for now'
	String get skippedFeedback => 'Skipped for now';

	/// en: 'Release to confirm'
	String get releaseToConfirm => 'Release to confirm';

	/// en: 'Cover focused: ← / → choose · Select opens details · ↑ / ↓ moves focus'
	String get remoteHint => 'Cover focused: ← / → choose · Select opens details · ↑ / ↓ moves focus';
}

// Path: discover.person
class Translations$discover$person$en {
	Translations$discover$person$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Born'
	String get born => 'Born';

	/// en: 'Died'
	String get died => 'Died';

	/// en: 'Birthplace'
	String get birthplace => 'Birthplace';

	/// en: '${date} (age ${age})'
	String dateWithAge({required Object date, required Object age}) => '${date} (age ${age})';

	/// en: '${date} (aged ${age})'
	String dateWithAgeAtDeath({required Object date, required Object age}) => '${date} (aged ${age})';
}

// Path: libraries.tabs
class Translations$libraries$tabs$en {
	Translations$libraries$tabs$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Recommended'
	String get recommended => 'Recommended';

	/// en: 'Browse'
	String get browse => 'Browse';

	/// en: 'Collections'
	String get collections => 'Collections';

	/// en: 'Genres'
	String get genres => 'Genres';

	/// en: 'Playlists'
	String get playlists => 'Playlists';
}

// Path: libraries.groupings
class Translations$libraries$groupings$en {
	Translations$libraries$groupings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Grouping'
	String get title => 'Grouping';

	/// en: 'All'
	String get all => 'All';

	/// en: 'Movies'
	String get movies => 'Movies';

	/// en: 'TV Shows'
	String get shows => 'TV Shows';

	/// en: 'Seasons'
	String get seasons => 'Seasons';

	/// en: 'Episodes'
	String get episodes => 'Episodes';

	/// en: 'Artists'
	String get artists => 'Artists';

	/// en: 'Albums'
	String get albums => 'Albums';

	/// en: 'Tracks'
	String get tracks => 'Tracks';

	/// en: 'Folders'
	String get folders => 'Folders';
}

// Path: libraries.filterCategories
class Translations$libraries$filterCategories$en {
	Translations$libraries$filterCategories$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Genre'
	String get genre => 'Genre';

	/// en: 'Year'
	String get year => 'Year';

	/// en: 'Content Rating'
	String get contentRating => 'Content Rating';

	/// en: 'Tag'
	String get tag => 'Tag';

	/// en: 'Unwatched'
	String get unwatched => 'Unwatched';

	/// en: 'Unplayed'
	String get unplayed => 'Unplayed';

	/// en: 'Favorites'
	String get favorites => 'Favorites';

	/// en: 'File Path'
	String get filePath => 'File Path';
}

// Path: libraries.sortLabels
class Translations$libraries$sortLabels$en {
	Translations$libraries$sortLabels$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Title'
	String get title => 'Title';

	/// en: 'Date Added'
	String get dateAdded => 'Date Added';

	/// en: 'Release Date'
	String get releaseDate => 'Release Date';

	/// en: 'Rating'
	String get rating => 'Rating';

	/// en: 'Community Rating'
	String get communityRating => 'Community Rating';

	/// en: 'Critic Rating'
	String get criticRating => 'Critic Rating';

	/// en: 'User Rating'
	String get userRating => 'User Rating';

	/// en: 'Date Played'
	String get datePlayed => 'Date Played';

	/// en: 'Play Count'
	String get playCount => 'Play Count';

	/// en: 'Production Year'
	String get productionYear => 'Production Year';

	/// en: 'Runtime'
	String get runtime => 'Runtime';

	/// en: 'Official Rating'
	String get officialRating => 'Official Rating';

	/// en: 'Premiere Date'
	String get premiereDate => 'Premiere Date';

	/// en: 'Start Date'
	String get startDate => 'Start Date';

	/// en: 'Air Time'
	String get airTime => 'Air Time';

	/// en: 'Studio'
	String get studio => 'Studio';

	/// en: 'Random'
	String get random => 'Random';

	/// en: 'Date Shared'
	String get dateShared => 'Date Shared';

	/// en: 'Latest Episode Air Date'
	String get latestEpisodeAirDate => 'Latest Episode Air Date';

	/// en: 'Last Episode Date Added'
	String get lastEpisodeDateAdded => 'Last Episode Date Added';

	/// en: 'Date Downloaded'
	String get dateDownloaded => 'Date Downloaded';

	/// en: 'Size'
	String get size => 'Size';

	/// en: 'Library'
	String get library => 'Library';
}

// Path: libraries.advancedFilters
class Translations$libraries$advancedFilters$en {
	Translations$libraries$advancedFilters$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Include'
	String get include => 'Include';

	/// en: 'Exclude'
	String get exclude => 'Exclude';

	/// en: 'Any'
	String get any => 'Any';

	/// en: 'Yes'
	String get yes => 'Yes';

	/// en: 'No'
	String get no => 'No';

	/// en: 'Not ${value}'
	String not({required Object value}) => 'Not ${value}';

	/// en: '${count} selected'
	String valueCount({required Object count}) => '${count} selected';

	/// en: '${count} excluded'
	String valueCountExcluded({required Object count}) => '${count} excluded';

	/// en: 'Search values'
	String get searchValues => 'Search values';

	/// en: 'No values'
	String get noValues => 'No values';

	/// en: 'Contains'
	String get matchContains => 'Contains';

	/// en: 'Does not contain'
	String get matchNotContains => 'Does not contain';

	/// en: 'Is'
	String get matchIs => 'Is';

	/// en: 'Is not'
	String get matchIsNot => 'Is not';

	/// en: 'Begins with'
	String get matchBeginsWith => 'Begins with';

	/// en: 'Ends with'
	String get matchEndsWith => 'Ends with';

	/// en: 'Type to match'
	String get textHint => 'Type to match';

	/// en: 'From'
	String get from => 'From';

	/// en: 'To'
	String get to => 'To';

	/// en: '${from} to ${to}'
	String range({required Object from, required Object to}) => '${from} to ${to}';

	/// en: '${value} and up'
	String atLeast({required Object value}) => '${value} and up';

	/// en: 'Up to ${value}'
	String atMost({required Object value}) => 'Up to ${value}';

	/// en: 'Last ${count} days'
	String dateLastDays({required Object count}) => 'Last ${count} days';

	/// en: 'Past year'
	String get dateLastYear => 'Past year';

	/// en: 'Older than ${count} days'
	String dateOlderThanDays({required Object count}) => 'Older than ${count} days';

	/// en: 'Older than a year'
	String get dateOlderThanYear => 'Older than a year';
}

// Path: libraries.selection
class Translations$libraries$selection$en {
	Translations$libraries$selection$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Select items'
	String get selectItems => 'Select items';

	/// en: '${count} selected'
	String selectedCount({required Object count}) => '${count} selected';

	/// en: 'Selection actions'
	String get actions => 'Selection actions';

	/// en: 'This changes all episodes in the selected shows and seasons.'
	String get confirmDescendants => 'This changes all episodes in the selected shows and seasons.';

	/// en: 'This also clears playback progress for the selected items.'
	String get confirmUnwatched => 'This also clears playback progress for the selected items.';

	/// en: 'Selected items: ${count}.'
	String confirmCount({required Object count}) => 'Selected items: ${count}.';

	/// en: 'Items updated: ${count}.'
	String completed({required Object count}) => 'Items updated: ${count}.';

	/// en: 'Updated ${succeeded}; failed ${failed}. Failed items remain selected.'
	String partialFailure({required Object succeeded, required Object failed}) => 'Updated ${succeeded}; failed ${failed}. Failed items remain selected.';
}

// Path: explore.mdblistShelves
class Translations$explore$mdblistShelves$en {
	Translations$explore$mdblistShelves$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Manage Explore shelves'
	String get manage => 'Manage Explore shelves';

	/// en: 'Choose and arrange lists from your MDBList account'
	String get manageDescription => 'Choose and arrange lists from your MDBList account';

	/// en: 'Choose public movie and TV lists from your MDBList account. Create or copy lists on MDBList, then refresh.'
	String get description => 'Choose public movie and TV lists from your MDBList account. Create or copy lists on MDBList, then refresh.';

	/// en: 'Selected shelves'
	String get selected => 'Selected shelves';

	/// en: 'Available account lists'
	String get available => 'Available account lists';

	/// en: 'No public movie or TV lists returned. Create or copy a list on MDBList, then refresh.'
	String get noLists => 'No public movie or TV lists returned. Create or copy a list on MDBList, then refresh.';

	/// en: 'Shelf display name'
	String get displayName => 'Shelf display name';

	/// en: 'Leave blank to use the source list name.'
	String get nameHint => 'Leave blank to use the source list name.';

	/// en: 'Add shelf'
	String get add => 'Add shelf';

	/// en: 'Save shelves'
	String get save => 'Save shelves';

	/// en: 'Move ${title} up'
	String moveUp({required Object title}) => 'Move ${title} up';

	/// en: 'Move ${title} down'
	String moveDown({required Object title}) => 'Move ${title} down';

	/// en: 'This list is unavailable. Retry or remove its shelf in settings.'
	String get unavailable => 'This list is unavailable. Retry or remove its shelf in settings.';

	/// en: 'MDBList request limit reached. Please retry later.'
	String get rateLimited => 'MDBList request limit reached. Please retry later.';

	/// en: 'Could not load shelves. Check your connection and retry.'
	String get loadFailed => 'Could not load shelves. Check your connection and retry.';

	/// en: 'Could not save shelves. Please retry.'
	String get saveFailed => 'Could not save shelves. Please retry.';

	/// en: 'The account or profile changed. Reopen these settings.'
	String get accountChanged => 'The account or profile changed. Reopen these settings.';

	/// en: 'Saved shelves could not be read. Select your lists again to replace these settings.'
	String get settingsUnreadable => 'Saved shelves could not be read. Select your lists again to replace these settings.';
}

// Path: explore.rows
class Translations$explore$rows$en {
	Translations$explore$rows$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Watchlist'
	String get watchlist => 'Watchlist';

	/// en: 'Recommended Movies'
	String get recommendedMovies => 'Recommended Movies';

	/// en: 'Recommended Shows'
	String get recommendedShows => 'Recommended Shows';

	/// en: 'Trending Movies'
	String get trendingMovies => 'Trending Movies';

	/// en: 'Trending Shows'
	String get trendingShows => 'Trending Shows';

	/// en: 'Popular Movies'
	String get popularMovies => 'Popular Movies';

	/// en: 'Popular Shows'
	String get popularShows => 'Popular Shows';

	/// en: 'Trending Anime'
	String get trendingAnime => 'Trending Anime';

	/// en: 'Suggested Anime'
	String get suggestedAnime => 'Suggested Anime';

	/// en: 'Top Airing Anime'
	String get airingAnime => 'Top Airing Anime';

	/// en: 'Most Popular Anime'
	String get popularAnime => 'Most Popular Anime';

	/// en: 'Trending'
	String get trending => 'Trending';

	/// en: 'Upcoming Movies'
	String get upcomingMovies => 'Upcoming Movies';

	/// en: 'Upcoming Shows'
	String get upcomingShows => 'Upcoming Shows';
}

// Path: explore.status
class Translations$explore$status$en {
	Translations$explore$status$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Airing'
	String get airing => 'Airing';

	/// en: 'Ended'
	String get ended => 'Ended';

	/// en: 'Canceled'
	String get canceled => 'Canceled';

	/// en: 'Upcoming'
	String get upcoming => 'Upcoming';
}

// Path: explore.badge
class Translations$explore$badge$en {
	Translations$explore$badge$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '#${n} popular'
	String rankPopular({required Object n}) => '#${n} popular';

	/// en: '#${n} airing'
	String rankAiring({required Object n}) => '#${n} airing';

	/// en: '#${n} rated'
	String rankRated({required Object n}) => '#${n} rated';

	/// en: '#${n} trending'
	String rankTrending({required Object n}) => '#${n} trending';

	/// en: '#${n} in ${season}'
	String rankSeasonal({required Object n, required Object season}) => '#${n} in ${season}';

	/// en: '${n} watching'
	String watchingNow({required Object n}) => '${n} watching';

	/// en: 'Available'
	String get available => 'Available';

	/// en: 'Partly available'
	String get partiallyAvailable => 'Partly available';

	/// en: '4K available'
	String get availableIn4k => '4K available';

	/// en: 'Requested'
	String get requested => 'Requested';

	/// en: 'Pending approval'
	String get pendingApproval => 'Pending approval';

	/// en: 'Processing'
	String get processing => 'Processing';

	/// en: 'Declined'
	String get declined => 'Declined';

	/// en: 'Request failed'
	String get requestFailed => 'Request failed';

	/// en: '4K requested'
	String get requested4k => '4K requested';

	/// en: '${available}/${total} seasons'
	String seasonsAvailable({required Object available, required Object total}) => '${available}/${total} seasons';

	/// en: 'Ep ${episode} in ${duration}'
	String nextEpisodeIn({required Object episode, required Object duration}) => 'Ep ${episode} in ${duration}';

	/// en: 'Next in ${duration}'
	String nextAiringIn({required Object duration}) => 'Next in ${duration}';

	/// en: '${n} eps'
	String episodesShort({required Object n}) => '${n} eps';

	/// en: '${n} min/ep'
	String minutesPerEpisode({required Object n}) => '${n} min/ep';

	/// en: '18+'
	String get adult => '18+';
}

// Path: explore.stats
class Translations$explore$stats$en {
	Translations$explore$stats$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '${n} listed'
	String listed({required Object n}) => '${n} listed';

	/// en: '${n} watched today'
	String viewersDay({required Object n}) => '${n} watched today';

	/// en: '${n} watched this week'
	String viewersWeek({required Object n}) => '${n} watched this week';

	/// en: '${n} watched this month'
	String viewersMonth({required Object n}) => '${n} watched this month';

	/// en: '${n} watched this year'
	String viewersYear({required Object n}) => '${n} watched this year';

	/// en: '${n} viewers'
	String viewersAllTime({required Object n}) => '${n} viewers';

	/// en: '${n} planning to watch'
	String planning({required Object n}) => '${n} planning to watch';

	/// en: '${n} favorites'
	String favorited({required Object n}) => '${n} favorites';

	/// en: '${percent} dropped it'
	String dropRate({required Object percent}) => '${percent} dropped it';

	/// en: '(one) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} comment} (other) {${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} comments}'
	String comments({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} comment',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} comments',
	);

	/// en: '${n} votes'
	String votes({required Object n}) => '${n} votes';

	/// en: '${n} watching it'
	String watching({required Object n}) => '${n} watching it';

	/// en: '${n} completed'
	String completed({required Object n}) => '${n} completed';

	/// en: '${n} on hold'
	String onHold({required Object n}) => '${n} on hold';

	/// en: '${n} dropped'
	String dropped({required Object n}) => '${n} dropped';
}

// Path: explore.season
class Translations$explore$season$en {
	Translations$explore$season$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Winter'
	String get winter => 'Winter';

	/// en: 'Spring'
	String get spring => 'Spring';

	/// en: 'Summer'
	String get summer => 'Summer';

	/// en: 'Fall'
	String get fall => 'Fall';

	/// en: '${season} ${year}'
	String withYear({required Object season, required Object year}) => '${season} ${year}';
}

// Path: explore.format
class Translations$explore$format$en {
	Translations$explore$format$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'TV'
	String get tv => 'TV';

	/// en: 'TV Short'
	String get tvShort => 'TV Short';

	/// en: 'Movie'
	String get movie => 'Movie';

	/// en: 'Special'
	String get special => 'Special';

	/// en: 'OVA'
	String get ova => 'OVA';

	/// en: 'ONA'
	String get ona => 'ONA';

	/// en: 'Music'
	String get music => 'Music';

	/// en: 'Other'
	String get other => 'Other';
}

// Path: explore.sourceMaterial
class Translations$explore$sourceMaterial$en {
	Translations$explore$sourceMaterial$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Original'
	String get original => 'Original';

	/// en: 'Manga'
	String get manga => 'Manga';

	/// en: 'Light novel'
	String get lightNovel => 'Light novel';

	/// en: 'Novel'
	String get novel => 'Novel';

	/// en: 'Visual novel'
	String get visualNovel => 'Visual novel';

	/// en: 'Game'
	String get game => 'Game';

	/// en: 'Web comic'
	String get webComic => 'Web comic';

	/// en: 'Music'
	String get musicRelease => 'Music';

	/// en: 'Other'
	String get otherMedia => 'Other';
}

// Path: explore.creditRole
class Translations$explore$creditRole$en {
	Translations$explore$creditRole$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Actor'
	String get actor => 'Actor';

	/// en: 'Director'
	String get director => 'Director';

	/// en: 'Writer'
	String get writer => 'Writer';

	/// en: 'Producer'
	String get producer => 'Producer';

	/// en: 'Creator'
	String get creator => 'Creator';

	/// en: 'Composer'
	String get composer => 'Composer';
}

// Path: explore.relation
class Translations$explore$relation$en {
	Translations$explore$relation$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Prequel'
	String get prequel => 'Prequel';

	/// en: 'Sequel'
	String get sequel => 'Sequel';

	/// en: 'Side story'
	String get sideStory => 'Side story';

	/// en: 'Spin-off'
	String get spinOff => 'Spin-off';

	/// en: 'Alternative version'
	String get alternativeVersion => 'Alternative version';

	/// en: 'Summary'
	String get summary => 'Summary';

	/// en: 'Parent story'
	String get parentStory => 'Parent story';

	/// en: 'Adaptation'
	String get adaptation => 'Adaptation';

	/// en: 'Related'
	String get other => 'Related';
}

// Path: explore.detail
class Translations$explore$detail$en {
	Translations$explore$detail$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Original title'
	String get originalTitle => 'Original title';

	/// en: 'Also known as'
	String get alsoKnownAs => 'Also known as';

	/// en: 'Studios'
	String get studios => 'Studios';

	/// en: 'Country'
	String get country => 'Country';

	/// en: 'Language'
	String get language => 'Language';

	/// en: 'Released'
	String get released => 'Released';

	/// en: 'On disc'
	String get physicalRelease => 'On disc';

	/// en: 'Ended'
	String get ended => 'Ended';

	/// en: 'Added ${date}'
	String addedOn({required Object date}) => 'Added ${date}';

	/// en: 'Your rating'
	String get yourRating => 'Your rating';

	/// en: 'Budget'
	String get budget => 'Budget';

	/// en: 'Box office'
	String get revenue => 'Box office';

	/// en: 'Age guidance'
	String get contentAdvisory => 'Age guidance';

	/// en: 'Tags'
	String get tags => 'Tags';

	/// en: 'Show spoiler tags'
	String get revealSpoilerTags => 'Show spoiler tags';

	/// en: 'Links'
	String get links => 'Links';

	/// en: 'Watch on'
	String get watchOn => 'Watch on';

	/// en: 'Watch trailer'
	String get watchTrailer => 'Watch trailer';

	/// en: 'Open on ${site}'
	String openOn({required Object site}) => 'Open on ${site}';

	/// en: 'Couldn't open the trailer on this device'
	String get trailerUnavailable => 'Couldn\'t open the trailer on this device';

	/// en: 'Couldn't open this link on this device'
	String get linkUnavailable => 'Couldn\'t open this link on this device';

	/// en: 'Crew'
	String get crew => 'Crew';

	/// en: 'Ratings'
	String get ratings => 'Ratings';

	/// en: 'Schedule'
	String get schedule => 'Schedule';

	/// en: '(one) {Recommended by ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} user} (other) {Recommended by ${n: NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName)} users}'
	String recommendedByUsers({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('en'))(n,
		one: 'Recommended by ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} user',
		other: 'Recommended by ${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} users',
	);

	/// en: 'Recommended by ${who}'
	String recommendedBy({required Object who}) => 'Recommended by ${who}';

	/// en: 'Favorited by ${who}'
	String favoritedBy({required Object who}) => 'Favorited by ${who}';

	/// en: '${n} not aired yet'
	String unairedEpisodes({required Object n}) => '${n} not aired yet';

	/// en: 'Recommended by ${percent} of viewers'
	String recommendedByPercent({required Object percent}) => 'Recommended by ${percent} of viewers';

	/// en: 'Related titles'
	String get relatedTitles => 'Related titles';

	/// en: 'Background'
	String get background => 'Background';
}

// Path: liveTv.recordSettings
class Translations$liveTv$recordSettings$en {
	Translations$liveTv$recordSettings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Start early (seconds)'
	String get startEarly => 'Start early (seconds)';

	/// en: 'End late (seconds)'
	String get endLate => 'End late (seconds)';

	/// en: 'Only new episodes'
	String get newOnly => 'Only new episodes';

	/// en: 'Record on any channel'
	String get anyChannel => 'Record on any channel';

	/// en: 'Record at any time'
	String get anyTime => 'Record at any time';

	/// en: 'Skip episodes already in the library'
	String get skipInLibrary => 'Skip episodes already in the library';

	/// en: 'Episodes to keep'
	String get keepUpTo => 'Episodes to keep';

	/// en: '0 keeps every episode'
	String get keepUpToHint => '0 keeps every episode';
}

// Path: music.discography
class Translations$music$discography$en {
	Translations$music$discography$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Singles & EPs'
	String get singlesAndEps => 'Singles & EPs';

	/// en: 'Live'
	String get live => 'Live';

	/// en: 'Compilations'
	String get compilations => 'Compilations';
}

// Path: watchTogether.notices
class Translations$watchTogether$notices$en {
	Translations$watchTogether$notices$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: '${name} pressed play'
	String pressedPlay({required Object name}) => '${name} pressed play';

	/// en: 'Playback started'
	String get playbackStarted => 'Playback started';

	/// en: '${name} paused'
	String paused({required Object name}) => '${name} paused';

	/// en: 'Playback paused'
	String get playbackPaused => 'Playback paused';

	/// en: '${name} jumped to ${position}'
	String jumpedTo({required Object name, required Object position}) => '${name} jumped to ${position}';

	/// en: 'Jumped to ${position}'
	String roomJumpedTo({required Object position}) => 'Jumped to ${position}';

	/// en: '${name} set the speed to ${speed}'
	String changedSpeed({required Object name, required Object speed}) => '${name} set the speed to ${speed}';

	/// en: 'Speed set to ${speed}'
	String speedChanged({required Object speed}) => 'Speed set to ${speed}';

	/// en: '${name} started ${title}'
	String startedMedia({required Object name, required Object title}) => '${name} started ${title}';

	/// en: 'Now playing ${title}'
	String mediaStarted({required Object title}) => 'Now playing ${title}';

	/// en: '${name} stopped the video'
	String stoppedMedia({required Object name}) => '${name} stopped the video';

	/// en: 'The video stopped'
	String get mediaStopped => 'The video stopped';

	/// en: 'Waiting for ${name}...'
	String waitingFor({required Object name}) => 'Waiting for ${name}...';

	/// en: 'Waiting for someone to catch up...'
	String get waitingForSomeone => 'Waiting for someone to catch up...';

	/// en: 'Finished'
	String get finished => 'Finished';

	/// en: '${name} is now the host'
	String hostChangedTo({required Object name}) => '${name} is now the host';

	/// en: 'You are now the host'
	String get youAreNowHost => 'You are now the host';

	/// en: '${name} joined'
	String joined({required Object name}) => '${name} joined';

	/// en: '${name} left'
	String left({required Object name}) => '${name} left';

	/// en: 'Only the host can control playback'
	String get controlRefused => 'Only the host can control playback';

	/// en: 'Some servers couldn't be searched for the room's video'
	String get searchFailed => 'Some servers couldn\'t be searched for the room\'s video';

	/// en: 'Press play to start'
	String get playBlocked => 'Press play to start';

	/// en: 'Couldn't share this video with the room'
	String get shareFailed => 'Couldn\'t share this video with the room';

	/// en: 'Downloads aren't shared with the room while their server is offline'
	String get downloadNotShared => 'Downloads aren\'t shared with the room while their server is offline';

	/// en: 'Couldn't open the room's video'
	String get openFailed => 'Couldn\'t open the room\'s video';
}

// Path: watchTogether.ended
class Translations$watchTogether$ended$en {
	Translations$watchTogether$ended$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'The host ended the room'
	String get ended => 'The host ended the room';

	/// en: 'You were removed from the room'
	String get kicked => 'You were removed from the room';

	/// en: 'The room expired'
	String get expired => 'The room expired';

	/// en: 'You joined this room on another device'
	String get replaced => 'You joined this room on another device';

	/// en: 'Lost the connection to the room'
	String get lost => 'Lost the connection to the room';
}

// Path: watchTogether.errors
class Translations$watchTogether$errors$en {
	Translations$watchTogether$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'That isn't a room code. Codes have 6 letters and digits, without 0, 1, I, L or O.'
	String get invalidCode => 'That isn\'t a room code. Codes have 6 letters and digits, without 0, 1, I, L or O.';

	/// en: 'No room has that code. It may have ended.'
	String get roomNotFound => 'No room has that code. It may have ended.';

	/// en: 'That room is full.'
	String get roomFull => 'That room is full.';

	/// en: 'The host locked that room.'
	String get roomLocked => 'The host locked that room.';

	/// en: 'Watch Together is busy right now. Try again later.'
	String get relayFull => 'Watch Together is busy right now. Try again later.';

	/// en: 'Couldn't reach the Watch Together relay. Check your connection.'
	String get unreachable => 'Couldn\'t reach the Watch Together relay. Check your connection.';

	/// en: 'Too many attempts. Wait a moment and try again.'
	String get rateLimited => 'Too many attempts. Wait a moment and try again.';

	/// en: 'This version of Pleazyng can't use the relay. Update the app.'
	String get clientBlocked => 'This version of Pleazyng can\'t use the relay. Update the app.';

	/// en: 'Only the host can do that.'
	String get forbidden => 'Only the host can do that.';

	/// en: 'You're not in a room.'
	String get notInRoom => 'You\'re not in a room.';

	/// en: 'You're already in a room.'
	String get alreadyInRoom => 'You\'re already in a room.';

	/// en: 'Couldn't rejoin the room.'
	String get resumeFailed => 'Couldn\'t rejoin the room.';

	/// en: 'The relay doesn't support this.'
	String get unsupported => 'The relay doesn\'t support this.';

	/// en: 'Something went wrong. Try again.'
	String get generic => 'Something went wrong. Try again.';
}

// Path: downloads.backgroundWarning
class Translations$downloads$backgroundWarning$en {
	Translations$downloads$backgroundWarning$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Downloads will stop when you leave the app'
	String get bannerBlocked => 'Downloads will stop when you leave the app';

	/// en: 'Background downloads may be limited'
	String get bannerDegraded => 'Background downloads may be limited';

	/// en: 'Details'
	String get bannerAction => 'Details';

	/// en: 'Background downloads are blocked'
	String get sheetTitle => 'Background downloads are blocked';

	/// en: 'Background downloads may be limited'
	String get sheetTitleDegraded => 'Background downloads may be limited';

	/// en: 'Android is preventing Pleazyng from downloading reliably in the background.'
	String get sheetIntro => 'Android is preventing Pleazyng from downloading reliably in the background.';

	/// en: 'Your device is limiting when Pleazyng can download in the background.'
	String get sheetIntroDegraded => 'Your device is limiting when Pleazyng can download in the background.';

	/// en: 'Pleazyng's background usage is restricted. Set its battery or background usage to "Unrestricted".'
	String get reasonBackgroundRestricted => 'Pleazyng\'s background usage is restricted. Set its battery or background usage to "Unrestricted".';

	/// en: 'Android has put Pleazyng in a restricted standby state. Set its battery usage to "Unrestricted".'
	String get reasonStandbyRestricted => 'Android has put Pleazyng in a restricted standby state. Set its battery usage to "Unrestricted".';

	/// en: 'Download notifications are turned off, so progress and controls may be unavailable.'
	String get reasonDownloadChannelBlocked => 'Download notifications are turned off, so progress and controls may be unavailable.';

	/// en: 'Notifications are turned off. On Android 13 or newer, they are required for long background downloads.'
	String get reasonNotificationsDisabled => 'Notifications are turned off. On Android 13 or newer, they are required for long background downloads.';

	/// en: 'Data Saver is on, which blocks background downloads on mobile data. Downloads should still run on Wi-Fi.'
	String get reasonDataSaver => 'Data Saver is on, which blocks background downloads on mobile data. Downloads should still run on Wi-Fi.';

	/// en: 'Downloads repeatedly stopped while Pleazyng was in the background. Check Pleazyng's battery or background usage settings.'
	String get reasonOemUnknown => 'Downloads repeatedly stopped while Pleazyng was in the background. Check Pleazyng\'s battery or background usage settings.';

	/// en: 'Open settings'
	String get openSettings => 'Open settings';

	/// en: 'Device-specific help'
	String get stillNotWorking => 'Device-specific help';

	/// en: 'See steps for your device, or send a log from Settings › View Logs if the issue continues.'
	String get stillNotWorkingDescription => 'See steps for your device, or send a log from Settings › View Logs if the issue continues.';

	/// en: 'Downloads may not finish'
	String get dialogTitle => 'Downloads may not finish';

	/// en: 'Download anyway'
	String get dialogDownloadAnyway => 'Download anyway';

	/// en: 'Fix this first'
	String get dialogFixFirst => 'Fix this first';

	/// en: 'Background downloads'
	String get statusTile => 'Background downloads';

	/// en: 'Allowed to run in the background'
	String get statusOk => 'Allowed to run in the background';

	/// en: 'Blocked by system settings'
	String get statusBlocked => 'Blocked by system settings';

	/// en: 'Limited by system settings'
	String get statusDegraded => 'Limited by system settings';

	/// en: 'Not checked yet'
	String get statusUnknown => 'Not checked yet';

	/// en: 'Couldn't open system settings on this device'
	String get settingsUnavailable => 'Couldn\'t open system settings on this device';

	/// en: 'Couldn't open dontkillmyapp.com on this device'
	String get linkUnavailable => 'Couldn\'t open dontkillmyapp.com on this device';
}

// Path: downloads.groupings
class Translations$downloads$groupings$en {
	Translations$downloads$groupings$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Library'
	String get library => 'Library';

	/// en: 'Collections'
	String get collections => 'Collections';
}

// Path: companionRemote.session
class Translations$companionRemote$session$en {
	Translations$companionRemote$session$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Starting remote server...'
	String get startingServer => 'Starting remote server...';

	/// en: 'Host Address'
	String get hostAddress => 'Host Address';

	/// en: 'Connected'
	String get connected => 'Connected';

	/// en: 'Remote server active'
	String get serverRunning => 'Remote server active';

	/// en: 'Remote server stopped'
	String get serverStopped => 'Remote server stopped';

	/// en: 'Mobile devices on your network can connect to this app'
	String get serverRunningDescription => 'Mobile devices on your network can connect to this app';

	/// en: 'Start the server to allow mobile devices to connect'
	String get serverStoppedDescription => 'Start the server to allow mobile devices to connect';

	/// en: 'Use your mobile device to control this app'
	String get usePhoneToControl => 'Use your mobile device to control this app';

	/// en: 'Start Server'
	String get startServer => 'Start Server';

	/// en: 'Stop Server'
	String get stopServer => 'Stop Server';

	/// en: 'Minimize'
	String get minimize => 'Minimize';

	/// en: 'Manual connection address:'
	String get manualAddressHint => 'Manual connection address:';
}

// Path: companionRemote.pairing
class Translations$companionRemote$pairing$en {
	Translations$companionRemote$pairing$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Pleazyng devices with the same Plex account appear here'
	String get discoveryDescription => 'Pleazyng devices with the same Plex account appear here';

	/// en: '192.168.1.100:48632'
	String get hostAddressHint => '192.168.1.100:48632';

	/// en: 'Connecting...'
	String get connecting => 'Connecting...';

	/// en: 'Looking for devices...'
	String get searchingForDevices => 'Looking for devices...';

	/// en: 'No devices found on your network'
	String get noDevicesFound => 'No devices found on your network';

	/// en: 'Open Pleazyng on desktop and use the same Wi-Fi'
	String get noDevicesHint => 'Open Pleazyng on desktop and use the same Wi-Fi';

	/// en: 'Available Devices'
	String get availableDevices => 'Available Devices';

	/// en: 'Manual Connection'
	String get manualConnection => 'Manual Connection';

	/// en: 'Couldn't start secure connection. Sign in to Plex first.'
	String get cryptoInitFailed => 'Couldn\'t start secure connection. Sign in to Plex first.';

	/// en: 'Please enter host address'
	String get validationHostRequired => 'Please enter host address';

	/// en: 'Format must be IP:port (e.g., 192.168.1.100:48632)'
	String get validationHostFormat => 'Format must be IP:port (e.g., 192.168.1.100:48632)';

	/// en: 'Connection timed out. Use the same network on both devices.'
	String get connectionTimedOut => 'Connection timed out. Use the same network on both devices.';

	/// en: 'Device not found. Make sure Pleazyng is running on the host.'
	String get sessionNotFound => 'Device not found. Make sure Pleazyng is running on the host.';

	/// en: 'Authentication failed. Both devices need the same Plex account.'
	String get authFailed => 'Authentication failed. Both devices need the same Plex account.';

	/// en: 'Failed to connect: ${error}'
	String failedToConnect({required Object error}) => 'Failed to connect: ${error}';

	/// en: 'Pairing code'
	String get codeTitle => 'Pairing code';

	/// en: 'Enter the code shown in Companion Remote on the host device. Both devices must use a version that supports secure pairing.'
	String get codeDescription => 'Enter the code shown in Companion Remote on the host device. Both devices must use a version that supports secure pairing.';

	/// en: 'Enter all 32 letters and numbers from the host code.'
	String get codeInvalid => 'Enter all 32 letters and numbers from the host code.';

	/// en: 'Update both devices to a version that supports secure pairing.'
	String get updateRequired => 'Update both devices to a version that supports secure pairing.';

	/// en: 'Enter this code once on each remote. Keep it private: it grants control of this profile.'
	String get hostDescription => 'Enter this code once on each remote. Keep it private: it grants control of this profile.';

	/// en: 'Reset pairing code'
	String get resetCode => 'Reset pairing code';

	/// en: 'Disconnect all remotes and create a new code. Every remote will need to pair again.'
	String get resetDescription => 'Disconnect all remotes and create a new code. Every remote will need to pair again.';
}

// Path: companionRemote.remote
class Translations$companionRemote$remote$en {
	Translations$companionRemote$remote$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Do you want to disconnect from the remote session?'
	String get disconnectConfirm => 'Do you want to disconnect from the remote session?';

	/// en: 'Reconnecting...'
	String get reconnecting => 'Reconnecting...';

	/// en: 'Attempt ${current} of 5'
	String attemptOf({required Object current}) => 'Attempt ${current} of 5';

	/// en: 'Retry Now'
	String get retryNow => 'Retry Now';

	/// en: 'Remote'
	String get tabRemote => 'Remote';

	/// en: 'Play'
	String get tabPlay => 'Play';

	/// en: 'More'
	String get tabMore => 'More';

	/// en: 'Menu'
	String get menu => 'Menu';

	/// en: 'Tab Navigation'
	String get tabNavigation => 'Tab Navigation';

	/// en: 'Discover'
	String get tabDiscover => 'Discover';

	/// en: 'Libraries'
	String get tabLibraries => 'Libraries';

	/// en: 'Search'
	String get tabSearch => 'Search';

	/// en: 'Downloads'
	String get tabDownloads => 'Downloads';

	/// en: 'Settings'
	String get tabSettings => 'Settings';

	/// en: 'Previous'
	String get previous => 'Previous';

	/// en: 'Play/Pause'
	String get playPause => 'Play/Pause';

	/// en: 'Next'
	String get next => 'Next';

	/// en: 'Seek Back'
	String get seekBack => 'Seek Back';

	/// en: 'Stop'
	String get stop => 'Stop';

	/// en: 'Seek Fwd'
	String get seekForward => 'Seek Fwd';

	/// en: 'Volume'
	String get volume => 'Volume';

	/// en: 'Down'
	String get volumeDown => 'Down';

	/// en: 'Up'
	String get volumeUp => 'Up';

	/// en: 'Fullscreen'
	String get fullscreen => 'Fullscreen';

	/// en: 'Subtitles'
	String get subtitles => 'Subtitles';

	/// en: 'Audio'
	String get audio => 'Audio';

	/// en: 'Search on desktop...'
	String get searchHint => 'Search on desktop...';
}

// Path: companionRemote.errors
class Translations$companionRemote$errors$en {
	Translations$companionRemote$errors$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'No network interface found'
	String get noNetworkInterface => 'No network interface found';

	/// en: 'Authentication failed'
	String get authenticationFailed => 'Authentication failed';

	/// en: 'Failed to start remote server: ${error}'
	String serverStartFailed({required Object error}) => 'Failed to start remote server: ${error}';

	/// en: 'Failed to send remote command: ${error}'
	String commandFailed({required Object error}) => 'Failed to send remote command: ${error}';

	/// en: 'Timed out joining session'
	String get joinTimedOut => 'Timed out joining session';

	/// en: 'Failed to connect to any address'
	String get failedToConnectAnyAddress => 'Failed to connect to any address';

	/// en: 'Connection lost after ${attempts} attempts'
	String connectionLostAfterAttempts({required Object attempts}) => 'Connection lost after ${attempts} attempts';

	/// en: 'Connection lost'
	String get connectionLost => 'Connection lost';
}

// Path: services.names
class Translations$services$names$en {
	Translations$services$names$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'MyAnimeList'
	String get mal => 'MyAnimeList';

	/// en: 'AniList'
	String get anilist => 'AniList';

	/// en: 'Simkl'
	String get simkl => 'Simkl';

	/// en: 'Seerr'
	String get seerr => 'Seerr';

	/// en: 'MDBList'
	String get mdblist => 'MDBList';
}

// Path: services.simklReconnect
class Translations$services$simklReconnect$en {
	Translations$services$simklReconnect$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Reconnect Simkl'
	String get title => 'Reconnect Simkl';

	/// en: 'Simkl is retiring the sign-in method this connection uses. Reconnecting opens simkl.com to approve Pleazyng — Pleazyng never sees your password. Your watch history stays on Simkl.'
	String get subtitle => 'Simkl is retiring the sign-in method this connection uses. Reconnecting opens simkl.com to approve Pleazyng — Pleazyng never sees your password. Your watch history stays on Simkl.';
}

// Path: services.deviceCode
class Translations$services$deviceCode$en {
	Translations$services$deviceCode$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Activate Pleazyng on ${service}'
	String title({required Object service}) => 'Activate Pleazyng on ${service}';

	/// en: 'Scan the QR code, or visit the address below and enter this code:'
	String get instructions => 'Scan the QR code, or visit the address below and enter this code:';

	/// en: 'Open ${service} to activate'
	String openToActivate({required Object service}) => 'Open ${service} to activate';

	/// en: 'Copy activation code'
	String get copyCode => 'Copy activation code';

	/// en: 'Waiting for authorization…'
	String get waitingForAuthorization => 'Waiting for authorization…';

	/// en: 'Code copied'
	String get codeCopied => 'Code copied';
}

// Path: services.oauthProxy
class Translations$services$oauthProxy$en {
	Translations$services$oauthProxy$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sign in to ${service}'
	String title({required Object service}) => 'Sign in to ${service}';

	/// en: 'Scan this QR code or open the URL on any device.'
	String get body => 'Scan this QR code or open the URL on any device.';

	/// en: 'Open ${service} to sign in'
	String openToSignIn({required Object service}) => 'Open ${service} to sign in';
}

// Path: services.pendingAuth
class Translations$services$pendingAuth$en {
	Translations$services$pendingAuth$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Copy sign-in URL'
	String get copyUrl => 'Copy sign-in URL';

	/// en: 'URL copied'
	String get urlCopied => 'URL copied';
}

// Path: services.libraryFilter
class Translations$services$libraryFilter$en {
	Translations$services$libraryFilter$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Library filter'
	String get title => 'Library filter';

	/// en: 'Syncing all libraries'
	String get subtitleAllSyncing => 'Syncing all libraries';

	/// en: 'Nothing syncing'
	String get subtitleNoneSyncing => 'Nothing syncing';

	/// en: '${count} blocked'
	String subtitleBlocked({required Object count}) => '${count} blocked';

	/// en: '${count} allowed'
	String subtitleAllowed({required Object count}) => '${count} allowed';

	/// en: 'Filter mode'
	String get mode => 'Filter mode';

	/// en: 'Blacklist'
	String get modeBlacklist => 'Blacklist';

	/// en: 'Whitelist'
	String get modeWhitelist => 'Whitelist';

	/// en: 'Sync every library except the ones checked below.'
	String get modeHintBlacklist => 'Sync every library except the ones checked below.';

	/// en: 'Sync only the libraries checked below.'
	String get modeHintWhitelist => 'Sync only the libraries checked below.';

	/// en: 'Libraries'
	String get libraries => 'Libraries';

	/// en: 'No libraries available'
	String get noLibraries => 'No libraries available';

	/// en: 'Choose whether the checked libraries are blocked from syncing or are the only libraries that sync.'
	String get modeDescription => 'Choose whether the checked libraries are blocked from syncing or are the only libraries that sync.';
}

// Path: services.trackerDescriptions
class Translations$services$trackerDescriptions$en {
	Translations$services$trackerDescriptions$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Sync watched episodes and movies with your Trakt account.'
	String get trakt => 'Sync watched episodes and movies with your Trakt account.';

	/// en: 'Sync anime lists and watch progress with MyAnimeList.'
	String get mal => 'Sync anime lists and watch progress with MyAnimeList.';

	/// en: 'Sync anime lists and watch progress with AniList.'
	String get anilist => 'Sync anime lists and watch progress with AniList.';

	/// en: 'Sync watched movies, TV shows, and anime with Simkl.'
	String get simkl => 'Sync watched movies, TV shows, and anime with Simkl.';

	/// en: 'Show MDBList ratings and lists in recommendations and Explore.'
	String get mdblist => 'Show MDBList ratings and lists in recommendations and Explore.';
}

// Path: bonusExtras.kind
class Translations$bonusExtras$kind$en {
	Translations$bonusExtras$kind$en.internal(this._root);

	final Translations _root; // ignore: unused_field

	// Translations

	/// en: 'Making of'
	String get makingOf => 'Making of';

	/// en: 'Effects and stunts'
	String get effects => 'Effects and stunts';

	/// en: 'Makeup and costumes'
	String get makeup => 'Makeup and costumes';

	/// en: 'Interviews'
	String get interview => 'Interviews';

	/// en: 'Deleted scenes'
	String get deletedScene => 'Deleted scenes';

	/// en: 'Bloopers'
	String get bloopers => 'Bloopers';

	/// en: 'Commentary'
	String get commentary => 'Commentary';

	/// en: 'Trailers'
	String get trailer => 'Trailers';

	/// en: 'Filmmaking analysis'
	String get analysis => 'Filmmaking analysis';

	/// en: 'Other extras'
	String get other => 'Other extras';
}
