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
  if (appleStoreRestricted) return false;
  final worker = RemoteStreamingProvider(backgroundWorker: true);
  try {
    final deadline = DateTime.now().add(const Duration(minutes: 6));
    // Reserve a bounded share of the scheduler allowance for RSS refreshes.
    try {
      await refreshScheduledPodcasts(DateTime.now().add(const Duration(seconds: 55)));
    } on Object {
      // RSS storage or network failures do not strand existing preparation jobs.
    }
    var success = true;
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
