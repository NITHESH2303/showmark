"""Instant commands: a small English grammar matched before any model call.

    open <app or folder>       -> open "<name>"
    scroll up|down [N]         -> scroll X Y 0 DY   (N notches of 3 lines, default 3)
    scroll down a [full] page | page down | scroll up 2 pages | half a page
                               -> scroll X Y 0 DY   (a page is 85% of the frame height)
    next tab | previous tab    -> press control+tab | press control+shift+tab
    zoom in | zoom out         -> press cmd+= | press cmd+-   (ctrl on Windows and Linux)
    find | open the find bar | go back | go forward | reload | new tab | undo
    (and Spanish: buscar en esta página, atrás, adelante, recargar, nueva pestaña, deshacer)
                               -> press cmd+f | cmd+[ | cmd+] | cmd+r | cmd+t | cmd+z
                                  (ctrl+f, alt+left, alt+right, ctrl+r, ctrl+t, ctrl+z off macOS)
                                  all but undo only in a known browser (is_browser)
    quit | exit | close <app>  -> open "<app>" (so keys go to it), then press cmd+q, which asks.
                                  Mac only, and only an app that is running; "quick <app>",
                                  "quite" and "fit" too: dictation hears "quit" as those
    press <key chord>          -> press <chord>
    click | double click | right click   -> at the pointer
    type <text>                -> type "<text>"
    again | a little more      -> within 15 s of a scroll: the same scroll
                                  (a little more: half of it)
    another page | one more page -> the same scroll again within 15 s, else one page down
    press | click <name>       -> press #N, only for the one control of that name
                                  in the target app's element table (button_name,
                                  named_control; the session checks the rest)

A match becomes ordinary command lines. The session runs them through the
safety gate and its mode (dry-run, background, drive) exactly like lines a
model wrote. Anything else, including a phrase that only looks like one of
these ("open the settings and turn on dark mode", "type a reply to Anna"),
returns None and goes to the model as before. No model, network or key is
needed for a match.
"""

from __future__ import annotations

import math
import os
import re
import subprocess
import unicodedata
from collections.abc import Callable
from dataclasses import dataclass
from difflib import SequenceMatcher
from pathlib import Path

from .act.keys import parse_combo
from .platforms import resolve_platform
from .commands import MAX_TYPE_CHARS, element_name, quote
from .elements import SECURE_ROLES
from .commands import MAX_OPEN_CHARS as MAX_LINK_CHARS
from .open_links import instant_link, link_error

REPEAT_WINDOW_S = 15.0
NOTCH_PX = 120  # one scroll notch: 3 lines of 40 px in screenshot space
DEFAULT_NOTCHES = 3
MAX_NOTCHES = 30
MAX_OPEN_CHARS = 60
PAGE_FRACTION = 0.85  # a page: this much of the frame height, so a little context stays
MAX_PAGES = 10

