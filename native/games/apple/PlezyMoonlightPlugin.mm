// SPDX-License-Identifier: GPL-3.0-or-later
#if !defined(APPLE_STORE_RESTRICTED)
#import "PlezyMoonlightPlugin.h"
#if TARGET_OS_OSX
#import <AppKit/AppKit.h>
#else
#import <UIKit/UIKit.h>
#endif

#include "SteamAppleSink.h"
#include "../steam/steam_input.h"
#include "../moonlight/transport.h"

#include <cstring>
#include <stdexcept>
#include <thread>
#include <utility>


@interface PlezyMoonlightTexture : NSObject <FlutterTexture> {
  std::mutex lock_;
  CVPixelBufferRef image_;
  std::function<void(bool)> complete_;
}
- (void)setImage:(CVPixelBufferRef)image completion:(std::function<void(bool)>)complete;
@end
@implementation PlezyMoonlightTexture
- (void)setImage:(CVPixelBufferRef)image completion:(std::function<void(bool)>)complete {
  std::function<void(bool)> previous;
  {
    std::lock_guard lock(lock_);
    if (image_) CVPixelBufferRelease(image_);
    image_ = image ? CVPixelBufferRetain(image) : nullptr;
    previous = std::exchange(complete_, std::move(complete));
  }
  if (previous) previous(false);
}
- (CVPixelBufferRef)copyPixelBuffer {
  std::function<void(bool)> done;
  CVPixelBufferRef image;
  {
    std::lock_guard lock(lock_);
    image = image_ ? CVPixelBufferRetain(image_) : nullptr;
    done = std::move(complete_);
  }
  if (done) done(image != nullptr);
  return image;
}
- (void)dealloc {
  [self setImage:nullptr completion:std::function<void(bool)>()];
}
@end

namespace {
using plezy::moonlight::Launch;
using plezy::moonlight::Transport;
using plezy::steam::AppleSink;

NSString* const kReceiver = @"com.plezy/games/moonlight_receiver";
FlutterError* unavailable(NSString* code) {
  return [FlutterError errorWithCode:code message:nil details:nil];
}
std::string string(id object, size_t limit) {
  if (![object isKindOfClass:NSString.class] || [object length] > limit) throw std::invalid_argument("string");
  const char* utf8 = [object UTF8String];
  if (!utf8 || std::strlen(utf8) > limit) throw std::invalid_argument("string");
  return utf8;
}
NSDictionary* map(id object) {
  return [object isKindOfClass:NSDictionary.class] ? object : @{};
}
int number(id object, int lo, int hi) {
  if (![object isKindOfClass:NSNumber.class]) throw std::invalid_argument("number");
  const auto value = [object longLongValue];
  if (value < lo || value > hi) throw std::invalid_argument("number");
  return int(value);
}
NSData* bytes(id object, size_t size) {
  if (![object isKindOfClass:FlutterStandardTypedData.class]) throw std::invalid_argument("bytes");
  NSData* data = [object data];
  if (data.length != size) throw std::invalid_argument("bytes");
  return data;
}
Launch launchFrom(NSDictionary* args) {
  const auto data = map(args[@"launch"]);
  Launch launch;
  launch.address = string(args[@"address"], 253);
  launch.version = string(data[@"appVersion"], 32);
  launch.gfeVersion = string(data[@"gfeVersion"], 64);
  launch.rtsp = string(data[@"rtsp"], 1024);
  launch.serverCodecs = number(data[@"serverCodecs"], 1, INT32_MAX);
  std::memcpy(launch.key.data(), bytes(data[@"key"], 16).bytes, 16);
  std::memcpy(launch.iv.data(), bytes(data[@"iv"], 4).bytes, 4);
  launch.options.width = number(args[@"streamWidth"], 640, 1920);
  launch.options.height = number(args[@"streamHeight"], 360, 1080);
  launch.options.fps = number(args[@"streamFps"], 30, 60);
  launch.options.bitrateKbps = number(args[@"streamBitrateKbps"], 3000, 25000);
  return launch;
}

struct Session : std::enable_shared_from_this<Session> {
  id<FlutterTextureRegistry> textures;
  PlezyMoonlightTexture* surface;
  FlutterMethodChannel* channel;
  int64_t texture = -1;
  Transport transport;
  plezy::steam::BasicInputState<Transport> input{1};
  std::shared_ptr<AppleSink> sink;
  std::atomic<bool> playing{false}, finished{false}, stopping{false};
  std::atomic<bool> videoFailed{false}, audioFailed{false};
  int result = -1;  // Published by finished.

  Session(NSObject<FlutterPluginRegistrar>* registrar, int64_t id)
      : textures(registrar.textures), surface([PlezyMoonlightTexture new]),
        channel([FlutterMethodChannel
            methodChannelWithName:[NSString stringWithFormat:@"com.plezy/games/steam_stream/%lld", (long long)id]
                  binaryMessenger:registrar.messenger]) {
    texture = [textures registerTexture:surface];
    if (texture < 0) throw std::runtime_error("texture");
  }
  ~Session() {
    if (sink) sink->close();
  }

