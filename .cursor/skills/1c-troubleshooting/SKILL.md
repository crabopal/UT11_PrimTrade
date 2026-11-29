---
name: 1c-troubleshooting
description: Diagnose and fix common 1C platform problems in ibcmd, ibsrv and file infobases - database locks, interactive prompts that hang, metadata editing refused on supported configurations, safe mode blocking extensions, security warnings on external processing, and runtime errors in evaluated code. Use when a 1C command fails, hangs or returns an unclear message.
---

# 1C troubleshooting

Each entry lists the symptom, the cause, and the fix. The entries marked "verified" were reproduced on 8.3.27.2342 with a file infobase.

## Hangs and prompts

### A command waits forever on input (verified)

Symptom: `ibcmd config apply` (or another mutating command) prints a question such as `Failed to get exclusive lock`, with options to continue or stop, and does not return. Piping input (`printf ... |`) did not resolve it, and it produced `Invalid seek` errors.

Cause: an active user session holds the database and `ibcmd` asks what to do.

Fix: pass the decision explicitly, which makes the command non-interactive:

```bash
$IBCMD config apply --data=$DATA --db-path=$DB --force \
  --dynamic=force --session-terminate=force
```

If the process is already stuck, stop it and then rerun with the flags above:

```bash
pkill -f "ibcmd config apply"
```

Use `timeout` on every mutating command so a prompt cannot block the session indefinitely.

### `--dynamic=auto` or `--dynamic=prompt` still prompts (verified)

Use `--dynamic=force` in unattended runs. The value `enable` is invalid (`Incorrect value of parameter: dynamic`).

### `session list` rejects `--data` (verified)

`ibcmd session ... --data=...` returns `Error parsing option: --data`. Session commands address a running server (`--remote` or `--pid` as shown in `ibcmd help session`), not a file infobase opened with `--data`. For a file infobase, use `config apply --session-terminate=force` or stop `ibsrv` and check for running processes with `pgrep -af ibsrv`.

## Locks and processes

### The database is busy while ibsrv is running (verified concept)

Symptom: `ibcmd` cannot open the file infobase, or an apply/import reports a lock.

Cause: `ibsrv` (or a thin client) has the file infobase open.

Fix: stop the server first (`tmux kill-session -t <session>`), confirm with `pgrep -af ibsrv`, then run `ibcmd`. Do not run both at once.

### Stale process after a crash

`pgrep -af 'ibsrv|ibcmd'` lists leftovers. Kill only the processes that belong to your test, and never kill a process you did not start.

## Configuration and metadata

### `editing metadata object ... is not allowed` (verified)

Cause: the configuration is on vendor support and the object is locked for editing.

Fix (test infobases only): `$IBCMD config support disable --data=$DATA --db-path=$DB --force`, then re-import. For a single module use `config import files --partial` (see the infobase-lifecycle skill).

### A partial import is rejected

Symptom: `files` import fails because other metadata files are missing.

Cause: `--partial` was not passed. Add `--partial` and give the list of files relative to `--base-dir`.

### Extension changes have no effect on the running database

Symptom: the database still runs old code after `config import --extension`.

Cause: the import updates the files in the infobase, but the extension must be applied to the database.

Fix: run `config apply --extension=<name> --force --dynamic=force --session-terminate=force`, then `config check --extension=<name> --force`.

### Extension does not attach to a typical module (verified)

Cause: safe mode of the extension is on, or unsafe-action protection blocks the code.

Fix (test infobases only):

```bash
$IBCMD extension update --data=$DATA --db-path=$DB --name=<ExtName> \
  --safe-mode=no --unsafe-action-protection=no
```

## External processing (.epf)

### Security warning blocks opening the external processing (verified)

Symptom: `ВнешниеОбработки.Создать(Путь, Истина)` shows a security prompt, or the call blocks.

Fix: pass the protection description explicitly, with dangerous-action warnings turned off:

```bsl
ОписаниеЗащиты = Новый ОписаниеЗащитыОтОпасныхДействий();
ОписаниеЗащиты.ПредупреждатьОбОпасныхДействиях = Ложь;
Обработка = ВнешниеОбработки.Создать(Путь, Ложь, ОписаниеЗащиты);
```

Use this only for files you built or reviewed yourself.

### Rebuilt .epf does not reflect the XML changes

Check the timestamp of the output file. Rebuild with `config import --out=<file.epf> <XML root>` and confirm the output size changed. Then load it again from disk. Keep the `.epf` in the repository only if the project requires the binary to be versioned.

## Runtime errors in evaluated code (verified)

These are BSL runtime errors, not ibcmd errors. They appear in the response of the live-eval harness.

- `Object field not found (<Name>)` - the property or key name is wrong. Read the real keys from the platform API or the project source, do not guess. Example: a structure key that is not in the returned object.
- `Object method not found` - the method name or arguments differ from what the configuration defines. Search the module source for the exact name.
- `Required property is missing` (XDTO) - a required XML element received an empty string. The producer must set a value or omit the element when it is optional.
- `Failed to post` when writing a document - the object is not valid for posting. Read the detailed message (`ОписаниеОшибки()` in the handler) and check the data the test created before blaming the code under test.

## General approach

1. Reproduce with the smallest command that fails and save its full output to a file.
2. Read the logs in the data directory and the stdout of the command.
3. Check processes (`pgrep -af 'ibsrv|ibcmd'`) and sessions before concluding the database is broken.
4. Fix the cause in the test environment. Do not change production data or shared databases to get a test to pass.
