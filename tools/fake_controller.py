# Fake Ospa controller for testing the Lido app's writes without the real installation.
#
# Listens on 127.0.0.1:56525/user, accepts any login, sends the captured snapshot and logs every frame
# it receives. A write like {"m_TempSoll_1": 28.2} is confirmed by broadcasting the new value, as the real
# controller does; selecting a light scene is confirmed with the scene, its colors and the dimmer; editing a scene (get, preview, save, cancel) like the web app expects. With --ignore-writes it never confirms (to test the app's timeout).
#
#   python3 tools/fake_controller.py [--ignore-writes] [--log received.jsonl]
#   then start the app with the launch argument  -controllerHost 127.0.0.1
import argparse, base64, hashlib, json, os, socket, threading, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SNAPSHOT = os.path.join(ROOT, "OspaKit/Tests/OspaKitTests/Fixtures/login_snapshot.json")
GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

parser = argparse.ArgumentParser()
parser.add_argument("--ignore-writes", action="store_true")
parser.add_argument("--log", default=None, help="append received frames as JSON lines")
args = parser.parse_args()

frames = [f["data"] for f in json.load(open(SNAPSHOT)) if f["data"].startswith('{"m_')]
BUTTON_COLORS = next(json.loads(f)["m_AppLichtBtnFarben"] for f in frames if "m_AppLichtBtnFarben" in f)
clients, lock = [], threading.Lock()


def send(sock, text):
    data = text.encode()
    header = bytes([0x81]) + (bytes([len(data)]) if len(data) < 126 else bytes([126]) + len(data).to_bytes(2, "big"))
    sock.sendall(header + data)


def recv_frame(sock, buf):
    def need(n):
        nonlocal buf
        while len(buf) < n:
            chunk = sock.recv(65536)
            if not chunk:
                raise EOFError
            buf += chunk
    need(2)
    op, n = buf[0] & 0x0F, buf[1] & 0x7F
    pos = 2
    if n == 126:
        need(4); n = int.from_bytes(buf[2:4], "big"); pos = 4
    elif n == 127:
        need(10); n = int.from_bytes(buf[2:10], "big"); pos = 10
    need(pos + 4 + n)
    mask = buf[pos:pos + 4]
    payload = bytes(b ^ mask[i % 4] for i, b in enumerate(buf[pos + 4:pos + 4 + n]))
    return op, payload, buf[pos + 4 + n:]


def log(text):
    print(time.strftime("%H:%M:%S"), text, flush=True)
    if args.log:
        with open(args.log, "a") as f:
            f.write(json.dumps({"t": time.time(), "data": text}) + "\n")


def serve(sock):
    buf = b""
    while b"\r\n\r\n" not in buf:
        buf += sock.recv(4096)
    head, buf = buf.split(b"\r\n\r\n", 1)
    key = [l.split(b":", 1)[1].strip() for l in head.split(b"\r\n") if l.lower().startswith(b"sec-websocket-key")][0]
    accept = base64.b64encode(hashlib.sha1(key + GUID.encode()).digest()).decode()
    sock.sendall(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
                  f"Sec-WebSocket-Accept: {accept}\r\n\r\n").encode())
    send(sock, '{"accessKey":"1"}')
    with lock:
        clients.append(sock)
    try:
        while True:
            op, payload, buf = recv_frame(sock, buf)
            if op == 8:
                break
            if op == 9:
                sock.sendall(bytes([0x8A, len(payload)]) + payload)
                continue
            text = payload.decode(errors="replace")
            log("received " + text)
            message = json.loads(text)
            if "accessKeyBack" in message:
                send(sock, '{"accessAllowed":true}')
                for frame in frames:
                    send(sock, frame)
            writes = {k: v for k, v in message.items() if k.startswith("m_")}
            scene = writes.get("m_AppLichtSzene")
            if isinstance(scene, list) and len(scene) == 8:
                # Like the real controller (observed 2026-11-26): selecting a scene (operation 1) reports the
                # scene, its colors and the dimmer together. Get (0) and cancel (4) report the stored colors,
                # preview (2) and save (3) echo the sent values; save also stores them as the button colors
                # (assumed, not observed on the real controller yet).
                number, operation = scene[0], scene[1]
                if operation == 3 and number < 6:
                    BUTTON_COLORS[2 + 6 * number: 8 + 6 * number] = scene[2:]
                colors = BUTTON_COLORS[2 + 6 * number: 8 + 6 * number] if number < 6 else [0] * 6
                writes = {"m_AppLichtSzene": [number, 0] + (scene[2:] if operation in (2, 3) else colors)}
                if operation == 3:
                    writes["m_AppLichtBtnFarben"] = BUTTON_COLORS
                if operation == 1:
                    writes.update({"m_LichtSzene": number, "m_Uws1SchwimmbeckenDimmer": 100 if number == 0 else 0})
            if writes and not args.ignore_writes:
                time.sleep(0.5)
                with lock:
                    for client in clients:
                        send(client, json.dumps(writes, separators=(",", ":")))
                log("confirmed " + json.dumps(writes))
    except (EOFError, OSError):
        pass
    finally:
        with lock:
            clients.remove(sock)
        sock.close()


server = socket.socket()
server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
server.bind(("127.0.0.1", 56525))
server.listen()
log("fake controller on ws://127.0.0.1:56525/user" + (" (ignoring writes)" if args.ignore_writes else ""))
while True:
    connection, _ = server.accept()
    threading.Thread(target=serve, args=(connection,), daemon=True).start()
