import socket, struct, time
import numpy as np
import mss
from PIL import Image

W, H = 480, 270
DST = ("169.254.255.255", 5000)
FPS = 30

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)

with mss.MSS() as sct:
    mon = sct.monitors[1]
    fid = 0
    pkts = 0
    bytes_sent = 0
    t_rep = time.time()
    while True:
        t0 = time.time()
        shot = np.asarray(sct.grab(mon))[:, :, :3][:, :, ::-1]
        small = np.asarray(Image.fromarray(np.ascontiguousarray(shot))
                           .resize((W, H), Image.BILINEAR))
        fid = (fid + 1) & 0xFFFF
        for row in range(H):
            payload = struct.pack(">HH", fid, row) + small[row].tobytes()
            sock.sendto(payload, DST)
            pkts += 1
            bytes_sent += len(payload)
        if time.time() - t_rep >= 1.0:
            print(f"fid={fid} pkts/s={pkts} MB/s={bytes_sent/1e6:.2f} "
                  f"fps={fid - 0 if False else ''}".rstrip(), flush=True)
            pkts = 0; bytes_sent = 0; t_rep = time.time()
        time.sleep(max(0, 1 / FPS - (time.time() - t0)))

