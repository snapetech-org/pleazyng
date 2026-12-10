import 'dart:convert';

import 'source_database.dart';
import 'source_models.dart';

const podcastPolicyPrefix = 'podcast-policy-v1:';
const podcastBackgroundStatePrefix = 'podcast-background-v1:';

String podcastBackgroundConsentKey(String source) => 'podcast-background-consent-v1:$source';
String podcastPolicyFingerprint(Map<String, dynamic> policy) => sourceDigest(jsonEncode(policy));

/// A foreground settings save signs off on one exact set of per-show rules.
/// A headless process may consume this authorization, never widen it. The
/// revision makes replacing/revoking an authorization cancel an old worker.
Future<String?> podcastBackgroundConsentRevision(SourceRepository repository, String profile, String source) async {
  final consent = await repository.privatePreference(profile, podcastBackgroundConsentKey(source));
  if (consent['version'] != 1 ||
      consent['authorized'] != true ||
      consent['profile'] != profile ||
      consent['source'] != source ||
      consent['revision'] is! String ||
      (consent['revision'] as String).isEmpty) {
    return null;
  }
  final policy = await repository.preference(profile, '$podcastPolicyPrefix$source');
  if (policy['background'] != true || consent['policy'] != podcastPolicyFingerprint(policy)) return null;
  return consent['revision'] as String;
}

Future<bool> hasPodcastBackgroundConsent(SourceRepository repository, String profile, String source) async =>
    await podcastBackgroundConsentRevision(repository, profile, source) != null;
