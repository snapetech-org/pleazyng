import 'dart:async';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../focus/focusable_text_field.dart';
import '../../games/moonlight_web_invite.dart';
import '../../i18n/strings.g.dart';
import 'romm_web_surface.dart';

class MoonlightWebScreen extends StatefulWidget {
  const MoonlightWebScreen({super.key});

  @override
  State<MoonlightWebScreen> createState() => _MoonlightWebScreenState();
}

class _MoonlightWebScreenState extends State<MoonlightWebScreen> {
  final _address = TextEditingController();
  final _surface = GlobalKey<RommWebSurfaceState>();
  MoonlightWebInvite? _invite;
  String? _partition;
  bool _invalid = false;
  bool _failed = false;
  bool _leaving = false;

  void _join() {
    final invite = MoonlightWebInvite.parse(_address.text);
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
    final surface = _surface.currentState;
    if (surface != null) {
      try {
        await surface
            .evaluate(
              'navigator.sendBeacon("/api/share/player/leave", '
              'new Blob(["{}"], {type:"application/json"}))',
            )
            .timeout(const Duration(seconds: 1));
      } catch (_) {
        // Closing the surface still disconnects the media transport.
      }
    }
    if (!mounted) return;
    setState(() {
      _invite = null;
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
    return PopScope(
      canPop: invite == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && invite != null) unawaited(_leave());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.games.moonlightWeb),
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
                        Text(t.games.moonlightWebHelp),
                        const SizedBox(height: 16),
                        FocusableTextField(
                          controller: _address,
                          decoration: InputDecoration(
                            labelText: t.games.moonlightWebInvite,
                            errorText: _invalid ? t.games.moonlightWebInvalid : null,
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
            : RommWebSurface(
                key: _surface,
                url: invite.url,
                partition: _partition!,
                permits: invite.permits,
                remotePlayer: true,
                onError: () {
                  if (mounted && identical(invite, _invite)) setState(() => _failed = true);
                },
              ),
      ),
    );
  }
}