# Words that make a phrase a task for the model rather than an instant command.
_TASKY = re.compile(
    r"\b(and|then|in|into|on|onto|to|with|for|from|at|about|after|before|until|so|that|which|if)\b|[,;:!?]", re.I
)
_ARTICLE = re.compile(r"^(a|an|the|my|some|this|that|new)\b", re.I)
_OPEN_NAME = re.compile(r"^[\w .'&+~/-]+$")
# Folder names the client resolves itself (OpenTarget.folders): "applications
# folder" means /Applications there, not ~/Applications.
_CLIENT_FOLDERS = frozenset(
    "home|home folder|desktop|documents|downloads|pictures|music|movies|public|applications".split("|")
)
_POLITE = re.compile(r"^(?:please\s+|hey\s+freefall[,\s]+|freefall[,\s]+|can you\s+|could you\s+)+", re.I)
# For trailing words (also app, folder and key below), match only the last
# separator and strip the rest. On a miss, \s+ retries at every space in a run.
_PLEASE_SUFFIX = re.compile(r"\splease[.!]*$", re.I)
_SCROLL = re.compile(
    r"^scroll\s+(up|down)(?:\s+(?:by\s+)?(\d{1,3})(?:\s+(?:times|notches|steps|lines))?|\s+(a\s+(?:little\s+)?bit|a\s+little|a\s+lot|more))?$",
    re.I,
)
_NUM = {"a": 1, "one": 1, "1": 1, "two": 2, "three": 3, "four": 4, "five": 5}
_PAGE_SCROLL = re.compile(
    r"^(?:scroll|go|move)\s+(up|down)\s+(?:by\s+)?"
    r"(?:(half)\s+(?:a\s+|of\s+a\s+)?|(a|one|two|three|four|five|\d{1,2})\s+(?:full\s+|whole\s+|entire\s+)?)"
    r"(?:page|screen)s?$",
    re.I,
)
_PAGE_KEY = re.compile(r"^page\s+(up|down)$", re.I)
_ANOTHER_PAGE = re.compile(r"^(?:another|one\s+more|next)\s+(?:full\s+)?(?:page|screen)$|^another(?:\s+one)?$", re.I)
_TAB = re.compile(r"^(?:(?:go|switch)\s+to\s+)?(?:the\s+)?(next|previous|prev)\s+tab$", re.I)
_SWITCH = re.compile(r"^switch\s+to\s+(.+)$", re.I)
# "switch to <these>" is not an app: it stays with the model. Any other name
# no app or folder has goes to the planner too (Session.switch_fallback).
_NOT_AN_APP = frozenset(
    {"tab", "tabs", "window", "windows", "mode", "theme", "view", "account", "profile", "desktop", "space", "screen"}
    | {"page", "list", "grid", "column", "columns", "one", "other", "next", "previous", "last", "first"}
    | {"incognito", "fullscreen", "full", "split", "dark", "light", "english", "language", "keyboard", "layout"}
    | {"drive", "background", "guide", "private", "dry-run", "it", "this", "that", "them", "him", "her"}
)
_ZOOM = re.compile(r"^zoom\s+(in|out)$", re.I)
_CLICK = re.compile(r"^(?:(double|right)[\s-]+)?click(?:\s+(?:here|there|it|that))?$", re.I)
# Common app shortcuts, English and Spanish, by exact phrasing only: anything
# longer ("find Jev on this page", "go back to the inbox") goes to the model.
# Each is one key chord, so nothing is typed and no text field is involved.
_SHORTCUT_PHRASES = {
    "find": (
        r"find|find\s+(?:on|in)\s+(?:this\s+|the\s+)?page|(?:open|show)\s+(?:the\s+)?find(?:\s+bar)?"
        r"|search\s+(?:on\s+)?(?:this|the)\s+page"
        r"|abr[ea]\s+(?:la\s+)?barra\s+de\s+b[uú]squeda|buscar\s+en\s+(?:la|esta)\s+p[aá]gina"
    ),
    "back": r"(?:go\s+)?back|go\s+back\s+a\s+page|(?:ir\s+)?atr[aá]s|vuelve\s+atr[aá]s|volver(?:\s+atr[aá]s)?|regresar",
    "forward": r"go\s+forward|(?:ir\s+)?adelante|avanzar",  # a bare "forward" could mean an email
    "reload": (
        r"(?:reload|refresh)(?:\s+(?:the|this)\s+page)?"
        r"|(?:recarga|recargar|actualiza|actualizar)(?:\s+(?:la|esta)\s+p[aá]gina)?"
    ),
    "new_tab": r"(?:open\s+)?(?:a\s+)?new\s+tab|(?:abr[ea]\s+)?(?:una\s+)?nueva\s+pesta[nñ]a",
    "undo": r"undo(?:\s+(?:that|it|this))?|deshac(?:er|e)(?:\s+eso)?",
}
_SHORTCUT = re.compile("^(?:" + "|".join(f"(?P<{name}>{rx})" for name, rx in _SHORTCUT_PHRASES.items()) + ")$", re.I)
# These keys mean something else outside a browser: cmd+r is Run in Xcode and
# Reply in Mail, cmd+[ outdents in code editors, cmd+t opens the Fonts panel
# in Mail, cmd+f finds in the source, not on a page. They run locally only
# when the app input goes to is a known browser; anywhere else (or when the
# brain does not know the app) the phrase goes to the model. Undo is global.
BROWSER_ONLY = frozenset({"find", "back", "forward", "reload", "new_tab"})
# Browser app names as the clients report them (macOS localizedName, the
# Windows and Linux target's name), lowercased, without ".exe".
_BROWSER_NAMES = frozenset(
    {
        "chrome",
        "msedge",
        "edge",
        "arc",
        "orion",
        "zen",
        "zen browser",
        "duckduckgo",
        "librewolf",
        "tor browser",
        "mullvad browser",
        "waterfox",
        "floorp",
        "vivaldi",
        "sigmaos",
        "dia",
        "comet",
        "thorium",
        "yandex",
        "ulaa",
        "whale",
        "naver whale",
        "epiphany",
        "gnome web",
        "konqueror",
    }
)
# Families with channels and editions: "Google Chrome Canary", "Firefox
# Developer Edition", "Safari Technology Preview", "Microsoft Edge Beta".
_BROWSER_FAMILY = re.compile(
    r"^(?:google\s+chrome|chromium|microsoft\s+edge|mozilla\s+firefox|firefox|safari|brave(?:\s+browser)?|opera)"
    r"(?:\s.*)?$"
)


