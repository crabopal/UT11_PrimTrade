---
name: 1c-platform-cli
description: Locate, verify and correctly invoke the 1C:Enterprise 8.3 platform command-line tools (ibcmd, ibsrv) on Linux, and find the exact options for any command. Use before any 1C infobase, configuration, extension or external processing operation, or when a task needs 1C platform tools on a fresh VM.
---

# 1C platform CLI

General rules for working with the 1C:Enterprise platform from the shell. Project-specific details (which configuration, which extension, which tests) do not belong here.

## 1. Locate the platform

- Distribution archive (download link provided by the user): https://drive.google.com/uc?export=download&id=1WsPr37LGC68MeaO8ZTSE-8anEJyx7kQz
- Use the link only if the platform is not installed. Check the version of the archive against the version the project requires.
- Default install root: `/opt/1cv8/x86_64/<version>/`. List what is installed:

```bash
ls /opt/1cv8/x86_64/
```

- If several versions exist, use the one the task or project requires. If nothing is specified, use the newest one and state the version in the report.
- Set variables once per shell:

```bash
P=/opt/1cv8/x86_64/8.3.27.2342
IBCMD=$P/ibcmd
IBSRV=$P/ibsrv
```

- Verify the binary:

```bash
$IBCMD -v        # prints the version, e.g. 8.3.27.2342
```

- No license is needed for `ibcmd` and `ibsrv` on Linux in the verified setup (8.3.27.2342). Thin client or GUI operations may need a license; do not assume they work.

## 2. Read the help instead of guessing options

- `ibcmd help <mode>` prints the full command tree of a mode. `ibcmd <mode> -h` prints only the top level, so it is not enough.
- The output is long. Save it to a file and search it:

```bash
$IBCMD help config > /tmp/ibcmd_config_help.txt 2>&1
grep -n -- '--' /tmp/ibcmd_config_help.txt | head -80
```

- Modes: `infobase`, `config`, `extension`, `session`, `lock`, `server`, and others. Check the list with `$IBCMD help`.
- Option spelling is exact. An invalid enum value is reported as `Incorrect value of parameter: <name>`. Allowed values are shown in the help as `<a|b|c>`.

## 3. Common options

These apply to file infobases and are verified:

| Option | Meaning |
| --- | --- |
| `--data=<dir>` | Server data directory (logs, lock files, caches). Always pass a dedicated directory per project so runs do not collide. |
| `--db-path=<dir>` | Directory of a file infobase (contains `1Cv8.1CD`). |
| `--locale=ru_RU` | Infobase locale on creation (`infobase create`). |
| `-e <name>` / `--extension=<name>` | Operate on an extension instead of the main configuration. |
| `--force` / `-F` | Confirm operations that have warnings. Use it in scripts, but only after reading the warning. |

For SQL DBMS infobases the help lists `--dbms`, `--db-server`, `--db-name`, `--db-user`, `-W` (password prompt). Those options are from the help and were not exercised in this environment. Prefer `-W` or an environment variable over putting passwords on the command line, because the command line is visible in `ps`.

## 4. Process rules

- Do not run `ibcmd` and `ibsrv` against the same file infobase at the same time. The infobase is file-locked. Stop `ibsrv` (see the live-eval skill) before running `ibcmd` on that database.
- Never leave an `ibcmd` command waiting on an interactive prompt. Pass the explicit flags described in the infobase-lifecycle skill, and wrap long calls in `timeout`:

```bash
timeout 900 $IBCMD config apply --data=$DATA --db-path=$DB --force --dynamic=force --session-terminate=force
```

- Run long operations in a tmux session so they survive a dropped shell. Name the session after the task, for example `1c-apply-main`.
- Keep the infobase and its data directories outside the git repository (for example under `/tmp/<project>/`). Test databases must not be committed.
- Logs of `ibsrv` and `ibcmd` go to the data directory and to stdout. Read them before concluding that a command failed for an unknown reason.

## 5. First-run checklist on a fresh VM

1. `ls /opt/1cv8/x86_64/` and `$IBCMD -v` succeed.
2. Create a scratch directory: `mkdir -p /tmp/1c/{db,data}`.
3. Create an empty file infobase (see the infobase-lifecycle skill) to confirm the toolchain works before loading anything large.
4. Check that no stale `ibsrv` or `ibcmd` process is running: `pgrep -af 'ibsrv|ibcmd'`.

## Related skills

- `1c-infobase-lifecycle`: create, load, apply, check, export and build external processing.
- `1c-live-eval`: run BSL code against a running infobase through a test-only HTTP hook.
- `1c-troubleshooting`: known errors and their fixes.
