# Product Requirements Document: `downtime.icinga2.sh`

| | |
|---|---|
| Product | `downtime.icinga2.sh`: set or remove Icinga2 downtimes for a server from the command line |
| Type | Single self-contained bash script |
| License | GPL-3.0 (see `LICENSE`) |
| Status | Describes the current implementation; precise enough to re-create the script from scratch |

---

## 1. Purpose

Operators need a quick way to put a server (and its services) into an Icinga2 maintenance window before planned work, and to take it out again afterwards, without using the Icinga Web UI. The script does this through the Icinga2 REST API with a single command.

## 2. Goals and non-goals

### Goals
- **G1:** Set a downtime on a server (host object) and its services with one command.
- **G2:** Remove all downtimes of a server and its services with one command.
- **G3:** Optionally also cover the server's child hosts (Icinga2 dependencies).
- **G4:** Accept a server name that is a DNS alias or an FQDN when Icinga2 knows the host under its short name.
- **G5:** Fail clearly and with a non-zero exit code whenever something did not work.
- **G6:** Depend on as few external tools as possible: bash builtins wherever practical, `curl` as the only hard requirement.
- **G7:** Keep credentials out of the process list and out of the script if desired.

### Non-goals
- Managing downtimes of single services, of host groups or of many servers at once.
- Scheduling downtimes in the future (the start is always "now"), recurring downtimes or flexible downtimes.
- Listing existing downtimes.
- Parsing the JSON answers of the API beyond simple string checks (no `jq`).

## 3. Users

System administrators and operators with shell access to a machine that can reach the Icinga2 API (TCP port 5665 by default), and an Icinga2 API user that may query host objects and schedule and remove downtimes.

## 4. Invocation model

There is one script file, `downtime.icinga2.sh`. It is meant to be called through two symbolic links:

```
ln -s downtime.icinga2.sh downtime.on.sh
ln -s downtime.icinga2.sh downtime.off.sh
```

The **mode** is taken from the name the script is called under (the basename of `$0`):

| Name matches | Mode | Variable `MYDOWNTIMESET` |
|---|---|---|
| `*.on.*` (e.g. `downtime.on.sh`) | **ON**: set downtimes | `ON` |
| anything else (e.g. `downtime.off.sh`, `downtime.icinga2.sh`) | **OFF**: remove downtimes | `OFF` |

The basename must be computed with parameter expansion (`${0##*/}`), not with `basename`.

## 5. Command-line interface

Options are parsed with the bash builtin `getopts` using the option string `s:h:d:u:p:cm:`. Options may be given in any order. All options are read first; no check that needs the API runs while parsing.

| Option | Argument | Mode | Meaning | Default |
|---|---|---|---|---|
| `-s` | server | both | Name of the server (Icinga2 host object). **Required.** | (none) |
| `-h` | host | both | Host name of the Icinga2 instance | `youricinga2host.example.com` |
| `-u` | user | both | Icinga2 API user | `icinga2adminuser` |
| `-p` | password | both | Password of the API user | `icinga2adminpassword` |
| `-d` | seconds | ON | Length of the downtime in seconds from now | `7200` |
| `-c` | (none) | ON | Also cover child hosts of the server (Icinga2 dependencies) | off |
| `-m` | comment | ON | Comment of the downtime | `Known problem or simple restart` |

Rules:
- **R1:** If fewer than 2 arguments are given, print the usage text and exit 1.
- **R2:** If `-s` is missing or empty after parsing, print the usage text and exit 1.
- **R3:** An unknown option or a missing option argument: `getopts` prints its own message; then print the usage text and exit 1.
- **R4:** `-d` must be a positive integer (only digits, value greater than 0). Otherwise print `<value> is not a positive integer` and exit 1. This check runs while parsing.
- **R5:** `-m` must not be empty. Otherwise print `the comment of the downtime must not be empty` and exit 1.
- **R6:** In OFF mode, `-d`, `-c` and `-m` are accepted (and `-d`/`-m` still validated) but have no effect.
- **R7:** Command-line options override the defaults and the config file.
- **R8:** Leftover positional arguments (anything that is not an option after `getopts` finishes) are rejected: print the usage text and exit 1.

### 5.1 Usage text

Printed by a function `print_usage`. The text depends on the mode. `<name>` is the basename the script was called under; `<comment>` is the current value of the comment setting (so a comment from the config file is shown as the default).

