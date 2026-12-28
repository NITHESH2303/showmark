"""From real use: "Quit calculator" was heard as "Quick calculator", a new tab
was not opened in Ulaa, and a page was read without scrolling."""

import asyncio

import pytest
from brain_host import as_brain_host
from test_direct_act_confirm import app_client
from test_background_recovery import planner
from test_server import client, frame, send, until

from freefall import instant
from freefall.brain.prompt import BACKGROUND_HINT

RUNNING = {"calculator": "Calculator", "notes": "Notes"}


def match(text, platform="macos", **kw):
    return instant.match(
        text, platform=platform, running=lambda n: RUNNING.get(n.lower()), installed=lambda n: n.lower() == "textedit", **kw
    )


@pytest.mark.parametrize(
    "text", ["Quit calculator.", "quit the calculator", "Quick calculator.", "Quit the calculator app", "close Calculator", "exit calculator", "Fit calculator.", "Quite calculator", "Quid calculator.", "Quint calculator"]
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
    assert '"the speech"' in BACKGROUND_HINT  # how "this page" was heard
    assert "Google Docs" in BACKGROUND_HINT and "drive.google.com/drive/search?q=" in BACKGROUND_HINT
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


@pytest.mark.parametrize(
    "wanted, front, request_text, other",
    [
        ("Safari", "Ulaa", "open Google Docs and search for resume", True),
        ("Google Chrome", "Microsoft Edge", "open Google Docs", True),  # "Google" names no browser
        ("Safari", "Ulaa", "open example.com in Safari", False),
        ("Google Chrome", "Ulaa", "use chrome for this", False),
        ("Edge", "Microsoft Edge", "open Google Docs", False),  # the same browser
        ("Safari", "Finder", "open Google Docs", False),  # no browser in front
        ("Safari", None, "open Google Docs", False),
        ("Notes", "Ulaa", "open my list", False),
    ],
)
def test_another_browser_is_opened_only_when_named(wanted, front, request_text, other):
    assert instant.is_other_browser(wanted, front, request_text) is other


def test_a_request_stays_in_the_browser_in_front(monkeypatch):
    as_brain_host(monkeypatch, "macos")
    seen, lines = [], []
    planner(monkeypatch, [['open "Safari"'], ['open "https://docs.google.com"', 'done "opened Google Docs"']], seen)

    async def request(key, kind, timeout, *, cmds):
        lines.append(cmds[0]["line"])
        return {"ok": True}

    async def run():
        async with client("background", platform="macos") as (_, s):
            s.cfg.provider = "openrouter:test/planner"
            s.cfg.app_response_timeout_s = 0.01
            s.state["frontmost_app"] = "Ulaa"
            monkeypatch.setattr(s, "request", request)
            await s.brain(planning=True).run("open Google Docs")

    asyncio.run(run())
    assert 'open "Safari"' not in lines and 'open "https://docs.google.com"' in lines
    assert "already using" in seen[1][1]


# From real use: "open Warp terminal" was heard as "Wap Tunnel", no app had that
# name, and the model searched the web for it. The app is called "Warp".
APPS = ["Warp", "Notes", "Google Chrome", "Calculator", "Motrix", "TextEdit", "Phone"]


@pytest.mark.parametrize("heard", ["Wap Tunnel", "wrap terminal", "Warp terminal", "warp"])
def test_similar_apps_finds_a_misheard_name(heard):
    assert instant.similar_apps(heard, APPS)[0] == "Warp"


def test_similar_apps_names_only_close_ones():
    assert "Notes" in instant.similar_apps("ones", APPS)
    assert instant.similar_apps("Excalidraw", APPS) == []
    assert instant.similar_apps("the", APPS) == [] and instant.similar_apps("", APPS) == []


@pytest.mark.parametrize(
    ("text", "opens"),
    [
        ("open Warp terminal", "Warp"),
        ("Open wrap terminal.", "Warp"),
        ("open chrome browser", "Google Chrome"),
        ("open Wap Tunnel", "Wap Tunnel"),  # not sure enough to choose for the user
        ("open terminal", "terminal"),
        ("open Notes", "Notes"),
        ("open Nonexistent", "Nonexistent"),
    ],
)
def test_open_drops_the_word_that_says_what_the_app_is(text, opens):
    assert instant.match(text, platform="macos", app="Notes", apps=lambda: APPS).text == opens


@pytest.mark.parametrize(
    ("name", "apps", "meant"),
    [
        ("photo editor", ["Photos", "Photo Booth", "Warp"], "photo editor"),
        ("photo editor", ["Photo Booth", "Warp"], "photo editor"),  # one word of its name is not its name
        ("Warp terminal", ["Photos", "Photo Booth", "Warp"], "Warp"),
        ("slack desktop", ["Slack", "Notes"], "Slack"),
        ("chrome browser", ["Google Chrome", "Chrome Remote Desktop"], "Google Chrome"),  # its maker's name is left out
    ],
)
def test_only_an_app_whose_whole_name_was_said_opens_by_itself(name, apps, meant):
    assert instant.app_without_kind(name, apps) == meant


def test_an_app_that_was_not_found_is_never_searched_for_on_the_web(monkeypatch):
    as_brain_host(monkeypatch, "macos")
    monkeypatch.setattr("freefall.instant.installed_apps", lambda: APPS)
    seen = []
    planner(monkeypatch, [['open "Wap Tunnel"'], ['open "Warp"', 'done "opened Warp"']], seen)

    async def run():
        async with client("background", platform="macos") as (ws, s):
            s.cfg.provider = "openrouter:test/planner"
            await send(ws, "input.text.append", text="open Wap Tunnel and look for any peers")
            c = (await until(ws, "computer.commands"))["cmds"][0]
            await send(ws, "computer.command.results", results=[dict(cmd_id=c["cmd_id"], at=1, ok=False, error="open_not_found")])
            assert (await until(ws, "computer.commands"))["cmds"][0]["line"] == 'open "Warp"'

    asyncio.run(run())
    told = seen[1][1]
    assert '"Warp"' in told and "misheard" in told and "Do not search the web" in told
    assert "Motrix" not in told  # only similar names leave the Mac
