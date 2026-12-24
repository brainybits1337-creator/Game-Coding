"""Reads the figures, clothes and weights of MakeHuman 1.1 (the folder "data" of its installation)."""
import json
from pathlib import Path

import numpy as np

BODY = 13380  # The vertices after these are helpers for clothes.


class Garment:
    """Something that is worn. Every vertex hangs on three vertices of the body."""

    def __init__(self, folder, name, file=None):
        path = folder / name
        lines = [line for line in (path / f"{file or path.name}.mhclo").read_text().splitlines()
                 if line.strip() and not line.startswith("#")]
        mesh = np.load(path / f"{file or path.name}.npz")
        self.faces = mesh["fvert"].astype(int)
        self.uv_faces = mesh["fuvs"].astype(int)
        self.uv = mesh["texco"].astype(float)
        count = len(mesh["coord"])
        self.refs = np.zeros((count, 3), int)
        self.weights = np.zeros((count, 3))
        self.offsets = np.zeros((count, 3))
        self.scales = []
        self.covers = set()
        part, row = "", 0
        for line in lines:
            words = line.split()
            if words[0] in ("x_scale", "y_scale", "z_scale"):
                self.scales.append((words[0][0], int(words[1]), int(words[2]), float(words[3])))
            elif words[0] == "verts":
                part = "verts"
            elif words[0] == "delete_verts":
                part = "delete"
            elif words[0][0].isalpha():
                continue
            elif part == "verts" and row < count:
                if len(words) == 1:
                    self.refs[row] = int(words[0])
                    self.weights[row] = (1, 0, 0)
                else:
                    self.refs[row] = [int(w) for w in words[:3]]
                    self.weights[row] = [float(w) for w in words[3:6]]
                    self.offsets[row] = [float(w) for w in words[6:9]]
                row += 1
            elif part == "delete":
                numbers = " ".join(words).replace(" - ", "-").split()
                for number in numbers:
                    first, _, last = number.partition("-")
                    self.covers.update(range(int(first), int(last or first) + 1))
        assert row == count, (name, row, count)
        self.scales.sort()

    def fit(self, points):
        scale = [abs(points[a]["xyz".index(axis)] - points[b]["xyz".index(axis)]) / size
                 for axis, a, b, size in self.scales] or [1, 1, 1]
        return (points[self.refs] * self.weights[:, :, None]).sum(1) + self.offsets * scale


class Library:
    def __init__(self, folder):
        self.folder = Path(folder)
        mesh = np.load(self.folder / "3dobjs/base.npz")
        self.points = mesh["coord"].astype(float)
        self.faces = mesh["fvert"].astype(int)
        self.uv_faces = mesh["fuvs"].astype(int)
        self.uv = mesh["texco"].astype(float)
        self.targets = np.load(self.folder / "targets.npz")
        self.names = [name[8:-6] for name in self.targets.files if name.endswith(".index")]

    def target(self, name):
        """The changes of one slider as an array for all vertices."""
        change = np.zeros_like(self.points)
        change[self.targets[f"targets/{name}.index"]] = self.targets[f"targets/{name}.vector"] * 0.001
        return change

    def macro(self, sex, age="young", muscle="average", weight="average", race="caucasian"):
        """A whole body."""
        return self.points + self.target(f"macrodetails/{race}-{sex}-{age}") \
            + self.target(f"macrodetails/universal-{sex}-{age}-{muscle}muscle-{weight}weight")

    def skeleton(self):
        """Bones in an order in which parents come first: name, parent, vertices around its joint, end vertices."""
        rig = json.loads((self.folder / "rigs/game_engine.mhskel").read_text())
        bones, left = [], dict(rig["bones"])
        while left:
            for name in list(left):
                bone = left[name]
                if bone["parent"] is None or bone["parent"] in [b[0] for b in bones]:
                    bones.append((name, bone["parent"], rig["joints"][bone["head"]], rig["joints"][bone["tail"]], bone["reference"]))
                    del left[name]
        # Eyes that look around and blink come from the big skeleton.
        rig = json.loads((self.folder / "rigs/default.mhskel").read_text())
        for title, name in (("eye", "eye"), ("lid", "orbicularis03")):
            for side in "LR":
                bone = rig["bones"][f"{name}.{side}"]
                bones.append((f"{title}_{side.lower()}", "head", rig["joints"][bone["head"]], rig["joints"][bone["tail"]], [f"{name}.{side}"]))
        return bones

    def weights(self, bones):
        """How much every vertex follows every bone."""
        source = json.loads((self.folder / "rigs/default_weights.mhw").read_text())["weights"]
        parents = {name: bone["parent"] for name, bone in json.loads((self.folder / "rigs/default.mhskel").read_text())["bones"].items()}
        columns = {old: column for column, bone in enumerate(bones) for old in bone[4] or []}
        table = np.zeros((len(self.points), len(bones)))
        for old, entries in source.items():
            # The big skeleton has more bones, for example in the face. They follow the next bone that is left.
            while old not in columns:
                old = parents[old]
            for vertex, weight in entries:
                table[int(vertex), columns[old]] += weight
        return table / np.maximum(table.sum(1, keepdims=True), 1e-9)
