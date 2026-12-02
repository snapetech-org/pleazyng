///
/// Generated file. Do not edit.
///
// coverage:ignore-file
// ignore_for_file: type=lint, unused_import
// dart format off

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';
import 'package:plezy/i18n/locale_preferences.dart';
import 'package:slang/generated.dart';
import 'strings.g.dart';
import 'strings_fr.g.dart';
import 'package:plezy/utils/apple_store_profile.dart';

// Path: <root>
class TranslationsFrCa extends TranslationsFr with BaseTranslations<AppLocale, Translations> {
	/// You can call this constructor and build your own translation instance of this locale.
	/// Constructing via the enum [AppLocale.build] is preferred.
	TranslationsFrCa({Map<String, Node>? overrides, PluralResolver? cardinalResolver, PluralResolver? ordinalResolver, TranslationMetadata<AppLocale, Translations>? meta})
		: assert(overrides == null, 'Set "translation_overrides: true" in order to enable this feature.'),
		  $meta = meta ?? TranslationMetadata(
		    locale: AppLocale.frCa,
		    overrides: overrides ?? {},
		    cardinalResolver: cardinalResolver,
		    ordinalResolver: ordinalResolver,
		  ),
		  super(cardinalResolver: cardinalResolver, ordinalResolver: ordinalResolver) {
		super.$meta.setFlatMapFunction($meta.getTranslation); // copy base translations to super.$meta
		$meta.setFlatMapFunction(_flatMapFunction);
	}

	/// Metadata for the translations of <fr-CA>.
	@override final TranslationMetadata<AppLocale, Translations> $meta;

	/// Access flat map
	@override dynamic operator[](String key) => $meta.getTranslation(key) ?? super.$meta.getTranslation(key);

	late final TranslationsFrCa _root = this; // ignore: unused_field

	@override 
	TranslationsFrCa $copyWith({TranslationMetadata<AppLocale, Translations>? meta}) => TranslationsFrCa(meta: meta ?? this.$meta);

	// Translations
	@override late final _Translations$iptv$fr_CA iptv = _Translations$iptv$fr_CA._(_root);
	@override late final _Translations$appIcon$fr_CA appIcon = _Translations$appIcon$fr_CA._(_root);
	@override late final _Translations$auth$fr_CA auth = _Translations$auth$fr_CA._(_root);
	@override late final _Translations$common$fr_CA common = _Translations$common$fr_CA._(_root);
	@override late final _Translations$screens$fr_CA screens = _Translations$screens$fr_CA._(_root);
	@override late final _Translations$settings$fr_CA settings = _Translations$settings$fr_CA._(_root);
	@override late final _Translations$themeEditor$fr_CA themeEditor = _Translations$themeEditor$fr_CA._(_root);
	@override late final _Translations$search$fr_CA search = _Translations$search$fr_CA._(_root);
	@override late final _Translations$hotkeys$fr_CA hotkeys = _Translations$hotkeys$fr_CA._(_root);
	@override late final _Translations$fileInfo$fr_CA fileInfo = _Translations$fileInfo$fr_CA._(_root);
	@override late final _Translations$mediaMenu$fr_CA mediaMenu = _Translations$mediaMenu$fr_CA._(_root);
	@override late final _Translations$rateSheet$fr_CA rateSheet = _Translations$rateSheet$fr_CA._(_root);
	@override late final _Translations$accessibility$fr_CA accessibility = _Translations$accessibility$fr_CA._(_root);
	@override late final _Translations$videoControls$fr_CA videoControls = _Translations$videoControls$fr_CA._(_root);
	@override late final _Translations$messages$fr_CA messages = _Translations$messages$fr_CA._(_root);
	@override late final _Translations$subtitlingStyling$fr_CA subtitlingStyling = _Translations$subtitlingStyling$fr_CA._(_root);
	@override late final _Translations$mpvConfig$fr_CA mpvConfig = _Translations$mpvConfig$fr_CA._(_root);
	@override late final _Translations$profiles$fr_CA profiles = _Translations$profiles$fr_CA._(_root);
	@override late final _Translations$accountPreferences$fr_CA accountPreferences = _Translations$accountPreferences$fr_CA._(_root);
	@override late final _Translations$discover$fr_CA discover = _Translations$discover$fr_CA._(_root);
	@override late final _Translations$libraries$fr_CA libraries = _Translations$libraries$fr_CA._(_root);
	@override late final _Translations$hubDetail$fr_CA hubDetail = _Translations$hubDetail$fr_CA._(_root);
	@override late final _Translations$navigation$fr_CA navigation = _Translations$navigation$fr_CA._(_root);
	@override late final _Translations$explore$fr_CA explore = _Translations$explore$fr_CA._(_root);
	@override late final _Translations$liveTv$fr_CA liveTv = _Translations$liveTv$fr_CA._(_root);
	@override late final _Translations$collections$fr_CA collections = _Translations$collections$fr_CA._(_root);
	@override late final _Translations$playlists$fr_CA playlists = _Translations$playlists$fr_CA._(_root);
	@override late final _Translations$music$fr_CA music = _Translations$music$fr_CA._(_root);
	@override late final _Translations$watchTogether$fr_CA watchTogether = _Translations$watchTogether$fr_CA._(_root);
	@override late final _Translations$downloads$fr_CA downloads = _Translations$downloads$fr_CA._(_root);
	@override late final _Translations$companionRemote$fr_CA companionRemote = _Translations$companionRemote$fr_CA._(_root);
	@override late final _Translations$videoSettings$fr_CA videoSettings = _Translations$videoSettings$fr_CA._(_root);
	@override late final _Translations$performanceOverlay$fr_CA performanceOverlay = _Translations$performanceOverlay$fr_CA._(_root);
	@override late final _Translations$externalPlayer$fr_CA externalPlayer = _Translations$externalPlayer$fr_CA._(_root);
	@override late final _Translations$metadataEdit$fr_CA metadataEdit = _Translations$metadataEdit$fr_CA._(_root);
	@override late final _Translations$matchScreen$fr_CA matchScreen = _Translations$matchScreen$fr_CA._(_root);
	@override late final _Translations$seerr$fr_CA seerr = _Translations$seerr$fr_CA._(_root);
	@override late final _Translations$services$fr_CA services = _Translations$services$fr_CA._(_root);
	@override late final _Translations$addServer$fr_CA addServer = _Translations$addServer$fr_CA._(_root);
	@override late final _Translations$watchLink$fr_CA watchLink = _Translations$watchLink$fr_CA._(_root);
	@override late final _Translations$homeLayout$fr_CA homeLayout = _Translations$homeLayout$fr_CA._(_root);
	@override late final _Translations$fileSources$fr_CA fileSources = _Translations$fileSources$fr_CA._(_root);
	@override late final _Translations$householdSetup$fr_CA householdSetup = _Translations$householdSetup$fr_CA._(_root);
	@override late final _Translations$issueReport$fr_CA issueReport = _Translations$issueReport$fr_CA._(_root);
	@override late final _Translations$romm$fr_CA romm = _Translations$romm$fr_CA._(_root);
	@override late final _Translations$subtitleCapture$fr_CA subtitleCapture = _Translations$subtitleCapture$fr_CA._(_root);
	@override late final _Translations$musicTools$fr_CA musicTools = _Translations$musicTools$fr_CA._(_root);
	@override late final _Translations$musicExperience$fr_CA musicExperience = _Translations$musicExperience$fr_CA._(_root);
	@override late final _Translations$subtitleAiUi$fr_CA subtitleAiUi = _Translations$subtitleAiUi$fr_CA._(_root);
	@override late final _Translations$bookmarkMigration$fr_CA bookmarkMigration = _Translations$bookmarkMigration$fr_CA._(_root);
	@override late final _Translations$lending$fr_CA lending = _Translations$lending$fr_CA._(_root);
}

// Path: iptv
class _Translations$iptv$fr_CA extends Translations$iptv$fr {
	_Translations$iptv$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get backupFeeds => 'Sources de secours par ordre de lecture';
	@override String get lineupOrder => 'Ordre des chaînes';
	@override String get orderChanged => 'L’ordre des chaînes a changé. Vérifiez-le et réessayez.';
	@override String get localPlaylist => 'Fichier M3U';
	@override String get pastePlaylist => 'Coller le texte de la liste';
	@override String get playlistBase => 'URL de base pour les liens relatifs (facultatif)';
	@override String get localPlaylistHelp => 'Importez une copie privée d’une liste de chaînes M3U ou M3U8. Vous pouvez la remplacer par un autre fichier.';
	@override String get showMatches => 'Afficher les chaînes correspondantes';
	@override String get hideMatches => 'Masquer les chaînes correspondantes';
	@override String get pickerCredit => 'Inspiré de · M3U Web Picker · Zachary Schmook (@zschmook) et des contributeurs';
	@override String get exportPrivate => 'Les adresses des flux peuvent contenir vos identifiants. Enregistrez la liste dans un emplacement privé.';
	@override String get dynamicStreamExport => 'Le portail crée un nouveau lien à chaque lecture. Vous pouvez exporter le guide.';
	@override String get moveUp => 'Mouvement en haut';
	@override String get moveDown => 'Mouvez-vous en bas';
	@override String get choosePlaylist => 'Choisissez le fichier playlist';
	@override String affectedChannels({required Object count}) => 'Chaînes · ${count}';
}

// Path: appIcon
class _Translations$appIcon$fr_CA extends Translations$appIcon$fr {
	_Translations$appIcon$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get defaultIcon => 'Par défaut';
}

// Path: auth
class _Translations$auth$fr_CA extends Translations$auth$fr {
	_Translations$auth$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get quickConnect => 'Connexion rapide';
	@override String get useQuickConnect => 'Utiliser la connexion rapide';
	@override String get quickConnectCancel => 'Annuler';
}

// Path: common
class _Translations$common$fr_CA extends Translations$common$fr {
	_Translations$common$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get cancel => 'Annuler';
	@override String get save => 'Sauvegarder';
	@override String get close => 'Fermer';
	@override String get reset => 'Réinitialiser';
	@override String get submit => 'Soumettre';
	@override String get retry => 'Réessayer';
	@override String get unknown => 'Inconnu';
	@override String get refresh => 'Rafraîchir';
	@override String get yes => 'Oui';
	@override String get no => 'Non';
	@override String get delete => 'Supprimer';
	@override String get edit => 'Modifier';
	@override String get shuffle => 'Lecture aléatoire';
	@override String get connect => 'Connexion';
	@override String get disconnect => 'Déconnecter';
	@override String get play => 'Lire';
	@override String get resume => 'Reprendre la lecture';
	@override String get error => 'Erreur';
	@override String get search => 'Rechercher';
	@override String get home => 'Accueil';
	@override String get back => 'Retour arrière';
	@override String get settings => 'Paramètres';
	@override String get mute => 'Muet';
	@override String get off => 'Désactivé';
	@override String get fullscreen => 'Plein écran';
	@override late final _Translations$common$mediaKind$fr_CA mediaKind = _Translations$common$mediaKind$fr_CA._(_root);
}

// Path: screens
class _Translations$screens$fr_CA extends Translations$screens$fr {
	_Translations$screens$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get subtitleStyling => 'Style des sous-titres';
	@override String get logs => 'Journaux';
}

// Path: settings
class _Translations$settings$fr_CA extends Translations$settings$fr {
	_Translations$settings$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get foldableDisplay => 'Charnière de l’écran pliable';
	@override String get title => 'Paramètres';
	@override String get language => 'Langue';
	@override String get theme => 'Thème';
	@override String get advanced => 'Avancé';
	@override String get systemTheme => 'Système';
	@override String get listView => 'Liste';
	@override String get contentScreensaverAllLibraries => 'Toutes les médiathèques';
	@override String get rowSizeLarge => 'Grand';
	@override String get continueWatchingPlay => 'Lire';
	@override String get episodePlay => 'Lire';
	@override String get playbackBufferLarge => 'Grand';
	@override String get playbackBufferExtraLarge => 'Très Grand';
	@override String get musicQualityTitle => 'Qualité de la musique';
	@override String get subtitleStyling => 'Style des sous-titres';
	@override String get cloudBackupUsername => 'Nom d\'utilisateur';
	@override String get cloudBackupPassword => 'Mot de passe';
	@override String get skipMarkerModeOff => 'Désactivé';
	@override String get downloads => 'Téléchargement';
	@override String get audioChannelLimit => 'Chaînes audio';
	@override String get audioChannelLimitStereo => 'Stéréo';
	@override String get hdrSdrConversionDevice => 'Appareil';
	@override String get hdrSdrConversionPlayer => 'Joueur';
	@override String get deinterlaceOff => 'Désactivé';
	@override String get deinterlaceVideo => 'Vidéo';
	@override String get general => 'Général';
	@override String get display => 'Affichage';
	@override String get liveTv => 'Télé en direct';
	@override String get player => 'Joueur';
	@override String get quality => 'Qualité';
	@override String get subtitles => 'Sous-titres';
	@override String get controls => 'Contrôles';
	@override String get scopePlaybackSpeed => 'Vitesse de lecture';
	@override String get scopeAspectRatio => 'Format de l\'image';
	@override String secondsUnit({required num seconds}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(seconds,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} seconde',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} secondes',
		many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} secondes',
	);
	@override String minutesUnit({required num minutes}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(minutes,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minute',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minutes',
		many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minutes',
	);
	@override String get showTopShelfContent => 'Apple TV Top Shelf · Continuer à visionner';
	@override String get showTopShelfContentDescription => 'Désactivez cette option pour afficher uniquement l’image de Pleazyng pour tous les profils.';
	@override String get topShelfUpdateFailed => 'Impossible de mettre à jour Top Shelf. Réessayez.';
	@override String get showStopButton => 'Afficher le bouton Arrêter dans le lecteur';
	@override String get showFinishTime => 'Afficher l’heure de fin';
	@override String get showFinishTimeDescription => 'Affiche l’heure de fin de la vidéo à côté du temps restant.';
}

