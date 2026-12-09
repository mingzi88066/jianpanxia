#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
mcp.py —— 通过 USB (usbmux) 访问 iPhone 上的 iOS MCP 服务（Streamable HTTP 传输）

用法:
    python mcp.py tools                 # 列出工具
    python mcp.py call <tool> '<json>'  # 调用工具
    python mcp.py raw '<json>'          # 原样发一条 JSON-RPC
"""
import http.client
import json
import sys
import uuid

import usbmux

HOST = "127.0.0.1"      # 逻辑主机名，实际走 usbmux
PORT = 8090
PATH = "/mcp"
TOKEN = None            # 需要鉴权时填在这里


class UsbHTTPConnection(http.client.HTTPConnection):
    def __init__(self, device_id, port, timeout=30):
        super().__init__("usbmux", port, timeout=timeout)
        self.device_id = device_id

    def connect(self):
        mux, dev = usbmux.first_device()
        self.sock = mux.connect(dev, self.port)
        self.sock.settimeout(self.timeout)


class McpClient:
    def __init__(self, port=PORT, path=PATH, token=TOKEN, timeout=30):
        self.port = port
        self.path = path
        self.token = token
        self.session_id = None
        self.msg_id = 0
        self.proto = "2024-11-05"
        self.timeout = timeout

    def _post(self, payload):
        body = json.dumps(payload).encode()
        conn = UsbHTTPConnection(0, self.port, timeout=self.timeout)
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "Content-Length": str(len(body)),
            "Host": "%s:%d" % (HOST, self.port),
        }
        if self.token:
            headers["Authorization"] = "Bearer " + self.token
        if self.session_id:
            headers["Mcp-Session-Id"] = self.session_id
        conn.request("POST", self.path, body=body, headers=headers)
        resp = conn.getresponse()
        raw = resp.read().decode("utf-8", "replace")
        sid = resp.getheader("Mcp-Session-Id")
        if sid:
            self.session_id = sid
        status = resp.status
        conn.close()
        if status >= 400:
            raise RuntimeError("HTTP %d: %s" % (status, raw[:400]))
        return self._parse(raw)

    @staticmethod
    def _parse(raw):
        """响应可能是 JSON，也可能是 SSE (data: {...})"""
        raw = raw.strip()
        if not raw:
            return None
        if raw.startswith("{") or raw.startswith("["):
            return json.loads(raw)
        out = []
        for line in raw.splitlines():
            line = line.strip()
            if line.startswith("data:"):
                chunk = line[5:].strip()
                if chunk:
                    out.append(json.loads(chunk))
        return out[-1] if out else None

    def _rpc(self, method, params=None):
        self.msg_id += 1
        payload = {"jsonrpc": "2.0", "id": self.msg_id, "method": method}
        if params is not None:
            payload["params"] = params
        res = self._post(payload)
        if isinstance(res, dict) and "error" in res:
            raise RuntimeError(json.dumps(res["error"], ensure_ascii=False))
        return res.get("result") if isinstance(res, dict) else res

    def initialize(self):
        r = self._rpc("initialize", {
            "protocolVersion": self.proto,
            "capabilities": {"roots": {"listChanged": False}},
            "clientInfo": {"name": "workbuddy", "version": "1.0"},
        })
        self._notify("notifications/initialized")
        return r

    def _notify(self, method, params=None):
        payload = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            payload["params"] = params
        try:
            self._post(payload)
        except Exception:
            pass

    def list_tools(self):
        return self._rpc("tools/list", {})

    def call(self, name, args):
        return self._rpc("tools/call", {"name": name, "arguments": args})


def shot(path, timeout=180):
    import base64
    c = McpClient(timeout=timeout)
    c.initialize()
    r = c.call("screenshot", {})
    for p in (r.get("content") or []):
        if isinstance(p, dict) and p.get("type") == "image":
            b = base64.b64decode(p.get("data", ""))
            with open(path, "wb") as f:
                f.write(b)
            return len(b)
    return 0


def main():
    c = McpClient(port=int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[1] == "port" else PORT)
    init = c.initialize()
    print(json.dumps(init, ensure_ascii=False, indent=2)[:1200])
    print("session:", c.session_id)
    if len(sys.argv) > 1 and sys.argv[1] == "tools":
        tools = c.list_tools()
        for t in tools.get("tools", []):
            print("-", t.get("name"), "|", (t.get("description") or "")[:90])


if __name__ == "__main__":
    main()
