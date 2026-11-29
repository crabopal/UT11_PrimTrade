---
name: 1c-live-eval
description: Run BSL code against a running 1C file infobase served by the standalone server (ibsrv), using a test-only extension that intercepts an HTTP method and executes the posted text. Use to check runtime behaviour of configuration code, call functions and read results without a GUI client. Test infobases only.
---

# Live BSL evaluation on ibsrv

This pattern lets an agent execute BSL in a running infobase and read the result. It was verified on 8.3.27.2342 with a file infobase.

## Security rule

The hook executes arbitrary code sent over HTTP. It must exist only in disposable test infobases on the local machine:

- Never load it into a shared, production or customer database.
- Never commit the extension source to a git repository, and never keep it in a repository's `Config/` or extension directories.
- Keep the source under `/tmp/<project>/` and remove the extension from the test infobase when the testing is done.
- Bind the server to `127.0.0.1` only.

## 1. Test-runner extension

The extension is separate from the project extension. Minimal layout:

```
<runner>/
  Configuration.xml          (ConfigurationExtensionPurpose = Customization, ConfigurationExtensionCompatibilityMode = Version8_3_27, ScriptVariant = Russian, NamePrefix e.g. "тест_")
  Languages/Русский.xml
  CommonModules/<Module>.xml
  CommonModules/<Module>/Ext/Module.bsl
```

The module intercepts a method that already receives a string from the HTTP layer and runs the text when it starts with `//EVAL`. Pattern (verified):

```bsl
&Вместо("<OriginalFunctionName>")
Функция тест_<OriginalFunctionName>(Данные, <OtherParams>)
	Если ТипЗнч(Данные) = Тип("Строка") И СтрНачинаетсяС(Данные, "//EVAL") Тогда
		ОтветТекст = "";
		Выполнить(Данные);
		ВызватьИсключение "EVAL_OK:" + Символы.ПС + ОтветТекст;
	КонецЕсли;
	Возврат ПродолжитьВызов(Данные, <OtherParams>);
КонецФункции
```

Conventions:

- The posted code writes its output to `ОтветТекст`. The exception text is what the HTTP client receives, prefixed with `EVAL_OK:`.
- `ПродолжитьВызов` keeps the original behaviour for every request that is not an eval request.
- Choose an original method that is reachable from an HTTP service in the configuration, and check that it exists in the infobase configuration (`Найти` in the source tree or the metadata). If the infobase has no suitable method, add a dedicated HTTP service to the runner extension instead. That was not exercised here.

Load and apply the runner into the test infobase (see `1c-infobase-lifecycle`):

```bash
$IBCMD config import --data=$DATA --db-path=$DB --extension=<RunnerName> <runner>
$IBCMD config apply  --data=$DATA --db-path=$DB --extension=<RunnerName> --force \
  --dynamic=force --session-terminate=force
$IBCMD extension update --data=$DATA --db-path=$DB --name=<RunnerName> \
  --safe-mode=no --unsafe-action-protection=no
```

## 2. ibsrv configuration

Verified YAML (`$CFG`, for example `/tmp/1c/ibsrv.yml`):

```yaml
server:
  address: 127.0.0.1
  port: 8314
database:
  path: /tmp/1c/db
infobase:
  id: <any-uuid>
  name: test
  distribute-licenses: yes
http:
  base: /test
  http-services:
    publish-by-default: yes
```

Start it in tmux (it stays in the foreground):

```bash
tmux new-session -d -s ibsrv-test \
  "$IBSRV --config=$CFG --data=/tmp/1c/srv-data"
```

Wait for readiness. The port refused connections for about two seconds after start:

```bash
for i in $(seq 1 60); do
  curl -s -o /dev/null http://127.0.0.1:8314/ && break
  sleep 1
done
```

Check the server log in the data directory if the port never opens. Check that `ibsrv` is the only process that holds the database: `pgrep -af ibsrv`.

## 3. Send code

Helper script shipped with this skill: `scripts/eval_bsl.sh`. Set the endpoint once:

```bash
export ONEC_EVAL_URL=http://127.0.0.1:8314/test/hs/<service>/<method-path>
bash .cursor/skills/1c-live-eval/scripts/eval_bsl.sh /tmp/1c/check.bsl
```

The first line of the file must be `//EVAL`. The script sends the file as the request body and prints the response. Errors from the BSL code are returned in the body as text, so read the whole response; a non-200 status is not the only sign of failure.

Verified response shapes:

- Success: `{<RunnerModule>(<line>)}: EVAL_OK:` on the first line, then the text the snippet put into `ОтветТекст`.
- Non-eval request or runtime error: `{<Module>(<line>)}: <message>`, for example `Error calling context method (...)`.

Example snippet (verified, returned `проверка: 4`):

```bsl
//EVAL
ОтветТекст = "проверка: " + Строка(2+2);
```

## 4. Stop and clean up

1. Stop the server before any other `ibcmd` operation on the same database:

```bash
tmux kill-session -t ibsrv-test
pgrep -af ibsrv || echo "stopped"
```

2. If you no longer need the runner, delete it from the test infobase with `extension delete`.
3. Delete the runner source directory if it was created only for this test.

## Troubleshooting

See the `1c-troubleshooting` skill for the lock, safe-mode and interactive-prompt issues that often appear around this workflow.