// Path: themeEditor
class _Translations$themeEditor$fr_CA extends Translations$themeEditor$fr {
	_Translations$themeEditor$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get custom => 'Personnalisation';
	@override String get preview => 'Prévisualisation';
	@override late final _Translations$themeEditor$slots$fr_CA slots = _Translations$themeEditor$slots$fr_CA._(_root);
}

// Path: search
class _Translations$search$fr_CA extends Translations$search$fr {
	_Translations$search$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get people => 'Personnes';
}

// Path: hotkeys
class _Translations$hotkeys$fr_CA extends Translations$hotkeys$fr {
	_Translations$hotkeys$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override late final _Translations$hotkeys$actions$fr_CA actions = _Translations$hotkeys$actions$fr_CA._(_root);
}

// Path: fileInfo
class _Translations$fileInfo$fr_CA extends Translations$fileInfo$fr {
	_Translations$fileInfo$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get overview => 'Survol';
	@override String get video => 'Vidéo';
	@override String get subtitles => 'Sous-titres';
	@override String get lyrics => 'Paroles';
	@override String get file => 'Fichier';
	@override String get codecTag => 'Balise de codec';
	@override String get resolution => 'Résolution';
	@override String get bitrate => 'Débit binaire';
	@override String get aspectRatio => 'Format de l\'image';
	@override String get profile => 'Profil';
	@override String get level => 'Niveau';
	@override String get bitDepth => 'Profondeur de couleur';
	@override String get pixelFormat => 'Format de pixel';
	@override String get colorSpace => 'Espace colorimétrique';
	@override String get colorPrimaries => 'Primaires colorimétriques';
	@override String get colorTransfer => 'Transfert de couleur';
	@override String get interlaced => 'Entrelacé';
	@override String get anamorphic => 'Anamorphique';
	@override String get language => 'Langue';
	@override String get channels => 'Chaînes';
	@override String get sampleRate => 'Taux d\'échantillonnage';
	@override String get path => 'Chemin';
	@override String get size => 'Taille';
	@override String get container => 'Conteneur';
	@override String get duration => 'Durée';
	@override String get protocol => 'Protocole';
	@override String get transcoding => 'Transcodage';
	@override String get subtitlesOff => 'Désactivé';
	@override String get flagDefault => 'Par défaut';
	@override String get flagForced => 'Forcé';
	@override String get flagExternal => 'Externe';
}

// Path: mediaMenu
class _Translations$mediaMenu$fr_CA extends Translations$mediaMenu$fr {
	_Translations$mediaMenu$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get deleteEpisodeConfirm => 'Supprimer l’épisode';
	@override String get rate => 'Évaluer';
	@override String get playFromBeginning => 'Lire depuis le début';
	@override String get mediaDeletionDisabledOnServer => 'La suppression des médias est désactivée sur ce serveur. Autorisez-la dans les paramètres de bibliothèque du serveur.';
}

// Path: rateSheet
class _Translations$rateSheet$fr_CA extends Translations$rateSheet$fr {
	_Translations$rateSheet$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Évaluer';
	@override String get server => 'Serveur';
	@override String get favorite => 'Favori';
}

// Path: accessibility
class _Translations$accessibility$fr_CA extends Translations$accessibility$fr {
	_Translations$accessibility$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get mediaCardWatched => 'Vu';
	@override String get red => 'Rouge';
	@override String get green => 'Vert';
	@override String get blue => 'Bleu';
}

// Path: videoControls
class _Translations$videoControls$fr_CA extends Translations$videoControls$fr {
	_Translations$videoControls$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get subtitlesLabel => 'Sous-titres';
	@override String get playNext => 'Lire le suivant';
	@override String get playButton => 'Lire';
	@override String get nextButton => 'Épisode suivant';
	@override String get previousChapterButton => 'Chapitre précédent';
	@override String get nextChapterButton => 'Prochain chapitre';
	@override String get muteButton => 'Muet';
	@override String get unmuteButton => 'Activer le son';
	@override String get qualityColumnHeader => 'Qualité';
	@override String get aspectRatioButton => 'Format de l\'image';
	@override String get language => 'Langue';
	@override String get nextEpisode => 'Épisode suivant';
}

// Path: messages
class _Translations$messages$fr_CA extends Translations$messages$fr {
	_Translations$messages$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get noResultsFound => 'Aucun résultat trouvé.';
}

// Path: subtitlingStyling
class _Translations$subtitlingStyling$fr_CA extends Translations$subtitlingStyling$fr {
	_Translations$subtitlingStyling$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get text => 'Texte';
	@override String get textColor => 'Couleur du texte';
	@override String get bold => 'Gras';
	@override String get renderResolutionScreen => 'Résolution d\'écran';
	@override String get renderResolutionVideo => 'Résolution vidéo';
}

// Path: mpvConfig
class _Translations$mpvConfig$fr_CA extends Translations$mpvConfig$fr {
	_Translations$mpvConfig$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get deletePreset => 'Supprimer';
}

// Path: profiles
class _Translations$profiles$fr_CA extends Translations$profiles$fr {
	_Translations$profiles$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get delete => 'Supprimer';
	@override String get signOut => 'Se déconnecter';
	@override String get removePin => 'Enlever';
	@override String get add => 'Ajouter';
	@override String get connectionDefault => 'Par défaut';
	@override String get removeConnection => 'Enlever';
}

// Path: accountPreferences
class _Translations$accountPreferences$fr_CA extends Translations$accountPreferences$fr {
	_Translations$accountPreferences$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get preferredAudioLanguage => 'Langue audio préférée';
	@override String get preferredSubtitleLanguage => 'Langue de sous-titres préférée';
	@override late final _Translations$accountPreferences$watchedIndicatorOptions$fr_CA watchedIndicatorOptions = _Translations$accountPreferences$watchedIndicatorOptions$fr_CA._(_root);
}

// Path: discover
class _Translations$discover$fr_CA extends Translations$discover$fr {
	_Translations$discover$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get continueWatching => 'Continuer à visionner';
	@override String get nextUp => 'À suivre';
	@override String get recentlyAdded => 'Récemment ajouté';
	@override String get overview => 'Survol';
	@override String get director => 'Réalisateur';
	@override String get directors => 'Réalisateurs';
	@override String get movie => 'Film';
	@override String get moreLikeThis => 'Similaires';
	@override late final _Translations$discover$findNext$fr_CA findNext = _Translations$discover$findNext$fr_CA._(_root);
}

// Path: libraries
class _Translations$libraries$fr_CA extends Translations$libraries$fr {
	_Translations$libraries$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Médiathèques';
	@override String get scanLibrary => 'Scanner la médiathèque';
	@override String get refreshMetadata => 'Actualiser les métadonnées';
	@override String get resetFilters => 'Réinitialiser les filtres';
	@override String get all => 'Tout';
	@override String get sort => 'Trier';
	@override String get sortBy => 'Trier par';
	@override String get filters => 'Filtres';
	@override String get folders => 'Dossiers';
	@override late final _Translations$libraries$tabs$fr_CA tabs = _Translations$libraries$tabs$fr_CA._(_root);
	@override late final _Translations$libraries$groupings$fr_CA groupings = _Translations$libraries$groupings$fr_CA._(_root);
	@override late final _Translations$libraries$filterCategories$fr_CA filterCategories = _Translations$libraries$filterCategories$fr_CA._(_root);
	@override late final _Translations$libraries$sortLabels$fr_CA sortLabels = _Translations$libraries$sortLabels$fr_CA._(_root);
	@override late final _Translations$libraries$advancedFilters$fr_CA advancedFilters = _Translations$libraries$advancedFilters$fr_CA._(_root);
}

// Path: hubDetail
class _Translations$hubDetail$fr_CA extends Translations$hubDetail$fr {
	_Translations$hubDetail$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Titre';
	@override String get dateAdded => 'Date d\'ajout';
}

// Path: navigation
class _Translations$navigation$fr_CA extends Translations$navigation$fr {
	_Translations$navigation$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get libraries => 'Médiathèques';
	@override String get downloads => 'Téléchargement';
	@override String get liveTv => 'Télé en direct';
}

// Path: explore
class _Translations$explore$fr_CA extends Translations$explore$fr {
	_Translations$explore$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override late final _Translations$explore$status$fr_CA status = _Translations$explore$status$fr_CA._(_root);
	@override late final _Translations$explore$badge$fr_CA badge = _Translations$explore$badge$fr_CA._(_root);
	@override late final _Translations$explore$format$fr_CA format = _Translations$explore$format$fr_CA._(_root);
	@override late final _Translations$explore$sourceMaterial$fr_CA sourceMaterial = _Translations$explore$sourceMaterial$fr_CA._(_root);
	@override late final _Translations$explore$creditRole$fr_CA creditRole = _Translations$explore$creditRole$fr_CA._(_root);
	@override late final _Translations$explore$detail$fr_CA detail = _Translations$explore$detail$fr_CA._(_root);
}

// Path: liveTv
class _Translations$liveTv$fr_CA extends Translations$liveTv$fr {
	_Translations$liveTv$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Télé en direct';
	@override String get unknownHub => 'Inconnu';
	@override String get live => 'En direct';
	@override String get premiereBadge => 'Nouveau';
	@override String get channelsSection => 'Chaînes';
	@override String get programsSection => 'Programmes';
	@override String get favorites => 'Favoris';
	@override String get record => 'Enregistrer';
	@override String get recordSeries => 'Enregistrer la série';
	@override String get recordings => 'Enregistrements';
	@override String get manageRecording => 'Gérer l\'enregistrement';
	@override String get cancelRecording => 'Annuler l\'enregistrement';
	@override String get recordingScheduled => 'Enregistrement programmé.';
	@override String get editRuleAction => 'Modifier';
}

// Path: collections
class _Translations$collections$fr_CA extends Translations$collections$fr {
	_Translations$collections$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get deleteCollection => 'Supprimer la Collection';
	@override String get removeFromCollection => 'Retirer de la collection';
}

// Path: playlists
class _Translations$playlists$fr_CA extends Translations$playlists$fr {
	_Translations$playlists$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Listes de lecture';
	@override String get playlist => 'Liste de lecture';
	@override String get delete => 'Supprimer la Playlist';
	@override String get removeItem => 'Retirer de la liste de lecture';
}

