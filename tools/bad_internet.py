"""Stands between the game and the relay and behaves like a poor connection: python3 tools/bad_internet.py LISTEN TO DELAY_MS JITTER_MS LOSS_PERCENT
Every message takes DELAY one way, give or take JITTER, so some overtake others; LOSS percent never arrive. This Mac only."""
import heapq, random, select, socket, sys, time
listen, to, delay, jitter, loss = int(sys.argv[1]), int(sys.argv[2]), *(float(a) / 1000 for a in sys.argv[3:5]), float(sys.argv[5]) / 100
front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); front.bind(("127.0.0.1", listen)); back = {}; home = {}; queue = []; n = 0
while True:
    wait = max(0, queue[0][0] - time.monotonic()) if queue else 1
    for s in select.select([front, *home], [], [], wait)[0]:
        try: data, who = s.recvfrom(65535)
        except OSError: continue
        if s is front:
            if who not in back:
                b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); b.bind(("127.0.0.1", 0)); back[who] = b; home[b] = who
            out, at = back[who], ("127.0.0.1", to)
        else: out, at = front, home[s]
        if random.random() >= loss: n += 1; heapq.heappush(queue, (time.monotonic() + delay + random.uniform(-jitter, jitter), n, out, data, at))
    while queue and queue[0][0] <= time.monotonic():
        _, _, out, data, at = heapq.heappop(queue)
        try: out.sendto(data, at)
        except OSError: pass