def is_browser(app: str | None) -> bool:
    """True when `app` (a reported or target app name) is a known web browser."""
    if not isinstance(app, str):
        return False
    name = re.sub(r"\.exe$", "", app.strip().lower()).strip()
    return name in _BROWSER_NAMES or bool(_BROWSER_FAMILY.match(name))


def is_other_browser(wanted: str, front: str | None, request: str) -> bool:
    """True when `wanted` is a browser, another one is in front, and the
    request does not name `wanted`: the user is already browsing."""
    if not (is_browser(wanted) and is_browser(front)):
        return False

    def words(name: str) -> set[str]:
        return set(re.findall(r"\w+", name.lower())) - {"google", "microsoft", "mozilla", "browser"}

    names = words(wanted)
    return not (names & words(front) or names & set(re.findall(r"\w+", request.lower())))


def _shortcut_keys(name: str, platform: str | None) -> tuple[str, ...]:
    mac = resolve_platform(platform) == "macos"
    if name == "back":
        return ("cmd", "[") if mac else ("alt", "left")
    if name == "forward":
        return ("cmd", "]") if mac else ("alt", "right")
    key = {"find": "f", "reload": "r", "new_tab": "t", "undo": "z"}[name]
    return ("cmd" if mac else "control", key)


_REPEAT = re.compile(
    r"^(?:(again|once\s+more|one\s+more\s+time|keep\s+going|keep\s+scrolling|scroll\s+more|more)"
    r"|((?:a\s+)?(?:little|tiny|bit|wee)(?:\s+bit)?\s+more))$",
    re.I,
)


_QUIT = re.compile(r"^(quit|exit|close|quick|quite|quid|quint|fit)\s+(?:the\s+|my\s+)?(.+?)(?:\s+(?:app|application))?$", re.I)
_APP_PROCESS = re.compile(r"^(?:(?!\.app/).)*/([^/]+)\.app/Contents/MacOS/[^/]+$")
_APP_FOLDERS = ("/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities")


def running_apps(paths: str) -> dict[str, str]:
    """App names by lowercase name, from the process paths `ps` prints (helpers inside an app left out)."""
    found = (_APP_PROCESS.match(line.strip()) for line in paths.splitlines())
    return {m[1].lower(): m[1] for m in found if m}


def running_app(name: str) -> str | None:
    """The running Mac app called `name`, as macOS spells it."""
    try:
        out = subprocess.run(["/bin/ps", "-axo", "comm="], capture_output=True, text=True, timeout=2).stdout
    except (OSError, subprocess.SubprocessError):
        return None
    return running_apps(out).get(name.lower())


def installed_app(name: str) -> bool:
    return any(os.path.isdir(f"{folder}/{name}.app") for folder in (*_APP_FOLDERS, os.path.expanduser("~/Applications")))


def installed_apps() -> list[str]:
    """The names of the apps in this Mac's app folders ([] elsewhere)."""
    names = set()
    for folder in (*_APP_FOLDERS, "/System/Cryptexes/App/System/Applications", os.path.expanduser("~/Applications")):
        try:
            names.update(e[:-4] for e in os.listdir(folder) if e.endswith(".app"))
        except OSError:
            continue
    return sorted(names)


# Words said after an app's name to say what it is: "Warp terminal".
_KIND_OF_APP = re.compile(r"\s+(terminal|browser|editor|player|messenger|desktop)$", re.I)
_MAKER = re.compile(r"^(google|microsoft|adobe)\s+", re.I)  # left out when an app is named: "chrome", "word"
SIMILAR = 0.66  # difflib ratio of two words: "wap" and "Warp" 0.86, "ones" and "Notes" 0.67


def similar_apps(name: str, apps: list[str], limit: int = 4) -> list[str]:
    """The apps whose name, or one word of it, sounds like a word of `name`, closest first."""

    def words(text):
        return [w for w in re.findall(r"\w+", text.lower()) if len(w) > 2 and w not in ("the", "app")]

    said = words(name)
    scored = []
    for app in apps:
        near = [SequenceMatcher(None, a, b).ratio() for a in said for b in words(app)]
        if near and max(near) >= SIMILAR:
            scored.append((-max(near), app))
    return [app for _, app in sorted(scored)[:limit]]


