"""Exercise the real headless CLI with isolated config and repositories."""
import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

binary = str(Path(sys.argv[1]).resolve())
ansi = re.compile(r"\x1b\[[0-9;]*m")

with tempfile.TemporaryDirectory(prefix="lazygit-commits-") as tmp:
    root = Path(tmp)
    repo = root / "repo"
    repo.mkdir()
    config = root / "config.yml"
    config.write_text("gui:\n  commitAuthorLongLength: 6\n  commitCoAuthorLongLength: 4\n  timeFormat: '2006.01.02 15:04'\n  shortTimeFormat: '15:04'\n  authorColors:\n    xieby1: red\n    'Jane Doe': blue\n")
    env = dict(os.environ, HOME=tmp, CONFIG_DIR=str(root / "config"),
               LG_CONFIG_FILE=str(config), GIT_CONFIG_NOSYSTEM="1", TZ="UTC",
               GIT_AUTHOR_NAME="xieby1", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_NAME="xieby1", GIT_COMMITTER_EMAIL="test@example.invalid")
    env.pop("GIT_DIR", None)
    env.pop("GIT_WORK_TREE", None)

    def git(*args, **kw):
        return subprocess.check_output(["git", "-C", str(repo), "-c", "core.hooksPath=/dev/null",
                                        "-c", "commit.gpgsign=false", *args], env=kw.get("env", env), text=True).strip()

    def run(*args, ok=True, cwd=None):
        p = subprocess.run([binary, "commits", *args], cwd=cwd or repo, env=env,
                           stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20)
        assert (p.returncode == 0) == ok, (p.returncode, p.stderr)
        if not ok:
            assert p.stdout == "" and p.stderr, p
            return
        rows = [json.loads(line) for line in p.stdout.splitlines()]
        for row in rows:
            assert row["version"] == 1 and re.fullmatch(r"[0-9a-f]{40,64}", row["commit"])
            assert isinstance(row["text"], str) and all(isinstance(c, str) for c in row["columns"])
            assert isinstance(row["line"], str) and ansi.sub("", row["line"]).endswith(ansi.sub("", row["columns"][-1]))
        return rows

    git("init", "-q", "-b", "main")
    assert run() == [], "unborn branch"
    (repo / "a").write_text("first\n")
    git("add", ".")
    old_env = dict(env, GIT_AUTHOR_DATE="2001-02-03T04:05:00+00:00", GIT_COMMITTER_DATE="2001-02-03T04:05:00+00:00")
    git("commit", "-qm", "root 张三", env=old_env)
    root_hash = git("rev-parse", "HEAD")
    git("switch", "-qc", "side")
    (repo / "b").write_text("side\n")
    git("add", ".")
    git("commit", "-qm", "side subject\n\nCo-authored-by: Jane Doe <jane@example.invalid>")
    git("switch", "-q", "main")
    (repo / "c").write_text("main\n")
    git("add", ".")
    git("commit", "-qm", "main subject")
    git("merge", "--no-ff", "-qm", "merge subject", "side")
    git("remote", "add", "origin", str(root / "uncontacted"))
    git("config", "branch.main.remote", "origin")
    git("config", "branch.main.merge", "refs/heads/main")
    git("update-ref", "refs/remotes/origin/main", root_hash)
    rows = run("--path", str(repo), "--hash-width", "8")
    assert len(rows) == 4 and rows[0]["commit"] == git("rev-parse", "HEAD")
    joined = "\n".join(" ".join(r["columns"]) for r in rows)
    assert "\x1b[" in joined and "\x1b[31m" in rows[0]["columns"][0], "colours survive pipes"
    assert any(c in ansi.sub("", joined) for c in "├┤┬┴┼╮╯╭╰"), "merge graph"
    assert any("Jane Doe" in r["text"] for r in rows), "untruncated co-author search"
    assert any("2001.02.03 04:05" in ansi.sub("", " ".join(r["columns"])) for r in rows)
    assert datetime.datetime.now(datetime.timezone.utc).strftime("%H:") in ansi.sub("", rows[0]["columns"][1])
    assert "\x1b[31m" in rows[0]["columns"][2], "configured author colour"
    overridden = run("--author-width", "9", "--coauthor-width", "8", "--date-format", "2006/01/02", "--today-format", "15-04")
    assert len(ansi.sub("", overridden[0]["columns"][2])) == 9
    assert any("Jane Doe" in ansi.sub("", " ".join(r["columns"])) for r in overridden)
    assert any("2001/02/03" in ansi.sub("", " ".join(r["columns"])) for r in overridden)
    assert len(run("--filter", "b")) == 1
    git("checkout", "--detach", "-q")
    assert len(run()) == 4
    worktree = root / "worktree"
    git("worktree", "add", "--detach", "-q", str(worktree))
    assert len(run("--path", str(worktree))) == 4
    run("--author-width", "-2", ok=False)
    run("--color-scheme", "invalid", ok=False)
    run(cwd=root, ok=False)
    help_result = subprocess.run([binary, "--help"], env=env, capture_output=True, text=True)
    help_text = help_result.stdout + help_result.stderr
    assert help_result.returncode == 0 and "commits" in help_text and "log" in help_text
    print("PASS: headless commits, graph, colours, config, overrides, filtering, worktree and errors")
