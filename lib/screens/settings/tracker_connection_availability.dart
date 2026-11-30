import '../../i18n/strings.g.dart';
import '../../services/plezy_server.dart';
import '../../services/trackers/mal/mal_constants.dart';
import '../../services/trackers/mdblist/mdblist_constants.dart';
import '../../services/trackers/simkl/simkl_constants.dart';
import '../../services/trackers/tracker_constants.dart';
import '../../services/trackers/trakt/trakt_constants.dart';
import '../../utils/platform_detector.dart';

enum TrackerConnectionRequirement {
  appRegistration,
  userRelay;

  String get message => switch (this) {
    appRegistration => t.services.trackerNeedsRegistration,
    userRelay => t.services.trackerNeedsRelay,
  };
}

TrackerConnectionRequirement? trackerConnectionRequirement(TrackerService service) {
  final clientId = switch (service) {
    TrackerService.trakt => TraktConstants.clientId,
    TrackerService.mal => MalConstants.clientId,
    TrackerService.simkl => SimklConstants.v2ClientId,
    TrackerService.mdblist => MdblistConstants.clientId,
    TrackerService.anilist => null,
  };
  if (clientId != null && clientId.trim().isEmpty) return TrackerConnectionRequirement.appRegistration;
  final needsRelay =
      service == TrackerService.anilist || (service == TrackerService.trakt && !PlatformDetector.isTVDevice());
  return needsRelay && !isPleazyngRelayConfigured ? TrackerConnectionRequirement.userRelay : null;
}