  void start(Launch launch) {
    std::weak_ptr<Session> weak = shared_from_this();
    sink = std::make_shared<AppleSink>(
        [weak](CVPixelBufferRef pixel, uint32_t id) {
          auto session = weak.lock();
          if (!session || session->stopping) return false;
          [session->surface setImage:pixel completion:[weak, id](bool shown) {
            if (auto live = weak.lock()) {
              live->transport.frameComplete(id, shown);
              if (shown) live->playing = true;
            }
          }];
          dispatch_async(dispatch_get_main_queue(), ^{
            if (auto view = weak.lock(); view && !view->stopping) [view->textures textureFrameAvailable:view->texture];
          });
          return true;
        },
        [weak](uint32_t id, bool shown) {
          if (auto live = weak.lock()) live->transport.frameComplete(id, shown);
        },
        [weak](bool audio) {
          if (auto live = weak.lock()) {
            (audio ? live->audioFailed : live->videoFailed) = true;
            live->transport.cancel();
          }
        });
    sink->volume(false);
    [channel setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult reply) {
      try {
        if (auto live = weak.lock()) live->method(call, reply);
        else reply(unavailable(@"CANCELLED"));
      } catch (...) { reply(unavailable(@"INVALID_ARGUMENT")); }
    }];
    std::thread([session = shared_from_this(), launch = std::move(launch)] {
      try { session->result = session->transport.run(launch, session->sink); }
      catch (...) { session->result = -1; }
      session->sink->close();
      session->finished = true;
    }).detach();
  }

  void stop() {
    if (stopping) return;
    stopping = true;
    input.enabled(transport, false);
    if (sink) sink->volume(false);
    transport.cancel();
  }

  void detach() {
    stop();
    [channel setMethodCallHandler:nil];
    if (texture >= 0) {
      [textures unregisterTexture:texture];
      [surface setImage:nullptr completion:std::function<void(bool)>()];
      texture = -1;
    }
  }

  NSString* state() const {
    if (stopping) return @"disconnected";
    if (videoFailed) return @"failed:video";
    if (audioFailed) return @"failed:audio";
    if (finished) return @(plezy::steam::streamFailureState(result, false, false));
    return playing ? @"playing" : @"connecting";
  }

  void method(FlutterMethodCall* call, FlutterResult reply) {
    const auto args = map(call.arguments);
    NSString* method = call.method;
    if ([method isEqualToString:@"disconnect"]) {
      stop();
      reply(@(finished.load()));
    } else if ([method isEqualToString:@"getSessionState"]) {
      reply(state());
    } else if ([method isEqualToString:@"getVideoSize"]) {
      const auto m = transport.metrics();
      reply(@{@"width": @(m.width), @"height": @(m.height)});
    } else if ([method isEqualToString:@"getStreamMetrics"]) {
      const auto m = transport.metrics();
      reply(@{
        @"version": @1, @"epoch": @(m.epoch), @"sampledAtUs": @(m.sampledAtUs),
        @"receivedFrames": @(m.receivedFrames), @"presentedFrames": @(m.presentedFrames),
        @"droppedFrames": @(m.droppedFrames), @"resetFrames": @(m.resetFrames), @"videoBytes": @(m.videoBytes),
        @"completionTotalUs": @(m.completionTotalUs), @"completedFrames": @(m.completedFrames),
        @"width": @(m.width), @"height": @(m.height), @"codec": @(m.codec), @"audioChannels": @(m.audioChannels),
        @"fpsNumerator": @(m.fpsNumerator), @"fpsDenominator": @(m.fpsDenominator), @"fpsReasons": @(m.fpsReasons),
        @"targetBitrate": @(m.targetBitrate)
      });
    } else if ([method isEqualToString:@"getNativePresentation"]) {
      reply(@NO);
    } else if ([method isEqualToString:@"getMicrophoneState"]) {
      reply(@0);
    } else if ([method isEqualToString:@"setMicrophoneEnabled"]) {
      reply(@(![args[@"enabled"] boolValue]));
    } else if ([method isEqualToString:@"setAudioEnabled"]) {
      sink->volume(!stopping && !finished && [args[@"enabled"] boolValue]);
      reply(nil);
    } else if ([method isEqualToString:@"setInputEnabled"]) {
      input.enabled(transport, playing && !finished && !stopping && [args[@"enabled"] boolValue]);
      reply(nil);
    } else if ([method isEqualToString:@"resetInput"]) {
      input.reset(transport);
      reply(nil);
    } else if ([method isEqualToString:@"releasePointer"]) {
      input.releasePointer(transport);
      reply(nil);
    } else if ([method isEqualToString:@"releaseTouchControls"]) {
      input.releaseAssistance(transport);
      reply(nil);
    } else if ([method isEqualToString:@"inputKey"]) {
      if (args[@"usage"])
        input.hidKey(transport, number(args[@"usage"], 4, 231), [args[@"down"] boolValue]);
      else
        input.key(transport, string(args[@"key"], 64), [args[@"down"] boolValue]);
      reply(nil);
    } else if ([method isEqualToString:@"inputMouse"]) {
      input.mouse(transport, [args[@"x"] doubleValue], [args[@"y"] doubleValue],
                  [args[@"button"] intValue], [args[@"down"] boolValue]);
      reply(nil);
    } else if ([method isEqualToString:@"inputWheel"]) {
      input.wheel(transport, number(args[@"direction"], 1, 4));
      reply(nil);
    } else if ([method isEqualToString:@"disconnectController"]) {
      input.disconnect(transport, [args[@"deviceId"] longLongValue]);
      reply(nil);
    } else if ([method isEqualToString:@"setControllerDeviceState"] || [method isEqualToString:@"setTouchControllerState"]) {
      const bool assistance = [method isEqualToString:@"setTouchControllerState"];
      const auto device = [args[@"deviceId"] longLongValue];
      const auto buttons = map(args[@"buttons"]);
      const auto axes = map(args[@"axes"]);
      for (NSString* button in buttons) input.button(transport, device, string(button, 64), [buttons[button] boolValue], assistance);
      for (NSString* axis in axes) input.axis(transport, device, string(axis, 64), [axes[axis] doubleValue], assistance);
      reply(nil);
    } else {
      reply(FlutterMethodNotImplemented);
    }
  }
};
}