def app_without_kind(name: str, apps: list[str]) -> str:
    """"Warp terminal" is the app "Warp": the app meant when `name` ends in a
    word for the kind of app and the rest is close to one app's whole name.
    One word of it is not enough: "photo editor" is not "Photo Booth"."""
    bare = _KIND_OF_APP.sub("", name)
    if bare == name or name.lower() in {a.lower() for a in apps}:
        return name

    def closeness(app: str) -> float:
        return max(SequenceMatcher(None, bare.lower(), n.lower()).ratio() for n in (app, _MAKER.sub("", app)))

    near = similar_apps(bare, apps)
    found = [a for a in near if closeness(a) == 1] or near
    return found[0] if len(found) == 1 and closeness(found[0]) >= SIMILAR else name


class InstantError(ValueError):
    """A matched command that cannot run here; the message is for the user."""


class TableChanged(InstantError):
    """The element table changed between finding a named control and pressing
    it: the name may now mean another control, or none. Nothing was pressed."""


@dataclass(frozen=True)
class Intent:
    kind: str  # open | quit (count 0: not running) | scroll | press | click | type | repeat | element
    text: str = ""  # open: the name; type: the text; element: the name the user said
    keys: tuple[str, ...] = ()
    dx: int = 0
    dy: int = 0
    button: str = "left"
    count: int = 1
    scale: float = 1.0  # repeat: 1 = again, 0.5 = a little more
    pages: float = 0.0  # scroll: signed pages (down > 0); plan() turns it into pixels of the frame
    switch: bool = False  # open: said as "switch to <name>" (a name no app has goes to the planner)
    element: int = 0  # element: the id of that control in the element table


def _quoted(s: str) -> str | None:
    s = s.strip()
    if len(s) >= 2 and s[0] == s[-1] and s[0] in "\"'“":
        return s[1:-1]
    if len(s) >= 2 and s[0] == "“" and s[-1] == "”":
        return s[1:-1]
    return None


def _open_name(rest: str) -> str | None:
    """The app or folder name in `open <rest>` or `switch to <rest>`, or None
    when it reads like a task, a link or something that is not a name."""
    name = re.sub(r"^(the|my)\s+", "", rest, flags=re.I).strip()
    name = re.sub(r"\s(app|application)$", "", name, flags=re.I).strip()
    name = re.sub(r"\sfolder$", "", name, flags=re.I).strip()
    if (
        not name
        or len(name) > MAX_OPEN_CHARS
        or len(name.split()) > 4
        or not _OPEN_NAME.match(name)
        or _ARTICLE.match(name)
        or _TASKY.search(name)
        or name.lower() in {"tab", "window", "it", "this", "that", "up", "a new tab", "new tab"}
    ):
        return None
    return name


def _home_folder(home: Path, name: str) -> str | None:
    """The folder in `home` that `name` says, in its own spelling, or None.

    One visible name only (no separator, no ".."), and never a link that
    leads out of the home folder."""
    if "/" in name or "\\" in name or ".." in name or name.startswith((".", "~")):
        return None
    if name.casefold() in _CLIENT_FOLDERS:
        return None
    try:
        root = home.resolve()
        # The exact spelling first: a disk may hold both "Projects" and "projects".
        for entry in sorted(home.iterdir(), key=lambda p: (p.name != name, p.name)):
            if entry.name.casefold() == name.casefold() and entry.is_dir() and entry.resolve().is_relative_to(root):
                return entry.name
    except OSError:
        return None
    return None


