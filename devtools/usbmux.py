#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
usbmux.py —— 极简 usbmuxd 客户端（Windows 上通过 Apple Mobile Device Service 访问 iPhone 端口）

用途：把本机 TCP 连接经 USB 转发到 iPhone 上的某个端口（例如 iOS MCP 的 8090）。
只依赖标准库，协议见 libimobiledevice 的 usbmuxd 文档：
  header: struct { uint32 len; uint32 version; uint32 type; uint32 tag; }
  type 8 = plist 负载
"""
import plistlib
import socket
import struct
import sys

USBMUX_HOST = "127.0.0.1"
USBMUX_PORT = 27015

TYPE_RESULT = 1
TYPE_PLIST = 8


class UsbMux:
    def __init__(self, host=USBMUX_HOST, port=USBMUX_PORT, timeout=15):
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self.tag = 0
        self.buf = b""

    def _send(self, payload: dict, tag: int):
        body = plistlib.dumps(payload, fmt=plistlib.FMT_XML)
        hdr = struct.pack("<IIII", 16 + len(body), 1, TYPE_PLIST, tag)
        self.sock.sendall(hdr + body)

    def _recv_exact(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise ConnectionError("usbmux closed")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _recv_message(self):
        hdr = self._recv_exact(16)
        length, version, mtype, tag = struct.unpack("<IIII", hdr)
        body = self._recv_exact(length - 16)
        if mtype == TYPE_PLIST:
            return tag, plistlib.loads(body)
        return tag, {"_type": mtype, "_raw": body}

    def list_devices(self):
        self.tag += 1
        self._send({"MessageType": "ListDevices", "ClientVersionString": "usbmux.py",
                    "ProgName": "usbmux.py", "kLibUSBMuxVersion": 3}, self.tag)
        while True:
            tag, msg = self._recv_message()
            if tag == self.tag:
                return msg.get("DeviceList", [])

    def connect(self, device_id, port):
        """返回一个已连到设备 port 的 socket（之后就是裸 TCP）"""
        self.tag += 1
        self._send({"MessageType": "Connect", "ClientVersionString": "usbmux.py",
                    "ProgName": "usbmux.py", "kLibUSBMuxVersion": 3,
                    "DeviceID": device_id, "PortNumber": socket.htons(port)}, self.tag)
        while True:
            tag, msg = self._recv_message()
            if tag == self.tag:
                if msg.get("MessageType") == "Result" and msg.get("Number") == 0:
                    s, self.sock = self.sock, None
                    return s
                raise OSError("connect failed: %r" % (msg,))


def first_device():
    m = UsbMux()
    devs = m.list_devices()
    if not devs:
        raise SystemExit("没有通过 USB 连接的设备（ListDevices 为空）")
    d = devs[0]
    print("device:", d.get("DeviceID"), d.get("Properties", {}).get("ProductID"))
    return m, d.get("DeviceID")


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8090
    m, dev = first_device()
    s = m.connect(dev, port)
    print("connected to device port", port)
    s.close()
