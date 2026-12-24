import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../discovery/discovery_choice.dart';
import '../media/media_backend.dart';
import '../media/media_item.dart';
import '../media/media_kind.dart';
import '../media/media_library.dart';
import '../profiles/profile.dart';
import '../services/settings_service.dart';
import '../sources/source_models.dart' show FileSourceKind;
import '../widgets/app_menu.dart' show AppMenuEntry;

/// Whole-screen replacements for the TV front end, one builder per Keith screen.
///
/// Each screen keeps its state and logic; its build hands the hook what it would have drawn (data, busy and error
/// state, and its own methods as callbacks) and draws the hook's widget instead when one comes back. Null builders
/// (and a null [UiHooks.tvScreens]) keep every screen exactly as it was.
@immutable
class TvScreenHooks {
  const TvScreenHooks({
    this.profilePicker,
    this.profileSwitching,
    this.addConnection,
    this.addPlexAccount,
    this.addDirectPlex,
    this.addMediaBrowser,
    this.addLocalProfile,
    this.borrowConnection,
    this.listPage,
    this.accessGate,
    this.starting,
    this.requests,
    this.requestDetail,
    this.confirm,
    this.formDialog,
    this.dialogShell,
    this.discoveryList,
    this.pickContinueCopy,
    this.voteStage,
    this.profileDetail,
    this.textInput,
    this.choice,
    this.containerPicker,
    this.externalAccess,
    this.ratingSheet,
    this.filterSheet,
    this.appMenu,
    this.presentResult,
    this.recordOptions,
    this.presentSheet,
    this.streamPicker,
    this.subtitleSearch,
    this.subtitleStyle,
    this.valueStep,
    this.subtitleAttach,
    this.audioAttach,
    this.channelEntry,
    this.infoSheet,
    this.optionRow,
    this.optionSlider,
    this.timingCard,
    this.trackerAccount,
    this.mpvConfig,
    this.extrasPage,
    this.extrasSettings,
    this.extrasTranscript,
    this.trackerLibraryFilter,
    this.seerrConnect,
    this.sourcesPage,
    this.sourcePoster,
    this.podcasts,
    this.addSource,
    this.sourceForm,
    this.checklist,
    this.toast,
    this.stateMessage,
    this.loading,
    this.manageLibraries,
    this.catalogDetail,
    this.connectors,
    this.photoAlbum,
    this.watchTogether,
    this.sideDrawer,
    this.iptvVodDetail,
  });

  final Widget? Function(BuildContext context, TvProfilePickerRequest request)? profilePicker;

  /// The full-screen "switching profile" cover (Keith's ProfileSwitchingOverlay).
  final Widget? Function(BuildContext context, TvProfileSwitchingRequest request)? profileSwitching;
  final Widget? Function(BuildContext context, TvAddConnectionRequest request)? addConnection;
  final Widget? Function(BuildContext context, TvAddPlexAccountRequest request)? addPlexAccount;
  final Widget? Function(BuildContext context, TvAddDirectPlexRequest request)? addDirectPlex;
  final Widget? Function(BuildContext context, TvAddMediaBrowserRequest request)? addMediaBrowser;
  final Widget? Function(BuildContext context, TvAddLocalProfileRequest request)? addLocalProfile;
  final Widget? Function(BuildContext context, TvBorrowConnectionRequest request)? borrowConnection;

  /// A plain page of grouped rows (household setup and other hubs).
  final Widget? Function(BuildContext context, TvListPageRequest request)? listPage;
  final Widget? Function(BuildContext context, TvAccessGateRequest request)? accessGate;

  /// The first screen while saved connections come up (Keith's SetupScreen).
  final Widget? Function(BuildContext context, TvStartingRequest request)? starting;

  /// The Requests tab (Keith's RequestsScreen) and the dialog of one request.
  final Widget? Function(BuildContext context, TvRequestsRequest request)? requests;
  final Widget? Function(BuildContext context, TvRequestDetailRequest request)? requestDetail;

  /// A yes/no question (his withdraw confirmation); null keeps his dialog.
  final Future<bool?> Function(BuildContext context, TvConfirmRequest request)? confirm;

  /// Which copy a Continue Watching row that stands for several copies opens, decided by the front end's "When I
  /// press Play" rule (the copy in progress, else the rule, else the best); null asks with his dialog.
  final Future<MediaItem?> Function(BuildContext context, List<MediaItem> copies)? pickContinueCopy;

  /// Find your next: the saved shortlist and the history list (his `_SavedPicksScreen` and DiscoveryHistoryScreen).
  final Widget? Function(BuildContext context, TvDiscoveryListRequest request)? discoveryList;

  /// One stage of his shortlist vote.
  final Widget? Function(BuildContext context, TvVoteStageRequest request)? voteStage;

  /// Manage one profile (his ProfileDetailScreen): name, PIN state, links, connections, delete.
  final Widget? Function(BuildContext context, TvProfileDetailRequest request)? profileDetail;

  /// One line of text asked for (his `showTextInputDialog`). Returns null when the hook does not take the question
  /// (his dialog is drawn); otherwise a future that completes with the text, or null when cancelled.
  final Future<String?>? Function(BuildContext context, TvTextInputRequest request)? textInput;

  /// His AlertDialog or SimpleDialog (title, body, buttons) redrawn as the TV front end's dialog card; null keeps his.
  final Widget? Function(BuildContext context, Widget dialog)? dialogShell;

  /// A small form of his own widgets (switches, pickers) in a dialog with a confirm and a cancel button. Null when
  /// the hook does not take it; otherwise true for the confirm button, false for cancel or Back.
  final Future<bool?>? Function(BuildContext context, TvFormDialogRequest request)? formDialog;

  /// One pick from a short list (his `showOptionPickerDialog`). Returns null when the hook does not take the
  /// question; otherwise a future with the chosen index, or null when cancelled.
  final Future<int?>? Function(BuildContext context, TvChoiceRequest request)? choice;

  /// "Add to playlist" / "Add to collection" (his PlaylistSelectionDialog and CollectionSelectionDialog). Returns null
  /// when the hook does not take the question; otherwise a future with the chosen container id, [kCreateNewContainer]
  /// for "New...", or null when cancelled.
  final Future<String?>? Function(BuildContext context, TvContainerPickerRequest request)? containerPicker;

  /// Where to watch / the official-site links of a title (his ExternalAccessScreen).
  final Widget? Function(BuildContext context, TvExternalAccessRequest request)? externalAccess;

  /// The rating sheet body (his RatingBottomSheet: server stars or favourite, tracker stars) over his state and methods.
  final Widget? Function(BuildContext context, TvRatingRequest request)? ratingSheet;

  /// A sheet of single-choice filters with a few actions below (his Find Next Filters sheet). Returns null when the
  /// hook does not take it; otherwise a future with the picks (and the action pressed, if any), or null when closed.
  final Future<TvFilterResult?>? Function(BuildContext context, TvFilterRequest request)? filterSheet;

  /// His anchored pop-up menu (`showAppMenu`) as one right-hand panel: the entries in order, answering with the chosen
  /// item's value, or null when closed. Returns null when the hook does not take the menu.
  final Future<T?>? Function<T>(BuildContext context, List<AppMenuEntry<T>> entries, {String? title})? appMenu;

  /// Shows [builder] as the TV front end's right-hand sheet and completes with what the sheet pops (a result type
  /// the caller owns). Returns null when the hook does not take it.
  final Future<T?>? Function<T>(BuildContext context, WidgetBuilder builder)? presentResult;

  /// The DVR record options (his `RecordOptionsSheet` body) from [model]; his state keeps every value and the save.
  final Widget? Function(BuildContext context, TvRecordOptionsModel model)? recordOptions;

  /// Shows [builder] as the TV front end's right-hand sheet instead of his bottom sheet. Returns null when the hook
  /// does not take it; otherwise a future that completes when the sheet closes.
  final Future<void>? Function(BuildContext context, WidgetBuilder builder)? presentSheet;

  /// The remote stream picker (his `RemoteStreamPickerScreen`): the streams the add-ons offered and his methods.
  final Widget? Function(BuildContext context, TvStreamPickerRequest request)? streamPicker;

  /// The in-player subtitle search sheet body.
  final Widget? Function(BuildContext context, TvSubtitleSearchRequest request)? subtitleSearch;

  /// The in-player subtitle style sheet body (live over the playing video).
  final Widget? Function(BuildContext context, TvSubtitleStyleRequest request)? subtitleStyle;

  /// A whole number adjusted with Left and Right (the subtitle replay lead-in); the answer, or null when cancelled.
  final Future<int?>? Function(BuildContext context, TvValueStepRequest request)? valueStep;

  /// The language and flags asked before a subtitle file is uploaded to the server library.
  final Future<TvSubtitleAttachResult?>? Function(BuildContext context, TvSubtitleAttachRequest request)?
  subtitleAttach;

  /// The movie audio tools (attach, mix, delay, clear), shown until closed.
  final Future<void>? Function(BuildContext context, TvAudioAttachModel model)? audioAttach;

  /// A short message shown for a moment (his snack bar): true when the TV front end showed it, false to fall back to
  /// the Material snack bar.
  final bool Function(String message, TvToastKind kind, Duration duration)? toast;

  /// The empty or error block shown in place of a list or page with nothing to show (his `StateMessageWidget`).
  final Widget? Function(BuildContext context, TvStateMessage message)? stateMessage;

  /// The busy spinner of a page, a row or a dialog at [size] dp (his `AppLoadingIndicator`, `LoadingIndicatorBox`).
  final Widget? Function(BuildContext context, double size)? loading;

  /// Manage Libraries (reorder, visibility toggle, and admin actions like Scan/Refresh/Empty Trash).
  final Future<void>? Function(BuildContext context, TvManageLibrariesRequest request)? manageLibraries;

  /// Explore / Search "Not in your library" catalog detail page (his `CatalogItemDetailScreen`).
  final Widget? Function(BuildContext context, TvCatalogDetailRequest request)? catalogDetail;

  /// The Connectors page opened on its own (his `ConnectorGrid`): every connector he offers, in his groups.
  final Widget? Function(BuildContext context, TvConnectors page)? connectors;

  /// Photos & Home Videos album grid (his `PhotoAlbumScreen`).
  final Widget? Function(BuildContext context, TvPhotoAlbumRequest request)? photoAlbum;

  /// Watch Together lobby & room screen (his `WatchTogetherScreen`).
  final Widget? Function(BuildContext context, TvWatchTogetherRequest request)? watchTogether;

  /// Presents a secondary TV editor/tool screen inside a translucent S5 right-side glass drawer.
  final Future<T?>? Function<T>(BuildContext context, WidgetBuilder builder, {double width})? sideDrawer;

  /// Full-bleed S5 IPTV VOD movie/series detail page (his `IptvVodDetailsScreen`).
  final Widget? Function(BuildContext context, TvIptvVodDetailRequest request)? iptvVodDetail;

  /// The small pill that shows the digits typed on the remote in the Live TV player ("Channel 12_").
  final Widget? Function(BuildContext context, String digits)? channelEntry;

  /// The frame of the Media info and File info sheets (his body, all his fields, inside the TV front end's sheet).
  final Widget? Function(BuildContext context, TvInfoSheetRequest request)? infoSheet;

