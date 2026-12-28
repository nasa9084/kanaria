#!/usr/bin/env python3
"""How often GitHub had no Mac for a job in the last days, and how long the jobs waited for one, as Markdown.

Environment: GH_TOKEN, REPO (owner/name), DAYS (7 unless given)
"""
import concurrent.futures
import json
import math
import os
import statistics
import subprocess
from datetime import datetime, timedelta, timezone

REPO = os.environ["REPO"]
DAYS = int(os.environ.get("DAYS") or 7)
JST = timezone(timedelta(hours=9))
# Workflows without a job on a Mac
LINUX_ONLY = {"Retry unstarted jobs", "Website", "Mac wait report"}


def api(path):
    result = subprocess.run(["gh", "api", f"repos/{REPO}/{path}"], capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


def time(text):
    return datetime.fromisoformat(text.replace("Z", "+00:00"))


def list_runs():
    """The runs day by day: GitHub lists at most 1,000 for one search"""
    runs = {}
    today = datetime.now(timezone.utc).date()
    for back in range(DAYS + 1):
        day = today - timedelta(days=back)
        for page in range(1, 11):
            found = api(f"actions/runs?created={day}&per_page=100&page={page}")["workflow_runs"]
            runs.update({run["id"]: run for run in found})
            if len(found) < 100:
                break
    return [run["id"] for run in runs.values() if run["name"] not in LINUX_ONLY]


def list_jobs(run):
    jobs = []
    for page in range(1, 11):
        found = api(f"actions/runs/{run}/jobs?filter=all&per_page=100&page={page}")["jobs"]
        jobs += found
        if len(found) < 100:
            break
    return [job for job in jobs if job["labels"] and not any("ubuntu" in label for label in job["labels"])]


def was_not_acquired(job):
    if job["conclusion"] != "cancelled" or job["steps"]:
        return False
    # A job cancelled by a newer push also has no steps
    return any("not acquired by Runner" in (note["message"] or "") for note in api(f"check-runs/{job['id']}/annotations"))


def percent(part, whole):
    return f"{part / whole:.0%}" if whole else "—"


def main():
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        jobs = [job for found in pool.map(list_jobs, list_runs()) for job in found]
        lost = dict(zip((job["id"] for job in jobs), pool.map(was_not_acquired, jobs)))

    # What was asked for, with all its attempts: one job of one run
    lines = {}
    for job in jobs:
        lines.setdefault((job["run_id"], job["name"]), []).append(job)
    waits = []
    never = 0
    for attempts in lines.values():
        started = [time(job["started_at"]) for job in attempts if job["steps"]]
        if started:
            waits.append((min(started) - min(time(job["created_at"]) for job in attempts)).total_seconds() / 60)
        elif any(lost[job["id"]] for job in attempts):
            never += 1
    waits.sort()

    total = sum(lost.values())
    print(f"## Macの割り当て（直近{DAYS}日、{REPO}）\n")
    print(f"- 割り当てられなかったジョブ: {total}件 / {len(jobs)}件（{percent(total, len(jobs))}。動かし直しも1件と数える）")
    print(f"- 最後まで始まらなかったもの: {never}件")
    if waits:
        slow = waits[math.ceil(0.9 * len(waits)) - 1]
        print(f"- 始まるまでの時間: 中央値{statistics.median(waits):.0f}分、上位10%は{slow:.0f}分以上、最長{waits[-1]:.0f}分")
        if slow > 60:
            print("\n⚠️ 上位10%が60分を超えた。2週続いたら、予備のMacを使う案を考える（QAの計画）")
    print("\n| 時間帯（日本時間） | ジョブ | 割り当てられなかった |\n| --- | --- | --- |")
    for hour in range(0, 24, 6):
        band = [job for job in jobs if time(job["created_at"]).astimezone(JST).hour // 6 * 6 == hour]
        count = sum(lost[job["id"]] for job in band)
        print(f"| {hour}〜{hour + 6}時 | {len(band)} | {count}（{percent(count, len(band))}） |")


main()
