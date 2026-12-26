"""The approval box asks "Quit Calculator?" instead of showing `press cmd+q`:
the engine says which lines quit an app or close a window (Mac only)."""

import asyncio

import pytest
from test_direct_act_confirm import drive
from test_server import send, until


@pytest.mark.parametrize(
    "line, action",
    [("press cmd+q", "quit"), ("press cmd+w", "close"), ("press cmd+shift+q", None), ("press cmd+delete", None)],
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
