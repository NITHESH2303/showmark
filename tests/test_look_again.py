"""A line that would ask only because the target was not seen is skipped once:
nothing asked, nothing sent, and the planner looks at a new picture. The second
time in a task it asks as before. No model calls and no OS input."""

import asyncio

import brain_host
import pytest

from freefall.brain.loop import TABLE_OLD, TABLE_UNREAD, UNNAMED_POINT, can_look_again
from freefall.providers.fake import FakeProvider
from freefall.safety.gate import DELETE_REASON, Verdict

from test_unnamed_click_asks import _brain, _downs, _table

TASK = "Open the reports folder"
BUTTON = dict(n=18, role="AXButton", title="Reports", x=300, y=340, w=60, h=20)
BLIND = 'click 900 700\ndone "ok"\n'


@pytest.fixture(autouse=True)
def _mac_brain(monkeypatch):
    brain_host.as_brain_host(monkeypatch, "macos")


def _run(*turns, task=TASK):
    brain, backend, asked = _brain("", elements=_table(BUTTON))
    brain.provider = FakeProvider(script=list(turns), chunk=5)
    brain.cfg.max_turns = len(turns)
    asyncio.run(brain.run(task))
    return brain, backend, asked


def test_an_unseen_target_looks_again_once_before_asking():
    _, backend, asked = _run(BLIND, 'click 330 350\ndone "ok"\n')
    assert asked == []
    assert _downs(backend) == 1  # turn 1 sent nothing, turn 2 clicked the named button


def test_the_rest_of_the_skipped_turn_is_not_sent():
    _, backend, asked = _run('click 900 700\nclick 330 350\n')
    assert asked == []
    assert backend.posted == []


def test_the_second_unseen_target_asks():
    _, backend, asked = _run(BLIND, BLIND)
    assert [line for line, _ in asked] == ["click 900 700"]
    assert _downs(backend) == 0


@pytest.mark.parametrize(
    "line, task",
    [
        ("click 900 700", "Pay the electricity bill"),
        ("press delete", TASK),
    ],
    ids=["payment", "delete-with-unknown-focus"],
)
def test_a_payment_or_delete_asks_the_first_time(line, task):
    _, backend, asked = _run(f"{line}\n", task=task)
    assert len(asked) == 1
    assert backend.posted == []


@pytest.mark.parametrize(
    "reason, force, can",
    [
        ("the focused element is unknown", False, True),
        ("always asks: the focused element is unknown", True, True),
        (f"always asks: {UNNAMED_POINT}", True, True),
        (f"always asks: {TABLE_UNREAD}", True, True),
        (f"always asks: {TABLE_OLD}", True, True),
        ("no element table: this click may press Send, Submit or Pay", False, True),
        ("no table element at this point: this click may press Send, Submit or Pay", False, True),
        # a paying task, a delete, a password field, a send
        ("no element table: this click may press Send, Submit or Pay", True, False),
        (f"the focused element is unknown, {DELETE_REASON}", False, False),
        (f"always asks: credentials; {UNNAMED_POINT}", True, False),
        ("the focused element is the Message field, where Return may send", False, False),
        ("risk 1.00 >= 0.6", False, False),
    ],
)
def test_only_an_unseen_target_can_wait(reason, force, can):
    assert can_look_again(Verdict("confirm", reason, force=force)) is can
