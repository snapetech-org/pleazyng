#!/usr/bin/env python3
"""Reuse existing translations only for reviewed, equivalent UI labels.

No machine translation or language qualification is implied. The allowlist is
semantic: a game-controller Guide button is deliberately not a TV Guide label.
Regional overrides remain authoritative and empty overrides inherit only when
their declared parent supplies a non-empty translation.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
I18N = ROOT / 'lib/i18n'
PLACEHOLDER = re.compile(r'\$\{[^}]+\}|\$[A-Za-z_]\w*(?:\.\w+)*')

# Destination -> equivalent existing UI label, in preference order.
MAPPINGS = {
    'common.workspaceAudioPlaying': ['videoControls.playbackResumed'],
    'common.on': ['homeLayout.on', 'fileSources.on', 'musicExperience.on'],
    'common.preview': ['themeEditor.preview'],
    'discover.findNext.aiModel': ['musicTools.model'],
    'discover.findNext.localOnly': ['fileSources.localFiles'],
    'discover.selectVersion': ['downloads.selectVersion'],
    'games.audioStereo': ['settings.audioChannelLimitStereo', 'videoSettings.audioOutputStereo'],
    'games.disconnected': ['watchTogether.disconnected'],
    'games.recent': ['musicTools.recent'],
    'games.reconnect': ['common.reconnect', 'fileSources.reconnect'],
    'games.streamDecoder': ['performanceOverlay.decoder'],
    'games.streamHardwareDecoder': ['performanceOverlay.decoderHardware'],
    'games.streamSoftwareDecoder': ['performanceOverlay.decoderSoftware'],
    'iptv.deleteRecordingRule': ['liveTv.deleteRuleTitle'],
    'iptv.movies': ['libraries.groupings.movies', 'downloads.movies'],
    'iptv.password': ['addServer.password', 'fileSources.password'],
    'iptv.play': ['common.play'],
    'iptv.refresh': ['common.refresh'],
    'iptv.required': ['addServer.required'],
    'iptv.season': ['common.mediaKind.season'],
    'iptv.username': ['addServer.username', 'fileSources.username'],
    'karaokeUi.searchSongs': ['livingRoom.searchSongs'],
    'podcasts.indexKey': ['sourceSetup.apiKey', 'musicTools.apiKey'],
    'podcasts.newest': ['metadataEdit.newestFirst'],
    'podcasts.oldest': ['metadataEdit.oldestFirst'],
    'podcasts.syncNow': ['homeLayout.syncNow', 'downloads.syncNow'],
    'podcasts.trending': ['explore.rows.trending'],
    'settings.motionSmoothingOff': ['common.off'],
    'settings.neuralInterpolationPresetPerformance': ['performanceOverlay.performance'],
    'settings.neuralInterpolationPresetQuality': ['settings.quality'],
    'settings.neuralInterpolationPresets': ['mpvConfig.presets', 'themeEditor.presets'],
    'subtitleAiUi.continueButton': ['profiles.continueButton'],
    'subtitleAiUi.discard': ['themeEditor.discard'],
    'subtitleAiUi.original': ['fileInfo.flagOriginal'],
    'subtitleAiUi.searchTranscript': ['bonusExtras.transcript'],
    'videoSettings.motionClarityCustom': ['themeEditor.custom'],
    'videoSettings.motionClarityOriginal': ['settings.audioChannelLimitOriginal'],
    'connectorBrowser.connected': ['watchTogether.connected'],
    'connectorBrowser.manage': ['profiles.manage'],
    'connectorBrowser.add': ['profiles.add'],
    'appAccess.accountSignIn': ['addServer.signIn', 'fileSources.signIn'],
    'appAccess.accountSignOut': ['profiles.signOut'],
    'games.achievements': ['romm.achievementCount'],
    'subtitleAiUi.export': ['romm.exportSave'],
    'bonusExtras.all': ['libraries.all'],
    'bonusExtras.aiOff': ['common.off'],
    'bonusExtras.aiDevice': ['fileSources.localFiles'],
    'bonusExtras.aiModel': ['musicTools.model'],
    'bonusExtras.save': ['common.save'],
    'bonusExtras.cancel': ['common.cancel'],
    'bonusExtras.searchAction': ['common.search'],
    'bonusExtras.completed': ['romm.completed'],
    'appAccess.lgRecoveryTitle': ['appAccess.accountRecoverySaveTitle'],
    'appAccess.lgRecoveryCodeLabel': ['appAccess.accountRecoveryCode'],
    'settings.motionSmoothing': ['productCapabilities.motionSynthesis'],
}

# Only these reviewed mappings may differ by capitalization or end punctuation.
# In particular the controller Guide key is not mapped to the TV-guide label.
LABEL_VARIANTS = {
    'videoSettings.subtitleAutoSearchAgain': ['videoControls.searchSubtitles'],
    'appAccess.lgRecoveryCopy': ['watchTogether.copyCode'],
    'lending.overdriveNewest': ['discover.recentlyAdded'],
    'games.streamAudioChannels': ['settings.audioChannelLimit'],
    'games.reconnecting': ['watchTogether.reconnecting'],
    'subtitleAiUi.syncLowercase': ['homeLayout.sync'],
    'subtitleAiUi.languageCode': ['fileInfo.languageCode'],
    'visualizerUi.playlistName': ['playlists.playlistName'],
    'visualizerUi.deletePlaylist': ['playlists.delete'],
    'karaokeUi.recentlyAdded': ['discover.recentlyAdded'],
}

# These are brand names, standard identifiers, numeric age labels, or SI/IEC
# unit expressions, not English prose. Keep their exact source spelling and
# report them separately from reused translations.
SHARED_TERMS = {
    'discover.findNext.openLibraryName': 'Open Library',
    'externalAccessUi.appleMusic': 'Apple Music',
    'games.familySteamId': 'SteamID64',
    'games.gib': '${value1} / ${value2} GiB',
    'games.gib_da17b9f0': '${value1} GiB',
    'games.mib': '${value1} · ${value2} MiB',
    'games.moonlightWeb': 'MoonlightWeb',
    'games.steamAppID': 'Steam AppID: ${value1}',
    'games.steam_f71a8503': 'Steam',
    'games.vulkan': '${value1} · Vulkan',
    'iptv.dispatcharr': 'Dispatcharr',
    'iptv.tunerr': 'IPTV Tunerr',
    'iptv.xtream': 'Xtream Codes',
    'karaokeUi.inputOffsetSliderLabel': '${value1} ms',
    'karaokeUi.mib': '${value1} MiB',
    'matchScreen.plexDiscover': 'Plex Discover',
    'parentalControls.pinTitle': 'PIN',
    'parentalControls.rating7': '7+',
    'parentalControls.rating13': '13+',
    'parentalControls.rating16': '16+',
    'parentalControls.rating18': '18+',
    'performanceOverlay.neuralP95': 'p95',
    'services.hardcover': 'Hardcover',
    'settings.dvOfflineSdr': 'SDR · H.264',
    'settings.motionSmoothingMpv': 'MPV',
    'sourceSetup.projectGutenberg': 'Project Gutenberg',
    'videoSettings.motionClarityOled': 'OLED',
    'visualizerUi.projectM': 'projectM',
}


def normalized_label(value):
    return re.sub(r'[.!?…]+$', '', value).strip().casefold()


def put_message(tree, path, value):
    parts = path.split('.')
    for part in parts[:-1]:
        tree = tree.setdefault(part, {})
    tree[parts[-1]] = value


def leaves(tree, prefix=''):
    result = {}
    for key, value in tree.items():
        if key.startswith('@'):
            continue
        path = prefix + re.sub(r'\([^)]*\)$', '', key)
        if isinstance(value, dict):
            result.update(leaves(value, path + '.'))
        else:
            result[path] = (tree, key)
    return result


def merged(parent, child):
    result = dict(parent)
    for key, value in child.items():
        result[key] = merged(result[key], value) if isinstance(value, dict) and isinstance(result.get(key), dict) else value
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    catalog = json.loads((I18N / 'locale_catalog.json').read_text())
    parents = catalog['regionalParents']
    raw = {tag: json.loads((I18N / f'{tag}.i18n.json').read_text()) for tag in catalog['locales']}
    english = {key: tree[name] for key, (tree, name) in leaves(raw['en']).items()}
    changes = []

    def resolved(tag):
        return merged(resolved(parents[tag]), raw[tag]) if tag in parents else raw[tag]

    # Parent translations are ready before their regional overrides are read.
    for tag in sorted(raw, key=lambda value: (value in parents, value)):
        if tag == 'en':
            continue
        target = {key: tree[name] for key, (tree, name) in leaves(resolved(tag)).items()}
        changed = False
        for destination, sources in (MAPPINGS | LABEL_VARIANTS).items():
            if target.get(destination) not in ('', None):
                continue
            for source in sources:
                value = target.get(source)
                if not isinstance(value, str) or not value.strip():
                    continue
                source_text, destination_text = english.get(source), english.get(destination)
                if not isinstance(source_text, str) or not isinstance(destination_text, str):
                    continue
                if source_text != destination_text and not (
                    destination in LABEL_VARIANTS
                    and normalized_label(source_text) == normalized_label(destination_text)
                ):
                    continue
                if Counter(PLACEHOLDER.findall(value)) != Counter(PLACEHOLDER.findall(english[destination])):
                    continue
                put_message(raw[tag], destination, value)
                target[destination] = value
                changed = True
                changes.append({
                    'locale': tag,
                    'destination': destination,
                    'source': source,
                    'kind': 'existing-translation-reuse',
                    'translationSha256': hashlib.sha256(value.encode()).hexdigest(),
                })
                break
        for destination, value in SHARED_TERMS.items():
            if target.get(destination) not in ('', None) or english.get(destination) != value:
                continue
            put_message(raw[tag], destination, value)
            target[destination] = value
            changed = True
            changes.append({'locale': tag, 'destination': destination,
                            'source': 'international-name-or-unit',
                            'kind': 'nonlinguistic-shared-term',
                            'translationSha256': hashlib.sha256(value.encode()).hexdigest()})
        unit = target.get('performanceOverlay.fps')
        if isinstance(unit, str) and unit.strip():
            for rate in (48, 50, 60, 72, 90, 100, 120, 144):
                destination = f'videoSettings.motionClarityOutput{rate}'
                if target.get(destination) not in ('', None) or english.get(destination) != f'{rate} fps':
                    continue
                value = f'{rate} {unit}'
                put_message(raw[tag], destination, value)
                changed = True
                changes.append({'locale': tag, 'destination': destination,
                                'source': 'performanceOverlay.fps',
                                'kind': 'existing-frame-rate-unit',
                                'translationSha256': hashlib.sha256(value.encode()).hexdigest()})
        if changed and args.apply:
            (I18N / f'{tag}.i18n.json').write_text(json.dumps(raw[tag], ensure_ascii=False, indent=2) + '\n')
    if args.report:
        args.report.write_text(json.dumps({
            'kind': 'reviewed-catalog-reuse',
            'nativeSpeakerReviewed': False,
            'review': 'Allowlisted equivalent UI labels retain existing catalog values and interpolation. Reviewed case/punctuation variants, existing frame-rate units and exact international identifiers are recorded separately. No language or device qualification is implied.',
            'applied': args.apply,
            'changes': changes,
        }, ensure_ascii=False, indent=2) + '\n')
    kinds = Counter(row['kind'] for row in changes)
    print(f'{"Applied" if args.apply else "Found"} {len(changes)} catalog values across {len({row["locale"] for row in changes})} catalogs: {dict(kinds)}.')


if __name__ == '__main__':
    main()
