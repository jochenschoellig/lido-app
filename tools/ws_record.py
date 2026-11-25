# Long passive recording: login like the web app (optional password via OSPA_PW), heartbeat every 10 s,
# append every received frame as one JSON line with a timestamp. Never sends m_* commands.
# Usage: python3 -I tools/ws_record.py <host> <seconds> <output.jsonl>
import socket, base64, os, sys, time, json, hashlib
host, secs, out = sys.argv[1], float(sys.argv[2]), sys.argv[3]
port, path, pw = 56525, "/user", os.environ.get("OSPA_PW", "")

def send_text(s, obj):
    assert not any(k.startswith("m_") for k in obj), "refusing to send control command"
    data = json.dumps(obj, separators=(",", ":")).encode()
    mask = os.urandom(4)
    hdr = bytes([0x81]) + (bytes([0x80 | len(data)]) if len(data) < 126 else bytes([0x80 | 126]) + len(data).to_bytes(2, "big"))
    s.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))

end = time.time() + secs
with open(out, "a", buffering=1) as f:
    while time.time() < end:
        try:
            s = socket.create_connection((host, port), timeout=5)
            key = base64.b64encode(os.urandom(16)).decode()
            s.sendall((f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                       f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: http://{host}\r\n\r\n").encode())
            buf = b""
            while b"\r\n\r\n" not in buf:
                d = s.recv(4096)
                if not d: raise EOFError
                buf += d
            buf = buf.split(b"\r\n\r\n", 1)[1]
            f.write(json.dumps({"t": time.strftime("%Y-%m-%dT%H:%M:%S"), "event": "connected"}) + "\n")
            s.settimeout(1); last_hb = time.time()
            def recvn(n):
                global buf
                while len(buf) < n:
                    try: d = s.recv(65536)
                    except socket.timeout: continue
                    if not d: raise EOFError
                    buf += d
                r, buf = buf[:n], buf[n:]; return r
            while time.time() < end:
                if time.time() - last_hb > 10:
                    send_text(s, {"code": 200, "msg": "heartbeat"}); last_hb = time.time()
                try:
                    s.settimeout(1); peek = s.recv(65536, socket.MSG_PEEK) if not buf else b"x"
                except socket.timeout:
                    continue
                if not peek: raise EOFError
                b1, b2 = recvn(2); n = b2 & 0x7f
                if n == 126: n = int.from_bytes(recvn(2), "big")
                elif n == 127: n = int.from_bytes(recvn(8), "big")
                payload = recvn(n); op = b1 & 0x0f
                if op == 9:
                    m = os.urandom(4); s.sendall(bytes([0x8A, 0x80 | len(payload)]) + m + bytes(b ^ m[i % 4] for i, b in enumerate(payload))); continue
                if op == 8: raise EOFError
                txt = payload.decode(errors="replace")
                f.write(json.dumps({"t": time.strftime("%Y-%m-%dT%H:%M:%S"), "op": op, "data": txt}, ensure_ascii=False) + "\n")
                obj = json.loads(txt) if op == 1 else {}
                if "accessKey" in obj:
                    send_text(s, {"accessKeyBack": hashlib.sha1((obj["accessKey"] + pw).encode()).hexdigest()})
        except Exception as e:
            f.write(json.dumps({"t": time.strftime("%Y-%m-%dT%H:%M:%S"), "event": "disconnected", "error": repr(e)}) + "\n")
            time.sleep(3)
