"""Künstlich schlechte Leitung für die Netztests: 40-55 ms je Richtung, 2 % Verlust."""
import heapq, random, select, socket, time


def proxy(listen, target):
    front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    front.bind(("127.0.0.1", listen))
    backs, heap, n = {}, [], 0
    while True:
        wait = max(0, min(0.05, heap[0][0] - time.time())) if heap else 0.05
        for s in select.select([front, *backs.values()], [], [], wait)[0]:
            try:
                data, addr = s.recvfrom(65535)
            except OSError:
                continue
            if s is front:
                if addr not in backs:
                    b = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                    b.bind(("127.0.0.1", 0))
                    backs[addr] = b
                out, to = backs[addr], ("127.0.0.1", target)
            else:
                out, to = front, next(a for a, b in backs.items() if b is s)
            if random.random() < 0.02:
                continue
            n += 1
            heapq.heappush(heap, (time.time() + random.uniform(0.04, 0.055), n, out, to, data))
        while heap and heap[0][0] <= time.time():
            _, _, out, to, data = heapq.heappop(heap)
            out.sendto(data, to)
