#include "linux_usbdevfs_transport.h"

#include <cerrno>
#include <cstdlib>
#include <cstring>

#if defined(__linux__)
#include <sys/ioctl.h>
#include <unistd.h>
#if defined(__ANDROID__)
#include <android/log.h>
#define LARRBI_USB_LOGI(...) __android_log_print(ANDROID_LOG_INFO, "SkiftUsbFs", __VA_ARGS__)
#define LARRBI_USB_LOGW(...) __android_log_print(ANDROID_LOG_WARN, "SkiftUsbFs", __VA_ARGS__)
#define LARRBI_USB_LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "SkiftUsbFs", __VA_ARGS__)
#else
#define LARRBI_USB_LOGI(...) ((void)0)
#define LARRBI_USB_LOGW(...) ((void)0)
#define LARRBI_USB_LOGE(...) ((void)0)
#endif

#ifndef USBDEVFS_URB_ISO_ASAP
#define USBDEVFS_URB_ISO_ASAP 0x02
#endif
#endif

namespace skift::audio {

LinuxUsbDevFsTransport::LinuxUsbDevFsTransport(
    int fd,
    std::string product_name,
    std::vector<uint8_t> raw_descriptors,
    AltSettingCallback alt_setting_callback)
    : fd_(fd),
      product_name_(product_name.empty() ? "USB Audio DAC" : std::move(product_name)),
      raw_descriptors_(std::move(raw_descriptors)),
      alt_setting_callback_(std::move(alt_setting_callback)) {
#if defined(__linux__)
    const size_t native_size =
        sizeof(struct usbdevfs_urb) +
        static_cast<size_t>(kMaxIsoPacketsPerUrb) * sizeof(struct usbdevfs_iso_packet_desc);
    for (size_t i = 0; i < kNativeUrbPoolSize; ++i) {
        native_pool_[i] = static_cast<struct usbdevfs_urb*>(std::calloc(1, native_size));
        slot_in_use_[i] = false;
    }
#endif
}

LinuxUsbDevFsTransport::~LinuxUsbDevFsTransport() {
#if defined(__linux__)
    std::lock_guard<std::mutex> lock(pool_mutex_);
    for (size_t i = 0; i < kNativeUrbPoolSize; ++i) {
        std::free(native_pool_[i]);
        native_pool_[i] = nullptr;
        slot_in_use_[i] = false;
    }
#endif
}

int LinuxUsbDevFsTransport::submitUrb(UsbUrb* urb) {
#if defined(__linux__)
    if (fd_ < 0 || !urb || !urb->buffer) return -EINVAL;
    if (urb->number_of_packets <= 0 || urb->number_of_packets > kMaxIsoPacketsPerUrb) {
        return -EINVAL;
    }

    int slot = -1;
    struct usbdevfs_urb* native = nullptr;
    {
        std::lock_guard<std::mutex> lock(pool_mutex_);
        for (size_t i = 0; i < kNativeUrbPoolSize; ++i) {
            if (!slot_in_use_[i] && native_pool_[i] != nullptr) {
                slot_in_use_[i] = true;
                slot = static_cast<int>(i);
                native = native_pool_[i];
                break;
            }
        }
    }

    if (slot < 0 || !native) {
        LARRBI_USB_LOGE("submitUrb: native URB pool exhausted");
        return -ENOMEM;
    }

    const size_t clear_size =
        sizeof(struct usbdevfs_urb) +
        static_cast<size_t>(urb->number_of_packets) * sizeof(struct usbdevfs_iso_packet_desc);
    std::memset(native, 0, clear_size);

    native->type = USBDEVFS_URB_TYPE_ISO;
    // Bug 2 fix: USBDEVFS_URB_ISO_ASAP is mandatory so xHCI schedules immediately
    // instead of at stale frame 0.
    native->flags = USBDEVFS_URB_ISO_ASAP;
    native->endpoint = urb->endpoint;
    native->buffer = urb->buffer;
    native->buffer_length = urb->buffer_length;
    native->number_of_packets = urb->number_of_packets;
    native->usercontext = urb;

    for (int p = 0; p < urb->number_of_packets; ++p) {
        native->iso_frame_desc[p].length = urb->iso_frame_desc[p].length;
    }

    urb->transport_slot = slot;

    if (::ioctl(fd_, USBDEVFS_SUBMITURB, native) < 0) {
        const int err = errno;
        {
            std::lock_guard<std::mutex> lock(pool_mutex_);
            slot_in_use_[static_cast<size_t>(slot)] = false;
        }
        urb->transport_slot = -1;
        LARRBI_USB_LOGE("USBDEVFS_SUBMITURB failed ep=0x%02x bytes=%d pkts=%d errno=%d (%s)",
                        urb->endpoint, urb->buffer_length, urb->number_of_packets,
                        err, std::strerror(err));
        return -err;
    }
    return 0;
#else
    (void)urb;
    return -ENOSYS;
#endif
}

UsbReapResult LinuxUsbDevFsTransport::reapUrb(UsbUrb** out_urb, bool non_blocking) {
#if defined(__linux__)
    if (fd_ < 0 || !out_urb) return UsbReapResult::kError;
    *out_urb = nullptr;

    struct usbdevfs_urb* completed = nullptr;
    const unsigned long req = non_blocking ? USBDEVFS_REAPURBNDELAY : USBDEVFS_REAPURB;
    if (::ioctl(fd_, req, &completed) < 0) {
        if (errno == EAGAIN) {
            return UsbReapResult::kWouldBlock;
        }
        return UsbReapResult::kError;
    }
    if (!completed) {
        return UsbReapResult::kWouldBlock;
    }

    int matched_slot = -1;
    {
        std::lock_guard<std::mutex> lock(pool_mutex_);
        for (size_t i = 0; i < kNativeUrbPoolSize; ++i) {
            if (native_pool_[i] == completed) {
                matched_slot = static_cast<int>(i);
                slot_in_use_[i] = false;
                break;
            }
        }
    }

    if (matched_slot < 0) {
        // Stale completion from an earlier session; ignore safely.
        LARRBI_USB_LOGW("reapUrb: ignored foreign URB pointer %p", static_cast<void*>(completed));
        return UsbReapResult::kWouldBlock;
    }

    auto* urb = static_cast<UsbUrb*>(completed->usercontext);
    if (!urb) {
        return UsbReapResult::kWouldBlock;
    }

    urb->status = completed->status;
    urb->actual_length = completed->actual_length;
    urb->error_count = completed->error_count;
    urb->transport_slot = -1;

    const int n_pkts = urb->number_of_packets <= kMaxIsoPacketsPerUrb
                           ? urb->number_of_packets
                           : kMaxIsoPacketsPerUrb;
    for (int p = 0; p < n_pkts; ++p) {
        urb->iso_frame_desc[p].actual_length = completed->iso_frame_desc[p].actual_length;
        urb->iso_frame_desc[p].status = completed->iso_frame_desc[p].status;
    }

    *out_urb = urb;
    return UsbReapResult::kOk;
#else
    (void)out_urb;
    (void)non_blocking;
    return UsbReapResult::kError;
#endif
}

int LinuxUsbDevFsTransport::discardUrb(UsbUrb* urb) {
#if defined(__linux__)
    if (fd_ < 0 || !urb) return -EINVAL;
    const int slot = urb->transport_slot;
    if (slot < 0 || static_cast<size_t>(slot) >= kNativeUrbPoolSize) {
        return 0;
    }
    struct usbdevfs_urb* native = nullptr;
    {
        std::lock_guard<std::mutex> lock(pool_mutex_);
        native = native_pool_[static_cast<size_t>(slot)];
    }
    if (!native) return 0;
    if (::ioctl(fd_, USBDEVFS_DISCARDURB, native) < 0) {
        return -errno;
    }
    return 0;
#else
    (void)urb;
    return -ENOSYS;
#endif
}

int LinuxUsbDevFsTransport::controlTransfer(const UsbControlTransfer& req, uint8_t* data) {
#if defined(__linux__)
    if (fd_ < 0) return -EINVAL;

    struct usbdevfs_ctrltransfer ctrl{};
    ctrl.bRequestType = req.bRequestType;
    ctrl.bRequest = req.bRequest;
    ctrl.wValue = req.wValue;
    ctrl.wIndex = req.wIndex;
    ctrl.wLength = req.wLength;
    ctrl.timeout = req.timeout_ms;
    ctrl.data = data;

    const int ret = ::ioctl(fd_, USBDEVFS_CONTROL, &ctrl);
    if (ret < 0) {
        const int err = errno;
        LARRBI_USB_LOGW("USBDEVFS_CONTROL failed type=0x%02x req=0x%02x val=0x%04x idx=0x%04x errno=%d",
                        req.bRequestType, req.bRequest, req.wValue, req.wIndex, err);
        return -err;
    }
    return ret;
#else
    (void)req;
    (void)data;
    return -ENOSYS;
#endif
}

int LinuxUsbDevFsTransport::setInterface(uint32_t interface_num, uint32_t alt_setting) {
#if defined(__linux__)
    if (fd_ < 0) return -EINVAL;

    // Bug 3 fix: On Android, Java UsbDeviceConnection.setInterface() allocates
    // xHCI ISO bandwidth when enabling a streaming alternate setting (alt > 0).
    if (alt_setting > 0 && alt_setting_callback_) {
        if (alt_setting_callback_(interface_num, alt_setting)) {
            LARRBI_USB_LOGI("setInterface(%u, %u) succeeded via Android Java API",
                            interface_num, alt_setting);
            return 0;
        }
        LARRBI_USB_LOGW("Java setInterface(%u, %u) returned false; falling back to usbdevfs ioctl",
                        interface_num, alt_setting);
    }

    struct usbdevfs_setinterface si{};
    si.interface = interface_num;
    si.altsetting = alt_setting;
    if (::ioctl(fd_, USBDEVFS_SETINTERFACE, &si) < 0) {
        const int err = errno;
        LARRBI_USB_LOGE("USBDEVFS_SETINTERFACE(%u, %u) failed errno=%d (%s)",
                        interface_num, alt_setting, err, std::strerror(err));
        return -err;
    }
    return 0;
#else
    (void)interface_num;
    (void)alt_setting;
    return -ENOSYS;
#endif
}

int LinuxUsbDevFsTransport::claimInterface(uint32_t interface_num, bool force_detach_kernel) {
#if defined(__linux__)
    if (fd_ < 0) return -EINVAL;

    if (force_detach_kernel) {
        struct usbdevfs_ioctl cmd{};
        cmd.ifno = static_cast<int>(interface_num);
        cmd.ioctl_code = USBDEVFS_DISCONNECT;
        cmd.data = nullptr;
        ::ioctl(fd_, USBDEVFS_IOCTL, &cmd);
    }

    unsigned int iface = interface_num;
    if (::ioctl(fd_, USBDEVFS_CLAIMINTERFACE, &iface) < 0) {
        const int err = errno;
        // EBUSY can happen if Kotlin already claimed it on the same fd — non-fatal.
        if (err == EBUSY) return 0;
        LARRBI_USB_LOGW("USBDEVFS_CLAIMINTERFACE(%u) failed errno=%d (%s)",
                        interface_num, err, std::strerror(err));
        return -err;
    }
    return 0;
#else
    (void)interface_num;
    (void)force_detach_kernel;
    return -ENOSYS;
#endif
}

int LinuxUsbDevFsTransport::releaseInterface(uint32_t interface_num) {
#if defined(__linux__)
    if (fd_ < 0) return -EINVAL;
    unsigned int iface = interface_num;
    if (::ioctl(fd_, USBDEVFS_RELEASEINTERFACE, &iface) < 0) {
        return -errno;
    }
    return 0;
#else
    (void)interface_num;
    return -ENOSYS;
#endif
}

int LinuxUsbDevFsTransport::resetDevice() {
#if defined(__linux__)
    if (fd_ < 0) return -EINVAL;
    if (::ioctl(fd_, USBDEVFS_RESET, 0) < 0) {
        return -errno;
    }
    return 0;
#else
    return -ENOSYS;
#endif
}

bool LinuxUsbDevFsTransport::getRawDescriptors(std::vector<uint8_t>& out_descriptors) const {
    if (raw_descriptors_.empty()) return false;
    out_descriptors = raw_descriptors_;
    return true;
}

}  // namespace skift::audio
