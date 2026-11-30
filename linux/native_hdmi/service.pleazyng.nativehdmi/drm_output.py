# SPDX-License-Identifier: GPL-3.0-or-later
"""Read the atomic connector state exported by the CB1 kernel patches."""

import ctypes as c
import os
from pathlib import Path

# libdrm xf86drmMode.h and DRM_MODE_OBJECT_CONNECTOR from drm_mode.h.
CONNECTOR = 0xC0C0C0C0
ATOMIC = 3
STANDARD_DV = "DVBRIDGE_DV_STANDARD_LAB"
PLAYER_LED_DV = "CB1_LLDV_FORMAT"


class ObjectProperties(c.Structure):
    _fields_ = [
        ("count", c.c_uint32),
        ("ids", c.POINTER(c.c_uint32)),
        ("values", c.POINTER(c.c_uint64)),
    ]


class PropertyHeader(c.Structure):
    _fields_ = [("id", c.c_uint32), ("flags", c.c_uint32), ("name", c.c_char * 32)]


class DrmOutput:
    def __init__(self, drm=None, sysfs=Path("/sys/class/drm"), devices=Path("/dev/dri")):
        self._drm = drm if drm is not None else c.CDLL("libdrm.so.2")
        self._sysfs = sysfs
        self._devices = devices
        self._drm.drmSetClientCap.argtypes = [c.c_int, c.c_uint64, c.c_uint64]
        self._drm.drmModeObjectGetProperties.argtypes = [c.c_int, c.c_uint32, c.c_uint32]
        self._drm.drmModeObjectGetProperties.restype = c.POINTER(ObjectProperties)
        self._drm.drmModeFreeObjectProperties.argtypes = [c.POINTER(ObjectProperties)]
        self._drm.drmModeFreeObjectProperties.restype = None
        self._drm.drmModeGetProperty.argtypes = [c.c_int, c.c_uint32]
        self._drm.drmModeGetProperty.restype = c.POINTER(PropertyHeader)
        self._drm.drmModeFreeProperty.argtypes = [c.POINTER(PropertyHeader)]
        self._drm.drmModeFreeProperty.restype = None

    def _properties(self, connector):
        if (connector / "status").read_text().strip() != "connected":
            return {}
        connector_id = int((connector / "connector_id").read_text())
        card = connector.name.split("-", 1)[0]
        fd = os.open(self._devices / card, os.O_RDWR | os.O_CLOEXEC)
        try:
            if self._drm.drmSetClientCap(fd, ATOMIC, 1) != 0:
                return {}
            props = self._drm.drmModeObjectGetProperties(fd, connector_id, CONNECTOR)
            if not props:
                return {}
            try:
                result = {}
                for index in range(props.contents.count):
                    meta = self._drm.drmModeGetProperty(fd, props.contents.ids[index])
                    if meta:
                        try:
                            name = meta.contents.name.decode("ascii", errors="replace")
                            result[name] = props.contents.values[index]
                        finally:
                            self._drm.drmModeFreeProperty(meta)
                return result
            finally:
                self._drm.drmModeFreeObjectProperties(props)
        finally:
            os.close(fd)

    def state(self):
        """Return the accepted DV mode for each native-capable HDMI connector."""
        result = {}
        for connector in self._sysfs.glob("card[0-9]*-HDMI-A-*"):
            try:
                props = self._properties(connector)
            except (OSError, ValueError):
                # A VT/connector can disappear between sysfs and the ioctl.
                continue
            if STANDARD_DV not in props and PLAYER_LED_DV not in props:
                continue
            mode = None
            # A KMS link can retain its mode properties after training fails.
            # DRM link-status is GOOD (0) or BAD (1); older kernels omit it.
            if props.get("CRTC_ID") and not props.get("HDR_OUTPUT_METADATA") and not props.get("link-status"):
                standard = props.get(STANDARD_DV) == 1
                player_led = props.get(PLAYER_LED_DV, 0) != 0
                if standard != player_led:
                    mode = "tv-led" if standard else "player-led"
            result[connector.name] = mode
        return result
