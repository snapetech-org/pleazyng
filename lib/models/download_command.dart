import 'download_models.dart';

enum DownloadCommand {
  pause,
  resume,
  retry;

  bool accepts(DownloadStatus? status) => switch (this) {
    pause => status == DownloadStatus.downloading || status == DownloadStatus.queued,
    resume => status == DownloadStatus.paused,
    retry => status == DownloadStatus.failed,
  };
}

/// Counts refer to unique transfer commands, not completed file downloads.
class DownloadCommandResult {
  const DownloadCommandResult({
    this.submitted = 0,
    this.unavailable = 0,
    this.failed = 0,
    this.skipped = 0,
    this.retired = false,
  });
  final int submitted;
  final int unavailable;
  final int failed;
  final int skipped;
  final bool retired;
}
