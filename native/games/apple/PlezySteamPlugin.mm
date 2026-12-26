// SPDX-License-Identifier: GPL-3.0-or-later
#if !defined(APPLE_STORE_RESTRICTED)
#import "PlezySteamPlugin.h"
#import <AVFoundation/AVFoundation.h>
#if TARGET_OS_TV
#import <AVKit/AVKit.h>
#endif
#import <Metal/Metal.h>
#import <Network/Network.h>
#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#include <arpa/inet.h>
#include <chrono>
#include <cstring>
#include <map>
#include <optional>
#include <stdexcept>
#include <thread>
#include "SteamAppleMicrophone.h"
#include "SteamAppleSink.h"
#include "steam_input.h"
#include "../moonlight/transport.h"


#if TARGET_OS_TV
API_AVAILABLE(tvos(17.0))
@interface PleazySteamMicPicker : NSObject <AVContinuityDevicePickerViewControllerDelegate>
@property(nonatomic, copy) void (^completion)(NSString*);
@property(nonatomic, copy) NSString* inputRoute;
@end

@implementation PleazySteamMicPicker
- (void)continuityDevicePicker:(AVContinuityDevicePickerViewController*)picker
             didConnectDevice:(AVContinuityDevice*)device {
  (void)picker;
  self.inputRoute = device.audioSessionInputs.firstObject.UID;
}
- (void)continuityDevicePickerDidEndPresenting:(AVContinuityDevicePickerViewController*)picker {
  picker.delegate = nil;
  auto completion = self.completion;
  self.completion = nil;
  if (completion) completion(self.inputRoute);
}
@end
#endif

