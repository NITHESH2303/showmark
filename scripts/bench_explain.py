"""Run the Explain practice questions against an on-device Ollama vision model.

Creates synthetic screenshots in memory and records overlay commands without
reading the real display or posting input. Web results are fixed RFC fixtures.
"""

import argparse
import asyncio
import io
import json
import re
import time
from pathlib import Path
from typing import NamedTuple

from PIL import Image, ImageDraw, ImageFont

from freefall.act.events import HeldState
from freefall.act.executor import ExecResult
from freefall.brain.loop import Brain, BrainConfig
from freefall.capture.ring import FrameRing
from freefall.clock import SessionClock
from freefall.config import Config
from freefall.providers import get_provider
from freefall.safety.gate import SafetyGate
from freefall.safety.killswitch import KillSwitch
from freefall.types import Frame

ROOT = Path(__file__).resolve().parents[1]
SEARCH_FIXTURES = {
    "429": ("Rate limiting. The client has sent too many requests. Retry-After can give the wait time.", "6585", "4"),
    "304": ("A conditional request found no modification. Use the cached representation.", "9110", "15.4.5"),
    "503": (
        "The service temporarily cannot handle the request, such as during overload or maintenance.",
        "9110",
        "15.6.4",
    ),
    "410": ("The resource is no longer available and the loss is likely permanent.", "9110", "15.5.11"),
    "409": (
        "The request conflicts with the resource's current state. Resolve the conflict and retry.",
        "9110",
        "15.5.10",
    ),
}


class FixtureHit(NamedTuple):
    title: str
    url: str
    snippet: str


class FixtureSearch:
    name = "fixture"

    def __init__(self):
        self.queries = []

    async def search(self, query, limit=5):
        self.queries.append(query)
        match = re.search(r"\b(429|304|503|410|409)\b", query)
        if not match:
            return []
        snippet, rfc, section = SEARCH_FIXTURES[match[1]]
        return [FixtureHit(f"RFC {rfc}", f"https://www.rfc-editor.org/rfc/rfc{rfc}.html#section-{section}", snippet)]


class Recorder:
    def __init__(self):
        self.held = HeldState()
        self.commands = []
        self.start = time.monotonic()

    async def execute(self, command, frame):
        self.commands.append(
            {"verb": command.verb, "line": command.raw, "time": round(time.monotonic() - self.start, 3)}
        )
        return ExecResult(command)

    def release_all(self):
        return []


def practice_frame(screen, clock):
    img = Image.new("RGB", (704, 448), "#eff3f7")
    draw = ImageDraw.Draw(img)
    font_path = "/System/Library/Fonts/Supplemental/Arial.ttf"
    body = ImageFont.truetype(font_path, 24)
    header = ImageFont.truetype(font_path, 32)
    name = screen.removesuffix(" crop")
    draw.rounded_rectangle((22, 20, 682, 428), radius=16, fill="white", outline="#c5d0df", width=2)
    draw.text((46, 45), name, font=header, fill="#15243a")
    draw.line((46, 98, 658, 98), fill="#d4dde8", width=2)

    def label(x, y, text, color="#15243a"):
        draw.text((x, y), text, fill=color, font=body)

    def button(x, y, title):
        width = round(body.getlength(title)) + 34
        draw.rounded_rectangle((x, y, x + width, y + 42), radius=8, fill="#1754a1")
        label(x + 17, y + 7, title, "white")

    if name == "Settings":
        label(48, 139, "Appearance")
        button(350, 128, "Light / Dark")
        label(48, 216, "Accent color")
        label(350, 216, "Teal", "#147c79")
        label(48, 294, "Text size")
        label(350, 294, "Standard")
    elif name == "Spreadsheet":
        label(48, 123, "Day")
        label(300, 123, "Packages shipped")
        for i, (day, count) in enumerate([("Monday", 15), ("Tuesday", 12), ("Wednesday", 19)]):
            y = 174 + 53 * i
            draw.rectangle((44, y - 8, 656, y + 26), fill="#edf4fd" if i % 2 == 0 else "#f6f8fb")
            label(54, y, day)
            label(307, y, str(count))
        button(505, 338, "Export CSV")
    elif name == "Status":
        label(48, 146, "All systems operational", "#13734b")
        button(48, 262, "Subscribe")
        draw.rounded_rectangle((48, 198, 389, 229), radius=6, fill="#c8ced7")
    elif name == "Code":
        label(48, 143, "1   if packages > 3")
        label(48, 204, '2       print("Ready")')
        label(48, 299, "SyntaxError: expected ':'", "#b62335")
    elif name == "Chart":
        label(46, 115, "Sign-ups by month")
        for i, (month, count) in enumerate([("Jan", 9), ("Feb", 17), ("Mar", 13), ("Apr", 28)]):
            x = 66 + 148 * i
            top = 360 - 5 * count
            draw.rectangle((x, top, x + 88, 360), fill="#447cc1")
            label(x + 18, top - 34, str(count))
            label(x + 14, 372, month)
    else:
        label(48, 146, "Response status: " + name)
        label(48, 241, "Workspace: Project Orchid-731")

    crops = {"Settings": (37, 191, 419, 252), "Spreadsheet": (37, 259, 488, 312), "Status": (37, 126, 428, 234)}
    if screen.endswith(" crop"):
        img = img.crop(crops[name]).resize((680, 195))
    data = io.BytesIO()
    img.save(data, "JPEG", quality=90)
    return Frame(data.getvalue(), img.width, img.height, clock.now(), seq=1)


async def run_case(provider, row, use_search, n):
    key, screen, question, _ = row
    clock = SessionClock()
    ring = FrameRing(3)
    ring.push(practice_frame(screen, clock), seq=1)
    recorder = Recorder()
    brain = Brain(
        provider=provider,
        decider=None,
        ring=ring,
        executor=recorder,
        gate=SafetyGate(None, platform="macos"),
        killswitch=KillSwitch(),
        clock=clock,
        printer=lambda _: None,
        config=BrainConfig(guide=True, max_turns=3, max_tokens=280, max_seconds=60, draw=True, platform="macos"),
    )
    search = FixtureSearch()
    if use_search:
        brain.search = search
    run = await brain.run(question)
    result = {
        "id": key,
        "attempt": n,
        "screen": screen,
        "status": run.status,
        "answer": brain.said,
        "commands": recorder.commands,
        "searches": search.queries,
        "error": run.error,
    }
    print(json.dumps(result, ensure_ascii=False), flush=True)


async def main(args):
    cases = []
    for line in (ROOT / "docs/results/explain-questions.md").read_text().splitlines():
        row = [cell.strip() for cell in line.strip("|").split("|")]
        if len(row) == 4 and row[0].isdigit():
            cases.append(row)
    if args.baseline:
        cases = cases[:5]
    if args.only:
        cases = [row for row in cases if row[0] in args.only]
    provider = get_provider(f"ollama:{args.model}", Config())
    for attempt in range(1, args.repeats + 1):
        for row in cases:
            await run_case(provider, row, not args.baseline, attempt)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", default="qwen3-vl:4b-instruct")
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--baseline", action="store_true")
    parser.add_argument("--only", nargs="+", metavar="ID")
    asyncio.run(main(parser.parse_args()))
