// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise the real presenter with a deterministic Vulkan dispatch. This checks
// WSI progress/lifetime without claiming GPU or physical-display qualification.
#include <cassert>
#include <cstdio>
#include <deque>
#include <limits>
#include <memory>
#include <type_traits>

#define private public
#include "../steam_vulkan_presenter.h"
#undef private
#ifndef PLEZY_VULKAN_PRESENTATION_SOURCE
#define PLEZY_VULKAN_PRESENTATION_SOURCE "../steam_vulkan_presenter.cpp"
#endif
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wsubobject-linkage"
#endif
#include PLEZY_VULKAN_PRESENTATION_SOURCE
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC diagnostic pop
#endif

using namespace plezy::steam;
namespace {
template <typename T>
T handle(uintptr_t value) {
  if constexpr (std::is_pointer_v<T>) return reinterpret_cast<T>(value);
  else return static_cast<T>(value);
}
template <typename T> struct Noop;
template <typename R, typename... Args> struct Noop<R(VKAPI_PTR*)(Args...)> {
  static R VKAPI_CALL call(Args...) {
    if constexpr (!std::is_void_v<R>) return R{};
  }
};
struct Wsi {
  static Wsi* current;
  VulkanPresenter renderer;
  P010Frame frame;
  uint16_t upload[6]{};
  VkExtent2D surfaceExtent{1280, 720};
  VkExtent2D maximumExtent{1920, 1080};
  VkExtent2D createdExtent{};
  std::deque<VkResult> acquisitions, presentations;
  int created = 0, destroyed = 0, acquired = 0, submitted = 0, presented = 0, reset = 0;
  bool acquisitionSignal = false, presentationSignal = false;
  VkSwapchainKHR metadataOwner = VK_NULL_HANDLE;
  std::array<float, 12> mastering{};
  int metadataCalls = 0;