def match(
    text: str,
    *,
    last_scroll: tuple[float, int, int] | None = None,
    now: float | None = None,
    platform: str | None = None,
    app: str | None = None,
    running: Callable[[str], str | None] | None = None,
    installed: Callable[[str], bool] | None = None,
    apps: Callable[[], list[str]] | None = None,
    home: Path | None = None,
) -> Intent | None:
    """The instant command `text` asks for, or None (send it to the model).

    `last_scroll` is (time, dx, dy) of the last scroll that ran in this
    session; "again" and "a little more" match only within 15 s of it.
    `platform` (session.create; None: the brain's own OS): zoom uses ctrl off macOS.
    `app` is the app input goes to (the target app, else the frontmost app
    the client reports; None: unknown). Find, back, forward, reload and new
    tab match only when it is a known browser (BROWSER_ONLY).
    `home` is the user's home folder on a Mac (None: not known): "open my
    Projects folder" then opens ~/Projects when that folder exists.
    """
    if not isinstance(text, str) or "\n" in text.strip() or len(text) > MAX_TYPE_CHARS + 16:
        return None
    # Do this before stripping sentence punctuation: a final dot or ! may
    # belong to the address. Keep multi-part requests on the planner path.
    request = _POLITE.sub("", text.strip())
    if please := _PLEASE_SUFFIX.search(request):
        request = request[: please.start()].rstrip().removesuffix(",")
    if match_open := re.fullmatch(r"open\s+(.+)", request, re.I):
        rest = match_open[1]
        quoted = _quoted(rest)
        if quoted is not None or not any(c.isspace() for c in rest):
            link = instant_link(quoted or rest)
            # A dictated sentence ends in a full stop: "Open Amazon.com."
            # Retry an unquoted bare name without one trailing period, and
            # keep the result only when it is an https link to a host with a
            # real TLD. Quoted addresses and anything with a path, query or
            # fragment keep the period, which may belong to the address.
            # App names win: "Notes." and "Safari.app." are no host, so they
            # stay app names below. The retry runs before accepting a
            # scheme-like reading ("example.org:8443." reads as a scheme).
            if (
                quoted is None
                and rest.endswith(".")
                and not any(c in rest for c in "/#?")
                and (link is None or not link.startswith("https://"))
            ):
                retry = instant_link(rest[:-1])
                if retry is not None and retry.startswith("https://"):
                    link = retry
            if link:
                return Intent("open", text=link)
    s = request.replace("’", "'").rstrip(" .!").strip()
    if not s:
        return None
    low = s.lower()
    # Split the verb on any whitespace run, not just a literal space: pasted
    # or dictated text may carry a tab or nonbreaking space after the verb
    # ("press\tcmd+t"), which must not send the command to the model (#422).
    verb_match = re.match(r"^(\S+)(?:\s+(.*))?$", s, re.S)
    if verb_match is None:
        return None
    verb = verb_match.group(1).lower()
    rest = (verb_match.group(2) or "").strip()

    # Quoted words are text to act on, never a shortcut ("search 'undo'").
    if not any(q in s for q in "\"'“”‘«»"):
        # Dictation and some keyboards send decomposed accents ("atra" plus a
        # combining acute), which the phrases below never match. Normalise
        # only this copy: the text that gets typed must stay as it was sent.
        m = _SHORTCUT.match(unicodedata.normalize("NFC", low).lstrip("¡¿").strip())
        if m and m.lastgroup:
            if m.lastgroup in BROWSER_ONLY and not is_browser(app):
                # Not here, and not as anything else either: "open the find
                # bar" must not become `open "find bar"`.
                return None
            return Intent("press", keys=_shortcut_keys(m.lastgroup, platform))

    if verb == "type" and rest:
        q = _quoted(rest)
        if q is not None:
            body = q
        else:
            # Unquoted: literal text only when it does not read like a task
            # ("type a reply to Anna" goes to the model; quote it to type it).
            body = rest
            if _ARTICLE.match(body) or _TASKY.search(body):
                return None
        if not body or len(body) > MAX_TYPE_CHARS or "\n" in body or not body.isprintable():
            return None
        return Intent("type", text=body)

    if verb == "open" and rest:
        name = _open_name(rest)
        if not name:
            return None
        # "open my Projects folder": ~/Projects when that folder exists (open only, not switch).
        said = re.sub(r"^(the|my)\s+", "", rest, flags=re.I).strip()
        said = re.sub(r"\s(app|application)$", "", said, flags=re.I).strip()
        folder = re.search(r"\sfolder$", said, flags=re.I) is not None
        if folder and home is not None and (found := _home_folder(home, name)):
            return Intent("open", text="~/" + found)
        if platform == "macos" and _KIND_OF_APP.search(name):
            name = app_without_kind(name, (apps or installed_apps)())
        return Intent("open", text=name)

    m = _QUIT.match(s)
    if m and resolve_platform(platform) == "macos":
        name = m.group(2).strip()
        if len(name) > MAX_OPEN_CHARS or not _OPEN_NAME.match(name) or "/" in name or _TASKY.search(name):
            return None
        if found := (running or running_app)(name):
            return Intent("quit", text=found)
        if verb in ("quit", "exit") and (installed or installed_app)(name):
            return Intent("quit", text=name, count=0)
        return None

    # "switch to Safari": the app, as `open` (it opens the app or switches
    # to it). Tabs, windows, modes and the like go to the model.
    if (to := _SWITCH.match(s)) and not _TAB.match(low):
        name = _open_name(to[1])
        if name and "." not in name and "/" not in name and not set(name.lower().split()) & _NOT_AN_APP:
            return Intent("open", text=name, switch=True)
        return None

    m = _SCROLL.match(low)
    if m:
        sign = 1 if m.group(1) == "down" else -1
        notches = DEFAULT_NOTCHES
        if m.group(2):
            notches = int(m.group(2))
            if not 1 <= notches <= MAX_NOTCHES:
                return None
        elif m.group(3):
            word = m.group(3)
            notches = 8 if "lot" in word else DEFAULT_NOTCHES if word == "more" else 1
        return Intent("scroll", dy=sign * notches * NOTCH_PX)

    m = _PAGE_SCROLL.match(low)
    if m:
        sign = 1 if m.group(1) == "down" else -1
        if m.group(2):
            return Intent("scroll", pages=sign * 0.5)
        n = _NUM.get(m.group(3)) or int(m.group(3))
        if not 1 <= n <= MAX_PAGES:
            return None
        return Intent("scroll", pages=float(sign * n))

    m = _PAGE_KEY.match(low)
    if m:
        return Intent("scroll", pages=1.0 if m.group(1) == "down" else -1.0)

    if _ANOTHER_PAGE.match(low):
        if last_scroll is not None and now is not None:
            t, dx, dy = last_scroll
            if 0 <= now - t <= REPEAT_WINDOW_S and (dx or dy):
                return Intent("repeat", dx=dx, dy=dy)
        if low.startswith("another") and "page" not in low and "screen" not in low:
            return None  # a bare "another" means nothing without a scroll just before
        return Intent("scroll", pages=1.0)

    m = _TAB.match(low)
    if m:
        keys = ("control", "tab") if m.group(1) == "next" else ("control", "shift", "tab")
        return Intent("press", keys=keys)

    m = _ZOOM.match(low)
    if m:
        shortcut = "cmd" if resolve_platform(platform) == "macos" else "control"  # ctrl on Windows and Linux
        return Intent("press", keys=(shortcut, "=") if m.group(1) == "in" else (shortcut, "-"))

    if verb == "press" and rest:
        chord = re.sub(r"^(the\s+)", "", rest, flags=re.I)
        chord = re.sub(r"\s(key|keys)$", "", chord, flags=re.I).strip()
        words = chord.replace("+", " ").split()
        if not words or len(words) > 5:
            return None
        keys = parse_combo("+".join(words))
        if keys is None:
            return None
        return Intent("press", keys=tuple(keys))

    m = _CLICK.match(low)
    if m:
        modifier = m.group(1)
        if modifier == "double":
            return Intent("click", count=2)
        if modifier == "right":
            return Intent("click", button="right")
        return Intent("click")

    m = _REPEAT.match(low)
    if m and last_scroll is not None and now is not None:
        t, dx, dy = last_scroll
        if 0 <= now - t <= REPEAT_WINDOW_S and (dx or dy):
            return Intent("repeat", dx=dx, dy=dy, scale=0.5 if m.group(2) else 1.0)
    return None