ON mode:
```

 This will set/remove a server including all child services in/from Icinga2 maintenance.


 Usage: <name> -s <server> <-h icingahost> <-u adminname> <-p password> <-d downtimelength> <-c> <-m comment>

   -s: the server you want to add a downtime
   -h: where the icinga2 instance is running
   -u: the name of the icinga2 admin user
   -p: the password of the icinga2 admin user
   -d: in seconds starting from now (default is 7200)
   -c: also cover child hosts of the server (as defined by Icinga2 dependencies)
   -m: comment of the downtime (default is "<comment>")

```

OFF mode:
```

 This will set/remove a server including all child services in/from Icinga2 maintenance.


 Usage: <name> -s <server> <-h icingahost> <-u adminname> <-p password>

   -s: the server you want to remove a downtime
   -h: where the icinga2 instance is running
   -u: the name of the icinga2 admin user
   -p: the password of the icinga2 admin user

```

## 6. Configuration

### 6.1 Settings

All settings are shell variables at the top of the script, with these defaults:

| Variable | Default | Meaning |
|---|---|---|
| `MYICINGAADMIN` | `icinga2adminuser` | API user |
| `MYICINGAPWD` | `icinga2adminpassword` | API password |
| `MYICINGAHOST` | `youricinga2host.example.com` | Icinga2 host |
| `MYICINGAPORT` | `5665` | Icinga2 API port |
| `MYCACERT` | empty | CA certificate file for TLS verification; empty means **no** certificate check |
| `MYDURATION` | `7200` | Downtime length in seconds |
| `MYCOMMENT` | `Known problem or simple restart` | Downtime comment |
| `MYAUTHOR` | `Icinga2-Boss` | Downtime author |
| `MYCOVERCHILDS` | `OFF` | `ON` when `-c` is given |
| `MYCHILDHANDLE` | `DowntimeNoChildren` | Icinga2 `child_options` value |
| `MYALLSERVICE` | `true` | Icinga2 `all_services` value |
| `MYCURLCONNECTTIMEOUT` | `10` | curl `--connect-timeout` in seconds; empty disables the option |
| `MYCURLMAXTIME` | `30` | curl `--max-time` in seconds; empty disables the option |

### 6.2 Config file

- **C1:** After the defaults are set, the file `~/.downtime.icinga2.conf` is sourced (`. file`) if it is readable. It may override any setting from 6.1.
- **C2:** The config file is read **before** the mode is detected, so it cannot change the mode.
- **C3:** Users are told (comment in the script, README) to keep the file `chmod 600`.
- **C4:** `PATH`, the script name and the start time are (re)asserted after the config file is sourced, so the config file cannot override them; it may only override the settings from 6.1.

Example:
```
MYICINGAHOST=youricinga2host.example.com
MYICINGAPORT=5665
MYICINGAADMIN=icinga2adminuser
MYICINGAPWD=icinga2adminpassword
MYCACERT=/var/lib/icinga2/certs/ca.crt
MYCOMMENT="Known problem or simple restart"
MYAUTHOR="Icinga2-Boss"
```

### 6.3 Validation of settings

After option parsing, and before any API call, the script validates: `MYICINGAHOST` must be a host name or IPv4 address (letters, digits, `.`, `-`, `_`; no `/`, `:`, whitespace or `@`); `MYICINGAPORT` must be a positive integer ≤ 65535; a non-empty `MYCACERT` must name a readable file; non-empty `MYCURLCONNECTTIMEOUT`/`MYCURLMAXTIME` must be positive integers. Violations print a message naming the setting (`die`, §8.2) and exit 1.

---

## 7. Processing flow

1. Set `PATH=/bin:/usr/bin:/usr/local/bin` and export it. There must be **no** empty entry (no leading or trailing `:`), because that would put the current directory into `PATH`.
2. Determine the script name; take the start time as Unix seconds with the bash builtin `printf -v MYSTARTTIME '%(%s)T' -1`.
3. Set the defaults (6.1), source the config file (6.2), detect the mode (4).
4. Apply R1.
5. Check that `curl` is available (8.1).
6. Parse the options (5). Leftover positional arguments are rejected (R8).
7. Apply R2, then validate the settings (6.3).
8. Compute `MYENDTIME = MYSTARTTIME + MYDURATION` with bash arithmetic `$(( ))`.
9. **API check:** print `" ... checking for <icingahost> ..."` (surrounded by empty lines), then `GET /v1/`. On any failure print `Icinga2 API on <host>:<port> not reachable or credentials wrong` and exit 1. This replaces an ICMP ping check and also validates the credentials.
10. **Host object check:** query the host object (9.2). If it is not found, try the DNS fallback (10) and query again with the resulting name. If it is still not found, print `Server <server> is not known to Icinga2 on <icingahost>` and exit 1.
11. Print `" Trying to reach Icinga2 instance on <icingahost> ..."` (surrounded by empty lines).
12. Perform the actions of the mode (9.3 / 9.4), counting failed calls in `MYERRORS`. Each call prints the raw API answer.
13. If `MYERRORS` is not 0, print the failure block and exit 1:
    ```

     Something went wrong. :-(
     Icinga downtime is probably not set/removed!
     Please check!

    ```
    Otherwise exit 0.