  static VkResult next(std::deque<VkResult>& queue) {
    if (queue.empty()) return VK_SUCCESS;
    auto result = queue.front();
    queue.pop_front();
    return result;
  }
  Wsi() {
    current = this;
    auto& impl = *renderer.impl_;
#define INSTALL(name) impl.vk.name = Noop<PFN_vk##name>::call;
    INSTANCE_FUNCTIONS(INSTALL)
    DEVICE_FUNCTIONS(INSTALL)
#undef INSTALL
    impl.width = impl.height = 2;
    impl.hdrSupported = true;
    impl.staging = handle<VkBuffer>(1);
    impl.stagingMap = upload;
    impl.acquired = handle<VkSemaphore>(1);
    impl.device = handle<VkDevice>(1);
    for (auto& plane : impl.planes) plane.width = plane.height = &plane == impl.planes ? 2 : 1;
    frame.width = frame.height = 2;
    frame.planes = {4096, 8192, 16384, 32768, 32768, 32768};
    frame.mastering = {.708f, .292f, .170f, .797f, .131f, .046f, .3127f, .3290f, .005f, 1000, 800, 400};
    impl.vk.GetPhysicalDeviceSurfaceCapabilitiesKHR = [](VkPhysicalDevice, VkSurfaceKHR, VkSurfaceCapabilitiesKHR* caps) {
      *caps = {};
      caps->minImageCount = 1;
      caps->maxImageCount = 2;
      caps->currentExtent = current->surfaceExtent;
      caps->minImageExtent = {1, 1};
      caps->maxImageExtent = current->maximumExtent;
      caps->supportedUsageFlags = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
      caps->supportedCompositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
      return VK_SUCCESS;
    };
    impl.vk.GetPhysicalDeviceSurfaceFormatsKHR = [](VkPhysicalDevice, VkSurfaceKHR, uint32_t* count, VkSurfaceFormatKHR* formats) {
      *count = 1;
      if (formats) *formats = {VK_FORMAT_A2B10G10R10_UNORM_PACK32, VK_COLOR_SPACE_HDR10_ST2084_EXT};
      return VK_SUCCESS;
    };
    impl.vk.CreateSwapchainKHR = [](VkDevice, const VkSwapchainCreateInfoKHR* info, const VkAllocationCallbacks*, VkSwapchainKHR* output) {
      assert(!current->acquisitionSignal && !current->presentationSignal);
      current->createdExtent = info->imageExtent;
      *output = handle<VkSwapchainKHR>(++current->created);
      return VK_SUCCESS;
    };
    impl.vk.DestroySwapchainKHR = [](VkDevice, VkSwapchainKHR, const VkAllocationCallbacks*) {
      assert(!current->acquisitionSignal && !current->presentationSignal);
      ++current->destroyed;
    };
    impl.vk.GetSwapchainImagesKHR = [](VkDevice, VkSwapchainKHR, uint32_t* count, VkImage* images) {
      *count = 2;
      if (images) { images[0] = handle<VkImage>(1); images[1] = handle<VkImage>(2); }
      return VK_SUCCESS;
    };
    impl.vk.CreateSemaphore = [](VkDevice, const VkSemaphoreCreateInfo*, const VkAllocationCallbacks*, VkSemaphore* output) {
      *output = handle<VkSemaphore>(2);
      return VK_SUCCESS;
    };
    impl.vk.AcquireNextImageKHR = [](VkDevice, VkSwapchainKHR, uint64_t timeout, VkSemaphore, VkFence, uint32_t* index) {
      assert(timeout <= 16000000 && !current->acquisitionSignal);
      ++current->acquired;
      auto result = next(current->acquisitions);
      if (result == VK_SUCCESS || result == VK_SUBOPTIMAL_KHR) {
        current->acquisitionSignal = true;
        *index = 0;
      }
      return result;
    };
    impl.vk.ResetFences = [](VkDevice, uint32_t, const VkFence*) {
      assert(current->acquisitionSignal);
      ++current->reset;
      return VK_SUCCESS;
    };
    impl.vk.QueueSubmit = [](VkQueue, uint32_t count, const VkSubmitInfo* submit, VkFence) {
      assert(count == 1 && current->acquisitionSignal && !current->presentationSignal);
      assert(submit->waitSemaphoreCount == 1 && submit->signalSemaphoreCount == 1);
      current->acquisitionSignal = false;
      current->presentationSignal = true;
      ++current->submitted;
      return VK_SUCCESS;
    };
    impl.vk.QueuePresentKHR = [](VkQueue, const VkPresentInfoKHR* info) {
      assert(info->waitSemaphoreCount == 1 && current->presentationSignal);
      current->presentationSignal = false;
      ++current->presented;
      return next(current->presentations);
    };
    impl.setHdrMetadata = [](VkDevice, uint32_t count, const VkSwapchainKHR* owner, const VkHdrMetadataEXT* metadata) {
      assert(count == 1);
      current->metadataOwner = *owner;
      current->mastering = {metadata->displayPrimaryRed.x, metadata->displayPrimaryRed.y,
                           metadata->displayPrimaryGreen.x, metadata->displayPrimaryGreen.y,
                           metadata->displayPrimaryBlue.x, metadata->displayPrimaryBlue.y,
                           metadata->whitePoint.x, metadata->whitePoint.y, metadata->minLuminance,
                           metadata->maxLuminance, metadata->maxContentLightLevel, metadata->maxFrameAverageLightLevel};
      ++current->metadataCalls;
    };
  }
  PyrowaveDecodeStatus present(int width = 1920, int height = 1080) {
    return renderer.presentP010(frame, width, height);
  }
};
Wsi* Wsi::current = nullptr;
}  // namespace

// These decoder functions are deliberately forbidden in the raw-frame output
// test. The presenter itself, Vulkan calls and swapchain lifetime run unchanged.
extern "C" {
pyrowave_result pyrowave_create_device(const pyrowave_device_create_info*, pyrowave_device*) { std::abort(); }
void pyrowave_device_destroy(pyrowave_device) { std::abort(); }
pyrowave_result pyrowave_decoder_create(const pyrowave_decoder_create_info*, pyrowave_decoder*) { std::abort(); }
void pyrowave_decoder_destroy(pyrowave_decoder) { std::abort(); }
pyrowave_result pyrowave_decoder_push_packet(pyrowave_decoder, const void*, size_t) { std::abort(); }
bool pyrowave_decoder_decode_is_ready(pyrowave_decoder, bool) { std::abort(); }
pyrowave_result pyrowave_decoder_decode_gpu_buffer(pyrowave_decoder, const pyrowave_gpu_sync_operation*,
                                                  const pyrowave_gpu_sync_operation*, const pyrowave_gpu_buffers*) {
  std::abort();
}
}
bool plezy::steam::parsePyrowaveFrame(const uint8_t*, size_t, uint32_t, uint32_t, PyrowaveFrameInfo&, bool, bool) {
  std::abort();
}

