#!/usr/bin/env python3
"""Regenerate app/assets/data/map_states.json from scripts/map2.json.

Groups pack.cells by cell.state (skipping state 0, "Neutrals"), then merges
each state's Voronoi cells into boundary polygons via edge cancellation:
every directed edge shared by two cells of the same state appears once in
each direction and cancels out; the surviving edges are chained into closed
loops. Coordinates are in the map's pixel space (viewBox 0 0 1648 814).

Run from the repo root: python3 scripts/generate_map_states.py
"""
import json
from collections import defaultdict

with open("scripts/map2.json") as f:
    pack = json.load(f)["pack"]

cells = pack["cells"]
vertices = pack["vertices"]
states = pack["states"]

by_state = defaultdict(list)
for cell in cells:
    if cell.get("state"):
        by_state[cell["state"]].append(cell)

def boundary_loops(state_cells):
    edges = set()
    for cell in state_cells:
        v = cell["v"]
        for a, b in zip(v, v[1:] + v[:1]):
            if (b, a) in edges:
                edges.remove((b, a))
            else:
                edges.add((a, b))

    nexts = defaultdict(list)
    for a, b in edges:
        nexts[a].append(b)

    loops = []
    while edges:
        start, cur = next(iter(edges))
        edges.remove((start, cur))
        nexts[start].remove(cur)
        loop = [start]
        while cur != start:
            loop.append(cur)
            nxt = nexts[cur].pop()
            edges.remove((cur, nxt))
            cur = nxt
        loops.append([vertices[i]["p"] for i in loop])
    return loops

out = []
for state in states:
    i = state["i"]
    if not i or state.get("removed") or i not in by_state:
        continue
    out.append({
        "id": i,
        "name": state["name"],
        "fullName": state["fullName"],
        "formName": state["formName"],
        "color": state["color"],
        "polygons": boundary_loops(by_state[i]),
    })

with open("app/assets/data/map_states.json", "w") as f:
    json.dump(out, f)

for s in out:
    pts = sum(len(p) for p in s["polygons"])
    print(f"{s['id']}: {s['name']} — {len(s['polygons'])} loop(s), {pts} points")
