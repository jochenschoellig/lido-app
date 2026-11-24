# Login (like the web app does on page load) + heartbeat + passive listening. Sends NO m_* commands.
import socket, base64, os, sys, time, json, hashlib
host, port, path, secs, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], float(sys.argv[4]), sys.argv[5]
pw = os.environ.get("OSPA_PW", "")
s = socket.create_connection((host, port), timeout=5)
key = base64.b64encode(os.urandom(16)).decode()
s.sendall((f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
           f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: http://{host}\r\n\r\n").encode())
buf = b""
while b"\r\n\r\n" not in buf: buf += s.recv(4096)
buf = buf.split(b"\r\n\r\n", 1)[1]
def send_text(obj):
    data = json.dumps(obj, separators=(",", ":")).encode()
    assert not any(k.startswith("m_") for k in obj), "refusing to send control command"
    mask = os.urandom(4); hdr = bytes([0x81])
    hdr += bytes([0x80 | len(data)]) if len(data) < 126 else bytes([0x80 | 126]) + len(data).to_bytes(2, "big")
    s.sendall(hdr + mask + bytes(b ^ mask[i % 4] for i, b in enumerate(data)))
def recvn(n):
    global buf
    while len(buf) < n:
        d = s.recv(65536)
        if not d: raise EOFError
        buf += d
    r, buf = buf[:n], buf[n:]; return r
start = time.time(); end = start + secs; msgs = []; lastHb = start
s.settimeout(1)
while time.time() < end:
    if time.time() - lastHb > 10: send_text({"code": 200, "msg": "heartbeat"}); lastHb = time.time()
    try:
        b1, b2 = recvn(2); n = b2 & 0x7f
        if n == 126: n = int.from_bytes(recvn(2), "big")
        elif n == 127: n = int.from_bytes(recvn(8), "big")
        payload = recvn(n); op = b1 & 0x0f
        if op == 9: m = os.urandom(4); s.sendall(bytes([0x8A, 0x80 | len(payload)]) + m + bytes(b ^ m[i%4] for i,b in enumerate(payload))); continue
        if op == 8: print("CLOSE", payload); break
        txt = payload.decode(errors="replace"); msgs.append({"t": round(time.time() - start, 3), "data": txt})
        obj = json.loads(txt)
        if "accessKey" in obj:
            send_text({"accessKeyBack": hashlib.sha1((obj["accessKey"] + pw).encode()).hexdigest()})
        if "accessAllowed" in obj: print("accessAllowed:", obj["accessAllowed"])
    except socket.timeout: continue
    except EOFError: print("EOF"); break
json.dump(msgs, open(out, "w"), ensure_ascii=False, indent=1)
print(len(msgs), "messages")
