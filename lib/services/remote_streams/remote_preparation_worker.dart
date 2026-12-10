import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../sources/podcast_background_refresh.dart';
import 'remote_stream_store.dart';
import 'remote_streaming_provider.dart';
import 'preparation_scheduler.dart';
import '../../utils/apple_store_profile.dart';

part 'remote_preparation_entrypoints.dart';

Future<bool> runRemotePreparationWorker() async {
  final deadline = DateTime.now().add(const Duration(minutes: 6));
  var success = true;
  try {
    await refreshScheduledPodcasts(DateTime.now().add(const Duration(minutes: 4)));
  } on Object {
    // Keep the worker installed after a failed feed/download pass.
    success = false;
  }
  // Store profile restrictions cover remote-stream preparation, not a user's
  // explicitly enabled podcast subscriptions and offline episodes.
  if (appleStoreRestricted) return success;
  final worker = RemoteStreamingProvider(backgroundWorker: true);
  try {
    for (final profile in await RemoteStreamStore.profiles()) {
      if (DateTime.now().isAfter(deadline)) return false;
      success = await _runProfile(worker, profile, deadline) && success;
    }
    if (success) await RemoteStreamStore.cancelRecoveryWhenIdle(PreparationScheduler.cancel);
    return success;
  } on Object {
    return false;
  } finally {
    worker.dispose();
  }
}

Future<bool> _runProfile(RemoteStreamingProvider worker, String profile, DateTime deadline) async {
  try {
    await worker.runBackgroundProfile(profile, deadline);
    return true;
  } on Object {
    // Keep the worker scheduled for the failed profile and continue with the
    // remaining journals.
    return false;
  }
}
