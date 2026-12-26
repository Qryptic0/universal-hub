"""Offline check for the hubs. No Roblox needed.

    python tests/run.py                 every hub, plus the list in hub.lua
    python tests/run.py my_game.lua     one or more files

It opens each hub in a small imitation of Roblox, turns every switch on and off, lets the character
respawn, closes the hub and looks at what is left behind. tests/games/<file>.luau is optional: it runs
before the hub starts and can build a small copy of the game (see AGENTS.md). With a line "-- parts: 3" in it, the
hub is opened three times next to each other, with PART = 1, 2 and 3. For long tests: each part does some of them.

Needs luau (https://github.com/luau-lang/luau/releases) as tests/bin/luau, on PATH, or in the LUAU variable.
"""
import concurrent.futures, glob, os, re, shutil, subprocess, sys, tempfile, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
RAW = "https://raw.githubusercontent.com/Qryptic0/"
OURS = RAW + "yoki/main/"
NOT_HUBS = {"hub.lua", "kit.lua"}


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read().replace("\r\n", "\n")


def luau():
    for path in (os.environ.get("LUAU"), os.path.join(HERE, "bin", "luau.exe"), os.path.join(HERE, "bin", "luau"), shutil.which("luau")):
        if path and os.path.exists(path):
            return path
    sys.exit("luau was not found. Get it from https://github.com/luau-lang/luau/releases and put it in tests/bin")


def library(url):
    """Files of cool-gui, kept in tests/cache. The address has a version in it, so they never change."""
    path = os.path.join(HERE, "cache", re.sub(r"[^\w.]", "_", url[len(RAW):]))
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with urllib.request.urlopen(url, timeout=30) as answer:
            data = answer.read()
        with open(path, "wb") as f:
            f.write(data)
    return read(path)


def check_list():
    """The list in hub.lua, and what every hub must have."""
    bad, folders = [], {}
    loader, default, readme = read(ROOT + "/hub.lua"), read(ROOT + "/universal.lua"), read(ROOT + "/README.md")
    default_switches = set(re.findall(r"switches\.(\w+)", default))
    games = re.findall(r'\[(\d+)\] = \{ name = "([^"]+)", url = "([^"]*)"(.*?)\},?\n(?=    \[|\})', loader, re.S)
    listed = set()
    for number, name, url, rest in games:
        if not url.startswith(OURS):
            if not url:
                bad.append(f"hub.lua: {name} has no url")
            continue
        file = url[len(OURS):]
        listed.add(file)
        if not os.path.exists(os.path.join(ROOT, file)):
            bad.append(f"hub.lua: {name} points to {file}, which is not here")
            continue
        for flag in re.findall(r'"(\w+)"', rest):
            if flag not in default_switches:
                bad.append(f'hub.lua: {name} has "{flag}", which is not a shared switch of universal.lua')
    for path in sorted(glob.glob(ROOT + "/*.lua")):
        file, source = os.path.basename(path), read(path)
        # Two traps that only show in the real game, see "Things that went wrong before" in AGENTS.md
        if "__mode" in source:
            bad.append(f"{file}: a weak table (__mode). Roblox empties those while the objects still exist")
        for call in re.findall(r":HttpGet\(((?:[^()]|\([^()]*\))*)\)", source):
            if not call.endswith(", true"):
                bad.append(f"{file}: HttpGet({call}) without true gives an old copy until Roblox closes")
        if file in NOT_HUBS:
            continue
        for needed in ("addSettingsPreset(", "applyAutoLoad("):
            if needed not in source:
                bad.append(f"{file}: no {needed})")
        if not source.rstrip().endswith("return UI"):
            bad.append(f"{file}: must end with return UI, or updates and the window key don't work")
        for folder in re.findall(r'configFolder\s*=\s*"([^"]+)"', source):
            if folder in folders:
                bad.append(f"{file}: configFolder {folder} is already used by {folders[folder]}")
            folders[folder] = file
        if file not in ("template.lua", "universal.lua") and file not in listed:
            bad.append(f"{file}: not in GAMES in hub.lua")
        if f"`{file}`" not in readme:
            bad.append(f"{file}: not in the table in README.md")
    return bad, len(games)


def run(exe, code, good):
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "run.luau")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(code)
        try:
            done = subprocess.run([exe, "-O1", path], capture_output=True, timeout=110)
        except subprocess.TimeoutExpired:
            return False, "FAIL took longer than 110 seconds: a loop without task.wait()?"
    text = (done.stdout + done.stderr).decode("utf-8", "replace").replace("\r\n", "\n")
    return done.returncode == 0 and good in text, text


