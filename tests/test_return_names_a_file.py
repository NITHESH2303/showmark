"""Return in Finder's and TextEdit's one-line fields names a file: it runs
without asking. Everywhere else, and in any field that reads like a chat, a
server or a risky dialog, it asks as before."""

import asyncio

import pytest
from brain_host import as_brain_host

from freefall.commands import parse_line
from freefall.decide.fake import FakeDecider
from freefall.safety.gate import SafetyGate

FINDER, TEXTEDIT = "com.apple.finder", "com.apple.TextEdit"


@pytest.fixture(autouse=True)
def _mac(monkeypatch):
    as_brain_host(monkeypatch, "macos")


def verdict(app, line="press return", **field):
    gate = SafetyGate(FakeDecider({"risk": 0}), live=True, confirmations=True, mode="mutating", platform="macos")
    cmd = parse_line(line, width=1600, height=900)
    targets = [{"role": "AXTextField", **field}] if field else []
    return asyncio.run(gate.assess(cmd, None, "Task: tidy up", app=app, targets=targets)).action


@pytest.mark.parametrize(
    "app, field",
    [(FINDER, {"title": "untitled folder"}), (TEXTEDIT, {"title": "Save As:", "dialog": "Save"})],
)
def test_naming_a_file_does_not_ask(app, field):
    assert verdict(app, **field) == "allow"


@pytest.mark.parametrize(
    "app, field",
    [
        ("com.apple.mail", {"title": "untitled folder"}),
        ("com.apple.Safari", {"title": "untitled folder"}),
        (None, {"title": "untitled folder"}),
        (FINDER, {"title": "Server Address:", "dialog": "Connect to Server"}),
        (FINDER, {"title": "Message"}),
        (FINDER, {"title": "Name", "dialog": "Delete these items?"}),
        (FINDER, {"title": "Name", "role": "AXTextArea"}),
        (FINDER, {}),
    ],
)
def test_everything_else_still_asks(app, field):
    assert verdict(app, **field) == "confirm"


def test_a_send_shortcut_still_asks():
    assert verdict(FINDER, "press cmd+return", title="untitled folder") == "confirm"