@interface PlezyMoonlightReceiver : NSObject <FlutterPlugin> {
  FlutterMethodChannel* channel_;
  std::shared_ptr<Session> session_;
  id observer_;
  int64_t next_;
}
- (void)accept:(FlutterMethodCall*)call reply:(FlutterResult)reply registrar:(NSObject<FlutterPluginRegistrar>*)registrar;
- (void)suspend;
@end

@implementation PlezyMoonlightReceiver
+ (instancetype)create:(NSObject<FlutterPluginRegistrar>*)registrar {
  auto receiver = [PlezyMoonlightReceiver new];
  receiver->next_ = INT64_C(1) << 32;
  receiver->channel_ = [FlutterMethodChannel methodChannelWithName:kReceiver binaryMessenger:registrar.messenger];
  __weak PlezyMoonlightReceiver* weak = receiver;
#if TARGET_OS_OSX
  NSNotificationCenter* center = NSWorkspace.sharedWorkspace.notificationCenter;
  NSString* name = NSWorkspaceWillSleepNotification;
#else
  NSNotificationCenter* center = NSNotificationCenter.defaultCenter;
  NSString* name = UIApplicationDidEnterBackgroundNotification;
#endif
  receiver->observer_ = [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                                      usingBlock:^(NSNotification*) { [weak suspend]; }];
  __weak NSObject<FlutterPluginRegistrar>* weakRegistrar = registrar;
  [receiver->channel_ setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult reply) {
    PlezyMoonlightReceiver* live = weak;
    NSObject<FlutterPluginRegistrar>* current = weakRegistrar;
    if (live && current) [live accept:call reply:reply registrar:current];
    else reply(unavailable(@"CANCELLED"));
  }];
  return receiver;
}
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  [registrar publish:[self create:registrar]];
}
- (void)accept:(FlutterMethodCall*)call reply:(FlutterResult)reply registrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  if ([call.method isEqualToString:@"available"]) {
    reply(@YES);
  } else if ([call.method isEqualToString:@"createMoonlight"]) {
    if (session_ && session_->finished && session_->stopping) {
      session_->detach();
      session_.reset();
    }
    if (session_) { reply(unavailable(@"BUSY")); return; }
    try {
      const auto id = ++next_;
      auto launch = launchFrom(map(call.arguments));
      session_ = std::make_shared<Session>(registrar, id);
      session_->start(std::move(launch));
      reply(@{@"id": @(id), @"textureId": @(session_->texture)});
    } catch (...) {
      if (session_) session_->detach();
      session_.reset();
      reply(unavailable(@"UNAVAILABLE"));
    }
  } else {
    reply(FlutterMethodNotImplemented);
  }
}
- (void)suspend {
  if (session_) session_->stop();
}
- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  (void)registrar;
  [channel_ setMethodCallHandler:nil];
  if (session_) session_->detach();
  session_.reset();
}
- (void)dealloc {
  if (session_) session_->stop();
#if TARGET_OS_OSX
  [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:observer_];
#else
  [NSNotificationCenter.defaultCenter removeObserver:observer_];
#endif
}
@end

NSObject<FlutterPlugin>* CreatePlezyMoonlight(NSObject<FlutterPluginRegistrar>* registrar) {
  return [PlezyMoonlightReceiver create:registrar];
}
#endif  // !APPLE_STORE_RESTRICTED
