# Logs

## nginx / Apache access logs (combined format)

Read each line as one text column, then take the fields apart with regular expressions. CSV
readers split on the spaces and quotes inside the request and user agent.

```sh
duckdb -csv -c "
set TimeZone = 'UTC';
with l as (select
  strptime(regexp_extract(line, '\[([^\]]+)\]', 1), '%d/%b/%Y:%H:%M:%S %z') as ts,
  cast(nullif(regexp_extract(line, '\" (\d{3}) ', 1), '') as int) as status,
  regexp_extract(line, '\"[A-Z]+ ([^ ?]+)', 1) as path,
  regexp_extract(line, '^(\S+)', 1) as ip
  from read_csv('access.log', columns={'line': 'VARCHAR'}, delim=E'\x01', quote='', header=false))
select date_trunc('hour', ts) as hour, count(*) as requests, count(*) filter (status >= 500) as errors_5xx,
  round(100.0 * count(*) filter (status >= 500) / count(*), 1) as pct_5xx
from l group by all order by hour"
duckdb -csv -c "
with l as (select regexp_extract(line, '\"[A-Z]+ ([^ ?]+)', 1) as path, cast(nullif(regexp_extract(line, '\" (\d{3}) ', 1), '') as int) as status
  from read_csv('access.log', columns={'line': 'VARCHAR'}, delim=E'\x01', quote='', header=false))
select path, count(*) as n from l where status = 404 group by path order by n desc limit 10"
```

- `delim=E'\x01'` and `quote=''` make every line one column; `columns=` names it.
- Count lines whose status didn't parse (`status is null`) and report them: format variations
  (custom `log_format`, IPv6, missing fields) show up there.
- `%z` keeps the offset; `set TimeZone='UTC'` makes the output independent of the computer's zone.
  Say which zone a report uses.
- Rotated logs: `read_csv(['access.log', 'access.log.1'], …)`; gzipped ones are read directly
  (`'access.log.2.gz'`).

## journald (systemd)

```sh
journalctl -o json --since "-2h" --no-pager > journal.json
jq -r 'select((.PRIORITY // "6" | tonumber) <= 4) | (.SYSLOG_IDENTIFIER // ._SYSTEMD_UNIT // "?")' journal.json | sort | uniq -c | sort -rn | head
jq -r 'select((.PRIORITY // "6" | tonumber) <= 3) | [(.__REALTIME_TIMESTAMP | tonumber / 1000000 | floor | strflocaltime("%F %T")), (.SYSLOG_IDENTIFIER // ""), (.MESSAGE | if type == "string" then . else "(binary)" end)] | @tsv' journal.json | tail -20
```

- Every field is a **string** (`PRIORITY`, `__REALTIME_TIMESTAMP` in microseconds): `tonumber`
  before comparing. Fields can be missing: give defaults (`// "6"`).
- Priorities: 0 emerg … 3 err, 4 warning, 6 info, 7 debug.
- Messages that aren't valid UTF-8 come as arrays of bytes (systemd documentation; handled above).
- Filter in journalctl first when you can (`-u nginx`, `-p warning`, `--since`, `--until`): much
  faster than jq over everything.

## JSON application logs (NDJSON)

```sh
jq -r 'select(.level == "error") | .msg' app.ndjson | sort | uniq -c | sort -rn | head
duckdb -csv -c "select date_trunc('minute', cast(ts as timestamp)) as minute, level, count(*) from read_json('app.ndjson') group by all order by all"
```

DuckDB reads NDJSON with `read_json` (auto-detects the format and types; `format='newline_delimited'`
to be explicit). Lines that aren't JSON make it fail: `ignore_errors=true` and report how many.
