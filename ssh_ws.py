import socket, threading

LISTEN_HOST, LISTEN_PORT = "127.0.0.1", 8880
TARGET_HOST, TARGET_PORT = "127.0.0.1", 22
BUF_SIZE = 65536
RESPONSE = b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n"

def tune_socket(sock):
    sock.settimeout(None)
    sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
    try:
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_KEEPIDLE, 30)
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_KEEPINTVL, 10)
        sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_KEEPCNT, 5)
    except (AttributeError, OSError):
        pass

def pipe(src, dst):
    try:
        while True:
            data = src.recv(BUF_SIZE)
            if not data:
                break
            dst.sendall(data)
    except Exception:
        pass
    finally:
        for s in (src, dst):
            try:
                s.close()
            except Exception:
                pass

def handle(client, addr):
    try:
        client.settimeout(15)
        req = client.recv(BUF_SIZE)
        print(f"IN {addr}: {req[:60]!r}", flush=True)
        client.sendall(RESPONSE)

        first = client.recv(BUF_SIZE)
        if b"SSH-" in first:
            first = first[first.index(b"SSH-"):]
        else:
            print(f"SKIP {addr}: {first[:60]!r}", flush=True)
            first = b""

        upstream = socket.create_connection((TARGET_HOST, TARGET_PORT), timeout=10)
        tune_socket(client)
        tune_socket(upstream)

        if first:
            upstream.sendall(first)
        threading.Thread(target=pipe, args=(client, upstream), daemon=True).start()
        threading.Thread(target=pipe, args=(upstream, client), daemon=True).start()
    except Exception as e:
        print(f"ERR {addr}: {e}", flush=True)
        try:
            client.close()
        except Exception:
            pass

s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind((LISTEN_HOST, LISTEN_PORT))
s.listen(256)
print(f"SSH-WS listening on {LISTEN_HOST}:{LISTEN_PORT} -> {TARGET_HOST}:{TARGET_PORT}", flush=True)
while True:
    c, addr = s.accept()
    threading.Thread(target=handle, args=(c, addr), daemon=True).start()