def game_file(file):
    path = os.path.join(HERE, "games", file[:-4] + ".luau")
    return read(path) if os.path.exists(path) else ""


def parts(file):
    found = re.search(r"^-- parts: (\d+)$", game_file(file), re.M)
    return range(1, int(found.group(1)) + 1) if found else [1]


def check_hub(file, exe, part):
    source = read(os.path.join(ROOT, file))
    urls = set(re.findall(r'"(' + re.escape(RAW) + r'cool-gui/refs/tags/[^"]+)"', source + read(ROOT + "/kit.lua")))
    chunks, answers = [], []
    for i, (url, text) in enumerate([(u, library(u)) for u in sorted(urls)] + [(OURS + "kit.lua", read(ROOT + "/kit.lua"))]):
        chunks.append(f"local function FILE{i}(...)\n{text}\nend")
        answers.append(f'[{url!r}] = FILE{i}')
    code = "\n".join([
        "--!nolint", "SIM = {}", f"PART = {part}", read(HERE + "/widths.luau"), read(HERE + "/sim.luau"), read(HERE + "/world.luau"), read(HERE + "/more.luau"),
        *chunks, "FILES = { " + ", ".join(answers) + " }", f"HUB_FILE = {file!r}",
        f"local function GAME()\n{game_file(file)}\nend",
        f"local function HUB()\n{source}\nend", "START_GAME, START_HUB = GAME, HUB", read(HERE + "/smoke.luau"),
    ])
    return run(exe, code, "RESULT 0 failed")


def check_loader(exe):
    source = read(ROOT + "/universal.lua")
    wrap = lambda name, text: f"local function {name}()\n{text}\nend"
    lib = re.search(r'"(' + re.escape(RAW) + r'cool-gui/refs/tags/[^"]+/library\.lua)"', source).group(1)
    loader = read(ROOT + "/hub.lua")
    if "15 * 60, 6 * 60" not in loader:
        return False, "FAIL the waiting times for updates changed in hub.lua: change them in run.py too"
    loader = loader.replace("15 * 60, 6 * 60", "15, 6")  # looks for updates after seconds instead of minutes
    base = ["--!nolint", "SIM = {}", read(HERE + "/widths.luau"), read(HERE + "/sim.luau"), read(HERE + "/world.luau")]
    fine, text = run(exe, "\n".join(base + [read(HERE + "/more.luau"), wrap("LIB", library(lib)), wrap("KIT", read(ROOT + "/kit.lua")), read(HERE + "/kit.luau")]), "RESULT 0 failed")
    if not fine:
        return fine, "kit.lua\n" + text
    return run(exe, "\n".join(base + [
        wrap("LIB", library(lib)), wrap("LOADER", loader), wrap("UNIVERSAL", source), read(HERE + "/loader.luau")]), "\n0 failed")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    names = [os.path.basename(a) for a in sys.argv[1:] if not a.startswith("-")]
    files = names or [os.path.basename(p) for p in sorted(glob.glob(ROOT + "/*.lua")) if os.path.basename(p) not in NOT_HUBS]
    exe, failed = luau(), 0
    bad, count = check_list()
    print(f"{'FAIL' if bad else 'ok  '} hub.lua and README.md ({count} games)")
    for line in bad:
        print("     " + line)
    jobs = [(f, part, lambda f=f, part=part: check_hub(f, exe, part)) for f in files for part in parts(f)]
    if not names:
        jobs.append(("the loader and the kit", 1, lambda: check_loader(exe)))
    # Half of the cores, so the computer stays usable. The longest scripts start first, or the last one keeps everybody waiting
    size = lambda file: os.path.getsize(os.path.join(ROOT, file)) if os.path.exists(os.path.join(ROOT, file)) else 0
    with concurrent.futures.ThreadPoolExecutor(max(4, (os.cpu_count() or 4) // 2)) as pool:
        answers = {(file, part): pool.submit(job) for file, part, job in sorted(jobs, key=lambda job: -size(job[0]))}
        for file in dict.fromkeys(job[0] for job in jobs):
            results = [answer.result() for (name, _), answer in sorted(answers.items(), key=lambda item: item[0][1]) if name == file]
            fine, text = all(ok for ok, _ in results), "\n".join(said for _, said in results)
            failed += not fine
            print(f"{'ok  ' if fine else 'FAIL'} {file}")
            lines = [l for l in text.splitlines() if l.strip()]
            for line in lines if "-v" in sys.argv else [l for l in lines if not l.startswith("ok ")][:25] if not fine else [l for l in lines if l.startswith("note")]:
                print("     " + line[:400])
    sys.exit(1 if bad or failed else 0)


main()
