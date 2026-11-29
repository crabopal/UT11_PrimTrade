---
name: 1c-infobase-lifecycle
description: Create a 1C file infobase, load a configuration or extension from XML, apply and check it, switch an infobase into extension-friendly mode, export configuration to XML, and build an external processing (.epf) with ibcmd. Use when a task needs a working 1C infobase on the VM or needs to get changed XML sources into a running database.
---

# 1C infobase lifecycle with ibcmd

Generic steps for any configuration. Replace the placeholders:

- `$IBCMD` - path to `ibcmd`, see the platform-cli skill.
- `$DATA` - data directory, for example `/tmp/1c/data`.
- `$DB` - file infobase directory, for example `/tmp/1c/db`.
- `$SRC` - root directory of the XML sources of the configuration or extension.

Every command below uses `--data` and `--db-path` explicitly. Do not rely on defaults.

## 1. Create an empty file infobase

Verified on 8.3.27.2342:

```bash
mkdir -p $DATA $DB
$IBCMD infobase create --db-path=$DB --data=$DATA --locale=ru_RU --create-database
```

Output is `Infobase created.` and the directory contains `1Cv8.1CD`.

The help also lists `infobase create --import=<dir> --apply` (create and load XML in one step) and `--load=<file.cf>`. These were not exercised here. Check `$IBCMD help infobase` before use.

## 2. Load XML sources

### Full configuration or extension from a directory

Verified for an extension:

```bash
$IBCMD config import --data=$DATA --db-path=$DB --extension=<ExtName> $SRC
```

For the main configuration the same form is used without `--extension`, with `$SRC` pointing to the configuration XML root (the directory that contains `Configuration.xml`). Confirm with `$IBCMD help config`, section `import`.

### Single module or a few files (partial import)

Verified. This works only when the configuration support is disabled for the object (see step 5):

```bash
$IBCMD config import files --partial --data=$DATA --db-path=$DB \
  --base-dir=$SRC \
  CommonModules/<ModuleName>/Ext/Module.bsl
```

Use `--extension=<ExtName>` for an extension. Paths are relative to `--base-dir`. Use `--no-check` to skip the metadata check after import, but only when you already know the metadata is valid.

### From a .cf file

The help lists `config load <file.cf>` and `config save <file.cf>`. Not exercised here; check `$IBCMD help config`.

## 3. Apply to the database

After loading, the database configuration must be updated. Verified invocation that does not hang:

```bash
$IBCMD config apply --data=$DATA --db-path=$DB --force \
  --dynamic=force --session-terminate=force
```

Add `--extension=<ExtName>` for an extension.

- `--dynamic` accepts `auto|disable|prompt|force`. `auto` and `prompt` can wait for input, so do not use them in unattended runs. `force` performs the dynamic update.
- `--session-terminate` accepts `disable|prompt|force`. `force` disconnects active sessions. If other people use the database, stop and ask first.
- `--session-terminate-message=<text>` sets the message shown to disconnected users.

## 4. Check

```bash
$IBCMD config check --data=$DATA --db-path=$DB --force
$IBCMD config check --data=$DATA --db-path=$DB --extension=<ExtName> --force
```

Metadata validation completed means the check passed. Read the messages otherwise.

## 5. Configuration support

A configuration that comes from a vendor is on support. Editing an object of such a configuration is refused, with a message like `editing metadata object ... is not allowed`.

For a test infobase (not a production database) disable support:

```bash
$IBCMD config support disable --data=$DATA --db-path=$DB --force
```

Do this only in the test infobase. It is not reversible in the same database without the original support files.

## 6. Extensions: create, attach, enable safe mode off

Create an extension from its XML (the extension root contains `Configuration.xml` with `ConfigurationExtensionPurpose`):

```bash
$IBCMD config import --data=$DATA --db-path=$DB --extension=<ExtName> $EXT_SRC
$IBCMD config apply --data=$DATA --db-path=$DB --extension=<ExtName> --force \
  --dynamic=force --session-terminate=force
```

Information and management:

```bash
$IBCMD extension list --data=$DATA --db-path=$DB
$IBCMD extension info --data=$DATA --db-path=$DB --name=<ExtName>
```

A newly loaded extension can be blocked by safe mode. This blocks attaching the extension's changes to typical modules. Verified fix:

```bash
$IBCMD extension update --data=$DATA --db-path=$DB --name=<ExtName> \
  --safe-mode=no --unsafe-action-protection=no
```

Use this only for test infobases, and do not commit a configuration that depends on it.

Remove an extension (test infobases only):

```bash
$IBCMD extension delete --data=$DATA --db-path=$DB --name=<ExtName>
```

## 7. Export configuration to XML

The help lists `config export <path>` for the whole configuration, `config export objects <Object1 ... ObjectN> -o <path>` for selected objects, and `config export all-extensions <path>`. Use `config export info`/`status` to see what changed relative to a previous dump (`--base=<ConfigDumpInfo.xml>`). Not exercised here; check `$IBCMD help config`, section `export`.

## 8. Build an external processing (.epf) from XML

Verified. The XML root of the external processing (for example `<Name>.xml` with `ExternalDataProcessor` as the root) and its `Ext`/`Forms` directories are compiled into a single file:

```bash
$IBCMD config import --data=$DATA --db-path=$DB --out=/tmp/1c/<Name>.epf $EPF_XML_ROOT
```

Check the result by loading it into the infobase (see the live-eval skill) or by opening it with `ВнешниеОбработки.Создать`. If a security warning blocks the load, see the troubleshooting skill.

## 9. Data dump and restore

Listed in the help, not exercised here:

- `infobase dump --db-path=... --data=... <file.dt>`
- `infobase restore --db-path=... --data=... <file.dt>` (has `--force` and `--session-terminate-message`).

Use dumps to reset a test database to a known state instead of re-running a long import.

## Order of operations for a fresh test infobase

1. Create the infobase (step 1).
2. Import the main configuration (step 2), then `config apply` (step 3).
3. Import each extension (step 6), then `config apply --extension=...`.
4. Run `config check` (step 4).
5. Build external processing if needed (step 8).
6. Start the live-eval harness only when required (see the live-eval skill). Stop `ibsrv` before any further `ibcmd` command on the same database.
