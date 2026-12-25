import sys, re, collections
rows = collections.OrderedDict()
for path in sys.argv[1:]:
    for l in open(path):
        m = re.match(r"(.{4,17}?)\s*(player|alone\s*) seed (\d+):(.*)first food", l)
        if not m: continue
        key = m.group(1).strip() + " " + m.group(2).strip()
        pts = {int(a): int(b) for a, b in re.findall(r"(\d+):(\d+)\(", m.group(4))}
        c = re.search(r"crowded (\d+)%", l); rows.setdefault(key, []).append((pts, int(c.group(1)) if c else 0))
for k, v in rows.items():
    ts = sorted(v[0][0]); mean = lambda t: sum(p[t] for p, _ in v) / len(v)
    sd = lambda t: (sum((p[t] - mean(t)) ** 2 for p, _ in v) / max(len(v) - 1, 1)) ** 0.5
    print(f"{k:26s} n={len(v)} " + "  ".join(f"{t} min: {mean(t):5.1f} (sd {sd(t):4.1f})" for t in ts) + f"  crowded {sum(c for _, c in v) / len(v):.0f}%")