  /// One row of his player options pages (a choice, a switch, a value that opens a page) as the TV front end's row.
  final Widget? Function(BuildContext context, TvOptionRow row)? optionRow;

  /// One slider row of his player options pages (equalizer band, threshold, pitch), stepped with Left and Right.
  final Widget? Function(BuildContext context, TvOptionSlider slider)? optionSlider;

  /// The Subtitle / Audio timing card of the player: the offset slider and every timing action.
  final Widget? Function(BuildContext context, TvTimingCard card)? timingCard;

  /// A connected tracker account page (Trakt, Simkl, AniList, MAL, MDBList).
  final Widget? Function(BuildContext context, TvTrackerAccount account)? trackerAccount;

  /// The mpv.conf editor, one row per line.
  final Widget? Function(BuildContext context, TvMpvConfig config)? mpvConfig;

  /// A title's extras: the videos grouped by kind, with search, Find more, Add a link and Settings.
  final Widget? Function(BuildContext context, TvExtrasPage page)? extrasPage;

  /// The extras settings (switches, server addresses, AI mode, housekeeping).
  final Widget? Function(BuildContext context, TvExtrasSettings settings)? extrasSettings;

  /// The transcript of one extra: search, the passages and the import action.
  final Widget? Function(BuildContext context, TvExtrasTranscript transcript)? extrasTranscript;

  /// The libraries a tracker syncs (a block list or an allow list).
  final Widget? Function(BuildContext context, TvLibraryFilter filter)? trackerLibraryFilter;

  /// Connecting a Seerr server: the address, then the way to sign in.
  final Widget? Function(BuildContext context, TvSeerrConnect connect)? seerrConnect;

  /// The Sources page (cloud files, downloads, a shelf of publications): rows, a poster grid, filters, options.
  final Widget? Function(BuildContext context, TvSources page)? sourcesPage;

  /// One poster of the Sources grid (the cover is the caller's widget).
  final Widget? Function(BuildContext context, TvSourcePoster poster)? sourcePoster;

  /// The Podcasts page, a show's episodes, or all episodes.
  final Widget? Function(BuildContext context, TvPodcasts page)? podcasts;

  /// The first step of adding a source: which kind.
  final Widget? Function(BuildContext context, TvAddSource page)? addSource;

  /// The second step: the form for one kind of source (also used to reconnect one).
  final Widget? Function(BuildContext context, TvSourceForm page)? sourceForm;

  /// A list of checkboxes in a side panel (the pre-roll videos); the future completes when it is closed. The
  /// caller updates [state] as items load and are ticked.
  final Future<void>? Function(BuildContext context, ValueListenable<TvChecklist> state)? checklist;
}

/// An empty or error state: the sentence, what to do about it, and where the remote goes from its button.
class TvStateMessage {
  const TvStateMessage({
    required this.message,
    this.subtitle,
    this.isError = false,
    this.actionLabel,
    this.onAction,
    this.actionFocusNode,
    this.actionAutofocus = false,
    this.onActionNavigateUp,
    this.onActionNavigateLeft,
    this.onActionBack,
  });

  final String message;
  final String? subtitle;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? onAction;
  final FocusNode? actionFocusNode;
  final bool actionAutofocus;
  final VoidCallback? onActionNavigateUp;
  final VoidCallback? onActionNavigateLeft;
  final VoidCallback? onActionBack;
}

/// What a [TvScreenHooks.toast] message says: plain, done, or a problem.
enum TvToastKind { info, success, error }

@immutable
class TvChecklistItem {
  const TvChecklistItem({required this.label, required this.checked, required this.onChanged});

  final String label;
  final bool checked;
  final void Function(bool value) onChanged;
}

@immutable
class TvChecklist {
  const TvChecklist({
    required this.title,
    required this.items,
    required this.closeLabel,
    this.description,
    this.loading = false,
    this.error,
    this.emptyText,
  });

  final String title;
  final String? description;
  final bool loading;
  final String? error;
  final String? emptyText;
  final String closeLabel;
  final List<TvChecklistItem> items;
}

/// The icon of a row on the Sources page (the front end picks its own drawing).
enum TvSourcesGlyph {
  podcast,
  play,
  library,
  cloud,
  tune,
  source,
  download,
  bookmark,
  folder,
  book,
  audio,
  music,
  video,
  file,
  comic,
}

