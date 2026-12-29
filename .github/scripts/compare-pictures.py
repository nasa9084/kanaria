#!/usr/bin/env python3
"""Which pictures of the keyboard a PR changed (KeyboardPictureTests took them, and test.yml keeps them as artifacts named
after the tree of the commit they show).

Writes picture-diff.html, with each changed picture before and after, and comment.md to the folder given, and prints
changed=<how many> for $GITHUB_OUTPUT. changed is empty when there was nothing to compare.

Environment: GH_TOKEN, REPO (owner/name), BASE (the commit on main the PR is merged into), TREE (the tree that was tested)
Needs python3-pil and python3-numpy
"""
import base64
import html
import io
import json
import os
import subprocess
import sys
import zipfile

import numpy
from PIL import Image

# As in SettingEffectTests: drawing the same thing twice may differ by a little
TOLERANCE = 8
FEW = 20


def api(path):
    return subprocess.run(["gh", "api", f"repos/{os.environ['REPO']}/{path}"], capture_output=True, check=True).stdout


def pictures_of(tree):
    """{name: PNG} and the iOS that drew them, or None. Those from a fork do not count: its tests could have been changed"""
    found = json.loads(api(f"actions/artifacts?name=pictures-{tree}&per_page=100"))["artifacts"]
    for artifact in sorted(found, key=lambda artifact: artifact["created_at"], reverse=True):
        run = artifact["workflow_run"]
        if artifact["expired"] or run["head_repository_id"] != run["repository_id"]:
            continue
        with zipfile.ZipFile(io.BytesIO(api(f"actions/artifacts/{artifact['id']}/zip"))) as archive:
            index = json.loads(archive.read("index.json"))
            return {picture["name"]: archive.read(picture["file"]) for picture in index["pictures"]}, index["system"]
    return None


def baseline():
    """The pictures of main: of the commit the PR is merged into, or of the last one before it that has any"""
    for commit in json.loads(api(f"commits?sha={os.environ['BASE']}&per_page=50")):
        found = pictures_of(commit["commit"]["tree"]["sha"])
        if found:
            return *found, commit["sha"]
    return None


def difference(before, after):
    """The picture after, faded, with what changed in red. None if they look the same"""
    if before == after:
        return None
    old, new = (Image.open(io.BytesIO(png)).convert("RGB") for png in (before, after))
    if old.size == new.size:
        changed = numpy.abs(numpy.asarray(old, dtype=numpy.int16) - numpy.asarray(new, dtype=numpy.int16)) > TOLERANCE
        if changed.sum() <= FEW:
            return None
        marked = (255 - (255 - numpy.asarray(new, dtype=numpy.float32)) * 0.3).astype(numpy.uint8)
        marked[changed.any(axis=2)] = (255, 0, 0)
        new = Image.fromarray(marked)
    out = io.BytesIO()
    new.save(out, "PNG", optimize=True)
    return out.getvalue()


def figure(title, png):
    data = base64.b64encode(png).decode()
    return f'<figure><figcaption>{title}</figcaption><img alt="{title}" src="data:image/png;base64,{data}"></figure>'


PAGE = """<!DOCTYPE html>
<html lang="ja"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>キーボードの見た目の差分</title><style>
body { font: 15px system-ui, sans-serif; margin: 16px; background: #8e8e93; color: #000 }
h1 { font-size: 20px } h2 { font-size: 16px; margin: 32px 0 8px }
div { display: flex; flex-wrap: wrap; gap: 12px }
figure { margin: 0; flex: 0 1 390px } figcaption { font-size: 13px } img { width: 100%; display: block }
</style></head><body>
"""


def main(folder):
    after = pictures_of(os.environ["TREE"])
    if after is None:
        return report(folder, None, "このPRの画像がない")
    before = baseline()
    if before is None:
        return report(folder, None, "比べるmainの画像がない")
    (new, new_system), (old, old_system, commit) = after, before
    if new_system != old_system:
        return report(folder, None, f"iOSが{old_system}から{new_system}に変わったので比べない")

    sections = []
    names = []
    for name, png in new.items():
        if name not in old:
            kind, figures = "新しい画像", [figure("あと", png)]
        else:
            marked = difference(old[name], png)
            if marked is None:
                continue
            kind, figures = "", [figure("前", old[name]), figure("あと", png), figure("変わった所（赤）", marked)]
        names.append(name + (f"（{kind}）" if kind else ""))
        sections.append(f"<h2>{html.escape(names[-1])}</h2><div>{''.join(figures)}</div>")
    for name in old.keys() - new.keys():
        names.append(f"{name}（なくなった画像）")
        sections.append(f"<h2>{html.escape(names[-1])}</h2><div>{figure('前', old[name])}</div>")

    title = f"見た目が変わったキーボードの画像: {len(names)}枚（全{len(new)}枚）"
    with open(os.path.join(folder, "picture-diff.html"), "w", encoding="utf-8") as file:
        file.write(f"{PAGE}<h1>{title}</h1><p>前: main の {commit[:7]}</p>{''.join(sections)}</body></html>")
    shown = "".join(f"- {name}\n" for name in names[:20])
    if len(names) > 20:
        shown += f"- ほか{len(names) - 20}枚\n"
    report(folder, len(names), f"{title}。mainの{commit[:7]}と比べた。\n\n{shown}")


def report(folder, changed, text):
    with open(os.path.join(folder, "comment.md"), "w", encoding="utf-8") as file:
        file.write(text + "\n")
    print(f"changed={'' if changed is None else changed}")


if __name__ == "__main__":
    main(sys.argv[1])
