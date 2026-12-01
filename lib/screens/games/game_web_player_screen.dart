import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../focus/focusable_text_field.dart';
import '../../games/moonlight_web_invite.dart';
import '../../games/steam_player_invite.dart';
import '../../i18n/strings.g.dart';
import '../../utils/platform_detector.dart';
import 'romm_web_surface.dart';
import 'tizen_game_web_surface.dart';

class GameWebPlayerScreen extends StatefulWidget {
  const GameWebPlayerScreen({super.key, this.steam = false});
  final bool steam;

  @override
  State<GameWebPlayerScreen> createState() => _GameWebPlayerScreenState();
}

class _GameWebPlayerScreenState extends State<GameWebPlayerScreen> {
  final _address = TextEditingController();
  final _surface = GlobalKey<RommWebSurfaceState>();
  final _tizenSurface = GlobalKey<TizenGameWebSurfaceState>();
  Uri? _invite;
  bool Function(Uri)? _permits;
  String? _partition;
  bool _invalid = false;
  bool _failed = false;
  bool _leaving = false;

  void _join() {
    final moonlight = widget.steam ? null : MoonlightWebInvite.parse(_address.text);
    final invite = widget.steam ? parseSteamPlayerInvite(_address.text) : moonlight?.url;
    _permits = invite == null
        ? null
        : widget.steam
        ? (page) => permitsSteamPlayerPage(invite, page)
        : moonlight!.permits;
    setState(() {
      _invalid = invite == null;
      _invite = invite;
      _failed = false;
      _partition = invite == null ? null : const Uuid().v4();
    });
    if (invite != null) {
      FocusManager.instance.primaryFocus?.unfocus();
      _address.clear();
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    final evaluate = _tizenSurface.currentState?.evaluate ?? _surface.currentState?.evaluate;
    if (evaluate != null) {
      final gateway = widget.steam || _invite?.path == '/moonlight';
      try {
        await evaluate(
          gateway
              ? 'document.getElementById("disconnect")?.click()'
              : 'navigator.sendBeacon("/api/share/player/leave", '
                    'new Blob(["{}"], {type:"application/json"}))',
        ).timeout(const Duration(seconds: 1));
      } catch (_) {
        // Closing the surface still disconnects the media transport.
      }
    }
    if (!mounted) return;
    setState(() {
      _invite = null;
      _permits = null;
      _partition = null;
      _failed = false;
      _leaving = false;
    });
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final invite = _invite;
    void playError() {
      if (mounted && identical(invite, _invite)) setState(() => _failed = true);
    }

    return PopScope(
      canPop: invite == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && invite != null) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.steam ? t.games.steamWebPlayer : t.games.moonlightWeb),
          actions: [if (invite != null) TextButton(onPressed: _leave, child: Text(t.games.disconnect))],
        ),
        body: invite == null
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: SizedBox(
                    width: 520,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(widget.steam ? t.games.steamWebHelp : t.games.moonlightWebHelp),
                        const SizedBox(height: 16),
                        FocusableTextField(
                          controller: _address,
                          decoration: InputDecoration(
                            labelText: widget.steam ? t.games.steamWebInvite : t.games.moonlightWebInvite,
                            errorText: _invalid
                                ? (widget.steam ? t.games.steamWebInvalid : t.games.moonlightWebInvalid)
                                : null,
                          ),
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.go,
                          autocorrect: false,
                          enableSuggestions: false,
                          onSubmitted: (_) => _join(),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(onPressed: _join, child: Text(t.games.play)),
                      ],
                    ),
                  ),
                ),
              )
            : _failed
            ? Center(child: Text(t.games.unavailable))
            : PlatformDetector.isTizenBuild()
            ? TizenGameWebSurface(key: _tizenSurface, url: invite, permits: _permits!, onError: playError)
            : RommWebSurface(
                key: _surface,
                url: invite,
                partition: _partition!,
                permits: _permits!,
                remotePlayer: true,
                onError: playError,
              ),
      ),
    );
  }
}
