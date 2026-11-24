# Passive WebSocket listener: connects, never sends application data, prints received frames.
import socket, base64, os, sys, time, json
host, port, path, secs, out = sys.argv[1], int(sys.argv[2]), sys.argv[3], float(sys.argv[4]), sys.argv[5]
s = socket.create_connection((host, port), timeout=5)
key = base64.b64encode(os.urandom(16)).decode()
s.sendall((f"GET {path} HTTP/1.1\r\nHost: {host}:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
           f"Sec-WebSocket-Key: {key}\r\nSec-WebSocket-Version: 13\r\nOrigin: http://{host}\r\n\r\n").encode())
buf = b""
while b"\r\n\r\n" not in buf: buf += s.recv(4096)
hdr, buf = buf.split(b"\r\n\r\n", 1)
print(hdr.decode(errors="replace")); print("====")
def recvn(n):
    global buf
    while len(buf) < n:
        d = s.recv(65536)
        if not d: raise EOFError
        buf += d
    r, buf = buf[:n], buf[n:]; return r
end = time.time() + secs; msgs = []
s.settimeout(1)
while time.time() < end:
    try:
        b1, b2 = recvn(2)
        n = b2 & 0x7f
        if n == 126: n = int.from_bytes(recvn(2), "big")
        elif n == 127: n = int.from_bytes(recvn(8), "big")
        payload = recvn(n); op = b1 & 0x0f
        if op == 9:  # ping -> pong (protocol level only)
            s.sendall(bytes([0x8A, 0x80 | len(payload)]) + b"\0\0\0\0" + payload); continue
        if op == 8: print("CLOSE", payload); break
        msgs.append({"t": round(time.time(), 3), "op": op, "data": payload.decode(errors="replace")})
    except socket.timeout: continue
    except EOFError: print("EOF"); break
json.dump(msgs, open(out, "w"), ensure_ascii=False, indent=1)
print(len(msgs), "messages")
