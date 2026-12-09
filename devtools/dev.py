#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""dev.py —— 通过 iOS MCP 在手机上执行命令/读写文件的便捷封装

    python dev.py sh "uname -a"
    python dev.py info
    python dev.py push <本地路径> <设备路径>
    python dev.py pull <设备路径> <本地路径>
    python dev.py shot <本地路径.png>
"""
import base64
import json
import sys
import os

import mcp


def client():
    c = mcp.McpClient()
    c.initialize()
    return c


def call(c, name, **args):
    r = c.call(name, args)
    # 结果统一成文本
    if isinstance(r, dict):
        parts = r.get("content") or []
        txt = "\n".join(p.get("text", "") for p in parts if isinstance(p, dict))
        return txt if txt else json.dumps(r, ensure_ascii=False)[:2000]
    return str(r)


def sh(cmd, timeout=30):
    c = client()
    return call(c, "run_command", command=cmd, timeout=timeout)


def read_file(path, binary=False, max_bytes=4_000_000):
    c = client()
    return call(c, "read_file", path=path, binary=binary, max_bytes=max_bytes)


def write_file(path, data, encoding="utf8"):
    c = client()
    return call(c, "write_file", path=path, content=data, encoding=encoding)


def push(local, remote):
    with open(local, "rb") as f:
        b64 = base64.b64encode(f.read()).decode()
    return write_file(remote, b64, "base64")


def pull(remote, local):
    c = client()
    raw = call(c, "read_file", path=remote, binary=True, max_bytes=4_000_000)
    # 返回体是 JSON 或 base64 文本，尝试解析
    try:
        obj = json.loads(raw)
        if isinstance(obj, dict):
            for k in ("content", "data", "base64"):
                if isinstance(obj.get(k), str):
                    raw = obj[k]
                    break
    except Exception:
        pass
    data = base64.b64decode(raw)
    with open(local, "wb") as f:
        f.write(data)
    return len(data)


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "info"
    if cmd == "sh":
        print(sh(sys.argv[2]))
    elif cmd == "info":
        c = client()
        print(call(c, "get_device_info", debug=True))
    elif cmd == "push":
        print("pushed", push(sys.argv[2], sys.argv[3]), "->", sys.argv[3])
    elif cmd == "pull":
        print("pulled", pull(sys.argv[2], sys.argv[3]), "bytes ->", sys.argv[3])
    elif cmd == "shot":
        c = client()
        r = c.call("screenshot", {})
        parts = r.get("content") or []
        for p in parts:
            if p.get("type") == "image" and isinstance(p.get("data"), str):
                data = base64.b64decode(p["data"])
                with open(sys.argv[2], "wb") as f:
                    f.write(data)
                print("saved", sys.argv[2], len(data), "bytes")
                break
    else:
        print(__doc__)
