"""The approval box asks "Quit Calculator?" instead of showing `press cmd+q`:
the engine says which lines quit an app or close a window (Mac only)."""

import asyncio

import pytest
from test_direct_act_confirm import drive
from test_server import send, until

from freefall.safety.killswitch import KillSwitch


@pytest.mark.parametrize(
    "line, action",
    [("press cmd+q", "quit"), ("press cmd+w", "close"), ("press cmd+delete", None)],
)
def test_the_box_is_told_what_a_shortcut_does(line, action):
    async def go():
        async with drive() as (ws, s):
            work = asyncio.create_task(s.call("act", lines=[line]))
            q = await until(ws, "confirm.request")
            assert q.get("action") == action
            await send(ws, "confirm.reply", confirm_id=q["confirm_id"], approved=False)
            assert "denied" in (await work)[-1]

    asyncio.run(go())


def test_logging_out_is_refused_unless_the_request_asks_for_it():
    async def go():
        async with drive() as (_ws, s):
            out = (await asyncio.wait_for(s.call("act", lines=["press cmd+shift+q"]), 10))[-1]
            assert "log" in out.lower(), out

    asyncio.run(go())


@pytest.mark.parametrize("line, said", [("press cmd+q", "press cmd+q"), ('type "secret plan\\n"', "typing text")])
def test_a_step_nobody_approved_says_so(line, said, monkeypatch):
    """Live: the box timed out unseen and History said "failed or denied"."""
    reasons = []
    trigger = KillSwitch.trigger
    monkeypatch.setattr(KillSwitch, "trigger", lambda self, reason="", *a, **k: (reasons.append(reason), trigger(self, reason, *a, **k))[1])

    async def go():
        async with drive() as (ws, s):
            work = asyncio.create_task(s.call("act", lines=[line]))
            q = await until(ws, "confirm.request")
            await send(ws, "confirm.reply", confirm_id=q["confirm_id"], approved=False)
            await work

    asyncio.run(go())
    assert any("waited for your OK" in r and said in r for r in reasons), reasons
    assert not any("secret" in r for r in reasons)