int main() {
  {
    Wsi wsi;
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.created == 1 && wsi.createdExtent.width == 1280 && wsi.createdExtent.height == 720);
    assert(wsi.present(1600, 900) == PyrowaveDecodeStatus::frame);
    assert(wsi.created == 2 && wsi.destroyed == 1);
    assert(wsi.present(1600, 900) == PyrowaveDecodeStatus::frame && wsi.created == 2);
    assert(wsi.present(0, 0) == PyrowaveDecodeStatus::pending && wsi.acquired == 4);
  }
  {
    Wsi wsi;
    wsi.surfaceExtent = {UINT32_MAX, UINT32_MAX};
    wsi.maximumExtent = {1024, 768};
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.created == 1 && wsi.createdExtent.width == 1024 && wsi.createdExtent.height == 768);
  }
  {
    Wsi wsi;
    wsi.surfaceExtent = {};
    assert(wsi.present() == PyrowaveDecodeStatus::pending && wsi.created == 0 && wsi.acquired == 0);
    wsi.surfaceExtent = {1920, 1080};
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.created == 1);
  }
  {
    Wsi wsi;
    wsi.acquisitions = {VK_ERROR_OUT_OF_DATE_KHR, VK_SUCCESS};
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.created == 2 && wsi.acquired == 2 && wsi.submitted == 1);
    assert(wsi.metadataOwner == wsi.renderer.impl_->swapchain);
  }
  {
    Wsi wsi;
    wsi.acquisitions = {VK_ERROR_OUT_OF_DATE_KHR, VK_ERROR_OUT_OF_DATE_KHR};
    assert(wsi.present() == PyrowaveDecodeStatus::pending && wsi.acquired == 2 && wsi.submitted == 0);
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.submitted == 1);
  }
  {
    Wsi wsi;
    wsi.acquisitions = {VK_TIMEOUT, VK_NOT_READY};
    assert(wsi.present() == PyrowaveDecodeStatus::pending);
    assert(wsi.present() == PyrowaveDecodeStatus::pending && wsi.reset == 0 && wsi.submitted == 0);
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.created == 1);
  }
  {
    Wsi wsi;
    wsi.acquisitions = {VK_SUBOPTIMAL_KHR, VK_SUBOPTIMAL_KHR};
    wsi.presentations = {VK_SUBOPTIMAL_KHR, VK_SUBOPTIMAL_KHR};
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.created == 1);
  }
  {
    Wsi wsi;
    wsi.presentations = {VK_ERROR_OUT_OF_DATE_KHR};
    assert(wsi.present() == PyrowaveDecodeStatus::pending && wsi.created == 2);
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.created == 2);
  }
  {
    Wsi wsi;
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.mastering == wsi.frame.mastering);
    auto valid = wsi.frame.mastering;
    wsi.frame.mastering = {};
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert((wsi.mastering == std::array<float, 12>{}) && wsi.metadataCalls == 2 && wsi.created == 1);
    wsi.frame.mastering = valid;
    assert(wsi.present() == PyrowaveDecodeStatus::frame && wsi.mastering == valid);
    wsi.frame.mastering[9] = std::numeric_limits<float>::quiet_NaN();
    assert(wsi.present() == PyrowaveDecodeStatus::frame);
    assert((wsi.mastering == std::array<float, 12>{}) && wsi.metadataCalls == 4 && wsi.created == 1);
  }
  {
    Wsi wsi;
    wsi.acquisitions = {VK_ERROR_DEVICE_LOST};
    assert(wsi.present() == PyrowaveDecodeStatus::invalid && wsi.reset == 0 && wsi.submitted == 0);
    assert(wsi.present() == PyrowaveDecodeStatus::invalid && wsi.acquired == 1);
  }
  std::puts("Vulkan presenter lifecycle: fixed/clamped extents, resize, hidden/unmapped output, bounded out-of-date retry, metadata owner/invalidation, backpressure, suboptimal success and device loss passed");
}