using namespace plezy::steam;
namespace {
void mainQueue(std::function<void()> action) {
  dispatch_async(dispatch_get_main_queue(), ^{
    action();
  });
}
FlutterError* unavailable(NSString* code = @"UNAVAILABLE") {
  return [FlutterError errorWithCode:code message:@"Steam connection unavailable" details:nil];
}
NSDictionary* arguments(id value) {
  if (![value isKindOfClass:NSDictionary.class] || [value count] > 64) throw std::invalid_argument("Invalid arguments");
  return value;
}
std::string stringValue(id value) {
  if (![value isKindOfClass:NSString.class] || [value length] > 256) throw std::invalid_argument("Invalid string");
  const char* bytes = [value UTF8String];
  if (!bytes || std::strlen(bytes) != [value lengthOfBytesUsingEncoding:NSUTF8StringEncoding])
    throw std::invalid_argument("Invalid string");
  return bytes;
}
uint64_t identifier(id value, bool zero = false) {
  auto s = stringValue(value);
  if (s.empty() || s.size() > 20 || s.find_first_not_of("0123456789") != std::string::npos)
    throw std::invalid_argument("Invalid identifier");
  auto id = std::stoull(s);
  if (!id && !zero) throw std::invalid_argument("Invalid identifier");
  return id;
}
bool isNumber(id value) {
  return [value isKindOfClass:NSNumber.class] && CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID();
}
int64_t integer(id value) {
  if (!isNumber(value) || std::strchr("fd", [value objCType][0])) throw std::invalid_argument("Invalid integer");
  return [value longLongValue];
}
int number(NSDictionary* args, NSString* key, int fallback, int min, int max) {
  if (!args[key]) return fallback;
  auto value = integer(args[key]);
  if (value < min || value > max) throw std::invalid_argument("Invalid limit");
  return int(value);
}
bool boolean(NSDictionary* args, NSString* key, bool fallback = false) {
  id value = args[key];
  if (!value) return fallback;
  if (CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID()) throw std::invalid_argument("Invalid boolean");
  return [value boolValue];
}
Host hostFrom(NSDictionary* args) {
  Host host{
      stringValue(args[@"address"]), uint16_t(number(args, @"port", 27036, 1, 65535)), identifier(args[@"hostId"])};
  for (int i = 0; i < 6; ++i)
    host.relayPorts[i] = number(args, [NSString stringWithFormat:@"relayPort%d", i], 0, 1, 65535);
  if (!host.validRelay()) throw std::invalid_argument("Invalid relay route");
  return host;
}
bool usable(const sockaddr* address) {
  if (!address || address->sa_family != AF_INET) return false;
  uint32_t ip = ntohl(reinterpret_cast<const sockaddr_in*>(address)->sin_addr.s_addr);
  return ip != 0 && ip != 0xffffffffu && (ip & 0xf0000000u) != 0xe0000000u;
}
Host resolveHost(Host host, const std::atomic<bool>& cancelled) {
  struct Resolution {
    std::mutex mutex;
    std::condition_variable changed;
    bool done = false;
    std::string address;
  };
  auto state = std::make_shared<Resolution>();
  auto endpoint = nw_endpoint_create_host(host.address.c_str(), std::to_string(host.port).c_str());
  auto parameters =
      nw_parameters_create_secure_udp(NW_PARAMETERS_DISABLE_PROTOCOL, NW_PARAMETERS_DEFAULT_CONFIGURATION);
  auto stack = nw_parameters_copy_default_protocol_stack(parameters);
  auto ip = nw_protocol_stack_copy_internet_protocol(stack);
  nw_ip_options_set_version(ip, nw_ip_version_4);
  auto connection = nw_connection_create(endpoint, parameters);
  if (!connection) throw std::runtime_error("Resolution failed");
  nw_connection_set_queue(connection, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0));
  nw_connection_set_state_changed_handler(connection, ^(nw_connection_state_t status, nw_error_t) {
    if (status != nw_connection_state_ready && status != nw_connection_state_failed &&
        status != nw_connection_state_cancelled)
      return;
    std::string selected;
    if (status == nw_connection_state_ready) {
      auto path = nw_connection_copy_current_path(connection);
      auto remote = path ? nw_path_copy_effective_remote_endpoint(path) : nullptr;
      const auto* address = remote ? nw_endpoint_get_address(remote) : nullptr;
      if (usable(address)) {
        char text[INET_ADDRSTRLEN]{};
        if (inet_ntop(AF_INET, &reinterpret_cast<const sockaddr_in*>(address)->sin_addr, text, sizeof(text)))
          selected = text;
      }
    }
    {
      std::lock_guard<std::mutex> lock(state->mutex);
      state->address = selected;
      state->done = true;
    }
    state->changed.notify_one();
  });
  nw_connection_start(connection);
  {
    std::unique_lock<std::mutex> lock(state->mutex);
    const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(10);
    while (!state->done && !cancelled && std::chrono::steady_clock::now() < deadline)
      state->changed.wait_for(lock, std::chrono::milliseconds(50));
    host.address = state->address;
  }
  nw_connection_set_state_changed_handler(connection, nil);  // Break the temporary connection/block cycle.
  nw_connection_cancel(connection);
  if (cancelled || host.address.empty()) throw std::runtime_error("Resolution cancelled or unavailable");
  return host;
}
NSMutableDictionary* trustQuery(uint64_t host) {
  return [@{
    (__bridge NSString*)kSecClass : (__bridge id)kSecClassGenericPassword,
    (__bridge NSString*)kSecAttrService : @"org.snapetech.plezyng.Steam",
    (__bridge NSString*)kSecAttrAccount : [NSString stringWithFormat:@"%llu", (unsigned long long)host]
  } mutableCopy];
}
bool loadTrust(uint64_t host, Credentials& out) {
  auto query = trustQuery(host);
  query[(__bridge NSString*)kSecReturnData] = @YES;
  query[(__bridge NSString*)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
  CFTypeRef result = nullptr;
  OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
  bool valid = status == errSecSuccess && result && CFGetTypeID(result) == CFDataGetTypeID() &&
               CFDataGetLength((CFDataRef)result) == 48;
  if (valid) {
    const UInt8* b = CFDataGetBytePtr((CFDataRef)result);
    out.device = out.user = 0;
    for (int i = 0; i < 8; ++i) {
      out.device |= uint64_t(b[i]) << (i * 8);
      out.user |= uint64_t(b[8 + i]) << (i * 8);
    }
    std::copy_n(b + 16, 32, out.key.data());
  }
  if (result) CFRelease(result);
  return valid && out.device && out.user;
}
bool saveTrust(uint64_t host, const Credentials& c) {
  std::array<uint8_t, 48> record{};
  for (int i = 0; i < 8; ++i) {
    record[i] = uint8_t(c.device >> (i * 8));
    record[8 + i] = uint8_t(c.user >> (i * 8));
  }
  std::copy(c.key.begin(), c.key.end(), record.begin() + 16);
  auto query = trustQuery(host);
  NSData* data = [NSData dataWithBytesNoCopy:record.data() length:record.size() freeWhenDone:NO];
  NSDictionary* update = @{
    (__bridge NSString*)kSecValueData : data,
    (__bridge NSString*)kSecAttrAccessible : (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
  };
  OSStatus status = SecItemUpdate((__bridge CFDictionaryRef)query, (__bridge CFDictionaryRef)update);
  if (status == errSecItemNotFound) {
    [query addEntriesFromDictionary:update];
    status = SecItemAdd((__bridge CFDictionaryRef)query, nullptr);
  }
  volatile uint8_t* wipe = record.data();
  for (size_t i = 0; i < record.size(); ++i) wipe[i] = 0;
  return status == errSecSuccess;
}
bool forgetTrust(uint64_t host) {
  OSStatus status = SecItemDelete((__bridge CFDictionaryRef)trustQuery(host));
  return status == errSecSuccess || status == errSecItemNotFound;
}
}  // namespace

@interface PlezySteamTexture : NSObject <FlutterTexture> {
 @public
  std::mutex mutex;
  CVPixelBufferRef current;
  std::function<void(bool)> completion;
}
- (void)install:(CVPixelBufferRef)pixel completion:(std::function<void(bool)>)done;
- (void)retire;
@end
@implementation PlezySteamTexture
- (void)install:(CVPixelBufferRef)pixel completion:(std::function<void(bool)>)done {
  std::function<void(bool)> previous;
  {
    std::lock_guard<std::mutex> lock(mutex);
    if (current) CVPixelBufferRelease(current);
    current = CVPixelBufferRetain(pixel);
    previous = std::move(completion);
    completion = std::move(done);
  }
  if (previous) previous(false);
}
- (CVPixelBufferRef)copyPixelBuffer {
  CVPixelBufferRef result = nullptr;
  std::function<void(bool)> done;
  {
    std::lock_guard<std::mutex> lock(mutex);
    if (current) result = CVPixelBufferRetain(current);
    done = std::move(completion);
  }
  if (done) done(result != nullptr);
  return result;
}
- (void)retire {
  std::function<void(bool)> done;
  {
    std::lock_guard<std::mutex> lock(mutex);
    if (current) CVPixelBufferRelease(current);
    current = nullptr;
    done = std::move(completion);
  }
  if (done) done(false);
}
- (void)dealloc {
  [self retire];
}
@end

namespace {
struct Manager;
// Main-thread geometry and lifetime; serial decoder-worker presentation. HDR
// never enters Flutter's BGRA8 texture. The native plane stays under its UI.
class HdrPlane {
  CAMetalLayer* layer_ = nil;
  id<MTLCommandQueue> queue_ = nil;
  id<MTLRenderPipelineState> pipeline_ = nil, hevcPipeline_ = nil;
  CVMetalTextureCacheRef cache_ = nullptr;
#if TARGET_OS_OSX
  __weak NSView* view_;
#else
  __weak UIView* view_;
#endif
  std::atomic<bool> visible_{false}, supported_{false};
  bool selected_ = false, sized_ = false;
#if TARGET_OS_TV
  __weak AVDisplayManager* displayManager_ = nil;
  AVDisplayCriteria* savedCriteria_ = nil;
  AVDisplayCriteria* streamCriteria_ = nil;
  std::chrono::steady_clock::time_point switchDeadline_{};
  std::atomic<bool> hdrOutputReady_{false};

  void restoreDisplayCriteria() {
    auto manager = displayManager_;
    if (streamCriteria_ && [manager.preferredDisplayCriteria isEqual:streamCriteria_])
      manager.preferredDisplayCriteria = savedCriteria_;
    displayManager_ = nil;
    savedCriteria_ = nil;
    streamCriteria_ = nil;
    switchDeadline_ = {};
    hdrOutputReady_ = false;
  }
#endif

 public:
  explicit HdrPlane(id<FlutterPluginRegistrar> registrar) {
    if (@available(macOS 10.15, iOS 16.0, tvOS 16.0, *)) {
#if TARGET_OS_OSX
      view_ = registrar.view;
#else
      view_ = registrar.viewController.view;
#endif
      refreshDisplay();
      if (!supported_) return;
      auto gpu = MTLCreateSystemDefaultDevice();
      if (!gpu) return;
      layer_ = [CAMetalLayer layer];
      layer_.device = gpu;
      layer_.pixelFormat = MTLPixelFormatBGR10A2Unorm;
#if !TARGET_OS_TV
      // This opt-in belongs to macOS/iOS. tvOS retains the native 10-bit PQ
      // plane, using its HDR display mode without this unavailable layer API.
      layer_.wantsExtendedDynamicRangeContent = YES;
#endif
      layer_.framebufferOnly = YES;
      layer_.maximumDrawableCount = 2;
      layer_.allowsNextDrawableTimeout = YES;
      layer_.hidden = YES;
      auto color = CGColorSpaceCreateWithName(kCGColorSpaceITUR_2100_PQ);
      if (!color) return;
      layer_.colorspace = color;
      CGColorSpaceRelease(color);
      static NSString* shader = @"#include <metal_stdlib>\nusing namespace metal;\n"
                                 "struct V { float4 p [[position]]; float2 uv; };\n"
                                 "vertex V screen(uint i [[vertex_id]]) { float2 p=float2((i<<1)&2,i&2);"
                                 " return {float4(p.x*2-1,1-p.y*2,0,1),p}; }\n"
                                 "fragment float4 color(V v [[stage_in]],texture2d<float> s [[texture(0)]]) {"
                                 " constexpr sampler f(coord::normalized,address::clamp_to_edge,filter::linear);"
                                 " return s.sample(f,v.uv); }\n"
                                 "fragment float4 hevc(V v [[stage_in]], texture2d<float> luma [[texture(0)]],"
                                 " texture2d<float> chroma [[texture(1)]]) {"
                                 " constexpr sampler f(coord::normalized,address::clamp_to_edge,filter::linear);"
                                 " float y=(luma.sample(f,v.uv).r*(65535.0/64.0)-64.0)/876.0;"
                                 " float2 c=(chroma.sample(f,v.uv).rg*(65535.0/64.0)-512.0)/896.0;"
                                 " return float4(saturate(float3(y+1.4746*c.y,y-0.164553*c.x-0.571353*c.y,"
                                 " y+1.8814*c.x)),1); }";
      auto library = [gpu newLibraryWithSource:shader options:nil error:nil];
      auto spec = [MTLRenderPipelineDescriptor new];
      spec.vertexFunction = [library newFunctionWithName:@"screen"];
      spec.fragmentFunction = [library newFunctionWithName:@"color"];
      spec.colorAttachments[0].pixelFormat = layer_.pixelFormat;
      if (!spec.vertexFunction || !spec.fragmentFunction) return;
      pipeline_ = [gpu newRenderPipelineStateWithDescriptor:spec error:nil];
      spec.fragmentFunction = [library newFunctionWithName:@"hevc"];
      if (spec.fragmentFunction) hevcPipeline_ = [gpu newRenderPipelineStateWithDescriptor:spec error:nil];
      queue_ = [gpu newCommandQueue];
      if (CVMetalTextureCacheCreate(kCFAllocatorDefault, nullptr, gpu, nullptr, &cache_) != kCVReturnSuccess) return;
    }
  }
  ~HdrPlane() {
    // Session releases this only after the decoder worker joins, on main.
#if TARGET_OS_TV
    restoreDisplayCriteria();
#endif
    [layer_ removeFromSuperlayer];
    if (cache_) CFRelease(cache_);
  }
  bool ready() const { return layer_ && queue_ && pipeline_ && cache_ && supported_; }
  bool supportsHevc() const { return ready() && hevcPipeline_ != nil; }
  bool refreshDisplay() {
    bool supported = false;
    if (@available(macOS 10.15, iOS 16.0, tvOS 16.0, *)) {
#if TARGET_OS_OSX
      supported = view_.window.screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1.0;
#elif TARGET_OS_TV
      auto window = view_.window;
      auto manager = window.avDisplayManager;
      const bool hdr10 = (AVPlayer.availableHDRModes & AVPlayerHDRModeHDR10) != 0;
      const bool switching = manager.displayModeSwitchInProgress;
      hdrOutputReady_ = hdr10 && !switching && window.screen.currentEDRHeadroom > 1.0;
      bool mayMatch = false;
      if (@available(tvOS 17.0, *)) mayMatch = manager.displayCriteriaMatchingEnabled;
      const bool switchingExpired = switchDeadline_ != std::chrono::steady_clock::time_point{} &&
                                    std::chrono::steady_clock::now() >= switchDeadline_;
      supported = window && hdr10 && (hdrOutputReady_ || (mayMatch && !switchingExpired));
#else
      supported = view_.window.screen.potentialEDRHeadroom > 1.0;
#endif
    }
    supported_ = supported;
    return supported;
  }
#if TARGET_OS_TV
  void matchHdrMode(int width, int height, float fps) {
    if (@available(tvOS 17.0, *)) {
      auto manager = view_.window.avDisplayManager;
      if (!manager.displayCriteriaMatchingEnabled || width < 16 || width > 3840 ||
          height < 16 || height > 2160) return;
      if (displayManager_ != manager) restoreDisplayCriteria();
      switchDeadline_ = std::chrono::steady_clock::now() + std::chrono::seconds(5);
      NSDictionary* metadata = @{
        (__bridge NSString*)kCMFormatDescriptionExtension_ColorPrimaries :
            (__bridge NSString*)kCMFormatDescriptionColorPrimaries_ITU_R_2020,
        (__bridge NSString*)kCMFormatDescriptionExtension_TransferFunction :
            (__bridge NSString*)kCMFormatDescriptionTransferFunction_SMPTE_ST_2084_PQ,
        (__bridge NSString*)kCMFormatDescriptionExtension_YCbCrMatrix :
            (__bridge NSString*)kCMFormatDescriptionYCbCrMatrix_ITU_R_2020,
      };
      CMVideoFormatDescriptionRef description = nullptr;
      if (CMVideoFormatDescriptionCreate(kCFAllocatorDefault, kCMVideoCodecType_HEVC, width, height,
                                         (__bridge CFDictionaryRef)metadata, &description) != 0 ||
          !description) return;
      auto criteria = [[AVDisplayCriteria alloc] initWithRefreshRate:fps formatDescription:description];
      CFRelease(description);
      if (!criteria) return;
      if (!streamCriteria_ || ![manager.preferredDisplayCriteria isEqual:streamCriteria_])
        savedCriteria_ = manager.preferredDisplayCriteria;
      displayManager_ = manager;
      streamCriteria_ = criteria;
      manager.preferredDisplayCriteria = streamCriteria_;
      refreshDisplay();
    }
  }
#endif
  void select(bool value) {
#if TARGET_OS_TV
    if (!value) restoreDisplayCriteria();
#endif
    selected_ = value;
    visible_ = value && sized_ && ready();
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer_.hidden = !visible_;
    [CATransaction commit];
  }
  void rect(int x, int y, int w, int h) {
    refreshDisplay();
    auto view = view_;
    if (!view || !layer_) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
#if TARGET_OS_OSX
    auto parent = view.window.contentView;
    parent.wantsLayer = YES;
    const CGFloat scale = view.window.backingScaleFactor;
    if (scale <= 0) {
      [CATransaction commit];
      sized_ = false;
      select(selected_);
      return;
    }
    NSRect local = NSMakeRect(x / scale, y / scale, w / scale, h / scale);
    if (!view.isFlipped) local.origin.y = view.bounds.size.height - NSMaxY(local);
    auto frame = [view convertRect:local toView:parent];
    if (parent.layer.geometryFlipped != parent.isFlipped) frame.origin.y = parent.bounds.size.height - NSMaxY(frame);
    auto parentLayer = parent.layer;
#else
    auto parent = view.window;
    const CGFloat scale = parent.screen.scale;
    if (scale <= 0) {
      [CATransaction commit];
      sized_ = false;
      select(selected_);
      return;
    }
    auto frame = [view convertRect:CGRectMake(x / scale, y / scale, w / scale, h / scale) toView:parent];
    auto parentLayer = parent.layer;
#endif
    if (scale > 0 && parentLayer) {
      if (layer_.superlayer != parentLayer) {
        [layer_ removeFromSuperlayer];
        [parentLayer insertSublayer:layer_ atIndex:0];
      }
      layer_.frame = frame;
      layer_.contentsScale = scale;
      layer_.drawableSize = CGSizeMake(MAX(w, 1), MAX(h, 1));
      sized_ = w > 0 && h > 0;
    } else
      sized_ = false;
    [CATransaction commit];
    select(selected_);
  }
  // Returns false on a rendering failure; a hidden surface drops its frame
  // without treating navigation/offstage as a decoder failure.
  bool present(CVPixelBufferRef image, bool& shown) {
    shown = false;
    const auto format = CVPixelBufferGetPixelFormatType(image);
    const bool hevc = format == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange;
    if (!ready() || (hevc ? !supportsHevc() || CVPixelBufferGetPlaneCount(image) != 2
                          : format != kCVPixelFormatType_64RGBAHalf))
      return false;
    if (!visible_) return true;
#if TARGET_OS_TV
    if (!hdrOutputReady_) return true;
#endif
    CVMetalTextureRef texture = nullptr, uv = nullptr;
    const auto result = CVMetalTextureCacheCreateTextureFromImage(
        kCFAllocatorDefault, cache_, image, nullptr, hevc ? MTLPixelFormatR16Unorm : MTLPixelFormatRGBA16Float,
        hevc ? CVPixelBufferGetWidthOfPlane(image, 0) : CVPixelBufferGetWidth(image),
        hevc ? CVPixelBufferGetHeightOfPlane(image, 0) : CVPixelBufferGetHeight(image), 0, &texture);
    if (result != kCVReturnSuccess || !texture) return false;
    if (hevc && (CVMetalTextureCacheCreateTextureFromImage(
                     kCFAllocatorDefault, cache_, image, nullptr, MTLPixelFormatRG16Unorm,
                     CVPixelBufferGetWidthOfPlane(image, 1), CVPixelBufferGetHeightOfPlane(image, 1), 1,
                     &uv) != kCVReturnSuccess || !uv)) {
      CFRelease(texture);
      return false;
    }
    auto drawable = [layer_ nextDrawable];
    auto command = [queue_ commandBuffer];
    bool ok = false;
    if (drawable && command) {
      auto pass = [MTLRenderPassDescriptor renderPassDescriptor];
      pass.colorAttachments[0].texture = drawable.texture;
      pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
      pass.colorAttachments[0].storeAction = MTLStoreActionStore;
      auto encoder = [command renderCommandEncoderWithDescriptor:pass];
      if (encoder) {
        [encoder setRenderPipelineState:hevc ? hevcPipeline_ : pipeline_];
        [encoder setFragmentTexture:CVMetalTextureGetTexture(texture) atIndex:0];
        if (uv) [encoder setFragmentTexture:CVMetalTextureGetTexture(uv) atIndex:1];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [encoder endEncoding];
        [command presentDrawable:drawable];
        [command commit];
        [command waitUntilCompleted];
        ok = command.status == MTLCommandBufferStatusCompleted;
        shown = ok && visible_;
      }
    } else if (!drawable)
      ok = true;  // Minimized or compositor temporarily busy.
    if (uv) CFRelease(uv);
    CFRelease(texture);
    CVMetalTextureCacheFlush(cache_, 0);
    return ok;
  }
};
struct Session : std::enable_shared_from_this<Session> {
  std::weak_ptr<Manager> owner;
  Host host;
  uint64_t game;
  StreamOptions options;
  std::optional<plezy::moonlight::Launch> moonlight;
  bool hevc, pyrowave, audible = false;
  InputState input;
  int64_t sessionId, textureId;
  __weak id<FlutterTextureRegistry> registry;
#if TARGET_OS_TV
  __weak UIViewController* streamController = nil;
  id microphonePicker = nil;
  NSString* authorizedMicrophoneRoute = nil;
  std::weak_ptr<Runtime> authorizedMicrophoneRuntime;
#endif
  PlezySteamTexture* texture;
  FlutterMethodChannel* channel;
  std::thread worker;
  std::mutex mutex;
  std::shared_ptr<Runtime> runtime;
  std::shared_ptr<AppleSink> sink;
  std::unique_ptr<HdrPlane> plane;
  bool nativeActive = false;
  std::atomic<bool> nativeRequested{false}, hdrPresented{false}, displayLost{false};
#if TARGET_OS_TV
  std::atomic<uint64_t> displayHintSize{0};
#endif
  dispatch_source_t displayWatch = nil;
  std::atomic<bool> closing{false}, active{false}, notifyPending{false};
  std::atomic<uint64_t> renderedEpoch{0}, renderedSize{0};
  NSString* state = @"connecting";
  NSMutableArray* stopReplies = [NSMutableArray new];
  Session(
      int64_t value, Host h, uint64_t game, StreamOptions o, bool hevc, bool pyrowave,
      id<FlutterPluginRegistrar> registrar)
      : host(std::move(h)),
        game(game),
        options(o),
        hevc(hevc),
        pyrowave(pyrowave),
        input(o.controllerCount),
        sessionId(value),
        registry([registrar textures]),
        texture([PlezySteamTexture new]) {
    textureId = [registry registerTexture:texture];
    // iOS assigns texture zero to the first registration. macOS instead uses
    // an object address for the ID and returns zero on registration failure.
    if (!registry || textureId < 0
#if TARGET_OS_OSX
        || textureId == 0
#endif
    )
      throw std::runtime_error("Texture registration failed");
    channel = [FlutterMethodChannel
        methodChannelWithName:[NSString stringWithFormat:@"com.plezy/games/steam_stream/%lld", (long long)sessionId]
              binaryMessenger:[registrar messenger]];
    if (options.hdr10 && !options.controllerOnly && (pyrowave || hevc)) {
      plane = std::make_unique<HdrPlane>(registrar);
      if (!plane->ready()) plane.reset();
    }
#if TARGET_OS_TV
    streamController = registrar.viewController;
    options.microphone = false;
    if (@available(tvOS 17.0, *)) {
      options.microphone = AVContinuityDevicePickerViewController.supported ||
                           AVAudioSession.sharedInstance.inputAvailable;
    }
#endif
    options.hdr10 = plane != nullptr;
    options.hevcHdr10 = plane && hevc && plane->supportsHevc();
  }
  ~Session() {
    if (worker.joinable()) worker.join();
  }
  void setState(NSString* next) {
    if (closing || [state isEqualToString:next]) return;
    state = next;
    [channel invokeMethod:@"sessionState" arguments:next];
  }
  void notifyState(NSString* state) {
    auto weak = weak_from_this();
    mainQueue([weak, state] {
      if (auto s = weak.lock()) s->setState(state);
    });
  }
  void setNative(bool selected) {
    nativeActive = selected && plane && !closing;
    if (plane) plane->select(nativeActive);
    [channel invokeMethod:@"nativePresentation" arguments:@(nativeActive)];
  }
  bool present(CVPixelBufferRef buffer, uint32_t frame, std::weak_ptr<Runtime> source) {
    if (closing) return false;
    const size_t width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer);
    auto weak = weak_from_this();
    auto complete = [weak, source, frame, width, height](bool shown) {
      if (auto r = source.lock()) {
        r->frameComplete(frame, shown);
        if (shown)
          if (auto s = weak.lock()) {
            const uint64_t size = (uint64_t(width) << 32) | height;
            if (s->renderedEpoch != r->metrics().epoch || s->renderedSize != size)
              mainQueue([weak, r, width, height, size] {
                if (auto s = weak.lock()) {
                  std::lock_guard<std::mutex> lock(s->mutex);
                  if (s->closing || !s->active || s->runtime != r) return;
                  s->renderedEpoch = r->metrics().epoch;
                  if (s->renderedSize.exchange(size) != size)
                    [s->channel invokeMethod:@"videoSize" arguments:@{@"width" : @(width), @"height" : @(height)}];
                  s->setState(@"playing");
                }
              });
          }
      }
    };
    const auto format = CVPixelBufferGetPixelFormatType(buffer);
    const bool hdr = format == kCVPixelFormatType_64RGBAHalf || format == kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange;
    bool displayChanged = nativeRequested.exchange(hdr) != hdr;
#if TARGET_OS_TV
    const uint64_t hintSize = hdr ? (uint64_t(width) << 32) | height : 0;
    displayChanged = displayHintSize.exchange(hintSize) != hintSize || displayChanged;
    if (displayChanged)
      mainQueue([weak, source, hdr, width, height] {
#else
    if (displayChanged)
      mainQueue([weak, source, hdr] {
#endif
        if (auto s = weak.lock()) {
          std::lock_guard<std::mutex> lock(s->mutex);
          if (s->closing || s->runtime != source.lock() || !s->active) return;
#if TARGET_OS_TV
          if (hdr && s->plane) {
            const auto metrics = s->runtime->metrics();
            const float rate = metrics.fpsDenominator
                ? float(metrics.fpsNumerator) / float(metrics.fpsDenominator)
                : s->options.fps;
            s->plane->matchHdrMode(int(width), int(height), rate >= 15 && rate <= 120 ? rate : 0);
          }
#endif
          s->setNative(hdr);
        }
      });
    if (hdr) {
      bool shown = false;
      if (!plane || !plane->present(buffer, shown)) {
        displayLost = true;
        if (auto r = source.lock()) r->cancel();
        return false;
      }
      hdrPresented = shown;
      complete(shown);
      return true;
    }
    hdrPresented = false;
    [texture install:buffer completion:std::move(complete)];
    if (!notifyPending.exchange(true))
      mainQueue([weak] {
        if (auto s = weak.lock()) {
          s->notifyPending = false;
          if (!s->closing) [s->registry textureFrameAvailable:s->textureId];
        }
      });
    return true;
  }
  void start() {
    auto self = shared_from_this();
    auto weak = weak_from_this();
    if (plane || options.controllerOnly) {
      displayWatch = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
      dispatch_source_set_timer(displayWatch, DISPATCH_TIME_NOW, 250 * NSEC_PER_MSEC, 25 * NSEC_PER_MSEC);
      dispatch_source_set_event_handler(displayWatch, ^{
        if (auto s = weak.lock()) {
          if (s->options.controllerOnly) {
            std::shared_ptr<Runtime> current;
            {
              std::lock_guard<std::mutex> lock(s->mutex);
              if (s->active) current = s->runtime;
            }
            if (current && current->isConnected()) {
              std::lock_guard<std::mutex> lock(s->mutex);
              if (s->active && s->runtime == current) s->setState(@"playing");
            }
          }
          if (s->plane && !s->plane->refreshDisplay() && s->nativeRequested) {
            s->displayLost = true;
            s->setNative(false);
            std::lock_guard<std::mutex> lock(s->mutex);
            if (s->runtime) s->runtime->cancel();
          }
        }
      });
      dispatch_resume(displayWatch);
    }
    [channel setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult reply) {
      try {
        if (auto s = weak.lock())
          s->method(call, reply);
        else
          reply(unavailable());
      } catch (...) {
        reply(unavailable(@"INVALID_ARGUMENT"));
      }
    }];
    worker = std::thread([self] {
      @autoreleasepool {
        try {
          Credentials credentials;
          Host resolved;
          if (!self->moonlight) {
            if (!loadTrust(self->host.id, credentials)) throw std::runtime_error("Pairing required");
            resolved = resolveHost(self->host, self->closing);
          }
          StreamCodecRetryState codecs{
              !self->options.controllerOnly && self->hevc,
              !self->options.controllerOnly && self->options.hevcHdr10,
              self->options.av1 && !self->options.controllerOnly};
          bool pyrowave = !self->options.controllerOnly && self->pyrowave && AppleSink::supportsPyrowave();
          bool allowHdr = self->options.hdr10;
          int channels = self->options.audioChannels;
          for (int attempt = 0; attempt < 7 && !self->closing; ++attempt) {
            self->displayLost = false;
            auto r = self->moonlight ? std::make_shared<Runtime>(std::make_shared<plezy::moonlight::Transport>())
                                     : std::make_shared<Runtime>();
            r->motionControllers(self->options.motionController);
            struct Failure {
              std::atomic<bool> video{false}, audio{false};
            };
            auto failure = std::make_shared<Failure>();
            std::weak_ptr<Runtime> source = r;
            std::weak_ptr<Session> weak = self;
            auto sink = std::make_shared<AppleSink>(
                [weak, source](CVPixelBufferRef pixel, uint32_t frame) {
                  if (auto s = weak.lock()) return s->present(pixel, frame, source);
                  return false;
                },
                [source](uint32_t frame, bool shown) {
                  if (auto r = source.lock()) r->frameComplete(frame, shown);
                },
                [source, failure](bool audio) {
                  (audio ? failure->audio : failure->video) = true;
                  if (auto r = source.lock()) r->cancel();
                },
                allowHdr && pyrowave, codecs.hevcHdr10 && codecs.hevc);
            {
              std::lock_guard<std::mutex> lock(self->mutex);
              self->runtime = r;
              self->sink = sink;
              self->active = true;
              sink->volume(self->audible);
              if (self->closing) r->cancel();
            }
            auto options = self->options;
            options.audioChannels = channels;
            options.hdr10 = allowHdr && pyrowave;
            options.hevcHdr10 = codecs.hevcHdr10 && codecs.hevc;
            options.av1 = codecs.av1;
            int result;
            if (self->moonlight) {
              auto launch = *self->moonlight;
              launch.options = options;
              launch.hevc = codecs.hevc;
              result = r->runMoonlight(launch, sink);
            } else {
              result = r->run(resolved, credentials, self->game, codecs.hevc, pyrowave, sink, options);
            }
            {
              std::lock_guard<std::mutex> lock(self->mutex);
              self->active = false;
              self->input.enabled(*r, false);
            }
            sink->close();
            self->nativeRequested = false;
#if TARGET_OS_TV
            self->displayHintSize = 0;
#endif
            self->hdrPresented = false;
            mainQueue([weak] {
              if (auto s = weak.lock()) s->setNative(false);
            });
            {
              std::lock_guard<std::mutex> lock(self->mutex);
              self->sink.reset();
            }
            if (self->closing) break;
            bool stereo = (failure->audio || result == kStreamAudioSetupFailed) && channels > 2;
            const auto codec = r->metrics().codec;
            const bool failedVideo = self->displayLost || failure->video || result == -4;
            const bool dropHevcHdr = codec == 5 && options.hevcHdr10 && failedVideo;
            const bool h264 = codecs.hevc && codec == 5 && failedVideo && !dropHevcHdr;
            const bool conventional = pyrowave && codec == 9 && failedVideo;
            const bool dropAv1 = codecs.av1 && codec == 8 && failedVideo;
            if (stereo || h264 || conventional || dropHevcHdr || dropAv1) {
              if (stereo) channels = 2;
              if (dropHevcHdr) codecs.hevcHdrFailure();
              if (dropAv1) codecs.av1Failure();
              if (h264) codecs.hevcFailure();
              if (conventional && options.hdr10) allowHdr = false;
              else if (conventional) pyrowave = false;
              self->notifyState(@"reconnecting");
              continue;
            }
            self->notifyState([NSString stringWithUTF8String:streamFailureState(result, failure->audio, failure->video)]);
            break;
          }
        } catch (...) {
          if (!self->closing) self->notifyState(@"failed");
        }
      }
    });
  }
  void close(FlutterResult reply = nil);
  void method(FlutterMethodCall*, FlutterResult);
};
struct Manager : std::enable_shared_from_this<Manager> {
  __weak id<FlutterPluginRegistrar> registrar;
  FlutterMethodChannel *games, *receiver;
  std::map<int64_t, std::shared_ptr<Session>> sessions;
  int64_t next = 1;
  std::atomic<bool> cancelled{false}, closed{false};
  bool busy = false;
  std::mutex mutex;
  std::shared_ptr<Runtime> operation;
  Manager(id<FlutterPluginRegistrar> r) : registrar(r) {}
  void suspend() {
    cancelled = true;
    {
      std::lock_guard<std::mutex> lock(mutex);
      if (operation) operation->cancel();
    }
    for (auto& [_, s] : sessions) {
      std::lock_guard<std::mutex> lock(s->mutex);
      if (s->runtime) {
        s->input.enabled(*s->runtime, false);
        s->runtime->cancel();
      }
      if (s->sink) s->sink->volume(false);
    }
  }
  void shutdown() {
    if (closed.exchange(true)) return;
    suspend();
    auto copy = sessions;
    for (auto& [_, s] : copy) s->close();
    [games setMethodCallHandler:nil];
    [receiver setMethodCallHandler:nil];
  }
  void method(FlutterMethodCall*, FlutterResult, bool);
};
void Session::close(FlutterResult reply) {
  if (reply) [stopReplies addObject:[reply copy]];
  if (closing.exchange(true)) return;
  setNative(false);
  if (displayWatch) {
    dispatch_source_cancel(displayWatch);
    displayWatch = nil;
  }
  active = false;
  {
    std::lock_guard<std::mutex> lock(mutex);
    if (runtime) {
      input.enabled(*runtime, false);
      runtime->cancel();
    }
  }
  auto self = shared_from_this();
  std::thread([self] {
    if (self->worker.joinable()) self->worker.join();
    mainQueue([self] {
      self->plane.reset();
      [self->texture retire];
      [self->registry unregisterTexture:self->textureId];
      [self->channel setMethodCallHandler:nil];
      if (auto manager = self->owner.lock()) manager->sessions.erase(self->sessionId);
      for (FlutterResult reply in self->stopReplies) reply(nil);
      [self->stopReplies removeAllObjects];
    });
  }).detach();
}
void Session::method(FlutterMethodCall* call, FlutterResult reply) {
  NSString* method = call.method;
  if ([method isEqualToString:@"disconnect"]) {
    close(reply);
    return;
  }
  if ([method isEqualToString:@"getSessionState"]) {
    reply(state);
    return;
  }
  if ([method isEqualToString:@"getNativePresentation"]) {
    reply(@(nativeActive));
    return;
  }
  if ([method isEqualToString:@"setNativeRect"] && plane && !closing) {
    auto args = arguments(call.arguments);
    plane->rect(
        number(args, @"x", 0, -32768, 32768), number(args, @"y", 0, -32768, 32768), number(args, @"width", 0, 0, 16384),
        number(args, @"height", 0, 0, 16384));
    reply(nil);
    return;
  }
  if (closing) {
    reply(unavailable());
    return;
  }
  std::lock_guard<std::mutex> lock(mutex);
  if ([method isEqualToString:@"requestMicrophonePermission"]) {
#if TARGET_OS_TV
    if (@available(tvOS 17.0, *)) {
      if (options.microphone && runtime && runtime->microphoneState() > 0 && !microphonePicker) {
        authorizedMicrophoneRoute = nil;
        authorizedMicrophoneRuntime.reset();
        const auto weak = weak_from_this();
        const auto source = std::weak_ptr(runtime);
        void (^request)(NSString*) = ^(NSString* route) {
          const auto self = weak.lock();
          if (!route || !self || self->closing || !self->active) {
            reply(@NO);
            return;
          }
          [AVAudioApplication requestRecordPermissionWithCompletionHandler:^(BOOL granted) {
            mainQueue([weak, source, reply, granted, route] {
              bool valid = false;
              if (auto current = weak.lock()) {
                std::lock_guard<std::mutex> lock(current->mutex);
                valid = granted && !current->closing && current->active && current->runtime == source.lock();
                if (valid) {
                  current->authorizedMicrophoneRoute = route;
                  current->authorizedMicrophoneRuntime = source;
                }
              }
              reply(@(valid));
            });
          }];
        };
        if (AVAudioSession.sharedInstance.inputAvailable) {
          request(AVAudioSession.sharedInstance.currentRoute.inputs.firstObject.UID ?: @"");
          return;
        }
        UIViewController* controller = streamController;
        if (controller.view.window && !controller.presentedViewController && AVContinuityDevicePickerViewController.supported) {
          auto* delegate = [PleazySteamMicPicker new];
          delegate.completion = ^(NSString* route) {
            if (const auto self = weak.lock()) self->microphonePicker = nil;
            request(route);
          };
          auto* picker = [AVContinuityDevicePickerViewController new];
          picker.delegate = delegate;
          microphonePicker = delegate;
          [controller presentViewController:picker animated:YES completion:nil];
          return;
        }
      }
    }
    reply(@NO);
#else
    const auto status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeAudio];
    if (status == AVAuthorizationStatusNotDetermined) {
      [AVCaptureDevice requestAccessForMediaType:AVMediaTypeAudio
                               completionHandler:^(BOOL granted) {
                                 mainQueue([reply, granted] { reply(@(granted)); });
                               }];
    } else {
      reply(@(status == AVAuthorizationStatusAuthorized));
    }
#endif
    return;
  }
  if ([method isEqualToString:@"getMicrophoneState"]) {
    reply(@(runtime ? runtime->microphoneState() : 0));
    return;
  }
  if ([method isEqualToString:@"setMicrophoneEnabled"]) {
    const bool enable = boolean(arguments(call.arguments), @"enabled");
    NSString* route = nil;
#if TARGET_OS_TV
    if (authorizedMicrophoneRuntime.lock() == runtime) route = authorizedMicrophoneRoute;
    // A grant lasts for one attempt on the current stream. ResetInput mutes
    // the transport separately while the consent dialog suspends input.
    authorizedMicrophoneRoute = nil;
    authorizedMicrophoneRuntime.reset();
#endif
    if (!enable && runtime) runtime->muteMicrophone();
    reply(
        @(!enable || (runtime && active && runtime->metrics().epoch == renderedEpoch && input.isEnabled() &&
                      startMicrophoneCapture(runtime, route))));
    return;
  }
  if ([method isEqualToString:@"inputText"]) {
    auto args = arguments(call.arguments);
    id encoded = args[@"text"];
    if (![encoded isKindOfClass:FlutterStandardTypedData.class]) throw std::invalid_argument("Invalid text");
    NSData* bytes = [(FlutterStandardTypedData*)encoded data];
    if (!bytes.length || bytes.length > 512) throw std::invalid_argument("Invalid text");
    reply(
        @(runtime && active && runtime->metrics().epoch == renderedEpoch &&
          input.text(*runtime, std::string(static_cast<const char*>(bytes.bytes), bytes.length))));
    return;
  }
  if ([method isEqualToString:@"setControllerMapping"]) {
    auto args = arguments(call.arguments);
    id encoded = args[@"mapping"];
    if (![encoded isKindOfClass:NSArray.class] || [(NSArray*)encoded count] != 19)
      throw std::invalid_argument("Invalid controller mapping");
    std::vector<int64_t> mapping;
    for (id value in (NSArray*)encoded) {
      if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID() ||
          CFNumberIsFloatType((__bridge CFNumberRef)value))
        throw std::invalid_argument("Invalid controller mapping");
      mapping.push_back([(NSNumber*)value longLongValue]);
    }
    if (runtime) input.reset(*runtime);
    reply(@(runtime && runtime->controllerMapping(number(args, @"seat", 0, 0, 3), mapping)));
    return;
  }
  if ([method isEqualToString:@"resetInput"]) {
    if (runtime) input.reset(*runtime);
  } else if ([method isEqualToString:@"releaseTouchControls"]) {
    if (runtime) input.releaseAssistance(*runtime);
  } else if ([method isEqualToString:@"getStreamMetrics"]) {
    if (!runtime) {
      reply(nil);
      return;
    }
    const auto m = runtime->metrics();
    reply(@{
      @"version" : @1,
      @"epoch" : @(m.epoch),
      @"sampledAtUs" : @(m.sampledAtUs),
      @"receivedFrames" : @(m.receivedFrames),
      @"presentedFrames" : @(m.presentedFrames),
      @"droppedFrames" : @(m.droppedFrames),
      @"resetFrames" : @(m.resetFrames),
      @"videoBytes" : @(m.videoBytes),
      @"completionTotalUs" : @(m.completionTotalUs),
      @"completedFrames" : @(m.completedFrames),
      @"width" : @(m.width),
      @"height" : @(m.height),
      @"codec" : @(m.codec),
      @"audioChannels" : @(m.audioChannels),
      @"fpsNumerator" : @(m.fpsNumerator),
      @"fpsDenominator" : @(m.fpsDenominator),
      @"fpsReasons" : @(m.fpsReasons),
      @"targetBitrate" : @(m.targetBitrate),
      @"reliableRetries" : @(m.reliability.reliableRetries),
      @"reliableGiveUps" : @(m.reliability.reliableGiveUps),
      @"reliableOutstanding" : @(m.reliability.reliableOutstanding),
      @"maxAckLatencyMs" : @(m.reliability.reliableMaxAckLatencyMs),
      @"hidPending" : @(m.reliability.hidPending),
      @"hidInFlight" : @(m.reliability.hidInFlight),
      @"decoderKind" : @(sink ? sink->decoderKind() : 0),
      @"hdr10" : @(hdrPresented.load()),
      @"chromaFormat" : @(sink ? sink->chromaFormat() : 0)
    });
    return;
  } else {
    auto args = arguments(call.arguments);
    if ([method isEqualToString:@"readControllerFeedback"]) {
      NSMutableArray* rows = [NSMutableArray array];
      if (runtime && active && runtime->metrics().epoch == renderedEpoch)
        for (const auto& row : input.feedback(*runtime)) {
          NSMutableArray* values = [NSMutableArray array];
          for (auto value : row) [values addObject:@(value)];
          [rows addObject:values];
        }
      reply(rows);
      return;
    } else if ([method isEqualToString:@"setControllerMotion"]) {
      std::array<double, 6> values{};
      NSArray* keys = @[ @"gx", @"gy", @"gz", @"ax", @"ay", @"az" ];
      for (size_t i = 0; i < 6; ++i) {
        if (!isNumber(args[keys[i]])) throw std::invalid_argument("Invalid motion");
        values[i] = [args[keys[i]] doubleValue];
      }
      reply(
          @(runtime && active && runtime->metrics().epoch == renderedEpoch &&
            input.motion(*runtime, integer(args[@"deviceId"]), values)));
      return;
    } else if ([method isEqualToString:@"setAudioEnabled"]) {
      audible = boolean(args, @"enabled");
#if !TARGET_OS_OSX
      if (audible) [[AVAudioSession sharedInstance] setActive:YES error:nil];
#endif
      if (sink) sink->volume(audible);
    } else if ([method isEqualToString:@"setInputEnabled"]) {
      if (runtime) input.enabled(*runtime, boolean(args, @"enabled") && [state isEqualToString:@"playing"]);
    } else if ([method isEqualToString:@"inputKey"]) {
      if (runtime && active && runtime->metrics().epoch == renderedEpoch) {
        if (args[@"usage"])
          input.hidKey(*runtime, number(args, @"usage", 0, 4, 231), boolean(args, @"down"));
        else
          input.key(*runtime, stringValue(args[@"key"]), boolean(args, @"down"));
      }
    } else if ([@[ @"inputMouse", @"inputWheel", @"releasePointer" ] containsObject:method]) {
      if (runtime && active && runtime->metrics().epoch == renderedEpoch) {
        if ([method isEqualToString:@"releasePointer"])
          input.releasePointer(*runtime);
        else if ([method isEqualToString:@"inputWheel"])
          input.wheel(*runtime, number(args, @"direction", 0, 1, 4));
        else {
          if (!isNumber(args[@"x"]) || !isNumber(args[@"y"])) throw std::invalid_argument("Invalid coordinate");
          input.mouse(
              *runtime, [args[@"x"] doubleValue], [args[@"y"] doubleValue], number(args, @"button", 0, 0, 16),
              boolean(args, @"down"));
        }
      }
    } else if ([@[ @"disconnectController", @"setControllerDeviceState", @"setTouchControllerState" ]
                   containsObject:method]) {
      const bool assistance = [method isEqualToString:@"setTouchControllerState"];
      int64_t device = assistance ? 0 : integer(args[@"deviceId"]);
      if (runtime && active && runtime->metrics().epoch == renderedEpoch) {
        if ([method isEqualToString:@"disconnectController"])
          input.disconnect(*runtime, device);
        else {
          for (NSString* group in @[ @"buttons", @"axes" ]) {
            if (!args[group]) continue;
            auto values = arguments(args[group]);
            if (values.count > 32) throw std::invalid_argument("Too many controls");
            for (NSString* key in values) {
              auto name = stringValue(key);
              if ([group isEqualToString:@"buttons"])
                input.button(*runtime, device, name, boolean(values, key), assistance);
              else if (isNumber(values[key]))
                input.axis(*runtime, device, name, [values[key] doubleValue], assistance);
            }
          }
        }
      }
    } else {
      reply(FlutterMethodNotImplemented);
      return;
    }
  }
  reply(nil);
}
void Manager::method(FlutterMethodCall* call, FlutterResult reply, bool create) {
  if (closed) {
    reply(unavailable());
    return;
  }
  NSString* name = call.method;
  if (create && [name isEqualToString:@"availableMoonlight"]) {
    reply(@YES);
    return;
  }
  if (create && [name isEqualToString:@"moonlightCapabilities"]) {
    HdrPlane probe(registrar);
    reply(@{@"available": @YES, @"hevc": @(AppleSink::supportsHevc()), @"av1": @(AppleSink::supportsAv1()),
            @"hdr10": @(AppleSink::supportsHevc() && probe.supportsHevc()),
            @"maxWidth": @3840, @"maxHeight": @2160, @"maxFps": @120, @"audioChannels": @[@2, @4, @6, @8]});
    return;
  }
  if (!create && [name isEqualToString:@"cancel"]) {
    cancelled = true;
    std::lock_guard<std::mutex> lock(mutex);
    if (operation) operation->cancel();
    reply(nil);
    return;
  }
  auto args = arguments(call.arguments);
  if (!create && [name isEqualToString:@"capabilities"]) {
    bool available = stringValue(args[@"protocol"]) == "steam";
    reply(@{
      @"available" : @(available),
      @"inlinePairing" : @(available),
      @"library" : @NO,
      @"canForgetTrust" : @(available),
      @"embeddedSurface" : @(available),
      @"internetTunnel" : @(available)
    });
    return;
  }
  if (create && ([name isEqualToString:@"create"] || [name isEqualToString:@"createMoonlight"])) {
    const bool nativeMoonlight = [name isEqualToString:@"createMoonlight"];
    if (sessions.size() >= 8) {
      reply(unavailable());
      return;
    }
    auto host = nativeMoonlight ? Host{} : hostFrom(args);
    auto game = identifier(args[@"appId"], true);
    StreamOptions options;
    options.width = number(args, @"streamWidth", 1920, 640, 3840);
    options.height = number(args, @"streamHeight", 1080, 360, 2160);
    options.fps = number(args, @"streamFps", 60, 15, 120);
    options.bitrateKbps = number(args, @"streamBitrateKbps", 30000, 1000, 100000);
    options.controllerCount = number(args, @"controllerCount", 1, 1, 4);
    options.motionController = boolean(args, @"motionController");
    options.controllerOnly = !nativeMoonlight && boolean(args, @"controllerOnly");
    options.audioChannels = number(args, @"audioChannels", 2, 2, nativeMoonlight ? 8 : 6);
    options.hdr10 = boolean(args, @"allowHdr");
    options.av1 = boolean(args, nativeMoonlight ? @"allowAv1" : @"allowHevc", true) && AppleSink::supportsAv1();
    options.microphone = !nativeMoonlight;
    if (!options.valid()) throw std::invalid_argument("Invalid stream options");
    const bool hevc = boolean(args, @"allowHevc", true) && AppleSink::supportsHevc();
    const bool pyrowave = !nativeMoonlight && boolean(args, @"pyrowave");
    std::optional<plezy::moonlight::Launch> moonlight;
    if (nativeMoonlight) {
      auto data = arguments(args[@"launch"]);
      plezy::moonlight::Launch launch;
      launch.address = stringValue(args[@"address"]);
      launch.version = stringValue(data[@"appVersion"]);
      launch.gfeVersion = stringValue(data[@"gfeVersion"]);
      id rtsp = data[@"rtsp"];
      if (![rtsp isKindOfClass:NSString.class] || [rtsp length] > 1024)
        throw std::invalid_argument("Invalid GameStream session URL");
      const char* sessionUrl = [rtsp UTF8String];
      if (!sessionUrl || std::strlen(sessionUrl) != [rtsp lengthOfBytesUsingEncoding:NSUTF8StringEncoding])
        throw std::invalid_argument("Invalid GameStream session URL");
      launch.rtsp = sessionUrl;
      launch.serverCodecs = number(data, @"serverCodecs", 1, 1, INT32_MAX);
      const auto copy = [&](NSString* key, uint8_t* target, size_t length) {
        id value = data[key];
        if (![value isKindOfClass:FlutterStandardTypedData.class])
          throw std::invalid_argument("Invalid GameStream key");
        NSData* bytes = [value data];
        if (bytes.length != length) throw std::invalid_argument("Invalid GameStream key");
        std::memcpy(target, bytes.bytes, length);
      };
      copy(@"key", launch.key.data(), launch.key.size());
      copy(@"iv", launch.iv.data(), 4);
      launch.options = options;
      launch.hevc = hevc;
      moonlight = std::move(launch);
    }
    // Parse every untrusted launch field before Session registers a texture or
    // creates a native plane. Invalid input must not leave either registered.
    auto session = std::make_shared<Session>(next++, host, game, options, hevc, pyrowave, registrar);
    session->moonlight = std::move(moonlight);
    if (nativeMoonlight) session->options.microphone = false;
    session->owner = shared_from_this();
    sessions.emplace(session->sessionId, session);
    session->start();
    reply(@{
      @"id" : @(session->sessionId),
      @"textureId" : @(session->textureId),
      @"nativePlane" : @(session->plane != nullptr)
    });
    return;
  }
  if (create || stringValue(args[@"protocol"]) != "steam" ||
      (![@[ @"pair", @"games", @"forget" ] containsObject:name])) {
    reply(FlutterMethodNotImplemented);
    return;
  }
  if (busy) {
    reply(unavailable(@"BUSY"));
    return;
  }
  Host host = hostFrom(args);
  auto pin = [name isEqualToString:@"pair"] ? stringValue(args[@"pin"]) : "";
  if ([name isEqualToString:@"pair"] && (pin.size() != 4 || pin.find_first_not_of("0123456789") != std::string::npos))
    throw std::invalid_argument("Invalid PIN");
  if ([name isEqualToString:@"forget"]) {
    auto copy = sessions;
    for (auto& [_, s] : copy)
      if (s->host.id == host.id) s->close();
  }
  busy = true;
  cancelled = false;
  auto r = std::make_shared<Runtime>();
  {
    std::lock_guard<std::mutex> lock(mutex);
    operation = r;
  }
  auto self = shared_from_this();
  std::thread([self, r, host, pin, name, reply] {
    @autoreleasepool {
      bool success = false;
      try {
        Credentials c;
        if ([name isEqualToString:@"games"])
          success = loadTrust(host.id, c);
        else if ([name isEqualToString:@"forget"])
          success = forgetTrust(host.id);
        else {
          if (SecRandomCopyBytes(kSecRandomDefault, sizeof(c.device), &c.device) != errSecSuccess ||
              SecRandomCopyBytes(kSecRandomDefault, c.key.size(), c.key.data()) != errSecSuccess)
            throw std::runtime_error("Entropy unavailable");
          success = r->pair(resolveHost(host, self->cancelled), c, pin) == 0;
          success = success && !self->cancelled && !self->closed && saveTrust(host.id, c);
          if (self->cancelled || self->closed) {
            success = false;
            Credentials stored;
            if (loadTrust(host.id, stored) && stored.device == c.device) forgetTrust(host.id);
          }
        }
      } catch (...) {
      }
      mainQueue([self, r, success, name, reply] {
        self->busy = false;
        {
          std::lock_guard<std::mutex> lock(self->mutex);
          if (self->operation == r) self->operation.reset();
        }
        if (self->cancelled || self->closed)
          reply(unavailable(@"CANCELLED"));
        else if (!success)
          reply(unavailable([name isEqualToString:@"games"] ? @"PAIRING_REQUIRED" : @"UNAVAILABLE"));
        else
          reply([name isEqualToString:@"games"] ? (id) @[] : (id) @YES);
      });
    }
  }).detach();
}
}  // namespace

