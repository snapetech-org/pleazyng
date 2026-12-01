// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <AVFoundation/AVFoundation.h>
#include <algorithm>
#include <array>
#include <deque>
#include <thread>
#include "steam_microphone_capture.h"

// Kept in the plugin's Objective-C++ translation unit so every Apple target,
// including tvOS, receives the same availability guards.
namespace plezy::steam {
namespace {
bool appleMicrophoneAuthorized() {
#if TARGET_OS_TV
  if (@available(tvOS 17.0, *))
    return AVAudioApplication.sharedInstance.recordPermission == AVAudioApplicationRecordPermissionGranted;
  return false;
#else
  return [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio] == AVAuthorizationStatusAuthorized;
#endif
}
std::mutex appleMicrophoneDevice;
struct AppleMicrophoneQueue {
  std::mutex mutex;
  std::array<std::array<int16_t, 11520>, 3> samples{};
  std::array<size_t, 3> lengths{};
  unsigned read = 0, write = 0, count = 0;
  bool failed = false;
};
void captureAppleMicrophone(const std::shared_ptr<Runtime>& runtime, MicrophoneLease lease, NSString* route) {
#if !TARGET_OS_TV
  (void)route;
#endif
  std::unique_lock<std::mutex> device(appleMicrophoneDevice, std::try_to_lock);
  if (!device.owns_lock() || !runtime->microphoneCurrent(lease.epoch) ||
      !appleMicrophoneAuthorized())
    return;
#if !TARGET_OS_OSX
  AVAudioSession* session = [AVAudioSession sharedInstance];
  NSString* category = session.category;
  NSString* mode = session.mode;
  AVAudioSessionCategoryOptions options = session.categoryOptions;
#if TARGET_OS_TV
  const AVAudioSessionCategoryOptions captureOptions = 0;
#else
  const AVAudioSessionCategoryOptions captureOptions = AVAudioSessionCategoryOptionAllowBluetooth |
                                                       AVAudioSessionCategoryOptionDefaultToSpeaker |
                                                       AVAudioSessionCategoryOptionMixWithOthers;
#endif
  if (![session setCategory:AVAudioSessionCategoryPlayAndRecord
                       mode:AVAudioSessionModeVoiceChat
                    options:captureOptions
                      error:nil])
    return;
#endif
  AVAudioEngine* engine = [AVAudioEngine new];
  bool installed = false;
  auto queue = std::make_shared<AppleMicrophoneQueue>();
#if TARGET_OS_TV
  AVAudioSessionPortDescription* previousInput = nil;
  bool changedInput = false;
#endif
  @try {
#if TARGET_OS_TV
    const bool sessionReady = [session setActive:YES error:nil];
    if (sessionReady && route.length > 0 && ![session.currentRoute.inputs.firstObject.UID isEqualToString:route]) {
      previousInput = session.preferredInput;
      for (AVAudioSessionPortDescription* port in session.availableInputs) {
        if (![port.UID isEqualToString:route]) continue;
        changedInput = [session setPreferredInput:port error:nil];
        break;
      }
      if (changedInput) {
        auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(500);
        while (runtime->microphoneCurrent(lease.epoch) && std::chrono::steady_clock::now() < deadline &&
               ![session.currentRoute.inputs.firstObject.UID isEqualToString:route]) {
          std::this_thread::sleep_for(std::chrono::milliseconds(20));
        }
      }
    }
    NSString* captureRoute = session.currentRoute.inputs.firstObject.UID;
    const bool selected = route.length == 0 || [captureRoute isEqualToString:route];
    AVAudioInputNode* input = sessionReady && session.inputAvailable && captureRoute.length > 0 && selected
        ? engine.inputNode : nil;
#else
    AVAudioInputNode* input = engine.inputNode;
#endif
    AVAudioFormat* source = [input outputFormatForBus:0];
    AVAudioFormat* format = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatInt16
                                                             sampleRate:lease.rate
                                                               channels:lease.channels
                                                            interleaved:YES];
    AVAudioConverter* converter = source.sampleRate >= 8000 && source.channelCount > 0 && source.channelCount <= 8
                                      ? [[AVAudioConverter alloc] initFromFormat:source toFormat:format]
                                      : nil;
    AVAudioPCMBuffer* output = converter ? [[AVAudioPCMBuffer alloc] initWithPCMFormat:format frameCapacity:5760] : nil;
    if (converter && output && runtime->microphoneCurrent(lease.epoch)) {
      [input installTapOnBus:0
                  bufferSize:512
                      format:source
                       block:^(AVAudioPCMBuffer* buffer, AVAudioTime*) {
                         // A real-time audio callback never waits for the encoder/network. Drop
                         // a block on contention and keep at most three bounded PCM blocks.
                         std::unique_lock<std::mutex> lock(queue->mutex, std::try_to_lock);
                         if (!lock.owns_lock() || queue->failed || queue->count == 3) return;
                         if (!buffer.frameLength || buffer.frameLength > 4096 ||
                             buffer.format.sampleRate != source.sampleRate ||
                             double(buffer.frameLength) * lease.rate / source.sampleRate + 32 > 5760) {
                           queue->failed = true;
                           return;
                         }
                         __block BOOL supplied = NO;
                         output.frameLength = 0;
                         NSError* error = nil;
                         AVAudioConverterOutputStatus status =
                             [converter convertToBuffer:output
                                                  error:&error
                                     withInputFromBlock:^AVAudioBuffer*(
                                         AVAudioPacketCount, AVAudioConverterInputStatus* inputStatus) {
                                       if (supplied) {
                                         *inputStatus = AVAudioConverterInputStatus_NoDataNow;
                                         return nil;
                                       }
                                       supplied = YES;
                                       *inputStatus = AVAudioConverterInputStatus_HaveData;
                                       return buffer;
                                     }];
                         if (error || status == AVAudioConverterOutputStatus_Error || !output.int16ChannelData) {
                           queue->failed = true;
                           return;
                         }
                         const size_t count = size_t(output.frameLength) * lease.channels;
                         if (count && count <= queue->samples[0].size()) {
                           std::copy_n(output.int16ChannelData[0], count, queue->samples[queue->write].data());
                           std::fill_n(output.int16ChannelData[0], count, 0);
                           queue->lengths[queue->write] = count;
                           queue->write = (queue->write + 1) % 3;
                           ++queue->count;
                         }
                       }];
      installed = true;
#if TARGET_OS_OSX
      const bool sessionReady = true;
#elif !TARGET_OS_TV
      const bool sessionReady = [session setActive:YES error:nil];
#endif
      if (sessionReady && runtime->microphoneCurrent(lease.epoch) && [engine startAndReturnError:nil]) {
        std::array<int16_t, 11520> pcm{};
        auto last = std::chrono::steady_clock::now();
#if TARGET_OS_TV
        auto nextRouteCheck = last;
#endif
        while (runtime->microphoneCurrent(lease.epoch) && engine.running) {
#if TARGET_OS_TV
          // Require another consent action after an input is disconnected or replaced.
          const auto now = std::chrono::steady_clock::now();
          if (now >= nextRouteCheck) {
            if (!appleMicrophoneAuthorized() || !session.inputAvailable ||
                ![session.currentRoute.inputs.firstObject.UID isEqualToString:captureRoute]) break;
            nextRouteCheck = now + std::chrono::milliseconds(100);
          }
#endif
          size_t count = 0;
          {
            std::lock_guard<std::mutex> lock(queue->mutex);
            if (queue->failed) break;
            if (queue->count) {
              count = queue->lengths[queue->read];
              std::copy_n(queue->samples[queue->read].data(), count, pcm.data());
              queue->samples[queue->read].fill(0);
              queue->read = (queue->read + 1) % 3;
              --queue->count;
            }
          }
          if (count) {
            const bool sent = runtime->microphonePcm(lease.epoch, pcm.data(), count);
            pcm.fill(0);
            if (!sent) break;
            last = std::chrono::steady_clock::now();
          } else {
            if (std::chrono::steady_clock::now() - last > std::chrono::seconds(3)) break;
            std::this_thread::sleep_for(std::chrono::milliseconds(5));
          }
        }
        pcm.fill(0);
      }
    }
  } @catch (NSException*) {
    // Device removal or an invalid hardware format is a muted/unavailable path.
  }
  [engine stop];
  if (installed) [engine.inputNode removeTapOnBus:0];
  {
    std::lock_guard<std::mutex> lock(queue->mutex);
    queue->failed = true;
    for (auto& samples : queue->samples) samples.fill(0);
  }
#if !TARGET_OS_OSX
  // Restore only the category we still own; never deactivate another player's
  // audio session or overwrite a category selected after recording began.
  if ([session.category isEqualToString:AVAudioSessionCategoryPlayAndRecord] &&
      [session.mode isEqualToString:AVAudioSessionModeVoiceChat] && session.categoryOptions == captureOptions) {
#if TARGET_OS_TV
    if (changedInput && [session.preferredInput.UID isEqualToString:route])
      [session setPreferredInput:previousInput error:nil];
#endif
    [session setCategory:category mode:mode options:options error:nil];
  }
#endif
}
}  // namespace
inline bool startMicrophoneCapture(std::shared_ptr<Runtime> runtime, NSString* route) {
#if TARGET_OS_TV
  if (!route) return false;
#endif
  if (!runtime || !appleMicrophoneAuthorized()) return false;
  const auto lease = runtime->beginMicrophone();
  if (!lease) return false;
  try {
    std::thread([runtime, lease, route] {
      @autoreleasepool {
        captureAppleMicrophone(runtime, lease, route);
      }
      runtime->finishMicrophone(lease.epoch);
    }).detach();
  } catch (...) {
    runtime->finishMicrophone(lease.epoch);
    return false;
  }
  return true;
}
}  // namespace plezy::steam
