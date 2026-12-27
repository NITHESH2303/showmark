"""From real use: "Quit calculator" was heard as "Quick calculator", a new tab
was not opened in Ulaa, and a page was read without scrolling."""

import asyncio

import pytest
from test_direct_act_confirm import app_client
from test_server import frame, send, until

from freefall import instant
from freefall.brain.prompt import BACKGROUND_HINT

RUNNING = {"calculator": "Calculator", "notes": "Notes"}


def match(text, platform="macos", **kw):
    return instant.match(
        text, platform=platform, running=lambda n: RUNNING.get(n.lower()), installed=lambda n: n.lower() == "textedit", **kw
    )


@pytest.mark.parametrize(
    "text", ["Quit calculator.", "quit the calculator", "Quick calculator.", "Quit the calculator app", "close Calculator", "exit calculator", "Fit calculator.", "Quite calculator"]
)
def test_quit_names_the_app(text):
    intent = match(text)
    assert intent.kind == "quit" and intent.text == "Calculator"
    assert instant.plan(intent, 100, 100) == ['open "Calculator"', "press cmd+q"]


@pytest.mark.parametrize(
    "text",
    ["quick note", "Quick search for shoes", "close the tab", "close this window", "quit smoking", "quit calculator and open notes"],
)
def test_other_phrases_go_to_the_model(text):
    assert match(text) is None


def test_quitting_an_app_that_is_not_open_says_so():
    with pytest.raises(instant.InstantError, match="textedit is not open"):
        instant.plan(match("quit textedit"), 100, 100)
    assert match("quick textedit") is None  # only a guess at a misheard word


def test_quit_is_only_for_the_mac():
    assert match("quit calculator", platform="windows") is None


def test_running_apps_are_read_from_process_paths():
    paths = """/System/Applications/Calculator.app/Contents/MacOS/Calculator
/Applications/Ulaa.app/Contents/Frameworks/X.framework/Helpers/Ulaa Helper.app/Contents/MacOS/Ulaa Helper
/usr/sbin/cfprefsd"""
    assert instant.running_apps(paths) == {"calculator": "Calculator"}


def test_ulaa_is_a_browser():
    assert match("open a new tab", app="Ulaa").keys == ("cmd", "t")


def test_the_model_is_told_about_browsers_pages_and_misheard_words():
    assert "app in front" in BACKGROUND_HINT
    assert 'open "https://' in BACKGROUND_HINT
    assert "scroll" in BACKGROUND_HINT and "misheard" in BACKGROUND_HINT
    assert "https://word.new" in BACKGROUND_HINT
    assert '"this page"' in BACKGROUND_HINT  # the whole page, also when they do not say "whole"


def test_the_quit_box_comes_only_after_the_app_is_chosen(monkeypatch):
    """The box names the app keys go to, so the open must have finished."""
    monkeypatch.setattr(instant, "running_app", lambda n: RUNNING.get(n.lower()))

    async def go():
        async with app_client() as (ws, s):
            await ws.send(frame())
            await s.ring.wait_first()
            await s.call("set_mode", mode="background")
            await send(ws, "input.text.append", text="Quick calculator.")
            c = (await until(ws, "computer.commands"))["cmds"][0]
            assert c["line"] == 'open "Calculator"'
            with pytest.raises(asyncio.TimeoutError):
                await asyncio.wait_for(until(ws, "confirm.request"), 0.5)
            await send(ws, "computer.command.results", results=[dict(cmd_id=c["cmd_id"], at=1, ok=True)])
            q = await until(ws, "confirm.request")
            assert q["action"] == "quit"
            await send(ws, "confirm.reply", confirm_id=q["confirm_id"], approved=True)
            c = (await until(ws, "computer.commands"))["cmds"][0]
            assert c["line"] == "press cmd+q" and c["confirmed"] is True
            await send(ws, "computer.command.results", results=[dict(cmd_id=c["cmd_id"], at=1, ok=True)])
            await until(ws, "task.updated", state="done")

    asyncio.run(go())