# "press Save", "click Send": one control by its name. Idea credited to Dardo
# (github.com/manurueda/dardo, MIT), which presses a control the user names
# when exactly one in the window has that name; this is our own code.
_NAMED = re.compile(r"^(press|click)\s+(.+)$", re.I | re.S)
MAX_NAME_CHARS = 60
MAX_NAME_WORDS = 6
# Words after the verb that point rather than name: `click` alone and
# `click here` are the pointer's (match above); these go to the model.
_NOT_A_NAME = frozenset({"here", "there", "it", "that", "this", "them", "on", "me", "again", "twice"})
# Roles a user presses. Fields, text areas, cells, rows, sliders and the like
# are not pressed by their name: a field's name is its placeholder.
PRESSABLE_ROLES = frozenset(
    {
        "AXButton",
        "AXCheckBox",
        "AXRadioButton",
        "AXMenuItem",
        "AXMenuButton",
        "AXPopUpButton",
        "AXLink",
        "AXTab",
        "AXDisclosureTriangle",
        # The Windows and Linux clients' roles (elements.ACTIONABLE).
        "button",
        "link",
        "tab",
        "menuitem",
        "checkbox",
        "radio",
    }
)


# Window chrome macOS adds to a window while it is being captured (the
# window-sharing control in the title bar, macOS 26). The client reports it as
# in an open dialog, but no dialog is open: it must not hide the window's own
# controls from a named press, and nobody presses it by name.
_CHROME_NAMES = frozenset({"WindowSharingSessionButton"})