@protocol PlezyEngineDetachable <FlutterPlugin>
- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar;
@end

@implementation PlezySteamPlugin {
  std::shared_ptr<Manager> manager_;
  id backgroundObserver_;
}
+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  auto plugin = [PlezySteamPlugin new];
  auto manager = std::make_shared<Manager>(registrar);
  plugin->manager_ = manager;
  std::weak_ptr<Manager> weak = manager;
  manager->games = [FlutterMethodChannel methodChannelWithName:@"com.plezy/games"
                                               binaryMessenger:[registrar messenger]];
  manager->receiver = [FlutterMethodChannel methodChannelWithName:@"com.plezy/games/steam_receiver"
                                                  binaryMessenger:[registrar messenger]];
  for (bool create : {false, true}) {
    FlutterMethodChannel* channel = create ? manager->receiver : manager->games;
    [channel setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult reply) {
      try {
        if (auto m = weak.lock())
          m->method(call, reply, create);
        else
          reply(unavailable());
      } catch (...) {
        reply(unavailable(@"INVALID_ARGUMENT"));
      }
    }];
  }
#if TARGET_OS_OSX
  plugin->backgroundObserver_ =
      [[[NSWorkspace sharedWorkspace] notificationCenter] addObserverForName:NSWorkspaceWillSleepNotification
                                                                      object:nil
                                                                       queue:NSOperationQueue.mainQueue
                                                                  usingBlock:^(NSNotification*) {
                                                                    if (auto m = weak.lock()) m->suspend();
                                                                  }];
#else
  plugin->backgroundObserver_ =
      [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
                                                      object:nil
                                                       queue:NSOperationQueue.mainQueue
                                                  usingBlock:^(NSNotification*) {
                                                    if (auto m = weak.lock()) m->suspend();
                                                  }];
#endif
  [registrar publish:plugin];
}
- (void)detachFromEngineForRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  if (manager_) manager_->shutdown();
}
- (void)dealloc {
#if TARGET_OS_OSX
  [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:backgroundObserver_];
#else
  [NSNotificationCenter.defaultCenter removeObserver:backgroundObserver_];
#endif
  if (manager_) manager_->shutdown();
}
@end
#endif  // !APPLE_STORE_RESTRICTED