// Path: music
class _Translations$music$fr_CA extends Translations$music$fr {
	_Translations$music$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get instantMix => 'Mix instantané';
	@override String get playNext => 'Lire le suivant';
	@override String get clearQueue => 'Effacer la file d\'attente';
	@override String get lyrics => 'Paroles';
	@override String get stopPlayback => 'Arrêter la lecture';
	@override String get previousTrack => 'Piste précédente';
	@override String get nextTrack => 'Prochaine piste';
	@override String get repeat => 'Répéter';
	@override String get repeatAll => 'Répéter tous';
	@override String get repeatOne => 'Répéter ce média en boucle';
	@override late final _Translations$music$discography$fr_CA discography = _Translations$music$discography$fr_CA._(_root);
	@override String sleepTimerMinutes({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(n,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minute',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minutes',
		many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minutes',
	);
	@override String get backTo => 'Revenir à';
	@override String get upNext => 'À suivre';
}

// Path: watchTogether
class _Translations$watchTogether$fr_CA extends Translations$watchTogether$fr {
	_Translations$watchTogether$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get removeRoom => 'Enlever';
	@override String get hostBadge => 'Hôte';
	@override String get playerIdle => 'Inactif';
	@override String get remove => 'Enlever';
}

// Path: downloads
class _Translations$downloads$fr_CA extends Translations$downloads$fr {
	_Translations$downloads$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Téléchargement';
	@override String get tvShows => 'Séries Télé';
	@override String get movies => 'Films';
	@override String get music => 'Musique';
	@override String get downloadNow => 'Télécharger';
	@override String get downloadQueued => 'Téléchargement en file d\'attente.';
	@override String get deleteAll => 'Tout supprimer';
	@override String get allEpisodes => 'Tous les épisodes';
	@override String get syncRuleAvailable => 'Disponible';
}

// Path: companionRemote
class _Translations$companionRemote$fr_CA extends Translations$companionRemote$fr {
	_Translations$companionRemote$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override late final _Translations$companionRemote$remote$fr_CA remote = _Translations$companionRemote$remote$fr_CA._(_root);
}

// Path: videoSettings
class _Translations$videoSettings$fr_CA extends Translations$videoSettings$fr {
	_Translations$videoSettings$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get playbackSpeed => 'Vitesse de lecture';
	@override String get hdrToneMappingPlayer => 'Joueur';
	@override String get audioOutputStereo => 'Stéréo';
	@override String get audioEqualizerActive => 'Personnalisation';
}

// Path: performanceOverlay
class _Translations$performanceOverlay$fr_CA extends Translations$performanceOverlay$fr {
	_Translations$performanceOverlay$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get app => 'Application';
	@override String get sampleRate => 'Taux d\'échantillonnage';
	@override String get player => 'Joueur';
	@override String get playMethod => 'Méthode de lecture';
}

// Path: externalPlayer
class _Translations$externalPlayer$fr_CA extends Translations$externalPlayer$fr {
	_Translations$externalPlayer$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get off => 'Désactivé';
}

// Path: metadataEdit
class _Translations$metadataEdit$fr_CA extends Translations$metadataEdit$fr {
	_Translations$metadataEdit$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get editMetadata => 'Modifier';
	@override String get screenTitle => 'Modifier les métadonnées';
	@override String get title => 'Titre';
	@override String get sortTitle => 'Titre de tri';
	@override String get originalTitle => 'Titre original';
	@override String get releaseDate => 'Date de sortie';
	@override String get tagline => 'Slogan';
	@override String get poster => 'Affiche';
	@override String get allEpisodes => 'Tous les épisodes';
	@override String get never => 'Jamais';
	@override String get seasons => 'Saisons';
	@override String get hide => 'Cacher';
	@override String get preferredAudioLanguage => 'Langue audio préférée';
	@override String get preferredSubtitleLanguage => 'Langue de sous-titres préférée';
	@override String get tags => 'Étiquettes';
	@override String get director => 'Réalisateur';
	@override String get writer => 'Scénariste';
	@override String get producer => 'Producteur';
	@override String get imageUploadLimits => '≤ 10 MiB · ≤ 64 MP';
	@override String get metadataConflict => 'Le même champ a été modifié ailleurs. Rouvrez l’éditeur et vérifiez les dernières valeurs avant d’enregistrer.';
}

// Path: matchScreen
class _Translations$matchScreen$fr_CA extends Translations$matchScreen$fr {
	_Translations$matchScreen$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get titleHint => 'Titre';
	@override String get yearHint => 'Année';
	@override String get search => 'Rechercher';
}

// Path: seerr
class _Translations$seerr$fr_CA extends Translations$seerr$fr {
	_Translations$seerr$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get seasons => 'Saisons';
	@override String get advancedOptions => 'Avancé';
	@override String get tags => 'Étiquettes';
	@override String get statusAvailable => 'Disponible';
	@override String get requestSeasons => 'Demander les saisons manquantes';
	@override String get notifyMe => 'Me prévenir de la disponibilité';
	@override String get notifyMe4k => 'Me prévenir de la disponibilité en 4K';
	@override String get notificationsOn => 'Alerte de disponibilité activée';
	@override String get notificationsEnabled => 'Nous vous préviendrons dès que ce sera disponible';
	@override String get notificationsDisabled => 'Alerte de disponibilité désactivée';
	@override String get notificationFailed => 'Impossible de mettre à jour l’alerte de disponibilité';
	@override String get withdrawRequest => 'Retirer la demande';
}

// Path: services
class _Translations$services$fr_CA extends Translations$services$fr {
	_Translations$services$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override late final _Translations$services$libraryFilter$fr_CA libraryFilter = _Translations$services$libraryFilter$fr_CA._(_root);
}

// Path: addServer
class _Translations$addServer$fr_CA extends Translations$addServer$fr {
	_Translations$addServer$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get username => 'Nom d\'utilisateur';
	@override String get password => 'Mot de passe';
	@override String get signIn => 'Se connecter';
}

// Path: watchLink
class _Translations$watchLink$fr_CA extends Translations$watchLink$fr {
	_Translations$watchLink$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get copy => 'Copier';
}

// Path: homeLayout
class _Translations$homeLayout$fr_CA extends Translations$homeLayout$fr {
	_Translations$homeLayout$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get home => 'Accueil';
	@override String get continueWatching => 'Continuer à visionner';
	@override String get recentlyAdded => 'Récemment ajouté';
	@override String get hide => 'Cacher';
	@override String get remove => 'Enlever';
}

// Path: fileSources
class _Translations$fileSources$fr_CA extends Translations$fileSources$fr {
	_Translations$fileSources$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get name => 'Nom';
	@override String get username => 'Nom d\'utilisateur';
	@override String get password => 'Mot de passe';
	@override String get connect => 'Connexion';
	@override String get cancel => 'Annuler';
	@override String get save => 'Sauvegarder';
	@override String get close => 'Fermer';
	@override String get refresh => 'Rafraîchir';
	@override String get continueReading => 'Continuer la lecture';
	@override String get continueListening => 'Reprendre l\'écoute';
	@override String get continueWatching => 'Continuer à visionner';
	@override String get play => 'Lire';
	@override String get stop => 'Arrêt';
	@override String get delete => 'Supprimer';
	@override String get speed => 'Vitesse de lecture';
	@override String get sleepOff => 'Désactivé';
	@override String get fontSize => 'Taille du texte';
	@override String get video => 'Vidéo';
	@override String get all => 'Tout';
	@override String get signIn => 'Se connecter';
	@override String get none => 'Aucun';
	@override String get fullscreen => 'Plein écran';
	@override String get audiobooks => 'Livres audio';
	@override String get leftToRight => 'Gauche à droite';
	@override String get rightToLeft => 'Droite à gauche';
	@override String minutes({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(count,
		one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minute',
		other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minutes',
		many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minutes',
	);
	@override String get googleDrive => 'Google Drive';
	@override String get isoDateHint => 'YYYY-MM-DD';
}

// Path: householdSetup
class _Translations$householdSetup$fr_CA extends Translations$householdSetup$fr {
	_Translations$householdSetup$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Configuration du foyer';
}

// Path: issueReport
class _Translations$issueReport$fr_CA extends Translations$issueReport$fr {
	_Translations$issueReport$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Signaler un problème';
	@override String get instructions => 'Balayez le code QR pour ouvrir un brouillon GitHub prérempli. Vérifiez-le et envoyez-le quand vous êtes prêt.';
	@override String get privacy => 'Le brouillon contient la version de l’application, la plateforme et le nombre de connexions. Il exclut les adresses des serveurs, les noms de comptes et de profils, les titres et les chemins de fichiers.';
	@override String get logPrivacy => 'Les journaux sont facultatifs. Vérifiez-les avant l’envoi. Leur identifiant est ajouté au brouillon, qui peut être public.';
	@override String get openDraft => 'Ouvrir le brouillon GitHub';
}

// Path: romm
class _Translations$romm$fr_CA extends Translations$romm$fr {
	_Translations$romm$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get chooseFile => appleStoreRestricted ? '' : ('Choose a game file');
	@override String get chooseCopy => appleStoreRestricted ? '' : ('Choose an exact game copy');
	@override String get favorite => appleStoreRestricted ? '' : ('Favorite');
	@override String get startFresh => appleStoreRestricted ? '' : ('Start from the beginning');
	@override String get automatic => appleStoreRestricted ? '' : ('Automatic');
	@override String get noJoinable => appleStoreRestricted ? '' : ('No games are accepting players.');
	@override String get downloadAgain => appleStoreRestricted ? '' : ('Download again');
	@override String get offlineUnverified => appleStoreRestricted ? '' : ('Saved offline. This server did not provide a checksum; only the local file fingerprint is available.');
	@override String get achievementCount => appleStoreRestricted ? '' : ('Achievements');
	@override String get saveInProgress => appleStoreRestricted ? '' : ('A save is still being captured. Keep the game open and try again.');
	@override String get browserSaveHelp => appleStoreRestricted ? '' : ('Use the player’s save and exit controls first. Then close this screen. Pending browser saves remain in this profile’s player storage.');
	@override String get savedClose => appleStoreRestricted ? '' : ('I saved; close the player');
	@override String get cardImportRequired => appleStoreRestricted ? '' : ('The streaming computer has an existing memory card. Keep it in your RomM account before playing, or explicitly erase that card.');
	@override String get cardUnreadable => appleStoreRestricted ? '' : ('The existing memory card could not be read. Cancel to recover it in RomM, or explicitly erase it to continue.');
	@override String get adoptCard => appleStoreRestricted ? '' : ('Keep existing card');
	@override String get discardContainerCard => appleStoreRestricted ? '' : ('Erase existing card');
	@override String get coreVersionDifferent => appleStoreRestricted ? '' : ('This state belongs to another core version. Use a compatible in-game save or start from the beginning.');
	@override String get nativeCloudResume => appleStoreRestricted ? '' : ('Resume saved progress');
	@override String get streamSaving => appleStoreRestricted ? '' : ('The server is saving. Wait for it to finish before exiting.');
	@override String get noLocalSave => appleStoreRestricted ? '' : ('There is no compatible local progress to restore.');
	@override String get completedAll => appleStoreRestricted ? '' : ('Completed 100%');
	@override String get status => appleStoreRestricted ? '' : ('Progress');
	@override String get backlogged => appleStoreRestricted ? '' : ('In backlog');
	@override String get nowPlaying => appleStoreRestricted ? '' : ('Now playing');
	@override String get completed => appleStoreRestricted ? '' : ('Completed');
	@override String get playing => appleStoreRestricted ? '' : ('Playing');
	@override String get unplayed => appleStoreRestricted ? '' : ('Unplayed');
	@override String get syncComplete => appleStoreRestricted ? '' : ('Saves synchronized');
	@override String get netplayHelp => appleStoreRestricted ? '' : ('Shared server sessions support joining. Browser netplay requires RomM’s own session authentication and is not enabled by device-token pairing.');
	@override String get title => appleStoreRestricted ? '' : ('RomM');
	@override String get connect => appleStoreRestricted ? '' : ('Connect RomM');
	@override String get connections => appleStoreRestricted ? '' : ('RomM libraries');
	@override String get connectionHelp => appleStoreRestricted ? '' : ('Browse your RomM collection and play supported games here.');
	@override String get serverAddress => appleStoreRestricted ? '' : ('Server address');
	@override String get serverName => appleStoreRestricted ? '' : ('Library name');
	@override String get token => appleStoreRestricted ? '' : ('Client API token');
	@override String get pair => appleStoreRestricted ? '' : ('Pair this device');
	@override String get pairHelp => appleStoreRestricted ? '' : ('Open the approval page on a signed-in device, review the requested access, and approve this code.');
	@override String get openApproval => appleStoreRestricted ? '' : ('Open approval page');
	@override String get manualToken => appleStoreRestricted ? '' : ('Use a client token');
	@override String get manualTokenHelp => appleStoreRestricted ? '' : ('Create a personal client token in RomM with library, save and device permissions.');
	@override String get pairing => appleStoreRestricted ? '' : ('Waiting for approval…');
	@override String get cancel => appleStoreRestricted ? '' : ('Cancel');
	@override String get save => appleStoreRestricted ? '' : ('Save');
	@override String get close => appleStoreRestricted ? '' : ('Close');
	@override String get remove => appleStoreRestricted ? '' : ('Disconnect');
	@override String get removeHelp => appleStoreRestricted ? '' : ('Remove this connection from this profile? Your server library and saves will remain available in RomM.');
	@override String get refresh => appleStoreRestricted ? '' : ('Refresh');
	@override String get reconnect => appleStoreRestricted ? '' : ('Reconnect');
	@override String get sessionOnly => appleStoreRestricted ? '' : ('Signed in for this session. Sign in again after restarting this device.');
	@override String get allLibraries => appleStoreRestricted ? '' : ('All libraries');
	@override String get allPlatforms => appleStoreRestricted ? '' : ('All platforms');
	@override String get allCollections => appleStoreRestricted ? '' : ('All collections');
	@override String get more => appleStoreRestricted ? '' : ('Load more games');
	@override String get noGames => appleStoreRestricted ? '' : ('No games found');
	@override String get cached => appleStoreRestricted ? '' : ('Showing saved library information.');
	@override String get variants => appleStoreRestricted ? '' : ('Other copies');
	@override String get files => appleStoreRestricted ? '' : ('Game files');
	@override String get saves => appleStoreRestricted ? '' : ('Saves and states');
	@override String get noSaves => appleStoreRestricted ? '' : ('No saves yet');
	@override String get play => appleStoreRestricted ? '' : ('Play');
	@override String get resume => appleStoreRestricted ? '' : ('Resume');
	@override String get playWith => appleStoreRestricted ? '' : ('Play with');
	@override String get download => appleStoreRestricted ? '' : ('Keep offline');
	@override String get offline => appleStoreRestricted ? '' : ('Available offline');
	@override String get downloadProgress => appleStoreRestricted ? '' : ('Downloading…');
	@override String get cancelDownload => appleStoreRestricted ? '' : ('Cancel download');
	@override String get removeOffline => appleStoreRestricted ? '' : ('Remove offline copy');
	@override String get storage => appleStoreRestricted ? '' : ('Offline storage');
	@override String get storageLimit => appleStoreRestricted ? '' : ('Storage limit (GiB)');
	@override String get browser => appleStoreRestricted ? '' : ('In-app browser player');
	@override String get stream => appleStoreRestricted ? '' : ('Stream from server');
	@override String get native => appleStoreRestricted ? '' : ('On this device');
	@override String get emulatorJs => appleStoreRestricted ? '' : ('EmulatorJS');
	@override String get ruffle => appleStoreRestricted ? '' : ('Ruffle');
	@override String get jsDos => appleStoreRestricted ? '' : ('js-dos');
	@override String get pico8 => appleStoreRestricted ? '' : ('PICO-8');
	@override String get easyRpg => appleStoreRestricted ? '' : ('EasyRPG');
	@override String get browserUnavailable => appleStoreRestricted ? '' : ('An embedded browser player is not available in this build.');
	@override String get nativeUnavailable => appleStoreRestricted ? '' : ('The native emulator core is not installed in this build.');
	@override String get refreshBeforePlay => appleStoreRestricted ? '' : ('Refresh this library to check available players.');
	@override String get missing => appleStoreRestricted ? '' : ('This copy has no game files on the server.');
	@override String get noRoute => appleStoreRestricted ? '' : ('No compatible in-app player is available for this copy.');
	@override String get firmware => appleStoreRestricted ? '' : ('Firmware');
	@override String get firmwareHelp => appleStoreRestricted ? '' : ('Some systems need firmware. Manage it in RomM; the selected emulator reports any missing requirements at launch.');
	@override String get achievements => appleStoreRestricted ? '' : ('RetroAchievements');
	@override String get achievementsHelp => appleStoreRestricted ? '' : ('Achievement information comes from RomM. The browser player does not earn new achievements.');
	@override String get screenshots => appleStoreRestricted ? '' : ('Screenshots');
	@override String get manual => appleStoreRestricted ? '' : ('Manual');
	@override String get importSave => appleStoreRestricted ? '' : ('Import save');
	@override String get exportSave => appleStoreRestricted ? '' : ('Export');
	@override String get importState => appleStoreRestricted ? '' : ('Import state');
	@override String get saveImported => appleStoreRestricted ? '' : ('Save imported');
	@override String get saveExported => appleStoreRestricted ? '' : ('Save exported');
	@override String get engine => appleStoreRestricted ? '' : ('Emulator identity');
	@override String get slot => appleStoreRestricted ? '' : ('Save slot');
	@override String get core => appleStoreRestricted ? '' : ('Core identity');
	@override String get compatibilityHelp => appleStoreRestricted ? '' : ('Save states require the same emulator and compatible core version. Choose the exact game copy before importing.');
	@override String get saveConflict => appleStoreRestricted ? '' : ('Both copies changed. Keep both versions, use the server copy, or explicitly replace it.');
	@override String get keepBoth => appleStoreRestricted ? '' : ('Keep both');
	@override String get useServer => appleStoreRestricted ? '' : ('Use server copy');
	@override String get replaceServer => appleStoreRestricted ? '' : ('Replace server copy');
	@override String get pendingSaves => appleStoreRestricted ? '' : ('Saves waiting to sync');
	@override String get sync => appleStoreRestricted ? '' : ('Sync saves');
	@override String get savedLocally => appleStoreRestricted ? '' : ('Progress kept on this device; upload is pending.');
	@override String get pause => appleStoreRestricted ? '' : ('Pause');
	@override String get kContinue => appleStoreRestricted ? '' : ('Continue');
	@override String get saveState => appleStoreRestricted ? '' : ('Save state');
	@override String get loadState => appleStoreRestricted ? '' : ('Load state');
	@override String get saveAndExit => appleStoreRestricted ? '' : ('Save and exit');
	@override String get exitWithoutSaving => appleStoreRestricted ? '' : ('Exit without saving');
	@override String get exitConfirm => appleStoreRestricted ? '' : ('Finish this game session?');
	@override String get saveExitHelp => appleStoreRestricted ? '' : ('Save your progress before leaving. Keep this screen open until saving finishes.');
	@override String get starting => appleStoreRestricted ? '' : ('Starting game…');
	@override String get connecting => appleStoreRestricted ? '' : ('Connecting…');
	@override String get busy => appleStoreRestricted ? '' : ('The streaming computer is occupied.');
	@override String get streamEnded => appleStoreRestricted ? '' : ('The streaming session ended.');
	@override String get retry => appleStoreRestricted ? '' : ('Try again');
	@override String get disc => appleStoreRestricted ? '' : ('Change disc');
	@override String get memoryCard => appleStoreRestricted ? '' : ('Memory card');
	@override String get multiplayer => appleStoreRestricted ? '' : ('Allow players to join');
	@override String get join => appleStoreRestricted ? '' : ('Join game');
	@override String get copyLink => appleStoreRestricted ? '' : ('Copy game link');
	@override String get linkCopied => appleStoreRestricted ? '' : ('Game link copied');
	@override String get openLink => appleStoreRestricted ? '' : ('Open game link');
	@override String get linkHelp => appleStoreRestricted ? '' : ('Paste a Pleazyng game link. Connect the matching RomM server before opening it.');
	@override String get copyMismatch => appleStoreRestricted ? '' : ('This link identifies a different copy. Choose the intended game from your library.');
	@override String get requestStatus => appleStoreRestricted ? '' : ('Library indexing');
	@override String get notIndexed => appleStoreRestricted ? '' : ('The requested game is not indexed in this library yet.');
	@override String get touchControls => appleStoreRestricted ? '' : ('Touch controls');
	@override String get controls => appleStoreRestricted ? '' : ('Controls');
	@override String get resetControls => appleStoreRestricted ? '' : ('Reset controls');
	@override String get playerOne => appleStoreRestricted ? '' : ('Player 1');
	@override String get select => appleStoreRestricted ? '' : ('Select');
	@override String get start => appleStoreRestricted ? '' : ('Start');
	@override String get up => appleStoreRestricted ? '' : ('Up');
	@override String get down => appleStoreRestricted ? '' : ('Down');
	@override String get left => appleStoreRestricted ? '' : ('Left');
	@override String get right => appleStoreRestricted ? '' : ('Right');
	@override String get connectingStream => appleStoreRestricted ? '' : ('Waiting for the server emulator…');
	@override String get saveFailed => appleStoreRestricted ? '' : ('Saving did not finish. Keep this session open and try again.');
	@override String get httpHelp => appleStoreRestricted ? '' : ('This server uses unencrypted HTTP. Connect on a network you trust.');
	@override String get invalidAddress => appleStoreRestricted ? '' : ('Enter an HTTP or HTTPS server address without a password, query or fragment.');
	@override String get invalidConnection => appleStoreRestricted ? '' : ('This connection is invalid. Connect the server again.');
	@override String get invalidToken => appleStoreRestricted ? '' : ('Enter a valid client token.');
	@override String get invalidResponse => appleStoreRestricted ? '' : ('The server returned an unsupported response.');
	@override String get responseTooLarge => appleStoreRestricted ? '' : ('The server response exceeded the supported size.');
	@override String get signInAgain => appleStoreRestricted ? '' : ('Sign in to this library again.');
	@override String get permissionDenied => appleStoreRestricted ? '' : ('Your RomM account or client token does not permit this action.');
	@override String get notFound => appleStoreRestricted ? '' : ('This item is no longer available.');
	@override String get serverError => appleStoreRestricted ? '' : ('The RomM server could not complete this request.');
	@override String get connectionFailed => appleStoreRestricted ? '' : ('Could not connect to RomM. Check the server and try again.');
	@override String get cancelled => appleStoreRestricted ? '' : ('Cancelled');
	@override String get notConnected => appleStoreRestricted ? '' : ('Connect this RomM library first.');
	@override String get accountMismatch => appleStoreRestricted ? '' : ('This connection belongs to a different RomM account. Add it as a separate library.');
	@override String get connectionLimit => appleStoreRestricted ? '' : ('This profile already has the maximum number of RomM connections.');
	@override String get conflict => appleStoreRestricted ? '' : ('The server copy changed. Review both versions before replacing anything.');
	@override String get invalidFile => appleStoreRestricted ? '' : ('This file cannot be used here.');
	@override String get saveUploadFailed => appleStoreRestricted ? '' : ('The save could not be uploaded.');
	@override String get quotaExceeded => appleStoreRestricted ? '' : ('There is not enough space within the offline storage limit.');
	@override String get checksumFailed => appleStoreRestricted ? '' : ('The downloaded file did not match the server checksum.');
	@override String get downloadChanged => appleStoreRestricted ? '' : ('This game file changed during the download. Refresh and try again.');
	@override String get unsupportedArchive => appleStoreRestricted ? '' : ('Native play needs extracted game files. Choose an extracted copy or use the browser player.');
	@override String get nativeError => appleStoreRestricted ? '' : ('The emulator could not start this copy. Check its core and firmware requirements.');
	@override String get authorization_pending => appleStoreRestricted ? '' : ('Waiting for approval…');
	@override String get slow_down => appleStoreRestricted ? '' : ('Waiting for approval…');
	@override String get access_denied => appleStoreRestricted ? '' : ('Device access was declined.');
	@override String get expired_token => appleStoreRestricted ? '' : ('This pairing code expired. Start pairing again.');
}

// Path: subtitleCapture
class _Translations$subtitleCapture$fr_CA extends Translations$subtitleCapture$fr {
	_Translations$subtitleCapture$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get loadingModel => 'Chargement du modèle vocal local…';
	@override String loadingModelProgress({required Object percent}) => 'Chargement du modèle vocal local (${percent}%)…';
	@override String get downloadingModel => 'Téléchargement du modèle vocal…';
	@override String downloadingModelProgress({required Object percent}) => 'Téléchargement du modèle vocal (${percent}%)…';
	@override String get capturing => 'Capture locale de l’audio décodé. Les sous-titres apparaîtront bientôt.';
	@override String get startFailed => 'Impossible de démarrer les sous-titres en direct. Vérifiez la sortie audio et réessayez.';
	@override String get inferenceFailed => 'La reconnaissance vocale a échoué. Arrêtez la capture et réessayez.';
	@override String get noSpeech => 'Aucun sous-titre vocal n’a été produit. Vérifiez la piste audio et réessayez.';
	@override String captured({required Object count}) => 'Segments de sous-titres capturés dans la partie regardée : ${count}.';
	@override String get playbackEnded => 'La lecture est terminée. La transcription capturée a été supprimée.';
	@override String get playbackChanged => 'La lecture a changé. La transcription capturée a été supprimée.';
	@override String get audioTrackChanged => 'La piste audio a changé. Relancez la capture sur la piste actuelle.';
	@override String listening({required Object count}) => 'Écoute locale sur le CPU. Paquets audio capturés : ${count}.';
	@override String get captureUnavailable => 'L’audio décodé n’est pas disponible sur cette sortie. Essayez une sortie audio prise en charge.';
	@override String get waitingForAudio => 'En attente d’audio décodé. La lecture est peut-être en pause.';
	@override String get captureStopped => 'La capture en direct s’est arrêtée. Vérifiez la lecture et réessayez.';
	@override String get preparing => 'Préparation des sous-titres en direct…';
	@override String get downloadingDetector => 'Téléchargement du détecteur de parole…';
	@override String downloadingDetectorProgress({required Object percent}) => 'Téléchargement du détecteur de parole (${percent}%)…';
	@override String get transcribing => 'Transcription locale de l’audio…';
	@override String transcribingProgress({required Object percent}) => 'Transcription locale de l’audio (${percent}%)…';
	@override String get translating => 'Traduction locale de la parole en anglais…';
	@override String translatingProgress({required Object percent}) => 'Traduction locale de la parole en anglais (${percent}%)…';
	@override String get processingAudio => 'Traitement local de l’audio…';
	@override String processingAudioProgress({required Object percent}) => 'Traitement local de l’audio (${percent}%)…';
	@override String get cpuFallback => 'Le traitement vocal sur le GPU a échoué. Nouvelle tentative sur le CPU…';
}

// Path: musicTools
class _Translations$musicTools$fr_CA extends Translations$musicTools$fr {
	_Translations$musicTools$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get serverAnalysis => 'Analyse du serveur';
	@override String get sonicAnalysis => 'Analyse sonore';
	@override String get serverAnalysisScope => 'Toutes les bibliothèques musicales admissibles de ce serveur. Leurs paramètres d’analyse ne sont pas modifiés.';
	@override String get serverActivities => 'Activités du serveur';
	@override String get playlistSharing => 'Accès à la liste';
	@override String get playlistRecipient => 'Nom d’utilisateur Plex ou courriel';
	@override String get playlistSharingHint => 'Accordez l’accès à cette liste et à ses pistes. Le destinataire devra peut-être accepter une invitation.';
	@override String get playlistSharingFailed => 'Impossible de demander l’accès à la liste.';
	@override String get playlistSharingAccepted => 'Plex a accepté la demande d’accès.';
	@override String get playlistAccessList => 'Accès actuel';
	@override String get playlistAccessNone => 'Aucun accès accordé à cette liste';
	@override String get sharedPlaylists => 'Listes partagées';
}

// Path: musicExperience
class _Translations$musicExperience$fr_CA extends Translations$musicExperience$fr {
	_Translations$musicExperience$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get bluetoothDriving => 'Sorties Bluetooth pour la conduite';
	@override String get bluetoothDrivingHint => 'Choisissez les sorties Bluetooth connectées qui ouvrent automatiquement la vue conduite.';
}

// Path: subtitleAiUi
class _Translations$subtitleAiUi$fr_CA extends Translations$subtitleAiUi$fr {
	_Translations$subtitleAiUi$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get liveCaptureStart => 'Démarrer les sous-titres en direct';
	@override String get liveCaptureStop => 'Arrêter les sous-titres en direct';
}

// Path: bookmarkMigration
class _Translations$bookmarkMigration$fr_CA extends Translations$bookmarkMigration$fr {
	_Translations$bookmarkMigration$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get unassigned => 'Signets d’une version non identifiée';
	@override String get assignToVersion => 'Attribuer à cette version';
}

// Path: lending
class _Translations$lending$fr_CA extends Translations$lending$fr {
	_Translations$lending$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get overdrive => 'OverDrive';
}

// Path: common.mediaKind
class _Translations$common$mediaKind$fr_CA extends Translations$common$mediaKind$fr {
	_Translations$common$mediaKind$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get movie => 'Film';
	@override String get season => 'Saison';
	@override String get episode => 'Épisode';
	@override String get artist => 'Artiste';
	@override String get track => 'Piste';
	@override String get playlist => 'Liste de lecture';
	@override String get folder => 'Dossier';
	@override String get photoAlbum => 'Album photo';
}

// Path: themeEditor.slots
class _Translations$themeEditor$slots$fr_CA extends Translations$themeEditor$slots$fr {
	_Translations$themeEditor$slots$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get text => 'Texte';
}

// Path: hotkeys.actions
class _Translations$hotkeys$actions$fr_CA extends Translations$hotkeys$actions$fr {
	_Translations$hotkeys$actions$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get chapterNext => 'Prochain chapitre';
	@override String get chapterPrevious => 'Chapitre précédent';
	@override String get episodeNext => 'Épisode suivant';
}

// Path: accountPreferences.watchedIndicatorOptions
class _Translations$accountPreferences$watchedIndicatorOptions$fr_CA extends Translations$accountPreferences$watchedIndicatorOptions$fr {
	_Translations$accountPreferences$watchedIndicatorOptions$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get none => 'Jamais';
}

// Path: discover.findNext
class _Translations$discover$findNext$fr_CA extends Translations$discover$findNext$fr {
	_Translations$discover$findNext$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get chooseHint => 'Ouvrez un titre, gardez-le pour plus tard ou passez au suivant.';
	@override String get howItWorks => 'Comment ça marche';
	@override String get notNowHelp => 'Passez ce titre pour le moment. Il reste dans votre bibliothèque.';
	@override String get saveHelp => 'Gardez-le dans les sélections enregistrées de ce profil sur cet appareil. Cela ne le télécharge pas.';
	@override String get openHelp => 'Sélectionnez la couverture pour afficher les détails. Utilisez l’action principale pour lancer, lire ou ouvrir le titre.';
	@override String get controlsHelp => 'Clavier ou télécommande : sélectionnez un bouton, puis appuyez sur Entrée ou Sélectionner. Annuler rétablit votre dernier choix.';
	@override String get artworkLoading => 'Chargement de l’illustration…';
	@override String get artworkUnavailable => 'Illustration indisponible';
	@override String get savedFeedback => 'Ajouté aux sélections enregistrées';
	@override String get skippedFeedback => 'Ignoré pour le moment';
	@override String get releaseToConfirm => 'Relâchez pour confirmer';
	@override String get remoteHint => 'Couverture sélectionnée : ← / → choisir · Sélectionner : détails · ↑ / ↓ : déplacer la sélection';
}

// Path: libraries.tabs
class _Translations$libraries$tabs$fr_CA extends Translations$libraries$tabs$fr {
	_Translations$libraries$tabs$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get browse => 'Parcourir';
	@override String get playlists => 'Listes de lecture';
}

// Path: libraries.groupings
class _Translations$libraries$groupings$fr_CA extends Translations$libraries$groupings$fr {
	_Translations$libraries$groupings$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get all => 'Tout';
	@override String get movies => 'Films';
	@override String get shows => 'Séries Télé';
	@override String get seasons => 'Saisons';
	@override String get episodes => 'Épisodes';
	@override String get artists => 'Artistes';
	@override String get tracks => 'Pistes';
	@override String get folders => 'Dossiers';
}

// Path: libraries.filterCategories
class _Translations$libraries$filterCategories$fr_CA extends Translations$libraries$filterCategories$fr {
	_Translations$libraries$filterCategories$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get year => 'Année';
	@override String get tag => 'Étiquette';
	@override String get unplayed => 'Non lu';
	@override String get favorites => 'Favoris';
}

// Path: libraries.sortLabels
class _Translations$libraries$sortLabels$fr_CA extends Translations$libraries$sortLabels$fr {
	_Translations$libraries$sortLabels$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get title => 'Titre';
	@override String get dateAdded => 'Date d\'ajout';
	@override String get releaseDate => 'Date de sortie';
	@override String get communityRating => 'Évaluation de la communauté';
	@override String get datePlayed => 'Date d\'écoute';
	@override String get playCount => 'Nombre de lectures';
	@override String get runtime => 'Durée';
	@override String get premiereDate => 'Date de l\'avant-première';
	@override String get airTime => 'Heure de diffusion';
	@override String get random => 'Aléatoire';
	@override String get size => 'Taille';
}

// Path: libraries.advancedFilters
class _Translations$libraries$advancedFilters$fr_CA extends Translations$libraries$advancedFilters$fr {
	_Translations$libraries$advancedFilters$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get yes => 'Oui';
	@override String get no => 'Non';
}

// Path: explore.status
class _Translations$explore$status$fr_CA extends Translations$explore$status$fr {
	_Translations$explore$status$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get ended => 'Terminé';
	@override String get upcoming => 'À venir';
}

// Path: explore.badge
class _Translations$explore$badge$fr_CA extends Translations$explore$badge$fr {
	_Translations$explore$badge$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get available => 'Disponible';
}

// Path: explore.format
class _Translations$explore$format$fr_CA extends Translations$explore$format$fr {
	_Translations$explore$format$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get tv => 'Télé';
	@override String get movie => 'Film';
	@override String get music => 'Musique';
	@override String get other => 'Autre';
}

// Path: explore.sourceMaterial
class _Translations$explore$sourceMaterial$fr_CA extends Translations$explore$sourceMaterial$fr {
	_Translations$explore$sourceMaterial$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get novel => 'Roman';
	@override String get musicRelease => 'Musique';
	@override String get otherMedia => 'Autre';
}

// Path: explore.creditRole
class _Translations$explore$creditRole$fr_CA extends Translations$explore$creditRole$fr {
	_Translations$explore$creditRole$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get actor => 'Acteur';
	@override String get director => 'Réalisateur';
	@override String get writer => 'Scénariste';
	@override String get producer => 'Producteur';
	@override String get creator => 'Créateur';
	@override String get composer => 'Compositeur(trice)';
}

// Path: explore.detail
class _Translations$explore$detail$fr_CA extends Translations$explore$detail$fr {
	_Translations$explore$detail$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get originalTitle => 'Titre original';
	@override String get language => 'Langue';
	@override String get ended => 'Terminé';
	@override String get tags => 'Étiquettes';
	@override String get schedule => 'Planning';
}

// Path: music.discography
class _Translations$music$discography$fr_CA extends Translations$music$discography$fr {
	_Translations$music$discography$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get live => 'En direct';
}

// Path: companionRemote.remote
class _Translations$companionRemote$remote$fr_CA extends Translations$companionRemote$remote$fr {
	_Translations$companionRemote$remote$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get tabPlay => 'Lire';
	@override String get tabMore => 'Plus';
	@override String get tabLibraries => 'Médiathèques';
	@override String get tabSearch => 'Rechercher';
	@override String get tabDownloads => 'Téléchargement';
	@override String get tabSettings => 'Paramètres';
	@override String get previous => 'Précédent';
	@override String get next => 'Suivant';
	@override String get stop => 'Arrêt';
	@override String get volumeDown => 'Bas';
	@override String get volumeUp => 'Haut';
	@override String get fullscreen => 'Plein écran';
	@override String get subtitles => 'Sous-titres';
}

// Path: services.libraryFilter
class _Translations$services$libraryFilter$fr_CA extends Translations$services$libraryFilter$fr {
	_Translations$services$libraryFilter$fr_CA._(TranslationsFrCa root) : this._root = root, super.internal(root);

	final TranslationsFrCa _root; // ignore: unused_field

	// Translations
	@override String get modeBlacklist => 'Liste noire';
	@override String get libraries => 'Médiathèques';
}

/// The flat map containing all translations for locale <fr-CA>.
/// Only for edge cases! For simple maps, use the map function of this library.
///
/// The Dart AOT compiler has issues with very large switch statements,
/// so the map is split into smaller functions (512 entries each).
extension on TranslationsFrCa {
	dynamic _flatMapFunction(String path) {
		return switch (path) {
			'iptv.backupFeeds' => 'Sources de secours par ordre de lecture',
			'iptv.lineupOrder' => 'Ordre des chaînes',
			'iptv.orderChanged' => 'L’ordre des chaînes a changé. Vérifiez-le et réessayez.',
			'iptv.localPlaylist' => 'Fichier M3U',
			'iptv.pastePlaylist' => 'Coller le texte de la liste',
			'iptv.playlistBase' => 'URL de base pour les liens relatifs (facultatif)',
			'iptv.localPlaylistHelp' => 'Importez une copie privée d’une liste de chaînes M3U ou M3U8. Vous pouvez la remplacer par un autre fichier.',
			'iptv.showMatches' => 'Afficher les chaînes correspondantes',
			'iptv.hideMatches' => 'Masquer les chaînes correspondantes',
			'iptv.pickerCredit' => 'Inspiré de · M3U Web Picker · Zachary Schmook (@zschmook) et des contributeurs',
			'iptv.exportPrivate' => 'Les adresses des flux peuvent contenir vos identifiants. Enregistrez la liste dans un emplacement privé.',
			'iptv.dynamicStreamExport' => 'Le portail crée un nouveau lien à chaque lecture. Vous pouvez exporter le guide.',
			'iptv.moveUp' => 'Mouvement en haut',
			'iptv.moveDown' => 'Mouvez-vous en bas',
			'iptv.choosePlaylist' => 'Choisissez le fichier playlist',
			'iptv.affectedChannels' => ({required Object count}) => 'Chaînes · ${count}',
			'appIcon.defaultIcon' => 'Par défaut',
			'auth.quickConnect' => 'Connexion rapide',
			'auth.useQuickConnect' => 'Utiliser la connexion rapide',
			'auth.quickConnectCancel' => 'Annuler',
			'common.cancel' => 'Annuler',
			'common.save' => 'Sauvegarder',
			'common.close' => 'Fermer',
			'common.reset' => 'Réinitialiser',
			'common.submit' => 'Soumettre',
			'common.retry' => 'Réessayer',
			'common.unknown' => 'Inconnu',
			'common.refresh' => 'Rafraîchir',
			'common.yes' => 'Oui',
			'common.no' => 'Non',
			'common.delete' => 'Supprimer',
			'common.edit' => 'Modifier',
			'common.shuffle' => 'Lecture aléatoire',
			'common.connect' => 'Connexion',
			'common.disconnect' => 'Déconnecter',
			'common.play' => 'Lire',
			'common.resume' => 'Reprendre la lecture',
			'common.error' => 'Erreur',
			'common.search' => 'Rechercher',
			'common.home' => 'Accueil',
			'common.back' => 'Retour arrière',
			'common.settings' => 'Paramètres',
			'common.mute' => 'Muet',
			'common.off' => 'Désactivé',
			'common.fullscreen' => 'Plein écran',
			'common.mediaKind.movie' => 'Film',
			'common.mediaKind.season' => 'Saison',
			'common.mediaKind.episode' => 'Épisode',
			'common.mediaKind.artist' => 'Artiste',
			'common.mediaKind.track' => 'Piste',
			'common.mediaKind.playlist' => 'Liste de lecture',
			'common.mediaKind.folder' => 'Dossier',
			'common.mediaKind.photoAlbum' => 'Album photo',
			'screens.subtitleStyling' => 'Style des sous-titres',
			'screens.logs' => 'Journaux',
			'settings.foldableDisplay' => 'Charnière de l’écran pliable',
			'settings.title' => 'Paramètres',
			'settings.language' => 'Langue',
			'settings.theme' => 'Thème',
			'settings.advanced' => 'Avancé',
			'settings.systemTheme' => 'Système',
			'settings.listView' => 'Liste',
			'settings.contentScreensaverAllLibraries' => 'Toutes les médiathèques',
			'settings.rowSizeLarge' => 'Grand',
			'settings.continueWatchingPlay' => 'Lire',
			'settings.episodePlay' => 'Lire',
			'settings.playbackBufferLarge' => 'Grand',
			'settings.playbackBufferExtraLarge' => 'Très Grand',
			'settings.musicQualityTitle' => 'Qualité de la musique',
			'settings.subtitleStyling' => 'Style des sous-titres',
			'settings.cloudBackupUsername' => 'Nom d\'utilisateur',
			'settings.cloudBackupPassword' => 'Mot de passe',
			'settings.skipMarkerModeOff' => 'Désactivé',
			'settings.downloads' => 'Téléchargement',
			'settings.audioChannelLimit' => 'Chaînes audio',
			'settings.audioChannelLimitStereo' => 'Stéréo',
			'settings.hdrSdrConversionDevice' => 'Appareil',
			'settings.hdrSdrConversionPlayer' => 'Joueur',
			'settings.deinterlaceOff' => 'Désactivé',
			'settings.deinterlaceVideo' => 'Vidéo',
			'settings.general' => 'Général',
			'settings.display' => 'Affichage',
			'settings.liveTv' => 'Télé en direct',
			'settings.player' => 'Joueur',
			'settings.quality' => 'Qualité',
			'settings.subtitles' => 'Sous-titres',
			'settings.controls' => 'Contrôles',
			'settings.scopePlaybackSpeed' => 'Vitesse de lecture',
			'settings.scopeAspectRatio' => 'Format de l\'image',
			'settings.secondsUnit' => ({required num seconds}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(seconds, one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} seconde', other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} secondes', many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(seconds)} secondes', ), 
			'settings.minutesUnit' => ({required num minutes}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(minutes, one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minute', other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minutes', many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(minutes)} minutes', ), 
			'settings.showTopShelfContent' => 'Apple TV Top Shelf · Continuer à visionner',
			'settings.showTopShelfContentDescription' => 'Désactivez cette option pour afficher uniquement l’image de Pleazyng pour tous les profils.',
			'settings.topShelfUpdateFailed' => 'Impossible de mettre à jour Top Shelf. Réessayez.',
			'settings.showStopButton' => 'Afficher le bouton Arrêter dans le lecteur',
			'settings.showFinishTime' => 'Afficher l’heure de fin',
			'settings.showFinishTimeDescription' => 'Affiche l’heure de fin de la vidéo à côté du temps restant.',
			'themeEditor.custom' => 'Personnalisation',
			'themeEditor.preview' => 'Prévisualisation',
			'themeEditor.slots.text' => 'Texte',
			'search.people' => 'Personnes',
			'hotkeys.actions.chapterNext' => 'Prochain chapitre',
			'hotkeys.actions.chapterPrevious' => 'Chapitre précédent',
			'hotkeys.actions.episodeNext' => 'Épisode suivant',
			'fileInfo.overview' => 'Survol',
			'fileInfo.video' => 'Vidéo',
			'fileInfo.subtitles' => 'Sous-titres',
			'fileInfo.lyrics' => 'Paroles',
			'fileInfo.file' => 'Fichier',
			'fileInfo.codecTag' => 'Balise de codec',
			'fileInfo.resolution' => 'Résolution',
			'fileInfo.bitrate' => 'Débit binaire',
			'fileInfo.aspectRatio' => 'Format de l\'image',
			'fileInfo.profile' => 'Profil',
			'fileInfo.level' => 'Niveau',
			'fileInfo.bitDepth' => 'Profondeur de couleur',
			'fileInfo.pixelFormat' => 'Format de pixel',
			'fileInfo.colorSpace' => 'Espace colorimétrique',
			'fileInfo.colorPrimaries' => 'Primaires colorimétriques',
			'fileInfo.colorTransfer' => 'Transfert de couleur',
			'fileInfo.interlaced' => 'Entrelacé',
			'fileInfo.anamorphic' => 'Anamorphique',
			'fileInfo.language' => 'Langue',
			'fileInfo.channels' => 'Chaînes',
			'fileInfo.sampleRate' => 'Taux d\'échantillonnage',
			'fileInfo.path' => 'Chemin',
			'fileInfo.size' => 'Taille',
			'fileInfo.container' => 'Conteneur',
			'fileInfo.duration' => 'Durée',
			'fileInfo.protocol' => 'Protocole',
			'fileInfo.transcoding' => 'Transcodage',
			'fileInfo.subtitlesOff' => 'Désactivé',
			'fileInfo.flagDefault' => 'Par défaut',
			'fileInfo.flagForced' => 'Forcé',
			'fileInfo.flagExternal' => 'Externe',
			'mediaMenu.deleteEpisodeConfirm' => 'Supprimer l’épisode',
			'mediaMenu.rate' => 'Évaluer',
			'mediaMenu.playFromBeginning' => 'Lire depuis le début',
			'mediaMenu.mediaDeletionDisabledOnServer' => 'La suppression des médias est désactivée sur ce serveur. Autorisez-la dans les paramètres de bibliothèque du serveur.',
			'rateSheet.title' => 'Évaluer',
			'rateSheet.server' => 'Serveur',
			'rateSheet.favorite' => 'Favori',
			'accessibility.mediaCardWatched' => 'Vu',
			'accessibility.red' => 'Rouge',
			'accessibility.green' => 'Vert',
			'accessibility.blue' => 'Bleu',
			'videoControls.subtitlesLabel' => 'Sous-titres',
			'videoControls.playNext' => 'Lire le suivant',
			'videoControls.playButton' => 'Lire',
			'videoControls.nextButton' => 'Épisode suivant',
			'videoControls.previousChapterButton' => 'Chapitre précédent',
			'videoControls.nextChapterButton' => 'Prochain chapitre',
			'videoControls.muteButton' => 'Muet',
			'videoControls.unmuteButton' => 'Activer le son',
			'videoControls.qualityColumnHeader' => 'Qualité',
			'videoControls.aspectRatioButton' => 'Format de l\'image',
			'videoControls.language' => 'Langue',
			'videoControls.nextEpisode' => 'Épisode suivant',
			'messages.noResultsFound' => 'Aucun résultat trouvé.',
			'subtitlingStyling.text' => 'Texte',
			'subtitlingStyling.textColor' => 'Couleur du texte',
			'subtitlingStyling.bold' => 'Gras',
			'subtitlingStyling.renderResolutionScreen' => 'Résolution d\'écran',
			'subtitlingStyling.renderResolutionVideo' => 'Résolution vidéo',
			'mpvConfig.deletePreset' => 'Supprimer',
			'profiles.delete' => 'Supprimer',
			'profiles.signOut' => 'Se déconnecter',
			'profiles.removePin' => 'Enlever',
			'profiles.add' => 'Ajouter',
			'profiles.connectionDefault' => 'Par défaut',
			'profiles.removeConnection' => 'Enlever',
			'accountPreferences.preferredAudioLanguage' => 'Langue audio préférée',
			'accountPreferences.preferredSubtitleLanguage' => 'Langue de sous-titres préférée',
			'accountPreferences.watchedIndicatorOptions.none' => 'Jamais',
			'discover.continueWatching' => 'Continuer à visionner',
			'discover.nextUp' => 'À suivre',
			'discover.recentlyAdded' => 'Récemment ajouté',
			'discover.overview' => 'Survol',
			'discover.director' => 'Réalisateur',
			'discover.directors' => 'Réalisateurs',
			'discover.movie' => 'Film',
			'discover.moreLikeThis' => 'Similaires',
			'discover.findNext.chooseHint' => 'Ouvrez un titre, gardez-le pour plus tard ou passez au suivant.',
			'discover.findNext.howItWorks' => 'Comment ça marche',
			'discover.findNext.notNowHelp' => 'Passez ce titre pour le moment. Il reste dans votre bibliothèque.',
			'discover.findNext.saveHelp' => 'Gardez-le dans les sélections enregistrées de ce profil sur cet appareil. Cela ne le télécharge pas.',
			'discover.findNext.openHelp' => 'Sélectionnez la couverture pour afficher les détails. Utilisez l’action principale pour lancer, lire ou ouvrir le titre.',
			'discover.findNext.controlsHelp' => 'Clavier ou télécommande : sélectionnez un bouton, puis appuyez sur Entrée ou Sélectionner. Annuler rétablit votre dernier choix.',
			'discover.findNext.artworkLoading' => 'Chargement de l’illustration…',
			'discover.findNext.artworkUnavailable' => 'Illustration indisponible',
			'discover.findNext.savedFeedback' => 'Ajouté aux sélections enregistrées',
			'discover.findNext.skippedFeedback' => 'Ignoré pour le moment',
			'discover.findNext.releaseToConfirm' => 'Relâchez pour confirmer',
			'discover.findNext.remoteHint' => 'Couverture sélectionnée : ← / → choisir · Sélectionner : détails · ↑ / ↓ : déplacer la sélection',
			'libraries.title' => 'Médiathèques',
			'libraries.scanLibrary' => 'Scanner la médiathèque',
			'libraries.refreshMetadata' => 'Actualiser les métadonnées',
			'libraries.resetFilters' => 'Réinitialiser les filtres',
			'libraries.all' => 'Tout',
			'libraries.sort' => 'Trier',
			'libraries.sortBy' => 'Trier par',
			'libraries.filters' => 'Filtres',
			'libraries.folders' => 'Dossiers',
			'libraries.tabs.browse' => 'Parcourir',
			'libraries.tabs.playlists' => 'Listes de lecture',
			'libraries.groupings.all' => 'Tout',
			'libraries.groupings.movies' => 'Films',
			'libraries.groupings.shows' => 'Séries Télé',
			'libraries.groupings.seasons' => 'Saisons',
			'libraries.groupings.episodes' => 'Épisodes',
			'libraries.groupings.artists' => 'Artistes',
			'libraries.groupings.tracks' => 'Pistes',
			'libraries.groupings.folders' => 'Dossiers',
			'libraries.filterCategories.year' => 'Année',
			'libraries.filterCategories.tag' => 'Étiquette',
			'libraries.filterCategories.unplayed' => 'Non lu',
			'libraries.filterCategories.favorites' => 'Favoris',
			'libraries.sortLabels.title' => 'Titre',
			'libraries.sortLabels.dateAdded' => 'Date d\'ajout',
			'libraries.sortLabels.releaseDate' => 'Date de sortie',
			'libraries.sortLabels.communityRating' => 'Évaluation de la communauté',
			'libraries.sortLabels.datePlayed' => 'Date d\'écoute',
			'libraries.sortLabels.playCount' => 'Nombre de lectures',
			'libraries.sortLabels.runtime' => 'Durée',
			'libraries.sortLabels.premiereDate' => 'Date de l\'avant-première',
			'libraries.sortLabels.airTime' => 'Heure de diffusion',
			'libraries.sortLabels.random' => 'Aléatoire',
			'libraries.sortLabels.size' => 'Taille',
			'libraries.advancedFilters.yes' => 'Oui',
			'libraries.advancedFilters.no' => 'Non',
			'hubDetail.title' => 'Titre',
			'hubDetail.dateAdded' => 'Date d\'ajout',
			'navigation.libraries' => 'Médiathèques',
			'navigation.downloads' => 'Téléchargement',
			'navigation.liveTv' => 'Télé en direct',
			'explore.status.ended' => 'Terminé',
			'explore.status.upcoming' => 'À venir',
			'explore.badge.available' => 'Disponible',
			'explore.format.tv' => 'Télé',
			'explore.format.movie' => 'Film',
			'explore.format.music' => 'Musique',
			'explore.format.other' => 'Autre',
			'explore.sourceMaterial.novel' => 'Roman',
			'explore.sourceMaterial.musicRelease' => 'Musique',
			'explore.sourceMaterial.otherMedia' => 'Autre',
			'explore.creditRole.actor' => 'Acteur',
			'explore.creditRole.director' => 'Réalisateur',
			'explore.creditRole.writer' => 'Scénariste',
			'explore.creditRole.producer' => 'Producteur',
			'explore.creditRole.creator' => 'Créateur',
			'explore.creditRole.composer' => 'Compositeur(trice)',
			'explore.detail.originalTitle' => 'Titre original',
			'explore.detail.language' => 'Langue',
			'explore.detail.ended' => 'Terminé',
			'explore.detail.tags' => 'Étiquettes',
			'explore.detail.schedule' => 'Planning',
			'liveTv.title' => 'Télé en direct',
			'liveTv.unknownHub' => 'Inconnu',
			'liveTv.live' => 'En direct',
			'liveTv.premiereBadge' => 'Nouveau',
			'liveTv.channelsSection' => 'Chaînes',
			'liveTv.programsSection' => 'Programmes',
			'liveTv.favorites' => 'Favoris',
			'liveTv.record' => 'Enregistrer',
			'liveTv.recordSeries' => 'Enregistrer la série',
			'liveTv.recordings' => 'Enregistrements',
			'liveTv.manageRecording' => 'Gérer l\'enregistrement',
			'liveTv.cancelRecording' => 'Annuler l\'enregistrement',
			'liveTv.recordingScheduled' => 'Enregistrement programmé.',
			'liveTv.editRuleAction' => 'Modifier',
			'collections.deleteCollection' => 'Supprimer la Collection',
			'collections.removeFromCollection' => 'Retirer de la collection',
			'playlists.title' => 'Listes de lecture',
			'playlists.playlist' => 'Liste de lecture',
			'playlists.delete' => 'Supprimer la Playlist',
			'playlists.removeItem' => 'Retirer de la liste de lecture',
			'music.instantMix' => 'Mix instantané',
			'music.playNext' => 'Lire le suivant',
			'music.clearQueue' => 'Effacer la file d\'attente',
			'music.lyrics' => 'Paroles',
			'music.stopPlayback' => 'Arrêter la lecture',
			'music.previousTrack' => 'Piste précédente',
			'music.nextTrack' => 'Prochaine piste',
			'music.repeat' => 'Répéter',
			'music.repeatAll' => 'Répéter tous',
			'music.repeatOne' => 'Répéter ce média en boucle',
			'music.discography.live' => 'En direct',
			'music.sleepTimerMinutes' => ({required num n}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(n, one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minute', other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minutes', many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(n)} minutes', ), 
			'music.backTo' => 'Revenir à',
			'music.upNext' => 'À suivre',
			'watchTogether.removeRoom' => 'Enlever',
			'watchTogether.hostBadge' => 'Hôte',
			'watchTogether.playerIdle' => 'Inactif',
			'watchTogether.remove' => 'Enlever',
			'downloads.title' => 'Téléchargement',
			'downloads.tvShows' => 'Séries Télé',
			'downloads.movies' => 'Films',
			'downloads.music' => 'Musique',
			'downloads.downloadNow' => 'Télécharger',
			'downloads.downloadQueued' => 'Téléchargement en file d\'attente.',
			'downloads.deleteAll' => 'Tout supprimer',
			'downloads.allEpisodes' => 'Tous les épisodes',
			'downloads.syncRuleAvailable' => 'Disponible',
			'companionRemote.remote.tabPlay' => 'Lire',
			'companionRemote.remote.tabMore' => 'Plus',
			'companionRemote.remote.tabLibraries' => 'Médiathèques',
			'companionRemote.remote.tabSearch' => 'Rechercher',
			'companionRemote.remote.tabDownloads' => 'Téléchargement',
			'companionRemote.remote.tabSettings' => 'Paramètres',
			'companionRemote.remote.previous' => 'Précédent',
			'companionRemote.remote.next' => 'Suivant',
			'companionRemote.remote.stop' => 'Arrêt',
			'companionRemote.remote.volumeDown' => 'Bas',
			'companionRemote.remote.volumeUp' => 'Haut',
			'companionRemote.remote.fullscreen' => 'Plein écran',
			'companionRemote.remote.subtitles' => 'Sous-titres',
			'videoSettings.playbackSpeed' => 'Vitesse de lecture',
			'videoSettings.hdrToneMappingPlayer' => 'Joueur',
			'videoSettings.audioOutputStereo' => 'Stéréo',
			'videoSettings.audioEqualizerActive' => 'Personnalisation',
			'performanceOverlay.app' => 'Application',
			'performanceOverlay.sampleRate' => 'Taux d\'échantillonnage',
			'performanceOverlay.player' => 'Joueur',
			'performanceOverlay.playMethod' => 'Méthode de lecture',
			'externalPlayer.off' => 'Désactivé',
			'metadataEdit.editMetadata' => 'Modifier',
			'metadataEdit.screenTitle' => 'Modifier les métadonnées',
			'metadataEdit.title' => 'Titre',
			'metadataEdit.sortTitle' => 'Titre de tri',
			'metadataEdit.originalTitle' => 'Titre original',
			'metadataEdit.releaseDate' => 'Date de sortie',
			'metadataEdit.tagline' => 'Slogan',
			'metadataEdit.poster' => 'Affiche',
			'metadataEdit.allEpisodes' => 'Tous les épisodes',
			'metadataEdit.never' => 'Jamais',
			'metadataEdit.seasons' => 'Saisons',
			'metadataEdit.hide' => 'Cacher',
			'metadataEdit.preferredAudioLanguage' => 'Langue audio préférée',
			'metadataEdit.preferredSubtitleLanguage' => 'Langue de sous-titres préférée',
			'metadataEdit.tags' => 'Étiquettes',
			'metadataEdit.director' => 'Réalisateur',
			'metadataEdit.writer' => 'Scénariste',
			'metadataEdit.producer' => 'Producteur',
			'metadataEdit.imageUploadLimits' => '≤ 10 MiB · ≤ 64 MP',
			'metadataEdit.metadataConflict' => 'Le même champ a été modifié ailleurs. Rouvrez l’éditeur et vérifiez les dernières valeurs avant d’enregistrer.',
			'matchScreen.titleHint' => 'Titre',
			'matchScreen.yearHint' => 'Année',
			'matchScreen.search' => 'Rechercher',
			'seerr.seasons' => 'Saisons',
			'seerr.advancedOptions' => 'Avancé',
			'seerr.tags' => 'Étiquettes',
			'seerr.statusAvailable' => 'Disponible',
			'seerr.requestSeasons' => 'Demander les saisons manquantes',
			'seerr.notifyMe' => 'Me prévenir de la disponibilité',
			'seerr.notifyMe4k' => 'Me prévenir de la disponibilité en 4K',
			'seerr.notificationsOn' => 'Alerte de disponibilité activée',
			'seerr.notificationsEnabled' => 'Nous vous préviendrons dès que ce sera disponible',
			'seerr.notificationsDisabled' => 'Alerte de disponibilité désactivée',
			'seerr.notificationFailed' => 'Impossible de mettre à jour l’alerte de disponibilité',
			'seerr.withdrawRequest' => 'Retirer la demande',
			'services.libraryFilter.modeBlacklist' => 'Liste noire',
			'services.libraryFilter.libraries' => 'Médiathèques',
			'addServer.username' => 'Nom d\'utilisateur',
			'addServer.password' => 'Mot de passe',
			'addServer.signIn' => 'Se connecter',
			'watchLink.copy' => 'Copier',
			'homeLayout.home' => 'Accueil',
			'homeLayout.continueWatching' => 'Continuer à visionner',
			'homeLayout.recentlyAdded' => 'Récemment ajouté',
			'homeLayout.hide' => 'Cacher',
			'homeLayout.remove' => 'Enlever',
			'fileSources.name' => 'Nom',
			'fileSources.username' => 'Nom d\'utilisateur',
			'fileSources.password' => 'Mot de passe',
			'fileSources.connect' => 'Connexion',
			'fileSources.cancel' => 'Annuler',
			'fileSources.save' => 'Sauvegarder',
			'fileSources.close' => 'Fermer',
			'fileSources.refresh' => 'Rafraîchir',
			'fileSources.continueReading' => 'Continuer la lecture',
			'fileSources.continueListening' => 'Reprendre l\'écoute',
			'fileSources.continueWatching' => 'Continuer à visionner',
			'fileSources.play' => 'Lire',
			'fileSources.stop' => 'Arrêt',
			'fileSources.delete' => 'Supprimer',
			'fileSources.speed' => 'Vitesse de lecture',
			'fileSources.sleepOff' => 'Désactivé',
			'fileSources.fontSize' => 'Taille du texte',
			'fileSources.video' => 'Vidéo',
			'fileSources.all' => 'Tout',
			'fileSources.signIn' => 'Se connecter',
			'fileSources.none' => 'Aucun',
			'fileSources.fullscreen' => 'Plein écran',
			'fileSources.audiobooks' => 'Livres audio',
			'fileSources.leftToRight' => 'Gauche à droite',
			'fileSources.rightToLeft' => 'Droite à gauche',
			'fileSources.minutes' => ({required num count}) => (_root.$meta.cardinalResolver ?? PluralResolvers.cardinal('fr'))(count, one: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minute', other: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minutes', many: '${NumberFormat.decimalPattern(LocalePreferences.formattingLocaleName).format(count)} minutes', ), 
			'fileSources.googleDrive' => 'Google Drive',
			'fileSources.isoDateHint' => 'YYYY-MM-DD',
			'householdSetup.title' => 'Configuration du foyer',
			'issueReport.title' => 'Signaler un problème',
			'issueReport.instructions' => 'Balayez le code QR pour ouvrir un brouillon GitHub prérempli. Vérifiez-le et envoyez-le quand vous êtes prêt.',
			'issueReport.privacy' => 'Le brouillon contient la version de l’application, la plateforme et le nombre de connexions. Il exclut les adresses des serveurs, les noms de comptes et de profils, les titres et les chemins de fichiers.',
			'issueReport.logPrivacy' => 'Les journaux sont facultatifs. Vérifiez-les avant l’envoi. Leur identifiant est ajouté au brouillon, qui peut être public.',
			'issueReport.openDraft' => 'Ouvrir le brouillon GitHub',
			'romm.chooseFile' => appleStoreRestricted ? '' : ('Choose a game file'),
			'romm.chooseCopy' => appleStoreRestricted ? '' : ('Choose an exact game copy'),
			'romm.favorite' => appleStoreRestricted ? '' : ('Favorite'),
			'romm.startFresh' => appleStoreRestricted ? '' : ('Start from the beginning'),
			'romm.automatic' => appleStoreRestricted ? '' : ('Automatic'),
			'romm.noJoinable' => appleStoreRestricted ? '' : ('No games are accepting players.'),
			'romm.downloadAgain' => appleStoreRestricted ? '' : ('Download again'),
			'romm.offlineUnverified' => appleStoreRestricted ? '' : ('Saved offline. This server did not provide a checksum; only the local file fingerprint is available.'),
			'romm.achievementCount' => appleStoreRestricted ? '' : ('Achievements'),
			'romm.saveInProgress' => appleStoreRestricted ? '' : ('A save is still being captured. Keep the game open and try again.'),
			'romm.browserSaveHelp' => appleStoreRestricted ? '' : ('Use the player’s save and exit controls first. Then close this screen. Pending browser saves remain in this profile’s player storage.'),
			'romm.savedClose' => appleStoreRestricted ? '' : ('I saved; close the player'),
			'romm.cardImportRequired' => appleStoreRestricted ? '' : ('The streaming computer has an existing memory card. Keep it in your RomM account before playing, or explicitly erase that card.'),
			'romm.cardUnreadable' => appleStoreRestricted ? '' : ('The existing memory card could not be read. Cancel to recover it in RomM, or explicitly erase it to continue.'),
			'romm.adoptCard' => appleStoreRestricted ? '' : ('Keep existing card'),
			'romm.discardContainerCard' => appleStoreRestricted ? '' : ('Erase existing card'),
			'romm.coreVersionDifferent' => appleStoreRestricted ? '' : ('This state belongs to another core version. Use a compatible in-game save or start from the beginning.'),
			'romm.nativeCloudResume' => appleStoreRestricted ? '' : ('Resume saved progress'),
			'romm.streamSaving' => appleStoreRestricted ? '' : ('The server is saving. Wait for it to finish before exiting.'),
			'romm.noLocalSave' => appleStoreRestricted ? '' : ('There is no compatible local progress to restore.'),
			'romm.completedAll' => appleStoreRestricted ? '' : ('Completed 100%'),
			'romm.status' => appleStoreRestricted ? '' : ('Progress'),
			'romm.backlogged' => appleStoreRestricted ? '' : ('In backlog'),
			'romm.nowPlaying' => appleStoreRestricted ? '' : ('Now playing'),
			'romm.completed' => appleStoreRestricted ? '' : ('Completed'),
			'romm.playing' => appleStoreRestricted ? '' : ('Playing'),
			'romm.unplayed' => appleStoreRestricted ? '' : ('Unplayed'),
			'romm.syncComplete' => appleStoreRestricted ? '' : ('Saves synchronized'),
			'romm.netplayHelp' => appleStoreRestricted ? '' : ('Shared server sessions support joining. Browser netplay requires RomM’s own session authentication and is not enabled by device-token pairing.'),
			'romm.title' => appleStoreRestricted ? '' : ('RomM'),
			'romm.connect' => appleStoreRestricted ? '' : ('Connect RomM'),
			'romm.connections' => appleStoreRestricted ? '' : ('RomM libraries'),
			'romm.connectionHelp' => appleStoreRestricted ? '' : ('Browse your RomM collection and play supported games here.'),
			'romm.serverAddress' => appleStoreRestricted ? '' : ('Server address'),
			'romm.serverName' => appleStoreRestricted ? '' : ('Library name'),
			'romm.token' => appleStoreRestricted ? '' : ('Client API token'),
			'romm.pair' => appleStoreRestricted ? '' : ('Pair this device'),
			'romm.pairHelp' => appleStoreRestricted ? '' : ('Open the approval page on a signed-in device, review the requested access, and approve this code.'),
			'romm.openApproval' => appleStoreRestricted ? '' : ('Open approval page'),
			'romm.manualToken' => appleStoreRestricted ? '' : ('Use a client token'),
			'romm.manualTokenHelp' => appleStoreRestricted ? '' : ('Create a personal client token in RomM with library, save and device permissions.'),
			'romm.pairing' => appleStoreRestricted ? '' : ('Waiting for approval…'),
			'romm.cancel' => appleStoreRestricted ? '' : ('Cancel'),
			'romm.save' => appleStoreRestricted ? '' : ('Save'),
			'romm.close' => appleStoreRestricted ? '' : ('Close'),
			'romm.remove' => appleStoreRestricted ? '' : ('Disconnect'),
			'romm.removeHelp' => appleStoreRestricted ? '' : ('Remove this connection from this profile? Your server library and saves will remain available in RomM.'),
			'romm.refresh' => appleStoreRestricted ? '' : ('Refresh'),
			'romm.reconnect' => appleStoreRestricted ? '' : ('Reconnect'),
			'romm.sessionOnly' => appleStoreRestricted ? '' : ('Signed in for this session. Sign in again after restarting this device.'),
			'romm.allLibraries' => appleStoreRestricted ? '' : ('All libraries'),
			'romm.allPlatforms' => appleStoreRestricted ? '' : ('All platforms'),
			'romm.allCollections' => appleStoreRestricted ? '' : ('All collections'),
			'romm.more' => appleStoreRestricted ? '' : ('Load more games'),
			'romm.noGames' => appleStoreRestricted ? '' : ('No games found'),
			'romm.cached' => appleStoreRestricted ? '' : ('Showing saved library information.'),
			'romm.variants' => appleStoreRestricted ? '' : ('Other copies'),
			'romm.files' => appleStoreRestricted ? '' : ('Game files'),
			'romm.saves' => appleStoreRestricted ? '' : ('Saves and states'),
			'romm.noSaves' => appleStoreRestricted ? '' : ('No saves yet'),
			'romm.play' => appleStoreRestricted ? '' : ('Play'),
			'romm.resume' => appleStoreRestricted ? '' : ('Resume'),
			'romm.playWith' => appleStoreRestricted ? '' : ('Play with'),
			'romm.download' => appleStoreRestricted ? '' : ('Keep offline'),
			'romm.offline' => appleStoreRestricted ? '' : ('Available offline'),
			'romm.downloadProgress' => appleStoreRestricted ? '' : ('Downloading…'),
			'romm.cancelDownload' => appleStoreRestricted ? '' : ('Cancel download'),
			'romm.removeOffline' => appleStoreRestricted ? '' : ('Remove offline copy'),
			'romm.storage' => appleStoreRestricted ? '' : ('Offline storage'),
			'romm.storageLimit' => appleStoreRestricted ? '' : ('Storage limit (GiB)'),
			'romm.browser' => appleStoreRestricted ? '' : ('In-app browser player'),
			'romm.stream' => appleStoreRestricted ? '' : ('Stream from server'),
			'romm.native' => appleStoreRestricted ? '' : ('On this device'),
			'romm.emulatorJs' => appleStoreRestricted ? '' : ('EmulatorJS'),
			'romm.ruffle' => appleStoreRestricted ? '' : ('Ruffle'),
			'romm.jsDos' => appleStoreRestricted ? '' : ('js-dos'),
			'romm.pico8' => appleStoreRestricted ? '' : ('PICO-8'),
			'romm.easyRpg' => appleStoreRestricted ? '' : ('EasyRPG'),
			'romm.browserUnavailable' => appleStoreRestricted ? '' : ('An embedded browser player is not available in this build.'),
			'romm.nativeUnavailable' => appleStoreRestricted ? '' : ('The native emulator core is not installed in this build.'),
			'romm.refreshBeforePlay' => appleStoreRestricted ? '' : ('Refresh this library to check available players.'),
			'romm.missing' => appleStoreRestricted ? '' : ('This copy has no game files on the server.'),
			'romm.noRoute' => appleStoreRestricted ? '' : ('No compatible in-app player is available for this copy.'),
			'romm.firmware' => appleStoreRestricted ? '' : ('Firmware'),
			'romm.firmwareHelp' => appleStoreRestricted ? '' : ('Some systems need firmware. Manage it in RomM; the selected emulator reports any missing requirements at launch.'),
			'romm.achievements' => appleStoreRestricted ? '' : ('RetroAchievements'),
			'romm.achievementsHelp' => appleStoreRestricted ? '' : ('Achievement information comes from RomM. The browser player does not earn new achievements.'),
			'romm.screenshots' => appleStoreRestricted ? '' : ('Screenshots'),
			'romm.manual' => appleStoreRestricted ? '' : ('Manual'),
			'romm.importSave' => appleStoreRestricted ? '' : ('Import save'),
			'romm.exportSave' => appleStoreRestricted ? '' : ('Export'),
			'romm.importState' => appleStoreRestricted ? '' : ('Import state'),
			'romm.saveImported' => appleStoreRestricted ? '' : ('Save imported'),
			'romm.saveExported' => appleStoreRestricted ? '' : ('Save exported'),
			'romm.engine' => appleStoreRestricted ? '' : ('Emulator identity'),
			'romm.slot' => appleStoreRestricted ? '' : ('Save slot'),
			'romm.core' => appleStoreRestricted ? '' : ('Core identity'),
			'romm.compatibilityHelp' => appleStoreRestricted ? '' : ('Save states require the same emulator and compatible core version. Choose the exact game copy before importing.'),
			'romm.saveConflict' => appleStoreRestricted ? '' : ('Both copies changed. Keep both versions, use the server copy, or explicitly replace it.'),
			'romm.keepBoth' => appleStoreRestricted ? '' : ('Keep both'),
			'romm.useServer' => appleStoreRestricted ? '' : ('Use server copy'),
			'romm.replaceServer' => appleStoreRestricted ? '' : ('Replace server copy'),
			'romm.pendingSaves' => appleStoreRestricted ? '' : ('Saves waiting to sync'),
			'romm.sync' => appleStoreRestricted ? '' : ('Sync saves'),
			'romm.savedLocally' => appleStoreRestricted ? '' : ('Progress kept on this device; upload is pending.'),
			'romm.pause' => appleStoreRestricted ? '' : ('Pause'),
			'romm.kContinue' => appleStoreRestricted ? '' : ('Continue'),
			_ => null,
		} ?? switch (path) {
			'romm.saveState' => appleStoreRestricted ? '' : ('Save state'),
			'romm.loadState' => appleStoreRestricted ? '' : ('Load state'),
			'romm.saveAndExit' => appleStoreRestricted ? '' : ('Save and exit'),
			'romm.exitWithoutSaving' => appleStoreRestricted ? '' : ('Exit without saving'),
			'romm.exitConfirm' => appleStoreRestricted ? '' : ('Finish this game session?'),
			'romm.saveExitHelp' => appleStoreRestricted ? '' : ('Save your progress before leaving. Keep this screen open until saving finishes.'),
			'romm.starting' => appleStoreRestricted ? '' : ('Starting game…'),
			'romm.connecting' => appleStoreRestricted ? '' : ('Connecting…'),
			'romm.busy' => appleStoreRestricted ? '' : ('The streaming computer is occupied.'),
			'romm.streamEnded' => appleStoreRestricted ? '' : ('The streaming session ended.'),
			'romm.retry' => appleStoreRestricted ? '' : ('Try again'),
			'romm.disc' => appleStoreRestricted ? '' : ('Change disc'),
			'romm.memoryCard' => appleStoreRestricted ? '' : ('Memory card'),
			'romm.multiplayer' => appleStoreRestricted ? '' : ('Allow players to join'),
			'romm.join' => appleStoreRestricted ? '' : ('Join game'),
			'romm.copyLink' => appleStoreRestricted ? '' : ('Copy game link'),
			'romm.linkCopied' => appleStoreRestricted ? '' : ('Game link copied'),
			'romm.openLink' => appleStoreRestricted ? '' : ('Open game link'),
			'romm.linkHelp' => appleStoreRestricted ? '' : ('Paste a Pleazyng game link. Connect the matching RomM server before opening it.'),
			'romm.copyMismatch' => appleStoreRestricted ? '' : ('This link identifies a different copy. Choose the intended game from your library.'),
			'romm.requestStatus' => appleStoreRestricted ? '' : ('Library indexing'),
			'romm.notIndexed' => appleStoreRestricted ? '' : ('The requested game is not indexed in this library yet.'),
			'romm.touchControls' => appleStoreRestricted ? '' : ('Touch controls'),
			'romm.controls' => appleStoreRestricted ? '' : ('Controls'),
			'romm.resetControls' => appleStoreRestricted ? '' : ('Reset controls'),
			'romm.playerOne' => appleStoreRestricted ? '' : ('Player 1'),
			'romm.select' => appleStoreRestricted ? '' : ('Select'),
			'romm.start' => appleStoreRestricted ? '' : ('Start'),
			'romm.up' => appleStoreRestricted ? '' : ('Up'),
			'romm.down' => appleStoreRestricted ? '' : ('Down'),
			'romm.left' => appleStoreRestricted ? '' : ('Left'),
			'romm.right' => appleStoreRestricted ? '' : ('Right'),
			'romm.connectingStream' => appleStoreRestricted ? '' : ('Waiting for the server emulator…'),
			'romm.saveFailed' => appleStoreRestricted ? '' : ('Saving did not finish. Keep this session open and try again.'),
			'romm.httpHelp' => appleStoreRestricted ? '' : ('This server uses unencrypted HTTP. Connect on a network you trust.'),
			'romm.invalidAddress' => appleStoreRestricted ? '' : ('Enter an HTTP or HTTPS server address without a password, query or fragment.'),
			'romm.invalidConnection' => appleStoreRestricted ? '' : ('This connection is invalid. Connect the server again.'),
			'romm.invalidToken' => appleStoreRestricted ? '' : ('Enter a valid client token.'),
			'romm.invalidResponse' => appleStoreRestricted ? '' : ('The server returned an unsupported response.'),
			'romm.responseTooLarge' => appleStoreRestricted ? '' : ('The server response exceeded the supported size.'),
			'romm.signInAgain' => appleStoreRestricted ? '' : ('Sign in to this library again.'),
			'romm.permissionDenied' => appleStoreRestricted ? '' : ('Your RomM account or client token does not permit this action.'),
			'romm.notFound' => appleStoreRestricted ? '' : ('This item is no longer available.'),
			'romm.serverError' => appleStoreRestricted ? '' : ('The RomM server could not complete this request.'),
			'romm.connectionFailed' => appleStoreRestricted ? '' : ('Could not connect to RomM. Check the server and try again.'),
			'romm.cancelled' => appleStoreRestricted ? '' : ('Cancelled'),
			'romm.notConnected' => appleStoreRestricted ? '' : ('Connect this RomM library first.'),
			'romm.accountMismatch' => appleStoreRestricted ? '' : ('This connection belongs to a different RomM account. Add it as a separate library.'),
			'romm.connectionLimit' => appleStoreRestricted ? '' : ('This profile already has the maximum number of RomM connections.'),
			'romm.conflict' => appleStoreRestricted ? '' : ('The server copy changed. Review both versions before replacing anything.'),
			'romm.invalidFile' => appleStoreRestricted ? '' : ('This file cannot be used here.'),
			'romm.saveUploadFailed' => appleStoreRestricted ? '' : ('The save could not be uploaded.'),
			'romm.quotaExceeded' => appleStoreRestricted ? '' : ('There is not enough space within the offline storage limit.'),
			'romm.checksumFailed' => appleStoreRestricted ? '' : ('The downloaded file did not match the server checksum.'),
			'romm.downloadChanged' => appleStoreRestricted ? '' : ('This game file changed during the download. Refresh and try again.'),
			'romm.unsupportedArchive' => appleStoreRestricted ? '' : ('Native play needs extracted game files. Choose an extracted copy or use the browser player.'),
			'romm.nativeError' => appleStoreRestricted ? '' : ('The emulator could not start this copy. Check its core and firmware requirements.'),
			'romm.authorization_pending' => appleStoreRestricted ? '' : ('Waiting for approval…'),
			'romm.slow_down' => appleStoreRestricted ? '' : ('Waiting for approval…'),
			'romm.access_denied' => appleStoreRestricted ? '' : ('Device access was declined.'),
			'romm.expired_token' => appleStoreRestricted ? '' : ('This pairing code expired. Start pairing again.'),
			'subtitleCapture.loadingModel' => 'Chargement du modèle vocal local…',
			'subtitleCapture.loadingModelProgress' => ({required Object percent}) => 'Chargement du modèle vocal local (${percent}%)…',
			'subtitleCapture.downloadingModel' => 'Téléchargement du modèle vocal…',
			'subtitleCapture.downloadingModelProgress' => ({required Object percent}) => 'Téléchargement du modèle vocal (${percent}%)…',
			'subtitleCapture.capturing' => 'Capture locale de l’audio décodé. Les sous-titres apparaîtront bientôt.',
			'subtitleCapture.startFailed' => 'Impossible de démarrer les sous-titres en direct. Vérifiez la sortie audio et réessayez.',
			'subtitleCapture.inferenceFailed' => 'La reconnaissance vocale a échoué. Arrêtez la capture et réessayez.',
			'subtitleCapture.noSpeech' => 'Aucun sous-titre vocal n’a été produit. Vérifiez la piste audio et réessayez.',
			'subtitleCapture.captured' => ({required Object count}) => 'Segments de sous-titres capturés dans la partie regardée : ${count}.',
			'subtitleCapture.playbackEnded' => 'La lecture est terminée. La transcription capturée a été supprimée.',
			'subtitleCapture.playbackChanged' => 'La lecture a changé. La transcription capturée a été supprimée.',
			'subtitleCapture.audioTrackChanged' => 'La piste audio a changé. Relancez la capture sur la piste actuelle.',
			'subtitleCapture.listening' => ({required Object count}) => 'Écoute locale sur le CPU. Paquets audio capturés : ${count}.',
			'subtitleCapture.captureUnavailable' => 'L’audio décodé n’est pas disponible sur cette sortie. Essayez une sortie audio prise en charge.',
			'subtitleCapture.waitingForAudio' => 'En attente d’audio décodé. La lecture est peut-être en pause.',
			'subtitleCapture.captureStopped' => 'La capture en direct s’est arrêtée. Vérifiez la lecture et réessayez.',
			'subtitleCapture.preparing' => 'Préparation des sous-titres en direct…',
			'subtitleCapture.downloadingDetector' => 'Téléchargement du détecteur de parole…',
			'subtitleCapture.downloadingDetectorProgress' => ({required Object percent}) => 'Téléchargement du détecteur de parole (${percent}%)…',
			'subtitleCapture.transcribing' => 'Transcription locale de l’audio…',
			'subtitleCapture.transcribingProgress' => ({required Object percent}) => 'Transcription locale de l’audio (${percent}%)…',
			'subtitleCapture.translating' => 'Traduction locale de la parole en anglais…',
			'subtitleCapture.translatingProgress' => ({required Object percent}) => 'Traduction locale de la parole en anglais (${percent}%)…',
			'subtitleCapture.processingAudio' => 'Traitement local de l’audio…',
			'subtitleCapture.processingAudioProgress' => ({required Object percent}) => 'Traitement local de l’audio (${percent}%)…',
			'subtitleCapture.cpuFallback' => 'Le traitement vocal sur le GPU a échoué. Nouvelle tentative sur le CPU…',
			'musicTools.serverAnalysis' => 'Analyse du serveur',
			'musicTools.sonicAnalysis' => 'Analyse sonore',
			'musicTools.serverAnalysisScope' => 'Toutes les bibliothèques musicales admissibles de ce serveur. Leurs paramètres d’analyse ne sont pas modifiés.',
			'musicTools.serverActivities' => 'Activités du serveur',
			'musicTools.playlistSharing' => 'Accès à la liste',
			'musicTools.playlistRecipient' => 'Nom d’utilisateur Plex ou courriel',
			'musicTools.playlistSharingHint' => 'Accordez l’accès à cette liste et à ses pistes. Le destinataire devra peut-être accepter une invitation.',
			'musicTools.playlistSharingFailed' => 'Impossible de demander l’accès à la liste.',
			'musicTools.playlistSharingAccepted' => 'Plex a accepté la demande d’accès.',
			'musicTools.playlistAccessList' => 'Accès actuel',
			'musicTools.playlistAccessNone' => 'Aucun accès accordé à cette liste',
			'musicTools.sharedPlaylists' => 'Listes partagées',
			'musicExperience.bluetoothDriving' => 'Sorties Bluetooth pour la conduite',
			'musicExperience.bluetoothDrivingHint' => 'Choisissez les sorties Bluetooth connectées qui ouvrent automatiquement la vue conduite.',
			'subtitleAiUi.liveCaptureStart' => 'Démarrer les sous-titres en direct',
			'subtitleAiUi.liveCaptureStop' => 'Arrêter les sous-titres en direct',
			'bookmarkMigration.unassigned' => 'Signets d’une version non identifiée',
			'bookmarkMigration.assignToVersion' => 'Attribuer à cette version',
			'lending.overdrive' => 'OverDrive',
			_ => null,
		};
	}
}