def is_chrome(el: dict) -> bool:
    return any(el.get(k) in _CHROME_NAMES for k in ("title", "label", "id"))


def _inside(el: dict, rect) -> bool:
    cx, cy = el["x"] + el["w"] / 2, el["y"] + el["h"] / 2
    x, y, w, h = rect
    return x <= cx < x + w and y <= cy < y + h


def app_windows(rects, table) -> int | None:
    """How many of the app's windows (`ax.query` `windows`: [x, y, w, h] in
    frame pixels) are windows of its own, or None when a rect cannot be read.

    macOS 26 shows the window-sharing button of a captured app in a small
    window of its own (an AXDialog that holds only that button). A rect in
    which the table has the centre of a chrome element and of nothing else is
    that window, and is not counted. A real window always holds its own
    controls, so it counts; one whose controls the table cannot place counts
    too, and the named press then falls through."""
    count = 0
    for rect in rects:
        if not (isinstance(rect, list) and len(rect) == 4 and all(isinstance(v, int) for v in rect)):
            return None
        held = [el for el in table.elements.values() if _inside(el, rect)]
        if held and all(is_chrome(el) for el in held):
            continue
        count += 1
    return count


def _is_key(words: str) -> bool:
    """True when `words` read as a key or a chord ("return", "cmd t", "the
    escape key"): those stay key presses and never name a button."""
    chord = re.sub(r"^the\s+", "", words.strip(), flags=re.I)
    chord = re.sub(r"\s(key|keys)$", "", chord, flags=re.I).strip()
    parts = chord.replace("+", " ").split()
    return bool(parts) and len(parts) <= 5 and parse_combo("+".join(parts)) is not None


def button_name(text: str) -> str | None:
    """The control name in "press <name>" or "click <name>", or None.

    Only for words `match` left to the model: the session calls this when
    `match` returned None. A name that reads as a key or chord is never a
    button ("press return", "click escape", even quoted): None. Quotes keep a
    name literal (`press "Save as"`); without them a leading "on" or "the"
    and a trailing "button" are dropped. Nothing here knows whether such a
    control exists: `named_control` decides that from the element table."""
    if not isinstance(text, str) or "\n" in text.strip() or len(text) > 4 * MAX_NAME_CHARS:
        return None
    request = _POLITE.sub("", text.strip())
    if please := _PLEASE_SUFFIX.search(request):
        request = request[: please.start()].rstrip().removesuffix(",")
    s = request.replace("’", "'").rstrip(" .!").strip()
    m = _NAMED.match(s)
    if m is None:
        return None
    rest = m.group(2).strip()
    quoted = _quoted(rest)
    if quoted is not None:
        name = quoted
    else:
        name = re.sub(r"^(?:on\s+)?(?:the\s+)?", "", rest, flags=re.I)
        name = re.sub(r"\s+button$", "", name, flags=re.I)
    name = " ".join(name.split())
    if (
        not name
        or len(name) > MAX_NAME_CHARS
        or len(name.split()) > MAX_NAME_WORDS
        or not name.isprintable()
        or any(q in name for q in '"“”«»')
        or name.casefold() in _NOT_A_NAME
        or _is_key(rest)
        or _is_key(name)
    ):
        return None
    return name


def _same_name(name: str) -> str:
    """A name as it is compared: NFC, case-folded, one space between words,
    without a trailing ellipsis ("Save…" is what "save" names)."""
    s = " ".join(unicodedata.normalize("NFC", name).casefold().split())
    return s.removesuffix("…").removesuffix("...").rstrip()


def named_control(table, name: str) -> int | None:
    """The id of the one pressable control called `name` in `table`, or None.

    Whole name, case-insensitive (`element_name`: the title, label,
    placeholder, help or id it goes by). None, so the words go to the planner
    unchanged, when the table is missing or cut short, when two pressable
    controls (enabled or not) have that name or one scrolled out of view has
    it too, when the one that has it is disabled, a password field or not
    pressable, or when a menu, popover, sheet or dialog is open and it is not
    in it (what is on top takes the keys; a control behind it is not meant).
    Window chrome that the client reports in a layer (`_CHROME_NAMES`) opens
    none and is never pressed by name."""
    if table is None or table.truncated or not name:
        return None
    want = _same_name(name)
    if not want:
        return None
    elements = {n: el for n, el in table.elements.items() if not is_chrome(el)}
    hits = [
        (n, el)
        for n, el in elements.items()
        if el.get("role") in PRESSABLE_ROLES and _same_name(element_name(el)) == want
    ]
    hidden = any(_same_name(element_name(el)) == want for el in table.offscreen)
    if len(hits) != 1 or hidden:
        return None
    n, el = hits[0]
    if el.get("role") in SECURE_ROLES or el.get("enabled") is False:
        return None
    if any(e.get("layer") for e in elements.values()) and not el.get("layer"):
        return None
    return n


