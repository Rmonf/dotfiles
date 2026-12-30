#!/usr/bin/env python3
"""Pick three accent colors from an album cover: cover-palette.py FILE|HTTP_URL

Prints {"mode", "p", "t", "s"} as JSON, or nothing if the cover has no usable pixels.
"""
import colorsys, json, math, signal, subprocess, sys

# Raising inside subprocess.run also kills the curl or ffmpeg it is waiting for
signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))

path = sys.argv[1]
cover = None
if path.startswith(('http://', 'https://')):
    cover = subprocess.run(['curl', '-fsSL', '--max-time', '4', path], check=True, stdout=subprocess.PIPE).stdout
    path = 'pipe:0'
raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-vf', 'scale=24:24:flags=area', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
                     check=True, input=cover, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
n = len(raw) // 3
valid = 0; chroma_pix = []; nr = ng = nb = nw = 0.0
for i in range(0, n * 3, 3):
    r, g, b = raw[i]/255.0, raw[i+1]/255.0, raw[i+2]/255.0
    mx, mn = max(r, g, b), min(r, g, b)
    if mx < 0.08: continue
    valid += 1
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    ch = mx - mn
    if 0.12 <= l <= 0.88:
        w = 1.0 - abs(l - 0.5)
        nr += r*w; ng += g*w; nb += b*w; nw += w
    if ch >= 0.10 and s >= 0.16 and 0.08 <= l <= 0.92:
        chroma_pix.append((h, s, l, ch))
if valid == 0: sys.exit(0)
def hls_hex(h, l, s):
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return f'#{int(round(r*255)):02x}{int(round(g*255)):02x}{int(round(b*255)):02x}'
if nw > 0:
    ah, al, asat = colorsys.rgb_to_hls(nr/nw, ng/nw, nb/nw)
    tint_s = min(0.12, asat * 0.85)
else:
    ah, tint_s = 0.60, 0.03
ratio = len(chroma_pix) / valid
if ratio < 0.04 or len(chroma_pix) < 6:
    print(json.dumps({'mode':'mono','p':hls_hex(ah,0.78,tint_s),'t':hls_hex(ah,0.54,min(0.14,tint_s*1.15)),'s':hls_hex(ah,0.66,tint_s)}))
    sys.exit(0)
B = 36
bw=[0.0]*B; bsin=[0.0]*B; bcos=[0.0]*B; bs=[0.0]*B; bl=[0.0]*B
for h, s, l, ch in chroma_pix:
    w = (0.35 + ch * 1.65) * (1.0 - 0.55 * abs(l - 0.5))
    k = int(h * B) % B; a = h * 2.0 * math.pi
    bw[k] += w; bsin[k] += math.sin(a)*w; bcos[k] += math.cos(a)*w; bs[k] += s*w; bl[k] += l*w
sm = [0.25*bw[(i-1)%B] + 0.5*bw[i] + 0.25*bw[(i+1)%B] for i in range(B)]
tot = sum(bw) or 1.0
clusters = []; used = [False]*B
for _ in range(3):
    bi = -1; bv = 0.0
    for i in range(B):
        if not used[i] and sm[i] > bv: bv = sm[i]; bi = i
    if bi < 0 or bv <= 0.0: break
    cw = csin = ccos = cs = cl = 0.0
    for d in range(-2, 3):
        j = (bi + d) % B; cw += bw[j]; csin += bsin[j]; ccos += bcos[j]; cs += bs[j]; cl += bl[j]
    if cw <= 0: break
    chue = (math.atan2(csin, ccos) / (2.0 * math.pi)) % 1.0
    clusters.append((chue, cs/cw, cl/cw, cw/tot))
    for d in range(-4, 5): used[(bi + d) % B] = True
c1 = clusters[0]
def hmid(a, b):
    ax, ay = math.cos(a*2*math.pi), math.sin(a*2*math.pi)
    bx, by = math.cos(b*2*math.pi), math.sin(b*2*math.pi)
    if abs(ax+bx) < 1e-4 and abs(ay+by) < 1e-4: return (a + 0.25) % 1.0
    return (math.atan2(ay+by, ax+bx) / (2*math.pi)) % 1.0
if ratio < 0.14 and (len(clusters) < 2 or clusters[1][3] < 0.20):
    mode = 'accent'
    p = hls_hex(c1[0], 0.60, c1[1])
    t = hls_hex(ah, 0.70, min(0.12, tint_s + 0.03))
    s = hls_hex(c1[0], 0.66, max(0.35, c1[1] * 0.65))
elif len(clusters) < 2 or clusters[1][3] < 0.12:
    mode = 'single'
    p = hls_hex(c1[0], 0.60, c1[1])
    t = hls_hex(c1[0] + 0.06, 0.66, min(0.92, c1[1] * 1.05))
    s = hls_hex(c1[0] - 0.05, 0.64, max(0.45, c1[1] * 0.92))
else:
    mode = 'multi'
    c2 = clusters[1]
    p = hls_hex(c1[0], 0.60, c1[1])
    t = hls_hex(c2[0], 0.64, c2[1])
    if len(clusters) >= 3 and clusters[2][3] >= 0.10:
        c3 = clusters[2]; s = hls_hex(c3[0], 0.66, c3[1])
    else:
        s = hls_hex(hmid(c1[0], c2[0]), 0.66, (c1[1] + c2[1]) * 0.5)
print(json.dumps({'mode':mode,'p':p,'t':t,'s':s}))