## 8. Helper functions

### 8.1 `check_command <cmd>`
Uses the builtin `command -v` (not `which`). If the command is missing: print `command <cmd> is not available or not in a standard path` and exit 1.

### 8.2 `die <message>`
Prints an empty line, the message indented by one space, an empty line, and exits 1. All fatal errors use it.

### 8.3 `check_positivenumber <value>`
Succeeds only if the value matches `^[0-9]+$` and is greater than 0 (see R4). Values with more than 9 significant digits are also rejected, so that the `-gt` test and the end-time arithmetic cannot overflow (a 9-digit duration is already ≈ 31 years).

### 8.4 `escape_string <text>`
Escapes backslashes (`\` → `\\`), double quotes (`"` → `\"`) and the control characters newline, carriage return and tab (→ `\n`, `\r`, `\t`) with parameter expansion and prints the result. Used for every user-controlled string placed into JSON (author, comment) and for the credentials in the curl config.

### 8.5 `icinga_api <method> <path> [json-body] [extra-accepted-status]`
The single point of contact with the API.

- **A1:** Calls `curl` with: `-s -S`, the TLS option (`-k` if `MYCACERT` is empty, otherwise `--cacert "$MYCACERT"`), `--connect-timeout <MYCURLCONNECTTIMEOUT>` and `--max-time <MYCURLMAXTIME>` when the respective setting is non-empty, `-H 'Accept: application/json'`, `-X <method>`, the URL `https://<MYICINGAHOST>:<MYICINGAPORT>/v1/<path>`, `-d <json-body>` only if a body is given, and `-w '\n%{http_code}'` to append the HTTP status on its own last line.
- **A2:** The credentials are **not** passed on the command line. `curl` gets `-K -` and reads a config line from a here-document on stdin: `user = "<escaped user:password>"`.
- **A3:** All arguments are passed as properly quoted words; `eval` must not be used.
- **A4:** Splits the answer with parameter expansion into body (everything before the last newline) and HTTP status (after the last newline). Prints the body to stdout.
- **A5:** Return value: the curl exit code if curl failed; 0 if the HTTP status is `2xx` or equals the optional extra accepted status; otherwise prints `" HTTP status <code> returned by <icingahost> for <path>"` to **stderr** and returns 1.

### 8.6 `check_hostobject <server>`
Calls `icinga_api GET objects/hosts` with body `{"filter": "host.name==\"<server>\""}`, discards stderr, and succeeds if the answer contains the string `__name` (pattern match in bash, no `grep`).

### 8.7 `set_downtime <Host|Service> [extra-json-attributes]`
`POST actions/schedule-downtime` with body (one line):
```
{"type": "<Host|Service>", "filter": "host.name==\"<server>\"", "start_time": <start>, "end_time": <end>, "author": "<escaped author>", "comment": "<escaped comment>"<extra>, "pretty": true }
```
`start_time` and `end_time` are JSON numbers. `<extra>` is inserted verbatim and starts with `, ` when present.

### 8.8 `remove_downtime <Host|Service> [extra-accepted-status]`
`POST actions/remove-downtime` with body:
```
{"type": "<Host|Service>", "filter": "host.name==\"<server>\"", "pretty": true }
```
The optional status is passed on to `icinga_api` as the extra accepted status.

## 9. Icinga2 API interactions

### 9.1 Reachability and credentials
`GET /v1/` with no body. Must return 2xx.

### 9.2 Host lookup
See 8.6.

### 9.3 ON mode: set downtimes

**Without `-c`** (one call):
- `set_downtime Host` with extra `, "all_services": true, "child_options": "DowntimeNoChildren"`.
  Covers the host and all of its services.

**With `-c`** (two calls):
1. `set_downtime Host` with extra `, "all_services": false, "child_options": "DowntimeTriggeredChildren"`.
   Covers the host and gives its child hosts (Icinga2 dependencies) downtimes triggered by the host's downtime. `all_services` is false so the services are not covered twice.
2. `set_downtime Service` (no extra attributes).
   Covers all services of the host.

Services of the child hosts are not covered.

### 9.4 OFF mode: remove downtimes
1. `remove_downtime Host`: any non-2xx status is an error.
2. `remove_downtime Service 404`: removes the downtimes of the host's services if they were not removed with the host. HTTP 404 ("No objects found", e.g. a server without services) is **accepted** as success.

## 10. DNS fallback (`check_dns <server>`)

Used when the given name is not a host object in Icinga2.

1. Print `" Server <server> unknown - will try local DNS alias"` (surrounded by empty lines).
2. Check that `host` is available (8.1); it is only required on this path.
3. Read the output lines of `host <server>` into an array with `mapfile -t`.
4. If there is no output at all (e.g. `host` wrote its error to stderr): print `Server <server> locally unknown or hostname resolution not available` and exit 1.
5. If there is no second line:
   - If the first line contains `Host` (the error form, e.g. `Host foo not found: 3(NXDOMAIN)`): print `Server <server> locally unknown or hostname resolution not available` and exit 1.
   - Otherwise use the first line.
6. If there is a second line, use it (for an alias, the first line is "`<alias> is an alias for <real>.`" and the second "`<real> has address ...`").
7. The new server name is the chosen line up to the first dot (`${line%%.*}`), i.e. the short host name.

## 11. Output and exit codes

- Informational messages and errors are indented by one space and surrounded by empty lines, as shown above.
- The raw JSON answers of the downtime calls are printed (they are requested with `"pretty": true`).
- HTTP error details go to stderr; everything else to stdout.

| Exit code | When |
|---|---|
| 0 | All downtime calls succeeded |
| 1 | Wrong usage, invalid `-d` or `-m`, missing `curl`/`host`, API unreachable or wrong credentials, unknown server, or at least one downtime call failed |

## 12. Non-functional requirements

### 12.1 Dependencies
- **D1:** bash 4.2 or newer (`printf '%(…)T'`, `mapfile`, arrays, `[[ =~ ]]`).
- **D2:** `curl` (required).
- **D3:** `host` (only for the DNS fallback).
- **D4:** No other external tools: no `basename`, `date`, `bc`, `which`, `grep`, `cut`, `ping`, `jq`, `sed` or `awk`. Use bash builtins and parameter expansion instead.

### 12.2 Security
- **S1:** No `eval`.
- **S2:** Credentials are never visible on the `curl` command line (A2).
- **S3:** `PATH` is fixed and contains no empty entry (step 7.1).
- **S4:** TLS certificate checking is available via `MYCACERT` and recommended. `-k` remains the default only for backwards compatibility; this must be stated in a comment and in the README.
- **S5:** User-controlled strings in JSON are escaped (8.4).
- **S6:** The config file is sourced as shell code; it must be owned by and readable only by the user. When GNU `stat` is available the script enforces this before sourcing and refuses a config file owned by another user or granting any access to group/other; where `stat` cannot answer, only the readability test of C1 applies.
- **S7:** API calls are time-bounded (`--connect-timeout`/`--max-time`, §6.1) so an unreachable instance fails quickly instead of hanging.

### 12.3 Coding style

The script is written so that it is easy to read and follow even for someone with little shell experience. A style change must never change behavior, output or exit codes (verified by the tests in §13):

- `#!/bin/bash` shebang.
- Settings and global variables are prefixed with `MY` and written in upper case; their meaning is documented at the defaults block (§6.1).
- Indentation is 4 spaces per level, consistently — function bodies are indented one level like any other block. No tabs.
- Simple tests use `[ ... ]` with `=`/`!=` for string comparison, `-z`/`-n` for empty/non-empty checks and `-eq`/`-ne`/`-gt`/`-lt` for numbers. `[[ ... ]]` is used only where pattern or regex matching requires it (`=~`, `== *pattern*`).
- Blocks are kept flat where possible: prefer sequential `if` blocks with early `return` over compound conditions in a single test.
- Output with `echo`, messages indented by one space.
- Every function has a comment above it stating its purpose, its arguments (`$1`, `$2`, …) and its result; every API call and every non-obvious step in the main flow has a short plain-English comment explaining what it does and why.
- The header of the script repeats these rules in brief ("How to read this script"), including the one exception: the curl credentials heredoc in `icinga_api` starts in column 1 because heredoc content must not be indented.

## 13. Acceptance criteria

Each can be tested with a fake `curl` placed first in `PATH` (in a test copy of the script whose `PATH` lines are adjusted) that logs its arguments and stdin and returns `<body>\n<status>`.

| # | Scenario | Expected |
|---|---|---|
| T1 | `downtime.on.sh` with no arguments | ON usage text, exit 1 |
| T2 | `downtime.off.sh` with no arguments | OFF usage text, exit 1 |
| T3 | `-h x -u y` (no `-s`) | usage text, exit 1 |
| T4 | unknown option `-x` | getopts message + usage, exit 1 |
| T5 | `-d 12abc`, `-d 0` | `… is not a positive integer`, exit 1 |
| T6 | `-m ''` | `the comment of the downtime must not be empty`, exit 1 |
| T7 | `-s web01` given **before** `-h`, `-u`, `-p` | every API call uses the given host and credentials |
| T8 | password containing `"` | stdin of curl contains `user = "adm:p\"w"`; password not in curl arguments |
| T9 | ON, no `-c` | one Host call with `all_services: true`, `child_options: DowntimeNoChildren`, `end_time = start_time + 7200`; exit 0 |
| T10 | ON, `-c -d 600` | Host call with `all_services: false`, `DowntimeTriggeredChildren`, then Service call; `end_time = start_time + 600` |
| T11 | ON, `-m 'Kernel "update" \ reboot'` | comment in JSON is `"Kernel \"update\" \\ reboot"` |
| T12 | OFF, Service removal returns 404 | exit 0 |
| T13 | OFF, Host removal returns 404 | `HTTP status 404 …` on stderr, failure block, exit 1 |
| T14 | `GET /v1/` returns 401 | `… not reachable or credentials wrong`, exit 1, no downtime call |
| T15 | server unknown to Icinga2 and to DNS | `… locally unknown or hostname resolution not available`, exit 1 |
| T16 | server is a DNS alias of a known host | second host lookup uses the short real name; downtime set for it |
| T17 | `MYCACERT` set to a readable file | curl gets `--cacert <file>` instead of `-k` |
| T18 | `~/.downtime.icinga2.conf` sets `MYCOMMENT` | usage text and downtime use that comment; `-m` still overrides it |
| T19 | `bash -n downtime.icinga2.sh` | no syntax errors |
| T20 | `-d 99999999999999999999999` | `… is not a positive integer`, exit 1, no bash overflow error on stderr |
| T21 | `-s web01 extra` (positional argument) | usage text, exit 1, no API call |
| T22 | server unknown to Icinga2; `host` prints nothing to stdout | `… locally unknown or hostname resolution not available`, exit 1 |
| T23 | `-m` comment containing a newline and a tab | JSON contains `\n` and `\t` escapes; exit 0 with fake curl |
| T24 | `-h bad/host` | `… is not a valid host name`, exit 1, no API call |
| T25 | config sets `MYICINGAPORT=99999` | `… is not a valid port`, exit 1, no API call |
| T26 | config sets `MYCACERT=/nonexistent/ca.crt` | `… is not readable`, exit 1, no API call |
| T27 | defaults / config `MYCURLCONNECTTIMEOUT=3`, `MYCURLMAXTIME=9` | curl args contain `--connect-timeout 10 --max-time 30` by default, `3`/`9` with the config |
| T28 | config file `chmod 644` | refused (`must be readable only by you`), exit 1, no API call |
| T29 | config sets `PATH=/nonexistent` | ignored (re-asserted); run succeeds with the fake curl |
| T30 | `-d 08` | accepted; `end_time = start_time + 8` |

## 14. Known limitations and possible future work

- The downtime always starts now; no start time option.
- Only exact host names are supported; the DNS fallback reduces names to the short host name, which fails if Icinga2 uses FQDNs as object names.
- `-k` (no certificate check) is the default.
- The host lookup sends a body with `GET`; this works with Icinga2 but is unusual. `POST` with `X-HTTP-Method-Override: GET` would be the documented alternative.
- Whether removing a host downtime also removes the triggered downtimes of child hosts depends on the Icinga2 version; the script does not remove them explicitly.
- No dry-run or verbose mode.