def _scaled(v: int, k: float) -> int:
    """`v` times `k`, at least one 40 px line, same direction."""
    if not v:
        return 0
    return int(math.copysign(max(40, round(abs(v) * k)), v))


def plan(intent: Intent, width: int, height: int, pointer: tuple[int, int] | None = None) -> list[str]:
    """Command lines for `intent` on a frame of `width` x `height` pixels.

    `pointer` is the user's pointer in that frame's pixels, or None when it
    is unknown or outside the frame. Scrolls land at the pointer when known
    (the pointer then does not jump), else at the frame centre. A click
    needs the pointer.
    """
    if width <= 0 or height <= 0:
        raise InstantError("no screen frame yet")
    if pointer is not None and not (0 <= pointer[0] < width and 0 <= pointer[1] < height):
        pointer = None
    x, y = pointer if pointer is not None else (width // 2, height // 2)
    k = intent.kind
    if k == "scroll":
        dy = intent.dy
        if intent.pages:
            dy = int(math.copysign(max(NOTCH_PX, round(abs(intent.pages) * height * PAGE_FRACTION)), intent.pages))
        return [f"scroll {x} {y} {intent.dx} {dy}"]
    if k == "repeat":
        return [f"scroll {x} {y} {_scaled(intent.dx, intent.scale)} {_scaled(intent.dy, intent.scale)}"]
    if k == "quit":
        if not intent.count:
            raise InstantError(f"{intent.text} is not open.")
        return ["open " + quote(intent.text), "press cmd+q"]
    if k == "press":
        return ["press " + "+".join(intent.keys)]
    if k == "element":
        if intent.element < 1:
            raise InstantError("no control by that name")
        return [f"press #{intent.element}"]
    if k == "type":
        return ["type " + quote(intent.text)]
    if k == "open":
        if error := link_error(intent.text):
            raise InstantError(error)
        if len(intent.text) > MAX_LINK_CHARS:
            raise InstantError(f"open address exceeds {MAX_LINK_CHARS} characters")
        return ["open " + quote(intent.text)]
    if k == "click":
        if pointer is None:
            raise InstantError(
                "Point at what to click, then hold the talk keys and say “click”: "
                "the pointer is not over the screen Freefall sees."
            )
        if intent.count == 2:
            return [f"double {x} {y}"]
        return [f"click {x} {y}" + (" right" if intent.button == "right" else "")]
    raise InstantError(f"unknown instant command {k!r}")


def _finite_number(v: object) -> bool:
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def pointer_in_frame(gx: float, gy: float, frame, displays: dict) -> tuple[int, int] | None:
    """Global Quartz point -> pixels of `frame`, or None when outside it.

    A cropped frame (target-app capture) carries `region` [x, y, w, h] in
    global points; a whole-display frame maps through its display's origin
    and size from `session.create`.
    """
    if not (_finite_number(gx) and _finite_number(gy)):
        return None
    region = frame.meta.get("region")
    if isinstance(region, list) and len(region) == 4 and all(_finite_number(v) for v in region):
        ox, oy, w_pt, h_pt = region
    else:
        d = displays.get(frame.meta.get("display"))
        if not d:
            return None
        try:
            ox, oy = d["origin"][0], d["origin"][1]
            w_pt, h_pt = d["width_pt"], d["height_pt"]
        except (KeyError, IndexError, TypeError):
            return None
        if not all(_finite_number(v) for v in (ox, oy, w_pt, h_pt)):
            return None
        ox, oy, w_pt, h_pt = float(ox), float(oy), float(w_pt), float(h_pt)
    if not (w_pt > 0 and h_pt > 0):
        return None
    lx, ly = gx - ox, gy - oy
    if not (0 <= lx < w_pt and 0 <= ly < h_pt):
        return None
    return int(lx * frame.width / w_pt), int(ly * frame.height / h_pt)
