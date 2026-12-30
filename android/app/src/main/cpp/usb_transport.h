#ifndef LARRBI_USB_TRANSPORT_H
#define LARRBI_USB_TRANSPORT_H

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

namespace skift::audio {

/// Portable USB transfer/URB constants mirroring Linux `<linux/usbdevice_fs.h>`
/// and USB Audio Class 2.0 specification values.
inline constexpr uint8_t kUsbUrbTypeIso = 0u;
inline constexpr uint32_t kUsbUrbFlagIsoAsap = 0x02u;  // USBDEVFS_URB_ISO_ASAP (Bug 2 fix)

inline constexpr uint8_t kUsbReqTypeClassInterfaceOut = 0x21u;
inline constexpr uint8_t kUsbReqTypeClassInterfaceIn = 0xA1u;

inline constexpr uint8_t kUac2ReqCur = 0x01u;
inline constexpr uint8_t kUac2ReqRange = 0x02u;

inline constexpr uint8_t kUac2CsSamFreqControl = 0x01u;
inline constexpr uint8_t kUac2CsClockValidControl = 0x02u;

inline constexpr uint8_t kUac2FuMuteControl = 0x01u;
inline constexpr uint8_t kUac2FuVolumeControl = 0x02u;

inline constexpr int kMaxIsoPacketsPerUrb = 8;

/// Portable mirror of `struct usbdevfs_iso_packet_desc`.
struct UsbIsoPacketDesc {
    uint32_t length = 0;
    uint32_t actual_length = 0;
    int32_t status = 0;
};

/// Portable mirror of `struct usbdevfs_urb` with fixed inline ISO packet descriptors
/// so URB objects are pre-allocated once and recycled without heap traffic in the hot path.
struct UsbUrb {
    uint8_t type = kUsbUrbTypeIso;
    uint8_t endpoint = 0;
    int32_t status = 0;
    uint32_t flags = 0;
    uint8_t* buffer = nullptr;
    int32_t buffer_length = 0;
    int32_t actual_length = 0;
    int32_t start_frame = 0;
    int32_t number_of_packets = 0;
    int32_t error_count = 0;
    void* user_context = nullptr;
    int32_t transport_slot = -1;
    UsbIsoPacketDesc iso_frame_desc[kMaxIsoPacketsPerUrb]{};
};

/// Portable mirror of `struct usbdevfs_ctrltransfer`.
struct UsbControlTransfer {
    uint8_t bRequestType = 0;
    uint8_t bRequest = 0;
    uint16_t wValue = 0;
    uint16_t wIndex = 0;
    uint16_t wLength = 0;
    uint32_t timeout_ms = 1000;
};

/// Return codes for `reapUrb`.
enum class UsbReapResult : int32_t {
    kOk = 0,
    kWouldBlock = 1,  // EAGAIN (non-blocking)
    kError = -1,
};

/// Abstract transport wrapping Linux `usbdevfs` operations so UAC 2.0 driver logic
/// runs identically against physical USB DACs (`LinuxUsbDevFsTransport`) and
/// hardware-free verification (`MockUsbDacTransport`).
class UsbTransportInterface {
public:
    virtual ~UsbTransportInterface() = default;

    /// Wraps `USBDEVFS_SUBMITURB`.
    virtual int submitUrb(UsbUrb* urb) = 0;

    /// Wraps `USBDEVFS_REAPURB` (`non_blocking = false`) or
    /// `USBDEVFS_REAPURBNDELAY` (`non_blocking = true`).
    virtual UsbReapResult reapUrb(UsbUrb** out_urb, bool non_blocking) = 0;

    /// Wraps `USBDEVFS_DISCARDURB`.
    virtual int discardUrb(UsbUrb* urb) = 0;

    /// Wraps `USBDEVFS_CONTROL`. Returns bytes transferred (>= 0) or negative errno.
    virtual int controlTransfer(const UsbControlTransfer& req, uint8_t* data) = 0;

    /// Wraps `USBDEVFS_SETINTERFACE` (or Java `UsbDeviceConnection.setInterface()`
    /// on Android when allocating xHCI ISO bandwidth for alt > 0).
    virtual int setInterface(uint32_t interface_num, uint32_t alt_setting) = 0;

    /// Wraps `USBDEVFS_CLAIMINTERFACE` (with optional kernel driver detach).
    virtual int claimInterface(uint32_t interface_num, bool force_detach_kernel) = 0;

    /// Wraps `USBDEVFS_RELEASEINTERFACE`.
    virtual int releaseInterface(uint32_t interface_num) = 0;

    /// Wraps `USBDEVFS_RESET`.
    virtual int resetDevice() = 0;

    /// Provides raw USB descriptor bytes (from `UsbDeviceConnection.getRawDescriptors()`
    /// or a real hardware profile in mock mode).
    virtual bool getRawDescriptors(std::vector<uint8_t>& out_descriptors) const = 0;

    virtual std::string deviceName() const = 0;
    virtual bool isMock() const = 0;
    virtual bool isValid() const = 0;
};

}  // namespace skift::audio

#endif  // LARRBI_USB_TRANSPORT_H
