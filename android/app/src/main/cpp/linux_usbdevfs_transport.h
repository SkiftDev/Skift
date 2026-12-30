#ifndef LARRBI_LINUX_USBDEVFS_TRANSPORT_H
#define LARRBI_LINUX_USBDEVFS_TRANSPORT_H

#include "usb_transport.h"

#include <array>
#include <cstdint>
#include <functional>
#include <mutex>
#include <string>
#include <vector>

#if defined(__linux__)
#include <linux/usbdevice_fs.h>
#endif

namespace skift::audio {

/// Real Linux `usbdevfs` transport implementation wrapping a borrowed USB
/// device file descriptor obtained from Android's `UsbDeviceConnection`.
///
/// Design invariants from `Ma145/decent-player` (MIT):
/// - Pre-allocated fixed pool of native `usbdevfs_urb` structs (zero malloc/free
///   in the hot path; avoids ARM MTE pointer tag issues on Android devices).
/// - Always sets `USBDEVFS_URB_ISO_ASAP` on isochronous URBs (Bug 2 fix).
/// - Supports delegating alt > 0 activation to Java `UsbDeviceConnection.setInterface()`
///   so the xHCI host controller allocates ISO bandwidth (Bug 3 fix).
class LinuxUsbDevFsTransport final : public UsbTransportInterface {
public:
    using AltSettingCallback = std::function<bool(uint32_t interface_num, uint32_t alt_setting)>;

    /// 80 audio ISO URBs + 4 spare/feedback slots.
    static constexpr size_t kNativeUrbPoolSize = 84;

    LinuxUsbDevFsTransport(
        int fd,
        std::string product_name,
        std::vector<uint8_t> raw_descriptors,
        AltSettingCallback alt_setting_callback = nullptr);

    ~LinuxUsbDevFsTransport() override;

    LinuxUsbDevFsTransport(const LinuxUsbDevFsTransport&) = delete;
    LinuxUsbDevFsTransport& operator=(const LinuxUsbDevFsTransport&) = delete;

    int submitUrb(UsbUrb* urb) override;
    UsbReapResult reapUrb(UsbUrb** out_urb, bool non_blocking) override;
    int discardUrb(UsbUrb* urb) override;
    int controlTransfer(const UsbControlTransfer& req, uint8_t* data) override;
    int setInterface(uint32_t interface_num, uint32_t alt_setting) override;
    int claimInterface(uint32_t interface_num, bool force_detach_kernel) override;
    int releaseInterface(uint32_t interface_num) override;
    int resetDevice() override;

    bool getRawDescriptors(std::vector<uint8_t>& out_descriptors) const override;
    std::string deviceName() const override { return product_name_; }
    bool isMock() const override { return false; }
    bool isValid() const override { return fd_ >= 0; }

    int fd() const { return fd_; }

private:
    int fd_ = -1;
    std::string product_name_;
    std::vector<uint8_t> raw_descriptors_;
    AltSettingCallback alt_setting_callback_;

#if defined(__linux__)
    std::mutex pool_mutex_;
    std::array<struct usbdevfs_urb*, kNativeUrbPoolSize> native_pool_{};
    std::array<bool, kNativeUrbPoolSize> slot_in_use_{};
#endif
};

}  // namespace skift::audio

#endif  // LARRBI_LINUX_USBDEVFS_TRANSPORT_H