@immutable
class TvSourcesMenuItem {
  const TvSourcesMenuItem({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.enabled = true,
    this.destructive = false,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final bool destructive;
  final VoidCallback onTap;
}

@immutable
class TvSourcesMenuGroup {
  const TvSourcesMenuGroup({this.header, required this.items});

  final String? header;
  final List<TvSourcesMenuItem> items;
}

/// A row: a source, a file, a download, a link.
@immutable
class TvSourcesRow {
  const TvSourcesRow({
    required this.title,
    required this.glyph,
    this.subtitle,
    this.progress,
    this.chevron = false,
    this.onTap,
    this.menu = const [],
    this.buttons = const [],
    this.marker,
  });

  final String title;
  final String? subtitle;
  final TvSourcesGlyph glyph;
  final double? progress;
  final bool chevron;
  final VoidCallback? onTap;

  /// Opened with a long press (or Right): what can be done with the row.
  final List<TvSourcesMenuItem> menu;

  /// Extra actions drawn in the row's menu together with [menu] (cancel/retry/remove of a download).
  final List<TvSourcesMenuItem> buttons;

  /// The file source's own mark in place of the glyph.
  final Widget? marker;
}

@immutable
class TvSourcesSection {
  const TvSourcesSection({this.title, required this.rows});

  final String? title;
  final List<TvSourcesRow> rows;
}

@immutable
class TvSourcesAction {
  const TvSourcesAction({required this.label, required this.glyph, required this.onTap, this.enabled = true});

  final String label;
  final String glyph;
  final bool enabled;
  final VoidCallback onTap;
}

@immutable
class TvSourcesKind {
  const TvSourcesKind({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;
}

@immutable
class TvSources {
  const TvSources({
    required this.title,
    required this.loading,
    required this.indexing,
    required this.sections,
    required this.rows,
    required this.posters,
    required this.kinds,
    required this.actions,
    required this.menu,
    required this.optionsLabel,
    required this.query,
    required this.searchLabel,
    required this.onSearch,
    required this.emptyText,
    required this.showEmpty,
    this.hint,
    this.error,
    this.onLoadMore,
    this.loadMoreLabel = '',
  });

  final String title;
  final String? hint;
  final bool loading;
  final bool indexing;
  final String? error;

  /// The blocks above the files (queue, links, services, continue watching).
  final List<TvSourcesSection> sections;

  /// The files as rows (a folder or a source) ...
  final List<TvSourcesRow> rows;

  /// ... or as posters (a shelf).
  final List<Widget> posters;
  final List<TvSourcesKind> kinds;
  final List<TvSourcesAction> actions;
  final List<TvSourcesMenuGroup> menu;
  final String optionsLabel;
  final String query;
  final String searchLabel;
  final void Function(String query) onSearch;
  final String emptyText;
  final bool showEmpty;
  final VoidCallback? onLoadMore;
  final String loadMoreLabel;
}

@immutable
class TvSourcePoster {
  const TvSourcePoster({
    required this.title,
    required this.cover,
    required this.onTap,
    this.subtitle,
    this.progress,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final Widget cover;
  final double? progress;
  final VoidCallback onTap;
  final String? semanticLabel;
}

/// An episode or a show on the Podcasts page.
@immutable
class TvPodcastCard {
  const TvPodcastCard({
    required this.id,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.cover,
    this.progress,
    this.durationMs,
    this.leftMs,
    this.menu = const [],
  });

  /// Keeps the card (and the focus on it) when the list reloads in another order.
  final String id;
  final String title;
  final String? subtitle;

  /// Null when a show has no artwork yet.
  final Widget? cover;
  final double? progress;
  final int? durationMs;

  /// What is left to hear; null when the episode was not started or has no known length.
  final int? leftMs;
  final VoidCallback? onTap;
  final List<TvSourcesMenuItem> menu;
}

@immutable
class TvPodcastShelf {
  const TvPodcastShelf({required this.id, required this.title, required this.cards, this.onMore, this.moreLabel = ''});

  final String id;
  final String title;
  final List<TvPodcastCard> cards;

  /// Opens the whole list from a last card, when the shelf shows only its start.
  final VoidCallback? onMore;
  final String moreLabel;
}

/// The Podcasts page. One of [shelves], [shows] or [episodes] is filled.
@immutable
class TvPodcasts {
  const TvPodcasts({
    required this.title,
    required this.loading,
    required this.tabs,
    required this.actions,
    required this.filters,
    required this.menu,
    required this.optionsLabel,
    required this.query,
    required this.searchLabel,
    required this.onSearch,
    required this.shelves,
    required this.shows,
    required this.episodes,
    required this.emptyText,
    required this.showEmpty,
    this.error,
    this.setupHint,
    this.setup = const [],
    this.servers = const [],
    this.serversHint,
    this.onLoadMore,
    this.loadMoreLabel = '',
  });

  final String title;
  final bool loading;
  final String? error;
  final String? setupHint;
  final List<TvSourcesKind> tabs;
  final List<TvSourcesAction> actions;

  /// The ways to add podcasts, offered while none are set up and beside the subscriptions. They are also in [menu].
  final List<TvSourcesAction> setup;

  /// The episode filters, shown above [episodes].
  final List<TvSourcesKind> filters;
  final List<TvSourcesMenuGroup> menu;
  final String optionsLabel;
  final String query;
  final String searchLabel;
  final void Function(String query) onSearch;
  final List<TvPodcastShelf> shelves;
  final List<TvPodcastCard> shows;
  final List<TvPodcastCard> episodes;
  final List<TvSourcesRow> servers;
  final String? serversHint;
  final String emptyText;
  final bool showEmpty;
  final VoidCallback? onLoadMore;
  final String loadMoreLabel;
}

@immutable
class TvAddSource {
  const TvAddSource({required this.title, required this.kinds, required this.onPick});

  final String title;

  /// Every kind this device can add. The page must offer all of them.
  final List<FileSourceKind> kinds;
  final void Function(FileSourceKind kind) onPick;
}

/// One connector of the Connectors page. A null [onOpen] is a connector this device cannot set up.
@immutable
class TvConnectorTile {
  const TvConnectorTile({
    required this.id,
    required this.title,
    required this.caption,
    required this.mark,
    required this.onOpen,
    this.status,
    this.connected = false,
  });

  final String id;
  final String title;
  final String caption;

  /// His mark for the connector (`ConnectorEmblem`).
  final Widget mark;
  final VoidCallback? onOpen;

  /// "Connected", "Configured", "Setup required"; null when there is nothing to say.
  final String? status;
  final bool connected;
}

@immutable
class TvConnectorGroup {
  const TvConnectorGroup({required this.title, required this.tiles});

  final String title;
  final List<TvConnectorTile> tiles;
}

@immutable
class TvConnectors {
  const TvConnectors({
    required this.title,
    required this.groups,
    this.categories = const [],
    this.query = '',
    this.onSearch,
  });

  final List<TvSourcesKind> categories;
  final String query;
  final ValueChanged<String>? onSearch;

  final String title;

  /// Every group that has a connector. The page must offer all of them.
  final List<TvConnectorGroup> groups;
}

@immutable
class TvSourceForm {
  const TvSourceForm({required this.kind, required this.form, required this.check, this.name});

  final FileSourceKind kind;

  /// The saved source's own name; null for a new one.
  final String? name;

  /// The title is the page this form belongs to ("Add source", "Reconnect").
  final TvSettingsFormRequest form;

  /// Goes up each time the fields were checked and one was refused: the page then goes to that field.
  final int check;
}

@immutable
class TvLibraryFilterItem {
  const TvLibraryFilterItem({required this.label, required this.value, required this.onChanged});

  final String label;
  final bool value;
  final void Function(bool value) onChanged;
}

@immutable
class TvLibraryFilterGroup {
  const TvLibraryFilterGroup({this.title, required this.items});

  final String? title;
  final List<TvLibraryFilterItem> items;
}

/// The library filter of a tracker: the [hint] for the mode, the mode choice, then the libraries by server.
@immutable
class TvLibraryFilter {
  const TvLibraryFilter({
    required this.title,
    required this.hint,
    required this.modeLabel,
    required this.modeOptions,
    required this.modeCurrent,
    required this.onMode,
    required this.groups,
    required this.librariesLabel,
    required this.emptyText,
  });

  final String title;
  final String hint;
  final String modeLabel;
  final List<String> modeOptions;
  final int modeCurrent;
  final void Function(int index) onMode;
  final List<TvLibraryFilterGroup> groups;
  final String librariesLabel;

  /// Shown when there are no libraries at all.
  final String emptyText;
}

/// One row of the Seerr connect page.
sealed class TvSeerrRow {
  const TvSeerrRow();
}

/// A text the user fills in (the page asks for it with the keyboard dialog).
class TvSeerrField extends TvSeerrRow {
  const TvSeerrField({required this.label, required this.value, required this.onChanged, this.obscure = false});

  final String label;
  final String value;
  final bool obscure;
  final void Function(String value) onChanged;
}

class TvSeerrAction extends TvSeerrRow {
  const TvSeerrAction({required this.label, required this.onTap, this.caption, this.value, this.primary = false});

  final String label;
  final String? caption;

  /// A word at the right of the row ("Change").
  final String? value;
  final bool primary;
  final VoidCallback onTap;
}

/// The Jellyfin Quick Connect code waiting for approval.
@immutable
class TvSeerrQuickConnect {
  const TvSeerrQuickConnect({required this.code, required this.onCancel, required this.onNewCode});

  final String code;
  final VoidCallback onCancel;
  final VoidCallback onNewCode;
}

@immutable
class TvSeerrConnect {
  const TvSeerrConnect({
    required this.title,
    required this.rows,
    required this.busy,
    required this.error,
    required this.quickConnect,
    required this.serverLine,
  });

  final String title;
  final List<TvSeerrRow> rows;
  final bool busy;
  final String? error;

  /// Non-null while a Quick Connect code is on screen (then [rows] are not shown).
  final TvSeerrQuickConnect? quickConnect;

  /// The server being connected to (a line above the code).
  final String serverLine;
}

/// One extra on the extras page.
@immutable
class TvExtrasEntry {
  const TvExtrasEntry({
    required this.id,
    required this.title,
    required this.caption,
    required this.thumbnail,
    required this.progress,
    required this.passages,
    required this.menu,
    required this.onPlay,
    required this.onMenu,
  });

  final String id;
  final String title;

  /// Source, kind, scope, length and language on one line.
  final String caption;

  /// The picture for a [width] by [height] card.
  final Widget Function(BuildContext context, double width, double height) thumbnail;

  /// "Resume · 4:12", "Completed" or "Opened"; null when it was never opened.
  final Future<String?> Function() progress;

  /// Passages an AI search found in this extra: time and text, each starting playback there.
  final List<TvExtrasPassage> passages;

  /// The actions for this extra (value, label); [onMenu] runs one by its value.
  final List<(String, String)> menu;
  final VoidCallback onPlay;
  final void Function(String value) onMenu;
}

@immutable
class TvExtrasPassage {
  const TvExtrasPassage({required this.time, required this.text, required this.onTap});

  final String time;
  final String text;
  final VoidCallback onTap;
}

@immutable
class TvExtrasGroup {
  const TvExtrasGroup({required this.label, required this.entries});

  final String label;
  final List<TvExtrasEntry> entries;
}

@immutable
class TvExtrasAction {
  const TvExtrasAction({required this.label, required this.onTap, this.enabled = true});

  final String label;
  final VoidCallback onTap;
  final bool enabled;
}

/// The extras page: [groups] by kind (the library's and the online ones), the [notices] above them (partial
/// results, restricted profile, spoiler hint), [actions] (Find more, Add a link, Settings). [onSearch] gets the
/// question typed in the keyboard dialog ("" clears it).
@immutable
class TvExtrasPage {
  const TvExtrasPage({
    required this.title,
    required this.groups,
    required this.notices,
    required this.emptyText,
    required this.loading,
    required this.query,
    required this.onSearch,
    required this.actions,
  });

  final String title;
  final List<TvExtrasGroup> groups;
  final List<String> notices;

  /// Shown when [groups] is empty and nothing is loading.
  final String emptyText;
  final bool loading;
  final String query;
  final void Function(String query) onSearch;
  final List<TvExtrasAction> actions;
}

/// A text setting of the extras settings: the page asks for the new text with the keyboard dialog.
@immutable
class TvExtrasField {
  const TvExtrasField({required this.label, required this.value, required this.onChanged, this.obscure = false});

  final String label;
  final String value;
  final bool obscure;
  final void Function(String value) onChanged;
}

@immutable
class TvExtrasSwitch {
  const TvExtrasSwitch({
    required this.label,
    required this.value,
    required this.onChanged,
    this.caption,
    this.enabled = true,
  });

  final String label;
  final String? caption;
  final bool value;
  final bool enabled;
  final void Function(bool value) onChanged;
}

@immutable
class TvExtrasSettings {
  const TvExtrasSettings({
    required this.title,
    required this.switches,
    required this.discovery,
    required this.aiLabel,
    required this.aiOptions,
    required this.aiCurrent,
    required this.aiEnabled,
    required this.aiNotices,
    required this.aiFields,
    required this.onAiChanged,
    required this.actions,
    required this.error,
    required this.saveLabel,
    required this.canSave,
    required this.onSave,
  });

  final String title;
  final List<TvExtrasSwitch> switches;

  /// The discovery server address and token.
  final List<TvExtrasField> discovery;
  final String aiLabel;
  final List<String> aiOptions;
  final int aiCurrent;
  final bool aiEnabled;

  /// Explanations under the AI choice.
  final List<String> aiNotices;

  /// The AI server address, model and token (empty when AI is off).
  final List<TvExtrasField> aiFields;
  final void Function(int index) onAiChanged;

  /// Reset hidden extras, clear the cache.
  final List<TvExtrasAction> actions;
  final String? error;
  final String saveLabel;
  final bool canSave;
  final VoidCallback onSave;
}

@immutable
class TvExtrasTranscript {
  const TvExtrasTranscript({
    required this.title,
    required this.heading,
    required this.query,
    required this.busy,
    required this.notice,
    required this.passages,
    required this.emptyText,
    required this.hint,
    required this.importLabel,
    required this.onSearch,
    required this.onImport,
  });

  final String title;
  final String heading;
  final String query;
  final bool busy;
  final String? notice;
  final List<TvExtrasPassage> passages;

  /// "No searchable transcript is available." when there is none.
  final String? emptyText;
  final String hint;
  final String importLabel;
  final void Function(String query) onSearch;
  final VoidCallback onImport;
}

/// The mpv.conf editor: the whole file as [text] (lines joined by newlines; every change goes to [onChanged], which
/// saves it) and the saved presets. [onSavePreset] asks for a name and saves the current text; [onLoadPreset] and
/// [onDeletePreset] act on [presets] by index (the page asks before deleting).
@immutable
class TvMpvConfig {
  const TvMpvConfig({
    required this.text,
    required this.onChanged,
    required this.presets,
    required this.onSavePreset,
    required this.onLoadPreset,
    required this.onDeletePreset,
  });

  final String text;
  final ValueChanged<String> onChanged;
  final List<TvMpvPreset> presets;
  final Future<void> Function() onSavePreset;
  final Future<void> Function(int index) onLoadPreset;
  final Future<void> Function(int index) onDeletePreset;
}

@immutable
class TvMpvPreset {
  const TvMpvPreset({required this.name, required this.text});

  final String name;
  final String text;
}

/// A service-specific action row of a tracker account page (history export, Simkl reconnect, MDBList shelves).
@immutable
class TvTrackerAction {
  const TvTrackerAction({required this.label, this.caption, this.chevron = false, required this.onTap});

  final String label;
  final String? caption;

  /// The action opens another page.
  final bool chevron;
  final VoidCallback onTap;
}

/// One on/off setting of a tracker account page.
@immutable
class TvTrackerToggle {
  const TvTrackerToggle({required this.pref, required this.title, required this.subtitle});

  final Pref<bool> pref;
  final String title;
  final String subtitle;
}

/// What a connected tracker account page shows: who is connected, the service's own action rows
/// ([actions]), the on/off settings, the library filter and Disconnect.
@immutable
class TvTrackerAccount {
  const TvTrackerAccount({
    required this.title,
    required this.accountTitle,
    this.accountSubtitle,
    required this.actions,
    required this.toggles,
    required this.filterPrefs,
    required this.filterSubtitle,
    required this.openFilter,
    required this.onDisconnect,
  });

  final String title;
  final String accountTitle;
  final String? accountSubtitle;
  final List<TvTrackerAction> actions;
  final List<TvTrackerToggle> toggles;

  /// The settings the library filter subtitle reads (the page rebuilds when one changes).
  final List<Pref<dynamic>> filterPrefs;
  final String Function() filterSubtitle;
  final void Function(BuildContext context) openFilter;
  final Future<void> Function() onDisconnect;
}

/// One action row of the timing card (cue stepping, rate calibration, undo, exact value, reset).
@immutable
class TvTimingAction {
  const TvTimingAction({required this.label, this.value, this.enabled = true, this.onTap});

  final String label;
  final String? value;
  final bool enabled;
  final VoidCallback? onTap;
}

/// The timing card: [slider] steps the offset (each step is applied and saved), [actions] follow in order.
@immutable
class TvTimingCard {
  const TvTimingCard({required this.title, required this.offsetText, required this.slider, required this.actions});

  final String title;

  /// The offset now ("+250 ms").
  final String offsetText;
  final TvOptionSlider slider;
  final List<TvTimingAction> actions;
}

@immutable
class TvOptionRow {
  const TvOptionRow({
    required this.label,
    this.caption,
    this.value,
    this.checked = false,
    this.toggle,
    this.chevron = false,
    this.enabled = true,
    this.onTap,
    this.focusNode,
    this.autofocus = false,
  });

  final String label;
  final String? caption;

  /// The current value shown at the right end (a row that opens a page).
  final String? value;

  /// The chosen row of a single-choice list.
  final bool checked;

  /// A switch row: its state (null for other rows).
  final bool? toggle;
  final bool chevron;
  final bool enabled;
  final VoidCallback? onTap;
  final FocusNode? focusNode;
  final bool autofocus;
}

@immutable
class TvOptionSlider {
  const TvOptionSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.valueText,
    required this.onChanged,
    required this.onChangeEnd,
    this.caption,
  });

  final String label;
  final String? caption;
  final double value;
  final double min;
  final double max;
  final int divisions;

  /// What the value reads as ("3 dB").
  final String valueText;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;
}

/// The Media info and File info sheets: [child] is his scrolling body.
@immutable
class TvInfoSheetRequest {
  const TvInfoSheetRequest({
    required this.title,
    required this.child,
    this.subtitle,
    this.onBack,
    this.pageScroll = false,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  /// Set when this sheet is a page inside another sheet: Back goes here instead of closing.
  final VoidCallback? onBack;

  /// Up and Down page the body (it has nothing focusable to move through).
  final bool pageScroll;
}

/// His subtitle search sheet drawn by the TV front end (body only; the app sheet around it is his).
@immutable
class TvSubtitleSearchRequest {
  const TvSubtitleSearchRequest({
    required this.title,
    required this.languageName,
    required this.query,
    required this.queryHint,
    required this.searching,
    required this.results,
    required this.onLanguage,
    required this.onQuery,
    required this.onBack,
    this.error,
    this.hiddenCount = 0,
    this.showingHidden = false,
    this.onToggleHidden,
    this.languages,
  });

  final String title;
  final String languageName;
  final String query;
  final String queryHint;
  final bool searching;
  final String? error;
  final List<TvSubtitleResult> results;

  /// Revisions he hides (rejected earlier) and whether they show now.
  final int hiddenCount;
  final bool showingHidden;
  final VoidCallback? onToggleHidden;

  /// Opens his language list.
  final VoidCallback onLanguage;

  /// The user typed a new title to search for.
  final ValueChanged<String> onQuery;
  final VoidCallback onBack;

  /// Set while his language list is open: draw it instead of the results.
  final TvLanguageList? languages;
}

@immutable
class TvLanguageList {
  const TvLanguageList({required this.all, required this.currentCode, required this.onSelected});

  final List<({String code, String name})> all;
  final String currentCode;
  final void Function(String code, String name) onSelected;
}

/// One subtitle the server found.
@immutable
class TvSubtitleResult {
  const TvSubtitleResult({
    required this.id,
    required this.title,
    required this.detail,
    this.perfect = false,
    this.score,
    this.downloading = false,
    this.rejected = false,
    this.onDownload,
    this.onToggleRejected,
  });

  final String id;
  final String title;
  final String detail;
  final bool perfect;
  final int? score;
  final bool downloading;
  final bool rejected;

  /// OK downloads and applies it; null while another download runs.
  final VoidCallback? onDownload;

  /// Hold OK or Menu hides it from future suggestions, or brings it back.
  final VoidCallback? onToggleRejected;
}

/// His in-player subtitle style sheet: the settings stay his; the TV front end draws the rows and calls these.
@immutable
class TvSubtitleStyleRequest {
  const TvSubtitleStyleRequest({
    required this.title,
    required this.onChanged,
    required this.onReset,
    this.presentation,
  });

  final String title;

  /// A style setting changed: apply it to the playing video now (his method).
  final Future<void> Function() onChanged;

  /// Back to his defaults (his method; applies too).
  final Future<void> Function() onReset;

  /// His brightness and presentation control, when the player has one.
  final Widget? presentation;
}

@immutable
class TvValueStepRequest {
  const TvValueStepRequest({
    required this.title,
    required this.initial,
    required this.min,
    required this.max,
    required this.step,
    required this.unit,
  });

  final String title;
  final int initial;
  final int min;
  final int max;
  final int step;
  final String unit;
}

@immutable
class TvSubtitleAttachRequest {
  const TvSubtitleAttachRequest({
    required this.title,
    required this.fileName,
    required this.language,
    required this.forced,
    required this.hearingImpaired,
    required this.languageLabel,
    required this.languageHint,
    required this.forcedLabel,
    required this.hearingImpairedLabel,
    required this.uploadLabel,
    required this.invalidLanguage,
    required this.normalizeLanguage,
  });

  final String title;
  final String fileName;
  final String language;
  final bool forced;
  final bool hearingImpaired;
  final String languageLabel;
  final String languageHint;
  final String forcedLabel;
  final String hearingImpairedLabel;
  final String uploadLabel;

  /// What to say when [normalizeLanguage] returns null.
  final String invalidLanguage;

  /// His check: the ISO 639-1 code for what was typed, or null.
  final String? Function(String text) normalizeLanguage;
}

@immutable
class TvSubtitleAttachResult {
  const TvSubtitleAttachResult({required this.language, required this.forced, required this.hearingImpaired});

  final String language;
  final bool forced;
  final bool hearingImpaired;
}

/// His movie-audio tools: the state is his, the buttons call his methods; listen for changes.
abstract class TvAudioAttachModel implements Listenable {
  String get title;
  String? get label;
  bool get hasAudio;
  bool get mix;
  double get movieGain;
  double get voiceGain;
  int get delayMs;
  bool get busy;
  String? get error;

  /// Picks a file and attaches it: replacing the soundtrack, or mixed over the movie.
  void pick({required bool mix});
  void setMovieGain(double value);
  void setVoiceGain(double value);

  /// The user let go of a gain slider: apply and save.
  void commitGain();
  void nudgeDelay(int deltaMs);
  void clear();
}

/// A button on a stream row or under an empty or failed list; the method is his.
@immutable
class TvStreamAction {
  const TvStreamAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

/// One stream the add-ons offered, or one matching file in the user's cloud.
@immutable
class TvStreamRow {
  const TvStreamRow({
    required this.id,
    required this.label,
    required this.addonName,
    this.description,
    this.notes = const [],
    this.ready = true,
    this.busy = false,
    this.cloud = false,
    this.activate,
    this.actions = const [],
  });

  final String id;

  /// The add-on's own title for the stream ("4K · Dolby Vision ...").
  final String label;
  final String addonName;
  final String? description;

  /// His words about this row ("Connect a debrid service...", "Preparing...", "2 subtitle tracks", the chosen one).
  final List<String> notes;

  /// False while the debrid service is still preparing the file.
  final bool ready;
  final bool busy;

  /// A file from the user's own cloud, not an add-on stream.
  final bool cloud;

  /// What OK does (play, open the link, or open the services page); null when nothing can be done.
  final VoidCallback? activate;

  /// The other things the row can do: play on this device, play via debrid, choose a subtitle.
  final List<TvStreamAction> actions;
}

/// The picker: the rows, or the loading, failed or empty state with his buttons.
@immutable
class TvStreamPickerRequest {
  const TvStreamPickerRequest({
    required this.title,
    required this.heading,
    required this.rows,
    required this.loading,
    required this.failed,
    required this.partial,
    required this.stateActions,
  });

  final String title;

  /// What the streams are for ("Avatar", or "Show S1 E4").
  final String heading;
  final List<TvStreamRow> rows;
  final bool loading;
  final bool failed;

  /// Some add-ons could not be reached.
  final bool partial;

  /// Retry, manage services and browse files, shown under a failed or empty list.
  final List<TvStreamAction> stateActions;
}

/// One line of text to ask for. Never logged; [obscure] fields stay hidden.
@immutable
class TvTextInputRequest {
  const TvTextInputRequest({
    required this.title,
    required this.label,
    this.hint,
    this.initial = '',
    this.confirmLabel,
    this.allowEmpty = false,
    this.obscure = false,
  });

  final String title;
  final String label;
  final String? hint;
  final String initial;
  final String? confirmLabel;
  final bool allowEmpty;
  final bool obscure;
}

/// One pick from a short list: the labels in order; the answer is the index.
@immutable
class TvChoiceRequest {
  const TvChoiceRequest({required this.title, required this.labels, this.current, this.captions, this.description});

  final String title;
  final List<String> labels;

  /// A second line per label (same length as [labels]; null entries have none).
  final List<String?>? captions;

  /// What the question is about, when it needs a sentence.
  final String? description;

  /// The index that is set now, when the question has one.
  final int? current;
}

/// One connection of the profile (a server account or Plex Home account) and its own actions.
@immutable
class TvConnectionRow {
  const TvConnectionRow({
    required this.id,
    required this.title,
    required this.subtitle,
    this.badge,
    this.menu = const [],
  });

  final String id;
  final String title;
  final String subtitle;

  /// His backend badge, drawn as he draws it.
  final Widget? badge;

  /// Make default, Edit, Remove, Sign out: only the ones he offers for this row.
  final List<TvListAction> menu;
}

/// Manage one profile: his state and methods. The PIN is only ever a yes or no here: no value, hash or digits pass
/// through this request, and his own PIN dialogs do the capturing.
@immutable
class TvProfileDetailRequest {
  const TvProfileDetailRequest({
    required this.name,
    required this.avatar,
    required this.canRename,
    required this.onRename,
    required this.pinEditable,
    required this.hasPin,
    required this.pinNote,
    required this.onSetPin,
    required this.onRemovePin,
    required this.exploreValue,
    required this.onExplore,
    required this.connections,
    required this.onAddConnection,
    this.onCopyLink,
    this.onDelete,
  });

  final String name;
  final Widget avatar;

  /// Local profiles only (Plex owns the name of a Plex Home profile).
  final bool canRename;

  /// Saves a new name through his rename (empty or unchanged text does nothing).
  final ValueChanged<String> onRename;

  /// Local profiles can set, change or remove a PIN; a Plex Home profile's PIN lives on Plex ([pinNote] says so).
  final bool pinEditable;
  final bool hasPin;
  final String pinNote;

  /// Set or change the PIN: his capture-and-confirm flow runs.
  final VoidCallback onSetPin;
  final VoidCallback onRemovePin;
  final ValueListenable<bool> exploreValue;
  final ValueChanged<bool> onExplore;

  /// Draws the connection rows: he builds his streams and hands the rows to [draw].
  final Widget Function(Widget Function(BuildContext context, List<TvConnectionRow> rows) draw) connections;
  final VoidCallback onAddConnection;

  /// Null where he offers none (Apple TV).
  final VoidCallback? onCopyLink;

  /// Local profiles only.
  final VoidCallback? onDelete;
}

/// The picture of a Find your next choice as a [MediaItem] (its own item, or one built from its artwork path); null
/// when it has none.
MediaItem? tvChoiceArt(DiscoveryChoice choice) {
  final item = choice.mediaItem;
  if (item != null && (item.posterThumb() ?? '').isNotEmpty) return item;
  final path = choice.artworkPath;
  if (path == null || path.isEmpty) return item;
  return MediaItem(
    id: choice.mediaId ?? choice.id,
    backend: MediaBackend.plex,
    kind: choice.mediaKind ?? MediaKind.movie,
    title: choice.title,
    summary: choice.summary,
    year: choice.year,
    artPath: path,
    thumbPath: path,
    durationMs: choice.durationMs,
    serverId: choice.serverId,
  );
}

/// A button or menu entry of a Find your next page. A null [onPressed] is disabled.
@immutable
class TvListAction {
  const TvListAction({required this.label, required this.onPressed, this.icon, this.chosen = false});

  final String label;
  final VoidCallback? onPressed;

  /// An NG glyph name.
  final String? icon;
  final bool chosen;
}

/// One pick or history entry.
@immutable
class TvDiscoveryRow {
  const TvDiscoveryRow({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.glyph,
    required this.onOpen,
    this.selected,
    this.menu = const [],
    this.art,
  });

  final String id;
  final String title;
  final String subtitle;

  /// An NG glyph name for the kind of pick.
  final String glyph;

  /// Null while the page is not selecting; true or false while it is (compare or vote).
  final bool? selected;

  /// OK; null when the screen would ignore the tap.
  final VoidCallback? onOpen;

  /// The row's own actions (Remove, Details, Restore): Hold OK or Right opens them.
  final List<TvListAction> menu;

  /// The pick's picture, when it has one (a thumbnail replaces the glyph).
  final MediaItem? art;
}

/// Find your next, saved picks or history: Keith's rows and header actions, drawn by the page.
@immutable
class TvDiscoveryListRequest {
  const TvDiscoveryListRequest({
    required this.title,
    required this.rows,
    required this.loading,
    required this.actions,
    this.subtitle,
    this.emptyText,
    this.query = '',
    this.onQuery,
    this.selecting = false,
  });

  final String title;
  final String? subtitle;
  final List<TvDiscoveryRow> rows;
  final bool loading;

  /// What to say when [rows] is empty (and not loading); null for a blank page (the profile changed).
  final String? emptyText;
  final List<TvListAction> actions;

  /// The search text, and the method that sets it (null when searching is off); an empty text clears it.
  final String query;
  final ValueChanged<String>? onQuery;

  /// Compare or vote picking is on: rows show a check, and [title] says how many are chosen.
  final bool selecting;
}

enum TvVoteStage { setup, voting, handoff, result }

/// One stage of the shortlist vote: setup (guest count), a candidate to vote on, the hand-off and the result.
@immutable
class TvVoteStageRequest {
  const TvVoteStageRequest({
    required this.stage,
    required this.title,
    required this.glyph,
    required this.headline,
    required this.buttons,
    required this.onClose,
    this.body,
    this.counts = const [],
    this.selectedCount,
    this.onCount,
    this.progressLabel,
    this.progress,
    this.subject,
    this.subjectDetail,
    this.art,
  });

  final TvVoteStage stage;
  final String title;
  final String glyph;
  final String headline;
  final String? body;

  /// Setup only: the guest counts to choose from.
  final List<(int, String)> counts;
  final int? selectedCount;
  final ValueChanged<int>? onCount;

  /// Voting only: "Guest 1 of 3", how far through the shortlist, and the candidate.
  final String? progressLabel;
  final double? progress;
  final String? subject;
  final String? subjectDetail;

  /// Voting only: the candidate's picture (poster above the title, blurred art behind the page).
  final MediaItem? art;
  final List<TvListAction> buttons;
  final VoidCallback onClose;
}

/// One yes/no question.
@immutable
class TvConfirmRequest {
  const TvConfirmRequest({
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
    this.body,
    this.destructive = false,
  });

  final String title;
  final String? body;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
}

/// A dialog around his own form [body]; the caller reads the values from his own state after it is confirmed.
@immutable
class TvFormDialogRequest {
  const TvFormDialogRequest({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.cancelLabel,
    this.description,
    this.destructive = false,
  });

  final String title;
  final String? description;
  final Widget body;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
}

/// One row of the Requests list.
@immutable
class TvRequestRow {
  const TvRequestRow({required this.id, required this.title, required this.status, required this.is4k});

  final String id;
  final String title;

  /// His status words ("Pending approval", "Available in 4K" ...).
  final String status;
  final bool is4k;
}

/// The Requests tab: his filters (Discover and a category), his search text, the loaded rows and his methods.
@immutable
class TvRequestsRequest {
  const TvRequestsRequest({
    required this.title,
    required this.discover,
    required this.discoverLabel,
    required this.categories,
    required this.selectedCategory,
    required this.query,
    required this.rows,
    required this.loading,
    required this.failed,
    required this.hasMore,
    required this.revoked,
    required this.entryFocus,
    required this.onDiscover,
    required this.onCategory,
    required this.onSearch,
    required this.onRefresh,
    required this.onLoadMore,
    required this.onOpen,
  });

  final String title;
  final bool discover;
  final String discoverLabel;

  /// The categories as (id, label); [selectedCategory] is one of the ids.
  final List<(String, String)> categories;
  final String selectedCategory;
  final String query;
  final List<TvRequestRow> rows;
  final bool loading;
  final bool failed;
  final bool hasMore;

  /// The account lost its right to see requests.
  final bool revoked;

  /// The node his screen focuses when the tab opens; the page puts it on its first control.
  final FocusNode entryFocus;
  final ValueChanged<bool> onDiscover;
  final ValueChanged<String> onCategory;
  final ValueChanged<String> onSearch;
  final VoidCallback onRefresh;
  final VoidCallback onLoadMore;
  final ValueChanged<String> onOpen;
}

/// One button of a request's dialog.
@immutable
class TvRequestAction {
  const TvRequestAction({required this.label, required this.onPressed, this.primary = false});

  final String label;

  /// Null while busy.
  final VoidCallback? onPressed;
  final bool primary;
}

/// The dialog of one request: its status words, overview, an error line and his actions (Close first).
@immutable
class TvRequestDetailRequest {
  const TvRequestDetailRequest({
    required this.title,
    required this.status,
    required this.overview,
    required this.actions,
    this.error,
    this.busy = false,
  });

  final String title;
  final String status;
  final String overview;
  final String? error;
  final bool busy;
  final List<TvRequestAction> actions;
}

/// Who's watching: every profile, the active one, and the screen's actions.
@immutable
class TvProfilePickerRequest {
  const TvProfilePickerRequest({
    required this.profiles,
    required this.activeId,
    required this.loading,
    required this.switching,
    required this.requireSelection,
    required this.avatarUrlFor,
    required this.onPick,
    required this.onAdd,
    required this.onManage,
    required this.onShowLink,
    required this.onDelete,
    required this.onSignOut,
  });

  final List<Profile> profiles;
  final String? activeId;
  final bool loading;

  /// A switch is running (the screen covers itself until it is done).
  final bool switching;

  /// First run: a profile must be chosen; Back leaves the app.
  final bool requireSelection;
  final String? Function(String profileId) avatarUrlFor;
  final void Function(Profile profile) onPick;
  final VoidCallback onAdd;
  final void Function(Profile profile) onManage;
  final void Function(Profile profile) onShowLink;

  /// Local profiles only.
  final void Function(Profile profile) onDelete;

  /// Plex Home profiles with a parent account only.
  final void Function(Profile profile) onSignOut;
}

@immutable
class TvProfileSwitchingRequest {
  const TvProfileSwitchingRequest({this.profile, this.avatarUrl});

  /// The profile being switched to, when the screen knows it.
  final Profile? profile;
  final String? avatarUrl;
}

enum TvConnectionKind { plexAccount, plexAddress, jellyfin, emby, liveTv, borrow }

/// One way to add a connection.
@immutable
class TvConnectionOption {
  const TvConnectionOption({required this.kind, required this.title, required this.subtitle, required this.open});

  final TvConnectionKind kind;
  final String title;
  final String subtitle;
  final VoidCallback open;
}

@immutable
class TvAddConnectionRequest {
  const TvAddConnectionRequest({required this.title, required this.options, this.profileName});

  final String title;
  final String? profileName;
  final List<TvConnectionOption> options;
}

/// Adding a Plex account: the PIN flow widget (its waits come back through the Plex wait hook) and the busy state
/// after the code was accepted.
@immutable
class TvAddPlexAccountRequest {
  const TvAddPlexAccountRequest({required this.flow, required this.busy, this.error});

  /// Builds the flow; [idle] draws it when no code is running (after Back on the code page).
  final Widget Function({Widget Function(BuildContext context, VoidCallback startQr)? idle}) flow;
  final bool busy;
  final String? error;
}

/// A server found on the network.
@immutable
class TvFoundServer {
  const TvFoundServer({required this.name, required this.caption, required this.onUse});

  final String name;
  final String caption;
  final VoidCallback onUse;
}

@immutable
class TvAddDirectPlexRequest {
  const TvAddDirectPlexRequest({
    required this.title,
    required this.address,
    required this.token,
    required this.found,
    required this.searching,
    required this.busy,
    required this.onConnect,
    this.error,
    this.serverName,
    this.needsToken = false,
  });

  final String title;
  final TextEditingController address;
  final TextEditingController token;
  final List<TvFoundServer> found;
  final bool searching;
  final bool busy;
  final String? error;

  /// Set once the address answered.
  final String? serverName;
  final bool needsToken;
  final VoidCallback onConnect;
}

@immutable
class TvAddMediaBrowserRequest {
  const TvAddMediaBrowserRequest({
    required this.product,
    required this.address,
    required this.username,
    required this.password,
    required this.found,
    required this.searching,
    required this.busy,
    required this.onFindServer,
    required this.onSignIn,
    required this.onChangeServer,
    this.serverLine,
    this.error,
    this.onQuickConnect,
    this.quickConnectCode,
    this.onCancelQuickConnect,
  });

  /// "Jellyfin" or "Emby".
  final String product;
  final TextEditingController address;
  final TextEditingController username;
  final TextEditingController password;
  final List<TvFoundServer> found;
  final bool searching;
  final bool busy;
  final String? error;

  /// "tower.local:8096 · Jellyfin 10.10" once the address answered; null before.
  final String? serverLine;
  final VoidCallback onFindServer;
  final VoidCallback onSignIn;
  final VoidCallback onChangeServer;

  /// Null when the server has Quick Connect off (or the product has none).
  final VoidCallback? onQuickConnect;
  final String? quickConnectCode;
  final VoidCallback? onCancelQuickConnect;
}

@immutable
class TvAddLocalProfileRequest {
  const TvAddLocalProfileRequest({
    required this.name,
    required this.hasPin,
    required this.busy,
    required this.onSetPin,
    required this.onClearPin,
    required this.onCreate,
    required this.onCancel,
  });

  final TextEditingController name;
  final bool hasPin;
  final bool busy;
  final VoidCallback onSetPin;
  final VoidCallback onClearPin;
  final VoidCallback onCreate;
  final VoidCallback onCancel;
}

/// A connection another profile can lend.
@immutable
class TvBorrowCandidate {
  const TvBorrowCandidate({
    required this.ownerName,
    required this.ownerId,
    required this.label,
    required this.backend,
    required this.onBorrow,
  });

  final String ownerName;
  final String ownerId;
  final String label;
  final MediaBackend backend;
  final VoidCallback onBorrow;
}

@immutable
class TvBorrowConnectionRequest {
  const TvBorrowConnectionRequest({
    required this.profileName,
    required this.loading,
    required this.failed,
    required this.busy,
    required this.candidates,
    required this.onRetry,
  });

  final String profileName;
  final bool loading;
  final bool failed;
  final bool busy;
  final List<TvBorrowCandidate> candidates;
  final VoidCallback onRetry;
}

/// One row of a list page. [icon] names a glyph of the TV front end ("server", "folder", "alert").
@immutable
class TvListRow {
  const TvListRow({
    required this.icon,
    required this.label,
    this.caption,
    this.value,
    this.onPressed,
    this.warn = false,
  });

  final String icon;
  final String label;
  final String? caption;
  final String? value;

  /// Null: an information row, not focusable.
  final VoidCallback? onPressed;
  final bool warn;
}

@immutable
class TvListSection {
  const TvListSection({required this.rows, this.label});

  final String? label;
  final List<TvListRow> rows;
}

@immutable
class TvListPageRequest {
  const TvListPageRequest({required this.name, required this.title, required this.sections, this.sub});

  /// The surface name (for the legacy detector and tests).
  final String name;
  final String title;
  final String? sub;
  final List<TvListSection> sections;
}

/// The access gate: still loading, or the offer. Null callbacks are unavailable right now (busy, no price yet).
@immutable
class TvAccessGateRequest {
  const TvAccessGateRequest({
    required this.loading,
    this.trialEnded = false,
    this.description = '',
    this.error,
    this.note,
    this.price,
    this.offerTrial = false,
    this.trialNeedsRetry = false,
    this.onTrial,
    this.onBuy,
    this.onRetryPrice,
    this.onRestore,
    this.onRecoveryCode,
  });

  final bool loading;
  final bool trialEnded;
  final String description;
  final String? error;

  /// "Purchase pending" and similar.
  final String? note;
  final String? price;
  final bool offerTrial;
  final bool trialNeedsRetry;
  final VoidCallback? onTrial;
  final VoidCallback? onBuy;

  /// Set when the price failed to load (shown in place of buying).
  final VoidCallback? onRetryPrice;
  final VoidCallback? onRestore;

  /// LG builds: restore with a recovery code.
  final VoidCallback? onRecoveryCode;
}

/// Starting up: the status line and each saved server's state (null: still trying).
@immutable
class TvStartingRequest {
  const TvStartingRequest({required this.status, required this.servers, this.onWatchDownloads});

  final String status;
  final List<({String name, bool? connected})> servers;

  /// Go offline and watch downloads.
  final VoidCallback? onWatchDownloads;
}

/// Settings pages on TV: Keith's settings widgets hand their parts to these builders, which draw S3 rows when the
/// widget sits inside the TV settings pane and return null everywhere else (so the same page stays as it was on
/// phones, desktops and outside the pane).
@immutable
class TvSettingsHooks {
  const TvSettingsHooks({
    this.root,
    this.locked,
    this.page,
    this.group,
    this.row,
    this.segmented,
    this.helpHint,
    this.slider,
    this.organizer,
    this.editConnection,
    this.logs,
    this.iptvChannels,
    this.issueReport,
    this.form,
    this.cloudFiles,
    this.themeEditor,
  });

  /// The whole Settings screen on TV, built from the screen's own parts.
  final Widget? Function(BuildContext context, TvSettingsRootRequest request)? root;

  /// Settings while the active profile's PIN still has to be typed.
  final Widget? Function(BuildContext context, TvSettingsLockedRequest request)? locked;

  /// A page scaffold (FocusedScrollScaffold, and SettingsPage through it).
  final Widget? Function(BuildContext context, TvSettingsPageRequest request)? page;

  /// A group of rows with an optional label (SettingsGroup).
  final Widget? Function(BuildContext context, TvSettingsGroupRequest request)? group;

  /// One row: a list tile, or a switch row when [TvSettingsRowRequest.switchValue] is set.
  final Widget? Function(BuildContext context, TvSettingsRowRequest request)? row;

  /// A row with a few choices side by side (SegmentedSetting).
  final Widget? Function(BuildContext context, TvSettingsSegmentedRequest request)? segmented;

  /// The small explanation under a row (SettingsHelpHint).
  final Widget? Function(BuildContext context, String text)? helpHint;

  /// A slider (FocusableSlider).
  final Widget? Function(BuildContext context, TvSettingsSliderRequest request)? slider;

  /// The row organizer (TvRowOrganizerScreen): Keith keeps the d-pad logic and hands over what to draw.
  final Widget? Function(BuildContext context, TvSettingsOrganizerRequest request)? organizer;

  /// The edit-connection page (EditJellyfinConnectionScreen): Keith keeps the text, the save and the errors.
  final Widget? Function(BuildContext context, TvSettingsEditConnectionRequest request)? editConnection;

  /// The activity log (LogsScreen): Keith keeps the log buffer and the upload, copy, save and clear actions.
  final Widget? Function(BuildContext context, TvSettingsLogsRequest request)? logs;

  /// The IPTV channel list (IptvChannelsSettingsScreen): Keith keeps the lineup, the filters, the edit dialog and
  /// the lineup actions.
  final Widget? Function(BuildContext context, TvSettingsIptvChannelsRequest request)? iptvChannels;

  /// The report-a-problem page (IssueReportScreen): Keith builds the report link and runs open, copy and attach.
  final Widget? Function(BuildContext context, TvSettingsIssueReportRequest request)? issueReport;

  /// A settings form (the add or edit IPTV source screen): Keith keeps the controllers, the validation, the
  /// conditional fields and the save; the page paints [TvSettingsFormRequest.fields] in order.
  final Widget? Function(BuildContext context, TvSettingsFormRequest request)? form;

  /// The cloud files browser (RemoteCloudFilesScreen): Keith keeps the listing, paging and playing.
  final Widget? Function(BuildContext context, TvSettingsCloudFilesRequest request)? cloudFiles;

  /// The custom theme editor (CustomThemeEditorScreen): Keith keeps the draft palette, the colour maths, the
  /// contrast checks, the preview and the save.
  final Widget? Function(BuildContext context, TvSettingsThemeEditorRequest request)? themeEditor;
}

/// One colour of the palette being edited.
@immutable
class TvSettingsThemeSlot {
  const TvSettingsThemeSlot({
    required this.id,
    required this.label,
    required this.color,
    required this.hex,
    required this.selected,
    required this.warning,
  });

  final String id;
  final String label;
  final Color color;
  final String hex;
  final bool selected;

  /// The colour is part of a pair with too little contrast.
  final bool warning;
}

/// A ready-made colour for the selected slot, taken from another theme.
@immutable
class TvSettingsThemeSwatch {
  const TvSettingsThemeSwatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onPressed;
}

/// What the custom theme editor draws. The channel values are the selected slot's colour in HSV (hue 0 to 360, the
/// rest 0 to 1); [onChannel] takes `hue`, `saturation`, `value` or `alpha` and the new value.
@immutable
class TvSettingsThemeEditorRequest {
  const TvSettingsThemeEditorRequest({
    required this.slots,
    required this.onSelect,
    required this.selectedLabel,
    required this.hex,
    required this.hexValid,
    required this.onHex,
    required this.hue,
    required this.saturation,
    required this.value,
    required this.alpha,
    required this.onChannel,
    required this.warnings,
    required this.swatches,
    required this.preview,
    required this.onStartFrom,
    required this.onSave,
    required this.onCancel,
    this.onReset,
  });

  final List<TvSettingsThemeSlot> slots;
  final ValueChanged<String> onSelect;
  final String selectedLabel;
  final String hex;
  final bool hexValid;

  /// A hex colour typed in the page.
  final ValueChanged<String> onHex;
  final double hue;
  final double saturation;
  final double value;
  final double alpha;
  final void Function(String channel, double value) onChannel;

  /// Contrast problems of the selected colour, as sentences.
  final List<String> warnings;
  final List<TvSettingsThemeSwatch> swatches;

  /// Keith's preview of the draft (an app bar, cards, a button and more), drawn in the draft palette.
  final Widget preview;
  final VoidCallback onStartFrom;
  final VoidCallback? onSave;
  final VoidCallback onCancel;

  /// Null while there is nothing to reset.
  final VoidCallback? onReset;
}

/// One folder or video in the cloud files browser.
@immutable
class TvSettingsCloudFile {
  const TvSettingsCloudFile({
    required this.id,
    required this.name,
    required this.isFolder,
    this.sizeLabel,
    this.busy = false,
  });

  final String id;
  final String name;
  final bool isFolder;

  /// The file size as text ("18.2 GB"); null for folders.
  final String? sizeLabel;

  /// The file is being prepared for playing.
  final bool busy;
}

/// What the cloud files browser draws.
@immutable
class TvSettingsCloudFilesRequest {
  const TvSettingsCloudFilesRequest({
    required this.title,
    required this.account,
    required this.items,
    required this.loading,
    required this.failed,
    required this.empty,
    required this.loadingMore,
    required this.moreFailed,
    required this.hasMore,
    required this.onOpen,
    required this.onRefresh,
    required this.onLoadMore,
    this.onManage,
  });

  final String title;

  /// "Service - signed in as ...", or just the service.
  final String account;
  final List<TvSettingsCloudFile> items;
  final bool loading;
  final bool failed;
  final bool empty;
  final bool loadingMore;
  final bool moreFailed;
  final bool hasMore;
  final ValueChanged<String> onOpen;

  /// Reloads the list; null while it cannot run.
  final VoidCallback? onRefresh;
  final VoidCallback? onLoadMore;

  /// Opens the connections settings; null when this browser has no way there.
  final VoidCallback? onManage;
}

/// One entry of a settings form.
@immutable
sealed class TvSettingsFormField {
  const TvSettingsFormField();
}

/// A text field kept in Keith's [controller]. [onChanged] runs after the page changes the text.
final class TvSettingsFormText extends TvSettingsFormField {
  const TvSettingsFormText({
    required this.label,
    required this.controller,
    this.placeholder,
    this.helper,
    this.obscure = false,
    this.lines = false,
    this.onChanged,
    this.error,
  });

  final String label;

  /// Why the text was refused.
  final String? error;
  final TextEditingController controller;
  final String? placeholder;
  final String? helper;
  final bool obscure;

  /// One entry per line in the controller (the page edits them as a space-separated list).
  final bool lines;
  final ValueChanged<String>? onChanged;
}

/// A one-of-many choice; [onChanged] is null while the form is busy.
final class TvSettingsFormChoice extends TvSettingsFormField {
  const TvSettingsFormChoice({
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.caption,
  });

  final String label;
  final List<(String, String)> options;
  final String value;
  final String? caption;
  final ValueChanged<String>? onChanged;
}

/// A yes or no row; [onChanged] is null while the form is busy.
final class TvSettingsFormSwitch extends TvSettingsFormField {
  const TvSettingsFormSwitch({required this.label, required this.value, required this.onChanged, this.caption});

  final String label;
  final String? caption;
  final bool value;
  final ValueChanged<bool>? onChanged;
}

/// A row that runs an action (pick a file, fill an example).
final class TvSettingsFormButton extends TvSettingsFormField {
  const TvSettingsFormButton({required this.label, required this.onPressed, this.caption});

  final String label;
  final String? caption;
  final VoidCallback? onPressed;
}

/// Two short text fields next to each other (a user name and its password).
final class TvSettingsFormPair extends TvSettingsFormField {
  const TvSettingsFormPair(this.first, this.second);

  final TvSettingsFormText first;
  final TvSettingsFormText second;
}

/// Any number of [options], ticked in a side panel; [onToggle] is null while the form is busy.
final class TvSettingsFormMulti extends TvSettingsFormField {
  const TvSettingsFormMulti({
    required this.label,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  final String label;
  final List<(String, String)> options;
  final Set<String> selected;
  final void Function(String value, bool on)? onToggle;
}

/// Fields that are rarely needed, folded away until opened (or until one of them was refused).
final class TvSettingsFormMore extends TvSettingsFormField {
  const TvSettingsFormMore(this.fields);

  final List<TvSettingsFormField> fields;
}

/// A line of explanation under or between fields.
final class TvSettingsFormNote extends TvSettingsFormField {
  const TvSettingsFormNote(this.text);

  final String text;
}

/// A heading for the fields that follow.
final class TvSettingsFormHeading extends TvSettingsFormField {
  const TvSettingsFormHeading(this.text);

  final String text;
}

/// What a settings form draws.
@immutable
class TvSettingsFormRequest {
  const TvSettingsFormRequest({
    required this.title,
    required this.fields,
    required this.primaryLabel,
    required this.onPrimary,
    required this.busy,
    this.message,
    this.messageIsError = true,
  });

  final String title;
  final List<TvSettingsFormField> fields;

  /// The save button; [onPrimary] is null while it cannot run.
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final bool busy;

  /// A line above the fields: a problem or a status.
  final String? message;
  final bool messageIsError;
}

/// What the report-a-problem page draws. [link] is null while the app details are still loading.
@immutable
class TvSettingsIssueReportRequest {
  const TvSettingsIssueReportRequest({
    required this.link,
    required this.logId,
    required this.onOpen,
    required this.onCopy,
    required this.onAttachLogs,
  });

  /// The prefilled report address (also the QR code's content).
  final String? link;

  /// The id of the activity log attached so far.
  final String? logId;
  final VoidCallback? onOpen;
  final VoidCallback? onCopy;
  final VoidCallback onAttachLogs;
}

/// One channel of an IPTV source as the list shows it.
@immutable
class TvSettingsIptvChannel {
  const TvSettingsIptvChannel({
    required this.id,
    required this.title,
    required this.hidden,
    required this.locked,
    this.number,
    this.group,
  });

  final String id;
  final String title;
  final String? number;
  final String? group;
  final bool hidden;

  /// The channel or its group is locked behind the profile PIN.
  final bool locked;
}

/// What the IPTV channel list draws. [channels] already carry Keith's search and group filters.
@immutable
class TvSettingsIptvChannelsRequest {
  const TvSettingsIptvChannelsRequest({
    required this.channels,
    required this.totalCount,
    required this.shownCount,
    required this.loading,
    required this.busy,
    required this.search,
    required this.onSearch,
    required this.groupOptions,
    required this.groupValue,
    required this.onGroup,
    required this.hasLowBandwidth,
    required this.hideLowBandwidth,
    required this.onHideLowBandwidth,
    required this.actions,
    required this.onAction,
    required this.onRefresh,
    required this.onToggle,
    required this.onEdit,
    required this.credit,
  });

  final List<TvSettingsIptvChannel> channels;

  /// Channels in the source, and how many of them are shown in the guide.
  final int totalCount;
  final int shownCount;
  final bool loading;

  /// A save or lineup action is running.
  final bool busy;
  final String search;
  final ValueChanged<String> onSearch;

  /// The group filter: (value, label) pairs, the current value and the setter.
  final List<(String, String)> groupOptions;
  final String groupValue;
  final ValueChanged<String> onGroup;
  final bool hasLowBandwidth;
  final bool hideLowBandwidth;
  final ValueChanged<bool> onHideLowBandwidth;

  /// The lineup actions of Keith's menu (id, label); null when none can run now.
  final List<(String, String)>? actions;
  final ValueChanged<String> onAction;
  final VoidCallback onRefresh;

  /// Shows or hides a channel (Keith's switch).
  final ValueChanged<String> onToggle;

  /// Keith's edit dialog: name, group, guide id, hide, locks.
  final ValueChanged<String> onEdit;

  /// Keith's credit line for the picker.
  final Widget credit;
}

/// One entry of the activity log, newest first. [level] is 0 for notes, 1 for warnings and 2 for errors.
@immutable
class TvSettingsLogEntry {
  const TvSettingsLogEntry({required this.time, required this.level, required this.message, this.detail});

  final DateTime time;
  final int level;
  final String message;

  /// The error and the stack trace, when the entry has them.
  final String? detail;
}

/// What the activity log draws. The actions are Keith's own; the ones that need entries are null when there is
/// nothing to act on.
@immutable
class TvSettingsLogsRequest {
  const TvSettingsLogsRequest({
    required this.entries,
    required this.deviceInfo,
    required this.startupFailure,
    required this.onRefresh,
    this.onUpload,
    this.onCopy,
    this.onSave,
    this.onClear,
  });

  final List<TvSettingsLogEntry> entries;
  final String deviceInfo;

  /// The record of a launch that failed the startup gate, when there is one.
  final String? startupFailure;
  final VoidCallback onRefresh;
  final VoidCallback? onUpload;
  final VoidCallback? onCopy;
  final VoidCallback? onSave;
  final VoidCallback? onClear;
}

/// What the edit-connection page draws: the address text lives in Keith's controller; [onSave] tests the address
/// and saves it, [onRemove] (when the screen was opened from a profile) runs Keith's remove-connection flow.
@immutable
class TvSettingsEditConnectionRequest {
  const TvSettingsEditConnectionRequest({
    required this.serverName,
    required this.product,
    required this.controller,
    required this.busy,
    required this.error,
    required this.onSave,
    required this.onCancel,
    this.onRemove,
  });

  final String serverName;
  final String product;
  final TextEditingController controller;
  final bool busy;
  final String? error;
  final VoidCallback onSave;
  final VoidCallback onCancel;
  final VoidCallback? onRemove;
}

@immutable
class TvSettingsSliderRequest {
  const TvSettingsSliderRequest({
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    this.onChanged,
    this.onChangeEnd,
    this.label,
    this.format,
    this.focusNode,
    this.autofocus = false,
  });

  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;
  final String? label;

  /// The value as words ("120%"); null shows the number.
  final String Function(double value)? format;
  final FocusNode? focusNode;
  final bool autofocus;
}

@immutable
class TvSettingsPageRequest {
  const TvSettingsPageRequest({required this.title, required this.slivers, this.actions, this.onBackPressed});

  final Widget title;
  final List<Widget> slivers;
  final List<Widget>? actions;
  final VoidCallback? onBackPressed;
}

@immutable
class TvSettingsGroupRequest {
  const TvSettingsGroupRequest({required this.children, this.title});

  final String? title;
  final List<Widget> children;
}

@immutable
class TvSettingsRowRequest {
  const TvSettingsRowRequest({
    this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.selected = false,
    this.focusNode,
    this.autofocus = false,
    this.switchValue,
    this.onSwitch,
    this.checkbox = false,
    this.info = false,
  });

  final Widget? title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final bool selected;
  final FocusNode? focusNode;
  final bool autofocus;

  /// Set for a switch row.
  final bool? switchValue;
  final ValueChanged<bool>? onSwitch;

  /// The switch is a checkbox (tick lists).
  final bool checkbox;

  /// Words only: nothing happens on OK (the row still takes focus so the page can scroll to it).
  final bool info;
}

@immutable
class TvSettingsSegmentedRequest {
  const TvSettingsSegmentedRequest({
    required this.title,
    required this.labels,
    required this.selected,
    required this.onSelect,
    this.description = '',
  });

  final String title;
  final String description;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
}

/// The parts of the Settings screen, in the screen's own order. A part the screen does not show here (no libraries,
/// no update check on this device and so on) is left out of [TvSettingsRootRequest.parts].
enum TvSettingsPart {
  supporter,
  general,
  appearance,
  playback,
  parental,
  mediaSessions,
  manageLibraries,
  services,
  newEpisodes,
  household,
  addConnection,
  liveTvSources,
  profiles,
  accountPreferences,
  downloads,
  screenshots,
  controls,
  advanced,
  updates,
  backup,
  about,
}

@immutable
class TvSettingsRootRequest {
  const TvSettingsRootRequest({required this.parts, required this.attachFocus, this.onSearch});

  /// Opens the shared, profile-aware settings catalog.
  final VoidCallback? onSearch;

  /// Each part as the screen builds it (a row or a group of rows).
  final Map<TvSettingsPart, WidgetBuilder> parts;

  /// The TV page hands the screen its "focus the page" action (null when it goes away), so the shell's focus
  /// requests reach it.
  final void Function(VoidCallback? focus) attachFocus;
}

@immutable
class TvSettingsLockedRequest {
  const TvSettingsLockedRequest({required this.checking, required this.onUnlock});

  /// The PIN question is open.
  final bool checking;
  final VoidCallback onUnlock;
}

/// One row of the row organizer.
@immutable
class TvSettingsOrganizerEntry {
  const TvSettingsOrganizerEntry({
    required this.key,
    required this.title,
    this.subtitle,
    this.movable = true,
    this.actions = const [],
  });

  final String key;
  final String title;
  final String? subtitle;
  final bool movable;
  final List<TvSettingsOrganizerAction> actions;
}

/// One inline button of an organizer row: a toggle when [value] is set, a plain action otherwise.
@immutable
class TvSettingsOrganizerAction {
  const TvSettingsOrganizerAction({
    required this.label,
    required this.enabled,
    required this.destructive,
    this.value,
    this.armedLabel,
  });

  final String label;
  final bool? value;
  final bool enabled;
  final bool destructive;

  /// Set while the first press of a confirm action has armed it.
  final String? armedLabel;
}

/// What the TV row organizer draws: Keith's screen owns the cursor and the keys (up/down, left/right, OK to pick
/// up or run, Back to put back); the builder only paints this state and forwards taps.
@immutable
class TvSettingsOrganizerRequest {
  const TvSettingsOrganizerRequest({
    required this.title,
    required this.hint,
    required this.entries,
    required this.row,
    required this.column,
    required this.moving,
    required this.canReorder,
    required this.emptyText,
    required this.rowKey,
    required this.onTapRow,
    required this.onTapAction,
    required this.keys,
  });

  final String title;

  /// The line that says what the keys do (it changes while a row is picked up).
  final String hint;
  final List<TvSettingsOrganizerEntry> entries;

  /// The row under the cursor and its column (0 is the row, 1 and up are its buttons).
  final int row;
  final int column;

  /// The index of the row picked up, if any.
  final int? moving;
  final bool canReorder;
  final String emptyText;

  /// A key for the row of an entry (the screen scrolls it into view).
  final GlobalKey Function(String entryKey) rowKey;
  final void Function(int row) onTapRow;
  final void Function(int row, int column) onTapAction;

  /// Wraps what is drawn in Keith's key handler (the cursor lives in his screen, so the page draws its own focus).
  final Widget Function(Widget child) keys;
}

/// The answer of a container picker that asks for a new container.
const String kCreateNewContainer = '_create_new';

/// One playlist or collection in a picker.
@immutable
class TvContainerEntry {
  const TvContainerEntry({
    required this.id,
    required this.title,
    this.itemCount,
    this.smart = false,
    this.enabled = true,
  });

  final String id;
  final String title;
  final int? itemCount;

  /// A smart playlist (shown, never chosen).
  final bool smart;
  final bool enabled;
}

/// A page of containers: his loader's page, mapped to entries. [totalCount] is the server's count.
@immutable
class TvContainerPage {
  const TvContainerPage({required this.entries, required this.totalCount});

  final List<TvContainerEntry> entries;
  final int totalCount;
}

/// Pick a playlist or collection to add a title to, or ask for a new one. [loadPage] is his paged loader (start and
/// size in, a page out); the picker loads it as far as the viewer scrolls or searches.
@immutable
class TvContainerPickerRequest {
  const TvContainerPickerRequest({
    required this.title,
    required this.searchHint,
    required this.emptyMessage,
    required this.collection,
    required this.loadPage,
  });

  final String title;
  final String searchHint;
  final String emptyMessage;

  /// A collection picker (otherwise a playlist picker).
  final bool collection;
  final Future<TvContainerPage> Function(int start, int size) loadPage;
}

/// One place a title can be opened: a streaming source or an official site.
@immutable
class TvAccessRow {
  const TvAccessRow({
    required this.id,
    required this.name,
    required this.caption,
    this.domain,
    this.preferred = false,
    this.onOpen,
    this.onTogglePreferred,
    this.onEditPlan,
  });

  final String id;
  final String name;
  final String? domain;
  final String caption;
  final bool preferred;

  /// Null when the row cannot be opened.
  final VoidCallback? onOpen;
  final VoidCallback? onTogglePreferred;
  final VoidCallback? onEditPlan;
}

@immutable
class TvAccessGroup {
  const TvAccessGroup({required this.label, required this.rows, this.note});

  final String label;
  final List<TvAccessRow> rows;
  final String? note;
}

/// The Where to watch / Links page: his state (country, saved favourites and plans, Watchmode lookup) and methods.
@immutable
class TvExternalAccessRequest {
  const TvExternalAccessRequest({
    required this.title,
    required this.creator,
    required this.query,
    required this.onQuery,
    required this.country,
    required this.countries,
    required this.savingCountry,
    required this.onCountry,
    required this.loading,
    required this.groups,
  });

  final String title;
  final String creator;
  final String query;
  final ValueChanged<String> onQuery;
  final String country;
  final List<String> countries;
  final bool savingCountry;
  final ValueChanged<String> onCountry;

  /// The availability lookup is still running.
  final bool loading;

  /// Streaming sources first (when found), then the site lists, already filtered and sorted.
  final List<TvAccessGroup> groups;
}

/// One row of the rating sheet: the server (stars, or a favourite where it has no stars) or a connected tracker.
@immutable
class TvRatingRow {
  const TvRatingRow({
    required this.id,
    required this.title,
    required this.subtitle,
    this.leading,
    this.units,
    this.favorite,
    this.loading = false,
    this.status,
    this.statusError = false,
    this.enabled = true,
    required this.onDecrease,
    required this.onIncrease,
    required this.onSubmit,
  });

  final String id;
  final String title;
  final String subtitle;
  final Widget? leading;

  /// Half-star units 0..10 for a star row; null for a favourite row.
  final int? units;

  /// The favourite state of a favourite row; null for a star row.
  final bool? favorite;
  final bool loading;

  /// The last save result ("Saved", "Not available", ...), shown on the row.
  final String? status;
  final bool statusError;
  final bool enabled;

  /// Left and Right on the row (one half star down or up; favourite off or on).
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  /// OK on the row: save now.
  final VoidCallback onSubmit;
}

@immutable
class TvRatingRequest {
  const TvRatingRequest({required this.title, required this.rows, required this.emptyNote});

  final String title;
  final List<TvRatingRow> rows;

  /// Shown under the rows when no tracker is connected.
  final String emptyNote;
}

/// One filter of a [TvFilterRequest]: a single choice from [options] (value null = no filter).
@immutable
class TvFilterSection {
  const TvFilterSection({required this.id, required this.title, required this.options, this.current});

  final String id;
  final String title;
  final List<(String? value, String label)> options;
  final String? current;
}

/// A sheet of filters (single choice each) with extra actions and an Apply button.
@immutable
class TvFilterRequest {
  const TvFilterRequest({
    required this.title,
    required this.sections,
    required this.applyLabel,
    this.actions = const [],
    this.emptyNote,
  });

  final String title;
  final List<TvFilterSection> sections;
  final String applyLabel;

  /// Extra rows below the filters: (id, label, glyph). Pressing one closes the sheet with [TvFilterResult.action].
  final List<(String id, String label, String glyph)> actions;

  /// Shown when no section has options.
  final String? emptyNote;
}

@immutable
class TvFilterResult {
  const TvFilterResult({required this.values, this.action});

  /// Section id to the chosen value (null = no filter).
  final Map<String, String?> values;

  /// The extra action pressed, or null when Apply was.
  final String? action;
}

/// One setting of the DVR record options: [kind] is `toggle`, `choice`, `number` or `text`; [value] is its shown value.
@immutable
class TvRecordSetting {
  const TvRecordSetting({
    required this.id,
    required this.label,
    required this.kind,
    required this.value,
    required this.onChanged,
    this.summary,
    this.on = false,
    this.choices = const [],
    this.chosen,
  });

  final String id;
  final String label;
  final String? summary;
  final String kind;
  final String value;
  final bool on;

  /// (value, label) pairs of a `choice` setting and the value that is set now.
  final List<(String value, String label)> choices;
  final String? chosen;

  /// Takes a bool (toggle), a choice value (choice), an int or null (number) or the text (text).
  final void Function(Object? value) onChanged;
}

/// Everything the DVR record options sheet shows and does, from his state.
@immutable
class TvRecordOptionsModel {
  const TvRecordOptionsModel({
    required this.title,
    required this.subtitle,
    required this.entryLabels,
    required this.entryIndex,
    required this.onEntry,
    required this.targetLabel,
    required this.onTarget,
    required this.settings,
    required this.emptyNote,
    required this.saving,
    required this.saveLabel,
    required this.onSave,
    required this.onCancel,
  });

  final String title;
  final String subtitle;
  final List<String> entryLabels;
  final int entryIndex;
  final void Function(int index) onEntry;

  /// The "Save to" row: empty label = none; [onTarget] null = shown but fixed.
  final String targetLabel;
  final VoidCallback? onTarget;
  final List<TvRecordSetting> settings;
  final String emptyNote;
  final bool saving;
  final String saveLabel;
  final VoidCallback onSave;
  final VoidCallback onCancel;
}

@immutable
class TvLibraryAdminAction {
  const TvLibraryAdminAction({required this.value, required this.label, this.isDestructive = false});

  final String value;
  final String label;
  final bool isDestructive;
}

@immutable
class TvManageLibrariesRequest {
  const TvManageLibrariesRequest({
    required this.libraries,
    required this.hiddenKeys,
    required this.onReorder,
    required this.onToggleVisibility,
    required this.getAdminActions,
    required this.onAdminAction,
  });

  final List<MediaLibrary> libraries;
  final Set<String> hiddenKeys;
  final void Function(List<MediaLibrary> reordered) onReorder;
  final Future<void> Function(MediaLibrary library) onToggleVisibility;
  final List<TvLibraryAdminAction> Function(MediaLibrary library) getAdminActions;
  final Future<void> Function(String action, MediaLibrary library) onAdminAction;
}

@immutable
class TvCatalogAction {
  const TvCatalogAction({
    required this.id,
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final String id;
  final String glyph;
  final String label;
  final VoidCallback onPressed;
  final bool primary;
}

@immutable
class TvCatalogPerson {
  const TvCatalogPerson({required this.name, this.role, this.photoUrl, this.onOpen});

  final String name;
  final String? role;
  final String? photoUrl;
  final VoidCallback? onOpen;
}

@immutable
class TvCatalogCopy {
  const TvCatalogCopy({required this.title, required this.subtitle, required this.onOpen});

  final String title;
  final String subtitle;
  final VoidCallback onOpen;
}

@immutable
class TvCatalogDetailRequest {
  const TvCatalogDetailRequest({
    required this.title,
    this.tagline,
    required this.metaLine,
    this.genres = const [],
    this.overview,
    this.backdropUrl,
    this.posterUrl,
    this.ratingBadge,
    this.actions = const [],
    this.libraryCopies = const [],
    this.cast = const [],
    this.facts = const [],
    required this.onBack,
  });

  final String title;
  final String? tagline;
  final String metaLine;
  final List<String> genres;
  final String? overview;
  final String? backdropUrl;
  final String? posterUrl;
  final String? ratingBadge;
  final List<TvCatalogAction> actions;
  final List<TvCatalogCopy> libraryCopies;
  final List<TvCatalogPerson> cast;
  final List<(String label, String value)> facts;
  final VoidCallback onBack;
}

@immutable
class TvPhotoAlbumRequest {
  const TvPhotoAlbumRequest({
    required this.title,
    required this.totalCount,
    required this.itemAt,
    required this.loading,
    this.error,
    required this.onEnsureLoaded,
    required this.onOpenItem,
    required this.onStartSlideshow,
    required this.onBack,
  });

  final String title;
  final int totalCount;
  final MediaItem? Function(int index) itemAt;
  final bool loading;
  final String? error;
  final void Function(int index) onEnsureLoaded;
  final void Function(MediaItem item) onOpenItem;
  final VoidCallback? onStartSlideshow;
  final VoidCallback onBack;
}

enum TvWatchTogetherView { lobby, connecting, room }

@immutable
class TvWatchTogetherRequest {
  const TvWatchTogetherRequest({
    required this.view,
    this.error,
    this.attempt,
    required this.onCreate,
    required this.onJoin,
    required this.onCancelConnect,
    required this.lobbyRecentWidget,
    required this.roomLeftWidgets,
    required this.roomRightWidgets,
  });

  final TvWatchTogetherView view;
  final String? error;
  final String? attempt;
  final VoidCallback onCreate;
  final VoidCallback onJoin;
  final VoidCallback onCancelConnect;
  final Widget lobbyRecentWidget;
  final List<Widget> roomLeftWidgets;
  final List<Widget> roomRightWidgets;
}

@immutable
class TvIptvVodEpisode {
  const TvIptvVodEpisode({required this.title, required this.subtitle, this.thumbUrl, required this.onPlay});

  final String title;
  final String subtitle;
  final String? thumbUrl;
  final VoidCallback onPlay;
}

@immutable
class TvIptvVodDetailRequest {
  const TvIptvVodDetailRequest({
    required this.title,
    required this.metaLine,
    this.plot,
    this.backdropUrl,
    this.posterUrl,
    this.codecBadge,
    this.playing = false,
    this.loading = false,
    this.onPlayMovie,
    this.seasons = const [],
    this.selectedSeason,
    this.onSelectSeason,
    this.episodes = const [],
  });

  final String title;
  final String metaLine;
  final String? plot;
  final String? backdropUrl;
  final String? posterUrl;
  final String? codecBadge;
  final bool playing;
  final bool loading;
  final VoidCallback? onPlayMovie;
  final List<int> seasons;
  final int? selectedSeason;
  final ValueChanged<int>? onSelectSeason;
  final List<TvIptvVodEpisode> episodes;
}
